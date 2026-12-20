class_name VirtualJoystick
extends Control
## Floating virtual joystick for touch devices (left half of the screen).

var value := Vector2.ZERO
var _index := -1
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO
const RADIUS := 70.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if not visible:
		_index = -1
		value = Vector2.ZERO
		return
	if event is InputEventScreenTouch:
		if event.pressed and _index < 0 and event.position.x < size.x * 0.45 and event.position.y > size.y * 0.3:
			_index = event.index
			_origin = event.position
			_knob = _origin
			value = Vector2.ZERO
			queue_redraw()
		elif not event.pressed and event.index == _index:
			_index = -1
			value = Vector2.ZERO
			queue_redraw()
	elif event is InputEventScreenDrag and event.index == _index:
		var d: Vector2 = event.position - _origin
		if d.length() > RADIUS:
			d = d.normalized() * RADIUS
		_knob = _origin + d
		value = d / RADIUS
		if value.length() < 0.15:
			value = Vector2.ZERO
		queue_redraw()


func _draw() -> void:
	var o := _origin if _index >= 0 else Vector2(150, size.y - 150)
	var k := _knob if _index >= 0 else o
	draw_circle(o, RADIUS + 10, Color(1, 1, 1, 0.08))
	draw_arc(o, RADIUS + 10, 0, TAU, 40, Color(1, 1, 1, 0.35), 3.0, true)
	draw_circle(k, 36, Color(1, 1, 1, 0.35))
	draw_circle(k, 28, Color(1, 1, 1, 0.55))
