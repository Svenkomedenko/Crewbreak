extends Minigame
## Clean Asteroids (long task): click/tap asteroids drifting across the radar
## screen. Each hit fires a laser, shatters the rock into fragments with a pop,
## and bumps the score. Destroy 20 to finish.

const GOAL := 20

var rocks: Array = []      # {pos, vel, r, rot, spin, pts}
var frags: Array = []      # {pos, vel, life, r, col}
var shots: Array = []      # {to, life}
var score := 0
var spawn_t := 0.0
var cross := Vector2(290, 195)
var score_pop := 0.0


func mg_ready() -> void:
	title_text = "Clean Asteroids"
	for k in 4:
		_spawn(randf_range(40, 540))


func _spawn(x := -40.0) -> void:
	var r := randf_range(20, 34)
	var pts := PackedVector2Array()
	var n := 9
	for k in n:
		var a := TAU * k / n
		pts.append(Vector2(cos(a), sin(a)) * r * randf_range(0.75, 1.1))
	var from_left := randf() < 0.5
	var px := x if x >= 0.0 else (-40.0 if from_left else 620.0)
	rocks.append({
		"pos": Vector2(px, randf_range(40, 350)),
		"vel": Vector2(randf_range(60, 130) * (1 if from_left else -1), randf_range(-40, 40)),
		"r": r, "rot": randf() * TAU, "spin": randf_range(-2, 2), "pts": pts,
	})


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseMotion:
		cross = pos
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		cross = pos
		shots.append({"to": pos, "life": 0.12})
		Sfx.play("blip", 2.0, 0.1, -10.0)
		for k in range(rocks.size() - 1, -1, -1):
			var r: Dictionary = rocks[k]
			if pos.distance_to(r["pos"]) < r["r"] + 10:
				_destroy(k)
				return


func _destroy(k: int) -> void:
	var r: Dictionary = rocks[k]
	rocks.remove_at(k)
	score += 1
	score_pop = 1.0
	Sfx.play("pop", randf_range(0.9, 1.2))
	Sfx.play_step(score, "ping")
	Juice.vibrate(20)
	impact(2.5)
	for j in 10:
		var a := randf() * TAU
		frags.append({"pos": r["pos"], "vel": Vector2(cos(a), sin(a)) * randf_range(60, 240), "life": randf_range(0.4, 0.8), "r": randf_range(3, 8), "col": Color("b89a7a").lerp(Color("ffcf7a"), randf())})
	burst(r["pos"], Color("ffd27a"), 12, 200, 0, 4, 0.4)
	if score >= GOAL:
		complete()


func mg_process(delta: float) -> void:
	spawn_t -= delta
	if spawn_t <= 0.0 and rocks.size() < 7:
		spawn_t = randf_range(0.35, 0.8)
		_spawn()
	for k in range(rocks.size() - 1, -1, -1):
		var r: Dictionary = rocks[k]
		r["pos"] += r["vel"] * delta
		r["rot"] += r["spin"] * delta
		if r["pos"].x < -80 or r["pos"].x > 660 or r["pos"].y < -80 or r["pos"].y > 470:
			rocks.remove_at(k)
	for k in range(frags.size() - 1, -1, -1):
		var f: Dictionary = frags[k]
		f["pos"] += f["vel"] * delta
		f["vel"] *= 0.96
		f["life"] -= delta
		if f["life"] <= 0.0:
			frags.remove_at(k)
	for k in range(shots.size() - 1, -1, -1):
		shots[k]["life"] -= delta
		if shots[k]["life"] <= 0.0:
			shots.remove_at(k)
	score_pop = move_toward(score_pop, 0.0, delta * 3.0)


func mg_draw(ci: Control) -> void:
	var sz := CONTENT_RECT.size
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color("06140f"))
	# radar grid
	for k in 12:
		ci.draw_line(Vector2(k * 50, 0), Vector2(k * 50, sz.y), Color(0.2, 1, 0.5, 0.06), 1)
	for k in 8:
		ci.draw_line(Vector2(0, k * 50), Vector2(sz.x, k * 50), Color(0.2, 1, 0.5, 0.06), 1)
	var sweep := fmod(_lights_t * 1.2, TAU)
	ci.draw_line(sz * 0.5, sz * 0.5 + Vector2(cos(sweep), sin(sweep)) * 400, Color(0.2, 1, 0.5, 0.12), 3)
	for r in rocks:
		var pts := PackedVector2Array()
		for p in r["pts"]:
			pts.append(r["pos"] + (p as Vector2).rotated(r["rot"]))
		ci.draw_colored_polygon(pts, Color("7a6552"))
		var inner := PackedVector2Array()
		for p in r["pts"]:
			inner.append(r["pos"] + (p as Vector2).rotated(r["rot"]) * 0.72 + Vector2(-2, -2))
		ci.draw_colored_polygon(inner, Color("9c8268"))
		ci.draw_circle(r["pos"] + Vector2(r["r"] * 0.2, r["r"] * 0.1).rotated(r["rot"]), r["r"] * 0.18, Color("6a5546"))
	for f in frags:
		ci.draw_circle(f["pos"], f["r"] * clampf(f["life"] * 2.0, 0.0, 1.0), f["col"])
	for s in shots:
		var a: float = s["life"] / 0.12
		ci.draw_line(Vector2(sz.x * 0.5, sz.y + 10), s["to"], Color(0.4, 1, 0.6, a), 5)
		ci.draw_circle(s["to"], 14 * a, Color(0.6, 1, 0.7, a * 0.6))
	# crosshair
	ci.draw_arc(cross, 18, 0, TAU, 24, Color(0.4, 1, 0.6, 0.9), 2)
	ci.draw_line(cross + Vector2(-26, 0), cross + Vector2(-10, 0), Color(0.4, 1, 0.6), 2)
	ci.draw_line(cross + Vector2(26, 0), cross + Vector2(10, 0), Color(0.4, 1, 0.6), 2)
	ci.draw_line(cross + Vector2(0, -26), cross + Vector2(0, -10), Color(0.4, 1, 0.6), 2)
	ci.draw_line(cross + Vector2(0, 26), cross + Vector2(0, 10), Color(0.4, 1, 0.6), 2)
	text(ci, Vector2(sz.x - 90, 34), "Destroyed: %d" % score, int(20 + score_pop * 10), Color(0.6, 1, 0.7))
	text(ci, Vector2(90, 34), "Goal: %d" % GOAL, 18, Color(0.6, 1, 0.7, 0.7))
