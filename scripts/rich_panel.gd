extends PanelContainer
# v8: glossy glass panel with accent rim, top sheen and depth shadow.
# The gloss is drawn in _draw() over the panel's stylebox and below its content
# children, so it follows any size / text-size without extra layout nodes.
var accent := Color("#5fe3cb")
var variant := "glass"
var gloss := 0.16
var radius := 24
var base_color := Color(0.045, 0.11, 0.18, 0.90)
var border_px := 2
var shadow_size := 16
var accent_bar_left := false

func configure(p_accent: Color, p_variant: String = "glass", p_gloss: float = 0.16, p_margin: int = 14) -> void:
	accent = p_accent
	variant = p_variant
	gloss = p_gloss * 0.45
	mouse_filter = Control.MOUSE_FILTER_PASS
	var st := StyleBoxFlat.new()
	match variant:
		"gold":
			base_color = Color(0.19, 0.14, 0.04, 0.96)
			radius = 26
			border_px = 2
			shadow_size = 18
		"neon":
			base_color = Color(0.025, 0.085, 0.14, 0.93)
			radius = 24
			border_px = 2
			shadow_size = 18
		"hero":
			base_color = Color(0.045, 0.135, 0.215, 0.94)
			radius = 28
			border_px = 2
			shadow_size = 20
			accent_bar_left = true
		"section":
			base_color = Color(0.05, 0.12, 0.18, 0.90).lerp(Color(accent.r, accent.g, accent.b), 0.20)
			radius = 14
			border_px = 2
			shadow_size = 12
			accent_bar_left = true
		"hud":
			base_color = Color(0.02, 0.06, 0.11, 0.90).lerp(Color(accent.r, accent.g, accent.b), 0.09)
			radius = 14
			border_px = 2
			shadow_size = 14
			accent_bar_left = true
		_:
			base_color = Color(0.045, 0.11, 0.18, 0.90).lerp(Color(accent.r, accent.g, accent.b), 0.07)
			radius = 14
			border_px = 1
			shadow_size = 12
	st.bg_color = base_color
	st.border_color = Color(accent.r, accent.g, accent.b, 0.82)
	st.set_border_width_all(border_px)
	if accent_bar_left:
		st.border_width_left = 3
		st.border_color = Color(accent.r, accent.g, accent.b, 0.95)
	st.set_corner_radius_all(radius)
	st.content_margin_left = p_margin
	st.content_margin_right = p_margin
	st.content_margin_top = p_margin
	st.content_margin_bottom = p_margin + 2
	st.anti_aliasing = true
	st.shadow_color = Color(0.0, 0.01, 0.04, 0.58)
	st.shadow_size = shadow_size
	st.shadow_offset = Vector2(0, 6)
	add_theme_stylebox_override("panel", st)
	if not resized.is_connected(queue_redraw):
		resized.connect(queue_redraw)
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 12.0 or h < 12.0:
		return
	var r := int(radius)
	# Top glass sheen: two soft bands rounded with the panel's top corners.
	var band := StyleBoxFlat.new()
	band.bg_color = Color(1, 1, 1, gloss)
	band.corner_radius_top_left = maxi(2, r - 3)
	band.corner_radius_top_right = maxi(2, r - 3)
	band.corner_radius_bottom_left = 8
	band.corner_radius_bottom_right = 8
	draw_style_box(band, Rect2(3, 3, w - 6, maxf(6.0, h * 0.26)))
	var band2 := StyleBoxFlat.new()
	band2.bg_color = Color(1, 1, 1, gloss * 0.45)
	band2.corner_radius_top_left = maxi(2, r - 3)
	band2.corner_radius_top_right = maxi(2, r - 3)
	band2.corner_radius_bottom_left = 12
	band2.corner_radius_bottom_right = 12
	draw_style_box(band2, Rect2(3, 3, w - 6, maxf(4.0, h * 0.14)))
	# Bottom inner shade for depth.
	var shade := StyleBoxFlat.new()
	shade.bg_color = Color(0, 0, 0, 0.16)
	shade.corner_radius_top_left = 10
	shade.corner_radius_top_right = 10
	shade.corner_radius_bottom_left = maxi(2, r - 3)
	shade.corner_radius_bottom_right = maxi(2, r - 3)
	draw_style_box(shade, Rect2(3, h - maxf(5.0, h * 0.14) - 3, w - 6, maxf(4.0, h * 0.14)))
	# Bright accent rim along the top edge.
	var rim := StyleBoxFlat.new()
	rim.bg_color = Color.TRANSPARENT
	rim.border_color = Color(accent.r, accent.g, accent.b, 0.55)
	rim.border_color = accent.lightened(0.42)
	rim.border_color.a = 0.85
	rim.border_width_top = 2
	rim.set_corner_radius_all(r)
	draw_style_box(rim, Rect2(2.0, 2.0, w - 4, h - 4))
	# Small specular highlight in the top-left corner.
	draw_circle(Vector2(r + 7, 6), 1.9, Color(1, 1, 1, 0.55))
	if accent_bar_left:
		var bar := StyleBoxFlat.new()
		bar.bg_color = accent.lightened(0.25)
		bar.corner_radius_top_left = 3
		bar.corner_radius_bottom_left = 3
		bar.corner_radius_top_right = 3
		bar.corner_radius_bottom_right = 3
		draw_style_box(bar, Rect2(5, 14, 4, maxf(4.0, h - 28)))
