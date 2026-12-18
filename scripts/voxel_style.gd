extends RefCounted
# Minecraft-like voxel art kit (v3).
# Every surface is a sharp pixel-art block texture generated procedurally once
# and cached. Materials use TEXTURE_FILTER_NEAREST so each texel stays crisp
# on the 16x16 block grid. No external images are loaded here.
static var _textures: Dictionary = {}
static var _tints: Dictionary = {}
const N := 16

static func _h(x: int, y: int, seed: int) -> int:
	var n: int = (x * 374761393 + y * 668265263 + seed * 974711) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return (n ^ (n >> 16)) & 0x7fffffff

static func _pick(palette: Array, x: int, y: int, seed: int) -> Color:
	return palette[_h(x, y, seed) % palette.size()]

static func _speckle(img: Image, palette: Array, seed: int, x0: int = 0, y0: int = 0, x1: int = N, y1: int = N) -> void:
	for y in range(y0, y1):
		for x in range(x0, x1):
			img.set_pixel(x, y, _pick(palette, x, y, seed))

static func _has(name: String) -> bool:
	match name:
		"grass_top", "grass_side", "dirt", "stone", "cobble", "paving", "brick", "sand", "snow", "ice", \
		"plank", "log", "log_top", "leaf", "cloth", "face", "skin", "hair", "metal", "iron", "pancake", \
		"toast", "roof", "gold", "emerald", "rock", "board", "ski", "water", "sky", "planet", "moon", \
		"checker", "stripe", "grass_path", "lava":
			return true
	return false

static func has_tex(name: String) -> bool:
	return _has(name)

static func _make(name: String) -> Image:
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	match name:
		"grass_top":
			_speckle(img, [Color("#5aa03c"), Color("#68b046"), Color("#4d8f34"), Color("#74bd50"), Color("#4a8a31")], 11)
		"grass_side":
			_speckle(img, [Color("#8a6142"), Color("#7a5437"), Color("#9b6f4c"), Color("#6f4b31")], 21, 0, 4, N, N)
			for x in N:
				var edge: int = 2 + _h(x, 0, 7) % 3
				for y in N:
					if y < edge:
						img.set_pixel(x, y, _pick([Color("#5aa03c"), Color("#68b046"), Color("#4d8f34"), Color("#74bd50")], x, y, 11))
					elif y == edge:
						img.set_pixel(x, y, Color("#4a8a31"))
		"dirt":
			_speckle(img, [Color("#8a6142"), Color("#7a5437"), Color("#9b6f4c"), Color("#6f4b31")], 21)
		"stone":
			_speckle(img, [Color("#7f8387"), Color("#73777b"), Color("#8b8f93"), Color("#696d71"), Color("#94989c")], 31)
		"cobble":
			for y in N:
				for x in N:
					var bx: int = x / 8
					var by: int = y / 8
					if x % 8 == 0 or y % 8 == 0:
						img.set_pixel(x, y, Color("#55595d"))
					else:
						var base: Array = [[Color("#83878b"), Color("#787c80"), Color("#8f9397")], [Color("#777b7f"), Color("#8a8e92"), Color("#6d7175")], [Color("#8a8e92"), Color("#7d8185"), Color("#95999d")], [Color("#7d8185"), Color("#898d91"), Color("#72767a")]]
						img.set_pixel(x, y, _pick(base[(bx + by * 2) % 4], x, y, 41 + bx + by))
		"paving":
			for y in N:
				for x in N:
					var row: int = y / 4
					var xx: int = (x + (row % 2) * 4) % N
					if y % 4 == 3 or xx % 8 == 7:
						img.set_pixel(x, y, Color("#8e8779"))
					else:
						img.set_pixel(x, y, _pick([Color("#c2b9a7"), Color("#b3aa97"), Color("#d0c7b4"), Color("#a79e8c")], x, y, 51 + row))
		"brick":
			for y in N:
				for x in N:
					var row: int = y / 4
					var xx: int = (x + (row % 2) * 4) % N
					if y % 4 == 3 or xx % 8 == 7:
						img.set_pixel(x, y, Color("#c9b7a6"))
					else:
						img.set_pixel(x, y, _pick([Color("#9c4a3a"), Color("#a95444"), Color("#8d4032"), Color("#b25e4c")], x, y, 61 + row))
		"sand":
			_speckle(img, [Color("#e2d29a"), Color("#d4c286"), Color("#efe1ad"), Color("#cbb87e")], 71)
		"snow":
			_speckle(img, [Color("#f4f9ff"), Color("#e9f2fa"), Color("#dce8f3"), Color("#ffffff")], 81)
		"ice":
			for y in N:
				for x in N:
					var band: int = (x + y) % 8
					var c: Color = Color("#9fd7f2") if band > 1 else Color("#c8eeff")
					if band == 0: c = Color("#ffffff")
					img.set_pixel(x, y, c)
		"plank":
			for y in N:
				for x in N:
					var row: int = y / 4
					var c: Color = _pick([Color("#b8875a"), Color("#a97a4e"), Color("#c4956a")], x, y, 91 + row)
					var joint: int = 3 if row % 2 == 0 else 11
					if y % 4 == 3 or x == joint:
						c = Color("#7d5532")
					img.set_pixel(x, y, c)
		"log":
			for y in N:
				for x in N:
					var c: Color = _pick([Color("#6b4b2f"), Color("#5a3d25"), Color("#7c5838"), Color("#4e3420")], x * 3, 0, 101)
					if _h(x, y, 103) % 11 == 0: c = Color("#452e1c")
					img.set_pixel(x, y, c)
		"log_top":
			for y in N:
				for x in N:
					var d: int = maxi(absi(x - 7), absi(y - 7))
					var c: Color
					if d >= 7: c = Color("#6b4b2f")
					elif (d % 2) == 0: c = Color("#c9a672")
					else: c = Color("#a98452")
					img.set_pixel(x, y, c)
		"leaf":
			for y in N:
				for x in N:
					var c: Color = _pick([Color("#2f6b3a"), Color("#3f8047"), Color("#245531"), Color("#4c9450")], x, y, 111)
					if _h(x, y, 113) % 7 == 0: c = Color("#173822")
					img.set_pixel(x, y, c)
		"cloth":
			for y in N:
				for x in N:
					var v: float = 0.94 if (x + y) % 2 == 0 else 0.83
					if x % 4 == 0 or y % 4 == 0: v = 0.72
					elif x % 4 == 2 and y % 4 == 2: v = 1.0
					img.set_pixel(x, y, Color(v, v, v))
		"face":
			_speckle(img, [Color("#e3a983"), Color("#dca07a"), Color("#eab28c"), Color("#d3986f")], 121)
			for p in [[4, 6], [5, 6], [10, 6], [11, 6], [4, 7], [5, 7], [10, 7], [11, 7]]:
				img.set_pixel(p[0], p[1], Color("#33231d"))
			img.set_pixel(4, 6, Color("#f3f0ea"))
			img.set_pixel(10, 6, Color("#f3f0ea"))
			for x in [6, 7, 8, 9]:
				img.set_pixel(x, 11, Color("#8a5346"))
			img.set_pixel(7, 12, Color("#8a5346"))
			img.set_pixel(8, 12, Color("#8a5346"))
			img.set_pixel(7, 9, Color("#cc8f68"))
			img.set_pixel(8, 9, Color("#cc8f68"))
		"skin":
			_speckle(img, [Color("#dca57e"), Color("#d39a73"), Color("#e4b08a"), Color("#c98f68")], 131)
		"hair":
			_speckle(img, [Color("#3a2f26"), Color("#2e251e"), Color("#463a2f"), Color("#33291f")], 141)
		"metal":
			for y in N:
				for x in N:
					var c: Color = _pick([Color("#8d969c"), Color("#848d93"), Color("#96a0a6")], x, y, 151)
					if y % 8 == 1: c = Color("#666e74")
					if y % 8 == 2: c = Color("#aab3b8")
					img.set_pixel(x, y, c)
			for p in [[2, 5], [13, 5], [2, 12], [13, 12]]:
				img.set_pixel(p[0], p[1], Color("#d5dde1"))
				img.set_pixel(p[0], p[1] + 1, Color("#5d6469"))
		"iron":
			_speckle(img, [Color("#3a4146"), Color("#2f353a"), Color("#444c52"), Color("#565f66")], 161)
			for p in [[3, 4], [10, 9], [6, 12], [12, 3]]:
				img.set_pixel(p[0], p[1], Color("#6b757c"))
		"pancake":
			_speckle(img, [Color("#e8b970"), Color("#d79e52"), Color("#f2c98a"), Color("#c98a3f")], 171)
			for y in range(5, 9):
				for x in range(5, 9):
					if _h(x, y, 173) % 3 != 0: img.set_pixel(x, y, Color("#a8642a"))
		"toast":
			_speckle(img, [Color("#f0d7a3"), Color("#e3c283"), Color("#d2ac6a"), Color("#f7e3ba")], 181)
		"roof":
			for y in N:
				for x in N:
					var row: int = y / 4
					var xx: int = (x + (row % 2) * 4) % N
					var c: Color = _pick([Color("#8f4a3a"), Color("#7c3e30"), Color("#a2564a")], x, y, 191 + row)
					if y % 4 == 3 or xx % 8 == 7: c = Color("#5f2f25")
					img.set_pixel(x, y, c)
		"gold":
			_speckle(img, [Color("#f2c34a"), Color("#ffd96a"), Color("#d9a52e"), Color("#fff0a8")], 201)
		"emerald":
			_speckle(img, [Color("#3fdc9a"), Color("#2bb87f"), Color("#7af2c2"), Color("#1f9c6b")], 211)
		"rock":
			_speckle(img, [Color("#8a8f92"), Color("#767b7e"), Color("#a0a5a8"), Color("#656a6d")], 221)
			for i in 5:
				var cx: int = _h(i, 1, 223) % N
				var cy: int = _h(i, 2, 223) % N
				img.set_pixel(cx, cy, Color("#575c5f"))
		"board":
			for y in N:
				for x in N:
					var c: Color = Color("#f4ead2")
					if y >= 6 and y <= 9: c = Color("#2b8aa0")
					if y == 5 or y == 10: c = Color("#e8813c")
					if x == 15 or y == 15: c = Color("#c9b997")
					img.set_pixel(x, y, c)
		"ski":
			for y in N:
				for x in N:
					var c: Color = Color("#f6f7f8")
					if y < 3: c = Color("#f08a3c")
					if x == 0 or x == 15: c = Color("#c8d0d6")
					img.set_pixel(x, y, c)
			for y in range(6, 10):
				for x in range(5, 11):
					if y == 6 or y == 9 or x == 5 or x == 10: img.set_pixel(x, y, Color("#273947"))
		"water":
			for y in N:
				for x in N:
					var w: int = (x + y * 2) % 8
					var c: Color = Color("#3a8fc4")
					if w < 2: c = Color("#61b6e0")
					elif w == 4: c = Color("#84c8ec")
					elif w == 6: c = Color("#2a6fa3")
					img.set_pixel(x, y, c)
		"sky":
			_speckle(img, [Color("#8fd0f0"), Color("#9dd8f4"), Color("#82c6ea")], 241)
			for p in [[2, 3], [3, 3], [4, 3], [3, 4], [10, 9], [11, 9], [12, 9], [11, 10], [12, 10], [6, 12], [7, 12]]:
				img.set_pixel(p[0], p[1], Color("#ffffff"))
		"planet":
			for y in N:
				for x in N:
					var c: Color = Color("#2f6fb4")
					var land: bool = (x * 5 + y * 3 + (x * y) % 7) % 11 < 4
					if land: c = _pick([Color("#4c9a4a"), Color("#3f8a3f"), Color("#66ae58")], x, y, 251)
					if _h(x, y, 253) % 17 == 0: c = Color("#ffffff")
					img.set_pixel(x, y, c)
		"moon":
			_speckle(img, [Color("#b8c4cc"), Color("#a6b2ba"), Color("#c9d4da"), Color("#939fa8")], 261)
			for p in [[4, 5], [5, 5], [4, 6], [11, 10], [12, 10], [12, 11], [8, 2], [2, 11]]:
				img.set_pixel(p[0], p[1], Color("#87939c"))
		"checker":
			for y in N:
				for x in N:
					var v: float = 0.96 if ((x / 4) + (y / 4)) % 2 == 0 else 0.70
					img.set_pixel(x, y, Color(v, v, v))
		"stripe":
			for y in N:
				for x in N:
					var v: float = 0.97 if (x % 4) < 2 else 0.72
					img.set_pixel(x, y, Color(v, v, v))
		"grass_path":
			_speckle(img, [Color("#b59a6a"), Color("#a68a5c"), Color("#c4aa7a"), Color("#94794e")], 271)
		"lava":
			_speckle(img, [Color("#ff8a3c"), Color("#ffb347"), Color("#e2601f"), Color("#ffd166")], 281)
		_:
			_speckle(img, [Color("#8d969c"), Color("#7f888e"), Color("#9aa3a9")], 291)
	return img

static func tex(name: String) -> ImageTexture:
	if not _textures.has(name):
		var img := _make(name if _has(name) else "stone")
		img.generate_mipmaps()
		_textures[name] = ImageTexture.create_from_image(img)
	return _textures[name]

# Apply a sharp 16x16 pixel-block texture to a StandardMaterial3D.
static func apply(m: StandardMaterial3D, name: String, tile: float = 1.0) -> void:
	if m == null: return
	var key: String = name if _has(name) else "stone"
	m.albedo_texture = tex(key)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.texture_repeat = true
	if not is_equal_approx(tile, 1.0):
		m.uv1_scale = Vector3(tile, tile, 1.0)

# Tint a shared pixel texture (cloth / checker / stripe) with one colour.
static func cloth_material(key: String, color: Color, rough: float = 0.9, tex_name: String = "cloth") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	apply(m, tex_name)
	return m

# Convenience: build a 5x5 square block ring (voxel portal / landing pad).
static func ring_cells(inner: float, count: int = 4) -> Array:
	# Returns Rect2 on the ground plane (x, z) for a square ring of blocks.
	var cells: Array = []
	var step: float = inner * 2.0 / float(maxi(1, count - 1))
	var half: float = inner
	for i in count:
		var t: float = -half + step * float(i)
		cells.append(Vector2(t, -half))
		cells.append(Vector2(t, half))
		if i > 0 and i < count - 1:
			cells.append(Vector2(-half, t))
			cells.append(Vector2(half, t))
	return cells
