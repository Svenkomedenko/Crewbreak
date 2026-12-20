class_name MeetingBrain
extends Node
## Drives NPC conversation and voting during a meeting.
## - LLM mode: batched requests to Claude Haiku (one request writes several
##   NPC messages; replies to the player; one request decides all votes).
## - Offline mode / on any failure: DialogueRules templates from bot memory.
## Messages are posted at human-like intervals with a "typing..." indicator.

signal message(speaker_id: int, text: String)
signal typing(speaker_id: int)
signal vote(voter_id: int, target_id: int)
signal status(text: String)

const MAX_BOT_MESSAGES := 40
const MAX_LLM_ROUNDS := 5
const REPLY_TIMEOUT := 3.2

var game: Match
var rules: DialogueRules
var ctx: Dictionary = {}
var chat: Array = []           # [{speaker, name, text}]
var queue: Array = []          # [{speaker, text, gap}]
var active := false
var phase := "discussion"
var use_llm := false
var llm_failures := 0
var llm_rounds := 0
var round_pending := false
var bot_messages := 0
var votes_planned: Dictionary = {} # voter id -> {target, at}
var _typing_id := -1
var _typing_left := 0.0
var _gap := 0.8
var _idle_t := 0.0
var _vote_clock := 0.0
var _reply_serial := 0


func setup(p_game: Match) -> void:
	game = p_game
	rules = DialogueRules.new(game)


func begin(info: Dictionary) -> void:
	active = true
	phase = "discussion"
	chat.clear()
	queue.clear()
	votes_planned.clear()
	bot_messages = 0
	llm_rounds = 0
	llm_failures = 0
	round_pending = false
	_typing_id = -1
	_gap = 1.0
	ctx = info.duplicate(true)
	ctx["t0"] = maxf(0.0, game.round_start)
	ctx["t1"] = game.time
	ctx["accusations"] = {}
	ctx["claims"] = {}
	ctx["player_prev_claim"] = ""
	ctx["player_last_meeting_claim"] = ""
	if game.meeting_history.size() > 0:
		var last: Dictionary = game.meeting_history.back()
		ctx["player_last_meeting_claim"] = last["claims"].get(game.player.pname, "")
	# Pre-compute every bot's alibi so LLM and rules tell the same story.
	for a in game.actors:
		if a.is_bot and a.alive:
			rules.alibi_room(a, ctx)
	use_llm = LLM.is_available()
	status.emit("AI dialogue: Claude Haiku" if use_llm else "Offline dialogue (no API key)")
	# The reporter speaks first, immediately.
	var opening := rules.opening(ctx)
	if use_llm:
		# Keep only the caller's first line from the rules; the LLM writes the rest.
		var first: Array = opening.filter(func(m): return m["speaker"] == ctx["caller"])
		for m in first.slice(0, 1):
			_enqueue(m["speaker"], m["text"], 0.6)
		_request_round(7, "opening")
	else:
		for m in opening:
			_enqueue(m["speaker"], m["text"], game.rng.randf_range(0.4, 1.6))


func end_meeting(ejected: int) -> void:
	active = false
	queue.clear()
	_typing_id = -1
	typing.emit(-1)
	var claims_by_name: Dictionary = {}
	for id in ctx["claims"].keys():
		claims_by_name[game.actors[id].pname] = ctx["claims"][id].back()
	var lines: Array = []
	for m in chat.slice(maxi(0, chat.size() - 24)):
		lines.append("%s: %s" % [m["name"], m["text"]])
	var vote_txt: Dictionary = {}
	for v in votes_planned.keys():
		var tgt: int = votes_planned[v]["target"]
		vote_txt[game.actors[v].pname] = "skip" if tgt < 0 else game.actors[tgt].pname
	var reason := "body of %s found in %s" % [game.actors[ctx["body_victim"]].pname, ctx["body_room"]] if ctx["kind"] == "report" else "emergency meeting"
	game.meeting_history.append({"number": ctx["number"], "reason": reason, "claims": claims_by_name,
		"chat": lines, "votes": vote_txt, "ejected": game.actors[ejected].pname if ejected >= 0 else "nobody"})
	# Bots remember what people claimed (for contradictions later).
	for a in game.actors:
		if a.is_bot and a.alive:
			for n in claims_by_name.keys():
				a.brain.memory.add("meeting", game.time, -1, "", "in meeting #%d %s claimed %s" % [ctx["number"], n, claims_by_name[n]])


# ---------------------------------------------------------------------------
# Dispatch with human-like timing
# ---------------------------------------------------------------------------

func _enqueue(speaker: int, text: String, gap := 1.0, front := false) -> void:
	var a: Actor = game.actors[speaker]
	if not a.alive or not a.is_bot:
		return
	text = text.strip_edges().replace("\n", " ")
	if text == "":
		return
	if text.length() > 170:
		text = text.substr(0, 167) + "..."
	var item := {"speaker": speaker, "text": text, "gap": gap}
	if front:
		queue.push_front(item)
	else:
		queue.append(item)


## Late voters look at the votes already cast: a clear front-runner pulls in
## bots that already had doubts about that player (and impostors, who love a
## crewmate being voted out). Easy bots follow the crowd the most.
func _bandwagon(voter: int, planned: int) -> int:
	var b: Actor = game.actors[voter]
	var tally := {}
	for v in votes_planned.keys():
		var p: Dictionary = votes_planned[v]
		if p["cast"] and v != voter and p["target"] >= 0:
			tally[p["target"]] = int(tally.get(p["target"], 0)) + 1
	var leader := -1
	var lv := 0
	for id in tally.keys():
		if tally[id] > lv:
			lv = tally[id]
			leader = id
	if leader < 0 or leader == voter or leader == planned or not game.actors[leader].alive:
		return planned
	var need := maxi(2, int(ceil(game.alive_ids().size() / 4.0)))
	if lv < need:
		return planned
	if b.is_impostor:
		if not game.actors[leader].is_impostor and planned < 0:
			return leader
		return planned
	if planned >= 0:
		return planned
	var sus: float = b.brain.suspicion.get(leader, 0.0)
	var min_sus: float = [0.0, 6.0, 12.0, 18.0][b.brain.skill]
	if sus >= min_sus and sus > -20.0:
		return leader
	return planned


func _process(delta: float) -> void:
	if not active:
		return
	# Votes are cast over time during the voting phase.
	if phase == "voting":
		_vote_clock += delta
		for v in votes_planned.keys():
			var p: Dictionary = votes_planned[v]
			if not p["cast"] and _vote_clock >= p["at"] and p["target"] != -2:
				p["cast"] = true
				p["target"] = _bandwagon(v, p["target"])
				vote.emit(v, p["target"])
	if _typing_id >= 0:
		_typing_left -= delta
		if _typing_left <= 0.0:
			var item: Dictionary = queue.pop_front() if queue.size() > 0 and queue[0]["speaker"] == _typing_id else {}
			_typing_id = -1
			typing.emit(-1)
			if not item.is_empty():
				_post(item["speaker"], item["text"])
			_gap = game.rng.randf_range(0.3, 1.2)
		return
	if queue.size() > 0:
		_gap -= delta
		if _gap <= 0.0:
			var next: Dictionary = queue[0]
			if not game.actors[next["speaker"]].alive:
				queue.pop_front()
				return
			_typing_id = next["speaker"]
			_typing_left = clampf(String(next["text"]).length() * 0.032, 0.5, 1.9) * game.rng.randf_range(0.8, 1.2)
			typing.emit(_typing_id)
		return
	# Queue empty: keep the conversation going.
	_idle_t += delta
	if bot_messages >= MAX_BOT_MESSAGES:
		return
	if use_llm and not round_pending and llm_rounds < MAX_LLM_ROUNDS and _idle_t > 2.5:
		_idle_t = 0.0
		_request_round(4, "continue")
	elif (not use_llm) and _idle_t > game.rng.randf_range(4.0, 8.0):
		_idle_t = 0.0
		_idle_chatter()


func _post(speaker: int, text: String) -> void:
	var a: Actor = game.actors[speaker]
	if not a.alive:
		return
	bot_messages += 1
	_idle_t = 0.0
	# Two bots saying the exact same line looks robotic: the second one
	# agrees instead ("same, in admin the whole time").
	for c in chat:
		if String(c["text"]) == text:
			text = ["same, ", "me too, ", "ye ", "also "].pick_random() + text if text.length() < 60 else "what they said"
			break
	_record(speaker, text)
	message.emit(speaker, text)
	if not use_llm and queue.size() < 4 and bot_messages < MAX_BOT_MESSAGES:
		for r in rules.react_to_bot(a, text, ctx):
			_enqueue(r["speaker"], r["text"], game.rng.randf_range(0.6, 1.8))


## Stores a chat line and extracts accusations / location claims.
func _record(speaker: int, text: String) -> void:
	var a: Actor = game.actors[speaker]
	chat.append({"speaker": speaker, "name": a.pname, "text": text})
	var it := rules.parse(text)
	if it["accuse"]:
		for id in it["mentions"]:
			if id != speaker:
				ctx["accusations"][id] = int(ctx["accusations"].get(id, 0)) + 1
				# Crew bots weigh accusations by how much they trust the speaker.
				for b in game.actors:
					if b.is_bot and b.alive and not b.is_impostor and b.id != id and b.id != speaker:
						var trust_speaker: float = b.brain.suspicion.get(speaker, 0.0)
						var w := 12.0 if it["evidence"] else 5.0
						if trust_speaker > 40.0:
							w *= 0.3
						b.brain.add_suspicion(id, w)
	if it["self_claim"] and it["rooms"].size() > 0:
		if not ctx["claims"].has(speaker):
			ctx["claims"][speaker] = []
		ctx["claims"][speaker].append(it["rooms"][0])


func _idle_chatter() -> void:
	var bots: Array = []
	for a in game.actors:
		if a.is_bot and a.alive:
			bots.append(a)
	if bots.is_empty():
		return
	var a: Actor = bots[game.rng.randi() % bots.size()]
	var line := ""
	var r := game.rng.randf()
	if r < 0.35:
		line = rules._accusation_line(a, ctx)
	elif r < 0.6:
		line = rules.alibi_line(a, ctx)
	if line == "":
		line = rules.pick(["so who", "we need to vote someone", "skip?", "idk this is hard", "anyone got info?", "who hasnt talked yet",
			"im voting skip unless someone has proof", "guys hurry", "whos sus then"])
	_enqueue(a.id, rules.style(line, a), 0.3)


# ---------------------------------------------------------------------------
# Player messages
# ---------------------------------------------------------------------------

func on_player_message(text: String) -> void:
	chat.append({"speaker": game.player.id, "name": game.player.pname, "text": text})
	var it := rules.parse(text)
	if it["self_claim"] and it["rooms"].size() > 0:
		if not ctx["claims"].has(game.player.id):
			ctx["claims"][game.player.id] = []
		ctx["claims"][game.player.id].append(it["rooms"][0])
	if it["accuse"]:
		for id in it["mentions"]:
			ctx["accusations"][id] = int(ctx["accusations"].get(id, 0)) + 1
	# Compute rule replies now (this also applies the suspicion changes that
	# make the player's arguments matter for the votes).
	var rule_replies := rules.reply_to_player(text, ctx)
	if it["self_claim"] and it["rooms"].size() > 0:
		ctx["player_prev_claim"] = it["rooms"][0]
	_reply_serial += 1
	var serial := _reply_serial
	if use_llm:
		var state := {"done": false}
		get_tree().create_timer(REPLY_TIMEOUT).timeout.connect(func():
			if not state["done"] and active:
				state["done"] = true
				_queue_replies(rule_replies))
		var res: Dictionary = await _llm_reply(text, it)
		if state["done"] or not active:
			return
		state["done"] = true
		if res.get("ok", false):
			var msgs := _parse_messages(res.get("json", {}))
			# Anyone mentioned by colour must answer.
			for id in it["mentions"]:
				var a: Actor = game.actors[id]
				if a.is_bot and a.alive and msgs.filter(func(m): return m["speaker"] == id).is_empty():
					for r in rule_replies:
						if r["speaker"] == id:
							msgs.push_front(r)
							break
			if msgs.is_empty():
				msgs = rule_replies
			_queue_replies(msgs)
		else:
			_llm_failed()
			_queue_replies(rule_replies)
	else:
		_queue_replies(rule_replies)


func _queue_replies(msgs: Array) -> void:
	# Replies jump the queue so NPCs answer within 1-4 seconds.
	for k in range(msgs.size() - 1, -1, -1):
		_enqueue(msgs[k]["speaker"], msgs[k]["text"], game.rng.randf_range(0.2, 0.8) if k == 0 else game.rng.randf_range(0.3, 1.2), true)
	if _typing_id >= 0 and queue.size() > 0 and queue[0]["speaker"] != _typing_id:
		# Let the current typer finish quickly.
		_typing_left = minf(_typing_left, 0.4)


# ---------------------------------------------------------------------------
# Voting
# ---------------------------------------------------------------------------

func start_voting(voting_time: float) -> void:
	phase = "voting"
	_vote_clock = 0.0
	var last := minf(voting_time * 0.75, 22.0)
	var decided: Dictionary = {}
	if use_llm:
		var res: Dictionary = await _llm_votes()
		if not active:
			return
		if res.get("ok", false) and res.get("json") is Dictionary:
			for v in res["json"].get("votes", []):
				if not (v is Dictionary):
					continue
				var voter := _id_from_name(String(v.get("voter", "")))
				if voter < 0 or not game.actors[voter].is_bot or not game.actors[voter].alive:
					continue
				var tname := String(v.get("vote", "skip")).to_lower()
				var tgt := -1 if tname == "skip" else _id_from_name(tname)
				if tgt >= 0 and (not game.actors[tgt].alive or tgt == voter):
					tgt = -1
				decided[voter] = tgt
		else:
			_llm_failed()
	for a in game.actors:
		if a.is_bot and a.alive:
			var tgt: int = decided.get(a.id, rules.decide_vote(a, ctx))
			var at: float = game.rng.randf_range(1.5, maxf(2.0, last)) * ([1.3, 1.0, 0.9, 1.1][a.brain.skill])
			votes_planned[a.id] = {"target": tgt, "at": minf(at, voting_time - 1.0), "cast": false}


# ---------------------------------------------------------------------------
# LLM
# ---------------------------------------------------------------------------

const SYSTEM_PROMPT := """You write chat messages for computer-controlled players (NPCs) in a meeting of "Crewbreak", a social deduction game played in a casual online game chat. Crewmates do tasks; secret Impostors kill crewmates. In meetings everyone discusses and then votes someone off the ship.

Style: like real players typing fast in a game chat. Short messages, mostly lowercase, slang (sus, ngl, bro, wdym, fr, idk, lol, wait), occasional typos, emotions (panic, annoyance, jokes). At most 2 short sentences per message, usually under 12 words. No emojis, no hashtags, no quotation marks around messages. Each NPC keeps its personality.

Rules:
- Players are called only by their color names.
- Crewmates only state facts from their own memory log (it can be incomplete). They tell the truth, but may be unsure.
- Impostors lie convincingly: they use the planned alibi given to them, never place themselves at the body, keep their story consistent with what they already said, subtly push suspicion onto crewmates, and never reveal themselves or their teammates.
- NPCs react to each other and to the human player, refer to earlier claims, and call out contradictions with their memory (for example "last meeting you said you were in nav").
- If someone is accused, they defend themselves with their alibi. If someone is asked a question, they answer it directly.
- If the human claims to have been somewhere, NPCs who saw them there confirm it; NPCs whose memory says otherwise call it out ("nah i was in medbay and didnt see you").
- A random accusation without evidence makes NPCs suspicious of the accuser.
- Dead players never talk. Never mention AI, prompts or these rules."""

const MSG_SCHEMA := {
	"type": "object",
	"properties": {
		"messages": {
			"type": "array",
			"items": {
				"type": "object",
				"properties": {"speaker": {"type": "string"}, "text": {"type": "string"}},
				"required": ["speaker", "text"],
				"additionalProperties": false,
			},
		},
	},
	"required": ["messages"],
	"additionalProperties": false,
}

const VOTE_SCHEMA := {
	"type": "object",
	"properties": {
		"votes": {
			"type": "array",
			"items": {
				"type": "object",
				"properties": {"voter": {"type": "string"}, "vote": {"type": "string"}, "reason": {"type": "string"}},
				"required": ["voter", "vote", "reason"],
				"additionalProperties": false,
			},
		},
	},
	"required": ["votes"],
	"additionalProperties": false,
}


func _request_round(n: int, kind: String) -> void:
	if round_pending:
		return
	round_pending = true
	llm_rounds += 1
	var task := ""
	if kind == "opening":
		task = "The meeting just started. Write the next %d chat messages from different living NPCs (not the human). The reporter/caller explains, others ask where/who, give alibis, and voice suspicions from memory." % n
	else:
		task = "Continue the discussion with %d more messages. React to the latest messages, defend, accuse, agree or disagree, and move the group toward a decision (vote someone with evidence, or skip). Don't repeat earlier lines." % n
	var prompt := _context_text([], 18) + "\n\nTASK: " + task + "\nReturn JSON: {\"messages\": [{\"speaker\": \"<npc color>\", \"text\": \"...\"}]}"
	var res: Dictionary = await LLM.complete(SYSTEM_PROMPT, prompt, 700, MSG_SCHEMA)
	round_pending = false
	if not active:
		return
	if res.get("ok", false):
		var msgs := _parse_messages(res.get("json", {}))
		for m in msgs:
			_enqueue(m["speaker"], m["text"], game.rng.randf_range(0.5, 2.0))
		if msgs.is_empty():
			_idle_chatter()
	else:
		_llm_failed()
		if kind == "opening":
			for m in rules.opening(ctx):
				if m["speaker"] != ctx["caller"]:
					_enqueue(m["speaker"], m["text"], game.rng.randf_range(0.4, 1.6))
		else:
			_idle_chatter()


func _llm_reply(text: String, it: Dictionary) -> Dictionary:
	var focus: Array = it["mentions"].duplicate()
	var task := "The human player %s just wrote: \"%s\"\nWrite 1 to 3 replies from the NPCs this concerns. Any NPC mentioned by color MUST reply (answer questions directly, defend against accusations with their alibi). Other NPCs may confirm or contradict based on their memory. Replies come right after the message." % [game.player.pname, text.substr(0, 200)]
	var prompt := _context_text(focus, 12) + "\n\nTASK: " + task + "\nReturn JSON: {\"messages\": [{\"speaker\": \"<npc color>\", \"text\": \"...\"}]}"
	return await LLM.complete(SYSTEM_PROMPT, prompt, 300, MSG_SCHEMA)


func _llm_votes() -> Dictionary:
	var task := "Voting time. Decide the vote of every living NPC. Crewmates vote based on evidence in their own memory and convincing arguments in the chat (including the human's); weak or random accusations are not enough, and they skip when unsure. Impostors vote to get a crewmate ejected and protect their teammates, but blend in (they may skip). \"vote\" is a living player's color name or \"skip\". Never vote for yourself."
	var prompt := _context_text([], 10) + "\n\nTASK: " + task + "\nReturn JSON: {\"votes\": [{\"voter\": \"<npc color>\", \"vote\": \"<color or skip>\", \"reason\": \"short\"}]}"
	return await LLM.complete(SYSTEM_PROMPT, prompt, 600, VOTE_SCHEMA)


func _llm_failed() -> void:
	llm_failures += 1
	if llm_failures >= 2 and use_llm:
		use_llm = false
		status.emit("AI unavailable (%s) - using offline dialogue" % LLM.last_error)


func _id_from_name(n: String) -> int:
	var low := n.strip_edges().to_lower()
	for a in game.actors:
		if a.pname.to_lower() == low:
			return a.id
	return -1


func _parse_messages(data: Variant) -> Array:
	var out: Array = []
	if not (data is Dictionary):
		return out
	for m in data.get("messages", []):
		if not (m is Dictionary):
			continue
		var id := _id_from_name(String(m.get("speaker", "")))
		if id < 0:
			continue
		var a: Actor = game.actors[id]
		if not a.is_bot or not a.alive:
			continue
		var t := String(m.get("text", "")).strip_edges()
		if t.begins_with(a.pname + ":"):
			t = t.substr(a.pname.length() + 1).strip_edges()
		if t != "":
			out.append({"speaker": id, "text": t})
		if out.size() >= 8:
			break
	return out


## Builds the shared context: game state, every NPC's persona, role, skill,
## memory log, chat history and previous meetings.
func _context_text(focus: Array, mem_lines: int) -> String:
	var L: Array = []
	var map_name: String = game.map.def["name"]
	var room_names: Array = []
	for r in game.map.rooms:
		room_names.append(r["name"])
	L.append("MAP: %s. Rooms: %s." % [map_name, ", ".join(room_names)])
	var reason := ""
	if ctx["kind"] == "report":
		reason = "%s reported the dead body of %s in %s" % [game.actors[ctx["caller"]].pname, game.actors[ctx["body_victim"]].pname, ctx["body_room"]]
	else:
		reason = "%s pressed the emergency button" % game.actors[ctx["caller"]].pname
	L.append("MEETING #%d: %s. Game time %ds (this round started at %ds)." % [ctx["number"], reason, int(ctx["t1"]), int(ctx["t0"])])
	var alive: Array = []
	var dead: Array = []
	for a in game.actors:
		if a.alive:
			alive.append(a.pname)
		else:
			dead.append(a.pname)
	L.append("ALIVE: " + ", ".join(alive))
	var dead_info: Array = []
	for d in ctx.get("new_dead", []):
		dead_info.append("%s (body in %s)" % [game.actors[d["id"]].pname, d["room"]])
	L.append("DEAD: " + (", ".join(dead) if dead.size() > 0 else "nobody") + ((". Bodies found this round: " + ", ".join(dead_info)) if dead_info.size() > 0 else ""))
	L.append("HUMAN PLAYER: %s (%s). NPCs do not know the human's role." % [game.player.pname, "alive" if game.player.alive else "dead, cannot talk"])
	if game.meeting_history.size() > 0:
		L.append("PREVIOUS MEETINGS:")
		for h in game.meeting_history.slice(maxi(0, game.meeting_history.size() - 2)):
			var claims: Array = []
			for n in h["claims"].keys():
				claims.append("%s said %s" % [n, h["claims"][n]])
			L.append("- #%d (%s). Claims: %s. Ejected: %s." % [h["number"], h["reason"], ", ".join(claims) if claims.size() > 0 else "none", h["ejected"]])
			for line in h["chat"].slice(maxi(0, h["chat"].size() - 8)):
				L.append("    " + line)
	L.append("NPCS:")
	var name_of := func(id: int) -> String: return game.actors[id].pname
	for a in game.actors:
		if not a.is_bot or not a.alive:
			continue
		var lines := mem_lines if (focus.is_empty() or a.id in focus) else 4
		var role := "CREWMATE (truthful; was mostly in %s)" % a.brain.get_meta("claim_%d" % game.meeting_count, "?")
		if a.is_impostor:
			var mates: Array = []
			for b in game.actors:
				if b.is_impostor and b != a:
					mates.append(b.pname)
			role = "IMPOSTOR (teammates: %s; planned alibi: %s; lie, never admit)" % [", ".join(mates) if mates.size() > 0 else "none", a.brain.get_meta("claim_%d" % game.meeting_count, "?")]
		var sus: Array = []
		var keys: Array = a.brain.suspicion.keys()
		keys.sort_custom(func(x, y): return a.brain.suspicion[x] > a.brain.suspicion[y])
		for id in keys.slice(0, 2):
			if a.brain.suspicion[id] > 20.0 and game.actors[id].alive:
				sus.append("%s(%d)" % [game.actors[id].pname, int(a.brain.suspicion[id])])
		L.append("- %s | personality: %s | role: %s | skill: %s | suspects: %s" % [a.pname, a.personality, role, Settings.BOT_SKILLS[a.brain.skill], ", ".join(sus) if sus.size() > 0 else "nobody yet"])
		var mem: String = a.brain.memory.to_text(name_of, maxf(0.0, ctx["t0"] - 30.0), lines)
		for ml in mem.split("\n"):
			if ml != "":
				L.append("    " + ml)
	L.append("CHAT SO FAR (this meeting):")
	for m in chat.slice(maxi(0, chat.size() - 30)):
		L.append("%s: %s" % [m["name"], m["text"]])
	if chat.is_empty():
		L.append("(nothing yet)")
	return "\n".join(L)
