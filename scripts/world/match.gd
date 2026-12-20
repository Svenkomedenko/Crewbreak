class_name Match
extends Node2D
## The match controller. Builds the map, spawns the human and the bots, runs
## the gameplay loop (movement, vision, tasks, kills, vents, sabotage,
## reports, meetings) and decides the winner. Every Match Setup value is read
## here or in the systems it creates.

const VISION_BASE := 330.0
const USE_RANGE := 80.0
const REPORT_RANGE := 140.0

var rng := RandomNumberGenerator.new()
var map: WorldMap
var map_view: MapView
var actors: Array[Actor] = []
var player: Actor
var bodies: Array[DeadBody] = []
var tasks_sys: TaskSystem
var sabotage: SabotageSystem
var time := 0.0
var round_start := 0.0
var state := "intro"          # intro, play, meeting, ended
var meeting_active := false
var meeting_count := 0
var kill_log: Array = []      # {killer, victim, time, room}
var eject_log: Array = []
var tasks_total := 0
var tasks_done := 0
var displayed_progress := 0.0  # what the task bar shows (respects "Task bar updates")
var skill := 1

var actors_layer: Node2D
var fog: Fog
var markers: Node2D
var camera: Camera2D
var hud: HUD
var minigame_layer: CanvasLayer
var overlay_layer: CanvasLayer
var meeting_ui: MeetingUI
var current_minigame: Minigame = null
var current_interact: Dictionary = {}
var _sight_timer := 0.0
var _shake := 0.0
var _shake_time := 0.0
var _scan_witnessed: Dictionary = {}
var loc_log: Dictionary = {}      # actor id -> [{t0, t1, room}] (ground truth, for alibis)
var meeting_history: Array = []   # summaries of previous meetings


func _ready() -> void:
	rng.randomize()
	Game.match_seed = rng.randi()
	skill = Settings.i("bot_skill")
	Sfx.set_music_mood("game")
	map = WorldMap.new()
	map.build(MapData.get_map(Settings.i("map")))

	map_view = MapView.new()
	add_child(map_view)
	map_view.setup(map, Settings.i("map"))

	markers = Markers.new()
	markers.game = self
	add_child(markers)

	actors_layer = Node2D.new()
	actors_layer.y_sort_enabled = true
	add_child(actors_layer)

	fog = Fog.new()
	fog.map = map
	add_child(fog)

	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 7.0
	add_child(camera)
	camera.make_current()
	Juice.shake_requested.connect(_on_shake)

	sabotage = SabotageSystem.new(self)
	add_child(sabotage)
	tasks_sys = TaskSystem.new(map, rng)

	hud = HUD.new()
	hud.game = self
	add_child(hud)
	minigame_layer = CanvasLayer.new()
	minigame_layer.layer = 10
	add_child(minigame_layer)
	meeting_ui = MeetingUI.new()
	meeting_ui.game = self
	add_child(meeting_ui)
	overlay_layer = CanvasLayer.new()
	overlay_layer.layer = 30
	add_child(overlay_layer)

	_spawn_actors()
	_assign_roles_and_tasks()
	_place_around_table()
	camera.position = player.position
	camera.reset_smoothing()
	hud.build()
	var reveal := RoleReveal.new()
	reveal.game = self
	overlay_layer.add_child(reveal)
	await reveal.finished
	state = "play"
	round_start = time


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

func _spawn_actors() -> void:
	var n := Settings.i("players")
	var my_color := Settings.i("player_color")
	var colors: Array = []
	for k in Game.COLORS.size():
		if k != my_color:
			colors.append(k)
	colors.shuffle()
	var personalities := BotBrain.PERSONALITIES.duplicate()
	personalities.shuffle()
	for k in n:
		var a := Actor.new()
		var c: int = my_color if k == 0 else colors[k - 1]
		a.setup(k, c, k != 0)
		a.emergency_left = Settings.i("emergency_meetings")
		actors_layer.add_child(a)
		actors.append(a)
		if k == 0:
			player = a
			a.set_name_color(Color(1, 1, 1))
		else:
			a.personality = personalities[(k - 1) % personalities.size()]


func _assign_roles_and_tasks() -> void:
	var n_imp := clampi(Settings.i("impostors"), 1, Settings.max_impostors_for(actors.size()))
	var role := Settings.i("my_role")
	var pool: Array = []
	for a in actors:
		if a != player:
			pool.append(a)
	pool.shuffle()
	var imps: Array = []
	if role == 2 or (role == 0 and rng.randf() < float(n_imp) / actors.size()):
		imps.append(player)
	while imps.size() < n_imp:
		imps.append(pool.pop_back())
	for a in imps:
		a.is_impostor = true
	tasks_sys.roll_common(Settings.i("common_tasks"))
	tasks_total = 0
	for a in actors:
		tasks_sys.assign(a, Settings.i("long_tasks"), Settings.i("short_tasks"))
		if not a.is_impostor:
			for t in a.tasks:
				tasks_total += t["steps"].size()
		a.kill_cooldown = 10.0 if a.is_impostor else 0.0
		if a.is_bot:
			a.brain = BotBrain.new(a, self, skill)
	# Impostors see their teammates' names in red.
	if player.is_impostor:
		for a in actors:
			if a.is_impostor and a != player:
				a.set_name_color(Color(1, 0.3, 0.3))


func _place_around_table() -> void:
	var alive: Array = []
	for a in actors:
		if a.alive:
			alive.append(a)
	for k in alive.size():
		var a: Actor = alive[k]
		var ang := TAU * float(k) / alive.size() - PI * 0.5
		var p := map.button_pos + Vector2(cos(ang) * 120.0, sin(ang) * 90.0 + 20.0)
		if not map.is_walkable(p):
			p = map.cell_center(map.nearest_walkable_cell(map.cell_of(p)))
		a.position = p
		a.velocity = Vector2.ZERO
		a.in_vent = false
		a.visible = true
	for a in actors:
		if not a.alive:
			a.position = map.button_pos + Vector2(rng.randf_range(-200, 200), rng.randf_range(-120, 120))


# ---------------------------------------------------------------------------
# Queries used by bots, systems and UI
# ---------------------------------------------------------------------------

func speed_mult() -> float:
	return Settings.f("player_speed")


func vision_radius(a: Actor) -> float:
	if a.is_impostor:
		return maxf(90.0, VISION_BASE * Settings.f("impostor_vision"))
	return maxf(70.0, VISION_BASE * Settings.f("crew_vision") * sabotage.light_level)


func can_see(observer: Actor, p: Vector2) -> bool:
	if not observer.alive:
		return true
	var eye := observer.position + Vector2(0, -20)
	var target := p + Vector2(0, -20)
	if eye.distance_to(target) > vision_radius(observer):
		return false
	return map.line_of_sight(eye, target)


func visible_actors_for(observer: Actor) -> Array:
	var out: Array = []
	for a in actors:
		if a != observer and a.can_be_seen() and can_see(observer, a.position):
			out.append(a)
	return out


## Living non-impostors (bots and human) that can see `p`.
func witnesses_of(p: Vector2, exclude: Array) -> Array:
	var out: Array = []
	for a in actors:
		if a in exclude or not a.alive or a.in_vent or a.is_impostor:
			continue
		if can_see(a, p):
			out.append(a)
	return out


func actor_by_id(id: int) -> Actor:
	return actors[id]


func alive_ids() -> Array:
	var out: Array = []
	for a in actors:
		if a.alive:
			out.append(a.id)
	return out


func can_call_meeting() -> bool:
	return state == "play" and not meeting_active and not sabotage.is_critical() and time - round_start > 10.0


func progress() -> float:
	return 1.0 if tasks_total == 0 else float(tasks_done) / tasks_total


# ---------------------------------------------------------------------------
# Main loop
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_update_camera(delta)
	if state == "ended":
		return
	if state != "play" or meeting_active:
		_update_visibility()
		return
	time += delta
	_player_control(delta)
	for a in actors:
		if a.is_bot:
			a.brain.update(delta)
		if a.is_impostor and a.alive and not a.in_vent:
			a.kill_cooldown = maxf(0.0, a.kill_cooldown - delta)
	sabotage.process(delta)
	_sight_timer -= delta
	if _sight_timer <= 0.0:
		_sight_timer = 0.4
		_track_locations()
	_sighting_sweep()
	_update_visibility()
	_update_interaction()
	if Settings.i("taskbar_updates") == 0:
		displayed_progress = progress()
	_check_win()


func _player_control(delta: float) -> void:
	var dir := Vector2.ZERO
	if current_minigame == null and not meeting_active:
		dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if hud.joystick_vector().length() > 0.1:
			dir = hud.joystick_vector()
	if player.in_vent:
		if dir.length() > 0.6 and hud.vent_cooldown <= 0.0:
			_vent_choose_direction(dir)
		dir = Vector2.ZERO
	player.move(dir, speed_mult(), delta, map)
	if player.scanning:
		player.scan_t += delta


func _update_camera(delta: float) -> void:
	if player == null:
		return
	camera.position = player.position + Vector2(0, -30)
	if _shake_time > 0.0:
		_shake_time -= delta
		camera.offset = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * _shake
	else:
		camera.offset = Vector2.ZERO


func _on_shake(strength: float, duration: float) -> void:
	_shake = strength
	_shake_time = duration


## Updates what the human can see: fog, other players, bodies.
func _update_visibility() -> void:
	var ghost_view := not player.alive
	fog.enabled = not ghost_view and not meeting_active
	fog.center = player.position + Vector2(0, -20)
	fog.radius = vision_radius(player)
	for a in actors:
		if a == player:
			a.visible = not a.in_vent or a._vent_anim > 0.0
			continue
		if not a.alive:
			a.visible = ghost_view
			continue
		if meeting_active:
			a.visible = true
			continue
		var vis := ghost_view or can_see(player, a.position)
		if a.in_vent and a._vent_anim <= 0.0:
			vis = false
		a.visible = vis
	for b in bodies:
		b.visible = ghost_view or can_see(player, b.position)


## Bots observe everyone in their vision and log it.
## Spread over several frames (a few bots per frame) so 15 players never cause
## a frame spike; every bot is still updated about every 0.3 s.
var _sweep_cursor := 0


func _sighting_sweep() -> void:
	var visual := Settings.b("visual_tasks")
	var per_frame := maxi(1, ceili(actors.size() / 18.0))
	for _n in per_frame:
		_sweep_cursor = (_sweep_cursor + 1) % actors.size()
		var b: Actor = actors[_sweep_cursor]
		if not b.is_bot or not b.alive:
			continue
		var seen := visible_actors_for(b)
		var room_groups: Dictionary = {}
		for a in seen:
			var room := map.area_name(a.position)
			if not room_groups.has(room):
				room_groups[room] = []
			room_groups[room].append(a.id)
		for a in seen:
			var room := map.area_name(a.position)
			var with: Array = []
			for id in room_groups[room]:
				if id != a.id:
					with.append(id)
			b.brain.memory.saw(time, a.id, room, with)
			if visual and a.scanning:
				var key := "%d_%d_%d" % [b.id, a.id, meeting_count]
				if not _scan_witnessed.has(key):
					_scan_witnessed[key] = true
					b.brain.memory.add("saw_scan", time, a.id, room)
					if not b.is_impostor:
						b.brain.add_suspicion(a.id, -80.0)
		# Easy bots get random (unfair) suspicion noise.
		if skill == 0 and rng.randf() < 0.05 and seen.size() > 0:
			b.brain.add_suspicion(seen[rng.randi() % seen.size()].id, rng.randf_range(5, 15))


func _track_locations() -> void:
	for a in actors:
		if not a.alive:
			continue
		var room := map.area_name(a.position)
		if not loc_log.has(a.id):
			loc_log[a.id] = []
		var ll: Array = loc_log[a.id]
		if ll.size() > 0 and ll.back()["room"] == room and time - float(ll.back()["t1"]) < 3.0:
			ll.back()["t1"] = time
		else:
			ll.append({"t0": time, "t1": time, "room": room})
			if ll.size() > 200:
				ll.pop_front()


## The room an actor spent the most time in between t0 and t1 (ground truth).
func most_time_room(id: int, t0: float, t1: float) -> String:
	var totals: Dictionary = {}
	for e in loc_log.get(id, []):
		var a := maxf(t0, float(e["t0"]))
		var b := minf(t1, float(e["t1"]))
		if b >= a:
			totals[e["room"]] = float(totals.get(e["room"], 0.0)) + (b - a) + 0.1
	var best := ""
	var bv := -1.0
	for r in totals.keys():
		if totals[r] > bv:
			bv = totals[r]
			best = r
	if best == "":
		best = map.area_name(actors[id].position)
	return best


# ---------------------------------------------------------------------------
# Interaction (human)
# ---------------------------------------------------------------------------

func _update_interaction() -> void:
	current_interact = {}
	var best_d := INF
	var p := player.position
	if player.in_vent:
		current_interact = {"type": "vent_exit"}
		hud.update_actions(current_interact, null, null)
		return
	# Tasks (including fake ones for impostors)
	for t in player.tasks:
		var st := TaskSystem.current_station(t)
		if st < 0:
			continue
		var d := p.distance_to(map.stations[st]["pos"])
		if d < USE_RANGE and d < best_d:
			best_d = d
			current_interact = {"type": "task", "task": t, "station": st}
	if player.alive:
		var d := p.distance_to(map.button_pos)
		if d < 120.0 and d < best_d and can_call_meeting():
			best_d = d
			current_interact = {"type": "button"}
		for kind in ["lights", "reactor", "o2"]:
			if not sabotage.active.has(kind):
				continue
			for idx in sabotage.fix_count(kind):
				if kind == "o2" and sabotage.active["o2"]["fixed"][idx]:
					continue
				var fp := sabotage.fix_point(kind, idx)
				var fd := p.distance_to(fp)
				if fd < USE_RANGE and fd < best_d:
					best_d = fd
					current_interact = {"type": "sabotage", "kind": kind, "index": idx}
		if player.is_impostor:
			for v in map.vents.values():
				var vd := p.distance_to(v["pos"])
				if vd < 70.0 and vd < best_d:
					best_d = vd
					current_interact = {"type": "vent", "vent": v["id"]}
	var report_target: DeadBody = null
	if player.alive:
		var rd := REPORT_RANGE
		for b in bodies:
			var d := p.distance_to(b.position)
			if d < rd and can_see(player, b.position):
				rd = d
				report_target = b
	var kill_target: Actor = null
	if player.is_impostor and player.alive:
		var kd := Settings.kill_distance_px()
		for a in actors:
			if a == player or not a.alive or a.is_impostor or a.in_vent:
				continue
			var d := p.distance_to(a.position)
			if d <= kd and can_see(player, a.position):
				kd = d
				kill_target = a
	hud.update_actions(current_interact, report_target, kill_target)


func use_pressed() -> void:
	if state != "play" or meeting_active or current_minigame != null:
		return
	var it := current_interact
	match String(it.get("type", "")):
		"task":
			var task: Dictionary = it["task"]
			if task["fake"]:
				hud.toast("You are an Impostor: you can only pretend to do tasks.")
				Sfx.play("error", 1.3)
				return
			_open_task(task)
		"button":
			if player.emergency_left <= 0:
				hud.toast("You have no emergency meetings left.")
				Sfx.play("error")
				return
			call_emergency(player)
		"sabotage":
			_open_sabotage_panel(it["kind"], it["index"])
		"vent":
			enter_vent(player, it["vent"])
		"vent_exit":
			exit_vent(player)


func kill_pressed() -> void:
	if state != "play" or meeting_active or not player.is_impostor or not player.alive or current_minigame:
		return
	var t: Actor = hud.kill_target
	if t == null:
		Sfx.play("error", 1.2, 0.05, -6)
		return
	try_kill(player, t)


func report_pressed() -> void:
	if state != "play" or meeting_active or not player.alive or current_minigame:
		return
	if hud.report_target != null:
		report_body(player, hud.report_target)


func _unhandled_input(event: InputEvent) -> void:
	if state != "play" or meeting_active:
		return
	if event.is_action_pressed("use"):
		use_pressed()
	elif event.is_action_pressed("kill"):
		kill_pressed()
	elif event.is_action_pressed("report"):
		report_pressed()
	elif event.is_action_pressed("task_list"):
		hud.toggle_task_list()
	elif event.is_action_pressed("map"):
		hud.toggle_map(false)
	elif event.is_action_pressed("sabotage"):
		if player.is_impostor:
			hud.toggle_map(true)


# ---------------------------------------------------------------------------
# Mini-games
# ---------------------------------------------------------------------------

func _open_minigame(scene_path: String, params: Dictionary) -> Minigame:
	var packed: PackedScene = load(scene_path)
	var mg: Minigame = packed.instantiate()
	mg.game = self
	mg.params = params
	minigame_layer.add_child(mg)
	current_minigame = mg
	player.busy = true
	mg.closed.connect(_on_minigame_closed.bind(mg))
	return mg


func _open_task(task: Dictionary) -> void:
	var params := {"task": task, "step": task["step"]}
	if task["def"] == "submit_scan":
		player.scanning = true
		player.scan_t = 0.0
	var mg := _open_minigame(TaskSystem.SCENES[task["def"]], params)
	mg.completed.connect(func():
		complete_task_step(player, task))


func _open_sabotage_panel(kind: String, idx: int) -> void:
	var scene := "fix_lights"
	if kind == "reactor":
		scene = "reactor"
	elif kind == "o2":
		scene = "o2_keypad"
	var mg := _open_minigame(TaskSystem.SCENES[scene], {"kind": kind, "index": idx})
	mg.completed.connect(func():
		if kind == "lights":
			sabotage.fix("lights")
		elif kind == "o2":
			sabotage.fix_o2_pad(idx))


func _on_minigame_closed(mg: Minigame) -> void:
	if current_minigame == mg:
		current_minigame = null
	player.busy = false
	player.scanning = false
	sabotage.human_holding = [false, false]


func close_minigame() -> void:
	if current_minigame != null and is_instance_valid(current_minigame):
		current_minigame.close(true)
	current_minigame = null
	player.busy = false


func complete_task_step(a: Actor, task: Dictionary) -> void:
	if task["done"]:
		return
	var st := TaskSystem.current_station(task)
	task["step"] += 1
	if task["step"] >= task["steps"].size():
		task["done"] = true
	if a.is_bot and st >= 0:
		a.brain.memory.add("task", time, -1, map.area_name(map.stations[st]["pos"]), task["name"])
	if task["fake"]:
		if a.is_bot and task["done"]:
			# Fake tasks loop so impostor bots keep "working".
			task["done"] = false
			task["step"] = 0
		return
	tasks_done += 1
	if a == player:
		hud.on_task_done()
	_check_win()


# ---------------------------------------------------------------------------
# Kills, bodies, vents
# ---------------------------------------------------------------------------

func try_kill(killer: Actor, victim: Actor) -> bool:
	if state != "play" or meeting_active:
		return false
	if not killer.is_impostor or not killer.alive or killer.in_vent or killer.kill_cooldown > 0.0:
		return false
	if not victim.alive or victim.is_impostor or victim.in_vent:
		return false
	if killer.position.distance_to(victim.position) > Settings.kill_distance_px() + 10.0:
		return false
	var room := map.area_name(victim.position)
	var witnesses := witnesses_of(killer.position, [killer, victim])
	# The killer lunges onto the victim.
	killer.position = victim.position
	killer.kill_cooldown = Settings.f("kill_cooldown")
	killer.squash_pop(0.35)
	var body := DeadBody.new()
	body.setup(victim, killer, time, room)
	actors_layer.add_child(body)
	bodies.append(body)
	victim.make_ghost()
	if victim == player:
		close_minigame()
	if victim.is_bot:
		victim.brain.reset_after_meeting()
	kill_log.append({"killer": killer.id, "victim": victim.id, "time": time, "room": room})
	# Witnesses
	for w in witnesses:
		if w.is_bot:
			w.brain.memory.add("saw_kill", time, killer.id, room)
			w.brain.add_suspicion(killer.id, 200.0)
			w.brain.known_bodies.append(body)
			w.brain.target_body = body
			w.brain.pending_report_delay = w.brain.reaction_time() * 0.5
	# Feedback
	var involved := killer == player or victim == player
	if involved or can_see(player, victim.position) or not player.alive:
		Sfx.play("kill")
		Juice.hitstop(0.14, 0.03)
		Juice.shake(10.0 if involved else 5.0, 0.3)
		Juice.vibrate(80 if involved else 30)
	if victim == player:
		var ko := KillOverlay.new()
		ko.killer_color = killer.color_idx
		ko.victim_color = victim.color_idx
		overlay_layer.add_child(ko)
	_check_win()
	return true


func on_bot_found_body(brain: BotBrain, body: DeadBody) -> void:
	brain.memory.add("found_body", time, body.victim_id, body.room_name)
	for id in brain.memory.seen_in_room(body.room_name, time - 25.0, time):
		if id != body.victim_id and id != brain.actor.id:
			brain.add_suspicion(id, 22.0 if brain.skill >= 2 else 12.0)


func enter_vent(a: Actor, vent_id: String) -> void:
	if a.in_vent:
		return
	var v: Dictionary = map.vents[vent_id]
	a.position = v["pos"]
	a.in_vent = true
	a.vent_id = vent_id
	a.pop_vent(true)
	if a == player or can_see(player, a.position):
		Sfx.play("vent")
	for w in witnesses_of(v["pos"], [a]):
		if w.is_bot:
			w.brain.memory.add("saw_vent", time, a.id, map.area_name(v["pos"]))
			w.brain.add_suspicion(a.id, 200.0)
	if a == player:
		hud.show_vent_links(v["links"])


func move_in_vent(a: Actor, to_id: String) -> void:
	if not a.in_vent:
		return
	a.vent_id = to_id
	a.position = map.vents[to_id]["pos"]
	if a == player:
		Sfx.play("whoosh", 1.4)
		hud.show_vent_links(map.vents[to_id]["links"])
		camera.position_smoothing_speed = 4.0


func exit_vent(a: Actor) -> void:
	if not a.in_vent:
		return
	a.in_vent = false
	a.pop_vent(false)
	if a == player or can_see(player, a.position):
		Sfx.play("vent", 1.2)
	for w in witnesses_of(a.position, [a]):
		if w.is_bot:
			w.brain.memory.add("saw_vent", time, a.id, map.area_name(a.position))
			w.brain.add_suspicion(a.id, 200.0)
	if a == player:
		hud.show_vent_links([])
		camera.position_smoothing_speed = 7.0


func _vent_choose_direction(dir: Vector2) -> void:
	var v: Dictionary = map.vents[player.vent_id]
	var best := ""
	var best_dot := 0.3
	for l in v["links"]:
		var to: Vector2 = (map.vents[l]["pos"] - v["pos"]).normalized()
		var d := to.dot(dir.normalized())
		if d > best_dot:
			best_dot = d
			best = l
	if best != "":
		move_in_vent(player, best)
		hud.vent_cooldown = 0.35


# ---------------------------------------------------------------------------
# Sabotage hooks
# ---------------------------------------------------------------------------

func on_sabotage_started(kind: String, by: Actor) -> void:
	hud.on_sabotage(kind, true)
	if kind in ["reactor", "o2"]:
		Sfx.play("alarm")
		Juice.shake(4.0, 0.4)
	elif kind == "lights":
		Sfx.play("clunk", 0.6)
	if current_minigame and kind in ["reactor", "o2"] and not player.is_impostor:
		pass


func on_sabotage_fixed(kind: String) -> void:
	hud.on_sabotage(kind, false)
	Sfx.play("chime", 0.8)


func on_doors_changed(room: int, locked: bool) -> void:
	map_view.queue_redraw()
	markers.queue_redraw()
	if can_see(player, map.rooms[room]["center"]) or player.position.distance_to(map.rooms[room]["center"]) < 600.0:
		Sfx.play("door", 1.0 if locked else 1.3)


# ---------------------------------------------------------------------------
# Meetings
# ---------------------------------------------------------------------------

func report_body(reporter: Actor, body: DeadBody) -> void:
	if state != "play" or meeting_active or not reporter.alive:
		return
	_start_meeting("report", reporter, body)


func call_emergency(caller: Actor) -> void:
	if not can_call_meeting() or caller.emergency_left <= 0 or not caller.alive:
		return
	caller.emergency_left -= 1
	_start_meeting("emergency", caller, null)


func _start_meeting(kind: String, caller: Actor, body: DeadBody) -> void:
	meeting_active = true
	state = "meeting"
	meeting_count += 1
	close_minigame()
	hud.close_overlays()
	if player.in_vent:
		exit_vent(player)
	for a in actors:
		if a.in_vent:
			a.in_vent = false
		a.scanning = false
	sabotage.clear_all()
	if Settings.i("taskbar_updates") == 1:
		displayed_progress = progress()
	# Context for the meeting (who died where, who reported).
	var info := {"kind": kind, "caller": caller.id, "number": meeting_count,
		"body_victim": body.victim_id if body else -1, "body_room": body.room_name if body else "",
		"time": time, "dead": [], "new_dead": []}
	for b in bodies:
		info["new_dead"].append({"id": b.victim_id, "room": b.room_name, "found": b == body})
	for a in actors:
		if not a.alive:
			info["dead"].append(a.id)
		if a.is_bot:
			a.brain.memory.add("meeting", time, caller.id, "",
				"%s called meeting #%d (%s)" % [caller.pname, meeting_count, "body of " + Game.name_of(actors[body.victim_id].color_idx) + " in " + body.room_name if body else "emergency button"])
			if body and a.alive:
				a.brain.memory.add("found_body", time, body.victim_id, body.room_name, "reported by " + caller.pname)
	Sfx.play("body" if kind == "report" else "alarm")
	Juice.shake(8.0, 0.35)
	Sfx.set_music_mood("meeting")
	var splash := MeetingSplash.new()
	splash.kind = kind
	splash.caller_color = caller.color_idx
	splash.victim_color = actors[body.victim_id].color_idx if body else -1
	overlay_layer.add_child(splash)
	await splash.finished
	for b in bodies:
		b.queue_free()
	bodies.clear()
	_place_around_table()
	meeting_ui.begin(info)


## Called by the meeting UI with the vote result (-1 = nobody ejected).
func on_meeting_finished(ejected_id: int, reason: String) -> void:
	var ej := Ejection.new()
	ej.game = self
	ej.ejected_id = ejected_id
	ej.reason = reason
	overlay_layer.add_child(ej)
	if ejected_id >= 0:
		var e := actors[ejected_id]
		e.make_ghost()
		eject_log.append({"id": ejected_id, "impostor": e.is_impostor, "meeting": meeting_count})
		if e.is_bot:
			e.brain.reset_after_meeting()
	await ej.finished
	meeting_active = false
	state = "play"
	round_start = time
	Sfx.set_music_mood("game")
	for a in actors:
		if a.is_impostor:
			a.kill_cooldown = Settings.f("kill_cooldown")
		if a.is_bot:
			a.brain.reset_after_meeting()
	sabotage.cooldown = maxf(sabotage.cooldown, 10.0)
	_check_win()


# ---------------------------------------------------------------------------
# Win conditions
# ---------------------------------------------------------------------------

func _check_win() -> void:
	if state == "ended" or state == "intro":
		return
	var crew := 0
	var imps := 0
	for a in actors:
		if a.alive:
			if a.is_impostor:
				imps += 1
			else:
				crew += 1
	if imps == 0:
		end_match("crew", "All Impostors were ejected.")
	elif imps >= crew:
		end_match("impostors", "The Impostors outnumber the crew.")
	elif tasks_total > 0 and tasks_done >= tasks_total:
		end_match("crew", "The crew finished all tasks.")


func end_match(winner: String, reason: String) -> void:
	if state == "ended":
		return
	state = "ended"
	close_minigame()
	sabotage.clear_all()
	Sfx.stop_siren()
	var imps: Array = []
	var players: Array = []
	for a in actors:
		players.append({"id": a.id, "color": a.color_idx, "name": a.pname, "impostor": a.is_impostor, "alive": a.alive, "human": a == player})
		if a.is_impostor:
			imps.append(a.id)
	var player_won := (winner == "impostors") == player.is_impostor
	Game.last_result = {
		"winner": winner, "reason": reason, "player_won": player_won,
		"players": players, "impostors": imps, "kills": kill_log.duplicate(true),
		"ejections": eject_log.duplicate(true), "map": map.def["name"], "duration": time,
		"tasks_done": tasks_done, "tasks_total": tasks_total,
	}
	Juice.shake(6.0, 0.4)
	await get_tree().create_timer(1.4).timeout
	Game.goto(Game.SCENE_END)


# ---------------------------------------------------------------------------
# World-space markers (task highlights, sabotage points, door bars)
# ---------------------------------------------------------------------------

class Markers extends Node2D:
	var game: Match

	func _ready() -> void:
		z_index = 2

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if game == null or game.player == null:
			return
		var t := Time.get_ticks_msec() / 1000.0
		var pulse := 0.5 + 0.5 * sin(t * 5.0)
		for task in game.player.tasks:
			var st := TaskSystem.current_station(task)
			if st < 0:
				continue
			var p: Vector2 = game.map.stations[st]["pos"]
			var col := Color(1, 0.85, 0.2, 0.35 + 0.5 * pulse) if not task["fake"] else Color(1, 0.4, 0.4, 0.2 + 0.2 * pulse)
			draw_arc(p + Vector2(0, -10), 30 + pulse * 4.0, 0, TAU, 32, col, 3.0, true)
		for kind in ["lights", "reactor", "o2"]:
			if game.sabotage.active.has(kind):
				for idx in game.sabotage.fix_count(kind):
					if kind == "o2" and game.sabotage.active["o2"]["fixed"][idx]:
						continue
					var p: Vector2 = game.sabotage.fix_point(kind, idx)
					draw_arc(p + Vector2(0, -12), 34 + pulse * 6.0, 0, TAU, 32, Color(1, 0.2, 0.2, 0.5 + 0.5 * pulse), 4.0, true)
		# Locked doors
		var C := WorldMap.CELL
		for room in game.map.locked_rooms.keys():
			for c in game.map.rooms[room]["doors"]:
				var r := Rect2(c.x * C, c.y * C, C, C)
				draw_rect(r, Color(0.25, 0.27, 0.32))
				for k in 4:
					draw_rect(Rect2(r.position + Vector2(4 + k * 9, 2), Vector2(5, C - 4)), Color(0.6, 0.63, 0.7))
				draw_rect(r, Color(1, 0.3, 0.2, 0.3 * pulse), false, 3.0)
