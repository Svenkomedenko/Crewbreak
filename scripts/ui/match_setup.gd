extends Control
## MATCH SETUP screen: map cards with previews generated from the real map
## data, three panels of settings (label, <, value, >), BACK / RESET / START.
## Every value is saved immediately and loaded on the next visit.

const PANELS := [
	[
		["PLAYERS", [
			{"key": "players", "label": "Players", "type": "int", "min": 4, "max": 15, "step": 1},
			{"key": "impostors", "label": "Impostors", "type": "int", "min": 1, "max": 3, "step": 1},
			{"key": "my_role", "label": "My role", "type": "enum", "options": "MY_ROLES"},
			{"key": "bot_skill", "label": "Bot skill", "type": "enum", "options": "BOT_SKILLS"},
		]],
		["MEETINGS", [
			{"key": "emergency_meetings", "label": "Emergency meetings", "type": "int", "min": 0, "max": 9, "step": 1},
			{"key": "discussion_time", "label": "Discussion time", "type": "int", "min": 0, "max": 120, "step": 15, "fmt": "%ds"},
			{"key": "voting_time", "label": "Voting time", "type": "int", "min": 15, "max": 300, "step": 15, "fmt": "%ds"},
		]],
	],
	[
		["IMPOSTORS", [
			{"key": "kill_cooldown", "label": "Kill cooldown", "type": "int", "min": 10, "max": 60, "step": 5, "fmt": "%ds"},
			{"key": "kill_distance", "label": "Kill distance", "type": "enum", "options": "KILL_DISTANCES"},
			{"key": "impostor_vision", "label": "Impostor vision", "type": "float", "min": 0.25, "max": 3.0, "step": 0.25, "fmt": "%.2fx"},
			{"key": "sabotage_cooldown", "label": "Sabotage cooldown", "type": "int", "min": 10, "max": 60, "step": 5, "fmt": "%ds"},
		]],
		["CREW", [
			{"key": "crew_vision", "label": "Crew vision", "type": "float", "min": 0.25, "max": 3.0, "step": 0.25, "fmt": "%.2fx"},
			{"key": "player_speed", "label": "Player speed", "type": "float", "min": 0.5, "max": 3.0, "step": 0.25, "fmt": "%.2fx"},
			{"key": "confirm_ejects", "label": "Confirm ejects", "type": "bool"},
		]],
	],
	[
		["TASKS", [
			{"key": "common_tasks", "label": "Common tasks", "type": "int", "min": 0, "max": 2, "step": 1},
			{"key": "long_tasks", "label": "Long tasks", "type": "int", "min": 0, "max": 3, "step": 1},
			{"key": "short_tasks", "label": "Short tasks", "type": "int", "min": 0, "max": 5, "step": 1},
			{"key": "visual_tasks", "label": "Visual tasks", "type": "bool"},
			{"key": "taskbar_updates", "label": "Task bar updates", "type": "enum", "options": "TASKBAR_MODES"},
		]],
		["OTHER", [
			{"key": "anonymous_votes", "label": "Anonymous votes", "type": "bool"},
			{"key": "music_volume", "label": "Music volume", "type": "int", "min": 0, "max": 100, "step": 5, "fmt": "%d%%"},
			{"key": "sound_volume", "label": "Sound volume", "type": "int", "min": 0, "max": 100, "step": 5, "fmt": "%d%%"},
		]],
	],
]

var _value_labels: Dictionary = {}   # key -> Label
var _defs: Dictionary = {}           # key -> def
var _cards: Array = []
var _step_count := 0


func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(SpaceBG.new())

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	center.add_child(root)

	root.add_child(UIKit.title("MATCH SETUP", 38))

	# Map cards
	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 18)
	root.add_child(cards)
	for k in MapData.count():
		var card := _make_map_card(k)
		cards.add_child(card)
		_cards.append(card)
	_refresh_cards(false)

	# Settings panels
	var panels := HBoxContainer.new()
	panels.alignment = BoxContainer.ALIGNMENT_CENTER
	panels.add_theme_constant_override("separation", 14)
	root.add_child(panels)
	for panel_def in PANELS:
		var p := UIKit.panel()
		p.custom_minimum_size = Vector2(395, 0)
		panels.add_child(p)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		p.add_child(box)
		for section in panel_def:
			var h := UIKit.label(section[0], 19, UIKit.HEADER, 3)
			box.add_child(h)
			for def in section[1]:
				box.add_child(_make_row(def))

	# Bottom buttons
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 18)
	root.add_child(bottom)
	var back := UIKit.button("BACK", UIKit.NAVY_LIGHT, 22, Vector2(170, 50))
	back.pressed.connect(func(): Game.goto(Game.SCENE_MENU))
	bottom.add_child(back)
	var reset := UIKit.button("RESET", Color("8a5a2b"), 22, Vector2(170, 50))
	reset.pressed.connect(_reset)
	bottom.add_child(reset)
	var start := UIKit.button("START MATCH", UIKit.GREEN, 26, Vector2(260, 54))
	start.pressed.connect(_start)
	bottom.add_child(start)
	_refresh_all()
	start.grab_focus()


func _make_map_card(k: int) -> Control:
	var card := JuicyButton.new()
	card.custom_minimum_size = Vector2(300, 138)
	card.hover_scale = 1.04
	card.pressed.connect(func():
		Settings.set_value("map", k)
		_refresh_cards(true)
		Sfx.play("pop", 1.0 + k * 0.1))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var prev := MapPreview.new()
	prev.map_index = k
	prev.custom_minimum_size = Vector2(280, 88)
	prev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(prev)
	var name_label := UIKit.label(MapData.get_map(k)["name"].to_upper(), 19)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(name_label)
	return card


func _refresh_cards(animate: bool) -> void:
	var sel := Settings.i("map")
	for k in _cards.size():
		var card: JuicyButton = _cards[k]
		var col := UIKit.NAVY_LIGHT if k != sel else Color("2c5a9c")
		var st := UIKit.button_style(col, 16)
		if k == sel:
			st.border_color = UIKit.VALUE
			st.set_border_width_all(4)
		card.add_theme_stylebox_override("normal", st)
		card.add_theme_stylebox_override("hover", st)
		card.add_theme_stylebox_override("pressed", st)
		card.modulate = Color.WHITE if k == sel else Color(0.75, 0.78, 0.9)
		if animate and k == sel:
			Juice.pop(card, 0.08)


func _make_row(def: Dictionary) -> Control:
	_defs[def["key"]] = def
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var l := UIKit.label(def["label"], 17, UIKit.TEXT, 3)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var minus := _small_button("<")
	minus.pressed.connect(_change.bind(def["key"], -1))
	row.add_child(minus)
	var v := UIKit.label("", 18, UIKit.VALUE, 4)
	v.custom_minimum_size = Vector2(96, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(v)
	_value_labels[def["key"]] = v
	var plus := _small_button(">")
	plus.pressed.connect(_change.bind(def["key"], 1))
	row.add_child(plus)
	return row


func _small_button(t: String) -> JuicyButton:
	var b := UIKit.button(t, UIKit.NAVY_LIGHT, 17, Vector2(40, 30))
	for st in ["normal", "hover", "pressed"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(st).duplicate()
		sb.content_margin_top = 1
		sb.content_margin_bottom = 2
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.border_width_bottom = 3
		b.add_theme_stylebox_override(st, sb)
	return b


func _options(def: Dictionary) -> Array:
	match String(def["options"]):
		"MY_ROLES": return Settings.MY_ROLES
		"BOT_SKILLS": return Settings.BOT_SKILLS
		"KILL_DISTANCES": return Settings.KILL_DISTANCES
	return Settings.TASKBAR_MODES


func _change(key: String, dir: int) -> void:
	var def: Dictionary = _defs[key]
	var cur: Variant = Settings.get_value(key)
	var nv: Variant = cur
	match String(def["type"]):
		"int":
			var mx: int = def["max"]
			if key == "impostors":
				mx = Settings.max_impostors_for(Settings.i("players"))
			nv = clampi(int(cur) + dir * int(def["step"]), int(def["min"]), mx)
		"float":
			nv = snappedf(clampf(float(cur) + dir * float(def["step"]), float(def["min"]), float(def["max"])), 0.01)
		"enum":
			var n := _options(def).size()
			nv = (int(cur) + dir + n) % n
		"bool":
			nv = not bool(cur)
	if nv == cur:
		Sfx.play("error", 1.4, 0.05, -8.0)
		Juice.error_shake(_value_labels[key], 5)
		return
	Settings.set_value(key, nv)
	_step_count = (_step_count + 1) % 12
	Sfx.play("tick", 1.0 + 0.06 * dir + _step_count * 0.02)
	_refresh_all()
	Juice.pop(_value_labels[key], 0.25)
	if key == "players":
		Juice.pop(_value_labels["impostors"], 0.1)


func _format(def: Dictionary, v: Variant) -> String:
	match String(def["type"]):
		"enum":
			return String(_options(def)[int(v)])
		"bool":
			return "On" if bool(v) else "Off"
		"float":
			return String(def.get("fmt", "%.2f")) % float(v)
	return String(def.get("fmt", "%d")) % int(v)


func _refresh_all() -> void:
	for key in _value_labels.keys():
		_value_labels[key].text = _format(_defs[key], Settings.get_value(key))


func _reset() -> void:
	Settings.reset_match_settings()
	_refresh_all()
	_refresh_cards(true)
	Sfx.play("whoosh")
	for l in _value_labels.values():
		Juice.pop(l, 0.15)


func _start() -> void:
	Sfx.play("chime")
	Game.goto(Game.SCENE_GAME)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Game.goto(Game.SCENE_MENU)
