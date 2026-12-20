class_name Minimap
extends Control
## Minimap overlay (M). In sabotage mode (impostors, F) it shows sabotage
## buttons and every room can be clicked/tapped to lock its doors.

var game: Match
var sabotage_mode := false
var _map_rect := Rect2()
var _scale := 1.0
var _buttons: VBoxContainer
var _title: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_title = UIKit.label("MAP", 30, Color.WHITE, 8)
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.position.y = 16
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title)
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 10)
	_buttons.position = Vector2(20, 90)
	add_child(_buttons)
	var close_btn := UIKit.button("CLOSE", UIKit.NAVY_LIGHT, 18, Vector2(120, 46))
	close_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close_btn.position = Vector2(-140, 16)
	close_btn.pressed.connect(close)
	add_child(close_btn)


func open(sab: bool) -> void:
	sabotage_mode = sab
	visible = true
	_title.text = "SABOTAGE MAP - tap a room to lock its doors" if sab else "MAP"
	for c in _buttons.get_children():
		c.queue_free()
	if sab:
		for kind in ["lights", "reactor", "o2"]:
			var label: String = {"lights": "LIGHTS", "reactor": "REACTOR", "o2": "OXYGEN"}[kind]
			var b := UIKit.button(label, Color("7a2bb8"), 20, Vector2(170, 54))
			b.pressed.connect(_sabotage.bind(kind))
			_buttons.add_child(b)
	modulate.a = 0.0
	scale = Vector2(0.96, 0.96)
	var t := create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.15)
	t.parallel().tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("open", 1.2)


func close() -> void:
	visible = false
	Sfx.play("close", 1.2)


func _sabotage(kind: String) -> void:
	if game.sabotage.trigger(kind, game.player):
		Sfx.play("clunk")
		Juice.shake(4.0, 0.2)
		close()
	else:
		Sfx.play("error")
		game.hud.toast("Sabotage is not ready." if game.sabotage.cooldown > 0.0 else "Another sabotage is active.")


var _redraw_t := 0.0


func _process(delta: float) -> void:
	# Redraw at ~12 fps: enough for the pulsing markers, cheap on phones.
	_redraw_t -= delta
	if visible and _redraw_t <= 0.0:
		_redraw_t = 0.08
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var press := false
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press = true
		pos = event.position
	if not press:
		return
	if not _map_rect.has_point(pos):
		if not sabotage_mode:
			close()
		return
	if sabotage_mode:
		var world := (pos - _map_rect.position) / _scale
		var room := game.map.room_at(world)
		if room >= 0:
			if game.sabotage.trigger("doors", game.player, room):
				Sfx.play("door")
				game.hud.toast("Doors locked: " + String(game.map.rooms[room]["name"]))
			else:
				Sfx.play("error")
		else:
			Sfx.play("error", 1.3)


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("map")):
		get_viewport().set_input_as_handled()
		close()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.08, 0.86))
	var map := game.map
	var ws := map.world_size()
	var avail := size - Vector2(260 if sabotage_mode else 120, 160)
	_scale = minf(avail.x / ws.x, avail.y / ws.y)
	var msize := ws * _scale
	_map_rect = Rect2(Vector2((size.x - msize.x) * 0.5 + (90 if sabotage_mode else 0), 90 + (avail.y - msize.y) * 0.5), msize)
	var o := _map_rect.position
	var s := _scale * WorldMap.CELL
	var pal := map.palette
	draw_style_box(UIKit.panel_style(Color(0.06, 0.09, 0.2, 0.9), 14), _map_rect.grow(14))
	for y in map.h:
		for x in map.w:
			var c := map.get_cell(x, y)
			if c == WorldMap.WALL:
				continue
			var col: Color = pal["hall"] if map.room_of[y * map.w + x] < 0 else pal["floor"]
			if c == WorldMap.DOOR:
				col = Color(0.9, 0.3, 0.2)
			draw_rect(Rect2(o + Vector2(x, y) * s, Vector2(s + 0.5, s + 0.5)), col)
	var font := UIKit.bold_font()
	var t := Time.get_ticks_msec() / 1000.0
	for idx in map.rooms.size():
		var r: Dictionary = map.rooms[idx]
		var rect: Rect2i = r["rect"]
		var rr := Rect2(o + Vector2(rect.position) * s, Vector2(rect.size) * s)
		if sabotage_mode and rr.has_point(get_local_mouse_position()):
			draw_rect(rr, Color(1, 0.3, 0.3, 0.25))
		if idx in map.locked_rooms:
			draw_rect(rr, Color(1, 0.2, 0.2, 0.5), false, 3.0)
		var fs := 14
		var tw := font.get_string_size(r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(font, rr.get_center() + Vector2(-tw * 0.5, 5), r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
		draw_string(font, rr.get_center() + Vector2(-tw * 0.5, 5), r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	# Player tasks
	for task in game.player.tasks:
		var st := TaskSystem.current_station(task)
		if st >= 0:
			var p: Vector2 = o + map.stations[st]["pos"] * _scale
			draw_circle(p, 6, Color(1, 0.85, 0.2) if not task["fake"] else Color(1, 0.5, 0.5))
	# Sabotage points
	for kind in ["lights", "reactor", "o2"]:
		if game.sabotage.active.has(kind):
			for idx in game.sabotage.fix_count(kind):
				var p: Vector2 = o + game.sabotage.fix_point(kind, idx) * _scale
				draw_circle(p, 8 + 3 * sin(t * 8.0), Color(1, 0.15, 0.15))
	if sabotage_mode:
		for v in map.vents.values():
			draw_circle(o + v["pos"] * _scale, 4, Color(0.7, 0.75, 0.8))
	# Player
	var pp := o + game.player.position * _scale
	draw_circle(pp, 10 + 2 * sin(t * 6.0), Color(1, 1, 1, 0.4))
	draw_circle(pp, 7, game.player.color())
	draw_arc(pp, 7, 0, TAU, 16, Color.WHITE, 2.0)
