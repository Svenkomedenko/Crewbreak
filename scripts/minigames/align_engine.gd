extends Minigame
## Align Engine Output: drag the engine slider up/down until it matches the
## centre line. Near the target it magnetically snaps; releasing on target
## locks it with a heavy clunk and a glow.

const TRACK_X := 420.0
const TOP := 30.0
const BOTTOM := 360.0

var value := 0.0          # px offset of slider along track
var target := 195.0
var dragging := false
var locked := false
var lock_glow := 0.0
var last_tick := 0


func mg_ready() -> void:
	title_text = "Align Engine Output"
	value = TOP + 20.0 if randf() < 0.5 else BOTTOM - 20.0


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if locked:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and absf(pos.y - value) < 50 and absf(pos.x - TRACK_X) < 90:
			dragging = true
			Sfx.play("tick", 1.2)
		elif not event.pressed and dragging:
			dragging = false
			if absf(value - target) < 6.0:
				_lock()
	if event is InputEventMouseMotion and dragging:
		var v := clampf(pos.y, TOP, BOTTOM)
		if absf(v - target) < 18.0:
			v = lerpf(v, target, 0.7)   # magnetic snap
		value = v
		var tick := int(value / 18.0)
		if tick != last_tick:
			last_tick = tick
			Sfx.play("tick", 0.8 + (1.0 - absf(value - target) / 200.0) * 0.8, 0.0, -10.0)


func _lock() -> void:
	locked = true
	value = target
	lock_glow = 1.0
	Sfx.play("clunk", 0.8)
	impact(5)
	Juice.vibrate(50)
	burst(Vector2(TRACK_X, target), Color("57e07a"), 18, 220, 0, 5, 0.5)
	get_tree().create_timer(0.35).timeout.connect(complete)


func mg_process(delta: float) -> void:
	lock_glow = move_toward(lock_glow, 0.4 if locked else 0.0, delta)


func mg_draw(ci: Control) -> void:
	var sz := CONTENT_RECT.size
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color("141a2b"))
	# engine beam from the left whose angle follows the slider
	var origin := Vector2(60, sz.y * 0.5)
	var off := (value - target) / 165.0
	var end := Vector2(TRACK_X - 40, sz.y * 0.5 + off * 150)
	var near := 1.0 - clampf(absf(off) * 2.0, 0.0, 1.0)
	var beam_col := Color("ff6b3d").lerp(Color("57e07a"), near)
	for w in [26.0, 16.0, 7.0]:
		ci.draw_line(origin, end, Color(beam_col, 0.25 + (26.0 - w) / 40.0), w)
	ci.draw_circle(origin, 36, Color("39445c"))
	ci.draw_circle(origin, 26, Color("5d6b82"))
	ci.draw_circle(origin, 12 + sin(_lights_t * 20) * 2, beam_col)
	# centre line
	ci.draw_dashed_line(Vector2(origin.x, target), Vector2(sz.x - 20, target), Color(1, 1, 1, 0.35), 2, 10)
	# track
	ci.draw_style_box(_box(Color("0b0f19"), 12), Rect2(TRACK_X - 14, TOP - 14, 28, BOTTOM - TOP + 28))
	ci.draw_rect(Rect2(TRACK_X - 22, target - 4, 44, 8), Color("57e07a"))
	# slider handle
	if lock_glow > 0.0:
		ci.draw_circle(Vector2(TRACK_X, value), 70, Color(0.35, 0.9, 0.5, lock_glow * 0.4))
	var h := Rect2(TRACK_X - 60, value - 22, 120, 44)
	ci.draw_style_box(_box(Color("2b334a"), 10), h.grow(3))
	ci.draw_style_box(_box(Color("57e07a") if locked else Color("9aa6bb"), 10), h)
	for k in 3:
		ci.draw_line(Vector2(TRACK_X - 22 + k * 22, value - 12), Vector2(TRACK_X - 22 + k * 22, value + 12), Color(0, 0, 0, 0.3), 3)
	text(ci, Vector2(sz.x - 70, 40), "LOCKED" if locked else "%+d" % int(target - value), 22, Color("57e07a") if locked else Color("cfe3ff"))
