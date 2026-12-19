extends RefCounted
# v8: shared "rich UI" helpers - glossy 3D buttons, soft accent tints and the
# gloss overlay attached to buttons so the flat navy boxes of v7 become layered,
# lit game UI (depth shadow + top highlight + accent rim).

class GlossOverlay extends Control:
	var accent := Color("#4fd8ff")
	var primary := false
	var radius := 20.0
	var gloss := 0.065

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		resized.connect(queue_redraw)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 12.0 or h < 12.0:
			return
		var r := int(radius)
		var band := StyleBoxFlat.new()
		band.bg_color = Color(1, 1, 1, gloss * (1.25 if primary else 1.0))
		band.corner_radius_top_left = maxi(2, r - 2)
		band.corner_radius_top_right = maxi(2, r - 2)
		band.corner_radius_bottom_left = 8
		band.corner_radius_bottom_right = 8
		draw_style_box(band, Rect2(2, 2, w - 4, maxf(6.0, h * 0.42)))
		var band2 := StyleBoxFlat.new()
		band2.bg_color = Color(1, 1, 1, gloss * 0.5)
		band2.corner_radius_top_left = maxi(2, r - 2)
		band2.corner_radius_top_right = maxi(2, r - 2)
		band2.corner_radius_bottom_left = 12
		band2.corner_radius_bottom_right = 12
		draw_style_box(band2, Rect2(2, 2, w - 4, maxf(4.0, h * 0.22)))
		var shade := StyleBoxFlat.new()
		shade.bg_color = Color(0, 0, 0, 0.16)
		shade.corner_radius_top_left = 10
		shade.corner_radius_top_right = 10
		shade.corner_radius_bottom_left = maxi(2, r - 2)
		shade.corner_radius_bottom_right = maxi(2, r - 2)
		draw_style_box(shade, Rect2(2, h - maxf(5.0, h * 0.20) - 2, w - 4, maxf(4.0, h * 0.20)))
		var rim := StyleBoxFlat.new()
		rim.bg_color = Color.TRANSPARENT
		rim.border_color = Color(accent.r, accent.g, accent.b, 0.90 if primary else 0.42)
		rim.border_width_top = 2 if primary else 1
		rim.set_corner_radius_all(r)
		draw_style_box(rim, Rect2(1.5, 1.5, w - 3, h - 3))
		if primary:
			draw_circle(Vector2(w * 0.5, 5.0), 1.6, Color(1, 1, 1, 0.55))

static func button_style(accent: Color, state: String = "normal", primary: bool = false, radius: int = 20) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	var a := accent
	match state:
		"hover":
			s.bg_color = a.darkened(0.18) if primary else Color("#263b50").lerp(Color(a.r, a.g, a.b), 0.30)
			s.border_color = a.lightened(0.45)
			s.set_border_width_all(2)
			s.shadow_color = Color(0.0, 0.01, 0.04, 0.55)
			s.shadow_size = 13
			s.shadow_offset = Vector2(0, 6)
		"pressed":
			s.bg_color = a.darkened(0.40) if primary else Color("#101c2a").lerp(Color(a.r, a.g, a.b), 0.34)
			s.border_color = a.lightened(0.65)
			s.set_border_width_all(2)
			s.shadow_color = Color(0, 0.01, 0.03, 0.45)
			s.shadow_size = 4
			s.shadow_offset = Vector2(0, 2)
		"disabled":
			s.bg_color = Color("#16242f")
			s.border_color = Color("#2c4150")
			s.set_border_width_all(1)
			s.shadow_color = Color(0, 0, 0, 0.25)
			s.shadow_size = 4
			s.shadow_offset = Vector2(0, 2)
		"focus":
			s.bg_color = Color.TRANSPARENT
			s.border_color = Color.TRANSPARENT
			s.set_border_width_all(0)
			s.shadow_size = 0
		_:
			if primary:
				s.bg_color = Color(a.r * 0.58, a.g * 0.58, a.b * 0.58, 0.98).lerp(Color("#0e3a44"), 0.25)
				s.border_color = a.lightened(0.42)
				s.set_border_width_all(2)
				s.border_width_top = 3
				s.shadow_color = Color(0.0, 0.02, 0.05, 0.60)
				s.shadow_size = 10
				s.shadow_offset = Vector2(0, 7)
			else:
				s.bg_color = Color("#142333").lerp(Color(a.r, a.g, a.b), 0.20)
				s.border_color = Color(a.r, a.g, a.b, 0.48)
				s.set_border_width_all(2)
				s.border_width_top = 2
				s.border_width_bottom = 1
				s.shadow_color = Color(0.0, 0.02, 0.05, 0.55)
				s.shadow_size = 9
				s.shadow_offset = Vector2(0, 5)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 13 if (state == "pressed" and primary) else 9
	s.content_margin_bottom = 7 if (state == "pressed" and primary) else 10
	s.anti_aliasing = true
	return s

static func add_gloss(b: BaseButton, accent: Color, primary: bool = false, radius: float = 20.0, gloss: float = 0.13) -> Control:
	if b.has_node("GlossOverlay"):
		var existing := b.get_node("GlossOverlay") as GlossOverlay
		existing.accent = accent
		existing.primary = primary
		existing.radius = radius
		existing.gloss = gloss
		existing.queue_redraw()
		return existing
	var g := GlossOverlay.new()
	g.name = "GlossOverlay"
	g.accent = accent
	g.primary = primary
	g.radius = radius
	g.gloss = gloss
	b.add_child(g)
	return g

static func decorate_button(b: Button, accent: Color, primary: bool = false, radius: int = 20) -> void:
	b.add_theme_stylebox_override("normal", button_style(accent, "normal", primary, radius))
	b.add_theme_stylebox_override("hover", button_style(accent, "hover", primary, radius))
	b.add_theme_stylebox_override("pressed", button_style(accent, "pressed", primary, radius))
	b.add_theme_stylebox_override("focus", button_style(accent, "focus", primary, radius))
	b.add_theme_stylebox_override("disabled", button_style(accent, "disabled", primary, radius))
	add_gloss(b, accent, primary, radius, 0.06 if primary else 0.035)

static func card_style(accent: Color, state: String = "normal", radius: int = 24) -> StyleBoxFlat:
	var c := accent
	var s := StyleBoxFlat.new()
	match state:
		"hover":
			s.bg_color = Color("#0e2438").lerp(Color(c.r, c.g, c.b), 0.40)
			s.border_color = Color(c.r, c.g, c.b, 0.98).lightened(0.20)
		"pressed":
			s.bg_color = Color("#0a1c2c").lerp(Color(c.r, c.g, c.b), 0.34)
			s.border_color = c.lightened(0.50)
		_:
			s.bg_color = Color("#0b1b2c").lerp(Color(c.r, c.g, c.b), 0.30)
			s.border_color = Color(c.r, c.g, c.b, 0.86)
	s.set_border_width_all(2)
	s.border_width_left = 6
	s.set_corner_radius_all(radius)
	s.content_margin_left = 18
	s.content_margin_right = 14
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	s.anti_aliasing = true
	s.shadow_color = Color(0.0, 0.01, 0.04, 0.55)
	if state == "pressed":
		s.shadow_size = 5
		s.shadow_offset = Vector2(0, 2)
	elif state == "hover":
		s.shadow_size = 10
		s.shadow_offset = Vector2(0, 6)
	else:
		s.shadow_size = 12
		s.shadow_offset = Vector2(0, 5)
	return s
