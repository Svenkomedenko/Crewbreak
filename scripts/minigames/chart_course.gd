extends Minigame
## Chart Course: drag the ship along the dotted route through every
## checkpoint. Each checkpoint pings with a rising pitch; the ship can only
## advance along the route (it is magnetically held to the path).

var points: Array = []
var progress := 0.0      # distance along route
var total := 0.0
var dragging := false
var reached := 0
var ship_bounce := 0.0


func mg_ready() -> void:
	title_text = "Chart Course"
	var n := 5
	for k in n:
		points.append(Vector2(50 + k * 120, randf_range(70, 320)))
	for k in n - 1:
		total += points[k].distance_to(points[k + 1])


func _pos_at(d: float) -> Vector2:
	var acc := 0.0
	for k in points.size() - 1:
		var seg: float = points[k].distance_to(points[k + 1])
		if d <= acc + seg:
			return points[k].lerp(points[k + 1], (d - acc) / seg)
		acc += seg
	return points[-1]


func _dist_of_point(k: int) -> float:
	var acc := 0.0
	for j in k:
		acc += points[j].distance_to(points[j + 1])
	return acc


func _project(p: Vector2) -> float:
	# best distance along the route near the current progress
	var best := progress
	var best_d := INF
	var acc := 0.0
	for k in points.size() - 1:
		var a: Vector2 = points[k]
		var b: Vector2 = points[k + 1]
		var seg := a.distance_to(b)
		var t := clampf((p - a).dot(b - a) / (seg * seg), 0.0, 1.0)
		var q := a.lerp(b, t)
		var d := q.distance_to(p)
		var along := acc + t * seg
		if d < best_d and along <= progress + 90.0 and along >= progress - 40.0:
			best_d = d
			best = along
		acc += seg
	return best


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and pos.distance_to(_pos_at(progress)) < 50:
			dragging = true
			Sfx.play("tick", 1.4)
		elif not event.pressed:
			dragging = false
	if event is InputEventMouseMotion and dragging:
		var np := _project(pos)
		if _pos_at(np).distance_to(pos) > 90:
			dragging = false
			fail(true)
			return
		progress = maxf(progress, np)
		while reached < points.size() - 1 and progress >= _dist_of_point(reached + 1) - 4.0:
			reached += 1
			ship_bounce = 1.0
			Sfx.play_step(reached * 2, "ping")
			Juice.vibrate(20)
			burst(points[reached], Color("4dd2ff"), 14, 180, 0, 4, 0.5)
		if reached >= points.size() - 1:
			dragging = false
			complete()


func mg_process(delta: float) -> void:
	ship_bounce = move_toward(ship_bounce, 0.0, delta * 3.0)


func mg_draw(ci: Control) -> void:
	var sz := CONTENT_RECT.size
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color("0b1630"))
	for k in 40:
		var sp := Vector2(fmod(k * 137.0, sz.x), fmod(k * 71.0, sz.y))
		ci.draw_circle(sp, 1.5, Color(1, 1, 1, 0.3 + 0.3 * sin(_lights_t * 2 + k)))
	for k in points.size() - 1:
		ci.draw_dashed_line(points[k], points[k + 1], Color(1, 1, 1, 0.35), 4, 12)
	# travelled part
	var trail := PackedVector2Array()
	var steps := 40
	for k in steps + 1:
		trail.append(_pos_at(progress * k / steps))
	if trail.size() > 1:
		ci.draw_polyline(trail, Color("4dd2ff"), 5, true)
	for k in points.size():
		var p: Vector2 = points[k]
		var on := k <= reached
		ci.draw_circle(p, 18, Color(0, 0, 0, 0.4))
		ci.draw_circle(p, 13, Color("4dd2ff") if on else Color("3a4566"))
		if on:
			ci.draw_circle(p, 24, Color(0.3, 0.8, 1, 0.2))
	# ship
	var sp2 := _pos_at(progress)
	var nxt := _pos_at(minf(progress + 10.0, total))
	var ang := (nxt - sp2).angle() if nxt != sp2 else 0.0
	var s := 1.0 + ship_bounce * 0.35
	var pts := PackedVector2Array([Vector2(26, 0), Vector2(-16, -16), Vector2(-8, 0), Vector2(-16, 16)])
	var tp := PackedVector2Array()
	for q in pts:
		tp.append(sp2 + (q * s).rotated(ang))
	ci.draw_colored_polygon(tp, Color("e8eef9"))
	ci.draw_circle(sp2 + Vector2(4, 0).rotated(ang), 5 * s, Color("4dd2ff"))
	ci.draw_circle(sp2 + Vector2(-14, 0).rotated(ang), 5 + sin(_lights_t * 30) * 2, Color("ff9a3d"))
	if progress < 1.0:
		text(ci, Vector2(sz.x * 0.5, sz.y - 14), "Drag the ship along the route", 18, Color(1, 1, 1, 0.6))
