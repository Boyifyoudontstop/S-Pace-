extends RefCounted
## 1950s atomic-age palette, procedural textures and materials for the station interior.
const CREAM := Color(0.93, 0.88, 0.74)
const TEAL := Color(0.16, 0.58, 0.56)
const TEAL_D := Color(0.07, 0.28, 0.31)
const CHERRY := Color(0.85, 0.10, 0.14)
const BAKE := Color(0.20, 0.10, 0.07)
const CHROME := Color(0.86, 0.89, 0.92)
const BRASS := Color(0.82, 0.62, 0.28)
const AMBER := Color(1.0, 0.74, 0.34)
const INK := Color(0.04, 0.09, 0.11)

static var _mats := {}
static var _font: SystemFont

static func font() -> SystemFont:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(["Rockwell Extra Bold", "Rockwell", "Bauhaus 93", "Impact", "Arial Black"])
		_font.font_weight = 800
	return _font

static func _tex(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## Riveted panel: 0.5 m panels, groove seams, rivets along the seams. UVs are in metres.
static func _panel(base: Color) -> Array:
	var n := 192
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var hv := PackedFloat32Array()
	hv.resize(n * n)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.05
	for y in n:
		for x in n:
			var u := float(x) / n
			var v := float(y) / n
			var c := base * (1.0 + noise.get_noise_2d(x, y) * 0.06)
			c.a = 1.0
			var hh := 0.55
			var fu := fposmod(u, 0.5)
			var fv := fposmod(v, 0.5)
			var du := minf(fu, 0.5 - fu)
			var dv := minf(fv, 0.5 - fv)
			var dseam := minf(du, dv)
			if dseam < 0.006:
				c *= 0.5
				hh = 0.15
			elif dseam < 0.012:
				c *= 1.07
				hh = 0.7
			# rivets
			var rd := 9.0
			var ru := absf(du - 0.035)
			var rv := absf(fposmod(v, 0.125) - 0.0625)
			rd = minf(rd, sqrt(ru * ru + rv * rv))
			var rv2 := absf(dv - 0.035)
			var ru2 := absf(fposmod(u, 0.125) - 0.0625)
			rd = minf(rd, sqrt(ru2 * ru2 + rv2 * rv2))
			if rd < 0.0085:
				var k := 1.0 - rd / 0.0085
				c = c.lerp(Color(1, 1, 0.95), 0.25 + 0.3 * k)
				hh = 0.6 + 0.4 * k
			elif rd < 0.012:
				c *= 0.7
			img.set_pixel(x, y, c)
			hv[y * n + x] = hh
	var nimg := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var dx: float = hv[y * n + (x + 1) % n] - hv[y * n + (x + n - 1) % n]
			var dy: float = hv[((y + 1) % n) * n + x] - hv[((y + n - 1) % n) * n + x]
			var nv := Vector3(-dx * 2.5, -dy * 2.5, 1.0).normalized()
			nimg.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5))
	return [_tex(img), _tex(nimg)]

static func _checker() -> Array:
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var nimg := Image.create(n, n, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.08
	var grime := FastNoiseLite.new()
	grime.frequency = 0.02
	grime.seed = 5
	var half := n / 2.0
	for y in n:
		for x in n:
			var cx := int(x / half)
			var cy := int(y / half)
			var light := (cx + cy) % 2 == 0
			var c: Color = Color(0.66, 0.62, 0.5) if light else Color(0.07, 0.27, 0.27)
			# per-tile tone drift, fine speckle and grime
			c *= 1.0 + (float((cx * 7 + cy * 13) % 5) - 2.0) * 0.025
			c *= 1.0 + noise.get_noise_2d(x, y) * 0.07 + grime.get_noise_2d(x, y) * 0.12
			var gx := fposmod(float(x), half)
			var gy := fposmod(float(y), half)
			var dg := minf(minf(gx, half - gx), minf(gy, half - gy))
			var hh := 1.0
			if dg < 1.5:
				c *= 0.45
				hh = 0.0
			elif dg < 3.0:
				hh = 0.6 + dg * 0.13
			c.a = 1.0
			img.set_pixel(x, y, c)
			var s := hh
			nimg.set_pixel(x, y, Color(0.5, 0.5, 1.0))
			if dg < 3.0:
				var side := Vector2(0.0, 0.0)
				if dg == gx:
					side.x = 1.0
				elif dg == half - gx:
					side.x = -1.0
				elif dg == gy:
					side.y = 1.0
				else:
					side.y = -1.0
				var tilt := (1.0 - s) * 0.5 if dg >= 1.5 else 0.0
				nimg.set_pixel(x, y, Color(0.5 - side.x * tilt, 0.5 - side.y * tilt, 1.0))
	return [_tex(img), _tex(nimg)]

static func _std(c: Color, metal := 0.0, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m

static func m(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var r: StandardMaterial3D
	match key:
		"cream", "teal", "dark":
			var base: Color = {"cream": Color(0.70, 0.67, 0.6), "teal": Color(0.11, 0.42, 0.41), "dark": TEAL_D}[key]
			r = _std(Color.WHITE, 0.15, 0.5)
			var t: Array = _panel(base)
			r.albedo_texture = t[0]
			r.normal_enabled = true
			r.normal_texture = t[1]
			r.normal_scale = 0.8
		"floor":
			r = _std(Color.WHITE, 0.0, 0.42)
			r.metallic_specular = 0.35
			var ft: Array = _checker()
			r.albedo_texture = ft[0]
			r.normal_enabled = true
			r.normal_texture = ft[1]
			r.normal_scale = 0.6
		"chrome": r = _std(Color(0.66, 0.69, 0.72), 0.9, 0.4)
		"steel": r = _std(Color(0.42, 0.45, 0.47), 0.85, 0.45)
		"bake": r = _std(BAKE, 0.0, 0.22)
		"cherry": r = _std(Color(0.72, 0.09, 0.12), 0.1, 0.35)
		"brass": r = _std(BRASS, 1.0, 0.3)
		"cream_s": r = _std(Color(0.72, 0.68, 0.58), 0.0, 0.5)
		"teal_s": r = _std(Color(0.11, 0.42, 0.41), 0.1, 0.42)
		"black": r = _std(Color(0.02, 0.02, 0.025), 0.0, 0.5)
		"rubber": r = _std(Color(0.08, 0.08, 0.09), 0.0, 0.9)
		"leaf": r = _std(Color(0.25, 0.7, 0.25), 0.0, 0.6)
		"soil": r = _std(Color(0.22, 0.14, 0.09), 0.0, 0.9)
		"white": r = _std(Color(0.7, 0.71, 0.72), 0.0, 0.55)
		"solar":
			# photovoltaic cells: deep blue with silver busbars, 0.25 m cells (UVs are metres)
			r = _std(Color.WHITE, 0.1, 0.55)
			var n := 128
			var img := Image.create(n, n, false, Image.FORMAT_RGB8)
			for y in n:
				for x in n:
					var fx := fposmod(float(x), n / 4.0)
					var fy := fposmod(float(y), n / 4.0)
					var c := Color(0.05, 0.11, 0.34).lerp(Color(0.12, 0.25, 0.55), float(y % 32) / 64.0)
					if fx < 1.5 or fy < 1.5:
						c = Color(0.72, 0.76, 0.8)
					elif fposmod(float(x), n / 12.0) < 0.8:
						c = Color(0.55, 0.62, 0.7)
					img.set_pixel(x, y, c)
			r.albedo_texture = _tex(img)
			r.emission_enabled = true
			r.emission = Color(0.04, 0.1, 0.3)
			r.emission_energy_multiplier = 0.8
		"ghost":
			r = _std(Color(0.2, 0.9, 0.85, 0.22), 0.0, 0.5)
			r.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			r.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			r.cull_mode = BaseMaterial3D.CULL_DISABLED
		_: r = _std(Color.MAGENTA)
	r.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = r
	return r

## A fresh emissive material (not cached: callers animate its energy).
static func glow(c: Color, energy := 2.0) -> StandardMaterial3D:
	var r := _std(c * 0.35, 0.0, 0.4)
	r.emission_enabled = true
	r.emission = c
	r.emission_energy_multiplier = energy
	return r
