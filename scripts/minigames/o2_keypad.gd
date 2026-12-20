extends Minigame
## Oxygen depletion (sabotage): read the code from the sticky note and type
## it on the keypad. Both oxygen keypads must be fixed.

var idx := 0
var typed := ""
var key_press := {}
var ok_flash := 0.0


func mg_ready() -> void:
	title_text = "Oxygen Keypad"
	idx = int(params.get("index", 0))


func _key_rect(k: int) -> Rect2:
	# 1-9, then X 0 OK
	var col := k % 3
	var row := k / 3
	return Rect2(300 + col * 86, 20 + row * 88, 78, 80)


func _key_label(k: int) -> String:
	if k < 9:
		return str(k + 1)
	return ["X", "0", "OK"][k - 9]


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for k in 12:
			if _key_rect(k).has_point(pos):
				_press(k)
				return


func _unhandled_key_input(event: InputEvent) -> void:
	if done or not (event is InputEventKey) or not event.pressed:
		return
	var kc: int = event.keycode
	if kc >= KEY_0 and kc <= KEY_9:
		var d := kc - KEY_0
		_press(9 + 1 if d == 0 else d - 1)
	elif kc >= KEY_KP_0 and kc <= KEY_KP_9:
		var d2 := kc - KEY_KP_0
		_press(10 if d2 == 0 else d2 - 1)
	elif kc == KEY_BACKSPACE:
		_press(9)
	elif kc == KEY_ENTER or kc == KEY_KP_ENTER:
		_press(11)


func _press(k: int) -> void:
	key_press[k] = 1.0
	var label := _key_label(k)
	if label == "X":
		typed = ""
		Sfx.play("beep_bad", 1.2, 0.0, -6.0)
	elif label == "OK":
		var code: String = game.sabotage.o2_code if game else "00000"
		if typed == code:
			ok_flash = 1.0
			Sfx.play("beep_ok", 1.3)
			complete()
		else:
			typed = ""
			fail(true)
	elif typed.length() < 5:
		typed += label
		Sfx.play_step(typed.length(), "beep_ok")
		Juice.vibrate(10)


func mg_process(delta: float) -> void:
	for k in key_press.keys():
		key_press[k] = move_toward(key_press[k], 0.0, delta * 6.0)
	if game:
		var o2: Dictionary = game.sabotage.active.get("o2", {})
		if o2.is_empty() or o2["fixed"][idx]:
			if not done:
				close()


func mg_draw(ci: Control) -> void:
	var sz := CONTENT_RECT.size
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color("1d2436"))
	# sticky note with the code
	var code: String = game.sabotage.o2_code if game else "00000"
	ci.draw_set_transform(Vector2(140, 110), -0.08, Vector2.ONE)
	ci.draw_rect(Rect2(-100, -70, 200, 140), Color(0, 0, 0, 0.3))
	ci.draw_rect(Rect2(-104, -76, 200, 140), Color("ffe26b"))
	text(ci, Vector2(-4, -36), "TODAY'S CODE", 16, Color("6b5a10"))
	text(ci, Vector2(-4, 20), code, 40, Color("3a2f05"))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# display
	var disp := Rect2(30, 240, 230, 70)
	ci.draw_style_box(_box(Color("06100f"), 10), disp)
	var shown := typed + "_".repeat(5 - typed.length())
	text(ci, disp.get_center() + Vector2(0, 14), " ".join(shown.split("")), 34, Color(0.5, 1, 0.7) if ok_flash == 0.0 else Color("57e07a"))
	if game:
		var left := game.sabotage.critical_time_left()
		text(ci, Vector2(145, 350), "O2 DEPLETED IN %ds" % int(ceil(left)), 18, Color("ff8080"))
	for k in 12:
		var r := _key_rect(k)
		var p: float = key_press.get(k, 0.0)
		var rr := Rect2(r.position + Vector2(0, p * 5), r.size)
		var label := _key_label(k)
		var col := Color("7684a6")
		if label == "OK":
			col = Color("2f9e57")
		elif label == "X":
			col = Color("c0393f")
		ci.draw_style_box(_box(Color("0b0f19"), 12), r.grow(3))
		ci.draw_style_box(_box(col, 12), rr)
		text(ci, rr.get_center() + Vector2(0, 11), label, 30, Color.WHITE)
