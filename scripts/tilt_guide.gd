extends PanelContainer
# In-play control hint pill: drawn tilt arrows + one short instruction.
# Never interactive (no buttons are added during play).
const TiltIcon = preload("res://scripts/tilt_icon.gd")
var icon: Control
var text_label: Label
var coach_mode:=false
var coach_title:Label
var cue_key:=""
var accent := Color("#6ee7d0")

func setup(ja: String, en: String, english: bool, axes: String, p_accent: Color, font: Font, live:=false) -> void:
	accent = p_accent
	coach_mode=live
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
	var stack:=VBoxContainer.new()
	stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	stack.add_theme_constant_override("separation",2)
	row.add_child(stack)
	if live:
		coach_title=Label.new()
		coach_title.text="LIVE GUIDE" if english else "実況ガイド"
		coach_title.add_theme_font_override("font",font)
		coach_title.add_theme_font_size_override("font_size",15)
		coach_title.add_theme_color_override("font_color",accent)
		coach_title.mouse_filter=Control.MOUSE_FILTER_IGNORE
		stack.add_child(coach_title)
		icon.coach_mode=true
	text_label = Label.new()
	text_label.text = en if english else ja
	text_label.add_theme_font_override("font", font)
	text_label.add_theme_font_size_override("font_size", 20 if live else 21)
	text_label.add_theme_color_override("font_color", Color("#f4fbfd"))
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_label.custom_minimum_size=Vector2(120,52 if live else 0)
	stack.add_child(text_label)

func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.028, 0.066, 0.105, 0.96 if coach_mode else 0.86)
	s.border_color = Color(accent.r, accent.g, accent.b, 0.84 if coach_mode else 0.72)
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


func set_commentary(message:String,cue:Dictionary,target:Vector2,english:bool)->void:
	if not coach_mode:return
	if text_label.text!=message:text_label.text=message
	var warning:bool=cue.priority>0 and cue.phase!="end"
	var color:=Color("#ffd396") if warning else accent
	var state_key:=str(cue.key)+str(warning)+str(english)
	if cue_key!=state_key:
		cue_key=state_key
		var panel:=_panel_style()
		panel.border_color=color
		add_theme_stylebox_override("panel",panel)
		coach_title.text=("WATCH OUT" if warning else "LIVE GUIDE") if english else ("注意・実況" if warning else "実況ガイド")
		coach_title.add_theme_color_override("font_color",color)
	icon.accent=color
	icon.target=target
	icon.queue_redraw()
