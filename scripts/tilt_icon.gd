extends Control
# Small drawn guide icon: a tilting phone with pulsing direction arrows and a
# calm live tilt dot. Drawing everything avoids missing emoji glyphs in the
# bundled font and keeps the hint crisp at every size.
var axes := "x"
var accent := Color("#6ee7d0")
var phase := 0.0
var tilt := Vector2.ZERO
var override_tilt := 1e9
var label_hold := false
var coach_mode:=false
var target:=Vector2.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(78, 46)
	set_process(true)

func configure(p_axes: String, p_accent: Color) -> void:
	axes = p_axes
	accent = p_accent
	queue_redraw()

func _process(delta: float) -> void:
	phase += delta
	queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	var pulse := 0.55 + 0.45 * sin(phase * 3.6)
	# Optional held-device icon (portrait / landscape) for section headers.
	if label_hold:
		_draw_device(c, Vector2(26, 42) if axes == "x" else Vector2(46, 26), accent, 0.0)
		return
	# Tilt sway: gently rocks along the primary guide axis.
	var sway := sin(phase * 2.4)
	var angle := 0.0
	if axes == "x" or axes == "xy":
		angle = sway * 0.22
	elif axes == "y":
		angle = sway * 0.12
	if coach_mode:angle=target.x*0.22
	_draw_device(c, Vector2(22, 34), Color(0.9, 0.97, 1.0, 0.92), angle)
	# Live tilt dot inside the phone screen (calm, small).
	var live := tilt
	if coach_mode:live.y=-live.y
	if override_tilt < 1e8:
		live = Vector2(override_tilt, 0.0)
	if axes == "y":
		live = Vector2(0.0, live.y if override_tilt > 1e8 else override_tilt)
	draw_circle(c + Vector2(clampf(live.x, -1, 1) * 4.5, clampf(live.y, -1, 1) * 5.5), 2.6, accent)
	# Direction chevrons.
	if coach_mode:
		# Only the requested physical direction is highlighted, not the live tilt.
		var dim:=Color(accent.r,accent.g,accent.b,0.20)
		var bright:=accent.lightened(0.15)
		_chevron(Vector2(12,c.y),-1.0,bright if target.x<0 else dim)
		_chevron(Vector2(size.x-12,c.y),1.0,bright if target.x>0 else dim)
		_chevron_v(Vector2(c.x,9),-1.0,bright if target.y>0 else dim)
		_chevron_v(Vector2(c.x,size.y-9),1.0,bright if target.y<0 else dim)
		return
	if axes == "x" or axes == "xy":
		_chevron(Vector2(12, c.y), -1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * pulse))
		_chevron(Vector2(size.x - 12, c.y), 1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * (1.0 - pulse)))
	if axes == "y" or axes == "xy":
		_chevron_v(Vector2(c.x, 9), -1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * pulse))
		_chevron_v(Vector2(c.x, size.y - 9), 1.0, Color(accent.r, accent.g, accent.b, 0.45 + 0.55 * (1.0 - pulse)))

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
