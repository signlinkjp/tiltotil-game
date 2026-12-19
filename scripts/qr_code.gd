extends RefCounted
# v7: Minimal QR Code encoder (byte mode, error-correction level L, versions 1-4).
# No external plugin or SDK: the matrix is generated in GDScript so the versus
# lobby can show a real, scannable QR code for the room payload.
# Payload used by TILTOTIL!!: "tiltotil://versus?room=ABC234" (29 bytes) -> v2.
#
# Public API:
#   QrCode.encode_text(text) -> Array (size x size of bool, true = dark) or []
#   QrCode.to_image(matrix, scale := 8, border := 4) -> Image
#   QrCode.to_texture(matrix, scale := 8, border := 4) -> ImageTexture
#   QrCode.size_for(matrix) -> int
const ECC_L := 1  # QR format bits for error-correction level L

# Version tables for level L (versions 1-4, single RS block each).
const TOTAL_CODEWORDS := [26, 44, 70, 100]
const DATA_CODEWORDS := [19, 34, 55, 80]
const EC_CODEWORDS := [7, 10, 15, 20]
const MAX_BYTES := [17, 32, 53, 78]

static func _gf_mul(a: int, b: int) -> int:
	var r := 0
	var x := a & 0xFF
	var y := b & 0xFF
	while y != 0:
		if (y & 1) != 0:
			r ^= x
		y >>= 1
		x <<= 1
		if (x & 0x100) != 0:
			x ^= 0x11D
	return r & 0xFF

static func _rs_generator(degree: int) -> Array:
	var result: Array = []
	result.resize(degree)
	for i in degree:
		result[i] = 0
	result[degree - 1] = 1
	var root := 1
	for i in degree:
		for j in degree:
			result[j] = _gf_mul(int(result[j]), root)
			if j + 1 < degree:
				result[j] = int(result[j]) ^ int(result[j + 1])
		root = _gf_mul(root, 0x02)
	return result

static func _rs_remainder(data: Array, gen: Array) -> Array:
	var rem: Array = []
	for i in gen.size():
		rem.append(0)
	for b in data:
		var factor := int(b) ^ int(rem[0])
		rem.pop_front()
		rem.append(0)
		for i in gen.size():
			rem[i] = int(rem[i]) ^ _gf_mul(int(gen[i]), factor)
	return rem

static func _choose_version(byte_len: int) -> int:
	for v in range(1, 5):
		if byte_len <= int(MAX_BYTES[v - 1]):
			return v
	return 0

static func _data_bits(text: String) -> Dictionary:
	var bytes := text.to_utf8_buffer()
	var n := bytes.size()
	var ver := _choose_version(n)
	if ver == 0:
		return {}
	var data: Array = []
	var cur := 0
	var nbits := 0
	# Mode indicator 0100 (byte mode), 8-bit character count (versions 1-9).
	for bit in [0, 1, 0, 0]:
		cur = (cur << 1) | int(bit)
		nbits += 1
		if nbits == 8:
			data.append(cur)
			cur = 0
			nbits = 0
	for i in range(7, -1, -1):
		cur = (cur << 1) | ((n >> i) & 1)
		nbits += 1
		if nbits == 8:
			data.append(cur)
			cur = 0
			nbits = 0
	for b in bytes:
		for i in range(7, -1, -1):
			cur = (cur << 1) | ((int(b) >> i) & 1)
			nbits += 1
			if nbits == 8:
				data.append(cur)
				cur = 0
				nbits = 0
	var capacity_bits := int(DATA_CODEWORDS[ver - 1]) * 8
	var used_bits := data.size() * 8 + nbits
	# Terminator: up to 4 zero bits.
	var term := mini(4, capacity_bits - used_bits)
	for i in term:
		cur = (cur << 1)
		nbits += 1
		if nbits == 8:
			data.append(cur)
			cur = 0
			nbits = 0
	# Pad with zero bits to the next byte boundary.
	if nbits > 0:
		cur = cur << (8 - nbits)
		data.append(cur & 0xFF)
		cur = 0
		nbits = 0
	# Pad bytes 0xEC, 0x11 until the data codeword count is filled.
	var pad := 0
	while data.size() < int(DATA_CODEWORDS[ver - 1]):
		data.append(0xEC if pad % 2 == 0 else 0x11)
		pad += 1
	return {"version": ver, "data": data}

static func _make_codewords(text: String) -> Dictionary:
	var info := _data_bits(text)
	if info.is_empty():
		return {}
	var ver: int = int(info.version)
	var data: Array = info.data
	var gen := _rs_generator(int(EC_CODEWORDS[ver - 1]))
	var ecc := _rs_remainder(data, gen)
	var all: Array = []
	all.append_array(data)
	all.append_array(ecc)
	return {"version": ver, "codewords": all}

static func _format_bits(mask: int) -> int:
	var data := (ECC_L << 3) | (mask & 7)
	var rem := data
	for i in 10:
		rem = (rem << 1) ^ ((rem >> 9) * 0x537)
	return ((data << 10) | (rem & 0x3FF)) ^ 0x5412

static func _put(matrix: Array, fn: Array, x: int, y: int, dark: bool) -> void:
	var size := matrix.size()
	if x < 0 or y < 0 or x >= size or y >= size:
		return
	matrix[y][x] = dark
	fn[y][x] = true

static func _draw_function_patterns(matrix: Array, fn: Array, ver: int, mask: int) -> void:
	var size := matrix.size()
	# Finder patterns + separators (drawn as the 9x9 corner blocks around 7x7).
	for corner in [[0, 0], [1, 0], [0, 1]]:
		var cx: int = corner[0]
		var cy: int = corner[1]
		var ox := 0 if cx == 0 else size - 7
		var oy := 0 if cy == 0 else size - 7
		for dy in range(-1, 8):
			for dx in range(-1, 8):
				var x := ox + dx
				var y := oy + dy
				if x < 0 or y < 0 or x >= size or y >= size:
					continue
				var dark := false
				if dx >= 0 and dx < 7 and dy >= 0 and dy < 7:
					var dist := maxi(absi(dx - 3), absi(dy - 3))
					dark = dist != 2
				_put(matrix, fn, x, y, dark)
	# Alignment pattern (versions 2-4: single pattern at (size-7, size-7)).
	if ver >= 2:
		var c := size - 7
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var dist2 := maxi(absi(dx), absi(dy))
				_put(matrix, fn, c + dx, c + dy, dist2 != 1)
	# Timing patterns.
	for i in range(8, size - 8):
		_put(matrix, fn, i, 6, i % 2 == 0)
		_put(matrix, fn, 6, i, i % 2 == 0)
	# Format information (15 bits, two copies) and the fixed dark module.
	var bits := _format_bits(mask)
	for i in range(0, 6):
		_put(matrix, fn, 8, i, ((bits >> i) & 1) != 0)
	_put(matrix, fn, 8, 7, ((bits >> 6) & 1) != 0)
	_put(matrix, fn, 8, 8, ((bits >> 7) & 1) != 0)
	_put(matrix, fn, 7, 8, ((bits >> 8) & 1) != 0)
	for i in range(9, 15):
		_put(matrix, fn, 14 - i, 8, ((bits >> i) & 1) != 0)
	for i in range(0, 8):
		_put(matrix, fn, size - 1 - i, 8, ((bits >> i) & 1) != 0)
	for i in range(8, 15):
		_put(matrix, fn, 8, size - 15 + i, ((bits >> i) & 1) != 0)
	_put(matrix, fn, 8, size - 8, true)

# Mask pattern 0 ((x + y) mod 2 == 0) is fixed for every code we emit.
static func _mask_bit(_mask: int, x: int, y: int) -> bool:
	return (x + y) % 2 == 0

static func encode_text(text: String) -> Array:
	var info := _make_codewords(text)
	if info.is_empty():
		return []
	var ver: int = int(info.version)
	var codewords: Array = info.codewords
	var size := 21 + (ver - 1) * 4
	var matrix: Array = []
	var fn: Array = []
	for y in size:
		var row: Array = []
		var frow: Array = []
		for x in size:
			row.append(false)
			frow.append(false)
		matrix.append(row)
		fn.append(frow)
	var mask := 0
	_draw_function_patterns(matrix, fn, ver, mask)
	# Place data bits in the two-column zigzag (right to left).
	var bit_index := 0
	var total_bits := codewords.size() * 8
	var right := size - 1
	while right >= 1:
		if right == 6:
			right = 5
		for vert in size:
			for j in 2:
				var x := right - j
				var upward := ((right + 1) & 2) == 0
				var y := (size - 1 - vert) if upward else vert
				if not bool(fn[y][x]):
					var dark := false
					if bit_index < total_bits:
						var cw := int(codewords[bit_index >> 3])
						dark = ((cw >> (7 - (bit_index & 7))) & 1) != 0
						bit_index += 1
					if _mask_bit(mask, x, y):
						dark = not dark
					matrix[y][x] = dark
		right -= 2
	return matrix

static func size_for(matrix: Array) -> int:
	return matrix.size()

static func to_image(matrix: Array, scale: int = 8, border: int = 4) -> Image:
	var size := matrix.size()
	if size == 0:
		return Image.new()
	var dim := (size + border * 2) * scale
	var img := Image.create(dim, dim, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	for y in size:
		for x in size:
			if bool(matrix[y][x]):
				img.fill_rect(Rect2i((x + border) * scale, (y + border) * scale, scale, scale), Color(0.02, 0.05, 0.08, 1.0))
	return img

static func to_texture(matrix: Array, scale: int = 8, border: int = 4) -> ImageTexture:
	if matrix.is_empty():
		return ImageTexture.new()
	return ImageTexture.create_from_image(to_image(matrix, scale, border))
