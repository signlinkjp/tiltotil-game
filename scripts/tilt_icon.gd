extends Control
# Drawn guide icon: a glossy tilting phone with pulsing direction chevrons and
# a calm live tilt dot. In live-coach mode the arrows grow with urgency:
#   level 0 calm    -> cyan chevrons
#   level 1 careful -> larger yellow chevrons
#   level 2 danger  -> huge red chevrons + drawn "!!" marks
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
	# Live tilt dot inside the phone screen (calm, small).
	var live := tilt
	if override_tilt < 1e8:
		live = Vector2(override_tilt, 0.0)
	if axes == "y":
		live = Vector2(0.0, live.y if override_tilt > 1e8 else override_tilt)
	draw_circle(c + Vector2(clampf(live.x, -1, 1) * 4.5, clampf(live.y, -1, 1) * 5.5), 2.6, accent)
	# Direction chevrons.
	if axes == "x" or axes == "xy":
		_chevron(Vector2(12, c.y), -1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * pulse))
		_chevron(Vector2(size.x - 12, c.y), 1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * (1.0 - pulse)))
	if axes == "y" or axes == "xy":
		_chevron_v(Vector2(c.x, 9), -1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * pulse))
		_chevron_v(Vector2(c.x, size.y - 9), 1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * (1.0 - pulse)))

func _draw_coach(c: Vector2) -> void:
	# Live coach: glossy rounded phone + oversized pulsing direction chevrons.
	var pulse := 0.55 + 0.45 * sin(phase * (6.0 if level >= 2 else 3.6))
	var sf := clampf(minf(size.x / 104.0, size.y / 76.0), 0.80, 1.25)
	var bright := accent.lightened(0.22)
	var dim := Color(accent.r, accent.g, accent.b, 0.16)
	_draw_device(c, Vector2(24.0, 38.0) * sf, Color(0.93, 0.98, 1.0, 0.95), target.x * 0.24, 6.0 * sf)
	# Live tilt dot inside the phone screen (soft glowing dot).
	var live := tilt
	live.y = -live.y
	var dot := c + Vector2(clampf(live.x, -1, 1) * 6.0 * sf, clampf(live.y, -1, 1) * 8.0 * sf)
	draw_circle(dot, 4.4 * sf, Color(accent.r, accent.g, accent.b, 0.28))
	draw_circle(dot, 2.9 * sf, accent.lightened(0.15))
	# Active arrow brightness pulses; danger pulses harder.
	var active := bright
	if level >= 2:
		active = Color(bright.r, bright.g, bright.b, 0.74 + 0.26 * pulse)
	elif level == 1:
		active = Color(bright.r, bright.g, bright.b, 0.86 + 0.14 * pulse)
	var arrow := (8.5 if level == 0 else 12.5 if level == 1 else 17.5) * sf
	var width := (4.6 if level == 0 else 6.4 if level == 1 else 8.6) * sf
	var margin := 3.0
	_big_chevron(Vector2(margin + arrow * 0.55, c.y), Vector2(-1.0, 0.0), arrow, width, active if target.x < 0 else dim)
	_big_chevron(Vector2(size.x - margin - arrow * 0.55, c.y), Vector2(1.0, 0.0), arrow, width, active if target.x > 0 else dim)
	# Screen-up arrow shows "tilt forward" (target.y > 0).
	_big_chevron(Vector2(c.x, margin + arrow * 0.55), Vector2(0.0, -1.0), arrow, width, active if target.y > 0 else dim)
	_big_chevron(Vector2(c.x, size.y - margin - arrow * 0.55), Vector2(0.0, 1.0), arrow, width, active if target.y < 0 else dim)
	if level >= 2:
		# Drawn emphasis "!!" marks (no emoji font needed): rounded bars + dots.
		var ex := Color("#fff3ea")
		var bw := 4.6 * sf
		var bh := 14.0 * sf
		var bx0 := size.x - 23.0 * sf
		var by0 := 3.0
		for k in 2:
			var bx := bx0 + float(k) * 11.0 * sf
			draw_line(Vector2(bx, by0), Vector2(bx, by0 + bh), ex, bw, true)
			draw_circle(Vector2(bx, by0 + bh + 6.0 * sf), bw * 0.58, ex)

func _big_chevron(at: Vector2, dir: Vector2, extent: float, width: float, color: Color) -> void:
	# Rounded chevron pointing in `dir`; a wider translucent pass acts as a glow.
	var side := Vector2(-dir.y, dir.x)
	var tip := at + dir * extent * 0.42
	var back_a := at - dir * extent * 0.42 + side * extent * 0.62
	var back_b := at - dir * extent * 0.42 - side * extent * 0.62
	var glow := Color(color.r, color.g, color.b, color.a * 0.22)
	draw_line(back_a, tip, glow, width * 2.1, true)
	draw_line(back_b, tip, glow, width * 2.1, true)
	draw_line(back_a, tip, color, width, true)
	draw_line(back_b, tip, color, width, true)

func _draw_device(c: Vector2, dims: Vector2, body: Color, angle: float, corner := 5.0) -> void:
	draw_set_transform(c, angle, Vector2.ONE)
	var rect := Rect2(-dims.x * 0.5, -dims.y * 0.5, dims.x, dims.y)
	_round_rect(rect, corner, Color(0.06, 0.12, 0.18, 0.9))
	_round_outline(rect, corner, body, 1.6)
	var screen := rect.grow(-3.0)
	_round_rect(screen, maxf(1.0, corner - 2.0), Color(body.r, body.g, body.b, 0.16))
	# Soft glass highlight along the top edge of the screen.
	draw_line(Vector2(screen.position.x + corner, screen.position.y + 1.4), Vector2(screen.end.x - corner, screen.position.y + 1.4), Color(body.r, body.g, body.b, 0.32), 1.2, true)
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
