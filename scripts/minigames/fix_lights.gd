extends Minigame
## Fix Lights (sabotage): flip all five breaker switches up. Each switch
## snaps with a clack and its lamp turns green; flipping one the wrong way
## turns it red again.

var sw: Array = []
var bounce: Array = []


func mg_ready() -> void:
	title_text = "Fix Lights"
	for k in 5:
		sw.append(randf() < 0.35)
		bounce.append(0.0)
	if not sw.has(false):
		sw[randi() % 5] = false


func _rect(k: int) -> Rect2:
	return Rect2(40 + k * 106, 120, 80, 180)


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for k in 5:
			if _rect(k).has_point(pos):
				sw[k] = not sw[k]
				bounce[k] = 1.0
				Sfx.play("clunk", 1.5 if sw[k] else 1.1, 0.06)
				Juice.vibrate(15)
				if sw[k]:
					burst(_rect(k).get_center() + Vector2(0, -110), Color("57e07a"), 8, 120, 0, 3, 0.4)
				if not sw.has(false):
					complete()


func mg_process(delta: float) -> void:
	if game and not game.sabotage.active.has("lights") and not done:
		close()
		return
	for k in 5:
		bounce[k] = move_toward(bounce[k], 0.0, delta * 5.0)


func mg_draw(ci: Control) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, CONTENT_RECT.size), Color("1a1f2b"))
	var on_count := sw.count(true)
	text(ci, Vector2(290, 50), "Breakers: %d / 5" % on_count, 22, Color("ffd84a"))
	for k in 5:
		var r := _rect(k)
		glow_light(ci, r.get_center() + Vector2(0, -122), Color("57e07a") if sw[k] else Color("ff5050"), true, 10)
		ci.draw_style_box(_box(Color("0b0f19"), 12), r.grow(6))
		ci.draw_style_box(_box(Color("2c3550"), 10), r)
		var up: bool = sw[k]
		var b: float = bounce[k] * 10.0
		var hy := r.position.y + (30.0 - b if up else r.size.y - 80.0 + b)
		var h := Rect2(r.position.x + 10, hy, r.size.x - 20, 50)
		ci.draw_style_box(_box(Color("c5cede") if up else Color("7d8ba3"), 8), h)
		ci.draw_rect(Rect2(h.position + Vector2(8, 8), Vector2(h.size.x - 16, 5)), Color(1, 1, 1, 0.4))
		text(ci, Vector2(r.get_center().x, r.end.y + 34), "ON" if up else "OFF", 18, Color("57e07a") if up else Color("ff8080"))
