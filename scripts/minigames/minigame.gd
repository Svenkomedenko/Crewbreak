class_name Minigame
extends Control
## Base class for every mini-game (one scene per mini-game).
## Provides the sci-fi metal panel with bevels, screws and glowing lights,
## open/close animations, particle bursts, error feedback and the shared
## completion sequence (panel pop, bouncing green checkmark, confetti, chime,
## slide away). Subclasses override mg_ready / mg_process / mg_draw / mg_input.

signal completed
signal closed

const PANEL_SIZE := Vector2(660, 500)
const CONTENT_RECT := Rect2(40, 70, 580, 390)

var game: Match
var params: Dictionary = {}
var title_text := "TASK"
var panel: Control
var content: Control
var done := false
var _closing := false
var _flash := 0.0
var _check := 0.0
var _lights_t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UIKit.theme()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and not done:
			close())
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	panel = Control.new()
	panel.custom_minimum_size = PANEL_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.draw.connect(_draw_panel)
	center.add_child(panel)
	content = Control.new()
	content.position = CONTENT_RECT.position
	content.size = CONTENT_RECT.size
	content.clip_contents = false
	content.mouse_filter = Control.MOUSE_FILTER_STOP
	content.draw.connect(func(): mg_draw(content))
	content.gui_input.connect(_on_content_input)
	panel.add_child(content)
	var close_btn := UIKit.button("X", UIKit.RED, 20, Vector2(46, 46))
	close_btn.position = Vector2(PANEL_SIZE.x - 62, 14)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(close)
	panel.add_child(close_btn)
	mg_ready()
	# Open animation: drop in with overshoot.
	panel.pivot_offset = PANEL_SIZE * 0.5
	panel.scale = Vector2(0.6, 0.6)
	panel.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(panel, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(panel, "modulate:a", 1.0, 0.15)
	Sfx.play("open")


# --- overridable hooks -------------------------------------------------------

func mg_ready() -> void:
	pass


func mg_process(_delta: float) -> void:
	pass


func mg_draw(_ci: Control) -> void:
	pass


func mg_input(_event: InputEvent, _pos: Vector2) -> void:
	pass


# --- base behaviour ----------------------------------------------------------

func _process(delta: float) -> void:
	_lights_t += delta
	_flash = move_toward(_flash, 0.0, delta * 3.0)
	if not done:
		mg_process(delta)
	content.queue_redraw()
	panel.queue_redraw()


func _on_content_input(event: InputEvent) -> void:
	if done:
		return
	var pos := Vector2.ZERO
	if event is InputEventMouse:
		pos = event.position
	mg_input(event, pos)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not done:
		get_viewport().set_input_as_handled()
		close()


func close(immediate := false) -> void:
	if _closing:
		return
	_closing = true
	if immediate:
		closed.emit()
		queue_free()
		return
	Sfx.play("close")
	var t := create_tween()
	t.tween_property(panel, "position:y", panel.position.y + 700.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(self, "modulate:a", 0.0, 0.35)
	await t.finished
	closed.emit()
	queue_free()


## Shared completion sequence.
func complete() -> void:
	if done:
		return
	done = true
	completed.emit()
	Sfx.play("chime")
	Juice.vibrate(60)
	Juice.hitstop(0.06, 0.2)
	var t := create_tween()
	t.tween_property(panel, "scale", Vector2(1.08, 0.94), 0.1)
	t.tween_property(panel, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var ct := create_tween()
	ct.tween_property(self, "_check", 1.0, 0.55).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	confetti(CONTENT_RECT.size * 0.5, 70)
	await get_tree().create_timer(1.25).timeout
	if _closing:
		return
	_closing = true
	var out := create_tween()
	out.tween_property(panel, "position:x", panel.position.x + 1400.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	out.parallel().tween_property(self, "modulate:a", 0.0, 0.45)
	Sfx.play("whoosh", 1.3)
	await out.finished
	closed.emit()
	queue_free()


## Mistake feedback: red flash, gentle shake, soft buzz. Never punishing.
func fail(soft := false) -> void:
	_flash = 1.0
	Sfx.play("error", 1.0, 0.05, -4.0 if soft else 0.0)
	Juice.vibrate(40)
	var base := panel.position
	var t := create_tween()
	for k in 4:
		t.tween_property(panel, "position", base + Vector2(9.0 * (1.0 - k / 4.0) * (1 if k % 2 == 0 else -1), 0), 0.04)
	t.tween_property(panel, "position", base, 0.04)


func impact(strength := 4.0) -> void:
	Juice.hitstop(0.05, 0.1)
	var base := panel.position
	var t := create_tween()
	t.tween_property(panel, "position", base + Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * strength, 0.03)
	t.tween_property(panel, "position", base, 0.08)


## One-shot particle burst in content coordinates.
func burst(pos: Vector2, color: Color, amount := 16, speed := 220.0, gravity := 400.0, size := 4.0, lifetime := 0.6) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = 1.0
	p.spread = 180.0
	p.direction = Vector2(0, -1)
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector2(0, gravity)
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size
	p.color = color
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	content.add_child(p)
	p.emitting = true
	get_tree().create_timer(lifetime + 0.5).timeout.connect(p.queue_free)
	return p


func confetti(pos: Vector2, amount := 60) -> void:
	for col in [Color("ff4d6d"), Color("ffd84a"), Color("4dd2ff"), Color("57e07a"), Color("c77dff")]:
		var p := burst(pos, col, amount / 5, 520.0, 700.0, 7.0, 1.3)
		p.angular_velocity_min = -400
		p.angular_velocity_max = 400


# --- panel drawing -----------------------------------------------------------

func _draw_panel() -> void:
	var ci := panel
	var r := Rect2(Vector2.ZERO, PANEL_SIZE)
	# soft shadow
	for k in 4:
		ci.draw_style_box(_box(Color(0, 0, 0, 0.12), 28 + k * 4), r.grow(6 + k * 5).grow_individual(0, -8, 0, 8))
	# metal body with bevel
	ci.draw_style_box(_box(Color("5d6b82"), 26), r)
	ci.draw_style_box(_box(Color("7d8ba3"), 24), r.grow(-4).grow_individual(0, 0, 0, -6))
	ci.draw_style_box(_box(Color("4a5670"), 22), r.grow(-12))
	# brushed metal stripes
	for k in 22:
		var y := 16.0 + k * 22.0
		ci.draw_line(Vector2(20, y), Vector2(PANEL_SIZE.x - 20, y), Color(1, 1, 1, 0.025), 2.0)
	# content recess
	ci.draw_style_box(_box(Color("10162a"), 16), CONTENT_RECT.grow(10))
	ci.draw_style_box(_box(Color("1a2340"), 14), CONTENT_RECT.grow(4))
	# screws
	for p in [Vector2(22, 22), Vector2(PANEL_SIZE.x - 22, PANEL_SIZE.y - 22), Vector2(22, PANEL_SIZE.y - 22), Vector2(PANEL_SIZE.x - 22, 22)]:
		_screw(ci, p)
	# title plate and status lights
	var font := UIKit.bold_font()
	ci.draw_style_box(_box(Color("1f2a44"), 10), Rect2(36, 16, 380, 40))
	ci.draw_string(font, Vector2(52, 45), title_text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("cfe3ff"))
	for k in 3:
		var on := fmod(_lights_t * 1.5 + k * 0.33, 1.0) < 0.5
		var col: Color = [Color("ff5050"), Color("ffd84a"), Color("57e07a")][k]
		ci.draw_circle(Vector2(450 + k * 34, 36), 10, Color(0, 0, 0, 0.4))
		ci.draw_circle(Vector2(450 + k * 34, 36), 8, col if on else col.darkened(0.7))
		if on:
			ci.draw_circle(Vector2(450 + k * 34, 36), 14, Color(col, 0.25))
	# error flash
	if _flash > 0.0:
		ci.draw_style_box(_box(Color(1, 0.1, 0.1, 0.35 * _flash), 26), r)
	# completion checkmark
	if _check > 0.0:
		var c := CONTENT_RECT.get_center()
		var s := _check
		ci.draw_circle(c, 110 * s, Color(0.1, 0.6, 0.25, 0.9))
		ci.draw_circle(c, 96 * s, Color(0.2, 0.85, 0.4))
		var pts := PackedVector2Array([c + Vector2(-50, 0) * s, c + Vector2(-14, 38) * s, c + Vector2(54, -40) * s])
		ci.draw_polyline(pts, Color.WHITE, 22 * s, true)


func _box(col: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	return s


func _screw(ci: CanvasItem, p: Vector2) -> void:
	ci.draw_circle(p + Vector2(1, 2), 9, Color(0, 0, 0, 0.35))
	ci.draw_circle(p, 9, Color("9aa6bb"))
	ci.draw_circle(p, 7, Color("c5cede"))
	ci.draw_line(p + Vector2(-5, -2), p + Vector2(5, 2), Color("5d6b82"), 2.5)


# --- shared drawing helpers for subclasses ------------------------------------

func text(ci: CanvasItem, pos: Vector2, s: String, size := 20, col := Color.WHITE, centered := true) -> void:
	var font := UIKit.bold_font()
	var p := pos
	if centered:
		p.x -= font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5
	ci.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.6 * col.a))
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func glow_light(ci: CanvasItem, p: Vector2, col: Color, on: bool, r := 10.0) -> void:
	ci.draw_circle(p, r + 2, Color(0, 0, 0, 0.5))
	ci.draw_circle(p, r, col if on else col.darkened(0.75))
	if on:
		ci.draw_circle(p, r * 2.0, Color(col, 0.18))
		ci.draw_circle(p - Vector2(r * 0.3, r * 0.3), r * 0.35, Color(1, 1, 1, 0.6))
