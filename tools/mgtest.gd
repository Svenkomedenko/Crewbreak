extends Node
## Drives every mini-game with real (synthetic) mouse/keyboard input and checks
## that each one can be completed. Run with a display to get screenshots:
##   xvfb-run godot --rendering-driver opengl3 res://tools/mgtest.tscn -- out=/tmp/shots
## Headless also works (no screenshots).

var game: Match
var out_dir := ""
var results := {}
var mg: Minigame
var completed := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out_dir = arg.substr(4)
	Settings.reset_match_settings()
	Settings.set_value("players", 4)
	Settings.set_value("impostors", 1)
	Settings.set_value("my_role", 1)
	Settings.set_value("kill_cooldown", 60)
	Settings.set_value("api_key", "")
	game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	_run()


var hold_sabotage := true


func _process(_d: float) -> void:
	# Keep impostor bots from sabotaging or killing during the test.
	if game and is_instance_valid(game) and hold_sabotage and game.sabotage.cooldown < 500.0 and not game.sabotage.has_major():
		game.sabotage.cooldown = 999.0
	if game and is_instance_valid(game):
		for a in game.actors:
			if a.is_bot:
				a.kill_cooldown = maxf(a.kill_cooldown, 100.0)


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _g(p: Vector2) -> Vector2:
	return mg.content.get_global_transform_with_canvas() * p


func _mouse_button(p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = _g(p)
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	Input.parse_input_event(e)
	await get_tree().process_frame


func _move(p: Vector2, held := true) -> void:
	var e := InputEventMouseMotion.new()
	e.position = _g(p)
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(e)
	await get_tree().process_frame


func _click(p: Vector2) -> void:
	await _move(p, false)
	await _mouse_button(p, true)
	await _mouse_button(p, false)


func _drag(a: Vector2, b: Vector2, t: float, release := true) -> void:
	await _move(a, false)
	await _mouse_button(a, true)
	var steps := maxi(4, int(t * 15.0))
	for k in steps:
		await _move(a.lerp(b, float(k + 1) / steps))
		await get_tree().create_timer(t / steps).timeout
	if release:
		await _mouse_button(b, false)


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await get_tree().process_frame


func _shot(name: String) -> void:
	if out_dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir + "/mg_" + name + ".png")


func _open(scene_key: String, params: Dictionary) -> void:
	completed = false
	mg = game._open_minigame(TaskSystem.SCENES[scene_key], params)
	mg.completed.connect(func(): completed = true)
	await _wait(0.6)


func _finish(name: String) -> void:
	await _wait(0.25)
	await _shot(name + "_done")
	results[name] = completed
	print("MGTEST %s %s" % [name, "OK" if completed else "FAILED"])
	await _wait(1.6)
	if is_instance_valid(mg):
		mg.close(true)
	await _wait(0.2)


func _run() -> void:
	await _wait(5.0)  # role reveal
	game.state = "play"
	for a in game.actors:
		if a.is_bot:
			a.kill_cooldown = 999.0
	var task := {"def": "x", "name": "x", "steps": [], "step": 0, "done": false, "fake": true}

	# Fix Wiring
	await _open("fix_wiring", {"task": task, "step": 0})
	await _shot("fix_wiring")
	for c in 4:
		var ls: int = mg.left_order.find(c)
		var rs: int = mg.right_order.find(c)
		await _drag(mg._left_pos(ls), mg._right_pos(rs) + Vector2(-10, 6), 0.3)
		await _wait(0.15)
		if c == 1:
			await _shot("fix_wiring_mid")
	await _finish("fix_wiring")

	# Swipe Card
	await _open("swipe_card", {"task": task, "step": 0})
	await _click(mg.card_pos)
	await _wait(0.7)
	await _shot("swipe_card")
	await _drag(mg.card_pos, Vector2(mg.END_X + 30, mg.SLOT_Y + 40), 0.5)
	await _finish("swipe_card")

	# Unlock Manifolds
	await _open("unlock_manifolds", {"task": task, "step": 0})
	await _shot("unlock_manifolds")
	for n in range(1, 11):
		await _click(mg._rect(mg.numbers.find(n)).get_center())
		await _wait(0.08)
	await _finish("unlock_manifolds")

	# Fuel Engines
	await _open("fuel_engines", {"task": task, "step": 0})
	await _move(mg._button_rect().get_center(), false)
	await _mouse_button(mg._button_rect().get_center(), true)
	await _wait(2.5)
	await _shot("fuel_engines")
	await _wait(3.6)
	await _mouse_button(mg._button_rect().get_center(), false)
	await _finish("fuel_engines")

	# Empty Garbage
	await _open("empty_garbage", {"task": task, "step": 0})
	await _shot("empty_garbage")
	var h: Vector2 = mg._lever_handle()
	for k in 3:
		await _drag(h, Vector2(h.x, mg.LEVER_BOTTOM + 40), 0.25, false)
		h = mg._lever_handle()
	await _wait(1.0)
	await _shot("empty_garbage_mid")
	var t0 := 0.0
	while not completed and t0 < 8.0:
		await _move(Vector2(h.x, mg.LEVER_BOTTOM + 40))
		await _wait(0.1)
		t0 += 0.1
	await _mouse_button(Vector2(h.x, mg.LEVER_BOTTOM + 40), false)
	await _finish("empty_garbage")

	# Clean Asteroids
	await _open("clean_asteroids", {"task": task, "step": 0})
	var tries := 0
	while not completed and tries < 400:
		tries += 1
		var best: Dictionary = {}
		for r in mg.rocks:
			var rp: Vector2 = r["pos"]
			if rp.x > 20 and rp.x < 560 and rp.y > 20 and rp.y < 370:
				best = r
				break
		if not best.is_empty():
			await _click(best["pos"] + best["vel"] * 0.02)
		await _wait(0.05)
		if mg.score == 8:
			await _shot("clean_asteroids")
	await _finish("clean_asteroids")

	# Clear O2
	await _open("clear_o2", {"task": task, "step": 0})
	await _shot("clear_o2")
	var attempts := 0
	while not completed and attempts < 20:
		attempts += 1
		for k in mg.leaves.size():
			if mg.leaves[k]["gone"]:
				continue
			var lp: Vector2 = mg.leaves[k]["pos"]
			await _drag(lp, Vector2(lp.x - 160, mg.VENT.get_center().y), 0.12)
			await _wait(0.5)
			break
	await _wait(1.0)
	await _finish("clear_o2")

	# Calibrate
	await _open("calibrate", {"task": task, "step": 0})
	await _shot("calibrate")
	for k in 3:
		var guard := 0.0
		while absf(angle_difference(mg.angles[k] + mg.speeds[k] * 0.06, mg.targets[k])) > 0.12 and guard < 6.0:
			await get_tree().process_frame
			guard += get_process_delta_time()
		await _click(mg._button_rect(k).get_center())
		await _wait(0.2)
	await _finish("calibrate")

	# Align Engine
	await _open("align_engine", {"task": task, "step": 0})
	await _shot("align_engine")
	await _drag(Vector2(mg.TRACK_X, mg.value), Vector2(mg.TRACK_X, mg.target), 0.5)
	await _wait(0.5)
	await _finish("align_engine")

	# Chart Course
	await _open("chart_course", {"task": task, "step": 0})
	await _shot("chart_course")
	await _move(mg.points[0], false)
	await _mouse_button(mg.points[0], true)
	for k in range(1, mg.points.size()):
		var a: Vector2 = mg.points[k - 1]
		var b: Vector2 = mg.points[k]
		for s in 12:
			await _move(a.lerp(b, (s + 1) / 12.0))
			await _wait(0.016)
	await _mouse_button(mg.points[-1], false)
	await _finish("chart_course")

	# Download + Upload
	await _open("download_data", {"task": task, "step": 0})
	await _click(mg._button_rect().get_center())
	await _wait(3.0)
	await _shot("download_data")
	await _wait(5.0)
	await _finish("download_data")
	await _open("download_data", {"task": task, "step": 1})
	await _click(mg._button_rect().get_center())
	await _wait(8.0)
	await _finish("upload_data")

	# Submit Scan
	await _open("submit_scan", {"task": task, "step": 0})
	await _wait(4.0)
	await _shot("submit_scan")
	await _wait(4.5)
	await _finish("submit_scan")

	# Sabotages
	var imp: Actor = null
	for a in game.actors:
		if a.is_impostor:
			imp = a
	game.sabotage.clear_all()
	game.sabotage.cooldown = 0.0
	game.sabotage.trigger("lights", imp)
	await _open("fix_lights", {"kind": "lights", "index": 0})
	await _shot("fix_lights")
	for k in 5:
		if not mg.sw[k]:
			await _click(mg._rect(k).get_center())
			await _wait(0.1)
	await _finish("fix_lights")

	game.sabotage.clear_all()
	game.sabotage.cooldown = 0.0
	game.sabotage.trigger("o2", imp)
	for idx in 2:
		await _open("o2_keypad", {"kind": "o2", "index": idx})
		if idx == 0:
			await _shot("o2_keypad")
		for ch in game.sabotage.o2_code:
			await _key(KEY_0 + int(ch))
			await _wait(0.05)
		await _key(KEY_ENTER)
		await _finish("o2_keypad_%d" % idx)
	print("MGTEST o2_fixed=%s" % str(not game.sabotage.active.has("o2")))

	game.sabotage.clear_all()
	game.sabotage.cooldown = 0.0
	game.sabotage.trigger("reactor", imp)
	await _open("reactor", {"kind": "reactor", "index": 0})
	await _move(mg._pad().get_center(), false)
	await _mouse_button(mg._pad().get_center(), true)
	await _wait(0.5)
	await _shot("reactor")
	for k in 120:
		game.sabotage.human_holding[1] = true
		await get_tree().process_frame
		if completed:
			break
	await _mouse_button(mg._pad().get_center(), false)
	await _finish("reactor")

	var failed := 0
	for k in results.keys():
		if not results[k]:
			failed += 1
	print("MGTEST_DONE failed=%d of %d" % [failed, results.size()])
	get_tree().quit(failed)
