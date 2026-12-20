extends Control
## End screen: winners, match summary (impostors, who killed whom, ejections)
## and PLAY AGAIN (same settings) / MAIN MENU.

var _t := 0.0
var _title: Label


func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(SpaceBG.new())
	var r: Dictionary = Game.last_result
	if r.is_empty():
		r = {"winner": "crew", "reason": "", "player_won": true, "players": [], "impostors": [], "kills": [], "ejections": [], "map": "", "duration": 0.0, "tasks_done": 0, "tasks_total": 0}
	var won: bool = r["player_won"]
	Sfx.play("win" if won else "lose")
	Sfx.set_music_mood("menu")

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	margin.add_child(root)

	_title = UIKit.title("VICTORY" if won else "DEFEAT", 72)
	_title.add_theme_color_override("font_color", Color("57e07a") if won else Color("ff5a64"))
	root.add_child(_title)
	var who := "CREWMATES WIN" if r["winner"] == "crew" else "IMPOSTORS WIN"
	var sub := UIKit.label("%s  -  %s" % [who, r["reason"]], 24, UIKit.HEADER)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(sub)

	# Winners line-up
	var lineup := HBoxContainer.new()
	lineup.alignment = BoxContainer.ALIGNMENT_CENTER
	lineup.add_theme_constant_override("separation", 10)
	root.add_child(lineup)
	var k := 0
	for p in r["players"]:
		var is_winner: bool = (r["winner"] == "impostors") == p["impostor"]
		if not is_winner:
			continue
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		var icon := UIKit.crew_icon(p["color"], 64, not p["alive"])
		v.add_child(icon)
		var nl := UIKit.label(p["name"] + (" (You)" if p["human"] else ""), 15, UIKit.TEXT, 3)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nl)
		lineup.add_child(v)
		v.modulate.a = 0.0
		v.position.y = 30
		var tw := create_tween()
		tw.tween_interval(0.15 + k * 0.08)
		tw.tween_property(v, "modulate:a", 1.0, 0.25)
		k += 1

	# Summary panel
	var panel := UIKit.panel()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(panel)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 30)
	panel.add_child(cols)
	var names := {}
	for p in r["players"]:
		names[p["id"]] = p
	cols.add_child(_column("IMPOSTORS", _impostor_lines(r, names)))
	cols.add_child(_column("KILLS", _kill_lines(r, names)))
	cols.add_child(_column("EJECTIONS", _eject_lines(r, names)))
	var stats := "Map: %s\nDuration: %s\nTasks: %d / %d" % [r["map"], Juice.format_time(r["duration"]), r["tasks_done"], r["tasks_total"]]
	cols.add_child(_column("MATCH", stats))

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 30)
	root.add_child(buttons)
	var menu := UIKit.button("MAIN MENU", UIKit.NAVY_LIGHT, 26, Vector2(260, 64))
	menu.pressed.connect(func(): Game.goto(Game.SCENE_MENU))
	buttons.add_child(menu)
	var again := UIKit.button("PLAY AGAIN", UIKit.GREEN, 26, Vector2(260, 64))
	again.pressed.connect(func(): Game.goto(Game.SCENE_GAME))
	buttons.add_child(again)
	again.grab_focus()

	_title.pivot_offset = Vector2(640, 40)
	_title.scale = Vector2(0.3, 0.3)
	var tt := create_tween()
	tt.tween_property(_title, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _column(header: String, body: String) -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UIKit.label(header, 22, UIKit.HEADER))
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = false
	l.scroll_active = true
	l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("normal_font", UIKit.bold_font())
	l.add_theme_font_size_override("normal_font_size", 17)
	l.text = body
	v.add_child(l)
	return v


func _pname(names: Dictionary, id: int) -> String:
	if not names.has(id):
		return "?"
	var p: Dictionary = names[id]
	var col: Color = Game.COLORS[p["color"]]
	return "[color=#%s]%s[/color]" % [col.lightened(0.25).to_html(false), p["name"]]


func _impostor_lines(r: Dictionary, names: Dictionary) -> String:
	var out: Array = []
	for id in r["impostors"]:
		var p: Dictionary = names.get(id, {})
		out.append(_pname(names, id) + (" (You)" if p.get("human", false) else "") + ("" if p.get("alive", true) else "  [color=#888]- dead[/color]"))
	return "\n".join(out)


func _kill_lines(r: Dictionary, names: Dictionary) -> String:
	if r["kills"].is_empty():
		return "[color=#888]No kills[/color]"
	var out: Array = []
	for kl in r["kills"]:
		out.append("%s  %s  %s\n[color=#9ab]  %s, %s[/color]" % [_pname(names, kl["killer"]), "killed", _pname(names, kl["victim"]), str(kl["room"]), Juice.format_time(kl["time"])])
	return "\n".join(out)


func _eject_lines(r: Dictionary, names: Dictionary) -> String:
	if r["ejections"].is_empty():
		return "[color=#888]Nobody was ejected[/color]"
	var out: Array = []
	for e in r["ejections"]:
		var tag := "[color=#ff6b6b]Impostor[/color]" if e["impostor"] else "[color=#8fc4ff]Crewmate[/color]"
		out.append("Meeting %d: %s (%s)" % [e["meeting"], _pname(names, e["id"]), tag])
	return "\n".join(out)


func _process(delta: float) -> void:
	_t += delta
	if _title:
		_title.modulate.a = 0.85 + 0.15 * sin(_t * 3.0)
