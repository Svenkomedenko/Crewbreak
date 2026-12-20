extends Node
## Visual test of a meeting: emergency meeting, player chat, voting, ejection
## and the end screen. Screenshots go to out=<dir> when run with a display.

var game: Match
var out_dir := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out_dir = arg.substr(4)
	Settings.reset_match_settings()
	Settings.set_value("players", 8)
	Settings.set_value("impostors", 1)
	Settings.set_value("my_role", 1)
	Settings.set_value("discussion_time", 15)
	Settings.set_value("voting_time", 15)
	Settings.set_value("api_key", "")
	game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	_run()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _shot(n: String) -> void:
	if out_dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir + "/mt_" + n + ".png")


func _run() -> void:
	await _wait(5.5)
	await _wait(6.0)
	await _shot("world")
	game.call_emergency(game.player)
	await _wait(1.0)
	await _shot("splash")
	while game.meeting_ui.phase != "discussion":
		await get_tree().process_frame
	await _wait(1.0)
	var imp := ""
	for a in game.actors:
		if a.is_impostor:
			imp = a.pname.to_lower()
	game.meeting_ui._send("i saw %s vent in electrical" % imp)
	await _wait(5.0)
	await _shot("discussion")
	game.meeting_ui._send("where were you guys?")
	await _wait(8.0)
	await _shot("discussion2")
	await _wait(6.0)
	await _shot("voting")
	await _wait(10.0)
	await _shot("results")
	await _wait(3.5)
	await _shot("ejection")
	await _wait(4.0)
	await _shot("after")
	# Show the end screen without changing scene (which would free this node).
	Game._switching = true
	game.state = "play"
	game.end_match("crew", "All Impostors were ejected.")
	await _wait(1.6)
	game.queue_free()
	add_child(load(Game.SCENE_END).instantiate())
	await _wait(2.0)
	await _shot("end")
	print("MEETTEST_DONE")
	get_tree().quit()


func _exit_tree() -> void:
	pass
