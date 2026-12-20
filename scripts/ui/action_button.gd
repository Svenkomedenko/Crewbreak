class_name ActionButton
extends Control
## Big round HUD action button (USE, REPORT, KILL, SABOTAGE, MAP).
## Works with the mouse and with multi-touch (so the joystick and a button can
## be used at the same time on phones). Shows cooldown numbers and the key hint.

signal activated

var text := "USE"
var key_hint := ""
var radius := 70.0
var base_color := Color("3c8cff")
var enabled := true:
	set(v):
		if v != enabled:
			enabled = v
			queue_redraw()
var cooldown_text := "":
	set(v):
		if v != cooldown_text:
			cooldown_text = v
			queue_redraw()
var _press := 0.0
var _touch_index := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pivot_offset = size * 0.5


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or modulate.a < 0.5:
		return
	var center := get_global_rect().get_center()
	if event is InputEventScreenTouch:
		var inside: bool = event.position.distance_to(center) <= radius * 1.05
		if event.pressed and inside:
			_touch_index = event.index
			_trigger()
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == _touch_index:
			_touch_index = -1
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return  # already handled as a touch
		if event.position.distance_to(center) <= radius * 1.05:
			_trigger()
			get_viewport().set_input_as_handled()


func _trigger() -> void:
	_press = 1.0
	scale = Vector2(1.12, 0.86)
	var t := create_tween()
	t.tween_property(self, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if enabled:
		Sfx.play("click", 0.9)
		Juice.vibrate(15)
		activated.emit()
	else:
		Sfx.play("error", 1.5, 0.05, -10.0)


func _draw() -> void:
	var c := size * 0.5
	var col := base_color if enabled else Color(0.35, 0.37, 0.42)
	draw_circle(c + Vector2(0, 5), radius, Color(0, 0, 0, 0.35))
	draw_circle(c, radius, col.darkened(0.35))
	draw_circle(c - Vector2(0, 3), radius - 5, col)
	draw_arc(c - Vector2(0, 3), radius - 9, PI * 1.1, PI * 1.9, 16, Color(1, 1, 1, 0.3), 4.0, true)
	var font := UIKit.bold_font()
	var fs := int(clampf(radius * 0.32, 12, 26))
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var a := 1.0 if enabled else 0.55
	draw_string_outline(font, c + Vector2(-tw * 0.5, fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.6 * a))
	draw_string(font, c + Vector2(-tw * 0.5, fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
	if key_hint != "" and not Juice.touch_mode:
		draw_circle(c + Vector2(radius * 0.62, -radius * 0.62), 13, Color(0, 0, 0, 0.6))
		draw_string(font, c + Vector2(radius * 0.62 - 6, -radius * 0.62 + 6), key_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	if cooldown_text != "":
		draw_circle(c, radius - 5, Color(0, 0, 0, 0.45))
		var cw := font.get_string_size(cooldown_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
		draw_string(font, c + Vector2(-cw * 0.5, 12), cooldown_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color.WHITE)
