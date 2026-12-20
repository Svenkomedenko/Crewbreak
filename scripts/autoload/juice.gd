extends Node
## Juice autoload: shared "game feel" helpers (hitstop, screen shake,
## vibration, squash tweens, fullscreen) used by every scene.

signal shake_requested(strength: float, duration: float)

var _hitstop_active := false
var touch_mode := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	touch_mode = DisplayServer.is_touchscreen_available()


func _input(event: InputEvent) -> void:
	# Switch to touch UI automatically as soon as a finger touches the screen.
	if event is InputEventScreenTouch and not touch_mode:
		touch_mode = true
	elif event is InputEventKey and touch_mode and event.pressed:
		touch_mode = false


## Briefly freezes the game (time scale) for impact. Uses real time.
func hitstop(duration := 0.08, scale := 0.05) -> void:
	if _hitstop_active:
		return
	_hitstop_active = true
	Engine.time_scale = scale
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstop_active = false


func shake(strength := 6.0, duration := 0.2) -> void:
	shake_requested.emit(strength, duration)


func vibrate(ms: int) -> void:
	if OS.has_feature("web") or OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


## Squash and stretch pop on any Control or Node2D.
func pop(node: CanvasItem, amount := 0.18, duration := 0.35) -> void:
	if node == null or not is_instance_valid(node):
		return
	var base := Vector2.ONE
	if node is Control:
		(node as Control).pivot_offset = (node as Control).size * 0.5
	var t := node.create_tween()
	t.tween_property(node, "scale", base * Vector2(1.0 + amount, 1.0 - amount), duration * 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(node, "scale", base, duration * 0.75).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Gentle horizontal error shake for a Control/Node2D.
func error_shake(node: CanvasItem, strength := 10.0) -> void:
	if node == null or not is_instance_valid(node):
		return
	var start: Vector2 = node.position
	var t := node.create_tween()
	for k in 5:
		var s := strength * (1.0 - float(k) / 5.0)
		t.tween_property(node, "position", start + Vector2(s if k % 2 == 0 else -s, 0), 0.04)
	t.tween_property(node, "position", start, 0.04)


func toggle_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func format_time(seconds: float) -> String:
	var s := int(seconds)
	return "%d:%02d" % [s / 60, s % 60]
