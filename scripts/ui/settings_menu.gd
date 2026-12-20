class_name SettingsMenu
extends Control
## SETTINGS overlay (main menu and in-game): AI dialogue key/proxy,
## volumes and fullscreen. The API key is stored only locally (user://,
## i.e. the browser's IndexedDB) and is never part of the exported files.

signal closed

var _key: LineEdit
var _proxy: LineEdit
var _status: Label
var _panel: PanelContainer


func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_panel = UIKit.panel()
	_panel.custom_minimum_size = Vector2(1000, 0)
	center.add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(980, 500)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)

	box.add_child(UIKit.title("SETTINGS", 40))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 30)
	box.add_child(cols)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = 1.6
	cols.add_child(box)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)

	box.add_child(UIKit.label("AI DIALOGUE (OPTIONAL)", 20, UIKit.HEADER))
	var info := UIKit.label("Bots chat with an LLM (Claude Haiku) when a key or proxy is set. Without it, a built-in offline dialogue system is used. The key is stored only in this browser and sent only to the Anthropic API.", 15, Color(0.75, 0.8, 0.95), 2)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(540, 0)
	box.add_child(info)

	box.add_child(UIKit.label("Anthropic API key", 17))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	_key = LineEdit.new()
	_key.secret = true
	_key.placeholder_text = "sk-ant-..."
	_key.text = String(Settings.get_value("api_key"))
	_key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_key.text_changed.connect(func(t): Settings.set_value("api_key", t.strip_edges()))
	row.add_child(_key)
	var show_btn := UIKit.button("SHOW", UIKit.NAVY_LIGHT, 16, Vector2(80, 44))
	show_btn.pressed.connect(func(): _key.secret = not _key.secret; show_btn.text = "SHOW" if _key.secret else "HIDE")
	row.add_child(show_btn)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	box.add_child(row2)
	var test := UIKit.button("TEST KEY", UIKit.GREEN, 18, Vector2(150, 46))
	test.pressed.connect(_test_key)
	row2.add_child(test)
	var clear := UIKit.button("CLEAR KEY", UIKit.RED, 18, Vector2(150, 46))
	clear.pressed.connect(func(): _key.text = ""; Settings.set_value("api_key", ""); _status.text = "Key removed.")
	row2.add_child(clear)
	_status = UIKit.label("", 16, UIKit.VALUE, 2)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(_status)

	box.add_child(UIKit.label("Proxy URL (optional, keeps the key on a server)", 17))
	_proxy = LineEdit.new()
	_proxy.placeholder_text = "https://your-proxy.example.com/v1/messages"
	_proxy.text = String(Settings.get_value("proxy_url"))
	_proxy.text_changed.connect(func(t): Settings.set_value("proxy_url", t.strip_edges()))
	box.add_child(_proxy)

	var use := CheckButton.new()
	use.text = "Use AI dialogue when available"
	use.button_pressed = bool(Settings.get_value("use_llm"))
	use.toggled.connect(func(on): Settings.set_value("use_llm", on); Sfx.play("click"))
	box.add_child(use)

	right.add_child(UIKit.label("AUDIO", 20, UIKit.HEADER))
	right.add_child(_slider_row("Music", "music_volume"))
	right.add_child(_slider_row("Sound", "sound_volume"))
	right.add_child(UIKit.label("DISPLAY", 20, UIKit.HEADER))

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	right.add_child(buttons)
	var fs := UIKit.button("FULLSCREEN", UIKit.NAVY_LIGHT, 20, Vector2(200, 52))
	fs.pressed.connect(Juice.toggle_fullscreen)
	buttons.add_child(fs)
	var close := UIKit.button("CLOSE", UIKit.GREEN, 22, Vector2(260, 56))
	close.pressed.connect(_close)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(spacer)
	var close_row := HBoxContainer.new()
	close_row.alignment = BoxContainer.ALIGNMENT_CENTER
	close_row.add_child(close)
	right.add_child(close_row)

	_panel.scale = Vector2(0.7, 0.7)
	_panel.pivot_offset = Vector2(500, 260)
	var tw := create_tween()
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("open")
	close.grab_focus()


func _slider_row(text: String, key: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := UIKit.label(text, 17)
	l.custom_minimum_size = Vector2(80, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 5
	s.value = Settings.f(key)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 30)
	row.add_child(s)
	var v := UIKit.label("%d%%" % int(s.value), 18, UIKit.VALUE)
	v.custom_minimum_size = Vector2(64, 0)
	row.add_child(v)
	s.value_changed.connect(func(val): Settings.set_value(key, int(val)); v.text = "%d%%" % int(val); Sfx.play("tick", 0.8 + val / 100.0))
	return row


func _test_key() -> void:
	_status.text = "Testing..."
	var res: Dictionary = await LLM.test_key()
	if res.get("ok", false):
		_status.text = "Key works! Bots will use AI dialogue."
		Sfx.play("chime")
	else:
		_status.text = "Failed: " + str(res.get("error", "unknown"))
		Sfx.play("error")
		Juice.error_shake(_panel, 8)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	Sfx.play("close")
	var tw := create_tween()
	tw.tween_property(_panel, "scale", Vector2(0.8, 0.8), 0.15)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.15)
	await tw.finished
	closed.emit()
	queue_free()
