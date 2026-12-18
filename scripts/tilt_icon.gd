extends Control
# Drawn guide icon: a tilting phone with pulsing direction arrows and a calm
# live tilt dot. In live-coach mode the arrows grow and turn from cyan (calm)
# to yellow (careful) to huge red arrows with drawn "!!" marks (danger).
# Everything is drawn with canvas primitives, so no emoji glyph is needed in
# the bundled font and every mark stays crisp at any size.
var axes := "x"
var accent := Color("#6ee7d0")
var phase := 0.0
var tilt := Vector2.ZERO
var override_tilt := 1e9
var label_hold := false
var coach_mode := false
var target := Vector2.ZERO
var level := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not coach_mode:
		custom_minimum_size = Vector2(78, 46)
	set_process(true)

func configure(p_axes: String, p_accent: Color) -> void:
	axes = p_axes
	accent = p_accent
	queue_redraw()

func set_emphasis(lv: int) -> void:
	level = lv
	if not coach_mode:
		return
	match lv:
		0: custom_minimum_size = Vector2(92, 68)
		1: custom_minimum_size = Vector2(104, 76)
		_: custom_minimum_size = Vector2(118, 86)
	queue_redraw()

func _process(delta: float) -> void:
	phase += delta
	queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	# Optional held-device icon (portrait / landscape) for section headers.
	if label_hold:
		_draw_device(c, Vector2(26, 42) if axes == "x" else Vector2(46, 26), accent, 0.0)
		return
	if coach_mode:
		_draw_coach(c)
		return
	var pulse := 0.55 + 0.45 * sin(phase * 3.6)
	# Tilt sway: gently rocks along the primary guide axis.
	var sway := sin(phase * 2.4)
	var angle := 0.0
	if axes == "x" or axes == "xy":
		angle = sway * 0.22
	elif axes == "y":
		angle = sway * 0.12
	_draw_device(c, Vector2(22, 34), Color(0.9, 0.97, 1.0, 0.92), angle)
	var live := tilt
	if override_tilt < 1e8:
		live = Vector2(override_tilt, 0.0)
	if axes == "y":
		live = Vector2(0.0, live.y if override_tilt > 1e8 else override_tilt)
	draw_circle(c + Vector2(clampf(live.x, -1, 1) * 4.5, clampf(live.y, -1, 1) * 5.5), 2.6, accent)
	if axes == "x" or axes == "xy":
		_chevron(Vector2(12, c.y), -1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * pulse))
		_chevron(Vector2(size.x - 12, c.y), 1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * (1.0 - pulse)))
	if axes == "y" or axes == "xy":
		_chevron_v(Vector2(c.x, 9), -1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * pulse))
		_chevron_v(Vector2(c.x, size.y - 9), 1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * (1.0 - pulse)))

func _draw_coach(c: Vector2) -> void:
	# Live coach: big blocky phone + oversized pulsing direction arrows.
	var pulse := 0.55 + 0.45 * sin(phase * (6.0 if level >= 2 else 3.6))
	var sf := clampf(minf(size.x / 104.0, size.y / 76.0), 0.80, 1.25)
	var bright := accent.lightened(0.20)
	var dim := Color(accent.r, accent.g, accent.b, 0.16)
	var phone_rect := Vector2(22.0, 34.0) * sf
	_draw_voxel_phone(c, phone_rect, Color(0.92, 0.98, 1.0, 0.95), target.x * 0.24)
	# Live tilt dot inside the phone screen (small glowing block).
	var live := tilt
	live.y = -live.y
	var dot := Vector2(clampf(live.x, -1, 1) * 6.5 * sf, clampf(live.y, -1, 1) * 8.5 * sf)
	var ds := 4.2 * sf
	draw_rect(Rect2(c + dot - Vector2(ds, ds) * 0.5, Vector2(ds, ds)), accent)
	# Active arrow brightness pulses; danger pulses hard.
	var active := bright
	if level >= 2:
		active = Color(bright.r, bright.g, bright.b, 0.74 + 0.26 * pulse)
	elif level == 1:
		active = Color(bright.r, bright.g, bright.b, 0.86 + 0.14 * pulse)
	var len_h := (9.0 if level == 0 else 13.0 if level == 1 else 18.0) * sf
	var wid_h := (9.0 if level == 0 else 13.0 if level == 1 else 18.0) * sf
	var margin := 2.0
	_arrow(Vector2(margin + len_h * 0.5, c.y), Vector2(-1.0, 0.0), len_h, wid_h, active if target.x < 0 else dim)
	_arrow(Vector2(size.x - margin - len_h * 0.5, c.y), Vector2(1.0, 0.0), len_h, wid_h, active if target.x > 0 else dim)
	# Screen-up arrow shows "tilt forward" (target.y > 0).
	_arrow(Vector2(c.x, margin + len_h * 0.5), Vector2(0.0, -1.0), len_h, wid_h, active if target.y > 0 else dim)
	_arrow(Vector2(c.x, size.y - margin - len_h * 0.5), Vector2(0.0, 1.0), len_h, wid_h, active if target.y < 0 else dim)
	if level >= 2:
		# Drawn emphasis "!!" blocks (no emoji font needed).
		var ex := Color("#fff3ea")
		var bw := 5.0 * sf
		var bh := 15.0 * sf
		var bx0 := size.x - 24.0 * sf
		var by0 := 2.0
		for k in 2:
			var bx := bx0 + float(k) * 11.0 * sf
			draw_rect(Rect2(bx, by0, bw, bh), ex)
			draw_rect(Rect2(bx, by0 + bh + 3.0, bw, bw), ex)

func _draw_voxel_phone(c: Vector2, dims: Vector2, body: Color, angle: float) -> void:
	# Square-cornered block phone (voxel style).
	draw_set_transform(c, angle, Vector2.ONE)
	var rect := Rect2(-dims.x * 0.5, -dims.y * 0.5, dims.x, dims.y)
	draw_rect(rect, body)
	var inner := rect.grow(-3.0)
	draw_rect(inner, Color(0.05, 0.11, 0.17, 0.95))
	draw_rect(Rect2(inner.position.x + 2.0, inner.end.y - 5.0, inner.size.x - 4.0, 2.0), Color(body.r, body.g, body.b, 0.55))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _arrow(at: Vector2, dir: Vector2, length: float, width: float, color: Color) -> void:
	# Solid pixel-style triangle arrow.
	var half_l := length * 0.5
	var half_w := width * 0.5
	var tip := at + dir * half_l
	var back := at - dir * half_l
	var side := Vector2(-dir.y, dir.x) * half_w
	var pts := PackedVector2Array([tip, back + side, back - side])
	draw_colored_polygon(pts, color)

func _draw_device(c: Vector2, dims: Vector2, body: Color, angle: float) -> void:
	draw_set_transform(c, angle, Vector2.ONE)
	var rect := Rect2(-dims.x * 0.5, -dims.y * 0.5, dims.x, dims.y)
	_round_rect(rect, 5.0, Color(0.06, 0.12, 0.18, 0.9))
	_round_outline(rect, 5.0, body, 1.6)
	var screen := rect.grow(-3.0)
	_round_rect(screen, 3.0, Color(body.r, body.g, body.b, 0.16))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _round_rect(rect: Rect2, radius: float, color: Color) -> void:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	draw_rect(Rect2(rect.position + Vector2(r, 0), Vector2(rect.size.x - 2.0 * r, rect.size.y)), color)
	draw_rect(Rect2(rect.position + Vector2(0, r), Vector2(rect.size.x, rect.size.y - 2.0 * r)), color)
	for corner in [Vector2(rect.position.x + r, rect.position.y + r), Vector2(rect.end.x - r, rect.position.y + r), Vector2(rect.position.x + r, rect.end.y - r), Vector2(rect.end.x - r, rect.end.y - r)]:
		draw_circle(corner, r, color)

func _round_outline(rect: Rect2, radius: float, color: Color, width: float) -> void:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	draw_line(Vector2(rect.position.x + r, rect.position.y), Vector2(rect.end.x - r, rect.position.y), color, width, true)
	draw_line(Vector2(rect.position.x + r, rect.end.y), Vector2(rect.end.x - r, rect.end.y), color, width, true)
	draw_line(Vector2(rect.position.x, rect.position.y + r), Vector2(rect.position.x, rect.end.y - r), color, width, true)
	draw_line(Vector2(rect.end.x, rect.position.y + r), Vector2(rect.end.x, rect.end.y - r), color, width, true)
	draw_arc(Vector2(rect.position.x + r, rect.position.y + r), r, PI, PI * 1.5, 8, color, width, true)
	draw_arc(Vector2(rect.end.x - r, rect.position.y + r), r, PI * 1.5, TAU, 8, color, width, true)
	draw_arc(Vector2(rect.position.x + r, rect.end.y - r), r, PI * 0.5, PI, 8, color, width, true)
	draw_arc(Vector2(rect.end.x - r, rect.end.y - r), r, 0.0, PI * 0.5, 8, color, width, true)

func _chevron(at: Vector2, dir: float, color: Color) -> void:
	var w := 4.2
	var h := 6.0
	draw_line(at + Vector2(-dir * 2.0, -h), at + Vector2(dir * 3.0, 0), color, w, true)
	draw_line(at + Vector2(dir * 3.0, 0), at + Vector2(-dir * 2.0, h), color, w, true)

func _chevron_v(at: Vector2, dir: float, color: Color) -> void:
	var w := 4.0
	var h := 6.0
	draw_line(at + Vector2(-h, -dir * 2.0), at + Vector2(0, dir * 2.6), color, w, true)
	draw_line(at + Vector2(0, dir * 2.6), at + Vector2(h, -dir * 2.0), color, w, true)
