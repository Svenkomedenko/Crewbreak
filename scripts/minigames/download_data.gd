extends Minigame
## Download / Upload Data (long task, two rooms). Step 0 downloads in one
## room, step 1 uploads in another. Files fly between the folders, the
## percentage counts up and a big "Complete!" stamp slams down at the end.

const DURATION := 7.0

var upload := false
var state := "idle"    # idle, running, stamped
var t := 0.0
var files: Array = []  # {x, life}
var spawn_t := 0.0
var stamp := 0.0
var last_pct := -1


func mg_ready() -> void:
	upload = int(params.get("step", 0)) >= 1
	title_text = "Upload Data" if upload else "Download Data"


func _button_rect() -> Rect2:
	return Rect2(190, 300, 200, 60)


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if state == "idle" and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _button_rect().has_point(pos):
			state = "running"
			Sfx.play("clunk", 1.3)
			Sfx.play("beep_ok")


func mg_process(delta: float) -> void:
	if state == "running":
		t += delta
		spawn_t -= delta
		if spawn_t <= 0.0:
			spawn_t = 0.28
			files.append({"x": 0.0, "wob": randf() * TAU})
		var pct := int(clampf(t / DURATION, 0.0, 1.0) * 100.0)
		if pct / 10 != last_pct / 10:
			Sfx.play_step(pct / 10, "blip")
		last_pct = pct
		if t >= DURATION:
			state = "stamped"
			files.clear()
			var tw := create_tween()
			stamp = 2.5
			tw.tween_property(self, "stamp", 1.0, 0.18).set_ease(Tween.EASE_IN)
			tw.tween_callback(func():
				Sfx.play("stamp")
				impact(7)
				burst(Vector2(290, 160), Color("57e07a"), 24, 260, 300, 5))
			tw.tween_interval(0.45)
			tw.tween_callback(complete)
	for k in range(files.size() - 1, -1, -1):
		files[k]["x"] += delta * 1.1
		if files[k]["x"] >= 1.0:
			files.remove_at(k)
			Sfx.play("tick", 1.8, 0.1, -14.0)


func _folder(ci: CanvasItem, p: Vector2, label: String, col: Color) -> void:
	ci.draw_style_box(_box(col.darkened(0.25), 6), Rect2(p + Vector2(-60, -48), Vector2(50, 20)))
	ci.draw_style_box(_box(col, 8), Rect2(p + Vector2(-60, -36), Vector2(120, 84)))
	ci.draw_style_box(_box(col.lightened(0.15), 8), Rect2(p + Vector2(-60, -18), Vector2(120, 66)))
	text(ci, p + Vector2(0, 76), label, 18, Color("cfe3ff"))


func mg_draw(ci: Control) -> void:
	var sz := CONTENT_RECT.size
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color("1b2a3a"))
	var a := Vector2(110, 120)
	var b := Vector2(470, 120)
	var from := b if upload else a
	var to := a if upload else b
	_folder(ci, a, "Station", Color("ffc94a"))
	_folder(ci, b, "HQ" if upload else "Tablet", Color("4dd2ff"))
	for f in files:
		var x: float = f["x"]
		var p := from.lerp(to, x) + Vector2(0, -sin(x * PI) * 70 + sin(f["wob"] + x * 8) * 4)
		ci.draw_rect(Rect2(p + Vector2(-12, -16), Vector2(24, 32)), Color("e8eef9"))
		ci.draw_rect(Rect2(p + Vector2(-7, -8), Vector2(14, 3)), Color("8996b5"))
		ci.draw_rect(Rect2(p + Vector2(-7, -1), Vector2(14, 3)), Color("8996b5"))
	# progress bar
	var pr := clampf(t / DURATION, 0.0, 1.0)
	var bar := Rect2(60, 230, 460, 36)
	ci.draw_style_box(_box(Color("0b0f19"), 10), bar.grow(4))
	if pr > 0.0:
		ci.draw_style_box(_box(Color("57e07a"), 10), Rect2(bar.position, Vector2(maxf(20.0, bar.size.x * pr), bar.size.y)))
		ci.draw_rect(Rect2(bar.position + Vector2(8, 5), Vector2(maxf(4.0, bar.size.x * pr - 16), 6)), Color(1, 1, 1, 0.3))
	text(ci, bar.get_center() + Vector2(0, 8), "%d%%" % int(pr * 100), 22, Color.WHITE)
	if state == "running":
		var left := maxf(0.0, DURATION - t)
		text(ci, Vector2(290, 215), "Estimated time: %ds" % int(ceil(left)), 16, Color(1, 1, 1, 0.6))
	if state == "idle":
		var br := _button_rect()
		var pulse := 1.0 + sin(_lights_t * 5.0) * 0.03
		var r2 := Rect2(br.get_center() - br.size * 0.5 * pulse, br.size * pulse)
		ci.draw_style_box(_box(Color("0b0f19"), 14), r2.grow(4))
		ci.draw_style_box(_box(Color("2f9e57"), 14), r2)
		text(ci, br.get_center() + Vector2(0, 9), "UPLOAD" if upload else "DOWNLOAD", 24, Color.WHITE)
	if state == "stamped" and stamp > 0.0:
		ci.draw_set_transform(Vector2(290, 160), -0.18, Vector2(stamp, stamp))
		ci.draw_style_box(_box(Color(0.15, 0.75, 0.35, 0.9), 12), Rect2(-150, -44, 300, 88))
		ci.draw_style_box(_box(Color(0.1, 0.45, 0.2, 1.0), 10), Rect2(-142, -36, 284, 72))
		text(ci, Vector2(0, 16), "COMPLETE!", 44, Color.WHITE)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
