class_name CrewIcon
extends Control
## Small crewmate drawing that fits its Control rect.

var color_idx := 0
var dead := false
var facing := 1.0
var ghost := false


func _draw() -> void:
	var s := minf(size.x, size.y) / 70.0
	draw_set_transform(Vector2(size.x * 0.5, size.y * 0.5 + 34.0 * s), 0.0, Vector2(s, s))
	CrewArt.draw_crewmate(self, Game.color_of(color_idx), facing, 0.0, 0.45 if ghost else 1.0, ghost, 1.0, false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if dead:
		var c := Vector2(size.x * 0.5, size.y * 0.5)
		var r := minf(size.x, size.y) * 0.35
		draw_line(c - Vector2(r, r), c + Vector2(r, r), Color(0.9, 0.1, 0.1), 4.0)
		draw_line(c + Vector2(-r, r), c + Vector2(r, -r), Color(0.9, 0.1, 0.1), 4.0)
