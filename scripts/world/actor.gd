class_name Actor
extends Node2D
## One astronaut in the match (the human player or a bot).
## Handles drawing (with walk bobbing, squash & stretch and dust puffs),
## movement with wall collisions, and per-player match state.

const BASE_SPEED := 190.0
const FEET_HALF := Vector2(11, 7)

var id := 0
var color_idx := 0
var pname := "Red"
var is_bot := true
var is_impostor := false
var alive := true
var in_vent := false
var vent_id := ""
var tasks: Array = []          # task instances (see TaskSystem)
var kill_cooldown := 0.0
var emergency_left := 1
var personality := "calm"
var brain = null                # BotBrain for bots
var seen_by_player := true      # visibility in the human's view
var scanning := false           # Submit Scan visual task in progress
var scan_t := 0.0
var busy := false               # human is inside a mini-game

var facing := 1.0
var velocity := Vector2.ZERO
var _walk := 0.0
var _phase := 0.0
var _land := 0.0
var _dust: CPUParticles2D
var _label: Label
var _vent_anim := 0.0


func setup(p_id: int, p_color: int, bot: bool) -> void:
	id = p_id
	color_idx = p_color
	pname = Game.name_of(p_color)
	is_bot = bot
	name = "Actor_%s" % pname


func _ready() -> void:
	_dust = CPUParticles2D.new()
	_dust.emitting = false
	_dust.amount = 10
	_dust.lifetime = 0.45
	_dust.one_shot = false
	_dust.explosiveness = 0.0
	_dust.position = Vector2(0, -2)
	_dust.direction = Vector2(0, -1)
	_dust.spread = 70.0
	_dust.gravity = Vector2(0, -30)
	_dust.initial_velocity_min = 10.0
	_dust.initial_velocity_max = 35.0
	_dust.scale_amount_min = 3.0
	_dust.scale_amount_max = 6.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0))
	_dust.scale_amount_curve = curve
	_dust.color = Color(0.85, 0.85, 0.9, 0.45)
	_dust.z_index = -1
	add_child(_dust)
	_label = Label.new()
	_label.text = pname
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 5)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.size = Vector2(120, 22)
	_label.position = Vector2(-60, -84)
	add_child(_label)


func color() -> Color:
	return Game.color_of(color_idx)


func set_name_color(c: Color) -> void:
	_label.add_theme_color_override("font_color", c)


## Moves with collisions (ghosts float through walls).
func move(dir: Vector2, speed_mult: float, delta: float, map: WorldMap) -> void:
	if in_vent:
		velocity = Vector2.ZERO
	else:
		var speed := BASE_SPEED * speed_mult * (1.25 if not alive else 1.0)
		velocity = velocity.lerp(dir * speed, clampf(delta * 14.0, 0.0, 1.0))
		if dir == Vector2.ZERO and velocity.length() < 5.0:
			velocity = Vector2.ZERO
		var motion := velocity * delta
		if not alive:
			var ws := map.world_size()
			position = (position + motion).clamp(Vector2(20, 40), ws - Vector2(20, 10))
		else:
			position = map.move_and_slide(position, motion, FEET_HALF)
	if absf(dir.x) > 0.1:
		facing = signf(dir.x)
	_animate(delta)


func _animate(delta: float) -> void:
	var moving := velocity.length() > 20.0
	var was := _walk
	_walk = move_toward(_walk, 1.0 if moving else 0.0, delta * 6.0)
	if moving:
		_phase += delta * (velocity.length() / 190.0) * 13.0
	elif was > 0.5 and _walk <= 0.5:
		_land = 1.0  # little squash when stopping
	_land = move_toward(_land, 0.0, delta * 4.0)
	if _vent_anim > 0.0:
		_vent_anim = move_toward(_vent_anim, 0.0, delta * 3.0)
	if _dust:
		_dust.emitting = moving and alive and not in_vent and visible
	queue_redraw()


func _draw() -> void:
	if in_vent and _vent_anim <= 0.0:
		return
	var bob := absf(sin(_phase)) * 4.0 * _walk
	var squash := 1.0 + sin(_phase * 2.0) * 0.045 * _walk - _land * 0.12
	var stretch := 1.0 / squash
	var vent_scale := 1.0
	if _vent_anim > 0.0:
		vent_scale = _vent_anim if in_vent else 1.0 - _vent_anim * 0.0
	if not alive:
		var float_y := sin(Time.get_ticks_msec() / 400.0 + id) * 4.0
		draw_set_transform(Vector2(0, -6 + float_y), 0.0, Vector2.ONE)
		CrewArt.draw_crewmate(self, color(), facing, 0.0, 0.45, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	draw_set_transform(Vector2(0, -bob), 0.0, Vector2(stretch, squash) * vent_scale)
	CrewArt.draw_crewmate(self, color(), facing, _phase if _walk > 0.05 else 0.0, 1.0, false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if scanning and Settings.b("visual_tasks"):
		_draw_scan()


func _draw_scan() -> void:
	# Green scanning beam that sweeps up and down over the character.
	var t := fmod(scan_t, 1.6) / 1.6
	var y := -60.0 + 58.0 * (1.0 - absf(t * 2.0 - 1.0))
	draw_rect(Rect2(-34, -64, 68, 66), Color(0.2, 1.0, 0.5, 0.08))
	draw_rect(Rect2(-34, y - 3, 68, 6), Color(0.3, 1.0, 0.6, 0.85))
	draw_rect(Rect2(-34, y - 10, 68, 20), Color(0.3, 1.0, 0.6, 0.2))
	draw_colored_polygon(CrewArt.ellipse(Vector2(0, -2), Vector2(32, 9)), Color(0.2, 0.9, 0.5, 0.35))


func pop_vent(entering: bool) -> void:
	_vent_anim = 1.0
	if entering:
		var t := create_tween()
		t.tween_property(self, "scale", Vector2(1.3, 0.2), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		t.tween_callback(func(): scale = Vector2.ONE)
	else:
		scale = Vector2(0.6, 1.5)
		var t := create_tween()
		t.tween_property(self, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func squash_pop(amount := 0.25) -> void:
	scale = Vector2(1.0 + amount, 1.0 - amount)
	var t := create_tween()
	t.tween_property(self, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func make_ghost() -> void:
	alive = false
	scanning = false
	in_vent = false
	z_index = 5
	_label.modulate = Color(1, 1, 1, 0.6)


func feet() -> Vector2:
	return position


func center() -> Vector2:
	return position + Vector2(0, -30)


func can_be_seen() -> bool:
	return alive and not in_vent
