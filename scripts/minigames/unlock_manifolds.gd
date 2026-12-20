extends Minigame
## Unlock Manifolds: press 1..10 in order. Chunky buttons press down
## physically; each correct number plays a higher tone; a wrong press resets
## everything with a buzz and a quick shake.

var numbers: Array = []
var next := 1
var press := []      # per button press depth 0..1
var lit := []        # per button lit (already pressed correctly)
var hover := -1


func mg_ready() -> void:
	title_text = "Unlock Manifolds"
	for k in 10:
		numbers.append(k + 1)
		press.append(0.0)
		lit.append(false)
	numbers.shuffle()


func _rect(k: int) -> Rect2:
	var col := k % 5
	var row := k / 5
	return Rect2(30 + col * 106, 90 + row * 130, 96, 110)


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseMotion:
		hover = -1
		for k in 10:
			if _rect(k).has_point(pos):
				hover = k
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for k in 10:
			if _rect(k).has_point(pos):
				_press(k)
				return


func _press(k: int) -> void:
	press[k] = 1.0
	if lit[k]:
		Sfx.play("tick", 0.8)
		return
	if numbers[k] == next:
		lit[k] = true
		Sfx.play_step(next, "blip")
		Sfx.play("clunk", 1.4, 0.05, -8.0)
		burst(_rect(k).get_center(), Color("6dd3ff"), 10, 160, 200, 3)
		Juice.vibrate(15)
		next += 1
		if next > 10:
			complete()
	else:
		fail()
		next = 1
		for j in 10:
			lit[j] = false
			press[j] = 0.6


func mg_process(delta: float) -> void:
	for k in 10:
		var target := 0.55 if lit[k] else 0.0
		press[k] = move_toward(press[k], target, delta * 4.0)


func mg_draw(ci: Control) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, CONTENT_RECT.size), Color("1d2436"))
	text(ci, Vector2(290, 44), "Press the numbers in order: %d / 10" % (next - 1), 20, Color("cfe3ff"))
	for k in 10:
		var r := _rect(k)
		var depth: float = press[k] * 12.0
		# base
		ci.draw_style_box(_box(Color("0c101a"), 14), r.grow(4))
		ci.draw_style_box(_box(Color("2c3550"), 14), Rect2(r.position + Vector2(0, 14), r.size - Vector2(0, 14)))
		# cap (moves down when pressed)
		var cap := Rect2(r.position + Vector2(0, depth), r.size - Vector2(0, 14))
		var col := Color("4aa8ff") if lit[k] else (Color("8996b5") if hover == k else Color("7684a6"))
		ci.draw_style_box(_box(col.darkened(0.3), 14), cap.grow_individual(0, 0, 0, 6))
		ci.draw_style_box(_box(col, 14), cap)
		ci.draw_rect(Rect2(cap.position + Vector2(10, 6), Vector2(cap.size.x - 20, 6)), Color(1, 1, 1, 0.25))
		text(ci, cap.get_center() + Vector2(0, 14), str(numbers[k]), 40, Color.WHITE if not lit[k] else Color("e9f6ff"))
		if lit[k]:
			ci.draw_circle(cap.get_center(), 50, Color(0.3, 0.7, 1.0, 0.12))
