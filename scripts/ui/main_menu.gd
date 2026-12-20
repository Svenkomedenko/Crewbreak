extends Control
## Main menu: animated space background, PLAY / SETTINGS / FULLSCREEN and
## colour selection. (No QUIT button: this is a web game.)

var _preview: CrewIcon
var _color_buttons: Array = []
var _settings_layer: Control


func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Sfx.set_music_mood("menu")
	add_child(SpaceBG.new())

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	var t := UIKit.title("CREWBREAK", 84)
	root.add_child(t)
	var sub := UIKit.label("find the impostors before they break the crew", 20, UIKit.HEADER, 4)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(sub)

	var mid := HBoxContainer.new()
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 40)
	root.add_child(mid)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	mid.add_child(buttons)
	var play := UIKit.button("PLAY", UIKit.GREEN, 30, Vector2(280, 70))
	play.pressed.connect(func(): Game.goto(Game.SCENE_SETUP))
	buttons.add_child(play)
	var settings := UIKit.button("SETTINGS", UIKit.NAVY_LIGHT, 24, Vector2(280, 58))
	settings.pressed.connect(_open_settings)
	buttons.add_child(settings)
	var fs := UIKit.button("FULLSCREEN", UIKit.NAVY_LIGHT, 24, Vector2(280, 58))
	fs.pressed.connect(Juice.toggle_fullscreen)
	buttons.add_child(fs)

	# Colour select
	var cpanel := UIKit.panel()
	mid.add_child(cpanel)
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", 8)
	cpanel.add_child(cbox)
	var ch := UIKit.label("YOUR COLOR", 20, UIKit.HEADER)
	ch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cbox.add_child(ch)
	_preview = UIKit.crew_icon(Settings.i("player_color"), 110)
	cbox.add_child(_preview)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	cbox.add_child(grid)
	for k in Game.COLORS.size():
		var b := JuicyButton.new()
		b.custom_minimum_size = Vector2(40, 40)
		b.tooltip_text = Game.COLOR_NAMES[k]
		var st := UIKit.button_style(Game.COLORS[k], 10)
		st.set_content_margin_all(0)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", UIKit.button_style(Game.COLORS[k].lightened(0.2), 10))
		b.add_theme_stylebox_override("pressed", UIKit.button_style(Game.COLORS[k].darkened(0.2), 10))
		b.pressed.connect(_pick_color.bind(k))
		grid.add_child(b)
		_color_buttons.append(b)
	_update_color()

	var foot := UIKit.label("WASD move  -  E use  -  Q kill  -  R report  -  TAB tasks  -  M map  -  F sabotage", 15, Color(0.7, 0.78, 1.0), 3)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(foot)
	play.grab_focus()


func _pick_color(k: int) -> void:
	Settings.set_value("player_color", k)
	_update_color()
	Juice.pop(_preview, 0.25)
	Sfx.play("pop", 1.0 + k * 0.03)


func _update_color() -> void:
	var c := Settings.i("player_color")
	_preview.color_idx = c
	_preview.queue_redraw()
	for k in _color_buttons.size():
		_color_buttons[k].text = "*" if k == c else ""


func _open_settings() -> void:
	var s := SettingsMenu.new()
	add_child(s)
