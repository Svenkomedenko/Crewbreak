class_name BotMemory
extends RefCounted
## Timestamped memory log of one bot.
## Entries are Dictionaries {t, t_end, kind, who, room, with, note}
## kinds: saw, saw_kill, saw_vent, found_body, task, saw_scan, sabotage, meeting
## Lower bot skill = more forgetting and occasionally misremembered rooms.

const MAX_ENTRIES := 90

var entries: Array = []
var forget_chance := 0.1
var wrong_room_chance := 0.03
var rng: RandomNumberGenerator
var all_rooms: Array = []


func _init(skill: int, p_rng: RandomNumberGenerator, rooms: Array) -> void:
	rng = p_rng
	all_rooms = rooms
	forget_chance = [0.3, 0.14, 0.05, 0.015][clampi(skill, 0, 3)]
	wrong_room_chance = [0.12, 0.05, 0.015, 0.0][clampi(skill, 0, 3)]


func _maybe_wrong(room: String) -> String:
	if all_rooms.size() > 1 and rng.randf() < wrong_room_chance:
		return String(all_rooms[rng.randi() % all_rooms.size()])
	return room


## Sighting of another player. Consecutive sightings in one room are merged.
func saw(t: float, who: int, room: String, with: Array) -> void:
	for k in range(entries.size() - 1, maxi(-1, entries.size() - 12), -1):
		var e: Dictionary = entries[k]
		if e["kind"] == "saw" and e["who"] == who:
			if e["room_true"] == room and t - float(e["t_end"]) < 8.0:
				e["t_end"] = t
				for w in with:
					if not (w in e["with"]):
						e["with"].append(w)
				return
			break
	if rng.randf() < forget_chance:
		return
	_push({"t": t, "t_end": t, "kind": "saw", "who": who, "room": _maybe_wrong(room), "room_true": room, "with": with.duplicate(), "note": ""})


## Important events are never forgotten.
func add(kind: String, t: float, who: int, room: String, note := "") -> void:
	_push({"t": t, "t_end": t, "kind": kind, "who": who, "room": room, "room_true": room, "with": [], "note": note})


func _push(e: Dictionary) -> void:
	entries.append(e)
	if entries.size() > MAX_ENTRIES:
		# drop the oldest plain sighting first
		for k in entries.size():
			if entries[k]["kind"] == "saw":
				entries.remove_at(k)
				return
		entries.remove_at(0)


func has_kind(kind: String, who := -1) -> bool:
	for e in entries:
		if e["kind"] == kind and (who < 0 or e["who"] == who):
			return true
	return false


## Last sighting of `who` (or {} if never seen).
func last_seen(who: int, before := INF) -> Dictionary:
	for k in range(entries.size() - 1, -1, -1):
		var e: Dictionary = entries[k]
		if e["kind"] == "saw" and e["who"] == who and float(e["t"]) <= before:
			return e
	return {}


## Who was seen in `room` between t0 and t1 (ids).
func seen_in_room(room: String, t0: float, t1: float) -> Array:
	var out: Array = []
	for e in entries:
		if e["kind"] == "saw" and e["room"] == room and float(e["t_end"]) >= t0 and float(e["t"]) <= t1:
			if not (e["who"] in out):
				out.append(e["who"])
	return out


## Was `who` seen in some room other than `room` between t0 and t1?
func seen_elsewhere(who: int, room: String, t0: float, t1: float) -> String:
	for e in entries:
		if e["kind"] == "saw" and e["who"] == who and float(e["t_end"]) >= t0 and float(e["t"]) <= t1 and e["room"] != room:
			return String(e["room"])
	return ""


func seen_in(who: int, room: String, t0: float, t1: float) -> bool:
	for e in entries:
		if e["kind"] == "saw" and e["who"] == who and e["room"] == room and float(e["t_end"]) >= t0 and float(e["t"]) <= t1:
			return true
	return false


## Text form for the LLM prompt (names resolved by `name_of`).
func to_text(name_of: Callable, since := 0.0, max_lines := 28) -> String:
	var lines: Array = []
	for e in entries:
		if float(e["t_end"]) < since and e["kind"] == "saw":
			continue
		var who := ""
		if int(e["who"]) >= 0:
			who = name_of.call(int(e["who"]))
		var t := "%ds" % int(e["t"])
		match String(e["kind"]):
			"saw":
				var span := "" if float(e["t_end"]) - float(e["t"]) < 2.0 else "-%ds" % int(e["t_end"])
				var with_txt := ""
				if e["with"].size() > 0:
					var names: Array = []
					for wid in e["with"]:
						names.append(name_of.call(int(wid)))
					with_txt = " (with " + ", ".join(names) + ")"
				lines.append("[%s%s] saw %s in %s%s" % [t, span, who, e["room"], with_txt])
			"saw_kill":
				lines.append("[%s] SAW %s KILL someone in %s" % [t, who, e["room"]])
			"saw_vent":
				lines.append("[%s] SAW %s use a vent in %s" % [t, who, e["room"]])
			"found_body":
				lines.append("[%s] found %s's body in %s" % [t, who, e["room"]])
			"task":
				lines.append("[%s] did task %s in %s" % [t, e["note"], e["room"]])
			"saw_scan":
				lines.append("[%s] watched %s do the medical scan in %s (proves crew)" % [t, who, e["room"]])
			"meeting":
				lines.append("[%s] %s" % [t, e["note"]])
			_:
				lines.append("[%s] %s %s %s" % [t, e["kind"], who, e["note"]])
	if lines.size() > max_lines:
		lines = lines.slice(lines.size() - max_lines)
	return "\n".join(lines)
