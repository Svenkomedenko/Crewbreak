extends Minigame
## Fuel Engines (long task): hold the button to fill the tank. Liquid uses a
## wave shader, bubbles rise, the gauge needle wobbles on a spring, glugging
## sounds rise in pitch and a splash plays when full.

const FILL_TIME := 5.5
const TANK := Rect2(60, 40, 200, 320)

var level := 0.0
var holding := false
var needle := 0.0
var needle_v := 0.0
var bubbles: Array = []
var glug_t := 0.0
var liquid: ColorRect
var mat: ShaderMaterial
var overlay: Control


func mg_ready() -> void:
	title_text = "Fuel Engines"
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float level = 0.0;
uniform float t = 0.0;
uniform float agitation = 0.0;
void fragment() {
	float wave = sin(UV.x * 12.0 + t * 4.0) * 0.012 + sin(UV.x * 23.0 - t * 6.0) * 0.006 * (1.0 + agitation * 3.0);
	float surface = 1.0 - level + wave;
	if (UV.y < surface) { discard; }
	float depth = (UV.y - surface) / max(level, 0.01);
	vec3 top = vec3(1.0, 0.82, 0.25);
	vec3 deep = vec3(0.85, 0.42, 0.05);
	vec3 c = mix(top, deep, clamp(depth, 0.0, 1.0));
	float foam = smoothstep(0.02, 0.0, UV.y - surface);
	c = mix(c, vec3(1.0, 0.96, 0.8), foam);
	float shine = smoothstep(0.08, 0.0, abs(UV.x - 0.2)) * 0.25;
	COLOR = vec4(c + shine, 1.0);
}
"""
	mat = ShaderMaterial.new()
	mat.shader = sh
	liquid = ColorRect.new()
	liquid.material = mat
	liquid.position = TANK.position
	liquid.size = TANK.size
	liquid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(liquid)
	overlay = Control.new()
	overlay.size = CONTENT_RECT.size
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_bubbles)
	content.add_child(overlay)


func _button_rect() -> Rect2:
	return Rect2(380, 250, 150, 110)


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _button_rect().grow(10).has_point(pos):
			holding = true
			Sfx.play("clunk", 1.2)
		elif not event.pressed:
			holding = false


func mg_process(delta: float) -> void:
	if holding:
		level = minf(1.0, level + delta / FILL_TIME)
		glug_t -= delta
		if glug_t <= 0.0:
			glug_t = randf_range(0.22, 0.34)
			Sfx.play("glug", 0.8 + level * 0.9, 0.08)
			Juice.vibrate(8)
		if randf() < delta * 14.0:
			bubbles.append(Vector3(TANK.position.x + randf_range(15, TANK.size.x - 15), TANK.end.y - 6, randf_range(3, 8)))
		if level >= 1.0:
			holding = false
			Sfx.play("splash")
			burst(Vector2(TANK.get_center().x, TANK.position.y + 10), Color("ffd35a"), 40, 380, 700, 6)
			impact(6)
			complete()
	# needle spring towards level with wobble
	var target := level * 0.9 + (sin(_lights_t * 30.0) * 0.015 if holding else 0.0)
	needle_v += (target - needle) * 120.0 * delta
	needle_v *= 0.86
	needle += needle_v * delta
	var surface := TANK.end.y - TANK.size.y * level
	for k in range(bubbles.size() - 1, -1, -1):
		var b: Vector3 = bubbles[k]
		b.y -= delta * 120.0
		b.x += sin(b.y * 0.08) * 0.6
		bubbles[k] = b
		if b.y < surface:
			bubbles.remove_at(k)
	mat.set_shader_parameter("level", level)
	mat.set_shader_parameter("t", _lights_t)
	mat.set_shader_parameter("agitation", 1.0 if holding else 0.0)


func mg_draw(ci: Control) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, CONTENT_RECT.size), Color("1d2436"))
	# tank glass
	ci.draw_style_box(_box(Color("0b0f19"), 18), TANK.grow(10))
	ci.draw_style_box(_box(Color("16203a"), 14), TANK)
	for k in 5:
		var y := TANK.position.y + TANK.size.y * k / 5.0
		ci.draw_line(Vector2(TANK.end.x - 30, y), Vector2(TANK.end.x, y), Color(1, 1, 1, 0.3), 2.0)
	# gauge
	var gc := Vector2(455, 130)
	ci.draw_circle(gc, 86, Color("0b0f19"))
	ci.draw_circle(gc, 80, Color("e8eef9"))
	for k in 11:
		var a := PI * 0.8 + (PI * 1.4) * k / 10.0
		ci.draw_line(gc + Vector2(cos(a), sin(a)) * 62, gc + Vector2(cos(a), sin(a)) * 74, Color("2b2f3a"), 3.0)
	ci.draw_arc(gc, 68, PI * 0.8 + PI * 1.4 * 0.8, PI * 2.2, 16, Color("57e07a"), 8.0)
	var na := PI * 0.8 + PI * 1.4 * clampf(needle / 0.9, 0.0, 1.05)
	ci.draw_line(gc, gc + Vector2(cos(na), sin(na)) * 66, Color("e0444e"), 5.0, true)
	ci.draw_circle(gc, 9, Color("2b2f3a"))
	text(ci, gc + Vector2(0, 46), "%d%%" % int(level * 100), 22, Color("2b2f3a"))
	# button
	var br := _button_rect()
	var depth := 8.0 if holding else 0.0
	ci.draw_style_box(_box(Color("0b0f19"), 18), br.grow(6))
	ci.draw_style_box(_box(Color("8a1d22"), 18), Rect2(br.position + Vector2(0, 10), br.size - Vector2(0, 10)))
	ci.draw_style_box(_box(Color("e0444e") if not holding else Color("ff6b6b"), 18), Rect2(br.position + Vector2(0, depth), br.size - Vector2(0, 10)))
	text(ci, br.get_center() + Vector2(0, depth + 4), "HOLD", 30, Color.WHITE)


func _draw_bubbles() -> void:
	for b in bubbles:
		var v: Vector3 = b
		overlay.draw_circle(Vector2(v.x, v.y), v.z, Color(1, 1, 1, 0.45))
		overlay.draw_circle(Vector2(v.x - v.z * 0.3, v.y - v.z * 0.3), v.z * 0.3, Color(1, 1, 1, 0.8))
	overlay.queue_redraw()
