class_name MapPreview
extends Control
## Mini map preview drawn automatically from the real map data.

var map_index := 0
var _map: WorldMap


func _ready() -> void:
	_map = WorldMap.new()
	_map.build(MapData.get_map(map_index))


func _draw() -> void:
	if _map == null:
		return
	var pal := _map.palette
	draw_rect(Rect2(Vector2.ZERO, size), pal["space"])
	var s := minf(size.x / _map.w, size.y / _map.h)
	var off := (size - Vector2(_map.w, _map.h) * s) * 0.5
	for y in _map.h:
		for x in _map.w:
			if _map.get_cell(x, y) != WorldMap.WALL:
				var col: Color = pal["floor"] if _map.room_of[y * _map.w + x] >= 0 else pal["hall"]
				draw_rect(Rect2(off + Vector2(x, y) * s, Vector2(s + 0.3, s + 0.3)), col)
	var bp := off + _map.button_pos / WorldMap.CELL * s
	draw_circle(bp, maxf(2.0, s * 0.9), Color(0.95, 0.2, 0.2))
	for v in _map.vents.values():
		draw_circle(off + v["pos"] / WorldMap.CELL * s, maxf(1.5, s * 0.5), Color(0.6, 0.65, 0.7))
