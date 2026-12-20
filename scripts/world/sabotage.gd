class_name SabotageSystem
extends Node
## Impostor sabotages: Lights, Reactor Meltdown (two people must hold the
## scanners at the same time), Oxygen (two keypads) and Lock Doors.
## The cooldown comes from the Match Setup "Sabotage cooldown" setting.

signal changed

const REACTOR_TIME := 45.0
const O2_TIME := 50.0
const DOOR_TIME := 10.0
const BOT_FIX_TIME := 2.5

var game  # Match
var cooldown := 10.0
var active: Dictionary = {}   # kind -> state dictionary
var light_level := 1.0        # 1 = normal, 0.25 when lights are out
var human_holding := [false, false]
var o2_code := "00000"
var door_cooldown := 0.0


func _init(p_game) -> void:
	game = p_game


func can_sabotage() -> bool:
	return cooldown <= 0.0 and not game.meeting_active and not has_major()


func has_major() -> bool:
	return active.has("lights") or active.has("reactor") or active.has("o2")


func is_critical() -> bool:
	return active.has("reactor") or active.has("o2")


func critical_time_left() -> float:
	if active.has("reactor"):
		return active["reactor"]["timer"]
	if active.has("o2"):
		return active["o2"]["timer"]
	return 0.0


func trigger(kind: String, by: Actor, room := -1) -> bool:
	if game.meeting_active:
		return false
	if kind == "doors":
		if door_cooldown > 0.0 or room < 0 or room in active.get("doors", {}).keys():
			return false
		if room == game.map.room_at(game.map.button_pos):
			return false
		if not active.has("doors"):
			active["doors"] = {}
		active["doors"][room] = DOOR_TIME
		game.map.lock_room(room, true)
		door_cooldown = maxf(8.0, Settings.f("sabotage_cooldown") * 0.5)
		game.on_doors_changed(room, true)
		changed.emit()
		return true
	if not can_sabotage():
		return false
	match kind:
		"lights":
			active["lights"] = {"hold": 0.0}
		"reactor":
			active["reactor"] = {"timer": REACTOR_TIME, "hold": 0.0}
		"o2":
			active["o2"] = {"timer": O2_TIME, "fixed": [false, false], "hold": [0.0, 0.0]}
			o2_code = "%05d" % game.rng.randi_range(0, 99999)
		_:
			return false
	cooldown = Settings.f("sabotage_cooldown")
	human_holding = [false, false]
	_assign_fixers(kind)
	game.on_sabotage_started(kind, by)
	changed.emit()
	return true


func fix_point(kind: String, idx: int) -> Vector2:
	match kind:
		"reactor":
			return game.map.reactor_points[idx]
		"o2":
			return game.map.o2_points[idx]
	return game.map.lights_point


func fix_count(kind: String) -> int:
	return 2 if kind in ["reactor", "o2"] else 1


## Sends the closest living crew bots to the fix points.
func _assign_fixers(kind: String) -> void:
	var taken: Array = []
	var needed := fix_count(kind)
	for idx in needed:
		var p := fix_point(kind, idx)
		var crew_per_point := 1 if kind != "reactor" else 2
		for _n in crew_per_point:
			var best: Actor = null
			var bd := INF
			for a in game.actors:
				if not a.is_bot or not a.alive or a.is_impostor or a in taken or a.brain.fix_kind != "":
					continue
				var d: float = a.position.distance_to(p)
				if d < bd:
					bd = d
					best = a
			if best:
				taken.append(best)
				best.brain.fix_kind = kind
				best.brain.fix_index = idx


func _release_fixers(kind: String) -> void:
	for a in game.actors:
		if a.is_bot and a.brain and a.brain.fix_kind == kind:
			a.brain.stop_fix()


func fix(kind: String) -> void:
	if not active.has(kind):
		return
	active.erase(kind)
	human_holding = [false, false]
	_release_fixers(kind)
	game.on_sabotage_fixed(kind)
	changed.emit()


func fix_o2_pad(idx: int) -> void:
	if not active.has("o2"):
		return
	active["o2"]["fixed"][idx] = true
	if active["o2"]["fixed"][0] and active["o2"]["fixed"][1]:
		fix("o2")
	else:
		Sfx.play("beep_ok")
		changed.emit()


func clear_all() -> void:
	for kind in ["lights", "reactor", "o2"]:
		if active.has(kind):
			active.erase(kind)
			_release_fixers(kind)
	if active.has("doors"):
		for room in active["doors"].keys():
			game.map.lock_room(room, false)
			game.on_doors_changed(room, false)
		active.erase("doors")
	human_holding = [false, false]
	Sfx.stop_siren()
	changed.emit()


func _bot_holding(kind: String, idx: int) -> bool:
	for a in game.actors:
		if a.is_bot and a.alive and a.brain and a.brain.is_holding(kind, idx):
			if a.position.distance_to(fix_point(kind, idx)) < 90.0:
				return true
	return false


func process(delta: float) -> void:
	if game.meeting_active:
		return
	cooldown = maxf(0.0, cooldown - delta)
	door_cooldown = maxf(0.0, door_cooldown - delta)
	var target_light := 0.25 if active.has("lights") else 1.0
	light_level = move_toward(light_level, target_light, delta * 0.8)
	# Doors
	if active.has("doors"):
		var doors: Dictionary = active["doors"]
		for room in doors.keys():
			doors[room] -= delta
			if doors[room] <= 0.0:
				doors.erase(room)
				game.map.lock_room(room, false)
				game.on_doors_changed(room, false)
				changed.emit()
		if doors.is_empty():
			active.erase("doors")
	# Lights: a bot standing at the panel fixes them.
	if active.has("lights"):
		if _bot_holding("lights", 0):
			active["lights"]["hold"] += delta
			if active["lights"]["hold"] >= BOT_FIX_TIME:
				fix("lights")
	# Reactor: both scanners must be held at the same time.
	if active.has("reactor"):
		var r: Dictionary = active["reactor"]
		r["timer"] -= delta
		var h0: bool = human_holding[0] or _bot_holding("reactor", 0)
		var h1: bool = human_holding[1] or _bot_holding("reactor", 1)
		if h0 and h1:
			r["hold"] += delta
			if r["hold"] >= 1.2:
				fix("reactor")
				return
		else:
			r["hold"] = 0.0
		if r["timer"] <= 0.0:
			game.end_match("impostors", "The reactor melted down.")
	# Oxygen: two keypads, each fixed separately.
	if active.has("o2"):
		var o: Dictionary = active["o2"]
		o["timer"] -= delta
		for idx in 2:
			if not o["fixed"][idx] and _bot_holding("o2", idx):
				o["hold"][idx] += delta
				if o["hold"][idx] >= BOT_FIX_TIME + 1.0:
					fix_o2_pad(idx)
					if not active.has("o2"):
						return
		if o["timer"] <= 0.0:
			game.end_match("impostors", "The oxygen ran out.")
	if is_critical():
		Sfx.start_siren()
	else:
		Sfx.stop_siren()
