class_name RoleReveal
extends Control
## Role reveal at the start of a match ("CREWMATE" / "IMPOSTOR").

signal finished

var game: Match
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UIKit.theme()
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var imp := game.player.is_impostor
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	add_child(box)
	var title := UIKit.title("IMPOSTOR" if imp else "CREWMATE", 96)
	title.add_theme_color_override("font_color", Color(1, 0.2, 0.25) if imp else Color(0.45, 0.85, 1.0))
	box.add_child(title)
	var n_imp := 0
	for a in game.actors:
		if a.is_impostor:
			n_imp += 1
	var sub_text := "Kill the crew without getting caught." if imp else "There %s %d Impostor%s on board." % ["is" if n_imp == 1 else "are", n_imp, "" if n_imp == 1 else "s"]
	var sub := UIKit.label(sub_text, 24, Color(0.85, 0.9, 1.0))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	var team: Array = []
	team.append(game.player)
	for a in game.actors:
		if a != game.player and (not imp or a.is_impostor):
			team.append(a)
	for k in team.size():
		var a: Actor = team[k]
		var icon := UIKit.crew_icon(a.color_idx, 120.0 if k == 0 else 80.0)
		row.add_child(icon)
		icon.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(0.3 + k * 0.06)
		tw.tween_property(icon, "modulate:a", 1.0, 0.3)
	title.pivot_offset = Vector2(640, 50)
	title.scale = Vector2(2.2, 2.2)
	title.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(title, "modulate:a", 1.0, 0.25)
	t.parallel().tween_property(title, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("reveal")
	Juice.shake(5.0, 0.3)
	await get_tree().create_timer(3.4).timeout
	var out := create_tween()
	out.tween_property(self, "modulate:a", 0.0, 0.5)
	await out.finished
	finished.emit()
	queue_free()
