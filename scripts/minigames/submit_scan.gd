extends Minigame
## Submit Scan (visual task): stand on the scanner while the beam sweeps over
## you for a few seconds. If "Visual tasks" is on, other players see the beam
## on your character in the world, which proves you are crew.

const DURATION := 8.0

var t := 0.0
var beep_t := 0.0
var stats := ["ID", "HT", "WT", "BT", "BLOOD"]
var shown := 0


func mg_ready() -> void:
	title_text = "Submit Scan"
	if game and game.player:
		game.player.scanning = true
		game.player.scan_t = 0.0


func mg_process(delta: float) -> void:
	t += delta
	beep_t -= delta
	if beep_t <= 0.0:
		beep_t = 0.5
		Sfx.play("beep_ok", 1.0 + t / DURATION * 0.6, 0.0, -10.0)
	var n := int(t / DURATION * (stats.size() + 1))
	if n > shown and shown < stats.size():
		shown = n
		Sfx.play("blip", 1.0 + shown * 0.15)
	if t >= DURATION:
		if game and game.player:
			game.player.scanning = false
		complete()


func mg_draw(ci: Control) -> void:
	var sz := CONTENT_RECT.size
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color("0e1a1c"))
	var c := Vector2(190, 210)
	# scanner pad
	ci.draw_colored_polygon(CrewArt.ellipse(c + Vector2(0, 110), Vector2(110, 26)), Color("1f6f4a"))
	ci.draw_colored_polygon(CrewArt.ellipse(c + Vector2(0, 108), Vector2(96, 20)), Color("2fae6a"))
	var col: Color = Game.COLORS[game.player.color_idx] if game and game.player else Color.RED
	ci.draw_set_transform(c + Vector2(0, 60), 0.0, Vector2(2.4, 2.4))
	CrewArt.draw_crewmate(ci, col, 1, 0.0, 1.0, false)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var ph := fmod(t, 1.6) / 1.6
	var y := c.y - 110 + 220 * (1.0 - absf(ph * 2.0 - 1.0))
	ci.draw_rect(Rect2(c.x - 110, c.y - 120, 220, 230), Color(0.2, 1, 0.5, 0.06))
	ci.draw_rect(Rect2(c.x - 110, y - 14, 220, 28), Color(0.3, 1, 0.6, 0.18))
	ci.draw_rect(Rect2(c.x - 110, y - 3, 220, 6), Color(0.4, 1, 0.7, 0.9))
	# readout
	var r := Rect2(340, 40, 210, 300)
	ci.draw_style_box(_box(Color("06100f"), 10), r)
	for k in shown:
		var val: String = ["%03d-%s" % [game.player.id if game and game.player else 0, "CB"], "3'6\"", "92lb", "O-", "OK"][k]
		text(ci, Vector2(360, 80 + k * 44), "%s: %s" % [stats[k], val], 20, Color(0.5, 1, 0.7), false)
	var pr := clampf(t / DURATION, 0, 1)
	ci.draw_rect(Rect2(350, 300, 190, 18), Color(0.1, 0.3, 0.2))
	ci.draw_rect(Rect2(350, 300, 190 * pr, 18), Color(0.4, 1, 0.6))
	text(ci, Vector2(445, 290), "SCANNING... %d%%" % int(pr * 100), 16, Color(0.5, 1, 0.7))
