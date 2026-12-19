extends Control
# v8: static celebratory backdrop for clear results (rays + confetti dots).
# Drawn behind the result cards; respects Settings > Effects (not added when OFF).

var accent := Color("#5fe3cb")
var accent2 := Color("#ffd166")
var center := Vector2(0.5, 0.30)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var c := Vector2(w * center.x, h * center.y)
	var reach := maxf(w, h) * 0.62
	# Soft radial glow.
	for i in 7:
		var t := float(i + 1) / 7.0
		draw_circle(c, reach * t, Color(accent.r, accent.g, accent.b, 0.055 * (1.0 - t * 0.5)))
	# Sunburst rays.
	var rays := 18
	for i in rays:
		var a0 := TAU * float(i) / float(rays)
		var a1 := a0 + TAU / float(rays) * 0.42
		var p1 := c + Vector2(cos(a0), sin(a0)) * reach
		var p2 := c + Vector2(cos(a1), sin(a1)) * reach
		var col := accent2 if i % 2 == 0 else accent
		col.a = 0.085
		draw_polygon(PackedVector2Array([c, p1, p2]), PackedColorArray([Color(col.r, col.g, col.b, 0.10), col, col]))
	# Confetti dots in two accent colours around the hero area.
	var count := 42
	for i in count:
		var ang := TAU * float(i) / float(count) + 0.35
		var dist := reach * (0.36 + 0.42 * float((i * 37) % 100) / 100.0)
		var p := c + Vector2(cos(ang) * w * 0.55, sin(ang) * h * 0.60).normalized() * dist
		if p.x < -8.0 or p.y < -8.0 or p.x > w + 8.0 or p.y > h + 8.0:
			continue
		var col2 := accent2 if i % 3 == 0 else accent.lightened(0.2)
		var radius := 2.0 + float(i % 4) * 0.9
		if i % 5 == 0:
			# Small rotated confetti diamond.
			var d := radius * 1.9
			draw_polygon(PackedVector2Array([p + Vector2(0, -d), p + Vector2(d, 0), p + Vector2(0, d), p + Vector2(-d, 0)]),
				PackedColorArray([Color(col2.r, col2.g, col2.b, 0.58), Color(col2.r, col2.g, col2.b, 0.58), Color(col2.r, col2.g, col2.b, 0.58), Color(col2.r, col2.g, col2.b, 0.58)]))
		else:
			draw_circle(p, radius, Color(col2.r, col2.g, col2.b, 0.52))
