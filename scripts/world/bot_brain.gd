class_name BotBrain
extends RefCounted
## AI for one bot. Path finding uses the map's AStarGrid2D.
## Skill (0 Easy .. 3 Expert) changes reaction times, task speed, how careful
## impostors are about witnesses, self-reports, buddy behaviour and memory.

const PERSONALITIES := ["calm", "aggressive", "nervous", "funny", "quiet", "detective", "chill", "dramatic"]

var actor: Actor
var game  # Match
var skill := 1
var memory: BotMemory
var suspicion: Dictionary = {}   # actor id -> float (higher = more suspicious)
var trust: Dictionary = {}       # actor id -> float (proven innocent etc.)

var state := "idle"
var path := PackedVector2Array()
var path_i := 0
var goal := Vector2.ZERO
var on_arrive := ""
var timer := 0.0
var think_timer := 0.0
var task_ref: Dictionary = {}
var target: Actor = null
var target_body: DeadBody = null
var fix_kind := ""
var fix_index := 0
var stuck_t := 0.0
var last_pos := Vector2.ZERO
var repath_t := 0.0
var hunt_t := 0.0
var buddy: Actor = null
var pending_report_delay := -1.0
var self_report_body: DeadBody = null
var known_bodies: Array = []
var last_kill_time := -100.0
var sabotage_think := 0.0


func _init(p_actor: Actor, p_game, p_skill: int) -> void:
	actor = p_actor
	game = p_game
	skill = p_skill
	var room_names: Array = []
	for r in game.map.rooms:
		room_names.append(r["name"])
	memory = BotMemory.new(skill, game.rng, room_names)
	think_timer = game.rng.randf_range(0.0, 0.4)


# ---------------------------------------------------------------------------
# Skill parameters
# ---------------------------------------------------------------------------

func reaction_time() -> float:
	return [2.2, 1.2, 0.7, 0.35][skill] * game.rng.randf_range(0.7, 1.4)


func task_time_mult() -> float:
	return [1.6, 1.2, 1.0, 0.85][skill] * game.rng.randf_range(0.85, 1.25)


func notice_body_chance() -> float:
	return [0.55, 0.8, 0.95, 1.0][skill]


# ---------------------------------------------------------------------------
# Main update
# ---------------------------------------------------------------------------

func reset_after_meeting() -> void:
	state = "idle"
	path = PackedVector2Array()
	target = null
	target_body = null
	known_bodies.clear()
	pending_report_delay = -1.0
	self_report_body = null
	fix_kind = ""
	actor.scanning = false
	timer = game.rng.randf_range(0.5, 2.5)
	state = "wait"


func update(delta: float) -> void:
	if game.meeting_active:
		return
	think_timer -= delta
	if think_timer <= 0.0:
		think_timer = 0.3
		think()
	var dir := Vector2.ZERO
	match state:
		"move", "hunt", "report", "fix_go", "button", "flee", "follow":
			dir = _follow_path(delta)
		"task":
			_do_task(delta)
		"wait":
			timer -= delta
			if timer <= 0.0:
				state = "idle"
		"fix":
			pass
		"vent":
			timer -= delta
			if timer <= 0.0:
				_vent_exit()
	actor.move(dir, game.speed_mult(), delta, game.map)
	if state == "idle":
		_choose_goal()


func think() -> void:
	if not actor.alive:
		return
	if actor.is_impostor:
		_think_impostor()
	else:
		_think_crew()


# ---------------------------------------------------------------------------
# Crew logic
# ---------------------------------------------------------------------------

func _think_crew() -> void:
	# Sabotage duty has priority (assigned by the sabotage system).
	if fix_kind != "" and state not in ["fix_go", "fix", "report"]:
		_go_fix()
		return
	# Bodies in view -> report.
	if state != "report":
		var b: DeadBody = _visible_body()
		if b != null:
			if pending_report_delay < 0.0:
				pending_report_delay = reaction_time()
				target_body = b
		if pending_report_delay >= 0.0:
			pending_report_delay -= 0.3
			if pending_report_delay <= 0.0 and target_body != null and is_instance_valid(target_body):
				pending_report_delay = -1.0
				_go_to(target_body.position, "report_body")
				state = "report"
				return
	# Saw a kill / vent with no body to report -> emergency button.
	if state not in ["button", "report"] and actor.emergency_left > 0 and game.can_call_meeting():
		for id in suspicion.keys():
			if suspicion[id] >= 100.0 and game.actor_by_id(id).alive and memory.has_kind("saw_vent", id):
				if game.rng.randf() < [0.3, 0.6, 0.9, 1.0][skill]:
					_go_to(game.map.button_pos, "press_button")
					state = "button"
					return
	# Hard/Expert crew avoid being alone with someone they suspect.
	if skill >= 2 and state == "move":
		for a in game.visible_actors_for(actor):
			if suspicion.get(a.id, 0.0) >= 60.0 and a.position.distance_to(actor.position) < 220.0:
				_flee_from(a.position)
				return


func _visible_body() -> DeadBody:
	for b in game.bodies:
		if b in known_bodies:
			continue
		if game.can_see(actor, b.position):
			known_bodies.append(b)
			game.on_bot_found_body(self, b)
			if game.rng.randf() <= notice_body_chance() or actor.is_impostor:
				return b
	return null


func _go_fix() -> void:
	var p: Vector2 = game.sabotage.fix_point(fix_kind, fix_index)
	_go_to(p + Vector2(0, 18), "fix")
	state = "fix_go"


# ---------------------------------------------------------------------------
# Impostor logic
# ---------------------------------------------------------------------------

func _think_impostor() -> void:
	# Bodies: impostors sometimes report bodies (self-report or to look innocent).
	if self_report_body != null and is_instance_valid(self_report_body):
		pending_report_delay -= 0.3
		if pending_report_delay <= 0.0 and state != "report":
			_go_to(self_report_body.position, "report_body")
			target_body = self_report_body
			self_report_body = null
			state = "report"
		return
	for b in game.bodies:
		if b in known_bodies:
			continue
		if game.can_see(actor, b.position):
			known_bodies.append(b)
			if b.killer_id != actor.id and skill >= 2 and game.rng.randf() < 0.5:
				self_report_body = b
				pending_report_delay = reaction_time() + 0.5
				return
	# Sabotage
	sabotage_think -= 0.3
	if sabotage_think <= 0.0:
		sabotage_think = 2.0
		if game.sabotage.can_sabotage() and game.rng.randf() < [0.05, 0.08, 0.11, 0.14][skill]:
			_do_sabotage()
	# Hunting
	if actor.kill_cooldown <= 0.0 and state not in ["hunt", "flee", "report", "vent"]:
		var t := _pick_victim()
		if t != null:
			target = t
			state = "hunt"
			hunt_t = 0.0
			_go_to(t.position, "")
			state = "hunt"
	if state == "hunt":
		_update_hunt()


func _witness_limit() -> int:
	return [3, 1, 0, 0][skill]


func _pick_victim() -> Actor:
	var best: Actor = null
	var best_d := INF
	for a in game.visible_actors_for(actor):
		if a.is_impostor or not a.alive:
			continue
		var wit: int = game.witnesses_of(a.position, [actor, a]).size()
		if skill <= 0 and game.rng.randf() < 0.5:
			wit = 0  # Easy impostors don't care about witnesses
		if wit > _witness_limit():
			continue
		var d: float = a.position.distance_to(actor.position)
		if d < best_d:
			best_d = d
			best = a
	return best


func _update_hunt() -> void:
	hunt_t += 0.3
	if target == null or not target.alive or target.in_vent or hunt_t > 14.0 or actor.kill_cooldown > 0.0:
		target = null
		state = "idle"
		return
	var witnesses: Array = game.witnesses_of(target.position, [actor, target])
	if skill >= 2 and witnesses.size() > _witness_limit():
		# Abort and act casual.
		target = null
		state = "idle"
		return
	var d := actor.position.distance_to(target.position)
	if d <= Settings.kill_distance_px() * 0.9:
		var ok: bool = game.try_kill(actor, target)
		if ok:
			last_kill_time = game.time
			_after_kill(witnesses.size())
		return
	if path.is_empty() or path_i >= path.size() or path[path.size() - 1].distance_to(target.position) > 60.0:
		_go_to(target.position, "")
		state = "hunt"


func _after_kill(witness_count: int) -> void:
	target = null
	var body: DeadBody = game.bodies.back() if game.bodies.size() > 0 else null
	if body:
		known_bodies.append(body)
	# Expert/Hard: self report sometimes when nobody saw.
	if witness_count == 0 and skill >= 2 and game.rng.randf() < [0.0, 0.0, 0.15, 0.3][skill] and body:
		self_report_body = body
		pending_report_delay = game.rng.randf_range(1.5, 3.0)
		state = "wait"
		timer = 1.0
		return
	# Escape: vent if one is close and nobody watches, else walk away.
	var v := _nearest_vent(380.0)
	if v != "" and skill >= 1 and game.witnesses_of(actor.position, [actor]).is_empty():
		_go_to(game.map.vents[v]["pos"], "vent:" + v)
		state = "flee"
		return
	_flee_from(actor.position)


func _nearest_vent(max_d: float) -> String:
	var best := ""
	var bd := max_d
	for v in game.map.vents.values():
		var d: float = actor.position.distance_to(v["pos"])
		if d < bd:
			bd = d
			best = v["id"]
	return best


func _do_sabotage() -> void:
	var roll: float = game.rng.randf()
	if roll < 0.35:
		game.sabotage.trigger("lights", actor)
	elif roll < 0.55:
		game.sabotage.trigger("reactor", actor)
	elif roll < 0.75:
		game.sabotage.trigger("o2", actor)
	else:
		# Lock a room where a lone crewmate is (or a random one).
		var room := -1
		for a in game.actors:
			if a.alive and not a.is_impostor and game.rng.randf() < 0.3:
				room = game.map.room_at(a.position)
				if room >= 0:
					break
		if room < 0:
			room = game.rng.randi() % game.map.rooms.size()
		game.sabotage.trigger("doors", actor, room)


func _vent_exit() -> void:
	game.exit_vent(actor)
	state = "idle"


# ---------------------------------------------------------------------------
# Goals
# ---------------------------------------------------------------------------

func _choose_goal() -> void:
	# Ghost crew keep doing tasks; ghost impostors drift around.
	var task := _next_task()
	if not actor.is_impostor and fix_kind != "" and actor.alive:
		_go_fix()
		return
	if not task.is_empty() and (game.rng.randf() < 0.85 or not actor.alive):
		var st := TaskSystem.current_station(task)
		task_ref = task
		var p: Vector2 = game.map.stations[st]["pos"] + Vector2(game.rng.randf_range(-6, 6), 20)
		_go_to(p, "task")
		state = "move"
		return
	# Buddy system for smarter crew.
	if not actor.is_impostor and skill >= 2 and game.rng.randf() < 0.4 and actor.alive:
		var cands: Array = []
		for a in game.actors:
			if a != actor and a.alive and suspicion.get(a.id, 0.0) < 30.0:
				cands.append(a)
		if cands.size() > 0:
			buddy = cands[game.rng.randi() % cands.size()]
			_go_to(buddy.position, "follow")
			state = "follow"
			timer = game.rng.randf_range(6.0, 12.0)
			return
	var room: int = game.rng.randi() % game.map.rooms.size()
	_go_to(game.map.random_point_in_room(room, game.rng), "linger")
	state = "move"


func _next_task() -> Dictionary:
	for t in actor.tasks:
		if not t["done"]:
			return t
	return {}


func _go_to(p: Vector2, arrive: String) -> void:
	goal = p
	on_arrive = arrive
	if actor.alive:
		path = game.map.find_path(actor.position, p)
	else:
		path = PackedVector2Array([p])
	path_i = 0
	stuck_t = 0.0
	last_pos = actor.position
	if path.is_empty():
		path = PackedVector2Array([p])


func _follow_path(delta: float) -> Vector2:
	if state == "follow":
		timer -= delta
		if buddy == null or not buddy.alive or timer <= 0.0:
			state = "idle"
			return Vector2.ZERO
		repath_t -= delta
		if repath_t <= 0.0:
			repath_t = 1.0
			if actor.position.distance_to(buddy.position) > 90.0:
				_go_to(buddy.position, "follow")
			else:
				path = PackedVector2Array()
		if path.is_empty() or path_i >= path.size():
			return Vector2.ZERO
	if path_i >= path.size():
		_arrive()
		return Vector2.ZERO
	var p := path[path_i]
	var to := p - actor.position
	var reach := 10.0 if path_i == path.size() - 1 else 22.0
	if to.length() < reach:
		path_i += 1
		if path_i >= path.size():
			_arrive()
			return Vector2.ZERO
		p = path[path_i]
		to = p - actor.position
	# Stuck detection (doors, crowded corners).
	stuck_t += delta
	if stuck_t > 1.2:
		if actor.position.distance_to(last_pos) < 8.0:
			_go_to(goal, on_arrive)
			if game.rng.randf() < 0.4:
				state = "idle"
		stuck_t = 0.0
		last_pos = actor.position
	var dir := to.normalized()
	# Easy bots wobble a bit (visibly less purposeful).
	if skill == 0:
		dir = dir.rotated(sin(game.time * 3.0 + actor.id) * 0.35)
	return dir


func _arrive() -> void:
	path = PackedVector2Array()
	if state == "hunt":
		return
	var a := on_arrive
	on_arrive = ""
	if a == "task" and not task_ref.is_empty():
		state = "task"
		timer = float(TaskSystem.DEFS[task_ref["def"]]["bot_time"]) * task_time_mult()
		if actor.is_impostor and skill == 0:
			timer *= 0.4  # Easy impostors fake tasks suspiciously fast
		if task_ref["def"] == "submit_scan" and not actor.is_impostor:
			actor.scanning = true
			actor.scan_t = 0.0
	elif a == "report_body":
		if target_body != null and is_instance_valid(target_body) and target_body in game.bodies:
			game.report_body(actor, target_body)
		state = "idle"
	elif a == "press_button":
		if actor.position.distance_to(game.map.button_pos) < 120.0 and game.can_call_meeting():
			game.call_emergency(actor)
		state = "idle"
	elif a == "fix":
		state = "fix"
	elif a.begins_with("vent:"):
		var vid := a.substr(5)
		var links: Array = game.map.vents[vid]["links"]
		game.enter_vent(actor, vid)
		var to: String = links[game.rng.randi() % links.size()]
		game.move_in_vent(actor, to)
		state = "vent"
		timer = game.rng.randf_range(0.8, 1.6)
	elif a == "linger":
		state = "wait"
		timer = game.rng.randf_range(1.0, 4.0)
	else:
		state = "wait"
		timer = game.rng.randf_range(0.3, 1.5)


func _do_task(delta: float) -> void:
	timer -= delta
	if actor.scanning:
		actor.scan_t += delta
	if timer <= 0.0:
		actor.scanning = false
		if not task_ref.is_empty():
			game.complete_task_step(actor, task_ref)
		task_ref = {}
		state = "wait"
		timer = game.rng.randf_range(0.2, 1.2)


func _flee_from(p: Vector2) -> void:
	var best := 0
	var bd := -1.0
	for k in game.map.rooms.size():
		var d: float = game.map.rooms[k]["center"].distance_to(p) + game.rng.randf_range(0, 400)
		if d > bd:
			bd = d
			best = k
	_go_to(game.map.random_point_in_room(best, game.rng), "linger")
	state = "flee"


func stop_fix() -> void:
	fix_kind = ""
	if state in ["fix", "fix_go"]:
		state = "idle"


func is_holding(kind: String, index: int) -> bool:
	return state == "fix" and fix_kind == kind and fix_index == index


## Called by the game on witnessed events.
func add_suspicion(id: int, amount: float) -> void:
	if id == actor.id:
		return
	suspicion[id] = clampf(float(suspicion.get(id, 0.0)) + amount, -100.0, 100.0)


func most_suspicious(alive_ids: Array) -> int:
	var best := -1
	var bv := 25.0
	for id in alive_ids:
		if id == actor.id:
			continue
		var v: float = suspicion.get(id, 0.0)
		if v > bv:
			bv = v
			best = id
	return best
