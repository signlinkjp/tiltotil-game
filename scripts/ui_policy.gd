extends RefCounted
# Pixel safe rect -> logical canvas margins. Bounds may have a nonzero origin.
static func safe_insets(safe: Rect2i, bounds: Rect2i, logical: Vector2) -> Vector4i:
	var base:=Vector4i(24,24,24,24)
	if bounds.size.x<=0 or bounds.size.y<=0 or logical.x<=0 or logical.y<=0 or not safe.has_area(): return base
	var clipped:=bounds.intersection(safe)
	if not clipped.has_area(): return base
	var sx:=logical.x/float(bounds.size.x)
	var sy:=logical.y/float(bounds.size.y)
	var result:=base+Vector4i(roundi((clipped.position.x-bounds.position.x)*sx),roundi((clipped.position.y-bounds.position.y)*sy),roundi((bounds.end.x-clipped.end.x)*sx),roundi((bounds.end.y-clipped.end.y)*sy))
	# During rotation the OS can briefly report the old orientation's rect.
	if result.x+result.z>logical.x*0.5 or result.y+result.w>logical.y*0.5: return base
	return result

static func format_score(unit: String, score: float, show_maze_points:=true) -> String:
	match unit:
		"time": return "%.1f s"%score
		"distance": return "%.1f m"%score
		"water": return "%.0f%%"%score
		"maze": return "%d pt"%roundi(score) if show_maze_points else ""
		_: return "%d"%roundi(score)
