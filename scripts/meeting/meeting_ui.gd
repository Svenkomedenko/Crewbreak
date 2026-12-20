class_name MeetingUI
extends CanvasLayer
## Meeting screen: player cards with voting, Skip Vote, discussion/voting
## timers, anonymous votes, and the chat (bots + the human, with "typing...").
## The text field opens the on-screen keyboard on mobile browsers.

var game: Match
var brain: MeetingBrain
var root: Control
var tablet: PanelContainer
var header: Label
var timer_label: Label
var status_label: Label
var cards_grid: GridContainer
var chat_scroll: ScrollContainer
var chat_box: VBoxContainer
var typing_label: Label
var input: LineEdit
var send_btn: JuicyButton
var skip_btn: JuicyButton
var skip_votes_box: HBoxContainer
var cards: Dictionary = {}       # actor id -> PlayerCard
var votes: Dictionary = {}       # voter id -> target id (-1 skip)
var phase := "idle"
var phase_time := 0.0
var selected := -2
var info: Dictionary = {}
var _last_typing := -1


func _ready() -> void:
	layer = 20
	brain = MeetingBrain.new()
	brain.setup(game)
	add_child(brain)
	brain.message.connect(_on_bot_message)
	brain.typing.connect(_on_typing)
	brain.vote.connect(_on_bot_vote)
	brain.status.connect(func(t): status_label.text = t)
	_build()
	root.visible = false


func _build() -> void:
	root = Control.new()
	root.theme = UIKit.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.05, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	root.add_child(margin)
	tablet = UIKit.panel(Color("8aa0c8"), 26)
	var tst := UIKit.panel_style(Color("8aa0c8"), 26, Color("4b5e86"), 6, 16)
	tablet.add_theme_stylebox_override("panel", tst)
	margin.add_child(tablet)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	tablet.add_child(outer)

	var top := HBoxContainer.new()
	outer.add_child(top)
	header = UIKit.label("WHO IS THE IMPOSTOR?", 32, Color.WHITE, 10)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(header)
	timer_label = UIKit.label("", 22, UIKit.VALUE, 6)
	top.add_child(timer_label)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	outer.add_child(body)

	# Left: player cards
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.05
	left.add_theme_constant_override("separation", 8)
	body.add_child(left)
	var cards_scroll := ScrollContainer.new()
	cards_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(cards_scroll)
	cards_grid = GridContainer.new()
	cards_grid.columns = 2
	cards_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_grid.add_theme_constant_override("h_separation", 8)
	cards_grid.add_theme_constant_override("v_separation", 6)
	cards_scroll.add_child(cards_grid)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	left.add_child(bottom)
	skip_btn = UIKit.button("SKIP VOTE", Color("5a6a8a"), 20, Vector2(160, 48))
	skip_btn.pressed.connect(_on_skip_pressed)
	bottom.add_child(skip_btn)
	skip_votes_box = HBoxContainer.new()
	skip_votes_box.add_theme_constant_override("separation", -10)
	bottom.add_child(skip_votes_box)
	status_label = UIKit.label("", 14, Color(0.1, 0.12, 0.25), 0)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bottom.add_child(status_label)

	# Right: chat
	var chat_panel := UIKit.panel(Color("eef2fa"), 16)
	chat_panel.add_theme_stylebox_override("panel", UIKit.panel_style(Color("eef2fa"), 16, Color("b8c4dc"), 3, 4))
	chat_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(chat_panel)
	var chat_v := VBoxContainer.new()
	chat_v.add_theme_constant_override("separation", 6)
	chat_panel.add_child(chat_v)
	chat_scroll = ScrollContainer.new()
	chat_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	chat_v.add_child(chat_scroll)
	chat_box = VBoxContainer.new()
	chat_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_box.add_theme_constant_override("separation", 6)
	chat_scroll.add_child(chat_box)
	typing_label = UIKit.label("", 15, Color(0.3, 0.35, 0.5), 0)
	chat_v.add_child(typing_label)
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 6)
	chat_v.add_child(quick)
	for q in ["where?", "who is sus?", "skip?", "i was doing tasks"]:
		var qb := UIKit.button(q, Color("6a7aa8"), 14, Vector2(0, 34))
		qb.focus_mode = Control.FOCUS_NONE
		qb.pressed.connect(func(): _send(q))
		quick.add_child(qb)
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 6)
	chat_v.add_child(input_row)
	input = LineEdit.new()
	input.placeholder_text = "Type a message... (e.g. \"where were you red?\")"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.max_length = 160
	input.virtual_keyboard_enabled = true
	input.text_submitted.connect(func(t): _send(t))
	input.add_theme_color_override("font_color", Color.WHITE)
	input_row.add_child(input)
	send_btn = UIKit.button("SEND", UIKit.GREEN, 18, Vector2(90, 44))
	send_btn.focus_mode = Control.FOCUS_NONE
	send_btn.pressed.connect(func(): _send(input.text))
	input_row.add_child(send_btn)


# ---------------------------------------------------------------------------
# Flow
# ---------------------------------------------------------------------------

func begin(p_info: Dictionary) -> void:
	info = p_info
	votes.clear()
	selected = -2
	for c in cards_grid.get_children():
		c.queue_free()
	for c in chat_box.get_children():
		c.queue_free()
	for c in skip_votes_box.get_children():
		c.queue_free()
	cards.clear()
	for a in game.actors:
		var card := PlayerCard.new()
		card.meeting = self
		card.actor = a
		card.is_caller = a.id == info["caller"]
		cards_grid.add_child(card)
		cards[a.id] = card
	root.visible = true
	tablet.pivot_offset = tablet.size * 0.5
	tablet.scale = Vector2(0.6, 0.6)
	tablet.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(tablet, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(tablet, "modulate:a", 1.0, 0.2)
	Sfx.play("open", 0.8)
	var can_talk := game.player.alive
	input.editable = can_talk
	send_btn.disabled = not can_talk
	input.placeholder_text = "Type a message... (e.g. \"where were you red?\")" if can_talk else "Ghosts can't talk in meetings."
	_system_line("Meeting #%d - %s" % [info["number"], ("%s found %s's body in %s" % [game.actors[info["caller"]].pname, game.actors[info["body_victim"]].pname, info["body_room"]]) if info["kind"] == "report" else "%s called an emergency meeting" % game.actors[info["caller"]].pname])
	brain.begin(info)
	var disc := Settings.f("discussion_time")
	if disc <= 0.0:
		_start_voting()
	else:
		phase = "discussion"
		phase_time = disc
		header.text = "WHO IS THE IMPOSTOR?"


func _start_voting() -> void:
	phase = "voting"
	phase_time = Settings.f("voting_time")
	header.text = "VOTE!"
	Sfx.play("ping")
	Juice.pop(header, 0.2)
	_system_line("Voting has started.")
	for c in cards.values():
		c.queue_redraw()
	brain.start_voting(phase_time)


func _process(delta: float) -> void:
	if not root.visible:
		return
	if phase == "discussion" or phase == "voting":
		phase_time -= delta
		var label := "Voting begins in" if phase == "discussion" else "Voting ends in"
		timer_label.text = "%s %ds" % [label, int(ceil(maxf(0.0, phase_time)))]
		if phase_time <= 5.0 and int(phase_time * 2.0) != int((phase_time + delta) * 2.0):
			Sfx.play("tick", 1.5)
		if phase_time <= 0.0:
			if phase == "discussion":
				_start_voting()
			else:
				_finish_voting()
		elif phase == "voting" and _all_voted() and phase_time > 2.0:
			phase_time = 1.5
	skip_btn.disabled = not (phase == "voting" and game.player.alive and not votes.has(game.player.id))


func _all_voted() -> bool:
	for a in game.actors:
		if a.alive and not votes.has(a.id):
			return false
	return true


func can_vote() -> bool:
	return phase == "voting" and game.player.alive and not votes.has(game.player.id)


func select_card(id: int) -> void:
	if not can_vote():
		return
	if not game.actors[id].alive:
		Sfx.play("error", 1.3)
		return
	selected = id if selected != id else -2
	Sfx.play("tick")
	for c in cards.values():
		c.queue_redraw()


func confirm_vote(id: int) -> void:
	if not can_vote():
		return
	_cast(game.player.id, id)
	selected = -2
	for c in cards.values():
		c.queue_redraw()


func _on_skip_pressed() -> void:
	if can_vote():
		_cast(game.player.id, -1)


func _on_bot_vote(voter: int, target: int) -> void:
	if phase == "voting" and game.actors[voter].alive and not votes.has(voter):
		_cast(voter, target)


func _cast(voter: int, target: int) -> void:
	votes[voter] = target
	Sfx.play("vote", 1.0 + votes.size() * 0.04)
	var card: PlayerCard = cards[voter]
	card.voted = true
	card.queue_redraw()
	Juice.pop(card, 0.12)


func _finish_voting() -> void:
	phase = "results"
	timer_label.text = ""
	header.text = "RESULTS"
	brain.phase = "results"
	# Reveal votes on the cards.
	var tally: Dictionary = {}
	var anon := Settings.b("anonymous_votes")
	var delay := 0.0
	for voter in votes.keys():
		var tgt: int = votes[voter]
		tally[tgt] = int(tally.get(tgt, 0)) + 1
		var col_idx: int = game.actors[voter].color_idx
		var icon := UIKit.crew_icon(col_idx, 30)
		if anon:
			icon.modulate = Color(0.25, 0.25, 0.3)
		icon.scale = Vector2.ZERO
		if tgt < 0:
			skip_votes_box.add_child(icon)
		else:
			cards[tgt].add_vote_icon(icon)
		var tw := create_tween()
		tw.tween_interval(delay)
		tw.tween_property(icon, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func(): Sfx.play("pop", 1.0 + delay * 0.2))
		delay += 0.12
	# Decide
	var best := -1
	var best_n := -1
	var tie := false
	for k in tally.keys():
		var n: int = tally[k]
		if n > best_n:
			best_n = n
			best = k
			tie = false
		elif n == best_n:
			tie = true
	var ejected := -1
	var reason := "skip"
	if tie:
		reason = "tie"
	elif best >= 0:
		ejected = best
		reason = "vote"
	brain.end_meeting(ejected)
	await get_tree().create_timer(delay + 3.0).timeout
	var t := create_tween()
	t.tween_property(tablet, "modulate:a", 0.0, 0.3)
	await t.finished
	root.visible = false
	phase = "idle"
	game.on_meeting_finished(ejected, reason)


# ---------------------------------------------------------------------------
# Chat
# ---------------------------------------------------------------------------

func _send(text: String) -> void:
	text = text.strip_edges()
	if text == "" or not game.player.alive or phase == "results" or phase == "idle":
		return
	input.text = ""
	_add_bubble(game.player, text)
	Sfx.play("type", 1.2)
	brain.on_player_message(text)


func _on_bot_message(speaker: int, text: String) -> void:
	if phase == "idle":
		return
	_add_bubble(game.actors[speaker], text)
	Sfx.play("blip", 1.3, 0.12, -6.0)


func _on_typing(speaker: int) -> void:
	_last_typing = speaker
	typing_label.text = "" if speaker < 0 else "%s is typing..." % game.actors[speaker].pname


func _system_line(text: String) -> void:
	var l := UIKit.label(text, 14, Color(0.35, 0.4, 0.55), 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chat_box.add_child(l)


func _add_bubble(a: Actor, text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var mine := a == game.player
	var icon := UIKit.crew_icon(a.color_idx, 38)
	var bubble := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color("dfe8ff") if mine else Color.WHITE
	st.set_corner_radius_all(12)
	st.border_color = a.color().darkened(0.1)
	st.border_width_left = 4
	st.set_content_margin_all(8)
	bubble.add_theme_stylebox_override("panel", st)
	bubble.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	bubble.add_child(v)
	var name_l := UIKit.label(a.pname, 14, a.color().darkened(0.25), 0)
	v.add_child(name_l)
	var text_l := Label.new()
	text_l.text = text
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.add_theme_color_override("font_color", Color(0.08, 0.1, 0.2))
	text_l.add_theme_font_size_override("font_size", 17)
	text_l.add_theme_constant_override("outline_size", 0)
	text_l.custom_minimum_size = Vector2(200, 0)
	v.add_child(text_l)
	if mine:
		row.alignment = BoxContainer.ALIGNMENT_END
		row.add_child(bubble)
		row.add_child(icon)
	else:
		row.add_child(icon)
		row.add_child(bubble)
	chat_box.add_child(row)
	row.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(row, "modulate:a", 1.0, 0.18)
	await get_tree().process_frame
	await get_tree().process_frame
	chat_scroll.scroll_vertical = int(chat_scroll.get_v_scroll_bar().max_value)


# ---------------------------------------------------------------------------
# Player card
# ---------------------------------------------------------------------------

class PlayerCard extends Control:
	var meeting: MeetingUI
	var actor: Actor
	var is_caller := false
	var voted := false
	var _icons: HBoxContainer
	var _confirm: Button
	var _cancel: Button

	func _ready() -> void:
		custom_minimum_size = Vector2(270, 62)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		_icons = HBoxContainer.new()
		_icons.position = Vector2(62, 34)
		_icons.add_theme_constant_override("separation", -8)
		_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_icons)
		_confirm = UIKit.button("V", UIKit.GREEN, 16, Vector2(40, 40))
		_confirm.text = "OK"
		_confirm.visible = false
		_confirm.pressed.connect(func(): meeting.confirm_vote(actor.id))
		add_child(_confirm)
		_cancel = UIKit.button("X", UIKit.RED, 16, Vector2(40, 40))
		_cancel.visible = false
		_cancel.pressed.connect(func(): meeting.select_card(actor.id))
		add_child(_cancel)
		resized.connect(_layout)
		_layout()

	func _layout() -> void:
		pivot_offset = size * 0.5
		_confirm.position = Vector2(size.x - 96, 11)
		_cancel.position = Vector2(size.x - 50, 11)

	func add_vote_icon(icon: Control) -> void:
		_icons.add_child(icon)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			meeting.select_card(actor.id)

	func _draw() -> void:
		var sel := meeting.selected == actor.id
		_confirm.visible = sel
		_cancel.visible = sel
		var bg := Color("f4f7ff") if actor.alive else Color("8a93a8")
		if sel:
			bg = Color("fff3b0")
		var st := StyleBoxFlat.new()
		st.bg_color = bg
		st.set_corner_radius_all(12)
		st.border_color = Color("4b5e86") if not sel else Color("e0a800")
		st.set_border_width_all(3)
		st.shadow_color = Color(0, 0, 0, 0.25)
		st.shadow_size = 3
		draw_style_box(st, Rect2(Vector2.ZERO, size))
		draw_set_transform(Vector2(32, 52), 0.0, Vector2(0.62, 0.62))
		CrewArt.draw_crewmate(self, actor.color(), 1.0, 0.0, 1.0 if actor.alive else 0.5, false, 1.0, false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var font := UIKit.bold_font()
		var name_col := Color(0.1, 0.12, 0.22)
		if meeting.game.player.is_impostor and actor.is_impostor:
			name_col = Color(0.85, 0.1, 0.15)
		draw_string(font, Vector2(64, 26), actor.pname + (" (you)" if actor == meeting.game.player else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, name_col)
		if not actor.alive:
			draw_line(Vector2(14, 14), Vector2(50, 50), Color(0.85, 0.1, 0.1), 5.0)
			draw_line(Vector2(50, 14), Vector2(14, 50), Color(0.85, 0.1, 0.1), 5.0)
		if is_caller:
			# megaphone badge
			draw_circle(Vector2(size.x - 18, 18), 12, Color("e0444e"))
			draw_string(font, Vector2(size.x - 23, 24), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
		if voted:
			var r := Rect2(size.x - 120, 8, 74, 22) if not sel else Rect2(size.x - 120, 40, 74, 18)
			draw_style_box(UIKit.button_style(Color("2fbf5b"), 8), r)
			draw_string(font, r.position + Vector2(8, 16), "I VOTED", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
