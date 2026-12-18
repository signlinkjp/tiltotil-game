extends PanelContainer
# In-play control hint pill: drawn tilt arrows + one short instruction.
# Never interactive (no buttons are added during play).
const TiltIcon = preload("res://scripts/tilt_icon.gd")
var icon: Control
var text_label: Label
var accent := Color("#6ee7d0")

func setup(ja: String, en: String, english: bool, axes: String, p_accent: Color, font: Font) -> void:
	accent = p_accent
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = 420
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_stylebox_override("panel", _panel_style())
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	icon = TiltIcon.new()
	icon.configure(axes, accent)
	row.add_child(icon)
	text_label = Label.new()
	text_label.text = en if english else ja
	text_label.add_theme_font_override("font", font)
	text_label.add_theme_font_size_override("font_size", 21)
	text_label.add_theme_color_override("font_color", Color("#f4fbfd"))
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_label.custom_minimum_size.x = 120
	row.add_child(text_label)

func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.035, 0.09, 0.14, 0.86)
	s.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	s.set_border_width_all(2)
	s.set_corner_radius_all(22)
	s.content_margin_left = 14
	s.content_margin_right = 20
	s.content_margin_top = 9
	s.content_margin_bottom = 9
	s.shadow_color = Color(0.0, 0.02, 0.05, 0.5)
	s.shadow_size = 10
	s.shadow_offset = Vector2(0, 4)
	return s

func set_tilt(value: Vector2) -> void:
	if is_instance_valid(icon):
		icon.tilt = value.limit_length(1.0)
