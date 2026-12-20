extends Minigame
## Clear O2 Filter: flick the leaves into the vent on the left. Leaves have
## velocity and friction; the vent sucks them in when they get close, with a
## whoosh and a spinning fan.

const VENT := Rect2(0, 70, 70, 250)

var leaves: Array = []   # {pos, vel, rot, spin, col, gone}
var held := -1
var last_pos := Vector2.ZERO
var drag_vel := Vector2.ZERO
var fan := 0.0
var fan_speed := 2.0
var cleared := 0


func mg_ready() -> void:
	title_text = "Clear O2 Filter"
	for k in 7:
		leaves.append({
			"pos": Vector2(randf_range(200, 530), randf_range(50, 340)),
			"vel": Vector2.ZERO, "rot": randf() * TAU, "spin": 0.0,
			"col": Color("4caf50").lerp(Color("9ccc65"), randf()), "gone": false,
		})


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			for k in range(leaves.size() - 1, -1, -1):
				var l: Dictionary = leaves[k]
				if not l["gone"] and pos.distance_to(l["pos"]) < 34:
					held = k
					last_pos = pos
					drag_vel = Vector2.ZERO
					Sfx.play("tick", 1.6, 0.1, -8.0)
					return
		elif held >= 0:
			var l: Dictionary = leaves[held]
			l["vel"] = drag_vel.limit_length(1400)
			l["spin"] = clampf(drag_vel.x * 0.01, -10, 10)
			if drag_vel.length() > 300:
				Sfx.play("whoosh", randf_range(1.2, 1.6), 0.05, -6.0)
			held = -1
	if event is InputEventMouseMotion and held >= 0:
		var l: Dictionary = leaves[held]
		var dt := maxf(get_process_delta_time(), 0.001)
		drag_vel = drag_vel.lerp((pos - last_pos) / dt, 0.5)
		l["pos"] = pos
		last_pos = pos


func mg_process(delta: float) -> void:
	fan += fan_speed * delta
	fan_speed = move_toward(fan_speed, 2.0, delta * 6.0)
	var mouth := Vector2(30, VENT.get_center().y)
	for k in leaves.size():
		var l: Dictionary = leaves[k]
		if l["gone"] or k == held:
			continue
		var to_vent: Vector2 = mouth - l["pos"]
		if to_vent.length() < 230:
			l["vel"] += to_vent.normalized() * 1100.0 * delta   # suction
		l["pos"] += l["vel"] * delta
		l["vel"] *= pow(0.12, delta)
		l["rot"] += l["spin"] * delta
		l["spin"] *= pow(0.3, delta)
		# bounce off screen edges (except the vent opening)
		if l["pos"].x > 560:
			l["pos"].x = 560
			l["vel"].x *= -0.5
		if l["pos"].y < 20 or l["pos"].y > 370:
			l["pos"].y = clampf(l["pos"].y, 20, 370)
			l["vel"].y *= -0.5
		if l["pos"].x < 70:
			if VENT.has_point(l["pos"]) or l["pos"].x < 40:
				if l["pos"].y > VENT.position.y and l["pos"].y < VENT.end.y:
					_suck(k)
				else:
					l["pos"].x = 70
					l["vel"].x *= -0.5


func _suck(k: int) -> void:
	var l: Dictionary = leaves[k]
	l["gone"] = true
	cleared += 1
	fan_speed = 18.0
	Sfx.play("whoosh", 0.8 + cleared * 0.08)
	Sfx.play_step(cleared, "pop")
	Juice.vibrate(20)
	burst(Vector2(40, l["pos"].y), l["col"], 10, 150, 0, 4, 0.4)
	if cleared >= leaves.size():
		complete()


func mg_draw(ci: Control) -> void:
	var sz := CONTENT_RECT.size
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color("2a3448"))
	# filter mesh
	for k in 30:
		ci.draw_line(Vector2(80 + k * 18, 0), Vector2(80 + k * 18, sz.y), Color(1, 1, 1, 0.04), 2)
	for k in 22:
		ci.draw_line(Vector2(80, k * 18), Vector2(sz.x, k * 18), Color(1, 1, 1, 0.04), 2)
	# vent with spinning fan
	ci.draw_style_box(_box(Color("10141e"), 12), VENT)
	var c := Vector2(34, VENT.get_center().y)
	for k in 4:
		var a := fan + k * TAU / 4.0
		var p1 := c + Vector2(cos(a), sin(a)) * 60
		var p2 := c + Vector2(cos(a + 0.5), sin(a + 0.5)) * 56
		ci.draw_colored_polygon(PackedVector2Array([c, p1, p2]), Color("4d5a72"))
	ci.draw_circle(c, 12, Color("6d7a94"))
	for k in 6:
		ci.draw_line(Vector2(0, VENT.position.y + 14 + k * 34), Vector2(70, VENT.position.y + 14 + k * 34), Color("1d2333"), 5)
	text(ci, Vector2(120, VENT.end.y + 40), "<<< VENT", 18, Color(1, 1, 1, 0.4))
	for l in leaves:
		if l["gone"]:
			continue
		_leaf(ci, l["pos"], l["rot"], l["col"])


func _leaf(ci: CanvasItem, p: Vector2, rot: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 16:
		var t := TAU * k / 16.0
		pts.append(p + Vector2(cos(t) * 28, sin(t) * 13 * (1.0 - 0.3 * cos(t))).rotated(rot))
	ci.draw_colored_polygon(pts, col.darkened(0.25))
	var inner := PackedVector2Array()
	for q in pts:
		inner.append(p + (q - p) * 0.85)
	ci.draw_colored_polygon(inner, col)
	ci.draw_line(p + Vector2(-30, 0).rotated(rot), p + Vector2(26, 0).rotated(rot), col.darkened(0.4), 2)
