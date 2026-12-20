extends Minigame
## Fix Wiring: drag each wire to the terminal of the same colour.
## Wires sag with a bezier curve while dragged, snap magnetically to
## terminals, spark + click on connect and light the bulb above the terminal.

const COLORS := [Color("ff3b3b"), Color("3b8bff"), Color("ffd83b"), Color("e04bff")]
const SNAP := 48.0

var left_order: Array = []
var right_order: Array = []
var connected := [false, false, false, false]
var dragging := -1
var drag_pos := Vector2.ZERO
var drag_vis := Vector2.ZERO
var bulb_glow := [0.0, 0.0, 0.0, 0.0]
var springs: Dictionary = {}  # wire idx -> current end pos (springing back)
var steps := 0


func mg_ready() -> void:
	title_text = "Fix Wiring"
	left_order = [0, 1, 2, 3]
	right_order = [0, 1, 2, 3]
	left_order.shuffle()
	right_order.shuffle()


func _left_pos(slot: int) -> Vector2:
	return Vector2(40, 90 + slot * 80)


func _right_pos(slot: int) -> Vector2:
	return Vector2(540, 90 + slot * 80)


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			for slot in 4:
				var c: int = left_order[slot]
				if not connected[c] and pos.distance_to(_left_pos(slot)) < 40.0:
					dragging = c
					drag_pos = pos
					drag_vis = _left_pos(slot)
					springs.erase(c)
					Sfx.play("tick", 1.2)
					return
		elif dragging >= 0:
			_release()
	elif event is InputEventMouseMotion and dragging >= 0:
		drag_pos = pos


func _snap_target(p: Vector2) -> int:
	for slot in 4:
		if p.distance_to(_right_pos(slot)) < SNAP:
			return slot
	return -1


func _release() -> void:
	var c := dragging
	dragging = -1
	var slot := _snap_target(drag_vis)
	if slot >= 0 and right_order[slot] == c:
		connected[c] = true
		bulb_glow[slot] = 1.0
		steps += 1
		Sfx.play("connect", 1.0 + steps * 0.08)
		Sfx.play_step(steps * 2, "blip")
		burst(_right_pos(slot), Color(1, 0.9, 0.4), 22, 260, 500, 4)
		burst(_right_pos(slot), COLORS[c], 10, 160, 300, 3)
		Sfx.play("spark")
		impact(5)
		Juice.vibrate(25)
		if not connected.has(false):
			complete()
	else:
		if slot >= 0:
			fail(true)
			burst(_right_pos(slot), Color(1, 0.3, 0.3), 8, 120, 200, 3)
		else:
			Sfx.play("tick", 0.7)
		springs[c] = drag_vis


func mg_process(delta: float) -> void:
	if dragging >= 0:
		var target := drag_pos
		var slot := _snap_target(drag_pos)
		if slot >= 0:
			target = drag_vis.lerp(_right_pos(slot), 0.6)  # magnetic pull
			target = _right_pos(slot) if drag_pos.distance_to(_right_pos(slot)) < SNAP * 0.7 else target
		drag_vis = drag_vis.lerp(target, clampf(delta * 22.0, 0.0, 1.0))
	for c in springs.keys():
		var slot := left_order.find(c)
		springs[c] = springs[c].lerp(_left_pos(slot), clampf(delta * 10.0, 0.0, 1.0))
		if springs[c].distance_to(_left_pos(slot)) < 2.0:
			springs.erase(c)
	for k in 4:
		bulb_glow[k] = maxf(0.0, bulb_glow[k] - delta * 1.5)


func _wire(ci: Control, a: Vector2, b: Vector2, col: Color) -> void:
	var dist := a.distance_to(b)
	var sag := minf(90.0, dist * 0.25)
	var c1 := a + Vector2(dist * 0.3, sag)
	var c2 := b + Vector2(-dist * 0.3, sag)
	var pts := PackedVector2Array()
	for k in 25:
		var t := k / 24.0
		var p := a.bezier_interpolate(c1, c2, b, t)
		pts.append(p)
	ci.draw_polyline(pts, col.darkened(0.5), 16.0, true)
	ci.draw_polyline(pts, col, 11.0, true)
	var hl := PackedVector2Array()
	for p in pts:
		hl.append(p + Vector2(0, -3))
	ci.draw_polyline(hl, Color(1, 1, 1, 0.35), 3.0, true)


func mg_draw(ci: Control) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, CONTENT_RECT.size), Color("232b3f"))
	for k in 6:
		ci.draw_line(Vector2(0, 30 + k * 66), Vector2(CONTENT_RECT.size.x, 30 + k * 66), Color(1, 1, 1, 0.03), 2.0)
	# terminals
	for slot in 4:
		var lc: Color = COLORS[left_order[slot]]
		var rc: Color = COLORS[right_order[slot]]
		ci.draw_rect(Rect2(_left_pos(slot) - Vector2(40, 16), Vector2(34, 32)), lc.darkened(0.3))
		ci.draw_rect(Rect2(_right_pos(slot) + Vector2(6, -16), Vector2(34, 32)), rc.darkened(0.3))
		ci.draw_circle(_right_pos(slot), 14, Color("11151f"))
		ci.draw_circle(_right_pos(slot), 10, rc)
		# bulb above each terminal
		var bp := _right_pos(slot) + Vector2(0, -32)
		var on: bool = connected[right_order[slot]]
		ci.draw_circle(bp, 9, rc if on else Color("3a4152"))
		if on:
			ci.draw_circle(bp, 20 + 14 * bulb_glow[slot], Color(rc, 0.25 + 0.3 * bulb_glow[slot]))
			ci.draw_circle(bp - Vector2(3, 3), 3, Color(1, 1, 1, 0.8))
		if dragging >= 0 and _snap_target(drag_vis) == slot:
			ci.draw_arc(_right_pos(slot), 22, 0, TAU, 24, Color(1, 1, 1, 0.6), 3.0)
	# wires
	for slot in 4:
		var c: int = left_order[slot]
		var start := _left_pos(slot)
		var end := start + Vector2(20, 0)
		if connected[c]:
			end = _right_pos(right_order.find(c))
		elif c == dragging:
			end = drag_vis
		elif springs.has(c):
			end = springs[c]
		_wire(ci, start, end, COLORS[c])
		ci.draw_circle(end, 9, COLORS[c].lightened(0.2))
	text(ci, Vector2(290, 30), "Connect the matching colours", 18, Color(0.75, 0.82, 1.0))
