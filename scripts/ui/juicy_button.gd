class_name JuicyButton
extends Button
## Button with game feel: hover grow, squash on press, elastic release,
## randomised click/hover sounds and keyboard/controller focus feedback.

var hover_scale := 1.06
var _tween: Tween


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))
	focus_entered.connect(_on_hover.bind(true))
	focus_exited.connect(_on_hover.bind(false))
	button_down.connect(_on_down)
	button_up.connect(_on_up)
	pressed.connect(_on_pressed)
	resized.connect(func(): pivot_offset = size * 0.5)
	pivot_offset = size * 0.5


func _anim(to: Vector2, dur: float, trans := Tween.TRANS_BACK) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "scale", to, dur).set_trans(trans).set_ease(Tween.EASE_OUT)


func _on_hover(on: bool) -> void:
	if disabled:
		return
	if on:
		Sfx.play("hover", 1.0, 0.1, -6.0)
	_anim(Vector2.ONE * (hover_scale if on else 1.0), 0.18)


func _on_down() -> void:
	_anim(Vector2(1.08, 0.86), 0.08, Tween.TRANS_QUAD)


func _on_up() -> void:
	_anim(Vector2.ONE * (hover_scale if is_hovered() else 1.0), 0.45, Tween.TRANS_ELASTIC)


func _on_pressed() -> void:
	Sfx.play("click")
	Juice.vibrate(12)
