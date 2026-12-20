class_name KillOverlay
extends Control
## Shown when the human is killed: the killer lunges at the victim.

var killer_color := 0
var victim_color := 0
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	await get_tree().create_timer(1.8).timeout
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.4)
	await t.finished
	queue_free()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var s := size
	var c := s * 0.5
	var band := minf(1.0, _t / 0.2) * 260.0
	draw_rect(Rect2(0, c.y - band * 0.5, s.x, band), Color(0.15, 0.0, 0.02, 0.92))
	var lunge := clampf((_t - 0.25) / 0.2, 0.0, 1.0)
	var kx := c.x - 220 + lunge * 120.0
	draw_set_transform(Vector2(kx, c.y + 90), 0.0, Vector2(2.2, 2.2))
	CrewArt.draw_crewmate(self, Game.color_of(killer_color), 1.0, 0.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_set_transform(Vector2(c.x + 160, c.y + 90), 0.0, Vector2(2.2, 2.2))
	if lunge < 1.0:
		CrewArt.draw_crewmate(self, Game.color_of(victim_color), -1.0, 0.0)
	else:
		CrewArt.draw_body(self, Game.color_of(victim_color), -1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if lunge >= 1.0:
		var k := clampf((_t - 0.45) / 0.15, 0.0, 1.0)
		draw_line(c + Vector2(40, -90), c + Vector2(40 + 200 * k, 40 * k - 90 + 120 * k), Color(1, 1, 1, 0.9), 8.0)
		var font := UIKit.bold_font()
		var text := "YOU WERE KILLED"
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		draw_string_outline(font, Vector2(c.x - tw * 0.5, c.y - 100), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 10, Color.BLACK)
		draw_string(font, Vector2(c.x - tw * 0.5, c.y - 100), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1, 0.3, 0.3))
