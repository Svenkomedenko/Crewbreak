class_name CrewArt
extends RefCounted
## Procedural drawing of the Crewbreak astronaut (no image assets).
## Origin is at the character's feet. All functions draw onto any CanvasItem.

static func rrect(r: Rect2, radius: float, seg := 4) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var rad := minf(radius, minf(r.size.x, r.size.y) * 0.5 - 0.6)
	var corners := [
		[Vector2(r.end.x - rad, r.position.y + rad), -PI * 0.5],
		[Vector2(r.end.x - rad, r.end.y - rad), 0.0],
		[Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5],
		[Vector2(r.position.x + rad, r.position.y + rad), PI],
	]
	for c in corners:
		var center: Vector2 = c[0]
		var a0: float = c[1]
		for k in seg + 1:
			var a := a0 + (PI * 0.5) * float(k) / seg
			pts.append(center + Vector2(cos(a), sin(a)) * rad)
	return pts


## Rounded rect with independent top/bottom radius (the astronaut body).
static func capsule(r: Rect2, top_r: float, bottom_r: float, seg := 5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var tr := minf(top_r, r.size.x * 0.5 - 0.6)
	var br := minf(bottom_r, minf(r.size.x * 0.5, r.size.y - tr) - 0.6)
	for k in seg + 1:
		var a := -PI * 0.5 + (PI * 0.5) * float(k) / seg
		pts.append(Vector2(r.end.x - tr, r.position.y + tr) + Vector2(cos(a), sin(a)) * tr)
	for k in seg + 1:
		var a := (PI * 0.5) * float(k) / seg
		pts.append(Vector2(r.end.x - br, r.end.y - br) + Vector2(cos(a), sin(a)) * br)
	for k in seg + 1:
		var a := PI * 0.5 + (PI * 0.5) * float(k) / seg
		pts.append(Vector2(r.position.x + br, r.end.y - br) + Vector2(cos(a), sin(a)) * br)
	for k in seg + 1:
		var a := PI + (PI * 0.5) * float(k) / seg
		pts.append(Vector2(r.position.x + tr, r.position.y + tr) + Vector2(cos(a), sin(a)) * tr)
	return pts


static func ellipse(center: Vector2, radii: Vector2, seg := 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in seg:
		var a := TAU * float(k) / seg
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	return pts


static func _poly(ci: CanvasItem, pts: PackedVector2Array, col: Color, outline: Color, width := 3.0) -> void:
	ci.draw_colored_polygon(pts, col)
	if outline.a > 0.0:
		var closed := pts.duplicate()
		closed.append(pts[0])
		ci.draw_polyline(closed, outline, width, true)


## Full astronaut. `facing` 1 = right, -1 = left. `leg` is the walk phase.
## `alpha` < 1 for ghosts (drawn without legs, with a wavy tail).
static func draw_crewmate(ci: CanvasItem, col: Color, facing: float, leg: float, alpha := 1.0, ghost := false, s := 1.0, shadow := true) -> void:
	var dark := col.darkened(0.38)
	dark.a = alpha
	var base := col
	base.a = alpha
	var outline := Color(0.05, 0.06, 0.1, 0.9 * alpha)
	var f := facing
	if shadow and not ghost:
		ci.draw_colored_polygon(ellipse(Vector2(0, -1) * s, Vector2(20, 6) * s), Color(0, 0, 0, 0.28 * alpha))
	if not ghost:
		# Legs
		var l1 := sin(leg) * 5.0
		var l2 := -sin(leg) * 5.0
		_poly(ci, _scaled(rrect(Rect2(-16 + l1 * 0.6, -16 - maxf(0.0, l1) * 0.6, 13, 16), 5), s), base, outline)
		_poly(ci, _scaled(rrect(Rect2(3 + l2 * 0.6, -16 - maxf(0.0, l2) * 0.6, 13, 16), 5), s), base, outline)
	# Backpack (behind the facing direction)
	var bp := Rect2(-25, -45, 12, 28) if f > 0 else Rect2(13, -45, 12, 28)
	_poly(ci, _scaled(rrect(bp, 5), s), dark, outline)
	# Body
	var body_rect := Rect2(-18, -58, 36, 48)
	var body := capsule(body_rect, 18, 7)
	if ghost:
		body = PackedVector2Array()
		for k in 7:
			var a := -PI + PI * float(k) / 6.0
			body.append(Vector2(cos(a) * 18, -40 + sin(a) * 18))
		for k in 9:
			var x := 18.0 - 36.0 * float(k) / 8.0
			body.append(Vector2(x, -6.0 + (6.0 if k % 2 == 0 else 0.0)))
	_poly(ci, _scaled(body, s), base, outline)
	# Body shading
	var shade := capsule(Rect2(-18, -30, 36, 20), 2, 7) if not ghost else PackedVector2Array()
	if shade.size() > 0:
		ci.draw_colored_polygon(_scaled(shade, s), Color(0, 0, 0, 0.12 * alpha))
	# Visor
	var vr := Rect2(-2, -50, 22, 14) if f > 0 else Rect2(-20, -50, 22, 14)
	var visor_col := Color(0.56, 0.85, 1.0, alpha)
	_poly(ci, _scaled(rrect(vr, 7), s), visor_col, outline, 2.5)
	var vs := Rect2(vr.position.x, vr.position.y + 7, vr.size.x, 7)
	ci.draw_colored_polygon(_scaled(rrect(vs, 3.5), s), Color(0.32, 0.6, 0.85, alpha))
	var hl := Rect2(vr.position.x + (9 if f > 0 else 4), vr.position.y + 2.5, 8, 3.5)
	ci.draw_colored_polygon(_scaled(rrect(hl, 1.7), s), Color(1, 1, 1, 0.9 * alpha))


static func _scaled(pts: PackedVector2Array, s: float) -> PackedVector2Array:
	if s == 1.0:
		return pts
	var out := PackedVector2Array()
	out.resize(pts.size())
	for k in pts.size():
		out[k] = pts[k] * s
	return out


## Dead body: lower half of the suit with a bone sticking out.
static func draw_body(ci: CanvasItem, col: Color, facing: float) -> void:
	var outline := Color(0.05, 0.06, 0.1, 0.9)
	ci.draw_colored_polygon(ellipse(Vector2(0, -2), Vector2(24, 7)), Color(0, 0, 0, 0.3))
	_poly(ci, rrect(Rect2(-17, -14, 14, 14), 5), col, outline)
	_poly(ci, rrect(Rect2(4, -12, 14, 12), 5), col, outline)
	var half := PackedVector2Array([Vector2(-18, -30), Vector2(18, -30), Vector2(18, -14), Vector2(12, -8), Vector2(-12, -8), Vector2(-18, -14)])
	_poly(ci, half, col, outline)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-18, -30), Vector2(18, -30), Vector2(18, -26), Vector2(-18, -26)]), Color(0.75, 0.1, 0.12))
	# bone
	ci.draw_rect(Rect2(-3, -44, 6, 16), Color(0.97, 0.95, 0.9))
	ci.draw_circle(Vector2(-3.5, -45), 4.5, Color(0.97, 0.95, 0.9))
	ci.draw_circle(Vector2(3.5, -45), 4.5, Color(0.97, 0.95, 0.9))
	var back := Rect2(-25 if facing > 0 else 13, -30, 12, 16)
	_poly(ci, rrect(back, 4), col.darkened(0.38), outline)
