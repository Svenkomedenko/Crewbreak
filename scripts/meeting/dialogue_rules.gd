class_name DialogueRules
extends RefCounted
## Offline (rule-based) meeting dialogue. Used when there is no API key or an
## LLM request fails. Messages are filled from each bot's memory and styled by
## personality (lowercase, slang, typos) so they sound like real players.
## Also holds the message parser shared with the LLM mode (colors, rooms,
## intents) and the rule-based voting logic.

const ROOM_ALIASES := {
	"elec": "Electrical", "electric": "Electrical", "electrical": "Electrical",
	"nav": "Navigation", "navigation": "Navigation", "navi": "Navigation",
	"caf": "Cafeteria", "cafe": "Cafeteria", "cafeteria": "Cafeteria",
	"med": "Medbay", "medbay": "Medbay", "medical": "Medbay",
	"o2": "O2", "oxygen": "O2", "admin": "Admin", "reactor": "Reactor",
	"comms": "Communications", "communications": "Communications", "coms": "Communications",
	"sec": "Security", "security": "Security", "storage": "Storage", "shields": "Shields",
	"weapons": "Weapons", "weps": "Weapons", "engine": "Engine", "engines": "Engine",
	"lab": "Laboratory", "laboratory": "Laboratory", "greenhouse": "Greenhouse",
	"dropship": "Dropship", "mess": "Mess Hall", "messhall": "Mess Hall",
	"hub": "Central Hub", "furnace": "Furnace", "pumps": "Pump Station", "pump": "Pump Station",
	"cooling": "Cooling Tower", "control": "Control Room", "bay": "Engine Bay",
}

var game: Match
var rng: RandomNumberGenerator


func _init(p_game: Match) -> void:
	game = p_game
	rng = game.rng


# ---------------------------------------------------------------------------
# Parsing
# ---------------------------------------------------------------------------

static func words_of(text: String) -> PackedStringArray:
	var clean := text.to_lower()
	for ch in [",", ".", "!", "?", ":", ";", "\"", "'", "(", ")", "/", "-"]:
		clean = clean.replace(ch, " ")
	return clean.split(" ", false)


## Ids of actors whose colour name appears in the text.
func mentioned_ids(text: String) -> Array:
	var out: Array = []
	var words := words_of(text)
	for a in game.actors:
		var n := a.pname.to_lower()
		if n in words:
			out.append(a.id)
	return out


## Map room names (as used on the current map) found in the text.
func mentioned_rooms(text: String) -> Array:
	var out: Array = []
	var low := text.to_lower()
	var words := words_of(text)
	var valid: Array = []
	for r in game.map.rooms:
		valid.append(String(r["name"]))
	for r in valid:
		if low.find(r.to_lower()) >= 0 and not (r in out):
			out.append(r)
	for w in words:
		if ROOM_ALIASES.has(w):
			var name: String = ROOM_ALIASES[w]
			# "Engine" alias also matches "Engine Bay" on Ember Refinery.
			for r in valid:
				if (r == name or r.begins_with(name)) and not (r in out):
					out.append(r)
	return out


func parse(text: String) -> Dictionary:
	var low := text.to_lower()
	var words := words_of(text)
	var intent := {
		"mentions": mentioned_ids(text),
		"rooms": mentioned_rooms(text),
		"question": low.find("?") >= 0 or (words.size() > 0 and words[0] in ["where", "who", "what", "why", "how", "did", "were", "was", "wya", "wheres", "whos", "u", "you", "anyone"]),
		"where": "where" in words or "wya" in words or "wheres" in words,
		"who": "who" in words or "whos" in words,
		"accuse": false,
		"vouch": false,
		"skip": "skip" in words,
		"self_claim": false,
		"evidence": false,
	}
	for k in ["sus", "suss", "impostor", "imposter", "kill", "killed", "killer", "vote", "voting", "lying", "liar", "lie", "vented", "vent", "faking", "fake", "did it", "its", "it's", "sussy", "kicked"]:
		if k in words or (k.find(" ") >= 0 and low.find(k) >= 0):
			intent["accuse"] = true
	for k in ["safe", "clear", "cleared", "innocent", "trust", "not"]:
		if k in words:
			intent["vouch"] = true
	if intent["vouch"] and not ("sus" in words or "vote" in words):
		intent["accuse"] = false
	if low.find("i was") >= 0 or low.find("im in") >= 0 or low.find("i'm in") >= 0 or low.find("was in") >= 0 or low.find("i did") >= 0 or low.find("i was at") >= 0:
		intent["self_claim"] = true
	for k in ["saw", "seen", "vent", "vented", "body", "kill", "killed", "followed", "following", "near", "with", "running", "ran", "scan"]:
		if k in words:
			intent["evidence"] = true
	if intent["rooms"].size() > 0:
		intent["evidence"] = intent["evidence"] or intent["accuse"]
	return intent


# ---------------------------------------------------------------------------
# Style
# ---------------------------------------------------------------------------

func pick(arr: Array) -> String:
	return String(arr[rng.randi() % arr.size()])


func style(text: String, a: Actor) -> String:
	var t := text.to_lower()
	var p := a.personality
	var sk: int = a.brain.skill if a.brain else 1
	match p:
		"aggressive":
			if rng.randf() < 0.25:
				t = t.to_upper()
			if rng.randf() < 0.3:
				t = pick(["bro ", "yo ", "listen "]) + t
			if rng.randf() < 0.3:
				t += "!!"
		"nervous":
			if rng.randf() < 0.4:
				t = pick(["uh ", "wait ", "um ", "ok so "]) + t
			if rng.randf() < 0.3:
				t += pick(["...", " i swear", " pls"])
		"funny":
			if rng.randf() < 0.4:
				t += pick([" lmao", " lol", " xD", " lmaooo", " ngl lol"])
		"quiet":
			var ws := t.split(" ")
			if ws.size() > 6 and rng.randf() < 0.6:
				t = " ".join(ws.slice(0, 6))
		"detective":
			if rng.randf() < 0.3:
				t = pick(["ok so ", "logically ", "think about it, "]) + t
		"chill":
			if rng.randf() < 0.35:
				t += pick([" fr", " ngl", " tbh"])
		"dramatic":
			if rng.randf() < 0.3:
				t = pick(["omg ", "NO WAY ", "guys "]) + t
			if rng.randf() < 0.25:
				t += "!!!"
		_:
			if rng.randf() < 0.2:
				t = pick(["ok ", "hmm ", "well "]) + t
	# Typos (Easy bots type the sloppiest).
	var typo_chance: float = [0.03, 0.018, 0.01, 0.006][clampi(sk, 0, 3)]
	var max_typos: int = [2, 1, 1, 1][clampi(sk, 0, 3)]
	var chars := t.split("")
	var out := ""
	var k := 0
	while k < chars.size():
		var c: String = chars[k]
		if c != " " and max_typos > 0 and k > 0 and rng.randf() < typo_chance:
			max_typos -= 1
			match rng.randi() % 3:
				0:
					k += 1
					continue  # dropped letter
				1:
					if k + 1 < chars.size():
						out += chars[k + 1] + c  # swapped
						k += 2
						continue
				2:
					out += c + c  # doubled
					k += 1
					continue
		out += c
		k += 1
	return out.strip_edges()


# ---------------------------------------------------------------------------
# Facts about a bot (truthful for crew, invented for impostors)
# ---------------------------------------------------------------------------

## A public callout (caught lying, seen venting...) makes the other crew
## bots more suspicious too, weighted by how much they trust the caller.
func _spread(target: int, caller: int, amount: float) -> void:
	for o in game.actors:
		if o.is_bot and o.alive and not o.is_impostor and o.id != target and o.id != caller:
			var distrust: float = o.brain.suspicion.get(caller, 0.0)
			o.brain.add_suspicion(target, amount * (0.3 if distrust > 40.0 else 1.0))


func name_of(id: int) -> String:
	return game.actors[id].pname.to_lower()


## Where the bot will say it was this round. Crew: true. Impostor: a stable lie.
func alibi_room(a: Actor, ctx: Dictionary) -> String:
	var key := "claim_%d" % game.meeting_count
	if a.brain.has_meta(key):
		return a.brain.get_meta(key)
	var room := ""
	if not a.is_impostor:
		room = game.most_time_room(a.id, ctx["t0"], ctx["t1"])
		if rng.randf() < a.brain.memory.wrong_room_chance * 2.0:
			room = String(game.map.rooms[rng.randi() % game.map.rooms.size()]["name"])
	else:
		# Pick a plausible room away from the body (where a fake task is, ideally).
		var options: Array = []
		for t in a.tasks:
			var st := TaskSystem.current_station(t)
			if st < 0 and t["steps"].size() > 0:
				st = t["steps"][0]
			if st >= 0:
				options.append(game.map.area_name(game.map.stations[st]["pos"]))
		var true_room := game.most_time_room(a.id, ctx["t0"], ctx["t1"])
		if a.brain.skill >= 2 and true_room != ctx.get("body_room", "") and rng.randf() < 0.5:
			options = [true_room]  # experts stick close to the truth
		options = options.filter(func(r): return r != ctx.get("body_room", ""))
		if options.is_empty():
			for r in game.map.rooms:
				if r["name"] != ctx.get("body_room", ""):
					options.append(r["name"])
		room = String(options[rng.randi() % options.size()])
	a.brain.set_meta(key, room)
	return room


func alibi_task(a: Actor) -> String:
	for k in range(a.brain.memory.entries.size() - 1, -1, -1):
		var e: Dictionary = a.brain.memory.entries[k]
		if e["kind"] == "task":
			return String(e["note"]).to_lower()
	if a.tasks.size() > 0:
		return String(a.tasks[rng.randi() % a.tasks.size()]["name"]).to_lower()
	return "tasks"


func companions(a: Actor, room: String, ctx: Dictionary) -> Array:
	var out: Array = []
	if a.is_impostor:
		return out
	for e in a.brain.memory.entries:
		if e["kind"] == "saw" and e["room"] == room and float(e["t_end"]) >= ctx["t0"]:
			if game.actors[e["who"]].alive and not (e["who"] in out):
				out.append(e["who"])
	return out


func alibi_line(a: Actor, ctx: Dictionary) -> String:
	var room := alibi_room(a, ctx).to_lower()
	var task := alibi_task(a)
	var with := companions(a, alibi_room(a, ctx), ctx)
	if with.size() > 0 and rng.randf() < 0.7:
		var w := name_of(with[rng.randi() % with.size()])
		return pick(["i was in %s with %s" % [room, w], "i was in %s doing %s, %s was there" % [room, task, w],
			"%s and me were in %s" % [w, room], "was in %s w %s the whole time" % [room, w]])
	return pick(["i was in %s doing %s" % [room, task], "i was in %s" % room, "%s, doing %s" % [room, task],
		"i was doing %s in %s" % [task, room], "in %s the whole time" % room])


# ---------------------------------------------------------------------------
# Opening of a meeting
# ---------------------------------------------------------------------------

## Returns [{speaker: id, text}] for the start of a meeting.
func opening(ctx: Dictionary) -> Array:
	var out: Array = []
	var caller: Actor = game.actors[ctx["caller"]]
	var speakers := _alive_bots()
	if caller.is_bot and caller.alive:
		out.append({"speaker": caller.id, "text": style(_report_line(caller, ctx), caller)})
		var acc := _accusation_line(caller, ctx)
		if acc != "":
			out.append({"speaker": caller.id, "text": style(acc, caller)})
	speakers.shuffle()
	var n := mini(speakers.size(), rng.randi_range(3, 6))
	for k in n:
		var a: Actor = speakers[k]
		if a == caller:
			continue
		var roll := rng.randf()
		var line := ""
		if roll < 0.3:
			line = pick(["where", "where was body", "who", "wait who died", "where??", "who is it", "what happened"]) if ctx["kind"] == "report" else pick(["why the meeting", "what happened", "who called", "why"])
		elif roll < 0.75:
			line = alibi_line(a, ctx)
		else:
			line = _accusation_line(a, ctx)
			if line == "":
				line = pick(["idk anything", "didnt see anything", "no info", "i got nothing", "i was just doing tasks"])
		out.append({"speaker": a.id, "text": style(line, a)})
	return out


func _report_line(caller: Actor, ctx: Dictionary) -> String:
	if ctx["kind"] == "report":
		var v := name_of(ctx["body_victim"])
		var r := String(ctx["body_room"]).to_lower()
		return pick(["%s dead in %s" % [v, r], "body in %s" % r, "found %s in %s" % [v, r], "%s's body is in %s" % [v, r],
			"%s is dead, %s" % [v, r], "just found %s in %s" % [v, r]])
	# emergency
	var sus: int = caller.brain.most_suspicious(game.alive_ids())
	if sus >= 0 and caller.brain.memory.has_kind("saw_vent", sus) and not caller.is_impostor:
		return pick(["%s VENTED i saw it" % name_of(sus), "i saw %s vent" % name_of(sus), "%s just came out of a vent" % name_of(sus)])
	return pick(["called it cuz someone is sus", "lets talk", "i got a bad feeling", "where is everyone", "just wanna check something"])


func _accusation_line(a: Actor, ctx: Dictionary) -> String:
	if a.is_impostor:
		return _impostor_blame(a, ctx)
	var sus: int = a.brain.most_suspicious(game.alive_ids())
	if sus < 0 or game.actors[sus] == a:
		return ""
	var s := name_of(sus)
	if a.brain.memory.has_kind("saw_kill", sus):
		return pick(["%s killed them i saw it" % s, "it was %s, i literally watched it" % s, "%s KILLED. vote %s" % [s, s]])
	if a.brain.memory.has_kind("saw_vent", sus):
		return pick(["%s vented" % s, "saw %s in a vent" % s, "%s came out of a vent bro" % s])
	var body_room := String(ctx.get("body_room", ""))
	if body_room != "" and a.brain.memory.seen_in(sus, body_room, ctx["t0"], ctx["t1"]):
		return pick(["%s was in %s right before" % [s, body_room.to_lower()], "i saw %s near %s" % [s, body_room.to_lower()],
			"%s was coming from %s" % [s, body_room.to_lower()]])
	if a.brain.suspicion.get(sus, 0.0) > 35.0:
		return pick(["%s sus ngl" % s, "kinda sus %s" % s, "%s is acting weird" % s, "i dont trust %s" % s])
	return ""


func _impostor_blame(a: Actor, ctx: Dictionary) -> String:
	# Blame a crewmate subtly; never a teammate.
	var crew: Array = []
	for b in game.actors:
		if b.alive and not b.is_impostor and b != a:
			crew.append(b)
	if crew.is_empty() or rng.randf() < 0.35:
		return ""
	var target: Actor = crew[rng.randi() % crew.size()]
	var s := target.pname.to_lower()
	var room := String(ctx.get("body_room", "")).to_lower()
	if a.brain.skill >= 2:
		return pick(["idk %s was kinda following me" % s, "where was %s tho" % s, "%s hasnt said anything" % s, "%s was walking away from %s" % [s, room if room != "" else "there"]])
	return pick(["%s sus" % s, "its %s" % s, "vote %s" % s, "%s did it" % s])


func _alive_bots() -> Array:
	var out: Array = []
	for a in game.actors:
		if a.is_bot and a.alive:
			out.append(a)
	return out


# ---------------------------------------------------------------------------
# Reactions between bots (keeps the chat going)
# ---------------------------------------------------------------------------

## A bot just said `text`. Returns a few reactions from others.
func react_to_bot(speaker: Actor, text: String, ctx: Dictionary) -> Array:
	var out: Array = []
	var it := parse(text)
	if it["accuse"] and it["mentions"].size() > 0:
		var target_id: int = it["mentions"][0]
		var target: Actor = game.actors[target_id]
		if target.is_bot and target.alive and target != speaker:
			out.append({"speaker": target.id, "text": style(_defense(target, speaker, ctx), target)})
			for b in _alive_bots():
				if b == speaker or b == target or rng.randf() > 0.35:
					continue
				var line := _opinion_on(b, target, ctx)
				if line != "":
					out.append({"speaker": b.id, "text": style(line, b)})
					break
	elif it["self_claim"] and it["rooms"].size() > 0 and rng.randf() < 0.5:
		var room: String = it["rooms"][0]
		for b in _alive_bots():
			if b == speaker:
				continue
			if b.brain.memory.seen_in(speaker.id, room, ctx["t0"], ctx["t1"]) and rng.randf() < 0.6:
				out.append({"speaker": b.id, "text": style(pick(["yeah i saw %s there" % speaker.pname.to_lower(), "can confirm", "ye %s was in %s" % [speaker.pname.to_lower(), room.to_lower()]]), b)})
				break
			var elsewhere: String = b.brain.memory.seen_elsewhere(speaker.id, room, ctx["t1"] - 20.0, ctx["t1"])
			if elsewhere != "" and not b.is_impostor and rng.randf() < 0.7:
				out.append({"speaker": b.id, "text": style(pick(["wait no i saw u in %s" % elsewhere.to_lower(), "%s?? u were in %s" % [room.to_lower(), elsewhere.to_lower()], "thats a lie, %s was in %s" % [speaker.pname.to_lower(), elsewhere.to_lower()]]), b)})
				b.brain.add_suspicion(speaker.id, 25.0)
				_spread(speaker.id, b.id, 12.0)
				break
	return out


func _defense(target: Actor, accuser: Actor, ctx: Dictionary) -> String:
	var acc := accuser.pname.to_lower()
	var alibi := alibi_line(target, ctx)
	var opts := [
		"what?? %s" % alibi,
		"bro i literally just got there",
		"wasnt me, %s" % alibi,
		"%s why me. %s" % [acc, alibi],
		"self report much %s?" % acc if ctx["caller"] == accuser.id else "%s ur sus for saying that" % acc,
		"no proof lol",
		"im crew i swear, %s" % alibi,
	]
	if target.brain.memory.has_kind("saw_scan", target.id) or _scanned_witnessed(target):
		opts.append("i did scan, ask anyone")
	return pick(opts)


func _scanned_witnessed(a: Actor) -> bool:
	for b in _alive_bots():
		if b != a and b.brain.memory.has_kind("saw_scan", a.id):
			return true
	return false


## What bot `b` thinks about `target` being accused.
func _opinion_on(b: Actor, target: Actor, ctx: Dictionary) -> String:
	var t := target.pname.to_lower()
	if b.is_impostor:
		if target.is_impostor:
			return pick(["idk %s seems fine" % t, "nah i dont think its %s" % t, "skip, no evidence"])
		return pick(["yeah %s kinda sus" % t, "true", "i agree", "%s was acting weird" % t])
	if b.brain.memory.has_kind("saw_scan", target.id):
		return pick(["%s scanned, i saw it" % t, "nah %s is clear, watched them scan" % t])
	var room := alibi_room(target, ctx) if not target.is_impostor else ""
	if room != "" and b.brain.memory.seen_in(target.id, room, ctx["t0"], ctx["t1"]):
		return pick(["%s was with me tho" % t, "nah i saw %s in %s" % [t, room.to_lower()]])
	if b.brain.suspicion.get(target.id, 0.0) > 30.0:
		return pick(["yeah %s sus" % t, "agree", "i was thinking the same", "ye vote %s" % t])
	if rng.randf() < 0.5:
		return pick(["any proof?", "idk", "hmm", "skip?? no evidence", "where was %s" % t])
	return ""


# ---------------------------------------------------------------------------
# Replies to the human player
# ---------------------------------------------------------------------------

## Builds bot replies to a human chat message. Also updates suspicion so the
## player's arguments influence the votes.
func reply_to_player(text: String, ctx: Dictionary) -> Array:
	var out: Array = []
	var it := parse(text)
	var me := game.player
	var mentioned: Array = []
	for id in it["mentions"]:
		var a: Actor = game.actors[id]
		if a.is_bot and a.alive:
			mentioned.append(a)
	var replied: Array = []
	# 1) Accusation
	if it["accuse"] and mentioned.size() > 0:
		var target: Actor = mentioned[0]
		out.append({"speaker": target.id, "text": style(_defense(target, me, ctx), target)})
		replied.append(target)
		var agree := 0
		for b in _alive_bots():
			if b == target or replied.size() >= 3:
				continue
			var line := _judge_player_accusation(b, target, it, ctx)
			if line != "":
				out.append({"speaker": b.id, "text": style(line, b)})
				replied.append(b)
				agree += 1
	# 2) Question to someone
	elif it["question"] and mentioned.size() > 0:
		for a in mentioned:
			var line := alibi_line(a, ctx)
			if it["who"]:
				var sus: int = a.brain.most_suspicious(game.alive_ids())
				line = pick(["idk maybe %s" % name_of(sus), "%s tbh" % name_of(sus)]) if sus >= 0 else pick(["no idea", "idk tbh"])
			out.append({"speaker": a.id, "text": style(line, a)})
			replied.append(a)
	# 3) Player claims an alibi
	if it["self_claim"] and it["rooms"].size() > 0:
		var room: String = it["rooms"][0]
		var prev: String = ctx.get("player_prev_claim", "")
		var last_meeting: String = ctx.get("player_last_meeting_claim", "")
		for b in _alive_bots():
			if b in replied or replied.size() >= 4:
				continue
			var saw_there: bool = b.brain.memory.seen_in(me.id, room, ctx["t0"], ctx["t1"])
			var elsewhere: String = b.brain.memory.seen_elsewhere(me.id, room, ctx["t1"] - 25.0, ctx["t1"])
			var was_there := game.most_time_room(b.id, ctx["t0"], ctx["t1"]) == room
			var line := ""
			if b.is_impostor:
				if rng.randf() < 0.25:
					line = pick(["ok", "sure", "hm ok"])
			elif saw_there:
				line = pick(["yeah i saw u in %s" % room.to_lower(), "true %s was there" % me.pname.to_lower(), "can confirm"])
				b.brain.add_suspicion(me.id, -15.0)
			elif elsewhere != "":
				line = pick(["nah i saw u in %s" % elsewhere.to_lower(), "lie, u were in %s" % elsewhere.to_lower(), "%s?? i saw you in %s" % [room.to_lower(), elsewhere.to_lower()]])
				b.brain.add_suspicion(me.id, 35.0)
				_spread(me.id, b.id, 10.0)
			elif was_there:
				line = pick(["nah i was in %s and didnt see you" % room.to_lower(), "i was in %s tho, never saw u" % room.to_lower()])
				b.brain.add_suspicion(me.id, 25.0)
			elif prev != "" and prev != room and b.brain.skill >= 2:
				line = "wait u just said %s" % prev.to_lower()
				b.brain.add_suspicion(me.id, 30.0)
			elif last_meeting != "" and last_meeting == room and b.brain.skill >= 2 and rng.randf() < 0.4:
				line = "last meeting you said %s too lol, doing what" % room.to_lower()
				b.brain.add_suspicion(me.id, 8.0)
			if line != "":
				out.append({"speaker": b.id, "text": style(line, b)})
				replied.append(b)
	# 4) Skip
	if it["skip"] and out.size() < 2:
		for b in _alive_bots():
			if rng.randf() < 0.4:
				var sus: int = b.brain.most_suspicious(game.alive_ids())
				var line := pick(["ye skip", "skip", "ok skip", "fine skip"]) if sus < 0 else pick(["no dont skip, %s is sus" % name_of(sus), "vote %s not skip" % name_of(sus)])
				out.append({"speaker": b.id, "text": style(line, b)})
				if out.size() >= 2:
					break
	# 5) General "who / where" questions
	if out.is_empty() and it["question"]:
		var bots := _alive_bots()
		bots.shuffle()
		for b in bots.slice(0, 2):
			var line := ""
			if it["where"] and ctx["kind"] == "report":
				line = pick(["%s" % String(ctx["body_room"]).to_lower(), "body was in %s" % String(ctx["body_room"]).to_lower()])
			elif it["who"]:
				var sus: int = b.brain.most_suspicious(game.alive_ids())
				line = ("%s sus" % name_of(sus)) if sus >= 0 else pick(["no clue", "idk"])
			else:
				line = alibi_line(b, ctx)
			out.append({"speaker": b.id, "text": style(line, b)})
	# 6) Anyone mentioned by colour always answers.
	for a in mentioned:
		if not (a in replied):
			out.append({"speaker": a.id, "text": style(pick(["what", "yeah?", "im here", "what about me", "?", alibi_line(a, ctx)]), a)})
	# 7) Fallback: someone reacts so the player is never ignored.
	if out.is_empty():
		var bots := _alive_bots()
		if bots.size() > 0:
			var b: Actor = bots[rng.randi() % bots.size()]
			out.append({"speaker": b.id, "text": style(pick(["true", "ok", "hm", "idk", "fr", "ok but who", "agreed"]), b)})
	return out


## How bot `b` reacts to the human accusing `target`. Updates suspicion.
func _judge_player_accusation(b: Actor, target: Actor, it: Dictionary, ctx: Dictionary) -> String:
	var t := target.pname.to_lower()
	var me := game.player
	if b.is_impostor:
		if target.is_impostor:
			if rng.randf() < 0.5:
				b.brain.add_suspicion(me.id, 10.0)
				return pick(["random accusation lol", "proof?", "nah %s was doing tasks" % t])
			return ""
		if rng.randf() < 0.55:
			return pick(["yeah %s sus" % t, "true", "vote %s" % t, "i was thinking that too"])
		return ""
	var supports: bool = b.brain.suspicion.get(target.id, 0.0) >= 30.0 or b.brain.memory.has_kind("saw_vent", target.id) or b.brain.memory.has_kind("saw_kill", target.id)
	var body_room := String(ctx.get("body_room", ""))
	if body_room != "" and b.brain.memory.seen_in(target.id, body_room, ctx["t0"], ctx["t1"]):
		supports = true
	var clears: bool = b.brain.memory.has_kind("saw_scan", target.id)
	var alibi_room_t := alibi_room(target, ctx)
	if not target.is_impostor and b.brain.memory.seen_in(target.id, alibi_room_t, ctx["t0"], ctx["t1"]):
		clears = true
	if clears:
		b.brain.add_suspicion(me.id, 15.0 if not it["evidence"] else 8.0)
		return pick(["nah %s is clear" % t, "%s was with me" % t, "no way, i saw %s scan" % t if b.brain.memory.has_kind("saw_scan", target.id) else "%s was in %s with me" % [t, alibi_room_t.to_lower()], "why %s tho, kinda sus of you %s" % [t, me.pname.to_lower()]])
	if supports:
		b.brain.add_suspicion(target.id, 30.0)
		return pick(["yeah i saw %s near %s" % [t, body_room.to_lower()] if body_room != "" else "yeah %s sus" % t, "agree, %s" % t, "facts", "i believe you, vote %s" % t])
	if it["evidence"]:
		b.brain.add_suspicion(target.id, 18.0)
		if rng.randf() < 0.5:
			return pick(["hm ok thats sus", "where did u see that", "ok %s explain" % t])
		return ""
	# Random accusation without evidence -> suspicious of the accuser.
	b.brain.add_suspicion(me.id, 10.0)
	b.brain.add_suspicion(target.id, 3.0)
	if rng.randf() < 0.6:
		return pick(["any evidence?", "why tho", "u got proof?", "thats random", "%s why are u pushing %s so hard" % [me.pname.to_lower(), t], "skip no evidence"])
	return ""


# ---------------------------------------------------------------------------
# Voting
# ---------------------------------------------------------------------------

## Rule-based vote for one bot: an actor id or -1 for skip.
func decide_vote(b: Actor, ctx: Dictionary) -> int:
	var alive := game.alive_ids()
	var sk: int = b.brain.skill
	if b.is_impostor:
		# Bandwagon on the most accused crewmate, never on a teammate.
		var best := -1
		var bv := -INF
		for id in alive:
			var a: Actor = game.actors[id]
			if a.is_impostor or a == b:
				continue
			var heat := float(ctx["accusations"].get(id, 0)) * 10.0 + rng.randf_range(0, 15)
			if heat > bv:
				bv = heat
				best = id
		if sk == 0:
			return best
		if bv < 15.0 and rng.randf() < 0.5:
			return -1
		return best
	if sk == 0 and rng.randf() < 0.3:
		var cand: Array = alive.filter(func(id): return id != b.id)
		return cand[rng.randi() % cand.size()] if cand.size() > 0 else -1
	var threshold: float = [12.0, 22.0, 30.0, 34.0][sk]
	var best_id := -1
	var best_v := threshold
	for id in alive:
		if id == b.id:
			continue
		var v: float = b.brain.suspicion.get(id, 0.0) + float(ctx["accusations"].get(id, 0)) * [6.0, 4.0, 3.0, 2.0][sk]
		if v > best_v:
			best_v = v
			best_id = id
	return best_id
