extends Minigame
## Calibrate Distributor: three spinning dials. Press each dial's button when
## its pointer lines up with the target notch. A perfect stop glows and chimes;
## a miss buzzes softly and keeps the dial spinning.

const TOL := 0.36   # radians

var angles := [0.0, 0.0, 0.0]
var speeds := [2.4, 3.1, 3.8]
var targets := [0.0, 0.0, 0.0]
var locked := [false, false, false]
var glow := [0.0, 0.0, 0.0]
var current := 0
var cols := [Color("ffd84a"), Color("4dd2ff"), Color("c77dff")]


func mg_ready() -> void:
	title_text = "Calibrate Distributor"
	for k in 3:
		angles[k] = randf() * TAU
		targets[k] = randf() * TAU
		if randf() < 0.5:
			speeds[k] *= -1.0


func _dial_center(k: int) -> Vector2:
	return Vector2(110 + k * 180, 160)


func _button_rect(k: int) -> Rect2:
	return Rect2(_dial_center(k) + Vector2(-60, 110), Vector2(120, 60))


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for k in 3:
			if _button_rect(k).has_point(pos):
				_try(k)


func _try(k: int) -> void:
	if locked[k]:
		return
	if k != current:
		fail(true)
		return
	var diff := absf(angle_difference(angles[k], targets[k]))
	if diff < TOL:
		locked[k] = true
		angles[k] = targets[k]
		glow[k] = 1.0
		current += 1
		Sfx.play("clunk")
		Sfx.play_step(current * 2, "chime")
		burst(_dial_center(k), cols[k], 20, 240, 0, 5, 0.5)
		impact(3)
		Juice.vibrate(30)
		if current >= 3:
			complete()
	else:
		fail(true)


func mg_process(delta: float) -> void:
	for k in 3:
		if not locked[k]:
			angles[k] = wrapf(angles[k] + speeds[k] * delta, 0.0, TAU)
		glow[k] = move_toward(glow[k], 0.35 if locked[k] else 0.0, delta)


func mg_draw(ci: Control) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, CONTENT_RECT.size), Color("1d2436"))
	for k in 3:
		var c := _dial_center(k)
		var col: Color = cols[k]
		if glow[k] > 0.0:
			ci.draw_circle(c, 100, Color(col, glow[k] * 0.4))
		ci.draw_circle(c, 82, Color("0b0f19"))
		ci.draw_circle(c, 76, Color("2c3550"))
		# target notch
		var ta: float = targets[k]
		ci.draw_arc(c, 66, ta - TOL, ta + TOL, 12, Color(col, 0.85), 12)
		for j in 12:
			var a := TAU * j / 12.0
			ci.draw_line(c + Vector2(cos(a), sin(a)) * 50, c + Vector2(cos(a), sin(a)) * 58, Color(1, 1, 1, 0.2), 2)
		var aa: float = angles[k]
		ci.draw_line(c, c + Vector2(cos(aa), sin(aa)) * 70, Color.WHITE if not locked[k] else col, 6, true)
		ci.draw_circle(c, 12, Color("9aa6bb"))
		glow_light(ci, c + Vector2(0, -98), col, locked[k], 8)
		var br := _button_rect(k)
		var active := k == current
		ci.draw_style_box(_box(Color("0b0f19"), 14), br.grow(4))
		ci.draw_style_box(_box(col if active else col.darkened(0.6), 14), br)
		text(ci, br.get_center() + Vector2(0, 8), "LOCKED" if locked[k] else "STOP", 22, Color.WHITE if active or locked[k] else Color(1, 1, 1, 0.4))
