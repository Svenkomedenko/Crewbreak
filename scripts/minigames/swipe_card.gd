extends Minigame
## Swipe Card: lift the card from the wallet, then swipe it through the
## reader at the right speed. A meter shows Too fast / Too slow / Accepted.

const SLOT_Y := 120.0
const START_X := 70.0
const END_X := 510.0

var state := "wallet"   # wallet, ready, swiping, result
var card_pos := Vector2(200, 300)
var card_target := Vector2(200, 300)
var card_rot := 0.0
var swipe_t := 0.0
var msg := "PLEASE INSERT CARD"
var light := Color("3a4152")
var meter := 0.0
var _grab := false
var _bounce := 0.0


func mg_ready() -> void:
	title_text = "Swipe Card"


func mg_input(event: InputEvent, pos: Vector2) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if state == "wallet" and Rect2(card_pos - Vector2(90, 55), Vector2(180, 110)).has_point(pos):
				state = "ready"
				card_target = Vector2(START_X, SLOT_Y + 40)
				msg = "PLEASE SWIPE CARD"
				Sfx.play("swipe", 1.5)
			elif state == "ready" and pos.distance_to(card_pos) < 110.0:
				_grab = true
				swipe_t = 0.0
				state = "swiping"
				Sfx.play("tick")
		elif _grab:
			_grab = false
			_finish_swipe()
	elif event is InputEventMouseMotion and _grab:
		card_target = Vector2(clampf(pos.x, START_X, END_X), SLOT_Y + 40)


func _finish_swipe() -> void:
	var travelled := card_pos.x >= END_X - 20.0
	if not travelled:
		msg = "BAD READ. TRY AGAIN"
		_reject()
		return
	if swipe_t < 0.45:
		msg = "TOO FAST. TRY AGAIN"
		_reject()
	elif swipe_t > 1.4:
		msg = "TOO SLOW. TRY AGAIN"
		_reject()
	else:
		msg = "ACCEPTED. THANK YOU"
		light = Color("57e07a")
		state = "result"
		_bounce = 1.0
		Sfx.play("beep_ok")
		burst(Vector2(END_X, SLOT_Y), Color("57e07a"), 20, 220, 200, 4)
		complete()


func _reject() -> void:
	light = Color("ff4a4a")
	state = "ready"
	Sfx.play("beep_bad")
	fail(true)
	card_target = Vector2(START_X, SLOT_Y + 40)
	get_tree().create_timer(0.7).timeout.connect(_reset_light)


func _reset_light() -> void:
	if state != "result":
		light = Color("3a4152")


func mg_process(delta: float) -> void:
	if state == "swiping":
		swipe_t += delta
		meter = clampf(1.0 - (swipe_t - 0.45) / (1.4 - 0.45), 0.0, 1.0) if card_pos.x > START_X + 20 else meter
	var prev := card_pos
	card_pos = card_pos.lerp(card_target, clampf(delta * (18.0 if _grab else 9.0), 0.0, 1.0))
	card_rot = lerpf(card_rot, (card_pos.x - prev.x) * 0.01, 0.3)
	_bounce = maxf(0.0, _bounce - delta * 2.0)


func mg_draw(ci: Control) -> void:
	var sz := CONTENT_RECT.size
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color("20283d"))
	# reader
	ci.draw_style_box(_box(Color("39445e"), 12), Rect2(30, 30, 520, 80))
	ci.draw_style_box(_box(Color("0d2a1f"), 8), Rect2(50, 44, 380, 50))
	text(ci, Vector2(240, 78), msg, 20, Color("6dffb0"))
	glow_light(ci, Vector2(490, 70), light, light != Color("3a4152"), 14)
	ci.draw_rect(Rect2(20, SLOT_Y + 5, 540, 12), Color("0a0d16"))
	# speed meter
	ci.draw_style_box(_box(Color("161c2c"), 8), Rect2(30, 350, 520, 22))
	if state == "swiping" or meter > 0.0:
		var col := Color("ff4a4a").lerp(Color("57e07a"), meter)
		ci.draw_style_box(_box(col, 8), Rect2(30, 350, 520 * meter, 22))
	# wallet
	ci.draw_style_box(_box(Color("6b3d22"), 14), Rect2(80, 250, 260, 120))
	ci.draw_style_box(_box(Color("82502e"), 10), Rect2(90, 290, 240, 76))
	# card
	var bounce := sin(_bounce * PI * 3.0) * 12.0 * _bounce
	ci.draw_set_transform(card_pos + Vector2(0, -bounce), card_rot, Vector2.ONE)
	ci.draw_style_box(_box(Color(0, 0, 0, 0.3), 12), Rect2(-86, -50, 180, 110))
	ci.draw_style_box(_box(Color("e8eef9"), 12), Rect2(-90, -55, 180, 110))
	ci.draw_rect(Rect2(-90, -40, 180, 18), Color("2b2f3a"))
	ci.draw_style_box(_box(Color("ffd84a"), 4), Rect2(-75, -10, 30, 22))
	var player_col := Game.color_of(Settings.i("player_color"))
	ci.draw_circle(Vector2(50, 18), 22, player_col)
	ci.draw_rect(Rect2(-75, 25, 80, 6), Color("9aa6bb"))
	ci.draw_rect(Rect2(-75, 36, 60, 6), Color("9aa6bb"))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if state == "wallet":
		text(ci, Vector2(210, 240), "Click the card", 18, Color(1, 1, 1, 0.6 + 0.4 * sin(_lights_t * 5.0)))
	elif state == "ready":
		text(ci, Vector2(290, 230), "Drag the card through the reader  >>>", 18, Color(1, 1, 1, 0.6 + 0.4 * sin(_lights_t * 5.0)))
