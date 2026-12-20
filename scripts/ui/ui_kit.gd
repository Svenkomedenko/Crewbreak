class_name UIKit
extends RefCounted
## Shared UI styling helpers: rounded dark-navy panels, bold rounded title
## font (default font with emboldening + outline), juicy buttons.

const NAVY := Color("141c3d")
const NAVY_LIGHT := Color("1f2a57")
const NAVY_EDGE := Color("33427f")
const HEADER := Color("8fc4ff")
const VALUE := Color("ffd84a")
const GREEN := Color("2fbf5b")
const RED := Color("e0444e")
const TEXT := Color("eef3ff")

static var _bold: FontVariation
static var _theme: Theme


static func bold_font() -> FontVariation:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.9
		_bold.spacing_glyph = 1
	return _bold


static func panel_style(bg := NAVY, radius := 18, border := NAVY_EDGE, border_w := 3, shadow := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(border_w)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = shadow
	s.shadow_offset = Vector2(0, 5)
	s.set_content_margin_all(12)
	s.anti_aliasing = true
	return s


static func button_style(bg: Color, radius := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = bg.lightened(0.25)
	s.set_border_width_all(2)
	s.border_width_bottom = 5
	s.border_color = bg.darkened(0.35)
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 4
	s.shadow_offset = Vector2(0, 3)
	s.set_content_margin_all(8)
	s.content_margin_left = 18
	s.content_margin_right = 18
	return s


## Global theme applied to every screen root.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = bold_font()
	t.default_font_size = 20
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_color("font_outline_color", "Button", Color(0, 0, 0, 0.6))
	t.set_constant("outline_size", "Button", 4)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.55))
	t.set_stylebox("normal", "Button", button_style(NAVY_LIGHT))
	t.set_stylebox("hover", "Button", button_style(NAVY_LIGHT.lightened(0.15)))
	t.set_stylebox("pressed", "Button", button_style(NAVY_LIGHT.darkened(0.15)))
	t.set_stylebox("disabled", "Button", button_style(Color(0.25, 0.27, 0.33)))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_corner_radius_all(16)
	focus.border_color = VALUE
	focus.set_border_width_all(3)
	focus.set_expand_margin_all(3)
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("panel", "PanelContainer", panel_style())
	t.set_stylebox("panel", "Panel", panel_style())
	var le := StyleBoxFlat.new()
	le.bg_color = Color("0c1230")
	le.set_corner_radius_all(10)
	le.border_color = NAVY_EDGE
	le.set_border_width_all(2)
	le.set_content_margin_all(10)
	t.set_stylebox("normal", "LineEdit", le)
	var lef := le.duplicate()
	lef.border_color = HEADER
	t.set_stylebox("focus", "LineEdit", lef)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_font_size("font_size", "LineEdit", 18)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.25)
	sb.set_corner_radius_all(6)
	t.set_stylebox("grabber", "VScrollBar", sb)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb)
	var sbg := StyleBoxFlat.new()
	sbg.bg_color = Color(0, 0, 0, 0.2)
	sbg.set_corner_radius_all(6)
	t.set_stylebox("scroll", "VScrollBar", sbg)
	_theme = t
	return t


static func label(text: String, size := 20, color := TEXT, outline := 4) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	return l


static func title(text: String, size := 54) -> Label:
	var l := label(text, size, Color.WHITE, 14)
	l.add_theme_color_override("font_outline_color", Color("1b2456"))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_y", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func button(text: String, color := NAVY_LIGHT, font_size := 22, min_size := Vector2(160, 54)) -> JuicyButton:
	var b := JuicyButton.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", button_style(color))
	b.add_theme_stylebox_override("hover", button_style(color.lightened(0.15)))
	b.add_theme_stylebox_override("pressed", button_style(color.darkened(0.15)))
	b.add_theme_stylebox_override("focus", theme().get_stylebox("focus", "Button"))
	return b


static func panel(bg := NAVY, radius := 18) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(bg, radius))
	return p


## A crewmate icon as a Control (used in menus, meeting cards, end screen).
static func crew_icon(color_idx: int, size := 48.0, dead := false) -> Control:
	var c := CrewIcon.new()
	c.color_idx = color_idx
	c.dead = dead
	c.custom_minimum_size = Vector2(size, size)
	return c
