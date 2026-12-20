class_name MeetingSplash
extends Control
## Dramatic "EMERGENCY MEETING" / "DEAD BODY REPORTED" splash.

signal finished

var kind := "report"
var caller_color := 0
var victim_color := -1
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Juice.vibrate(120)
	await get_tree().create_timer(2.3).timeout
	var out := create_tween()
	out.tween_property(self, "modulate:a", 0.0, 0.3)
	await out.finished
	finished.emit()
	queue_free()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var s := size
	var red := kind == "report"
	var k := clampf(_t / 0.35, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - k, 3.0)
	draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.6 * e))
	# burst rays
	var c := s * 0.5
	for i in 24:
		var a := TAU * i / 24.0 + _t * 0.4
		var a2 := a + TAU / 48.0
		var r := s.length() * e
		var col := Color(0.6, 0.05, 0.08, 0.55) if red else Color(0.95, 0.55, 0.1, 0.5)
		draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a), sin(a)) * r, c + Vector2(cos(a2), sin(a2)) * r]), col)
	var band_h := 170.0 * e
	draw_rect(Rect2(0, c.y - band_h * 0.5, s.x, band_h), Color(0.08, 0.02, 0.04, 0.9) if red else Color(0.12, 0.05, 0.0, 0.9))
	# characters
	var slide := (1.0 - e) * s.x * 0.5
	draw_set_transform(Vector2(c.x - 260 - slide, c.y + 70), -0.1, Vector2(2.0, 2.0))
	CrewArt.draw_crewmate(self, Game.color_of(caller_color), 1.0, 0.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if victim_color >= 0:
		draw_set_transform(Vector2(c.x + 260 + slide, c.y + 70), 0.0, Vector2(2.0, 2.0))
		CrewArt.draw_body(self, Game.color_of(victim_color), -1.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var text := "DEAD BODY REPORTED" if red else "EMERGENCY MEETING"
	var font := UIKit.bold_font()
	var fs := 64
	var wob := sin(_t * 30.0) * 4.0 * maxf(0.0, 1.0 - _t)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pos := Vector2(c.x - tw * 0.5 + wob, c.y + 22)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 14, Color(0, 0, 0, e))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.25, 0.25, e) if red else Color(1, 0.85, 0.3, e))
