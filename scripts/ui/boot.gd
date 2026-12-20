extends Control
## First screen: "Click / tap to start". Browsers block audio until the user
## interacts with the page, so audio is unlocked here.

var _label: Label
var _t := 0.0
var _started := false


func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(SpaceBG.new())
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 26)
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var t := UIKit.title("CREWBREAK", 86)
	box.add_child(t)
	_label = UIKit.label("CLICK OR TAP TO START", 30, UIKit.VALUE, 8)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_label)
	var hint := UIKit.label("Best with sound on", 18, Color(0.7, 0.78, 1.0), 4)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)


func _process(delta: float) -> void:
	_t += delta
	_label.modulate.a = 0.55 + 0.45 * sin(_t * 4.0)


func _input(event: InputEvent) -> void:
	if _started:
		return
	var go := false
	if event is InputEventMouseButton and event.pressed:
		go = true
	elif event is InputEventScreenTouch and event.pressed:
		go = true
	elif event is InputEventKey and event.pressed:
		go = true
	elif event is InputEventJoypadButton and event.pressed:
		go = true
	if go:
		_started = true
		get_viewport().set_input_as_handled()
		_label.text = "LOADING SOUNDS..."
		await get_tree().process_frame
		Sfx.unlock()
		Sfx.play("chime")
		Game.goto(Game.SCENE_MENU)
