class_name WorldMap
extends RefCounted
## Runtime representation of a map built from MapData:
## a walkable cell grid (collisions + line of sight), an AStarGrid2D for bot
## pathfinding, room lookup, door cells (Lock Doors sabotage) and the world
## positions of stations, vents, the emergency button and sabotage fix points.

const CELL := 40.0
const WALL := 0
const FLOOR := 1
const DOOR := 2

var def: Dictionary
var w := 0
var h := 0
var grid := PackedByteArray()
var room_of := PackedInt32Array()
var rooms: Array = []          # [{id, name, rect: Rect2i, center: Vector2, doors: Array[Vector2i]}]
var room_index: Dictionary = {} # id -> index
var stations: Array = []        # [{type, room, pos}]
var vents: Dictionary = {}      # id -> {id, pos, room, links}
var button_pos := Vector2.ZERO
var reactor_points: Array = []  # [Vector2, Vector2]
var o2_points: Array = []
var lights_point := Vector2.ZERO
var spawn_center := Vector2.ZERO
var palette: Dictionary = {}
var astar := AStarGrid2D.new()
var locked_rooms: Dictionary = {} # room index -> true


func build(map_def: Dictionary) -> void:
	def = map_def
	w = int(def["size"][0])
	h = int(def["size"][1])
	grid.resize(w * h)
	grid.fill(WALL)
	room_of.resize(w * h)
	room_of.fill(-1)
	for k in def["palette"].keys():
		palette[k] = Color(String(def["palette"][k]))
	# Rooms
	for r in def["rooms"]:
		var rect := Rect2i(int(r[2][0]), int(r[2][1]), int(r[2][2]), int(r[2][3]))
		var idx := rooms.size()
		rooms.append({"id": r[0], "name": r[1], "rect": rect, "raw": r[2],
			"center": cell_center(rect.position + rect.size / 2), "doors": []})
		room_index[r[0]] = idx
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				_put(x, y, FLOOR)
				room_of[y * w + x] = idx
	# Halls (3 cells wide polylines)
	for line in def["halls"]:
		for k in range(line.size() - 1):
			var a := Vector2i(int(line[k][0]), int(line[k][1]))
			var b := Vector2i(int(line[k + 1][0]), int(line[k + 1][1]))
			var x0 := mini(a.x, b.x) - 1
			var x1 := maxi(a.x, b.x) + 1
			var y0 := mini(a.y, b.y) - 1
			var y1 := maxi(a.y, b.y) + 1
			for y in range(y0, y1 + 1):
				for x in range(x0, x1 + 1):
					_put(x, y, FLOOR)
	# Door cells: floor cells in the ring just outside each room that belong to a hall.
	for idx in rooms.size():
		var rect: Rect2i = rooms[idx]["rect"]
		var doors: Array = []
		for y in range(rect.position.y - 1, rect.end.y + 1):
			for x in range(rect.position.x - 1, rect.end.x + 1):
				if rect.has_point(Vector2i(x, y)):
					continue
				if get_cell(x, y) == FLOOR and room_of[y * w + x] == -1:
					doors.append(Vector2i(x, y))
		rooms[idx]["doors"] = doors
	# Points of interest
	for s in def["stations"]:
		stations.append({"type": s[0], "room": s[1], "pos": poi(s[1], s[2]), "index": stations.size()})
	button_pos = poi(def["button"][0], def["button"][1])
	var sab: Dictionary = def["sabotage"]
	for p in sab["reactor"]:
		reactor_points.append(poi(p[0], p[1]))
	for p in sab["o2"]:
		o2_points.append(poi(p[0], p[1]))
	lights_point = poi(sab["lights"][0], sab["lights"][1])
	for vid in def["vents"].keys():
		var v: Array = def["vents"][vid]
		vents[vid] = {"id": vid, "pos": poi(v[0], v[1]), "room": v[0], "links": []}
	for group in def["vent_groups"]:
		for a in group:
			for b in group:
				if a != b:
					vents[a]["links"].append(b)
	spawn_center = rooms[room_index[def["spawn_room"]]]["center"]
	_build_astar()


func _build_astar() -> void:
	astar.region = Rect2i(0, 0, w, h)
	astar.cell_size = Vector2(CELL, CELL)
	astar.offset = Vector2(CELL * 0.5, CELL * 0.5)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for y in h:
		for x in w:
			var c := Vector2i(x, y)
			if get_cell(x, y) != FLOOR:
				astar.set_point_solid(c, true)
			elif _near_wall(x, y):
				# Keep bots away from walls so they don't scrape corners.
				astar.set_point_weight_scale(c, 3.0)


func _near_wall(x: int, y: int) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if get_cell(x + dx, y + dy) == WALL:
				return true
	return false


func _put(x: int, y: int, v: int) -> void:
	if x >= 0 and y >= 0 and x < w and y < h:
		grid[y * w + x] = v


func get_cell(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= w or y >= h:
		return WALL
	return grid[y * w + x]


func cell_center(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * CELL, (c.y + 0.5) * CELL)


func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))


func poi(room_id: String, anchor: Variant) -> Vector2:
	var r: Dictionary = rooms[room_index[room_id]]
	return cell_center(MapData.anchor_cell(r["raw"], anchor))


func world_size() -> Vector2:
	return Vector2(w * CELL, h * CELL)


func is_walkable(p: Vector2) -> bool:
	var c := cell_of(p)
	return get_cell(c.x, c.y) == FLOOR


## Collision test for an actor's feet box.
func box_free(p: Vector2, half: Vector2) -> bool:
	return is_walkable(p + Vector2(-half.x, -half.y)) and is_walkable(p + Vector2(half.x, -half.y)) \
		and is_walkable(p + Vector2(-half.x, half.y)) and is_walkable(p + Vector2(half.x, half.y))


## Moves with wall sliding (axis-separated). Returns the new position.
func move_and_slide(p: Vector2, motion: Vector2, half: Vector2) -> Vector2:
	var out := p
	if motion.x != 0.0:
		var nx := out + Vector2(motion.x, 0)
		if box_free(nx, half):
			out = nx
	if motion.y != 0.0:
		var ny := out + Vector2(0, motion.y)
		if box_free(ny, half):
			out = ny
	return out


## Distance along `dir` (normalized) until a wall, capped at max_dist (grid DDA).
func raycast(from: Vector2, dir: Vector2, max_dist: float) -> float:
	var cx := int(floor(from.x / CELL))
	var cy := int(floor(from.y / CELL))
	if get_cell(cx, cy) != FLOOR:
		return 0.0
	var step_x := 1 if dir.x > 0.0 else -1
	var step_y := 1 if dir.y > 0.0 else -1
	var t_max_x := INF
	var t_max_y := INF
	var t_dx := INF
	var t_dy := INF
	if absf(dir.x) > 0.00001:
		var bx := (cx + (1 if step_x > 0 else 0)) * CELL
		t_max_x = (bx - from.x) / dir.x
		t_dx = CELL / absf(dir.x)
	if absf(dir.y) > 0.00001:
		var by := (cy + (1 if step_y > 0 else 0)) * CELL
		t_max_y = (by - from.y) / dir.y
		t_dy = CELL / absf(dir.y)
	var t := 0.0
	for _i in 200:
		if t_max_x < t_max_y:
			t = t_max_x
			t_max_x += t_dx
			cx += step_x
		else:
			t = t_max_y
			t_max_y += t_dy
			cy += step_y
		if t >= max_dist:
			return max_dist
		if get_cell(cx, cy) != FLOOR:
			return t
	return max_dist


func line_of_sight(a: Vector2, b: Vector2) -> bool:
	var d := b - a
	var dist := d.length()
	if dist < 1.0:
		return true
	return raycast(a, d / dist, dist) >= dist - 1.0


func nearest_walkable_cell(c: Vector2i) -> Vector2i:
	if get_cell(c.x, c.y) == FLOOR:
		return c
	for r in range(1, 8):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				if get_cell(c.x + dx, c.y + dy) == FLOOR:
					return Vector2i(c.x + dx, c.y + dy)
	return c


func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := nearest_walkable_cell(cell_of(from))
	var b := nearest_walkable_cell(cell_of(to))
	if get_cell(a.x, a.y) != FLOOR or get_cell(b.x, b.y) != FLOOR:
		return PackedVector2Array()
	var path := astar.get_point_path(a, b, true)
	if path.size() > 0:
		path[path.size() - 1] = to if is_walkable(to) else path[path.size() - 1]
	return path


func room_at(p: Vector2) -> int:
	var c := cell_of(p)
	if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
		return -1
	return room_of[c.y * w + c.x]


func nearest_room(p: Vector2) -> int:
	var best := 0
	var bd := INF
	for idx in rooms.size():
		var d: float = p.distance_squared_to(rooms[idx]["center"])
		if d < bd:
			bd = d
			best = idx
	return best


## Human readable location, used in memory logs and dialogue.
func place_name(p: Vector2) -> String:
	var r := room_at(p)
	if r >= 0:
		return rooms[r]["name"]
	return "the hallway near " + String(rooms[nearest_room(p)]["name"])


## Short location (room name only, nearest room for halls).
func area_name(p: Vector2) -> String:
	var r := room_at(p)
	if r < 0:
		r = nearest_room(p)
	return rooms[r]["name"]


func random_point_in_room(idx: int, rng: RandomNumberGenerator) -> Vector2:
	var rect: Rect2i = rooms[idx]["rect"]
	for _k in 20:
		var c := Vector2i(rng.randi_range(rect.position.x + 1, rect.end.x - 2), rng.randi_range(rect.position.y + 1, rect.end.y - 2))
		if get_cell(c.x, c.y) == FLOOR:
			return cell_center(c)
	return rooms[idx]["center"]


func lock_room(idx: int, locked: bool) -> void:
	for c in rooms[idx]["doors"]:
		var cell: Vector2i = c
		_put(cell.x, cell.y, DOOR if locked else FLOOR)
		astar.set_point_solid(cell, locked)
	if locked:
		locked_rooms[idx] = true
	else:
		locked_rooms.erase(idx)


## Validation helper (used by tools/validate_maps.gd): every POI must be walkable
## and every room reachable from the spawn.
func validate() -> Array:
	var errors: Array = []
	var pois: Array = [button_pos, lights_point] + reactor_points + o2_points
	for s in stations:
		pois.append(s["pos"])
	for v in vents.values():
		pois.append(v["pos"])
	for p in pois:
		if not is_walkable(p):
			errors.append("Point not walkable: %s (%s)" % [p, place_name(p)])
	for r in rooms:
		var path := find_path(spawn_center, r["center"])
		if path.size() == 0:
			errors.append("Room unreachable: " + String(r["name"]))
	return errors
