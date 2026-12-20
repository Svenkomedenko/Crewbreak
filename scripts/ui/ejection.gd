class_name Ejection
extends Control
## Ejection animation: the voted player tumbles into space while the result is
## typed out. "X was / was not The Impostor." only when Confirm ejects is On.

signal finished

var game: Match
var ejected_id := -1
var reason := "skip"
var _t := 0.0
var _text := ""
var _sub := ""
var _shown := 0
var _stars: Array = []
var _type_t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for k in 160:
		_stars.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(0.3, 1.0)))
	var confirm := Settings.b("confirm_ejects")
	if ejected_id < 0:
		_text = "No one was ejected. (%s)" % ("Tie" if reason == "tie" else "Skipped")
	else:
		var a: Actor = game.actors[ejected_id]
		if confirm:
			_text = "%s was %sThe Impostor." % [a.pname, "" if a.is_impostor else "not "]
			var left := 0
			for x in game.actors:
				if x.alive and x.is_impostor:
					left += 1
			_sub = "%d Impostor%s remain%s." % [left, "" if left == 1 else "s", "s" if left == 1 else ""]
		else:
			_text = "%s was ejected." % a.pname
	Sfx.play("eject")
	await get_tree().create_timer(6.0).timeout
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.5)
	await t.finished
	finished.emit()
	queue_free()


func _process(delta: float) -> void:
	_t += delta
	if _t > 1.2 and _shown < _text.length():
		_type_t -= delta
		if _type_t <= 0.0:
			_type_t = 0.05
			_shown += 1
			Sfx.play("type", 1.0, 0.2, -4.0)
	queue_redraw()


func _draw() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.01, 0.01, 0.04))
	for st in _stars:
		var x := fmod(st.x - _t * 0.12 * st.z + 10.0, 1.0) * s.x
		draw_rect(Rect2(x, st.y * s.y, 3.0 * st.z * 4.0, 2.0 * st.z), Color(1, 1, 1, 0.8 * st.z))
	if ejected_id >= 0:
		var a: Actor = game.actors[ejected_id]
		var x := -100.0 + (_t / 5.0) * (s.x + 200.0)
		draw_set_transform(Vector2(x, s.y * 0.48 + sin(_t * 2.0) * 20.0), _t * 2.4, Vector2(1.8, 1.8))
		CrewArt.draw_crewmate(self, a.color(), 1.0, _t * 3.0, 1.0, false, 1.0, false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var font := UIKit.bold_font()
	var shown := _text.substr(0, _shown)
	var fs := 40
	var tw := font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pos := Vector2(s.x * 0.5 - tw * 0.5, s.y * 0.5 + 150)
	draw_string_outline(font, pos, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color.BLACK)
	draw_string(font, pos, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	if _shown >= _text.length() and _sub != "":
		var sw := font.get_string_size(_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		draw_string(font, Vector2(s.x * 0.5 - sw * 0.5, pos.y + 50), _sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.8, 0.85, 1.0))
