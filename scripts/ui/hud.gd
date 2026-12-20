class_name HUD
extends CanvasLayer
## In-game HUD: animated task bar, task list (TAB), action buttons that work
## with mouse, keyboard and multi-touch, virtual joystick on touch devices,
## sabotage alarm overlay, vent navigation, toasts and the minimap (M).

var game: Match
var root: Control
var task_bar: TaskBar
var task_list_panel: PanelContainer
var task_list_label: RichTextLabel
var use_btn: ActionButton
var report_btn: ActionButton
var kill_btn: ActionButton
var sabotage_btn: ActionButton
var map_btn: ActionButton
var joystick: VirtualJoystick
var alarm: AlarmOverlay
var banner: Label
var toast_label: Label
var vent_box: HBoxContainer
var minimap: Minimap
var role_label: Label
var report_target: DeadBody = null
var kill_target: Actor = null
var vent_cooldown := 0.0
var _toast_t := 0.0
var _task_list_open := true


func build() -> void:
	layer = 5
	root = Control.new()
	root.theme = UIKit.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	alarm = AlarmOverlay.new()
	root.add_child(alarm)

	# Task bar + list (top-left)
	var tl := VBoxContainer.new()
	tl.position = Vector2(16, 12)
	tl.add_theme_constant_override("separation", 6)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tl)
	task_bar = TaskBar.new()
	task_bar.custom_minimum_size = Vector2(380, 34)
	task_bar.visible = Settings.i("taskbar_updates") != 2
	tl.add_child(task_bar)
	task_list_panel = UIKit.panel(Color(0.05, 0.07, 0.15, 0.78), 12)
	task_list_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(task_list_panel)
	task_list_label = RichTextLabel.new()
	task_list_label.bbcode_enabled = true
	task_list_label.fit_content = true
	task_list_label.scroll_active = false
	task_list_label.custom_minimum_size = Vector2(360, 0)
	task_list_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	task_list_label.add_theme_font_size_override("normal_font_size", 16)
	task_list_label.add_theme_font_override("normal_font", UIKit.bold_font())
	task_list_panel.add_child(task_list_label)

	role_label = UIKit.label("", 16, Color.WHITE, 4)
	role_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	role_label.position.y -= 34
	role_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(role_label)

	# Top-right small buttons
	var tr := HBoxContainer.new()
	tr.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tr.position = Vector2(-16, 12)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.add_theme_constant_override("separation", 8)
	root.add_child(tr)
	var fs := UIKit.button("FULLSCREEN", UIKit.NAVY_LIGHT, 15, Vector2(120, 40))
	fs.focus_mode = Control.FOCUS_NONE
	fs.pressed.connect(Juice.toggle_fullscreen)
	tr.add_child(fs)
	var st := UIKit.button("SETTINGS", UIKit.NAVY_LIGHT, 15, Vector2(110, 40))
	st.focus_mode = Control.FOCUS_NONE
	st.pressed.connect(func(): root.add_child(SettingsMenu.new()))
	tr.add_child(st)

	# Sabotage banner + toast
	banner = UIKit.label("", 28, Color(1, 0.35, 0.3), 8)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner.position.y = 60
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.add_child(banner)
	toast_label = UIKit.label("", 22, UIKit.VALUE, 6)
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	toast_label.position.y += 120
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_label.modulate.a = 0.0
	root.add_child(toast_label)

	# Vent navigation
	vent_box = HBoxContainer.new()
	vent_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	vent_box.position.y -= 150
	vent_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	vent_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vent_box.add_theme_constant_override("separation", 10)
	root.add_child(vent_box)

	# Action buttons (bottom-right)
	var br := Control.new()
	br.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(br)
	use_btn = _action(br, "USE", "E", Vector2(-110, -110), 84, Color("3c8cff"), game.use_pressed)
	report_btn = _action(br, "REPORT", "R", Vector2(-110, -260), 70, Color("e0444e"), game.report_pressed)
	map_btn = _action(br, "MAP", "M", Vector2(-60, -370), 46, UIKit.NAVY_LIGHT, func(): toggle_map(false))
	if game.player.is_impostor:
		kill_btn = _action(br, "KILL", "Q", Vector2(-250, -100), 74, Color("b81d2a"), game.kill_pressed)
		sabotage_btn = _action(br, "SABOTAGE", "F", Vector2(-250, -245), 62, Color("7a2bb8"), func(): toggle_map(true))

	joystick = VirtualJoystick.new()
	root.add_child(joystick)

	minimap = Minimap.new()
	minimap.game = game
	minimap.visible = false
	root.add_child(minimap)

	game.sabotage.changed.connect(_refresh_task_list)
	_refresh_task_list()
	role_label.text = "IMPOSTOR" if game.player.is_impostor else "CREWMATE"
	role_label.add_theme_color_override("font_color", Color(1, 0.3, 0.3) if game.player.is_impostor else Color(0.55, 0.85, 1.0))


func _action(parent: Control, text: String, key: String, pos: Vector2, radius: float, col: Color, cb: Callable) -> ActionButton:
	var b := ActionButton.new()
	b.text = text
	b.key_hint = key
	b.radius = radius
	b.base_color = col
	b.position = pos - Vector2(radius, radius)
	b.size = Vector2(radius * 2, radius * 2)
	b.activated.connect(cb)
	parent.add_child(b)
	return b


func joystick_vector() -> Vector2:
	return joystick.value if joystick else Vector2.ZERO


func _process(delta: float) -> void:
	if game == null or root == null:
		return
	vent_cooldown = maxf(0.0, vent_cooldown - delta)
	task_bar.target = game.displayed_progress
	if _toast_t > 0.0:
		_toast_t -= delta
		toast_label.modulate.a = clampf(_toast_t * 2.0, 0.0, 1.0)
	# Sabotage banner
	var txt := ""
	var sab := game.sabotage
	if sab.active.has("reactor"):
		txt = "REACTOR MELTDOWN IN %ds - HOLD BOTH SCANNERS" % int(ceil(sab.active["reactor"]["timer"]))
	elif sab.active.has("o2"):
		var o: Dictionary = sab.active["o2"]
		txt = "OXYGEN DEPLETED IN %ds  (%d/2 keypads)" % [int(ceil(o["timer"])), int(o["fixed"][0]) + int(o["fixed"][1])]
	elif sab.active.has("lights"):
		txt = "LIGHTS SABOTAGED - FIX THEM IN %s" % game.map.rooms[game.map.room_at(game.map.lights_point)]["name"].to_upper()
	if sab.active.has("doors") and txt == "":
		txt = "DOORS LOCKED"
	banner.text = txt
	banner.modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 150.0) if sab.is_critical() else 1.0
	alarm.active = sab.is_critical() and game.state == "play"
	# Impostor buttons
	if kill_btn:
		var cd := game.player.kill_cooldown
		kill_btn.cooldown_text = "" if cd <= 0.0 else str(int(ceil(cd)))
		kill_btn.enabled = kill_target != null and cd <= 0.0 and game.player.alive
		kill_btn.visible = game.player.alive
	if sabotage_btn:
		sabotage_btn.enabled = game.state == "play"
		sabotage_btn.cooldown_text = "" if sab.cooldown <= 0.0 else str(int(ceil(sab.cooldown)))
	var show_actions := game.state == "play" and not game.meeting_active
	for b in [use_btn, report_btn, map_btn, kill_btn, sabotage_btn]:
		if b:
			b.modulate.a = move_toward(b.modulate.a, 1.0 if show_actions else 0.0, delta * 5.0)
	report_btn.visible = game.player.alive
	joystick.visible = Juice.touch_mode and show_actions


func update_actions(interact: Dictionary, p_report: DeadBody, p_kill: Actor) -> void:
	report_target = p_report
	kill_target = p_kill
	report_btn.enabled = p_report != null
	var label := "USE"
	match String(interact.get("type", "")):
		"vent", "vent_exit":
			label = "VENT" if interact["type"] == "vent" else "EXIT"
		"button":
			label = "MEETING"
		"sabotage":
			label = "FIX"
		"task":
			label = "USE" if not interact["task"]["fake"] else "FAKE"
	use_btn.text = label
	use_btn.enabled = not interact.is_empty()


func toast(text: String, seconds := 2.5) -> void:
	toast_label.text = text
	_toast_t = seconds
	Juice.pop(toast_label, 0.1)


func toggle_task_list() -> void:
	_task_list_open = not _task_list_open
	var tw := create_tween()
	tw.tween_property(task_list_panel, "modulate:a", 1.0 if _task_list_open else 0.0, 0.2)
	Sfx.play("tick")


func on_task_done() -> void:
	_refresh_task_list()
	task_bar.flash()


func _refresh_task_list() -> void:
	if task_list_label == null:
		return
	var lines: Array = []
	if game.player.is_impostor:
		lines.append("[color=#ff5a5a]Sabotage and kill the crew.[/color]")
		lines.append("[color=#ff9a9a]Fake tasks:[/color]")
	elif not game.player.alive:
		lines.append("[color=#9fd8ff]You are a ghost. Finish your tasks![/color]")
	for kind in ["reactor", "o2", "lights"]:
		if game.sabotage.active.has(kind):
			lines.append("[color=#ff4040]%s[/color]" % {"reactor": "Reactor Meltdown!", "o2": "Oxygen Depleted!", "lights": "Fix Lights"}[kind])
	for t in game.player.tasks:
		var txt := TaskSystem.step_label(t, game.map)
		if t["done"]:
			lines.append("[color=#57e07a]%s[/color]" % txt)
		elif t["step"] > 0:
			lines.append("[color=#ffe066]%s[/color]" % txt)
		else:
			lines.append(txt)
	task_list_label.text = "\n".join(lines)


func on_sabotage(kind: String, started: bool) -> void:
	_refresh_task_list()
	if started and not game.player.is_impostor:
		toast({"lights": "Lights are out!", "reactor": "Reactor meltdown!", "o2": "Oxygen depleted!"}.get(kind, ""))


func show_vent_links(links: Array) -> void:
	for c in vent_box.get_children():
		c.queue_free()
	if links.is_empty():
		return
	for l in links:
		var vid := String(l)
		var room := game.map.area_name(game.map.vents[vid]["pos"])
		var b := UIKit.button("> " + room, Color("4b2b6b"), 18, Vector2(150, 48))
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): game.move_in_vent(game.player, vid))
		vent_box.add_child(b)
	var ex := UIKit.button("EXIT VENT", UIKit.GREEN, 18, Vector2(140, 48))
	ex.focus_mode = Control.FOCUS_NONE
	ex.pressed.connect(func(): game.exit_vent(game.player))
	vent_box.add_child(ex)


func toggle_map(sabotage_mode: bool) -> void:
	if game.meeting_active or game.state != "play":
		return
	if minimap.visible and minimap.sabotage_mode == sabotage_mode:
		minimap.close()
	else:
		minimap.open(sabotage_mode and game.player.is_impostor)


func close_overlays() -> void:
	if minimap.visible:
		minimap.close()
	for c in vent_box.get_children():
		c.queue_free()


# ---------------------------------------------------------------------------
# Inner widgets
# ---------------------------------------------------------------------------

class TaskBar extends Control:
	var value := 0.0
	var target := 0.0
	var glow := 0.0

	func _process(delta: float) -> void:
		var prev := value
		value = move_toward(value, target, delta * 0.35)
		glow = move_toward(glow, 0.0, delta * 1.2)
		if value != prev or glow > 0.0:
			queue_redraw()

	func flash() -> void:
		glow = 1.0
		Sfx.play("shimmer")

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UIKit.panel_style(Color(0.05, 0.07, 0.15, 0.85), 10, Color("33427f"), 2, 4), r)
		var inner := r.grow(-5)
		var w := inner.size.x * clampf(value, 0.0, 1.0)
		if w > 2.0:
			var fill := StyleBoxFlat.new()
			fill.bg_color = Color("2fbf5b").lerp(Color("9effc3"), glow)
			fill.set_corner_radius_all(7)
			draw_style_box(fill, Rect2(inner.position, Vector2(w, inner.size.y)))
			draw_rect(Rect2(inner.position + Vector2(4, 3), Vector2(maxf(0.0, w - 8), 4)), Color(1, 1, 1, 0.25))
		if glow > 0.0:
			draw_rect(r.grow(4.0 * glow), Color(0.6, 1.0, 0.7, 0.4 * glow), false, 4.0)
		var font := UIKit.bold_font()
		draw_string_outline(font, Vector2(12, size.y * 0.5 + 6), "TOTAL TASKS COMPLETED", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.7))
		draw_string(font, Vector2(12, size.y * 0.5 + 6), "TOTAL TASKS COMPLETED", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)


class AlarmOverlay extends Control:
	var active := false
	var _a := 0.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_a = move_toward(_a, 1.0 if active else 0.0, delta * 3.0)
		if _a > 0.0:
			queue_redraw()
		elif visible:
			queue_redraw()

	func _draw() -> void:
		if _a <= 0.0:
			return
		var p := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 180.0)
		var a := _a * (0.12 + 0.22 * p)
		var s := size
		var e := 90.0
		draw_rect(Rect2(Vector2.ZERO, s), Color(1, 0, 0, a * 0.35))
		draw_rect(Rect2(0, 0, s.x, e), Color(1, 0, 0, a))
		draw_rect(Rect2(0, s.y - e, s.x, e), Color(1, 0, 0, a))
		draw_rect(Rect2(0, 0, e, s.y), Color(1, 0, 0, a))
		draw_rect(Rect2(s.x - e, 0, e, s.y), Color(1, 0, 0, a))
