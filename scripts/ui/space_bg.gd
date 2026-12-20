class_name SpaceBG
extends Control
## Animated menu background: twinkling parallax stars, a ringed planet and
## floating astronauts slowly tumbling through space.

var _stars: Array = []
var _floaters: Array = []
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.randomize()
	for k in 220:
		_stars.append({"p": Vector2(_rng.randf(), _rng.randf()), "z": _rng.randf_range(0.2, 1.0), "ph": _rng.randf() * TAU})
	for k in 5:
		_floaters.append(_new_floater(true))


func _new_floater(anywhere := false) -> Dictionary:
	var used: Array = []
	for f in _floaters:
		used.append(f["c"])
	var c := _rng.randi() % Game.COLORS.size()
	return {
		"x": _rng.randf_range(0.0, 1.0) if anywhere else -0.1,
		"y": _rng.randf_range(0.1, 0.9),
		"v": _rng.randf_range(0.015, 0.04),
		"rot": _rng.randf() * TAU,
		"spin": _rng.randf_range(-0.8, 0.8),
		"s": _rng.randf_range(0.5, 1.1),
		"c": c,
	}


func _process(delta: float) -> void:
	_t += delta
	for f in _floaters:
		f["x"] += f["v"] * delta
		f["rot"] += f["spin"] * delta
	for k in _floaters.size():
		if _floaters[k]["x"] > 1.15:
			_floaters[k] = _new_floater()
	queue_redraw()


func _draw() -> void:
	var sz := size
	draw_rect(Rect2(Vector2.ZERO, sz), Color("070a1c"))
	# nebula glow
	draw_circle(sz * Vector2(0.2, 0.3), sz.y * 0.55, Color(0.25, 0.15, 0.5, 0.12))
	draw_circle(sz * Vector2(0.8, 0.8), sz.y * 0.5, Color(0.1, 0.3, 0.6, 0.12))
	for s in _stars:
		var p: Vector2 = s["p"]
		var x := fmod(p.x - _t * 0.01 * s["z"] + 10.0, 1.0) * sz.x
		var a := 0.35 + 0.65 * (0.5 + 0.5 * sin(_t * 2.0 + s["ph"]))
		draw_circle(Vector2(x, p.y * sz.y), 0.6 + 1.6 * s["z"], Color(1, 1, 1, a * s["z"]))
	# planet with ring
	var pc := sz * Vector2(0.82, 0.25)
	var pr := sz.y * 0.16
	draw_circle(pc, pr * 1.25, Color(1.0, 0.5, 0.3, 0.08))
	_ring(pc, pr, true)
	draw_circle(pc, pr, Color("c2412d"))
	draw_circle(pc - Vector2(pr * 0.2, pr * 0.2), pr * 0.82, Color("e0663f"))
	draw_circle(pc - Vector2(pr * 0.35, pr * 0.38), pr * 0.35, Color(1, 0.8, 0.6, 0.25))
	_ring(pc, pr, false)
	# floating astronauts
	for f in _floaters:
		var pos := Vector2(f["x"] * sz.x, f["y"] * sz.y + sin(_t + f["rot"]) * 12.0)
		draw_set_transform(pos, f["rot"], Vector2.ONE * f["s"])
		CrewArt.draw_crewmate(self, Game.color_of(f["c"]), 1.0, _t * 2.0, 1.0, false, 1.0, false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _ring(c: Vector2, r: float, back: bool) -> void:
	var pts := PackedVector2Array()
	for k in 33:
		var a := (PI if back else 0.0) + PI * float(k) / 32.0
		pts.append(c + Vector2(cos(a) * r * 1.8, sin(a) * r * 0.35).rotated(-0.3))
	draw_polyline(pts, Color(1, 0.85, 0.6, 0.55 if back else 0.85), 5.0, true)
