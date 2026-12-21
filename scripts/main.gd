extends Node
const Catalog = preload("res://scripts/catalog.gd")
const I18n = preload("res://scripts/i18n.gd")
const MazeLayout = preload("res://scripts/maze_layout.gd")
const RichUI = preload("res://scripts/rich_ui.gd")
const RichPanel = preload("res://scripts/rich_panel.gd")
const CelebrateFx = preload("res://scripts/celebrate_fx.gd")
const Motion = preload("res://scripts/motion.gd")
const StabilityMeter = preload("res://scripts/stability_meter.gd")
const ShareBridge = preload("res://scripts/share_bridge.gd")
const Settings = preload("res://scripts/settings.gd")
const Stage = preload("res://scripts/stage.gd")
const Sound = preload("res://scripts/sound.gd")
const Quality = preload("res://scripts/quality_policy.gd")
const UI = preload("res://scripts/ui_policy.gd")
const Axis = preload("res://scripts/motion_axis.gd")
const DeviceReport = preload("res://scripts/device_report.gd")
const ScrollView = preload("res://scripts/scroll_view.gd")
const Backdrop = preload("res://scripts/backdrop.gd")
const TiltGuide = preload("res://scripts/tilt_guide.gd")
const TiltIcon = preload("res://scripts/tilt_icon.gd")
const LiveCoach = preload("res://scripts/live_coach.gd")
const ProStore = preload("res://scripts/pro_store.gd")
const InAppStore = preload("res://scripts/inapp_store.gd")
const VersusController = preload("res://scripts/versus_controller.gd")
const CatalogRef = preload("res://scripts/catalog.gd")
const SHARE_URL := "https://signlinkjp.github.io/tiltotil-game/"
const PRIVACY_URL := "https://signlinkjp.github.io/tiltotil-game/privacy.html"
const CONTACT_EMAIL := "t.maks.ts@gmail.com"
var live_coach:=LiveCoach.new()
var settings = Settings.new()
var pro_store: RefCounted
var ios_inapp_store: Node
var versus: RefCounted
var versus_active := false
var versus_bar: PanelContainer
var versus_bar_label: Label
var versus_bar_progress: ProgressBar
var versus_countdown_label: Label
var last_copied := ""
var last_share_notice: Label
var last_contact_notice: Label
var opening_elapsed := 0.0
var settings_from := "home"
var privacy_from := "settings"
var pro_return := "home"
var pro_notice_text := ""
var last_result_score := 0.0
var last_result_won := false
var last_result_best := false
var motion = Motion.new()
var sound: Node
var ui: CanvasLayer
var root: Control
var stage: Node3D
var selected: Dictionary
var screen := "home"
var status: Label
var meter: ProgressBar
var hud: Label
var hud_detail: Label
var quality_policy=Quality.new()
var active_quality: String="low"
var app_active:=true
var window_focused:=true
var save_notice: Label
var settings_dirty:=false
var settings_save_wait:=0.0
var start_ready := false
var focused := true
var orientation_wait := 0.0
var pending_resume := false
var desktop := not OS.has_feature("mobile")
var theme: Theme
var ui_font: FontVariation
var session_counter := 0
var qa_enabled:=OS.has_feature("device_qa")
var qa:DeviceReport
var qa_axis=Axis.new()
var qa_land:=false
var qa_status:Label
var qa_meter:ProgressBar
var qa_message:Label
var qa_source:=""
var qa_prepared:=false
var qa_saved:=false
var frame_tick_us:=0
var hud_wait:=0.0
var monitor_wait:=0.0
var shutting_down:=false
var audio_sfx_before:=0
var audio_haptic_before:=0
var active_scroll: ScrollView
var guide: TiltGuide
var time_bar: ProgressBar
var hud_card: PanelContainer
# v9: in-play stability meter (separate from the HUD time bar) and iOS share bridge.
var stability_meter: Control
var share_bridge: Node
var share_toast: PanelContainer
var share_toast_label: Label
var share_toast_serial := 0
var share_copy_notice := ""
var share_notice_msg := ""
var home_land := false
var settings_land := false
var rules_from := "index"
var pending_maze_seed := -1
var _relayout_queued := false
const TEXT:=Color("#f1f8fb")
const MUTED:=Color("#a7c4d4")
const ACCENT_PORTRAIT:=Color("#5fe3cb")
const ACCENT_LANDSCAPE:=Color("#ffb469")


func _ready() -> void:
	sound = Sound.new()
	add_child(sound)
	sound.apply_values(settings.values)
# v9: native iOS share sheet bridge (same JSON-file protocol as InAppStore).
	share_bridge = ShareBridge.new()
	share_bridge.name = "ShareBridge"
	add_child(share_bridge)
	share_bridge.share_presented.connect(_on_share_presented)
	share_bridge.share_closed.connect(_on_share_closed)
	share_bridge.share_failed.connect(_on_share_failed)
	ui = CanvasLayer.new()
	add_child(ui)
	make_theme()
	setup_ios_inapp_store()
	pro_store = ProStore.new(settings)
	versus = VersusController.new(self)
	if desktop:get_tree().auto_accept_quit=false
	if qa_enabled: configure_qa()
	get_viewport().size_changed.connect(on_viewport_size_changed)
	# v7 T-set opening: shown at launch; skipped when Effects are OFF.
	if bool(settings.values.get("effects", true)): show_opening()
	else: home()

# iOS builds embed a StoreKit 2 bridge (tools/ios_storekit/TiltotilStoreKit.swift);
# register it as the `InAppStore` singleton so pro_store.gd reaches Apple StoreKit.
func setup_ios_inapp_store() -> void:
	if not (OS.has_feature("ios") or OS.get_name() == "iOS"):
		return
	if Engine.has_singleton("InAppStore"):
		return
	ios_inapp_store = InAppStore.new()
	ios_inapp_store.name = "InAppStore"
	add_child(ios_inapp_store)
	Engine.register_singleton("InAppStore", ios_inapp_store)

func text_scale() -> float:
	match String(settings.values.get("text_size", "standard")):
		"large": return 1.2
		"xlarge": return 1.4
	return 1.0

func fs(px: int) -> int:
	return maxi(10, roundi(float(px) * text_scale()))

func set_fs(c: Control, px: int) -> void:
	c.add_theme_font_size_override("font_size", fs(px))

func tr2(ja: String,en: String) -> String:
	return I18n.t(ja, en, lang())

func lang() -> String:
	return I18n.normalize(String(settings.values.language))

func style(color: Color, border_color := Color.TRANSPARENT, radius := 16, border := 1, shadow := true) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_color
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	s.anti_aliasing = true
	if shadow:
		s.shadow_color = Color(0.0, 0.02, 0.05, 0.38)
		s.shadow_size = 8
		s.shadow_offset = Vector2(0, 4)
	return s

func _pill_texture(width: int, height: int, fill: Color, border: Color) -> ImageTexture:
	var img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	var r := float(height) * 0.5 - 1.0
	for y in height:
		for x in width:
			var px := float(x) + 0.5
			var py := float(y) + 0.5
			var q := Vector2(absf(px - float(width) * 0.5) - (float(width) * 0.5 - r - 1.0), absf(py - float(height) * 0.5) - (float(height) * 0.5 - r - 1.0))
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r
			var a := clampf(0.5 - d, 0.0, 1.0)
			var edge := clampf(a - clampf(0.5 - (d + 1.4), 0.0, 1.0), 0.0, 1.0)
			var col := fill.lerp(border, edge)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return ImageTexture.create_from_image(img)

func _toggle_icon(on: bool) -> ImageTexture:
	var w := 66
	var h := 38
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var off_fill := Color("#2b4254")
	var off_line := Color("#5d8298")
	var on_fill := Color("#26cbb5")
	var on_line := Color("#9af5e6")
	for y in h:
		for x in w:
			var px := float(x) + 0.5
			var py := float(y) + 0.5
			var r := float(h) * 0.5 - 1.5
			var q := Vector2(absf(px - float(w) * 0.5) - (float(w) * 0.5 - r - 1.0), absf(py - float(h) * 0.5) - (float(h) * 0.5 - r - 1.0))
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r
			var a := clampf(0.5 - d, 0.0, 1.0)
			var edge := a - clampf(0.5 - (d + 1.3), 0.0, 1.0)
			var fill := on_fill if on else off_fill
			var line := on_line if on else off_line
			var col := Color(fill.r, fill.g, fill.b, 0.95).lerp(Color(line.r, line.g, line.b, 1.0), edge)
			# Knob: white disc with soft rim.
			var kx := float(w) - float(h) * 0.5 if on else float(h) * 0.5
			var kd := Vector2(px - kx, py - float(h) * 0.5).length() - (float(h) * 0.5 - 8.0)
			var ka := clampf(0.5 - kd, 0.0, 1.0)
			if ka > 0.0:
				var shadow := clampf(0.5 - (kd - 1.6), 0.0, 1.0)
				col = col.lerp(Color(0.0, 0.03, 0.06, 0.35), shadow * (1.0 - ka) * 0.8)
				col = col.lerp(Color("#f6fcff"), ka)
				a = maxf(a, ka)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return ImageTexture.create_from_image(img)

func _circle_icon(diameter: int, inner: Color, ring: Color) -> ImageTexture:
	var img := Image.create(diameter, diameter, false, Image.FORMAT_RGBA8)
	var c := float(diameter) * 0.5
	for y in diameter:
		for x in diameter:
			var d := Vector2(float(x) + 0.5 - c, float(y) + 0.5 - c).length() - (c - 2.0)
			var a := clampf(0.5 - d, 0.0, 1.0)
			var rim := clampf(0.5 - (d + 4.0), 0.0, 1.0)
			var col := inner.lerp(ring, 1.0 - rim)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return ImageTexture.create_from_image(img)

func ui_font_stack() -> FontVariation:
	# v8: primary JP/Latin font plus bundled subsets for Korean, Chinese and Thai.
	# Every script in the 12-language UI has a glyph in this chain (checked by tests).
	var f := FontVariation.new()
	f.base_font = preload("res://assets/fonts/TiltUIJP.otf")
	var fbs: Array[Font] = []
	for path in ["res://assets/fonts/TiltUIFallbackCJK.otf", "res://assets/fonts/TiltUIFallbackThai.otf", "res://assets/fonts/TiltUIFallbackLatin.otf"]:
		if ResourceLoader.exists(path):
			fbs.append(load(path))
	f.fallbacks = fbs
	ui_font = f
	return f

func make_theme() -> void:
	theme = Theme.new()
	theme.default_font_size = fs(23)
	theme.default_font = ui_font_stack()
	theme.set_color("font_color","Label",TEXT)
	theme.set_color("font_color","Button",Color("#f2f8fb"))
	theme.set_color("font_color","CheckButton",TEXT)
	theme.set_color("font_hover_color","CheckButton",Color("#ffffff"))
	theme.set_color("font_pressed_color","CheckButton",Color("#dcfffa"))
	theme.set_color("font_color","OptionButton",Color("#f2f8fb"))
	# v8: glossy 3D button theme (top highlight + bottom bevel + deep shadow).
	var rich_cyan := Color("#49d6ee")
	theme.set_stylebox("normal","Button",RichUI.button_style(rich_cyan,"normal",false,20))
	theme.set_stylebox("hover","Button",RichUI.button_style(rich_cyan,"hover",false,20))
	theme.set_stylebox("pressed","Button",RichUI.button_style(rich_cyan,"pressed",false,20))
	theme.set_stylebox("disabled","Button",RichUI.button_style(rich_cyan,"disabled",false,20))
	theme.set_stylebox("focus","Button",RichUI.button_style(rich_cyan,"focus",false,20))
	theme.set_color("font_disabled_color","Button",Color("#7e94a3"))
	for kind in ["normal","hover","pressed","disabled","focus"]:
		theme.set_stylebox(kind,"OptionButton",theme.get_stylebox(kind,"Button"))
	theme.set_stylebox("normal","CheckButton",style(Color("#10293b"),Color("#3a6a86"),18,2,false))
	theme.set_stylebox("hover","CheckButton",style(Color("#17405c"),Color("#6fd2ec"),18,2,false))
	theme.set_stylebox("pressed","CheckButton",style(Color("#123345"),Color("#4d829b"),18,2,false))
	theme.set_stylebox("focus","CheckButton",style(Color(0,0,0,0),Color.TRANSPARENT,18,0,false))
	theme.set_stylebox("hover_pressed","CheckButton",style(Color("#17405c"),Color("#6fd2ec"),18,2,false))
	var on_tex := _toggle_icon(true)
	var off_tex := _toggle_icon(false)
	for state_icon in ["checked","checked_disabled"]:
		theme.set_icon(state_icon,"CheckButton",on_tex)
	for state_icon in ["unchecked","unchecked_disabled"]:
		theme.set_icon(state_icon,"CheckButton",off_tex)
	theme.set_constant("h_separation","CheckButton",14)
	# Sliders: teal filled track + bright round grabber.
	var track_bg := StyleBoxFlat.new()
	track_bg.bg_color = Color("#173245")
	track_bg.set_corner_radius_all(5)
	track_bg.content_margin_top = 5
	track_bg.content_margin_bottom = 5
	var track_fill := StyleBoxFlat.new()
	track_fill.bg_color = Color("#37dcc4")
	track_fill.set_corner_radius_all(5)
	track_fill.content_margin_top = 5
	track_fill.content_margin_bottom = 5
	theme.set_stylebox("slider","HSlider",track_bg)
	theme.set_stylebox("grabber_area","HSlider",track_fill)
	theme.set_stylebox("grabber_area_highlight","HSlider",track_fill)
	theme.set_icon("grabber","HSlider",_circle_icon(34,Color("#f4feff"),Color("#39dcc4")))
	theme.set_icon("grabber_highlight","HSlider",_circle_icon(38,Color("#ffffff"),Color("#8af5e4")))
	theme.set_icon("grabber_disabled","HSlider",_circle_icon(34,Color("#7f94a1"),Color("#50636f")))
	# Progress bars.
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color("#0d2132")
	bar_bg.border_color = Color(1,1,1,0.08)
	bar_bg.set_border_width_all(1)
	bar_bg.set_corner_radius_all(8)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color("#4ff0d6")
	bar_fill.set_corner_radius_all(8)
	theme.set_stylebox("background","ProgressBar",bar_bg)
	theme.set_stylebox("fill","ProgressBar",bar_fill)
	# Panels.
	theme.set_stylebox("panel","PanelContainer",style(Color(0.04,0.10,0.17,0.88),Color(0.42,0.78,0.90,0.55),22,2,true))
	theme.set_constant("separation","VBoxContainer",12)
	theme.set_constant("separation","HBoxContainer",12)

func orient(land: bool) -> void:
	# Preserve legible logical text scale in both locked orientations.
	get_window().content_scale_size=Vector2i(960,540) if land else Vector2i(540,960)
	if not desktop:
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE if land else DisplayServer.SCREEN_PORTRAIT)
	orientation_wait = 0.65

func orient_page(land: bool) -> void:
	# Home / settings are responsive: follow the device orientation freely.
	get_window().content_scale_size=Vector2i(960,540) if land else Vector2i(540,960)
	if not desktop:
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR)
	orientation_wait = 0.65

func device_landscape() -> bool:
	if desktop:
		var win:=get_window().size
		if win.x>0 and win.y>0:return win.x>win.y
		return false
	var sz:=DisplayServer.window_get_size()
	if sz.x>0 and sz.y>0:return sz.x>sz.y
	var o:=DisplayServer.screen_get_orientation()
	return o==DisplayServer.SCREEN_LANDSCAPE or o==DisplayServer.SCREEN_REVERSE_LANDSCAPE

func on_viewport_size_changed() -> void:
	refresh_safe_area()
	if _relayout_queued:return
	if screen in ["home","settings"]:
		_relayout_queued=true
		call_deferred("relayout_page")

func relayout_page() -> void:
	_relayout_queued=false
	if screen=="home":
		var land:=device_landscape()
		if land!=home_land:home()
		else:orient_page(home_land)
	elif screen=="settings":
		var land:=device_landscape()
		if land!=settings_land:open_settings()
		else:orient_page(settings_land)

func set_frame_budget() -> void:
	if not desktop: Engine.max_fps=60 if screen in ["calibrate","play","qa_axis"] else 30

func direction_matches(land:bool) -> bool:
	if desktop:return true
	var sz:=DisplayServer.window_get_size()
	return sz.x>0 and sz.y>0 and (sz.x>sz.y)==land

func orientation_matches() -> bool:
	return direction_matches(selected.land)

func clear_stage() -> void:
	if is_instance_valid(sound):sound.stop_flight_bed()
	if is_instance_valid(stage):
		stage.set_active(false)
		remove_child(stage)
		stage.queue_free()
	stage = null

func page(opaque: bool = true, accent := ACCENT_PORTRAIT) -> void:
	set_frame_budget()
	get_viewport().disable_3d=opaque
	active_scroll=null
	hud_card=null
	stability_meter=null
	share_toast=null
	share_toast_label=null
	share_notice_msg=""
	last_share_notice=null
	last_contact_notice=null
	if is_instance_valid(root):
		ui.remove_child(root)
		root.queue_free()
	root = Control.new()
	root.theme = theme
	ui.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.resized.connect(refresh_safe_area)
	var bg := Backdrop.new()
	bg.mode = "page" if opaque else "frame"
	bg.accent = accent
	bg.accent2 = accent.lerp(Color("#ffb469"), 0.55)
	root.add_child(bg)

func apply_safe_margin(margin: MarginContainer) -> void:
	if not is_instance_valid(margin) or not is_instance_valid(root): return
	var inset:=Vector4i(24,24,24,24)
	if not desktop:
		var bounds:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
		inset=UI.safe_insets(DisplayServer.get_display_safe_area(),bounds,root.size)
	for i in 4:
		margin.add_theme_constant_override("margin_"+["left","top","right","bottom"][i],inset[i])

func refresh_safe_area() -> void:
	if not is_instance_valid(root): return
	for child in root.get_children():
		if child is MarginContainer: apply_safe_margin(child)

func safe_margin() -> MarginContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	apply_safe_margin(margin)
	refresh_safe_area.call_deferred()
	return margin

func column(scroll: bool = true, separation := 12) -> VBoxContainer:
	var margin := safe_margin()
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", separation)
	# PASS lets a drag that begins on any card/label bubble to the scroll view.
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	if scroll:
		var sc := ScrollView.new()
		sc.name = "ScrollView"
		active_scroll = sc
		margin.add_child(sc)
		sc.add_child(v)
	else:
		active_scroll = null
		margin.add_child(v)
	return v

func label(parent: Node, msg: String, px: int = 24, muted := false) -> Label:
	var l := Label.new()
	l.text = msg
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	set_fs(l, px)
	if muted: l.add_theme_color_override("font_color",MUTED)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func guarded(cb: Callable) -> Callable:
	return func():
		if is_instance_valid(active_scroll) and active_scroll.is_dragging():
			return
		cb.call()

func button(parent: Node, title: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 62
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(guarded(cb))
	parent.add_child(b)
	RichUI.add_gloss(b, Color("#5bd8ee"), false, 20.0, 0.10)
	return b

func card_style(game_color: Color, state: String) -> StyleBoxFlat:
	return RichUI.card_style(game_color, state, 24)

func settings_card(parent: Node, title: String, accent: Color, kind: String = "glass") -> VBoxContainer:
	var panel := RichPanel.new()
	panel.configure(accent, kind, 0.14, 14)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var head := label(box, title, 22)
	head.add_theme_color_override("font_color", accent.lightened(0.32))
	head.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	head.add_theme_constant_override("shadow_outline_size", 2)
	return box

func pro_owned() -> bool:
	return bool(settings.values.get("pro_owned", false))

# v10: every single-player stage is free; PRO only unlocks the Room Mode.
func game_locked(_data: Dictionary) -> bool:
	return false

func _lock_texture(fill := Color("#ffd166")) -> ImageTexture:
	var s := 30
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in s:
		for x in s:
			var px := float(x) + 0.5
			var py := float(y) + 0.5
			var on := false
			# Rounded body.
			if px >= 6.0 and px <= 24.0 and py >= 14.0 and py <= 27.0:
				var cx := clampf(px, 9.0, 21.0)
				var cy := clampf(py, 17.0, 24.0)
				if Vector2(px - cx, py - cy).length() <= 3.0 or (px >= 9.0 and px <= 21.0) or (py >= 17.0 and py <= 24.0):
					on = true
			# Shackle (upper ring + legs).
			var d := Vector2(px - 15.0, py - 12.5).length()
			if py <= 12.5 and absf(d - 5.4) <= 1.5:
				on = true
			if py > 12.5 and py <= 16.5 and (absf(px - 9.6) <= 1.5 or absf(px - 20.4) <= 1.5):
				on = true
			if on:
				img.set_pixel(x, y, fill)
	return ImageTexture.create_from_image(img)

func _attach_lock_badge(b: Button) -> void:
	var tex := TextureRect.new()
	tex.name = "ProLockIcon"
	tex.texture = _lock_texture()
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex.anchor_left = 1.0
	tex.anchor_right = 1.0
	tex.anchor_top = 0.0
	tex.anchor_bottom = 0.0
	tex.offset_left = -44
	tex.offset_right = -12
	tex.offset_top = 10
	tex.offset_bottom = 42
	b.add_child(tex)

func game_card(parent: Node, data: Dictionary, land: bool, compact := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size.y = 122 if compact else 132
	b.icon = load("res://assets/game_previews/" + data.id + ".webp")
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_constant_override("icon_max_width", 80 if compact else 92)
	b.add_theme_constant_override("h_separation", 12 if compact else 16)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var hold := (tr2("（縦画面）", " (Portrait)") if not land else tr2("（横画面）", " (Landscape)"))
	# v10: all 10 stages are free — no PRO lock badge or lock icon on game cards.
	var badge := tr2("無料", "FREE")
	b.text = Catalog.title(data, lang()) + hold + "\n" + Catalog.desc(data, lang()) + "\n" + badge
	set_fs(b, 20)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_color_override("font_color", Color(data.color).lightened(0.42))
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.add_theme_stylebox_override("normal", card_style(Color(data.color), "normal"))
	b.add_theme_stylebox_override("hover", card_style(Color(data.color), "hover"))
	b.add_theme_stylebox_override("pressed", card_style(Color(data.color), "pressed"))
	b.add_theme_stylebox_override("focus", card_style(Color(data.color), "normal"))
	b.pressed.connect(guarded(on_game_card_pressed.bind(data)))
	parent.add_child(b)
	RichUI.add_gloss(b, Color(data.color), false, 24.0, 0.10)
	return b

func on_game_card_pressed(data: Dictionary) -> void:
	# v10: every game card opens its stage directly (no PRO gate).
	select_game(data)

func section_header(parent: Node, land: bool) -> void:
	var accent := ACCENT_LANDSCAPE if land else ACCENT_PORTRAIT
	var panel := RichPanel.new()
	panel.configure(accent, "section", 0.15, 10)
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var icon := TiltIcon.new()
	icon.label_hold = true
	icon.configure("y" if land else "x", accent)
	icon.custom_minimum_size = Vector2(58, 46)
	row.add_child(icon)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var title := label(col, tr2("横画面で遊ぶゲーム", "Play in landscape") if land else tr2("縦画面で遊ぶゲーム", "Play in portrait"), 26)
	title.add_theme_color_override("font_color", accent.lightened(0.36))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	label(col, tr2("スマホを横に持って遊ぶ 5ゲーム（すべて無料）", "Hold your phone sideways · 5 games (all free)") if land else tr2("スマホを縦に持って遊ぶ 5ゲーム（すべて無料）", "Hold your phone vertically · 5 games (all free)"), 17, true)

func home() -> void:
	finish_qa_run("left")
	flush_settings()
	if is_instance_valid(versus) and versus.is_active(): versus.abort_for_home()
	versus_active = false
	versus_bar = null
	versus_bar_label = null
	versus_bar_progress = null
	screen="home"
	pending_resume=false
	clear_stage()
	motion.reset()
	motion.set_maze_profile(false)
	motion.set_bird_profile(false)
	home_land = device_landscape()
	orient_page(home_land)
	page(true, ACCENT_LANDSCAPE if home_land else ACCENT_PORTRAIT)
	if home_land:
		build_home_landscape()
	else:
		build_home_portrait()

func home_header(v: Node, accent: Color) -> void:
	# v8 brand lockup: tilt mark + glowing wordmark + glossy Share / Settings pills.
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_PASS
	header.add_theme_constant_override("separation", 8)
	v.add_child(header)
	var title := label(header, "TILTOTIL!!", 36)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_theme_color_override("font_color", Color("#f4feff"))
	title.add_theme_constant_override("outline_size", 6)
	title.add_theme_color_override("font_outline_color", Color(accent.r, accent.g, accent.b, 0.60))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.add_theme_constant_override("shadow_outline_size", 2)
	var sh := button(header, tr2("シェア", "Share"), share_app)
	sh.name = "HomeShareButton"
	sh.size_flags_horizontal = Control.SIZE_SHRINK_END
	sh.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.custom_minimum_size = Vector2(104, 52)
	set_fs(sh, 14)
	RichUI.decorate_button(sh, Color("#8ab8ff"), false, 18)
	var t := button(header, tr2("設定", "Settings"), open_settings)
	t.size_flags_horizontal = Control.SIZE_SHRINK_END
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.custom_minimum_size = Vector2(134, 52)
	set_fs(t, 14)
	RichUI.decorate_button(t, accent, true, 18)

func home_tagline(v: Node, accent: Color, land: bool) -> void:
	var chip := RichPanel.new()
	chip.name = "TaglineChip"
	chip.configure(accent, "glass", 0.12, 10)
	v.add_child(chip)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	chip.add_child(row)
	var dot := TiltIcon.new()
	dot.label_hold = true
	dot.configure("x", accent)
	dot.custom_minimum_size = Vector2(44, 32)
	row.add_child(dot)
	var msg := tr2("スマホが、そのままコントローラーになる。カードをタップでスタート。", "Your phone is the controller. Tap a card to start.") if land else tr2("スマホが、そのままコントローラーになる。", "Your phone is the controller.")
	var sub := label(row, msg, 19)
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sub.add_theme_color_override("font_color", Color("#d9f2f8"))

func build_home_portrait() -> void:
	var v := column()
	home_header(v, ACCENT_PORTRAIT)
	home_tagline(v, ACCENT_PORTRAIT, false)
	rules_home_button(v)
	versus_home_button(v)
	if not pro_owned(): pro_banner(v)
	share_notice_row(v)
	section_header(v, false)
	for data in Catalog.GAMES:
		if not data.land:
			game_card(v, data, false)
	section_header(v, true)
	for data in Catalog.GAMES:
		if data.land:
			game_card(v, data, true)
	var footer := label(v, "TILTOTIL!!  1.0  ·  " + tr2("全10ステージ無料・PROでルーム対戦（QR）", "All 10 stages free · Room Mode (QR) with PRO"), 17, true)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint := label(v, tr2("下へスクロール", "Scroll down"), 16, true)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func build_home_landscape() -> void:
	# Landscape home: two side-by-side scrolling columns (portrait games | landscape games).
	var v := column()
	home_header(v, ACCENT_LANDSCAPE)
	home_tagline(v, ACCENT_LANDSCAPE, true)
	var actions := HBoxContainer.new()
	actions.mouse_filter = Control.MOUSE_FILTER_PASS
	actions.add_theme_constant_override("separation", 12)
	v.add_child(actions)
	rules_home_button(actions)
	versus_home_button(actions)
	share_notice_row(v)
	var cols := HBoxContainer.new()
	cols.mouse_filter = Control.MOUSE_FILTER_PASS
	cols.add_theme_constant_override("separation", 14)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_PASS
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_PASS
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	cols.add_child(right)
	section_header(left, false)
	for data in Catalog.GAMES:
		if not data.land:
			game_card(left, data, false, true)
	section_header(right, true)
	for data in Catalog.GAMES:
		if data.land:
			game_card(right, data, true, true)
	var footer := label(v, "TILTOTIL!!  1.0  ·  " + tr2("全10ステージ無料・PROでルーム対戦（QR）", "All 10 stages free · Room Mode (QR) with PRO"), 17, true)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint := label(v, tr2("下へスクロール", "Scroll down"), 16, true)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func select_game(data: Dictionary) -> void:
	finish_qa_run("left")
	selected=data
	pending_resume=false
	open_calibration(false)

# v6: how-to-play / rules entry point on the home screen.
func rules_home_button(parent: Node) -> Button:
	var b := button(parent, tr2("遊び方・ルール（全10ゲーム）", "How to play · Rules (10 games)"), open_rules_index)
	b.name = "RulesButton"
	b.custom_minimum_size.y = 52
	set_fs(b, 21)
	RichUI.decorate_button(b, Color("#7ad6ef"), false, 20)
	return b

# ---------------------------------------------------------------- v7: PRO / versus / T-set extras
func versus_home_button(parent: Node) -> Button:
	var locked := not pro_owned()
	var title := tr2("ルームモード（2人対戦・QR）", "Room Mode (2-Player Versus · QR)")
	if locked: title += "  PRO"
	var b := button(parent, title, on_versus_pressed)
	b.name = "VersusButton"
	b.custom_minimum_size.y = 54
	set_fs(b, 21)
	RichUI.decorate_button(b, Color("#ffd166"), true, 20)
	b.add_theme_color_override("font_color", Color("#fff7dd"))
	b.add_theme_color_override("font_hover_color", Color("#ffffff"))
	if locked: _attach_lock_badge(b)
	return b

func pro_banner(parent: Node) -> void:
	var l := label(parent, tr2("PRO（¥200 買い切り）でルームモード（QRコード付き2人対戦）が解放されます。", "PRO (¥200 one-time) unlocks Room Mode (2-player versus with QR codes)."), 17, true)
	l.add_theme_color_override("font_color", Color("#ffe0a0"))

func share_notice_row(parent: Node) -> void:
	last_share_notice = label(parent, "", 18)
	last_share_notice.name = "ShareNotice"
	last_share_notice.add_theme_color_override("font_color", Color("#8af5e4"))
	last_share_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	last_share_notice.visible = false

func copy_share_text(text: String, msg: String) -> void:
	last_copied = text
	DisplayServer.clipboard_set(text)
	show_share_notice(msg)

# v9: one clear feedback path for every share/copy action. The existing
# ShareNotice label (home / result) is updated when present and a short toast
# is shown on top of the current screen so the result is always visible.
func show_share_notice(msg: String) -> void:
	share_notice_msg = msg
	if is_instance_valid(last_share_notice):
		last_share_notice.text = msg
		last_share_notice.visible = not msg.is_empty()
	_show_share_toast(msg)

func _show_share_toast(msg: String) -> void:
	if not is_instance_valid(root):
		return
	share_toast_serial += 1
	if msg.is_empty():
		if is_instance_valid(share_toast):
			share_toast.visible = false
		return
	if not is_instance_valid(share_toast):
		share_toast = PanelContainer.new()
		share_toast.name = "ShareToast"
		share_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.02, 0.09, 0.14, 0.95)
		st.border_color = Color("#8af5e4")
		st.set_border_width_all(2)
		st.set_corner_radius_all(22)
		st.content_margin_left = 18.0
		st.content_margin_right = 18.0
		st.content_margin_top = 10.0
		st.content_margin_bottom = 10.0
		st.shadow_color = Color(0.0, 0.01, 0.04, 0.55)
		st.shadow_size = 12
		st.shadow_offset = Vector2(0, 4)
		share_toast.add_theme_stylebox_override("panel", st)
		root.add_child(share_toast)
		share_toast_label = Label.new()
		share_toast_label.name = "ShareToastLabel"
		share_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		share_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		share_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		share_toast_label.add_theme_font_size_override("font_size", fs(19))
		share_toast_label.add_theme_color_override("font_color", Color("#e8fbff"))
		share_toast.add_child(share_toast_label)
	share_toast_label.text = msg
	share_toast_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	var f: Font = share_toast_label.get_theme_font("font")
	var fsize: int = fs(19)
	var text_w := f.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x if f != null else 240.0
	var max_w := maxf(180.0, root.size.x - 56.0)
	var inner_max := maxf(120.0, max_w - 44.0)
	share_toast_label.custom_minimum_size.x = minf(ceilf(text_w) + 6.0, inner_max)
	if text_w > inner_max:
		share_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	share_toast.visible = true
	share_toast.z_index = 50
	share_toast.reset_size()
	await get_tree().process_frame
	if not is_instance_valid(share_toast):
		return
	var need := share_toast.get_combined_minimum_size()
	share_toast.size = need
	share_toast.position = Vector2(roundf((root.size.x - need.x) * 0.5), 86.0)
	var serial := share_toast_serial
	await get_tree().create_timer(3.0).timeout
	if serial == share_toast_serial and is_instance_valid(share_toast) and share_toast.visible:
		share_toast.visible = false

func native_share_ready() -> bool:
	return is_instance_valid(share_bridge) and share_bridge.native_ready()

# v9: share = copy + notification, plus the native iOS share sheet
# (UIActivityViewController) whenever the Swift bridge is alive. Returns the
# notice text so cooperative screens (versus result) can show the same message.
func share_text(text: String, copy_msg: String) -> String:
	last_copied = text
	share_copy_notice = copy_msg
	DisplayServer.clipboard_set(text)
	var notice := copy_msg
	if native_share_ready():
		var err: int = share_bridge.present_text(text)
		if err == OK:
			notice = tr2("共有シートを開いています…", "Opening the share sheet…")
	show_share_notice(notice)
	return notice

func _on_share_presented() -> void:
	if share_notice_msg != "" and is_instance_valid(share_toast):
		share_toast.visible = true

func _on_share_closed() -> void:
	share_notice_msg = ""
	share_toast_serial += 1
	if is_instance_valid(last_share_notice):
		last_share_notice.visible = false
	if is_instance_valid(share_toast):
		share_toast.visible = false

func _on_share_failed(_message: String) -> void:
	# Swift could not present the sheet; the clipboard copy made by share_text()
	# is still there, so show the usual copy notice again.
	if share_copy_notice != "":
		show_share_notice(share_copy_notice)

func share_app() -> void:
	var text := "TILTOTIL!! — " + tr2("スマホがそのままコントローラーになる傾けゲーム10本！ 全10ステージ無料・PROでルーム対戦（QR）つき", "10 tilt-controlled games! All 10 stages free, plus Room Mode (QR versus) with PRO.") + " " + SHARE_URL + " #TILTOTIL #TiltGame"
	share_text(text, tr2("シェア文をコピーしました（X・LINEなどに貼り付け）", "Share text copied (paste into X, LINE, etc.)"))

func share_result() -> void:
	var gname: String = Catalog.title(selected, lang())
	var score_txt: String = UI.format_score(selected.unit, last_result_score)
	var head := tr2("自己ベスト更新！", "New personal best!") if last_result_best else (tr2("クリア！", "Cleared!") if last_result_won else tr2("チャレンジ終了", "Run ended"))
	var quoted: String = ("「" + gname + "」") if lang() == "ja" else (gname + " — ")
	var text := "TILTOTIL!! " + quoted + head + " " + score_txt + " #TILTOTIL #TiltGame " + SHARE_URL
	share_text(text, tr2("結果をコピーしました（X・LINEなどに貼り付け）", "Result copied (paste into X, LINE, etc.)"))

func settings_button(parent: Node, from: String = "") -> Button:
	var b := button(parent, tr2("設定", "Settings"), open_settings_from.bind(from))
	b.name = "SettingsButton"
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.custom_minimum_size = Vector2(108, 50)
	set_fs(b, 19)
	return b

func open_settings_from(from: String = "") -> void:
	open_settings(from if from != "" else screen)

func on_versus_pressed() -> void:
	if not pro_owned():
		open_pro_modal("home")
		return
	open_versus_lobby()

func open_versus_lobby() -> void:
	if not pro_owned():
		open_pro_modal("versus")
		return
	finish_qa_run("left")
	flush_settings()
	if is_instance_valid(versus): versus.open_lobby()

func open_pro_modal(context: String = "home") -> void:
	finish_qa_run("left")
	flush_settings()
	pro_return = context
	_build_pro_modal()

func _build_pro_modal() -> void:
	screen = "pro_modal"
	var land := device_landscape()
	orient_page(land)
	page(true, Color("#ffd166"))
	var v := column()
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var back := button(head, tr2("戻る", "Back"), close_pro_modal)
	back.name = "ProBack"
	set_fs(back, 19)
	back.custom_minimum_size.y = 50
	var sb := settings_button(head, "pro_modal")
	if sb != null: sb.custom_minimum_size = Vector2(112, 50)
	var hero := RichPanel.new()
	hero.name = "ProHero"
	hero.configure(Color("#ffd166"), "gold", 0.18, 16)
	v.add_child(hero)
	var hv := VBoxContainer.new()
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hv.add_theme_constant_override("separation", 2)
	hero.add_child(hv)
	var title := label(hv, "TILTOTIL!! PRO", 40 if land else 46)
	title.name = "ProTitle"
	title.add_theme_color_override("font_color", Color("#ffe08a"))
	title.add_theme_color_override("font_shadow_color", Color(0.55, 0.30, 0.0, 0.55))
	title.add_theme_constant_override("shadow_outline_size", 6)
	var sub := label(hv, tr2("買い切り ¥200（1回のお支払いでずっと使えます）", "One-time purchase ¥200 (pay once, keep forever)"), 24)
	sub.add_theme_color_override("font_color", Color("#fff3d6"))
	var owned := pro_owned()
	var card := settings_card(v, tr2("PROで解放される特典", "PRO unlocks"), Color("#ffd166"), "gold")
	for line in [
		tr2("ルームモード（2人対戦）が解放：ルーム作成・QRコード招待・QR読み取り・ルームコード参加", "Unlocks Room Mode (2-player versus): create a room, invite by QR code, scan/enter QR, or join by room code"),
		tr2("全10ステージの1人プレイは無料で遊べます", "All 10 single-player stages are free to play"),
		tr2("買い切り・追加課金なし", "One-time purchase · no subscription"),
		tr2("購入・復元は App Store の Apple ID で安全に処理", "Purchase and restore are handled by the App Store"),
	]:
		var row := label(card, "・" + line, 21)
		row.add_theme_color_override("font_color", Color("#fff3d6"))
	var status := label(card, pro_notice_text if pro_notice_text != "" else pro_store.status_text(lang()), 22)
	status.name = "ProStatus"
	status.add_theme_color_override("font_color", Color("#8af5e4") if owned else Color("#ffe08a"))
	var buy := button(v, tr2("購入済み（PRO解放中）", "Owned (PRO active)") if owned else tr2("PROを購入（¥200）", "Buy PRO (¥200)"), on_pro_purchase)
	buy.name = "ProPurchaseButton"
	buy.disabled = owned
	RichUI.decorate_button(buy, Color("#ffd166"), true, 22)
	set_fs(buy, 25)
	buy.custom_minimum_size.y = 62
	var restore := button(v, tr2("購入を復元", "Restore purchase"), on_pro_restore)
	restore.name = "ProRestoreButton"
	RichUI.decorate_button(restore, Color("#ffd166"), false, 20)
	set_fs(restore, 22)
	label(v, tr2("購入は App Store の Apple ID で処理されます。カード情報は本アプリに保存されません。復元は同じ Apple ID で再インストールした場合に使います。", "Purchases are processed by the App Store with your Apple ID. Card details are never stored in this app. Restore works after reinstalling with the same Apple ID."), 18, true)
	if land: return
	label(v, tr2("1人プレイの全10ステージは無料で遊べます。PROでルームモード（QRコード対戦）が解放されます。", "All 10 single-player stages are free. PRO unlocks Room Mode (QR versus)."), 18, true)

func close_pro_modal() -> void:
	pro_notice_text = ""
	match pro_return:
		"versus":
			# v10: leaving the purchase modal while still unowned returns home instead of looping.
			if pro_owned(): open_versus_lobby()
			else: home()
		"settings": open_settings("settings")
		_: home()

func on_pro_purchase() -> void:
	pro_notice_text = ""
	var st: String = pro_store.purchase()
	pro_notice_text = pro_store.status_text(lang())
	if st == ProStore.S_OWNED:
		pro_notice_text = tr2("PROを購入しました。ルームモード（QRコード対戦）が解放されました！", "PRO purchased! Room Mode (QR versus) is unlocked.")
	else:
		pro_notice_text = pro_store.status_text(lang())
	_build_pro_modal()

func on_pro_restore() -> void:
	pro_notice_text = ""
	var st: String = pro_store.restore()
	if st == ProStore.S_OWNED:
		pro_notice_text = tr2("購入を復元しました。PROが解放されました！", "Purchase restored. PRO is unlocked!")
	else:
		pro_notice_text = pro_store.status_text(lang())
	_build_pro_modal()

func privacy_paragraphs() -> Array:
	return [
		tr2("TILTOTIL!! はアカウント登録を必要としません。氏名・メールアドレス・連絡先などの個人情報を収集しません。設定と最高記録は端末内にのみ保存されます。", "TILTOTIL!! does not require an account and does not collect personal information such as your name, email address or contacts. Settings and personal bests are stored on your device only."),
		tr2("2人通信対戦のときだけ、ランダムなルームコードと対戦の進行状況（スコア・状態）を外部サービス Supabase Realtime を通じて相手の端末とやり取りします。チャット機能はなく、自由な文字入力は送信されません。", "Only during 2-player versus, a random room code and match progress (score / state) are exchanged with the opponent's device through the external service Supabase Realtime. There is no chat, and no free-form text is sent."),
		tr2("PRO（¥200 買い切り）の決済は Apple App Store の StoreKit が処理します。本アプリはカード番号などの決済情報を取得・保存しません。", "The PRO purchase (¥200 one-time) is processed by Apple App Store StoreKit. This app never receives or stores card details or other payment information."),
		tr2("お問い合わせ：t.maks.ts@gmail.com", "Contact: t.maks.ts@gmail.com"),
	]

func open_privacy(from: String = "settings") -> void:
	finish_qa_run("left")
	privacy_from = from
	screen = "privacy"
	var land := device_landscape()
	orient_page(land)
	page(true, Color("#8ab8ff"))
	var v := column()
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var back := button(head, tr2("戻る", "Back"), privacy_back)
	set_fs(back, 19)
	back.custom_minimum_size.y = 50
	settings_button(head, "privacy")
	var title := label(v, tr2("プライバシーポリシー", "Privacy Policy"), 34 if land else 38)
	title.name = "PrivacyTitle"
	title.add_theme_color_override("font_color", Color("#b9d4ff"))
	var heads := [tr2("収集する情報","Information we collect"), tr2("2人通信対戦について","About 2-player versus"), tr2("購入について","Purchases"), tr2("お問い合わせ","Contact")]
	var paras := privacy_paragraphs()
	for i in paras.size():
		var box := settings_card(v, heads[i], Color("#8ab8ff"))
		label(box, paras[i], 21)
	var link_box := settings_card(v, tr2("外部ページ（同じ内容）", "External page (same content)"), Color("#8ab8ff"))
	var url_lbl := label(link_box, PRIVACY_URL, 18, true)
	url_lbl.name = "PrivacyUrl"
	var ext := button(link_box, tr2("外部ページを開く", "Open external page"), open_privacy_external)
	ext.name = "PrivacyExternalButton"
	set_fs(ext, 20)
	app_contact_row(v)
	button(v, tr2("戻る", "Back"), privacy_back)

func open_privacy_external() -> void:
	last_copied = PRIVACY_URL
	DisplayServer.clipboard_set(PRIVACY_URL)
	if not desktop:
		OS.shell_open(PRIVACY_URL)

func privacy_back() -> void:
	match privacy_from:
		"settings": open_settings("home")
		_: home()

func app_contact_row(v: Node) -> void:
	var box := settings_card(v, tr2("お問い合わせ", "Contact"), Color("#8ab8ff"))
	var btn := button(box, "t.maks.ts@gmail.com", contact_action)
	btn.name = "ContactButton"
	set_fs(btn, 22)
	label(box, tr2("タップでメールアドレスをコピーし、メールアプリを開きます。", "Tap to copy the email address and open your mail app."), 18, true)
	last_contact_notice = label(box, "", 18)
	last_contact_notice.add_theme_color_override("font_color", Color("#8af5e4"))
	last_contact_notice.visible = false

func contact_action() -> void:
	last_copied = CONTACT_EMAIL
	DisplayServer.clipboard_set(CONTACT_EMAIL)
	if is_instance_valid(last_contact_notice):
		last_contact_notice.text = tr2("コピーしました：t.maks.ts@gmail.com", "Copied: t.maks.ts@gmail.com")
		last_contact_notice.visible = true
	if not desktop:
		OS.shell_open("mailto:" + CONTACT_EMAIL)

func show_opening() -> void:
	finish_qa_run("left")
	flush_settings()
	screen = "opening"
	opening_elapsed = 0.0
	clear_stage()
	page(true, ACCENT_PORTRAIT)
	var v := column(false)
	var spacer_top := Control.new()
	spacer_top.custom_minimum_size.y = 70 if bool(settings.values.get("effects", true)) else 30
	v.add_child(spacer_top)
	var logo_mark := TiltIcon.new()
	logo_mark.label_hold = true
	logo_mark.configure("xy", ACCENT_PORTRAIT)
	logo_mark.custom_minimum_size = Vector2(110, 76)
	logo_mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(logo_mark)
	var title := label(v, "TILTOTIL!!", 60)
	title.name = "OpeningTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color("#f2feff"))
	title.add_theme_constant_override("outline_size", 8)
	title.add_theme_color_override("font_outline_color", Color(0.25, 0.85, 0.85, 0.55))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	title.add_theme_constant_override("shadow_offset_y", 5)
	var subtitle := label(v, tr2("スマホが、そのままコントローラーになる。", "Your phone is the controller."), 24)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_color", Color("#d9f6fb"))
	var ocard := RichPanel.new()
	ocard.configure(ACCENT_PORTRAIT, "hero", 0.16, 12)
	v.add_child(ocard)
	var omsg := label(ocard, tr2("傾けて遊ぶ 10 ゲーム", "10 games, tilt to play"), 22)
	omsg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	omsg.add_theme_color_override("font_color", Color("#aef7ea"))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)
	if bool(settings.values.get("effects", true)):
		var tween := root.create_tween()
		title.modulate = Color(1, 1, 1, 0)
		subtitle.modulate = Color(1, 1, 1, 0)
		title.scale = Vector2(0.86, 0.86)
		tween.tween_property(title, "modulate", Color(1, 1, 1, 1), 0.55)
		tween.parallel().tween_property(title, "scale", Vector2(1, 1), 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(subtitle, "modulate", Color(1, 1, 1, 1), 0.45)
	var skip := button(v, tr2("タップしてスタート", "Tap to start"), opening_finish)
	skip.name = "OpeningSkip"
	RichUI.decorate_button(skip, Color("#35e0c4"), true, 22)
	set_fs(skip, 24)
	skip.custom_minimum_size.y = 60
	var ver := label(v, "TILTOTIL!!  1.0", 16, true)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func opening_seconds() -> float:
	return 2.2 if bool(settings.values.get("effects", true)) else 0.25

func opening_finish() -> void:
	if screen != "opening": return
	home()

func open_versus_prestart(game_id: String, seed_value: int) -> void:
	var g: Dictionary = {}
	for item in CatalogRef.GAMES:
		if String(item.id) == game_id:
			g = item
			break
	if g.is_empty(): return
	selected = g
	versus_active = true
	pending_maze_seed = -1
	if game_id == "maze":
		pending_maze_seed = MazeLayout.COURSE_SEEDS[absi(seed_value) % MazeLayout.COURSE_COUNT]
	open_calibration(false)

func try_versus_autostart() -> void:
	if not versus_active or not is_instance_valid(versus) or versus.session == null: return
	if screen != "calibrate": return
	if versus.session.phase != "playing": return
	if start_ready and motion.calibrated and motion.healthy and orientation_matches():
		start_game()

func open_calibration(resume: bool) -> void:
	pending_resume=resume
	screen="calibrate"
	start_ready=false
	if not resume:
		clear_stage()
	orient(selected.land)
	if not versus_active: pending_maze_seed = -1
	sound.prepare_game(selected.id,settings.values)
	motion.reset()
	motion.sensitivity=settings.values.sensitivity
	motion.set_maze_profile(selected.id=="maze")
	motion.set_bird_profile(selected.id=="bird")
	motion.invert_x=settings.values.invert_x
	motion.invert_y=settings.values.invert_y
	# Apply fitted axes only in the isolated device QA build. Product defaults remain unchanged.
	motion.axis_mode=profile_for(selected.land)
	page(true, Color(selected.color))
	var v := column(true, 8 if selected.land else 12)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var device := TiltIcon.new()
	device.label_hold = true
	device.configure("y" if selected.land else "x", Color(selected.color))
	device.custom_minimum_size = Vector2(54, 44)
	head.add_child(device)
	var badge := label(head, tr2("横画面のゲーム", "Landscape game") if selected.land else tr2("縦画面のゲーム", "Portrait game"), 20)
	badge.add_theme_color_override("font_color", Color(selected.color).lightened(0.35))
	badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# v6: one tap opens this game's full rules; the short version is shown below.
	var rules_btn := button(head, tr2("？ ルール", "? Rules"), open_rules.bind(selected, "calibrate"))
	rules_btn.name = "CalibrateRulesButton"
	rules_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	rules_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rules_btn.custom_minimum_size = Vector2(118, 46)
	set_fs(rules_btn, 19)
	var cal_settings := settings_button(head, "calibrate")
	cal_settings.custom_minimum_size = Vector2(96, 46)
	cal_settings.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	set_fs(cal_settings, 18)
	var title := label(v, Catalog.title(selected, lang()), 34 if selected.land else 36)
	title.add_theme_color_override("font_color", Color(selected.color).lightened(0.42))
	label(v, Catalog.desc(selected, lang()), 21 if selected.land else 23, true)
	var hint := TiltGuide.new()
	hint.setup(String(selected.guide_ja), String(selected.guide_en), lang(), selected.axes, Color(selected.color).lightened(0.18), theme.default_font)
	v.add_child(hint)
	label(v, tr2("操作：スマホを前後左右に傾けるだけ。プレイ中のタップ操作はありません。", "Control only by tilting the phone. No taps during play."), 19 if selected.land else 21)
	label(v, tr2("安全な場所で楽に持ち、静止してください。", "Hold the phone comfortably while staying still."), 19 if selected.land else 21, true)
	# v6: the short rule card. Portrait shows it above the start row; landscape
	# places it below the buttons so "タップして開始" never falls below the fold.
	if not selected.land:
		rules_short_card(v, selected)
	status=label(v,tr2("センサー準備中","Preparing sensors"),24)
	status.add_theme_color_override("font_color", Color("#e8fbff"))
	meter=ProgressBar.new()
	meter.custom_minimum_size.y=26
	meter.show_percentage=false
	v.add_child(meter)
	var go := button(v,tr2("タップして開始","Tap to start"),start_game)
	go.name="Start"
	go.disabled=true
	go.custom_minimum_size.y = 54 if selected.land else 62
	var start_style := StyleBoxFlat.new()
	start_style.bg_color = Color(0.10, 0.42, 0.38, 0.95)
	start_style.border_color = Color("#8af5e4")
	start_style.set_border_width_all(2)
	start_style.set_corner_radius_all(20)
	start_style.content_margin_top = 14
	start_style.content_margin_bottom = 14
	start_style.shadow_color = Color(0.0, 0.03, 0.06, 0.45)
	start_style.shadow_size = 10
	start_style.shadow_offset = Vector2(0, 4)
	go.add_theme_stylebox_override("normal", start_style)
	go.add_theme_stylebox_override("hover", start_style)
	go.add_theme_stylebox_override("pressed", start_style)
	set_fs(go, 25)
	var start_decor: Button = go
	RichUI.decorate_button(start_decor, Color("#35e0c4"), true, 22)
	button(v,tr2("ゲーム選択へ","Game selection"),home)
	if selected.land:
		rules_short_card(v, selected)
	if desktop:
		status.text=tr2("実機のモーションセンサーが必要です。","A physical motion sensor is required.")

func set_ready(is_ready: bool) -> void:
	if start_ready==is_ready:return
	start_ready=is_ready
	var b := root.find_child("Start",true,false) as Button
	if b: b.disabled=not is_ready

func apply_screen_orientation() -> void:
	# Screen-relative axes: portrait uses device X, landscape uses device Y so a
	# landscape tilt left/right never maps to forward/back.
	if desktop:
		motion.set_screen_orientation(DisplayServer.SCREEN_PORTRAIT)
		return
	motion.set_screen_orientation(DisplayServer.screen_get_orientation())

func sample_motion(dt: float) -> void:
	# Godot/mobile sensor values, fed to the same pure filter tested off-device.
	motion.feed(Input.get_gravity(),Input.get_accelerometer(),Input.get_gyroscope(),dt)

func _process(dt: float) -> void:
	if shutting_down:return
	if focused and is_instance_valid(versus):
		versus.poll(dt)
	if settings_dirty:
		settings_save_wait-=dt
		if settings_save_wait<=0: flush_settings()
	if focused and screen=="play":
		var now:=Time.get_ticks_usec()
		var interval:=float(now-frame_tick_us)/1000000.0 if frame_tick_us>0 and now>frame_tick_us else 0.0
		frame_tick_us=now
		if not desktop and interval>0:quality_policy.observe(interval)
		if is_instance_valid(qa):
			qa.tick(now)
			monitor_wait+=maxf(0.0,interval)
			if monitor_wait>=0.5:
				monitor_wait=0.0
				qa.monitor(Performance.get_monitor(Performance.MEMORY_STATIC),Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	else:frame_tick_us=0

func _physics_process(dt: float) -> void:
	if not focused or shutting_down: return
	if screen=="opening":
		opening_elapsed += dt
		if opening_elapsed >= opening_seconds(): opening_finish()
		return
	if screen=="qa_axis":
		update_axis_qa(dt)
		return
	if screen=="calibrate":
		orientation_wait=maxf(0.0,orientation_wait-dt)
		if orientation_wait>0: return
		if not orientation_matches():
			status.text=tr2("指定の画面方向にしてください","Rotate to the requested screen orientation")
			motion.reset()
			meter.value=0
			set_ready(false)
			return
		apply_screen_orientation()
		sample_motion(dt)
		var msg:=tr2("基準位置 OK","Neutral position ready") if motion.calibrated and motion.healthy else (tr2("静止して調整中…","Hold still to calibrate…") if motion.healthy else tr2("センサーを検出できません","No motion sensor detected"))
		if versus_active and is_instance_valid(versus) and versus.session != null:
			if versus.session.phase == "countdown":
				msg = tr2("対戦カウントダウン ", "Versus countdown ") + str(maxi(1, int(ceil(versus.session.countdown)))) + "…"
			elif versus.session.phase == "playing":
				msg = tr2("対戦スタート！", "Versus: GO!") if not (motion.calibrated and motion.healthy) else msg
		if status.text!=msg:status.text=msg
		meter.value=motion.progress()*100.0
		set_ready(motion.calibrated and motion.healthy)
		if versus_active and is_instance_valid(versus) and versus.session != null and versus.session.phase == "playing":
			try_versus_autostart()
	elif screen=="play":
		if not orientation_matches():
			pause_game()
			return
		apply_screen_orientation()
		sample_motion(dt)
		if is_instance_valid(qa):qa.sensor(motion.source)
		if not motion.healthy or not motion.calibrated:
			pause_game()
			return
		stage.advance(dt,motion.output)
		sound.dispatch_events(stage.drain_events(),settings.values)
		if stage.flight_sim!=null and not stage.flight_sim.terminal:
			var f=stage.flight_sim
			sound.update_flight_bed(f.kind,f.speed,f.chute,settings.values)
		elif stage.maze_visual!=null and not stage.done:
			sound.update_maze_bed(stage.maze_visual.ball.rolling_speed,settings.values)
		else:sound.stop_flight_bed()
		hud_wait-=dt
		if hud_wait<=0:
			hud_wait=0.10
			update_hud()
		if stage.result_ready(): show_result()

func start_game() -> void:
	if screen!="calibrate" or not start_ready or not focused or not motion.calibrated or not motion.healthy or not orientation_matches(): return
	screen="play"
	frame_tick_us=0
	hud_wait=0.0
	if not pending_resume:
		live_coach.reset()
		var started:=Time.get_ticks_usec()
		session_counter+=1
		stage=Stage.new()
		add_child(stage)
		active_quality=quality_policy.begin(selected.id,settings.values.quality)
		var seed_value:=Time.get_ticks_msec()+session_counter
		if String(selected.id)=="maze":
			# v8: every run uses a vetted course; never the same course twice in a row.
			seed_value = pending_maze_seed if (versus_active and pending_maze_seed>=0) else MazeLayout.next_course_seed()
		stage.setup(selected,active_quality,seed_value)
		stage.set_effects_enabled(bool(settings.values.get("effects", true)))
		get_viewport().msaa_3d = Viewport.MSAA_4X if active_quality=="high" else Viewport.MSAA_2X if active_quality=="medium" else Viewport.MSAA_DISABLED
		if is_instance_valid(qa):
			qa.begin(selected.id,active_quality,selected.land,float(Time.get_ticks_usec()-started)/1000.0,motion.axis_mode)
			audio_sfx_before=sound.effect_count
			audio_haptic_before=sound.haptic_count
			monitor_wait=0.0
	elif is_instance_valid(qa):qa.reset_clock()
	pending_resume=false
	stage.visible=true
	stage.camera.current=true
	stage.set_active(true)
	var accent := Color(selected.color)
	page(false, accent)
	var margin := safe_margin()
	var layout := VBoxContainer.new()
	layout.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 0)
	margin.add_child(layout)
	var top := HBoxContainer.new()
	top.mouse_filter=Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 14)
	layout.add_child(top)
	var hc := RichPanel.new()
	hc.name = "HudCard"
	hc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hc.configure(accent, "hud", 0.14, 15)
	hc.custom_minimum_size.x = 284
	hud_card = hc
	top.add_child(hc)
	var stats:=VBoxContainer.new()
	stats.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stats.add_theme_constant_override("separation",4)
	hc.add_child(stats)
	hud=label(stats,"",25)
	hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud_detail=label(stats,"",18,true)
	hud_detail.mouse_filter=Control.MOUSE_FILTER_IGNORE
	time_bar=ProgressBar.new()
	time_bar.custom_minimum_size.y=10
	time_bar.show_percentage=false
	time_bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	time_bar.add_theme_stylebox_override("background", _mini_bar_style(Color(1,1,1,0.16)))
	time_bar.add_theme_stylebox_override("fill", _mini_bar_style(accent.lightened(0.28)))
	stats.add_child(time_bar)
	# v9: stability meter, its own panel separate from the HUD time bar.
	# Landscape puts it beside the HUD card; portrait puts it underneath.
	# Gravity Maze has no balance/risk gauge (the ball itself shows tilt), so
	# it keeps the clean HUD only.
	stability_meter = null
	if selected.id != "maze":
		var sm := StabilityMeter.new()
		sm.name = "StabilityMeter"
		sm.setup(accent, fs(15), fs(17), maxi(11, roundi(13.0 * text_scale())))
		sm.set_labels(tr2("安定メーター", "Stability"), [tr2("安全", "Safe"), tr2("注意", "Caution"), tr2("危険", "Danger")])
		sm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sm.size_flags_stretch_ratio = 1.8
		if selected.land:
			sm.custom_minimum_size.x = 240
			top.add_child(sm)
		else:
			layout.add_child(sm)
		stability_meter = sm
	var spacer := Control.new()
	spacer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	# v5: the in-play guidance is only the frameless 3D arrow floating in the
	# play view (stage.guide3d). The old framed "実況ガイド" card is gone.
	guide = null
	# v4: always-available stop/pause button, top-right, clear of HUD.
	top.add_child(make_pause_button(accent))
	if versus_active and is_instance_valid(versus) and versus.session != null:
		var vbar := RichPanel.new()
		vbar.name = "VersusBar"
		vbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbar.configure(Color("#ffd166"), "gold", 0.14, 10)
		versus_bar = vbar
		layout.add_child(vbar)
		var vbox := VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override("separation", 4)
		vbar.add_child(vbox)
		versus_bar_label = label(vbox, "", 18)
		versus_bar_label.name = "VersusBarLabel"
		versus_bar_label.add_theme_color_override("font_color", Color("#fff0c2"))
		versus_bar_progress = ProgressBar.new()
		versus_bar_progress.name = "VersusBarProgress"
		versus_bar_progress.custom_minimum_size.y = 8
		versus_bar_progress.show_percentage = false
		versus_bar_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
		versus_bar_progress.add_theme_stylebox_override("background", _mini_bar_style(Color(1, 1, 1, 0.14)))
		versus_bar_progress.add_theme_stylebox_override("fill", _mini_bar_style(Color("#ffd166")))
		vbox.add_child(versus_bar_progress)
	update_hud()

func make_pause_button(accent: Color) -> Button:
	# Opens the pause screen (resume / restart / home) instead of quitting at
	# once, so a single stray tap can never throw away a run.
	var b := Button.new()
	b.name = "PauseButton"
	b.text = tr2("一時停止","Pause")
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.custom_minimum_size = Vector2(106, 54) if settings.values.language=="ja" else Vector2(100, 54)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	set_fs(b, 20)
	RichUI.decorate_button(b, accent, false, 18)
	b.pressed.connect(pause_game)
	return b

func _hud_style(accent: Color) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.035, 0.085, 0.13, 0.84)
	st.border_color = Color(accent.r, accent.g, accent.b, 0.6)
	st.set_border_width_all(1)
	st.set_corner_radius_all(20)
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	st.shadow_color = Color(0.0, 0.02, 0.05, 0.45)
	st.shadow_size = 10
	st.shadow_offset = Vector2(0, 4)
	return st

func _mini_bar_style(color: Color) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = color
	st.set_corner_radius_all(4)
	return st

func stability_danger() -> float:
	# v9: 0 = stable ... 1 = about to fail, for the in-play stability meter.
	# Returns -1 for games without a balance/precision state (gravity maze).
	if not is_instance_valid(stage):
		return -1.0
	if stage.balance_sim != null:
		var b = stage.balance_sim
		match selected.id:
			"log":
				# Rider offset from the log centre + imminent fall (fall_timer).
				return clampf(maxf(b.danger, b.fall_timer / 0.14), 0.0, 1.0)
			"glass":
				return clampf(maxf(b.danger, b.spill * 0.85), 0.0, 1.0)
			"pan":
				if b.airborne:
					var rel := Vector2(b.food.x - b.pan_offset.x, b.food.z - b.pan_offset.y)
					return clampf(maxf(b.danger, rel.length() / 1.25), 0.0, 1.0)
				return clampf(b.danger, 0.0, 1.0)
			"tower":
				return clampf(b.danger, 0.0, 1.0)
	if stage.glide_sim != null:
		return clampf(stage.glide_sim.danger, 0.0, 1.0)
	if stage.flight_sim != null:
		var f = stage.flight_sim
		var d := clampf(f.danger, 0.0, 1.0)
		if selected.id == "sky" and f.chute:
			# Landing zone alignment once the canopy is open.
			var err := Vector2(f.pos.x, f.pos.z).distance_to(f.landing_target)
			d = maxf(d, clampf((err - 3.0) / 22.0, 0.0, 1.0))
		return d
	return -1.0

func update_hud() -> void:
	if not is_instance_valid(hud) or not is_instance_valid(stage): return
	var metric: String=UI.format_score(selected.unit,stage.score,false)
	if selected.unit=="maze": metric=tr2("ゴールへ","Reach goal")
	var first:=metric+"   /   "+str(maxi(0,int(ceil(stage.DURATION-stage.time))))+"s"
	var detail:=""
	var feedback:String=stage.feedback_key()
	match feedback:
		"flight": detail=tr2("空中","In air")
		"ready": detail=tr2("返せる","Ready")
		"release": detail=tr2("水平に","Level")
		"risk": detail=tr2("バランス注意","Balance")
		"spill": detail=tr2("こぼれている","Spilling")
		"wave_edge": detail=tr2("波の端に注意","Wave edge")
		"piste_edge": detail=tr2("コース外注意","Piste edge")
		"air_edge": detail=tr2("飛行範囲注意","Flight boundary")
		"chute": detail=tr2("パラシュート","Parachute")
		"maze_clear": detail=tr2("クリア！","Complete!")
		"maze_fall": detail=tr2("落下！","Falling!")
		"failed": detail=tr2("終了","Run ended")
	var extra:=""
	if stage.glide_sim!=null:
		extra="%.0f km/h"%(stage.glide_sim.speed*3.6)
	if stage.flight_sim!=null:
		var f=stage.flight_sim
		if selected.id=="space": extra="%.0f km/h"%(f.speed*3.6)
		else: extra=tr2("高度","Alt")+" %.0f m"%maxf(0,f.altitude())
	if not extra.is_empty(): detail+=("  ·  " if not detail.is_empty() else "")+extra
	if hud.text!=first: hud.text=first
	if hud_detail.text!=detail: hud_detail.text=detail
	hud_detail.visible=not detail.is_empty()
	if is_instance_valid(time_bar):
		time_bar.value = clampf((stage.DURATION - stage.time) / stage.DURATION * 100.0, 0.0, 100.0)
	if is_instance_valid(stability_meter):
		var d := stability_danger()
		if d >= 0.0:
			stability_meter.set_danger(d)
	if is_instance_valid(stage) and is_instance_valid(stage.guide3d):
		var cue:=live_coach.update(stage)
		var physical:=LiveCoach.physical_command(cue.command,motion.invert_x,motion.invert_y)
		var tilt_vec:=LiveCoach.physical_command(motion.output,motion.invert_x,motion.invert_y)
		# v6: hint switch (Settings) and arrow language follow the saved settings.
		stage.set_guide_options(lang()=="en",bool(settings.values.hints))
		stage.set_guide_language(lang())
		stage.set_guide_state(physical,int(cue.get("level",0)),tilt_vec,String(cue.get("phase","run")))
	if versus_active and is_instance_valid(versus) and versus.session != null:
		var vs = versus.session
		if vs.phase == "playing" or vs.phase == "result":
			var vstate := "cleared" if stage.success else ("ended" if stage.done else "playing")
			if vs.phase == "playing":
				vs.set_self_progress(stage.score, stage.time, clampf(stage.time / stage.DURATION, 0.0, 1.0), stage.done, stage.success, vstate)
			if is_instance_valid(versus_bar_label):
				versus_bar_label.text = versus.bar_text(selected)
			if is_instance_valid(versus_bar_progress):
				versus_bar_progress.value = versus.bar_progress(selected)

func hide_world() -> void:
	if is_instance_valid(stage):
		stage.set_active(false)
		stage.visible=false
		stage.camera.current=false

func pause_game() -> void:
	if screen!="play": return
	frame_tick_us=0
	if is_instance_valid(qa):qa.pause()
	sound.stop_flight_bed()
	hide_world()
	sound.stop_transient()
	motion.reset()
	show_pause_menu()

func show_pause_menu() -> void:
	# Shared by pause_game() and by returning from the rules page.
	screen="pause"
	page(true, Color(selected.color))
	var v := column()
	var hero := RichPanel.new()
	hero.configure(Color(selected.color), "hero", 0.15, 16)
	v.add_child(hero)
	var hb := VBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 4)
	hero.add_child(hb)
	var ptitle := label(hb,tr2("一時停止","Paused"),36)
	ptitle.add_theme_color_override("font_color", Color("#f4feff"))
	ptitle.add_theme_constant_override("outline_size", 4)
	ptitle.add_theme_color_override("font_outline_color", Color(Color(selected.color).r, Color(selected.color).g, Color(selected.color).b, 0.55))
	label(hb,tr2("再開時は基準位置をもう一度調整します。","Recalibrate before resuming."),22,true)
	var resume := button(v,tr2("再開する","Resume"),open_calibration.bind(true))
	resume.name = "PauseResume"
	RichUI.decorate_button(resume, Color("#35e0c4"), true, 22)
	set_fs(resume, 25)
	button(v,tr2("リスタート","Restart"),open_calibration.bind(false))
	button(v,tr2("遊び方・ルール","How to play · Rules"),open_rules.bind(selected,"pause"))
	button(v,tr2("ゲーム選択へ","Game selection"),home)
	settings_button(v, "pause")

# ---------------------------------------------------------------- v6: rules
# Per-game rules: a short card before the run (goal / clear / fail) and a full
# page (goal / how / clear / fail) reachable from home, pause and calibration.
func rule_title(key: String) -> String:
	match key:
		"goal": return tr2("目的","GOAL")
		"how": return tr2("操作","HOW TO PLAY")
		"win": return tr2("クリア条件","CLEAR")
		_: return tr2("失敗条件","FAIL")

func rule_text(data: Dictionary, key: String) -> String:
	return Catalog.rule(data, key, lang())

func rules_short_card(parent: Node, data: Dictionary) -> PanelContainer:
	var panel := RichPanel.new()
	panel.name = "RuleShortCard"
	panel.configure(Color(data.color), "glass", 0.11, 12)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var head := label(box, tr2("あそびかた", "How to play"), 20)
	head.add_theme_color_override("font_color", Color(data.color).lightened(0.38))
	for key in ["goal", "win", "lose"]:
		var row := label(box, rule_title(key) + tr2("：", ": ") + rule_text(data, key), 18)
		row.add_theme_color_override("font_color", Color("#e3f2f8"))
	return panel

func open_rules_index() -> void:
	finish_qa_run("left")
	screen = "rules_index"
	var land := device_landscape()
	orient_page(land)
	page(true, ACCENT_LANDSCAPE if land else ACCENT_PORTRAIT)
	var v := column()
	var title := label(v, tr2("遊び方・ルール","How to play · Rules"), 34 if land else 38)
	title.add_theme_color_override("font_color", (ACCENT_LANDSCAPE if land else ACCENT_PORTRAIT).lightened(0.28))
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 10)
	v.add_child(top_row)
	var back_btn := button(top_row, tr2("戻る","Back"), home)
	back_btn.name = "RulesBack"
	set_fs(back_btn, 21)
	var sb := settings_button(top_row, "rules_index")
	if sb != null: sb.custom_minimum_size = Vector2(112, 50)
	label(v, tr2("ゲームを選ぶと、目的・操作・クリア条件・失敗条件を確認できます。","Choose a game to see its goal, controls, clear and fail conditions."), 19, true)
	var versus_rule_btn := button(v, tr2("2人対戦の遊び方（QR・ルーム対戦）", "2-Player Versus · How to play (QR / Room)"), open_versus_rules.bind("index"))
	versus_rule_btn.name = "VersusRulesIndexButton"
	set_fs(versus_rule_btn, 20)
	versus_rule_btn.add_theme_color_override("font_color", Color("#ffe08a"))
	for data in Catalog.GAMES:
		var b := button(v, Catalog.title(data, lang()) + "\n" + Catalog.desc(data, lang()), open_rules.bind(data, "index"))
		b.add_theme_color_override("font_color", Color(data.color).lightened(0.42))
		b.add_theme_stylebox_override("normal", card_style(Color(data.color), "normal"))
		b.add_theme_stylebox_override("hover", card_style(Color(data.color), "hover"))
		b.add_theme_stylebox_override("pressed", card_style(Color(data.color), "pressed"))
		b.add_theme_stylebox_override("focus", card_style(Color(data.color), "normal"))
		set_fs(b, 20)
		b.custom_minimum_size.y = 78 if land else 88

func open_rules(data: Dictionary, from: String = "index") -> void:
	finish_qa_run("left")
	rules_from = from
	screen = "rules"
	var land: bool = device_landscape() if from == "index" else bool(data.get("land", false))
	if from == "index": orient_page(land)
	else: orient(land)
	page(true, Color(data.color))
	var v := column()
	var back_label := tr2("戻る","Back")
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 10)
	v.add_child(top_row)
	var back_btn := button(top_row, back_label, rules_back)
	set_fs(back_btn, 21)
	var sb := settings_button(top_row, "rules")
	if sb != null: sb.custom_minimum_size = Vector2(112, 50)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var mark := TiltIcon.new()
	mark.label_hold = true
	mark.configure("y" if land else "x", Color(data.color).lightened(0.2))
	mark.custom_minimum_size = Vector2(54, 44)
	head.add_child(mark)
	var title := label(head, tr2("遊び方・ルール","How to play · Rules"), 22 if land else 24)
	title.add_theme_color_override("font_color", Color(data.color).lightened(0.35))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var gname := label(v, Catalog.title(data, lang()), 32 if land else 36)
	gname.add_theme_color_override("font_color", Color(data.color).lightened(0.42))
	label(v, Catalog.desc(data, lang()), 20 if land else 22, true)
	for key in ["goal", "how", "win", "lose"]:
		var box := settings_card(v, rule_title(key), Color(data.color))
		var body := label(box, rule_text(data, key), 21 if land else 23)
		body.name = "RuleText_" + key
	button(v, back_label, rules_back)

func rules_back() -> void:
	match rules_from:
		"calibrate": open_calibration(false)
		"pause": show_pause_menu()
		_: open_rules_index()

var versus_rules_from := "versus"

func open_versus_rules(from: String = "versus") -> void:
	finish_qa_run("left")
	versus_rules_from = from
	screen = "versus_rules"
	var land := device_landscape()
	orient_page(land)
	page(true, Color("#ffd166"))
	var v := column()
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 10)
	v.add_child(top_row)
	var back_btn := button(top_row, tr2("戻る", "Back"), versus_rules_back)
	back_btn.name = "VersusRulesBack"
	set_fs(back_btn, 21)
	var sb := settings_button(top_row, "rules")
	if sb != null: sb.custom_minimum_size = Vector2(112, 50)
	var title := label(v, tr2("2人対戦の遊び方・ルール", "2-Player Versus · How to play"), 32 if land else 36)
	title.add_theme_color_override("font_color", Color("#ffe08a"))
	var sections := [
		tr2("準備", "Setup") + "：" + tr2("ホストが「ルームを作成」または「ルームを作成してQRを表示」を押し、相手が「QRを読み取る・コード入力」または「ルームコードで参加」から6文字のルームコード（またはQRの内容）を入力します。", "The host taps Create room (or Create room & show QR). The other player uses Scan QR / enter code or Join with room code and enters the 6-character code (or the QR text)."),
		tr2("種目選択", "Game choice") + "：" + tr2("2台がつながったら、ホストが全10ゲームから対戦種目を選びます。両者は同じ種目・同じコースで対戦します。", "Once both phones are connected, the host chooses the event from all 10 games. Both play the same game and course."),
		tr2("準備完了とスタート", "Ready & start") + "：" + tr2("お互いに「準備完了」を押すと、3・2・1のカウントダウンで同時にスタートします。", "When both players tap Ready, a 3-2-1 countdown starts the game on both phones at the same time."),
		tr2("対戦中の表示", "In-play bar") + "：" + tr2("画面上部の対戦バーに、あなたと相手の進行度（スコア・生存時間・ゴール距離・状態）が表示されます。", "The versus bar at the top shows both players' progress (score, survival time, distance to goal, state)."),
		tr2("勝敗", "Winner") + "：" + tr2("先にクリアした方、またはスコアが高い方の勝ちです。同点は引き分け。相手が退出した場合は不戦勝になります。", "A cleared run beats an uncleared run; otherwise the higher score wins. Equal scores are a draw. If your opponent leaves, you win by forfeit."),
		tr2("再戦", "Rematch") + "：" + tr2("リザルト画面で両者が「再戦」を押すと、新しいコースで再戦できます。", "Both players tap Rematch on the result screen to play again on a new course."),
		tr2("必要なもの", "Requirements") + "：" + tr2("ルームモード（2人対戦）はPRO（¥200 買い切り）で解放されます。通信は Supabase Realtime を使用します（同じWi-Fiは不要）。", "Room Mode (2-player versus) is unlocked with PRO (¥200 one-time). Uses Supabase Realtime for connection (no shared Wi-Fi needed)."),
	]
	var box := settings_card(v, tr2("ルール", "Rules"), Color("#ffd166"))
	for line in sections:
		label(box, line, 20 if land else 21)
	button(v, tr2("戻る", "Back"), versus_rules_back)
	if from == "versus":
		label(v, tr2("PRO（¥200 買い切り）でルームモード（QRコード対戦）が解放されます。", "Room Mode (QR versus) is unlocked with PRO (¥200 one-time)."), 17, true)

func versus_rules_back() -> void:
	if versus_rules_from == "versus" and is_instance_valid(versus) and pro_owned():
		open_versus_lobby()
	else:
		open_rules_index()

func update_focus() -> void:
	var now:=app_active and window_focused
	if focused==now: return
	focused=now
	if is_instance_valid(sound): sound.set_suspended(not focused,settings.values)
	if not focused:
		flush_settings()
		if screen=="play" and is_instance_valid(stage): pause_game()
		elif screen=="calibrate":
			motion.reset()
			set_ready(false)
		elif screen=="qa_axis":
			reset_axis_qa()
			qa_status.text=tr2("中断しました。静止して調整してください。","Interrupted. Hold still to recalibrate.")
	elif screen=="calibrate":
		orient(selected.land)
		motion.reset()
		set_ready(false)
	elif screen=="qa_axis":
		orient(qa_land)
		reset_axis_qa()
	refresh_safe_area.call_deferred()

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		window_focused=false
		update_focus()
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:
		window_focused=true
		update_focus()
	elif what==NOTIFICATION_APPLICATION_PAUSED:
		app_active=false
		update_focus()
	elif what==NOTIFICATION_APPLICATION_RESUMED:
		app_active=true
		update_focus()
	elif what==NOTIFICATION_WM_CLOSE_REQUEST and desktop and is_instance_valid(sound):
		shutdown()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST:
		if screen=="play": pause_game()
		elif screen!="home" and is_instance_valid(ui): home()

func show_result() -> void:
	finish_qa_run("success" if stage.success else "ended")
	sound.stop_flight_bed()
	quality_policy.finish()
	hide_world()
	screen="result"
	var score: float=stage.score
	# Carrying a glass ranks completed runs only; otherwise a deliberate early fail could rank.
	var eligible: bool = selected.id!="glass" or stage.success
	var wants_record: bool=eligible and score>float(settings.records.get(selected.id,0.0))
	var best: bool=settings.record(selected.id,score) if eligible else false
	sound.cue(settings.values)
	last_result_score = score
	last_result_won = stage.success
	last_result_best = best
	if versus_active and is_instance_valid(versus) and versus.session != null:
		versus.last_self_result = {"score": score, "won": stage.success, "time": stage.time}
		versus.last_award_record = best
		versus.session.finish_self({"score": score, "won": stage.success, "time": stage.time})
		if versus.session.phase == "result":
			versus.show_result()
		else:
			screen = "versus_wait"
			versus.show_wait()
		return
	page(true, Color(selected.color))
	if stage.success and bool(settings.values.get("effects", true)):
		var fx := CelebrateFx.new()
		fx.accent = Color(selected.color)
		fx.accent2 = Color("#ffd166")
		root.add_child(fx)
		root.move_child(fx, 1)
	var v := column()
	var hero := RichPanel.new()
	hero.name = "ResultHero"
	hero.configure(Color(selected.color), "hero", 0.16, 18)
	v.add_child(hero)
	var hb := VBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 4)
	hero.add_child(hb)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(head)
	var mark := TiltIcon.new()
	mark.label_hold = true
	mark.configure("y" if selected.land else "x", Color(selected.color).lightened(0.25))
	mark.custom_minimum_size = Vector2(56, 46)
	head.add_child(mark)
	var headline := label(head, tr2("クリア！","Complete!") if stage.success else tr2("チャレンジ終了","Run ended"), 38 if stage.success else 34)
	headline.add_theme_color_override("font_color", Color("#f6feff"))
	headline.add_theme_constant_override("outline_size", 6)
	headline.add_theme_color_override("font_outline_color", Color(Color(selected.color).r, Color(selected.color).g, Color(selected.color).b, 0.65))
	headline.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	headline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	headline.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var card := RichPanel.new()
	card.name = "ResultScoreCard"
	card.configure(Color(selected.color), "neon", 0.15, 18)
	v.add_child(card)
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 6)
	card.add_child(body)
	var gname := label(body, Catalog.title(selected, lang()), 24, true)
	gname.add_theme_color_override("font_color", Color(selected.color).lightened(0.38))
	var big := label(body, tr2("記録","Score")+"   "+UI.format_score(selected.unit,score), 42)
	big.add_theme_color_override("font_color", Color("#ffffff"))
	big.add_theme_color_override("font_shadow_color", Color(Color(selected.color).r, Color(selected.color).g, Color(selected.color).b, 0.55))
	big.add_theme_constant_override("shadow_outline_size", 8)
	if best:
		var badge := RichPanel.new()
		badge.name = "BestBadge"
		badge.configure(Color("#ffd166"), "gold", 0.16, 8)
		badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(badge)
		var bl := label(badge, tr2("自己ベスト更新！","New personal best!"), 22)
		bl.autowrap_mode = TextServer.AUTOWRAP_OFF
		bl.add_theme_color_override("font_color", Color("#fff2c2"))
	if wants_record and not best and settings.last_error!=OK: label(body, tr2("記録を保存できませんでした。","Could not save the record."), 20, true)
	label(body, tr2("最高記録","Best")+"   "+UI.format_score(selected.unit,float(settings.records.get(selected.id,0.0))), 22, true)
	var again := button(v, tr2("もう一度","Try again"), open_calibration.bind(false))
	again.name = "ResultAgain"
	RichUI.decorate_button(again, Color("#35e0c4"), true, 22)
	set_fs(again, 25)
	var share_row := HBoxContainer.new()
	share_row.mouse_filter = Control.MOUSE_FILTER_PASS
	share_row.add_theme_constant_override("separation", 12)
	v.add_child(share_row)
	var result_share := button(share_row, tr2("結果をシェア","Share result"), share_result)
	result_share.name = "ResultShareButton"
	set_fs(result_share, 21)
	button(v, tr2("ゲーム選択へ","Game selection"), home)
	settings_button(v, "result")
	share_notice_row(v)

func flush_settings() -> void:
	if not settings_dirty: return
	settings_dirty=false
	var error: Error=settings.save_data()
	if is_instance_valid(save_notice):
		save_notice.text=tr2("設定を保存できませんでした。","Could not save settings.") if error!=OK else ""
		save_notice.visible=error!=OK

func save_settings() -> void:
	settings_dirty=true
	flush_settings()
	sound.apply_values(settings.values)

func queue_volume_save() -> void:
	settings_dirty=true
	settings_save_wait=0.30
	sound.apply_values(settings.values)

func toggle(v: VBoxContainer,key: String, title: String) -> void:
	var c := CheckButton.new()
	c.text=title
	c.button_pressed=settings.values[key]
	c.custom_minimum_size.y=52
	c.focus_mode = Control.FOCUS_NONE
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.toggled.connect(func(value: bool): settings.values[key]=value; save_settings())
	v.add_child(c)

func choices(v: VBoxContainer,key: String,title: String,labels: Array,values: Array) -> void:
	label(v,title,21,true)
	var o := OptionButton.new()
	o.custom_minimum_size.y=56
	o.focus_mode = Control.FOCUS_NONE
	o.mouse_filter = Control.MOUSE_FILTER_PASS
	for l in labels: o.add_item(l)
	o.select(maxi(0,values.find(settings.values[key])))
	o.item_selected.connect(func(idx: int):
		settings.values[key]=values[idx]
		save_settings()
		if key=="text_size": theme.default_font_size = fs(23)
		if key=="language" or key=="text_size": open_settings(settings_from)
	)
	v.add_child(o)

func volume(v: VBoxContainer,key: String,title: String) -> void:
	label(v,title,21,true)
	var slider := HSlider.new()
	slider.min_value=0.0
	slider.max_value=1.0
	slider.step=0.05
	slider.value=settings.values[key]
	slider.custom_minimum_size.y=44
	slider.focus_mode = Control.FOCUS_NONE
	slider.mouse_filter = Control.MOUSE_FILTER_PASS
	slider.value_changed.connect(func(value: float): settings.values[key]=value; queue_volume_save())
	v.add_child(slider)

func open_settings(from: String = "home") -> void:
	flush_settings()
	settings_from = from if from != "" else "home"
	screen="settings"
	settings_land = device_landscape()
	orient_page(settings_land)
	page(true, ACCENT_LANDSCAPE if settings_land else ACCENT_PORTRAIT)
	if settings_land:
		build_settings_landscape()
	else:
		build_settings_portrait()

func settings_back() -> void:
	match settings_from:
		"calibrate":
			if not selected.is_empty(): open_calibration(false)
			else: home()
		"versus":
			if is_instance_valid(versus): versus.return_from_settings()
			else: home()
		"rules", "rules_index": open_rules_index()
		"privacy": open_privacy("settings")
		_: home()

func settings_notice(v: Node) -> void:
	save_notice=label(v,tr2("前回の保存内容から復旧しました。","Recovered the previous saved data.") if settings.recovered else (tr2("設定の保存・読み込みを確認してください。","Please check settings storage.") if settings.last_error!=OK else ""),19,true)
	save_notice.visible=not save_notice.text.is_empty()

func settings_sound(parent: Node, accent: Color) -> void:
	var sound_box := settings_card(parent, tr2("音","Sound"), accent)
	toggle(sound_box,"bgm","BGM")
	volume(sound_box,"bgm_volume",tr2("BGM音量","Music volume"))
	toggle(sound_box,"sfx",tr2("効果音","Sound effects"))
	volume(sound_box,"sfx_volume",tr2("効果音量","Effects volume"))

func settings_control(parent: Node, accent: Color) -> void:
	var control_box := settings_card(parent, tr2("操作","Control"), accent)
	toggle(control_box,"vibration",tr2("振動","Vibration"))
	# v6: hint switch for the in-play 3D tilt-guide arrows (default ON).
	toggle(control_box,"hints",tr2("ヒント（傾きガイド）","Hints (tilt guide)"))
	label(control_box,tr2("プレイ中の3D矢印ガイドを表示します。OFFにすると全ゲームで矢印を出しません（ボール運びはもともと表示なし）。","Show the 3D tilt-guide arrows during play. OFF hides them in every game (Gravity Maze has no arrows anyway)."),18,true)
	choices(control_box,"sensitivity",tr2("傾き感度","Tilt sensitivity"),[tr2("低","Low"),tr2("標準","Standard"),tr2("高","High")],[0.6,1.0,1.5])
	toggle(control_box,"invert_x",tr2("左右の操作方向を反転","Invert horizontal axis"))
	toggle(control_box,"invert_y",tr2("前後の操作方向を反転","Invert vertical axis"))

func settings_display(parent: Node, accent: Color) -> void:
	var view_box := settings_card(parent, tr2("画面","Display"), accent)
	choices(view_box,"quality",tr2("描画品質（次のゲームから）","Graphics (next run)"),[tr2("自動","Auto"),tr2("低","Low"),tr2("中","Medium"),tr2("高","High")],["auto","low","medium","high"])
	choices(view_box,"language",tr2("言語","Language"),I18n.labels(),I18n.codes())
	choices(view_box,"text_size",tr2("文字サイズ","Text size"),[tr2("標準","Standard"),tr2("大","Large"),tr2("特大","Extra large")],["standard","large","xlarge"])
	toggle(view_box,"effects",tr2("演出（パーティクル）","Effects (particles)"))
	label(view_box,tr2("OFFにするとパーティクルや派手な演出・揺れを抑え、起動演出もスキップします。","OFF reduces particles, flashy effects and motion, and skips the opening animation."),18,true)

func settings_pro(parent: Node, accent: Color) -> void:
	var pro_box := settings_card(parent, tr2("PRO（¥200 買い切り）","PRO (¥200 one-time)"), Color("#ffd166"))
	var owned := pro_owned()
	var st := label(pro_box, tr2("PRO 購入済み — ルームモード（QRコード対戦）が解放されています", "PRO owned — Room Mode (QR versus) is unlocked") if owned else (pro_notice_text if pro_notice_text != "" else tr2("未購入 — ルームモード（QRコード対戦）はPRO（¥200 買い切り）で解放", "Not purchased — Room Mode (QR versus) is unlocked with PRO (¥200 one-time)")), 20)
	st.name = "ProStatus"
	st.add_theme_color_override("font_color", Color("#8af5e4") if owned else Color("#ffe08a"))
	label(pro_box, tr2("全10ステージの1人プレイは無料で遊べます", "All 10 single-player stages are free to play"), 19, true)
	var buy := button(pro_box, tr2("PROを購入（¥200）","Buy PRO (¥200)"), on_pro_purchase)
	buy.name = "ProPurchaseButton"
	buy.disabled = owned
	set_fs(buy, 21)
	var restore := button(pro_box, tr2("購入を復元","Restore purchase"), on_pro_restore)
	restore.name = "ProRestoreButton"
	set_fs(restore, 20)
	label(pro_box, tr2("買い切り・追加課金なし。App Store の Apple ID で処理されます。", "One-time purchase, no subscription. Processed by the App Store with your Apple ID."), 18, true)

func settings_support(parent: Node, accent: Color) -> void:
	var sup_box := settings_card(parent, tr2("サポート・情報","Support & info"), accent)
	var priv := button(sup_box, tr2("プライバシーポリシー","Privacy Policy"), open_privacy.bind("settings"))
	priv.name = "PrivacyButton"
	set_fs(priv, 20)
	label(sup_box, tr2("お問い合わせ：t.maks.ts@gmail.com","Contact: t.maks.ts@gmail.com"), 19, true)
	var contact := button(sup_box, "t.maks.ts@gmail.com", contact_action)
	contact.name = "ContactButton"
	set_fs(contact, 21)
	label(sup_box, tr2("タップでメールアドレスをコピーし、メールアプリを開きます。", "Tap to copy the email address and open your mail app."), 17, true)
	last_contact_notice = label(sup_box, "", 18)
	last_contact_notice.add_theme_color_override("font_color", Color("#8af5e4"))
	last_contact_notice.visible = false
	# v9: share entry also in Settings (native share sheet on iOS, copy fallback).
	var share_btn := button(sup_box, tr2("シェア", "Share"), share_app)
	share_btn.name = "SettingsShareButton"
	set_fs(share_btn, 20)
	share_notice_row(sup_box)

func settings_records(parent: Node, accent: Color) -> void:
	var record_box := settings_card(parent, tr2("最高記録（端末内）","Personal bests (local)"), accent)
	for data in Catalog.GAMES:
		var row := label(record_box,Catalog.title(data, lang())+"   "+UI.format_score(data.unit,float(settings.records.get(data.id,0.0))),20)
		row.add_theme_color_override("font_color", Color(data.color).lightened(0.4))

func settings_footer(v: Node) -> void:
	label(v,tr2("基準位置：各ゲーム開始時に自動調整。","Neutral position: automatically calibrated before each game."),19,true)
	label(v,tr2("描画自動：低から開始し、安定した場合のみ次のプレイで中へ。","Auto starts at Low and may use Medium on a later run."),19,true)
	if qa_enabled and is_instance_valid(qa):button(v,tr2("実機検証（内部版）","Device QA (internal)"),open_qa)
	label(v,"Tilt UI JP / Noto Sans CJK JP (SIL OFL 1.1)",16,true)
	button(v,tr2("ゲーム選択へ","Game selection"),home)

func build_settings_portrait() -> void:
	var v:=column()
	var title := label(v, tr2("設定","Settings"), 38)
	title.add_theme_color_override("font_color", ACCENT_PORTRAIT.lightened(0.28))
	var back := button(v,tr2("戻る","Back"),settings_back)
	back.name = "SettingsBack"
	settings_notice(v)
	settings_sound(v, ACCENT_PORTRAIT)
	settings_control(v, Color("#ffb469"))
	settings_display(v, Color("#8ab8ff"))
	settings_pro(v, Color("#ffd166"))
	settings_support(v, Color("#8ab8ff"))
	settings_records(v, ACCENT_PORTRAIT)
	settings_footer(v)

func build_settings_landscape() -> void:
	# Landscape settings: two balanced scrolling columns for quick access.
	var v:=column()
	var title := label(v, tr2("設定","Settings"), 34)
	title.add_theme_color_override("font_color", ACCENT_LANDSCAPE.lightened(0.28))
	var back := button(v,tr2("戻る","Back"),settings_back)
	back.name = "SettingsBack"
	settings_notice(v)
	var cols := HBoxContainer.new()
	cols.mouse_filter = Control.MOUSE_FILTER_PASS
	cols.add_theme_constant_override("separation", 14)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_PASS
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_PASS
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 12)
	cols.add_child(right)
	settings_sound(left, ACCENT_LANDSCAPE)
	settings_control(left, Color("#ffb469"))
	settings_display(right, Color("#8ab8ff"))
	settings_pro(right, Color("#ffd166"))
	settings_support(right, Color("#8ab8ff"))
	settings_records(right, ACCENT_LANDSCAPE)
	settings_footer(v)

# Internal QA features: separate build ID and feature flag; no controls inside play.
func configure_qa(report_path:String=DeviceReport.PATH)->void:
	qa=DeviceReport.new(report_path)
	var win:=DisplayServer.window_get_size()
	qa.set_environment({"os":OS.get_name(),"os_version":OS.get_version(),"mobile":not desktop,"rendering_method":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name(),"resolution":[win.x,win.y],"engine":Engine.get_version_info().get("string",""),"scope":"device_qa" if OS.has_feature("device_qa") else "local_test"})

func profile_for(land:bool)->int:
	if not qa_enabled:return 0
	var mode:int=settings.values.get("axis_landscape" if land else "axis_portrait",-1)
	return mode if Axis.valid_mode(mode) else 0

func finish_qa_run(outcome:String)->void:
	if not is_instance_valid(qa) or qa.active.is_empty():return
	qa.count_audio(sound.effect_count-audio_sfx_before,sound.haptic_count-audio_haptic_before)
	qa.finish(outcome)

func open_qa()->void:
	if not qa_enabled or not is_instance_valid(qa):return
	flush_settings()
	screen="qa"
	orient(false)
	page()
	var v:=column()
	label(v,tr2("実機検証（内部版）","Device QA (internal)"),34)
	label(v,tr2("安全な場所でスマホを持ち、縦横それぞれ四方向を確認します。結果は端末内だけに保存されます。","In a safe stationary position, check four tilts in each orientation. Reports stay on this device."),22,true)
	for item in [false,true]:
		var mode:int=settings.values.get("axis_landscape" if item else "axis_portrait",-1)
		var title:=tr2("横画面","Landscape") if item else tr2("縦画面","Portrait")
		label(v,title+"  "+(tr2("補正済み","Calibrated")+": "+str(mode) if Axis.valid_mode(mode) else tr2("未確認","Unverified")),22)
		button(v,title+" "+tr2("四方向確認","Check four directions"),open_axis_qa.bind(item))
	label(v,tr2("検証記録","QA runs")+": "+str(qa.runs.size())+" / "+str(DeviceReport.MAX_RUNS),24)
	for game in Catalog.GAMES:
		var n:=0
		var measured:=0
		for run in qa.runs:
			if run is Dictionary and run.get("game")==game.id:
				n+=1
				if run.get("evidence")=="measured":measured+=1
		label(v,Catalog.title(game, lang())+"  "+str(measured)+"/"+str(n),20,true)
	qa_message=label(v,tr2("保存先：端末内。共有はコピー操作後のみ。","Stored locally. Share only by copying the report."),19,true)
	if qa.last_error!=OK:qa_message.text=tr2("検証記録を保存できませんでした。","Could not save QA report.")
	button(v,tr2("検証記録をコピー","Copy QA report"),copy_qa)
	button(v,tr2("補正を元に戻す","Reset axis profiles"),reset_profiles)
	button(v,tr2("設定へ戻る","Back to Settings"),open_settings)

func copy_qa()->void:
	if not qa_enabled or not is_instance_valid(qa):return
	DisplayServer.clipboard_set(qa.json_text())
	if is_instance_valid(qa_message):qa_message.text=tr2("検証記録をクリップボードへ送信しました。","QA report sent to clipboard.")

func reset_profiles()->void:
	if not qa_enabled:return
	settings.values.axis_portrait=-1
	settings.values.axis_landscape=-1
	save_settings()
	open_qa()

func reset_axis_qa()->void:
	qa_axis.reset()
	qa_prepared=false
	qa_saved=false
	qa_source=""
	motion.reset()
	motion.axis_mode=0
	motion.sensitivity=1.0
	motion.set_maze_profile(false)
	motion.set_bird_profile(false)
	motion.invert_x=false
	motion.invert_y=false

func open_axis_qa(land:bool)->void:
	if not qa_enabled:return
	qa_land=land
	screen="qa_axis"
	orient(land)
	reset_axis_qa()
	page()
	var v:=column()
	label(v,tr2("傾きの四方向確認","Four-direction tilt check"),32)
	label(v,tr2("画面を上に向け、安定した姿勢からゆっくり傾けてください。各方向の後で元の姿勢に戻します。","Hold the screen upward and tilt gently from a stable pose. Return to neutral between each direction."),22,true)
	qa_status=label(v,tr2("基準位置に静止してください。","Hold still in neutral position."),26)
	qa_meter=ProgressBar.new()
	qa_meter.custom_minimum_size.y=30
	qa_meter.show_percentage=false
	v.add_child(qa_meter)
	button(v,tr2("もう一度確認する","Restart check"),open_axis_qa.bind(land))
	button(v,tr2("実機検証へ戻る","Back to device QA"),open_qa)
	if desktop:qa_status.text=tr2("実機のモーションセンサーが必要です。","A physical motion sensor is required.")

func update_axis_qa(dt:float)->void:
	if qa_saved:return
	orientation_wait=maxf(0.0,orientation_wait-dt)
	if orientation_wait>0:return
	if not direction_matches(qa_land):
		qa_status.text=tr2("指定の画面方向にしてください。","Rotate to the requested orientation.")
		reset_axis_qa()
		return
	sample_motion(dt)
	if not motion.healthy or not motion.calibrated:
		if qa_prepared:reset_axis_qa()
		qa_status.text=tr2("基準位置に静止してください。","Hold still in neutral position.") if motion.healthy else tr2("センサーを検出できません","No motion sensor detected")
		qa_meter.value=motion.progress()*100.0
		return
	if not qa_prepared:
		qa_prepared=true
		qa_source=motion.source
	# Do not mix sensor sources in a fitted profile.
	if qa_source!=motion.source:
		reset_axis_qa()
		qa_status.text=tr2("センサーが変わりました。静止して再調整します。","Sensor source changed. Recalibrating.")
		return
	qa_axis.feed(motion.output,true,dt)
	qa_meter.value=qa_axis.poses.size()*25.0
	if qa_axis.finished:
		finalize_axis_qa()
		return
	var directions: Array[String] = [tr2("右側を低く","Lower right edge"),tr2("左側を低く","Lower left edge"),tr2("画面の上側を低く","Lower top edge"),tr2("画面の下側を低く","Lower bottom edge")]
	qa_status.text=tr2("元の基準位置へ戻してください。","Return to neutral.") if qa_axis.waiting_neutral else directions[qa_axis.poses.size()]+tr2("、その姿勢で静止。",". Hold steady.")

func finalize_axis_qa()->void:
	if qa_saved or not qa_axis.finished:return
	qa_saved=true
	var result:Dictionary=qa_axis.result.duplicate(true)
	if result.get("ok",false):
		var key:="axis_landscape" if qa_land else "axis_portrait"
		var previous:int=settings.values.get(key,-1)
		settings.values[key]=result.mode
		var error:Error=settings.save_data()
		if error!=OK:
			settings.values[key]=previous
			result["saved"]=false
			qa_status.text=tr2("補正の保存に失敗しました。","Could not save axis profile.")
		else:
			result["saved"]=true
			qa_status.text=tr2("四方向確認完了。補正を保存しました。","Four directions checked. Profile saved.")
	else:
		qa_status.text=tr2("確認できませんでした。元の設定は維持します。","Check inconclusive. Previous profile kept.")
	var err:Error=qa.axis_result(qa_land,qa_axis.poses,result,qa_source)
	if err!=OK:qa_status.text+="
"+tr2("検証記録を保存できませんでした。","Could not save QA report.")

func shutdown()->void:
	if shutting_down:return
	shutting_down=true
	finish_qa_run("closed")
	flush_settings()
	clear_stage()
	sound.shutdown_audio()
	# Give the audio mixer time to release its stream playback references.
	await get_tree().create_timer(0.35).timeout
	get_tree().quit()
