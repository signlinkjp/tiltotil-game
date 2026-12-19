extends PanelContainer
# In-play control hint pill: drawn tilt arrows + one short instruction.
# Live coach mode (v3) is a large, instantly readable card whose size, border,
# title and text colour change with urgency:
#   level 0 calm    -> cyan / green, standard large
#   level 1 careful -> yellow, larger bold
#   level 2 danger  -> red, extra large bold + drawn "!!" marks
# Never interactive (no buttons are added during play).
const TiltIcon = preload("res://scripts/tilt_icon.gd")
const I18n = preload("res://scripts/i18n.gd")
const CALM := Color("#5fe9d2")
const WARN := Color("#ffd23f")
const DANGER := Color("#ff5252")
var icon: Control
var text_label: Label
var coach_mode:=false
var coach_title:Label
var cue_key:=""
var accent := Color("#6ee7d0")
var level := 0
var english := false
var base_font: Font
var bold_warn: FontVariation
var bold_danger: FontVariation
var max_width := 486.0

func setup(ja: String, en: String, p_lang: Variant, axes: String, p_accent: Color, font: Font, live:=false) -> void:
	accent = p_accent
	# v8: accepts a language code ("ko", "th", ...) or the legacy English bool.
	var lang_code := ("en" if bool(p_lang) else "ja") if (p_lang is bool) else String(p_lang)
	english = lang_code == "en"
	base_font = font
	coach_mode=live
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if live:
		custom_minimum_size.x = 430
		add_theme_stylebox_override("panel", _level_style(0))
	else:
		custom_minimum_size.x = 420
		add_theme_stylebox_override("panel", _panel_style())
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	icon = TiltIcon.new()
	icon.configure(axes, CALM if live else accent)
	row.add_child(icon)
	var stack:=VBoxContainer.new()
	stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	stack.add_theme_constant_override("separation",2)
	row.add_child(stack)
	if live:
		icon.coach_mode=true
		icon.set_emphasis(0)
		bold_warn = FontVariation.new()
		bold_warn.base_font = font
		bold_warn.variation_embolden = 0.55
		bold_danger = FontVariation.new()
		bold_danger.base_font = font
		bold_danger.variation_embolden = 0.95
		coach_title=Label.new()
		coach_title.text="LIVE GUIDE" if english else "実況ガイド"
		coach_title.add_theme_font_override("font",font)
		coach_title.add_theme_font_size_override("font_size",16)
		coach_title.add_theme_color_override("font_color",CALM)
		coach_title.mouse_filter=Control.MOUSE_FILTER_IGNORE
		stack.add_child(coach_title)
	text_label = Label.new()
	text_label.text = I18n.t(ja, en, lang_code)
	text_label.add_theme_font_override("font", font)
	text_label.add_theme_font_size_override("font_size", 27 if live else 21)
	text_label.add_theme_color_override("font_color", Color("#f4fbfd"))
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_label.custom_minimum_size=Vector2(120,40) if live else Vector2(120,0)
	stack.add_child(text_label)

func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.028, 0.066, 0.105, 0.86)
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

func _level_style(lv: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	match lv:
		0:
			s.bg_color = Color(0.028, 0.066, 0.105, 0.96)
			s.border_color = Color(CALM.r, CALM.g, CALM.b, 0.9)
			s.set_border_width_all(2)
			s.shadow_color = Color(0.0, 0.02, 0.05, 0.5)
			s.shadow_size = 10
		1:
			s.bg_color = Color(0.17, 0.115, 0.02, 0.97)
			s.border_color = Color(WARN.r, WARN.g, WARN.b, 0.98)
			s.set_border_width_all(3)
			s.shadow_color = Color(1.0, 0.78, 0.2, 0.42)
			s.shadow_size = 16
		_:
			s.bg_color = Color(0.20, 0.035, 0.035, 0.98)
			s.border_color = Color(DANGER.r, DANGER.g, DANGER.b, 1.0)
			s.set_border_width_all(4)
			s.shadow_color = Color(1.0, 0.22, 0.22, 0.66)
			s.shadow_size = 22
	s.set_corner_radius_all(22 if lv < 2 else 20)
	s.content_margin_left = 14
	s.content_margin_right = 20
	s.content_margin_top = 8
	s.content_margin_bottom = 9
	s.shadow_offset = Vector2(0, 4)
	s.anti_aliasing = true
	return s

func set_tilt(value: Vector2) -> void:
	if is_instance_valid(icon):
		icon.tilt = value.limit_length(1.0)

func _apply_level(lv: int) -> void:
	level = lv
	var color:Color = CALM if lv<=0 else WARN if lv==1 else DANGER
	add_theme_stylebox_override("panel", _level_style(lv))
	match lv:
		0:
			text_label.add_theme_font_override("font", base_font)
			text_label.add_theme_font_size_override("font_size", 27)
			text_label.add_theme_color_override("font_color", Color("#f4fbfd"))
			text_label.add_theme_constant_override("outline_size", 0)
			coach_title.add_theme_font_override("font", base_font)
			coach_title.add_theme_font_size_override("font_size", 16)
			coach_title.text = "LIVE GUIDE" if english else "実況ガイド"
			custom_minimum_size.x = minf(430.0, max_width)
		1:
			text_label.add_theme_font_override("font", bold_warn)
			text_label.add_theme_font_size_override("font_size", 32)
			text_label.add_theme_color_override("font_color", Color("#ffe066"))
			text_label.add_theme_constant_override("outline_size", 4)
			text_label.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.0, 0.9))
			coach_title.add_theme_font_override("font", bold_warn)
			coach_title.add_theme_font_size_override("font_size", 18)
			coach_title.text = "WATCH OUT" if english else "注意・実況"
			custom_minimum_size.x = minf(468.0, max_width)
		_:
			text_label.add_theme_font_override("font", bold_danger)
			text_label.add_theme_font_size_override("font_size", 40)
			text_label.add_theme_color_override("font_color", Color("#ffb4a8"))
			text_label.add_theme_constant_override("outline_size", 6)
			text_label.add_theme_color_override("font_outline_color", Color(0.35, 0.02, 0.02, 0.95))
			coach_title.add_theme_font_override("font", bold_danger)
			coach_title.add_theme_font_size_override("font_size", 21)
			coach_title.text = "DANGER!!" if english else "危険！！"
			custom_minimum_size.x = minf(486.0, max_width)
	coach_title.add_theme_color_override("font_color", color)
	icon.accent = color
	icon.set_emphasis(lv)
	icon.queue_redraw()

func set_commentary(message:String,cue:Dictionary,target:Vector2,english:bool)->void:
	if not coach_mode:return
	if text_label.text!=message:text_label.text=message
	var lv:int=int(cue.get("level",0))
	if String(cue.get("phase","run"))=="end":lv=0
	var color:Color = CALM if lv<=0 else WARN if lv==1 else DANGER
	var state_key:=str(cue.key)+"|"+str(lv)+"|"+str(english)
	self.english=english
	if cue_key!=state_key or level!=lv:
		cue_key=state_key
		_apply_level(lv)
	icon.accent=color
	icon.target=target
	icon.queue_redraw()
