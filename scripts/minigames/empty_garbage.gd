extends Minigame
## Empty Garbage: pull the heavy lever down (it resists and springs back).
## While held at the bottom the hatch opens and physics-driven trash falls out
## with a rumble and screen shake.

const LEVER_X := 470.0
const LEVER_TOP := 70.0
const LEVER_BOTTOM := 320.0
const BIN := Rect2(60, 40, 300, 300)

var lever := 0.0         # 0 top .. 1 bottom
var dragging := false
var drag_offset := 0.0
var bodies: Array = []   # RigidBody2D trash
var world: Node2D
var hatch := 0.0
var rumble_t := 0.0
var emptied := 0.0
var notch := 0


func mg_ready() -> void:
	title_text = "Empty Garbage"
	# Trash physics runs in its own SubViewport world so that the panel's
	# open/close animations never disturb the rigid bodies.
	var svc := SubViewportContainer.new()
	svc.size = CONTENT_RECT.size
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(svc)
	var sv := SubViewport.new()
	sv.size = Vector2i(CONTENT_RECT.size)
	sv.transparent_bg = true
	sv.world_2d = World2D.new()
	sv.handle_input_locally = false
	sv.gui_disable_input = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(sv)
	world = Node2D.new()
	sv.add_child(world)
	# walls of the bin
	var walls := StaticBody2D.new()
	world.add_child(walls)
	for r in [Rect2(BIN.position.x - 10, BIN.position.y, 10, BIN.size.y), Rect2(BIN.end.x, BIN.position.y, 10, BIN.size.y)]:
		var cs := CollisionShape2D.new()
		var sh := RectangleShape2D.new()
		sh.size = r.size
		cs.shape = sh
		cs.position = r.get_center()
		walls.add_child(cs)
	# hatch floor (disabled when open)
	var floor_body := StaticBody2D.new()
	floor_body.name = "Hatch"
	var fcs := CollisionShape2D.new()
	var fsh := RectangleShape2D.new()
	fsh.size = Vector2(BIN.size.x, 12)
	fcs.shape = fsh
	fcs.position = Vector2(BIN.get_center().x, BIN.end.y + 6)
	floor_body.add_child(fcs)
	world.add_child(floor_body)
	var cols := [Color("8bc34a"), Color("a1887f"), Color("ffb74d"), Color("90a4ae"), Color("e57373"), Color("4fc3f7")]
	for k in 22:
		var b := RigidBody2D.new()
		b.position = Vector2(randf_range(BIN.position.x + 25, BIN.end.x - 25), randf_range(BIN.position.y + 60, BIN.end.y - 20))
		b.rotation = randf() * TAU
		var cs2 := CollisionShape2D.new()
		var sz := Vector2(randf_range(18, 34), randf_range(14, 28))
		if k % 3 == 0:
			var c := CircleShape2D.new()
			c.radius = sz.x * 0.5
			cs2.shape = c
		else:
			var rs := RectangleShape2D.new()
			rs.size = sz
			cs2.shape = rs
		b.add_child(cs2)
		b.set_meta("col", cols[k % cols.size()])
		b.set_meta("size", sz)
		b.set_meta("round", k % 3 == 0)
		b.gravity_scale = 1.4
		b.can_sleep = false
		world.add_child(b)
		bodies.append(b)
	world.draw.connect(_draw_trash)


func _lever_handle() -> Vector2:
	return Vector2(LEVER_X, lerpf(LEVER_TOP, LEVER_BOTTOM, lever))


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and pos.distance_to(_lever_handle()) < 50:
			dragging = true
			drag_offset = _lever_handle().y - pos.y
			Sfx.play("clunk", 0.9)
		elif not event.pressed and dragging:
			dragging = false
			Sfx.play("clunk", 1.2, 0.05, -6.0)
	if event is InputEventMouseMotion and dragging:
		var want := clampf((pos.y + drag_offset - LEVER_TOP) / (LEVER_BOTTOM - LEVER_TOP), 0.0, 1.0)
		# resistance: the lever follows the finger slowly when moving down
		if want > lever:
			lever = lerpf(lever, want, 0.35)
		else:
			lever = want
		var n := int(lever * 6.0)
		if n != notch:
			notch = n
			Sfx.play("tick", 0.7 + lever * 0.6, 0.05, -6.0)


func mg_process(delta: float) -> void:
	if not dragging:
		lever = move_toward(lever, 0.0, delta * 2.2)   # spring back
	var open := lever > 0.92
	hatch = move_toward(hatch, 1.0 if open else 0.0, delta * 5.0)
	var hatch_body := world.get_node("Hatch") as StaticBody2D
	var shape := hatch_body.get_child(0) as CollisionShape2D
	shape.set_deferred("disabled", hatch > 0.5)
	if open:
		rumble_t -= delta
		if rumble_t <= 0.0:
			rumble_t = 0.25
			Sfx.play("rumble", randf_range(0.9, 1.1), 0.0, -4.0)
			impact(3.0)
			Juice.vibrate(25)
		emptied += delta
	var remaining := 0
	for b in bodies:
		if is_instance_valid(b) and b.position.y < CONTENT_RECT.size.y + 40:
			remaining += 1
	world.queue_redraw()
	if remaining == 0 or (emptied > 4.0 and remaining <= 1):
		complete()


func _draw_trash() -> void:
	for b in bodies:
		if not is_instance_valid(b):
			continue
		var col: Color = b.get_meta("col")
		var sz: Vector2 = b.get_meta("size")
		world.draw_set_transform(b.position, b.rotation, Vector2.ONE)
		if b.get_meta("round"):
			world.draw_circle(Vector2.ZERO, sz.x * 0.5, col.darkened(0.3))
			world.draw_circle(Vector2(-2, -2), sz.x * 0.4, col)
		else:
			world.draw_rect(Rect2(-sz * 0.5, sz), col.darkened(0.3))
			world.draw_rect(Rect2(-sz * 0.5 + Vector2(2, 2), sz - Vector2(6, 6)), col)
	world.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# hatch doors swing open
	var hw := BIN.size.x * 0.5
	var ang := hatch * 1.3
	var l0 := Vector2(BIN.position.x, BIN.end.y)
	var r0 := Vector2(BIN.end.x, BIN.end.y)
	world.draw_line(l0, l0 + Vector2(cos(ang), sin(ang)) * hw, Color("ffb300"), 10)
	world.draw_line(r0, r0 + Vector2(-cos(ang), sin(ang)) * hw, Color("ffb300"), 10)


func mg_draw(ci: Control) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, CONTENT_RECT.size), Color("1d2436"))
	# chute below
	ci.draw_rect(Rect2(BIN.position.x, BIN.end.y, BIN.size.x, 60), Color("0b0f19"))
	# bin back
	ci.draw_style_box(_box(Color("39445c"), 8), BIN.grow(12))
	ci.draw_rect(BIN, Color("232b3f"))
	for k in 6:
		ci.draw_line(Vector2(BIN.position.x, BIN.position.y + k * 50), Vector2(BIN.end.x, BIN.position.y + k * 50), Color(1, 1, 1, 0.04), 2)
	# lever track
	ci.draw_style_box(_box(Color("0b0f19"), 14), Rect2(LEVER_X - 16, LEVER_TOP - 20, 32, LEVER_BOTTOM - LEVER_TOP + 40))
	ci.draw_line(Vector2(LEVER_X, LEVER_TOP), Vector2(LEVER_X, LEVER_BOTTOM), Color("333c52"), 8)
	var h := _lever_handle()
	ci.draw_line(Vector2(LEVER_X + 50, (LEVER_TOP + LEVER_BOTTOM) * 0.5), h, Color("9aa6bb"), 12)
	ci.draw_circle(Vector2(LEVER_X + 50, (LEVER_TOP + LEVER_BOTTOM) * 0.5), 14, Color("5d6b82"))
	ci.draw_circle(h, 30, Color("8a1d22"))
	ci.draw_circle(h + Vector2(0, -3), 26, Color("e0444e"))
	ci.draw_circle(h + Vector2(-8, -11), 7, Color(1, 1, 1, 0.5))
	glow_light(ci, Vector2(LEVER_X, LEVER_BOTTOM + 40), Color("57e07a"), lever > 0.92, 9)
	if lever < 0.1 and emptied == 0.0:
		text(ci, Vector2(LEVER_X, LEVER_TOP - 30), "PULL DOWN", 18, Color("cfe3ff"))
