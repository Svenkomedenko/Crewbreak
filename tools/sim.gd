extends Node
## Headless bot-only soak test. Starts a match with the current settings
## (overridable via user args), runs it at high speed and reports kills,
## meetings, ejections, stuck bots and the result.
## Usage: godot --headless --audio-driver Dummy res://tools/sim.tscn -- map=1 players=15 skill=3

var game: Match
var last_pos := {}
var still := {}
var stuck_reports := 0
var report_t := 0.0
var real_t := 0.0
var max_real := 240.0
var printed_end := false


func _ready() -> void:
	Settings.reset_match_settings()
	Settings.set_value("discussion_time", 15)
	Settings.set_value("voting_time", 15)
	for arg in OS.get_cmdline_user_args():
		var kv: PackedStringArray = arg.split("=")
		if kv.size() != 2:
			continue
		match kv[0]:
			"map": Settings.set_value("map", int(kv[1]))
			"players": Settings.set_value("players", int(kv[1]))
			"impostors": Settings.set_value("impostors", int(kv[1]))
			"skill": Settings.set_value("bot_skill", int(kv[1]))
			"role": Settings.set_value("my_role", int(kv[1]))
			"time": max_real = float(kv[1])
	Settings.set_value("api_key", "")
	Engine.time_scale = 4.0
	Engine.max_fps = 0
	game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	game.meeting_ui.brain.message.connect(func(id, txt): print("  CHAT %s: %s" % [_nm(id), txt]))
	game.meeting_ui.brain.vote.connect(func(v, tgt): print("  VOTE %s -> %s" % [_nm(v), "skip" if tgt < 0 else _nm(tgt)]))
	print("SIM start map=%d players=%d impostors=%d skill=%d" % [Settings.i("map"), Settings.i("players"), Settings.i("impostors"), Settings.i("bot_skill")])


var said_in := -1


func _nm(id: int) -> String:
	for a in game.actors:
		if a.id == id:
			return a.pname
	return str(id)


func _player_talk() -> void:
	if said_in == game.meeting_count or not game.player.alive:
		return
	said_in = game.meeting_count
	var target := ""
	for a in game.actors:
		if a.alive and a != game.player:
			target = a.pname
			break
	print("  PLAYER: where was everyone? i think %s is sus" % target.to_lower())
	game.meeting_ui._send("where was everyone? i think %s is sus" % target.to_lower())


func _process(delta: float) -> void:
	if game and is_instance_valid(game) and game.meeting_ui.phase == "discussion" and game.meeting_ui.phase_time > 3.0:
		_player_talk()
	real_t += delta / maxf(Engine.time_scale, 0.01)
	if game == null or not is_instance_valid(game):
		return
	if game.state == "ended":
		if not printed_end:
			printed_end = true
			var r: Dictionary = Game.last_result
			print("SIM END winner=%s reason=%s t=%.0f kills=%d ejections=%d meetings=%d tasks=%d/%d stuck=%d" % [r.get("winner"), r.get("reason"), game.time, game.kill_log.size(), game.eject_log.size(), game.meeting_count, game.tasks_done, game.tasks_total, stuck_reports])
			get_tree().quit(0)
		return
	report_t += delta
	if report_t >= 10.0:
		report_t = 0.0
		var alive := 0
		for a in game.actors:
			if a.alive:
				alive += 1
		print("SIM t=%.0f state=%s alive=%d kills=%d meetings=%d tasks=%d/%d sab=%s" % [game.time, game.state, alive, game.kill_log.size(), game.meeting_count, game.tasks_done, game.tasks_total, str(game.sabotage.active.keys())])
		if game.tasks_total - game.tasks_done <= 2:
			for a in game.actors:
				for tk in a.tasks:
					if not tk["done"] and not tk["fake"]:
						print("SIM PENDING %s alive=%s bot=%s task=%s step=%d state=%s pos=%s" % [a.pname, a.alive, a.is_bot, tk["name"], tk["step"], a.brain.state if a.brain else "-", str(a.position)])
		if game.state == "play":
			for a in game.actors:
				if not a.is_bot or not a.alive or a.in_vent:
					continue
				var st: String = a.brain.state
				if last_pos.has(a.id) and a.position.distance_to(last_pos[a.id]) < 8.0 and st in ["move", "fix_go", "report", "button", "flee", "follow", "hunt"]:
					still[a.id] = still.get(a.id, 0) + 1
					if still[a.id] >= 2:
						stuck_reports += 1
						print("SIM STUCK bot=%s state=%s pos=%s room=%s" % [a.pname, st, str(a.position), game.map.area_name(a.position)])
				else:
					still[a.id] = 0
				last_pos[a.id] = a.position
	if game.time > max_real * 4.0:
		print("SIM TIMEOUT t=%.0f kills=%d meetings=%d tasks=%d/%d stuck=%d" % [game.time, game.kill_log.size(), game.meeting_count, game.tasks_done, game.tasks_total, stuck_reports])
		get_tree().quit(0)
