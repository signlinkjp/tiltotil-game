extends PanelContainer
# v9: In-play stability meter, drawn as its own panel separate from the HUD
# time bar. Reference: the Log Balance web simulator's top-left gauge — a
# green / yellow / red zone bar with a white moving needle and a coloured
# state pill (Safe / Caution / Danger).
#   0.0 = fully stable ... 1.0 = about to fail
# The level thresholds default to the same 0.68 / 0.86 that live_coach uses for
# the yellow / red warning states and the web tuner uses for 注意 / 危険.
signal level_changed(level: int)
const COL_SAFE := Color("#2fe04a")
const COL_CAUTION := Color("#ffd21f")
const COL_DANGER := Color("#ff3b30")
const DEFAULT_WARN := 0.68
const DEFAULT_RED := 0.86
var accent := Color("#5fe3cb")
var title_label: Label
var state_label: Label
var state_pill: PanelContainer
var state_dot: Panel
var gauge: Gauge
var danger := 0.0
var level := 0
var warn_at := DEFAULT_WARN
var red_at := DEFAULT_RED
var state_texts: Array = ["安全", "注意", "危険"]
var _pill_style: StyleBoxFlat
var _dot_style: StyleBoxFlat


class Gauge extends Control:
	# Zone bar + needle. 0 = safe (left green) ... 1 = danger (right red).
	const C_SAFE := Color("#2fe04a")
	const C_CAUTION := Color("#ffd21f")
	const C_DANGER := Color("#ff3b30")
	var target := 0.0
	var shown := 0.0
	var level := 0
	var warn_at := 0.68
	var red_at := 0.86
	var bar_height := 14.0
	var speed := 16.0
	var _clock := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(120, 26)
		set_process(true)

	func set_target(value: float, p_level: int) -> void:
		if not is_finite(value):
			value = 0.0
		target = clampf(value, 0.0, 1.0)
		level = p_level

	func reset() -> void:
		target = 0.0
		shown = 0.0
		level = 0
		queue_redraw()

	func _process(delta: float) -> void:
		_clock += delta
		shown = lerpf(shown, target, 1.0 - exp(-speed * delta))
		if absf(shown - target) < 0.0005:
			shown = target
		queue_redraw()

	func _zone_style(color: Color, left_round: bool, right_round: bool) -> StyleBoxFlat:
		var st := StyleBoxFlat.new()
		st.bg_color = color
		var r := 7
		st.corner_radius_top_left = r if left_round else 0
		st.corner_radius_bottom_left = r if left_round else 0
		st.corner_radius_top_right = r if right_round else 0
		st.corner_radius_bottom_right = r if right_round else 0
		st.anti_aliasing = true
		return st

	func _draw() -> void:
		var w := size.x
		var h := bar_height
		if w < 12.0 or h < 4.0:
			return
		var top := roundf((size.y - h) * 0.5)
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0.02, 0.055, 0.10, 0.92)
		track.set_corner_radius_all(int(h * 0.5) + 2)
		track.border_color = Color(1, 1, 1, 0.16)
		track.set_border_width_all(1)
		draw_style_box(track, Rect2(-2.0, top - 2.0, w + 4.0, h + 4.0))
		var x_warn := w * clampf(warn_at, 0.02, 0.98)
		var x_red := w * clampf(red_at, warn_at + 0.01, 0.999)
		draw_style_box(_zone_style(C_SAFE, true, false), Rect2(0.0, top, x_warn, h))
		draw_style_box(_zone_style(C_CAUTION, false, false), Rect2(x_warn, top, maxf(0.0, x_red - x_warn), h))
		draw_style_box(_zone_style(C_DANGER, false, true), Rect2(x_red, top, maxf(0.0, w - x_red), h))
		# Soft top gloss keeps the bar consistent with the glossy HUD card.
		draw_rect(Rect2(2.0, top + 1.0, maxf(0.0, w - 4.0), maxf(2.0, h * 0.34)), Color(1, 1, 1, 0.16))
		# Outer warning rim: steady yellow in caution, pulsing red in danger.
		if level >= 1:
			var col := C_CAUTION if level == 1 else C_DANGER
			var alpha := 0.55 if level == 1 else 0.55 + 0.45 * sin(_clock * 11.0)
			var rim := StyleBoxFlat.new()
			rim.bg_color = Color(0, 0, 0, 0)
			rim.border_color = Color(col.r, col.g, col.b, clampf(alpha, 0.0, 1.0))
			rim.set_border_width_all(2)
			rim.set_corner_radius_all(int(h * 0.5) + 4)
			draw_style_box(rim, Rect2(-4.0, top - 4.0, w + 8.0, h + 8.0))
		# White needle with a dark outline (web-tuner style).
		var nx := clampf(shown, 0.0, 1.0) * w
		draw_line(Vector2(nx, top - 5.0), Vector2(nx, top + h + 5.0), Color(0.01, 0.03, 0.05, 0.95), 7.0, true)
		draw_line(Vector2(nx, top - 5.0), Vector2(nx, top + h + 5.0), Color(1, 1, 1, 0.98), 3.2, true)


func setup(p_accent: Color, title_px: int, state_px: int, gauge_height: int) -> void:
	accent = p_accent
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.02, 0.06, 0.11, 0.90).lerp(Color(accent.r, accent.g, accent.b), 0.09)
	st.border_color = Color(accent.r, accent.g, accent.b, 0.82)
	st.set_border_width_all(2)
	st.border_width_left = 6
	st.set_corner_radius_all(20)
	st.content_margin_left = 14.0
	st.content_margin_right = 14.0
	st.content_margin_top = 8.0
	st.content_margin_bottom = 10.0
	st.shadow_color = Color(0.0, 0.01, 0.04, 0.58)
	st.shadow_size = 10
	st.shadow_offset = Vector2(0, 4)
	st.anti_aliasing = true
	add_theme_stylebox_override("panel", st)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	add_child(v)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	title_label = Label.new()
	title_label.name = "StabilityTitle"
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_label.add_theme_font_size_override("font_size", title_px)
	title_label.add_theme_color_override("font_color", Color("#a7c4d4"))
	row.add_child(title_label)
	state_pill = PanelContainer.new()
	state_pill.name = "StabilityStatePill"
	state_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state_pill.size_flags_horizontal = Control.SIZE_SHRINK_END
	state_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pill_style = StyleBoxFlat.new()
	_pill_style.set_corner_radius_all(14)
	_pill_style.content_margin_left = 10.0
	_pill_style.content_margin_right = 10.0
	_pill_style.content_margin_top = 2.0
	_pill_style.content_margin_bottom = 3.0
	_pill_style.set_border_width_all(2)
	state_pill.add_theme_stylebox_override("panel", _pill_style)
	row.add_child(state_pill)
	var ph := HBoxContainer.new()
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_theme_constant_override("separation", 6)
	state_pill.add_child(ph)
	state_dot = Panel.new()
	state_dot.name = "StabilityStateDot"
	state_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot_size := maxf(8.0, float(state_px) * 0.5)
	state_dot.custom_minimum_size = Vector2(dot_size, dot_size)
	state_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dot_style = StyleBoxFlat.new()
	_dot_style.set_corner_radius_all(99)
	state_dot.add_theme_stylebox_override("panel", _dot_style)
	ph.add_child(state_dot)
	state_label = Label.new()
	state_label.name = "StabilityStateLabel"
	state_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state_label.add_theme_font_size_override("font_size", state_px)
	ph.add_child(state_label)
	gauge = Gauge.new()
	gauge.name = "StabilityGauge"
	gauge.bar_height = float(maxi(10, gauge_height))
	gauge.custom_minimum_size.y = gauge.bar_height + 14.0
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(gauge)
	_apply_level()


func set_labels(title: String, states: Array) -> void:
	if is_instance_valid(title_label):
		title_label.text = title
	if states.size() >= 3:
		state_texts = states.duplicate()
	_apply_level()


func set_thresholds(warn: float, red: float) -> void:
	warn_at = clampf(warn, 0.05, 0.95)
	red_at = clampf(red, warn_at + 0.01, 0.99)
	if is_instance_valid(gauge):
		gauge.warn_at = warn_at
		gauge.red_at = red_at
	set_danger(danger)


func set_danger(value: float) -> void:
	danger = clampf(value, 0.0, 1.0) if is_finite(value) else 0.0
	var next := 0
	if danger >= red_at:
		next = 2
	elif danger >= warn_at:
		next = 1
	var changed := next != level
	level = next
	if is_instance_valid(gauge):
		gauge.set_target(danger, level)
	if changed or (is_instance_valid(state_label) and state_label.text == ""):
		_apply_level()
		level_changed.emit(level)


func reset() -> void:
	danger = 0.0
	level = 0
	if is_instance_valid(gauge):
		gauge.reset()
	_apply_level()


func _apply_level() -> void:
	if not is_instance_valid(state_label):
		return
	var bg := Color(10.0 / 255.0, 62.0 / 255.0, 28.0 / 255.0, 0.88)
	var txt := Color("#c8ffd4")
	var border := Color("#4ee05f")
	if level == 1:
		bg = Color(72.0 / 255.0, 54.0 / 255.0, 6.0 / 255.0, 0.90)
		txt = Color("#ffe985")
		border = Color("#ffd23f")
	elif level >= 2:
		bg = Color(88.0 / 255.0, 14.0 / 255.0, 14.0 / 255.0, 0.92)
		txt = Color("#ffd0c8")
		border = Color("#ff5252")
	state_label.text = String(state_texts[clampi(level, 0, state_texts.size() - 1)]) if state_texts.size() >= 3 else ""
	state_label.add_theme_color_override("font_color", txt)
	_pill_style.bg_color = bg
	_pill_style.border_color = border
	_dot_style.bg_color = border
	if is_instance_valid(gauge):
		gauge.level = level
		gauge.queue_redraw()


func current_text() -> String:
	return state_label.text if is_instance_valid(state_label) else ""


func needle() -> float:
	return gauge.shown if is_instance_valid(gauge) else 0.0
