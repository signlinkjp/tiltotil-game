extends Control
# Static, screen-fixed decor that gives every page depth without competing with
# gameplay: a layered gradient, soft glow orbs, and (in play) a calm corner frame.
var mode := "page"
var accent := Color("#5fe3cb")
var accent2 := Color("#ffb566")
var top_color := Color("#080e19")
var mid_color := Color("#101b2a")
var bottom_color := Color("#142538")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	if mode == "frame":
		_draw_frame(w, h)
		return
	# Two vertical gradient bands for a richer multi-stop background.
	var mid_y := h * 0.48
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, mid_y), Vector2(0, mid_y)]),
		PackedColorArray([top_color, top_color, mid_color, mid_color]))
	draw_polygon(PackedVector2Array([Vector2(0, mid_y), Vector2(w, mid_y), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([mid_color, mid_color, bottom_color, bottom_color]))
	# Soft glow orbs (concentric translucent discs) for a premium lit look.
	_glow(Vector2(w * 0.88, h * 0.08), minf(w, h) * 0.66, Color(accent.r, accent.g, accent.b, 0.40))
	_glow(Vector2(w * 0.06, h * 0.78), minf(w, h) * 0.78, Color(accent2.r, accent2.g, accent2.b, 0.22))
	_glow(Vector2(w * 0.5, h * 0.42), minf(w, h) * 0.94, Color(0.25, 0.48, 0.92, 0.36))
	_glow(Vector2(w * 0.12, h * 0.12), minf(w, h) * 0.34, Color(0.55, 0.90, 1.0, 0.42))
	# Light diagonal beams add a glassy studio feel.
	draw_polygon(PackedVector2Array([Vector2(w * 0.1, 0), Vector2(w * 0.34, 0), Vector2(w * 0.06, h), Vector2(0, h)]),
		PackedColorArray([Color(1, 1, 1, 0.035), Color(1, 1, 1, 0.012), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)]))
	draw_polygon(PackedVector2Array([Vector2(w * 0.62, 0), Vector2(w * 0.8, 0), Vector2(w * 0.56, h * 0.72), Vector2(w * 0.5, h * 0.72)]),
		PackedColorArray([Color(1, 1, 1, 0.028), Color(1, 1, 1, 0.006), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)]))
	# Fine dot lattice along the bottom for a subtle tech texture.
	var spacing := 44.0
	var columns := int(w / spacing) + 1
	var rows := int(h * 0.34 / spacing) + 1
	for row in rows:
		var y := float(row) * spacing + spacing * 0.5
		var fade := float(row) / float(maxi(1, rows))
		for col in columns:
			var x := float(col) * spacing + (0.0 if row % 2 == 0 else spacing * 0.5)
			draw_circle(Vector2(x, y), 1.1, Color(1, 1, 1, 0.035 + 0.05 * fade))

func _glow(center: Vector2, radius: float, color: Color) -> void:
	for i in 8:
		var t := float(i + 1) / 8.0
		draw_circle(center, radius * t, Color(color.r, color.g, color.b, color.a * 0.16 * (1.0 - t * 0.6)))

func _draw_frame(w: float, h: float) -> void:
	# Stable, fixed frame: corner brackets and edge shading only. Nothing here
	# moves with tilt, so the player keeps a calm visual anchor.
	var top := Color(0.02, 0.05, 0.09, 0.0)
	var deep := Color(0.02, 0.05, 0.09, 0.42)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.16), Vector2(0, h * 0.16)]),
		PackedColorArray([deep, deep, top, top]))
	draw_polygon(PackedVector2Array([Vector2(0, h), Vector2(w, h), Vector2(w, h * 0.86), Vector2(0, h * 0.86)]),
		PackedColorArray([Color(0.02, 0.05, 0.09, 0.32), Color(0.02, 0.05, 0.09, 0.32), top, top]))
	var inset := 16.0
	var arm := minf(w, h) * 0.055
	var c := Color(accent.r, accent.g, accent.b, 0.85)
	var line := Color(accent.r, accent.g, accent.b, 0.38)
	for corner in 4:
		var right := corner % 2 == 1
		var bottom := corner >= 2
		var x := (w - inset) if right else inset
		var y := (h - inset) if bottom else inset
		var dx := -1.0 if right else 1.0
		var dy := -1.0 if bottom else 1.0
		draw_line(Vector2(x, y), Vector2(x + dx * arm, y), c, 2.0, true)
		draw_line(Vector2(x, y), Vector2(x, y + dy * arm), c, 2.0, true)
		draw_line(Vector2(x + dx * 4.0, y + dy * 4.0), Vector2(x + dx * (arm + 10.0), y + dy * 4.0), line, 1.0, true)
		draw_line(Vector2(x + dx * 4.0, y + dy * 4.0), Vector2(x + dx * 4.0, y + dy * (arm + 10.0)), line, 1.0, true)
