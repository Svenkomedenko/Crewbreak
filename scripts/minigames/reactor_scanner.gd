extends Minigame
## Reactor meltdown (sabotage): hold your hand on the scanner. Two people
## must hold the two scanners at the same time to stop the meltdown.

var holding := false
var pulse := 0.0
var idx := 0


func mg_ready() -> void:
	title_text = "Reactor Meltdown"
	idx = int(params.get("index", 0))


func _pad() -> Rect2:
	return Rect2(190, 70, 200, 240)


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _pad().has_point(pos):
			holding = true
			Sfx.play("beep_ok", 0.8)
			Juice.vibrate(20)
		elif not event.pressed:
			holding = false
	if game:
		game.sabotage.human_holding[idx] = holding


func mg_process(delta: float) -> void:
	pulse += delta
	if game:
		game.sabotage.human_holding[idx] = holding
		if not game.sabotage.active.has("reactor"):
			complete()


func _partner_holding() -> bool:
	if not game:
		return false
	var other := 1 - idx
	return game.sabotage.human_holding[other] or game.sabotage._bot_holding("reactor", other)


func mg_draw(ci: Control) -> void:
	var sz := CONTENT_RECT.size
	var alarm := 0.5 + 0.5 * sin(pulse * 8.0)
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.12 + 0.12 * alarm, 0.05, 0.06))
	var r := _pad()
	ci.draw_style_box(_box(Color("0b0f19"), 18), r.grow(8))
	ci.draw_style_box(_box(Color("1f4a3a") if holding else Color("2c3550"), 16), r)
	# hand outline
	var c := r.get_center() + Vector2(0, 20)
	var hc := Color("57e07a") if holding else Color(1, 1, 1, 0.35)
	ci.draw_colored_polygon(CrewArt.ellipse(c, Vector2(46, 56)), Color(hc, 0.25))
	for k in 4:
		var fx := c.x - 33 + k * 22
		ci.draw_line(Vector2(fx, c.y - 40), Vector2(fx, c.y - 100 + absf(k - 1.5) * 12), hc, 16, true)
	ci.draw_line(c + Vector2(42, 0), c + Vector2(72, -36), hc, 16, true)
	if holding:
		var y := r.position.y + fmod(pulse * 180.0, r.size.y)
		ci.draw_rect(Rect2(r.position.x, y - 3, r.size.x, 6), Color(0.4, 1, 0.6, 0.8))
	var left := game.sabotage.critical_time_left() if game else 30.0
	text(ci, Vector2(sz.x * 0.5, 40), "MELTDOWN IN %ds" % int(ceil(left)), 26, Color(1, 0.4 + 0.4 * alarm, 0.4))
	text(ci, Vector2(sz.x * 0.5, 350), "HOLD TO STABILIZE" if not holding else "Holding...", 20, Color.WHITE)
	glow_light(ci, Vector2(70, 190), Color("57e07a"), holding, 16)
	text(ci, Vector2(70, 240), "YOU", 16, Color.WHITE)
	glow_light(ci, Vector2(510, 190), Color("57e07a"), _partner_holding(), 16)
	text(ci, Vector2(510, 240), "OTHER", 16, Color.WHITE)
