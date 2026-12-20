class_name MapView
extends Node2D
## Draws a WorldMap procedurally: space backdrop, floors, walls with depth,
## room labels, task consoles, vents, the emergency button and sabotage panels.
## The map is split into chunks so the renderer can cull off-screen parts.

const CHUNK := 12

var map: WorldMap
var map_index := 0


class Chunk extends Node2D:
	var view: MapView
	var rect: Rect2i

	func _draw() -> void:
		view.draw_chunk(self, rect)


func setup(p_map: WorldMap, p_index: int) -> void:
	map = p_map
	map_index = p_index
	z_index = -10
	var backdrop := Backdrop.new()
	backdrop.view = self
	add_child(backdrop)
	for cy in range(0, map.h, CHUNK):
		for cx in range(0, map.w, CHUNK):
			var c := Chunk.new()
			c.view = self
			c.rect = Rect2i(cx, cy, mini(CHUNK, map.w - cx), mini(CHUNK, map.h - cy))
			add_child(c)
	var props := Props.new()
	props.view = self
	add_child(props)


class Backdrop extends Node2D:
	var view: MapView

	func _draw() -> void:
		view.draw_backdrop(self)


class Props extends Node2D:
	var view: MapView

	func _draw() -> void:
		view.draw_props(self)


func draw_backdrop(ci: CanvasItem) -> void:
	var pal := map.palette
	var ws := map.world_size()
	var pad := 1400.0
	ci.draw_rect(Rect2(-pad, -pad, ws.x + pad * 2, ws.y + pad * 2), pal["space"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234 + map_index
	if map_index == 2:
		# Ember Refinery: glowing lava pools and cracks between the columns.
		for k in 70:
			var p := Vector2(rng.randf_range(-400, ws.x + 400), rng.randf_range(-400, ws.y + 400))
			var r := rng.randf_range(30, 120)
			ci.draw_circle(p, r * 1.6, Color(1.0, 0.35, 0.05, 0.08))
			ci.draw_circle(p, r, Color(0.95, 0.3, 0.05, 0.35))
			ci.draw_circle(p, r * 0.55, Color(1.0, 0.65, 0.2, 0.5))
		for k in 300:
			var p := Vector2(rng.randf_range(-pad, ws.x + pad), rng.randf_range(-pad, ws.y + pad))
			ci.draw_circle(p, rng.randf_range(1, 3), Color(1, 0.6, 0.2, rng.randf_range(0.2, 0.7)))
	elif map_index == 1:
		# Frostline: snowy ground with drifts.
		for k in 120:
			var p := Vector2(rng.randf_range(-pad, ws.x + pad), rng.randf_range(-pad, ws.y + pad))
			ci.draw_circle(p, rng.randf_range(40, 140), Color(0.75, 0.88, 1.0, 0.06))
		for k in 600:
			var p := Vector2(rng.randf_range(-pad, ws.x + pad), rng.randf_range(-pad, ws.y + pad))
			ci.draw_circle(p, rng.randf_range(1, 2.5), Color(1, 1, 1, rng.randf_range(0.3, 0.8)))
	else:
		for k in 700:
			var p := Vector2(rng.randf_range(-pad, ws.x + pad), rng.randf_range(-pad, ws.y + pad))
			ci.draw_circle(p, rng.randf_range(0.8, 2.4), Color(1, 1, 1, rng.randf_range(0.2, 0.9)))
		ci.draw_circle(Vector2(-500, ws.y * 0.3), 380, Color(0.35, 0.25, 0.6, 0.6))
		ci.draw_circle(Vector2(-460, ws.y * 0.28), 330, Color(0.45, 0.32, 0.72, 0.6))


func draw_chunk(ci: CanvasItem, r: Rect2i) -> void:
	var pal := map.palette
	var C := WorldMap.CELL
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var cell := map.get_cell(x, y)
			var rect := Rect2(x * C, y * C, C, C)
			if cell != WorldMap.WALL:
				var in_room := map.room_of[y * map.w + x] >= 0
				var col: Color = pal["hall"]
				if in_room:
					col = pal["floor"] if ((x / 2 + y / 2) % 2 == 0) else pal["floor2"]
				ci.draw_rect(rect, col)
				ci.draw_rect(rect, Color(0, 0, 0, 0.06), false, 1.0)
				if not in_room and (x + y) % 4 == 0:
					ci.draw_rect(Rect2(rect.position + Vector2(14, 14), Vector2(12, 12)), Color(1, 1, 1, 0.04))
			else:
				if not _touches_floor(x, y):
					continue
				ci.draw_rect(rect, pal["wall"])
				# Front face for walls that have floor below them (depth illusion).
				if map.get_cell(x, y + 1) != WorldMap.WALL:
					ci.draw_rect(Rect2(rect.position + Vector2(0, C * 0.35), Vector2(C, C * 0.65)), pal["wall_top"])
					ci.draw_rect(Rect2(rect.position + Vector2(0, C * 0.35), Vector2(C, 3)), pal["trim"].darkened(0.2))
					ci.draw_rect(Rect2(rect.position + Vector2(0, C - 4), Vector2(C, 4)), Color(0, 0, 0, 0.35))
				elif map.get_cell(x, y - 1) != WorldMap.WALL:
					ci.draw_rect(Rect2(rect.position, Vector2(C, 4)), pal["trim"].darkened(0.4))
	# Room labels for rooms whose label point lies in this chunk.
	for room in map.rooms:
		var rr: Rect2i = room["rect"]
		var lc := Vector2i(rr.position.x + rr.size.x / 2, rr.position.y)
		if r.has_point(lc):
			var font := ThemeDB.fallback_font
			var text: String = String(room["name"]).to_upper()
			var fs := 22
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var pos := Vector2(rr.position.x * C + rr.size.x * C * 0.5 - tw * 0.5, rr.position.y * C + rr.size.y * C * 0.5 + 8)
			ci.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0, 0, 0.25))
			ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(pal["label"], 0.35))


func _touches_floor(x: int, y: int) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if map.get_cell(x + dx, y + dy) != WorldMap.WALL:
				return true
	return false


func draw_props(ci: CanvasItem) -> void:
	var pal := map.palette
	# Emergency table + button
	var bp := map.button_pos
	ci.draw_colored_polygon(CrewArt.ellipse(bp + Vector2(0, 8), Vector2(70, 40)), Color(0, 0, 0, 0.25))
	ci.draw_colored_polygon(CrewArt.ellipse(bp, Vector2(66, 38)), Color(0.75, 0.78, 0.85))
	ci.draw_colored_polygon(CrewArt.ellipse(bp - Vector2(0, 4), Vector2(62, 34)), Color(0.88, 0.9, 0.95))
	ci.draw_colored_polygon(CrewArt.ellipse(bp - Vector2(0, 6), Vector2(22, 14)), Color(0.4, 0.42, 0.5))
	ci.draw_colored_polygon(CrewArt.ellipse(bp - Vector2(0, 12), Vector2(16, 10)), Color(0.9, 0.12, 0.15))
	ci.draw_colored_polygon(CrewArt.ellipse(bp - Vector2(3, 15), Vector2(6, 3)), Color(1, 0.6, 0.6))
	# Vents
	for v in map.vents.values():
		var p: Vector2 = v["pos"]
		ci.draw_rect(Rect2(p - Vector2(22, 14), Vector2(44, 28)), Color(0.12, 0.13, 0.16))
		ci.draw_rect(Rect2(p - Vector2(22, 14), Vector2(44, 28)), Color(0.55, 0.58, 0.65), false, 3.0)
		for k in 4:
			ci.draw_line(p + Vector2(-16, -8 + k * 5.5), p + Vector2(16, -8 + k * 5.5), Color(0.45, 0.48, 0.55), 2.0)
	# Task consoles
	for s in map.stations:
		_draw_console(ci, s["pos"], String(s["type"]), pal)
	# Sabotage panels
	for p in map.reactor_points:
		_draw_panel(ci, p, Color(0.3, 0.8, 1.0), "hand")
	for p in map.o2_points:
		_draw_panel(ci, p, Color(0.4, 1.0, 0.5), "keys")
	_draw_panel(ci, map.lights_point, Color(1.0, 0.9, 0.3), "switch")


func _draw_console(ci: CanvasItem, p: Vector2, type: String, pal: Dictionary) -> void:
	var base := p + Vector2(0, -6)
	ci.draw_rect(Rect2(base + Vector2(-20, -4), Vector2(40, 26)), Color(0, 0, 0, 0.25))
	ci.draw_colored_polygon(CrewArt.rrect(Rect2(base + Vector2(-18, -24), Vector2(36, 34)), 6), Color(0.22, 0.25, 0.3))
	ci.draw_colored_polygon(CrewArt.rrect(Rect2(base + Vector2(-14, -20), Vector2(28, 18)), 4), Color(0.05, 0.2, 0.25))
	var glyph := Color(0.4, 1.0, 0.9)
	match type:
		"wires":
			for k in 3:
				ci.draw_line(base + Vector2(-10, -16 + k * 5), base + Vector2(10, -16 + ((k + 1) % 3) * 5), [Color.RED, Color.YELLOW, Color.DODGER_BLUE][k], 2.0)
		"swipe":
			ci.draw_rect(Rect2(base + Vector2(-9, -15), Vector2(18, 8)), Color(0.9, 0.9, 1.0))
		"fuel":
			ci.draw_rect(Rect2(base + Vector2(-5, -17), Vector2(10, 13)), Color(1, 0.75, 0.2))
		"garbage":
			ci.draw_rect(Rect2(base + Vector2(-8, -17), Vector2(16, 12)), Color(0.5, 0.7, 0.3))
		"asteroids":
			ci.draw_circle(base + Vector2(0, -11), 5, Color(0.7, 0.6, 0.5))
		"scan":
			ci.draw_colored_polygon(CrewArt.ellipse(p + Vector2(0, 4), Vector2(30, 10)), Color(0.2, 0.9, 0.5, 0.35))
			ci.draw_line(base + Vector2(-10, -11), base + Vector2(10, -11), glyph, 2.0)
		_:
			ci.draw_line(base + Vector2(-10, -11), base + Vector2(10, -11), glyph, 2.0)
			ci.draw_circle(base + Vector2(6, -15), 2.5, glyph)
	ci.draw_circle(base + Vector2(-12, 4), 2.5, Color(1.0, 0.85, 0.2))
	ci.draw_circle(base + Vector2(-5, 4), 2.5, Color(0.3, 1.0, 0.4))


func _draw_panel(ci: CanvasItem, p: Vector2, col: Color, kind: String) -> void:
	var base := p + Vector2(0, -8)
	ci.draw_colored_polygon(CrewArt.rrect(Rect2(base + Vector2(-16, -26), Vector2(32, 34)), 5), Color(0.18, 0.2, 0.24))
	ci.draw_colored_polygon(CrewArt.rrect(Rect2(base + Vector2(-12, -22), Vector2(24, 24)), 4), col.darkened(0.6))
	match kind:
		"hand":
			ci.draw_circle(base + Vector2(0, -10), 7, col)
		"keys":
			for k in 3:
				for j in 2:
					ci.draw_rect(Rect2(base + Vector2(-9 + k * 7, -19 + j * 9), Vector2(5, 6)), col)
		_:
			ci.draw_rect(Rect2(base + Vector2(-8, -18), Vector2(5, 14)), col)
			ci.draw_rect(Rect2(base + Vector2(3, -18), Vector2(5, 14)), col)
