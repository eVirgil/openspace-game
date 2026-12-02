class_name StallTextures
extends RefCounted
## Issue #355: what the traders' stalls are made of: sawn planks, sun-faded canvas
## and painted metal, drawn here once in code (no image files), the way
## CampTextures draws the camps.
##
## Every texture is grey around white and is tinted by the material's colour, so
## one texture serves every colour: a market of twelve stalls in six dyes builds
## three textures, once a run. All three are triplanar in the mesh's own space at
## one tile per metre (canvas: 1.5 m), so a board's grain runs along its own
## length however the stall is turned, and a 4 m counter shows four tiles, not
## one stretched one. LookMaterials.wood / canvas / painted are the way in: they
## run the colour through the town's style first.

const SIZE := 128
const BOARD := 32              ## px: four boards a tile, 25 cm each

static var _mats: Dictionary = {}
static var _tex: Dictionary = {}


## Planks: boards along the grain (V), dark seams between them, a butt joint and
## its nails somewhere up each board, a knot or two, each board a shade apart.
static func planks(color: Color, roughness: float = 0.85) -> StandardMaterial3D:
	var key := "planks_%s_%s" % [color.to_html(), roughness]
	if _mats.has(key):
		return _mats[key]
	var t: Array = _planks_tex()
	var m := _triplanar(color, t[0], t[1], 1.0)
	m.roughness = roughness
	_mats[key] = m
	return m


## Canvas for canopies and drapes: a loose weave, two wide stripes a shade lighter
## (where the sun bleached it), slubs, and stains. Two-sided and backlit like
## LookMaterials.cloth, so a canopy still glows its own dye with the sun behind it.
static func canvas(color: Color) -> StandardMaterial3D:
	var key := "canvas_" + color.to_html()
	if _mats.has(key):
		return _mats[key]
	var m := _triplanar(color, _canvas_tex(), null, 1.0 / 1.5)
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.backlight_enabled = true
	m.backlight = color.lightened(0.2)
	_mats[key] = m
	return m


## Painted metal: half-metre panels with seams and rivets, paint chipped to the
## lighter metal under it, scratches, and grime.
static func painted(color: Color, roughness: float = 0.6, metallic: float = 0.4) -> StandardMaterial3D:
	var key := "painted_%s_%s_%s" % [color.to_html(), roughness, metallic]
	if _mats.has(key):
		return _mats[key]
	var t: Array = _metal_tex()
	var m := _triplanar(color, t[0], t[1], 1.0)
	m.roughness = roughness
	m.metallic = metallic
	_mats[key] = m
	return m


# ------------------------------------------------------------------ the wares' finishes

## The wares on the counters (pots, baskets, bolts, cans, fruit) wear these: small
## tiles drawn once a run, grey around white and tinted like the rest, in the same
## two shader kinds as the planks (albedo + normal, triplanar) and the canvas
## (backlit, two-sided, triplanar), so no new shader compiles. Each tile is sized
## to its ware and offset so its motif lands on a centred mesh's middle (a pot's
## belly, a strip's centre line).
const WARE_SIZE := 64
const GLAZE_TILE := 0.26       ## m: a band of zigzag between two painted stripes, round a pot's belly
const WEAVE_TILE := 0.2        ## m: eight strands, a basket's
const SACK_TILE := 0.12        ## the same weave, burlap-fine
const RUG_TILE := 0.36         ## m: a row of diamonds between stripes
const TIN_TILE := 0.3          ## m: rolled ribs every 3.75 cm and a seam
const MOTTLE_TILE := 0.16      ## m: blotches and pores


## Painted pottery: a zigzag band round the belly between two dark stripes, a thin
## line lower down, fine throwing rings and speckle in the clay.
static func glaze(color: Color, roughness: float = 0.7) -> StandardMaterial3D:
	return _ware("glaze", color, roughness, 0.0, GLAZE_TILE)


## Over-under weave, for baskets (`tile` WEAVE_TILE), sacks (SACK_TILE) and rope.
static func weave(color: Color, tile: float = WEAVE_TILE, roughness: float = 0.95) -> StandardMaterial3D:
	return _ware("weave", color, roughness, 0.0, tile)


## Rolled tin: ribs round a can or drum, a soldered seam, scuffs and grime.
static func tin(color: Color, roughness: float = 0.45, metallic: float = 0.55) -> StandardMaterial3D:
	return _ware("tin", color, roughness, metallic, TIN_TILE)


## Natural skin: fruit, bread crust, a heap of spice.
static func mottle(color: Color, roughness: float = 0.7) -> StandardMaterial3D:
	return _ware("mottle", color, roughness, 0.0, MOTTLE_TILE)


## A woven rug or dyed cloth: a row of diamonds between dark stripes, a fine weave.
## The canvas's kind (backlit, two-sided), for bolts, folded cloth and the strip
## along a back panel.
static func rug(color: Color) -> StandardMaterial3D:
	var key := "rug_" + color.to_html()
	if _mats.has(key):
		return _mats[key]
	var m := _triplanar(color, _ware_tex("rug")[0], null, 1.0 / RUG_TILE)
	m.uv1_offset = Vector3(0.5, 0.5, 0.5)
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.backlight_enabled = true
	m.backlight = color.lightened(0.2)
	_mats[key] = m
	return m


static func _ware(kind: String, color: Color, roughness: float, metallic: float, tile: float) -> StandardMaterial3D:
	var key := "%s_%s_%s_%s_%s" % [kind, color.to_html(), roughness, metallic, tile]
	if _mats.has(key):
		return _mats[key]
	var t: Array = _ware_tex(kind)
	var m := _triplanar(color, t[0], t[1], 1.0 / tile)
	m.uv1_offset = Vector3(0.5, 0.5, 0.5)
	m.roughness = roughness
	m.metallic = metallic
	_mats[key] = m
	return m


## [albedo, normal or null] for a ware's finish, drawn once a run.
static func _ware_tex(kind: String) -> Array:
	if _tex.has(kind):
		return _tex[kind]
	var n := WARE_SIZE
	var noise := _noise_img(60 + kind.length(), 0.12, 3, n).get_data()
	var fine := _noise_img(70 + kind.length(), 0.45, 1, n).get_data()
	var col := PackedByteArray()
	var hgt := PackedByteArray()
	col.resize(n * n * 3)
	hgt.resize(n * n * 3)
	for y in n:
		for x in n:
			var i := (y * n + x) * 3
			var a := noise[i] / 255.0
			var f := fine[i] / 255.0
			var vh: Vector2
			match kind:
				"glaze":
					vh = _px_glaze(x, y, a, f)
				"weave":
					vh = _px_weave(x, y, a, f)
				"tin":
					vh = _px_tin(x, y, a, f)
				"rug":
					vh = _px_rug(x, y, a, f)
				_:
					vh = _px_mottle(x, y, a, f)
			var v := int(clampf(vh.x, 0.0, 1.0) * 255.0)
			var h := int(clampf(vh.y, 0.0, 1.0) * 255.0)
			col[i] = v
			col[i + 1] = v
			col[i + 2] = int(v * (0.95 if kind == "weave" else 0.98))
			hgt[i] = h
			hgt[i + 1] = h
			hgt[i + 2] = h
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGB8, col)
	var normal: Texture2D = null
	if kind != "rug":
		normal = _normal_from(Image.create_from_data(n, n, false, Image.FORMAT_RGB8, hgt), 2.0)
	_tex[kind] = [_tex_from(img), normal]
	return _tex[kind]


## Each finish's pixel: (shade, height). Rows run up the ware; the tile's middle
## row (32) is where a centred mesh's middle lands.
static func _px_glaze(x: int, y: int, a: float, f: float) -> Vector2:
	var v := 0.86 + (a - 0.5) * 0.1 + (f - 0.5) * 0.06
	var h := 0.5 + sin(y * TAU / 5.0) * 0.12              # throwing rings
	var tri := absf(float(x % 16) - 8.0)                  # 0..8, a zigzag across the band
	var dy := y - 32
	if absi(dy) <= 9:
		v = 0.98 + (f - 0.5) * 0.04                       # the lighter slip band
		if absf(dy - (tri - 4.0)) < 1.4:
			v = 0.36                                      # the zigzag line
		elif dy > tri - 4.0:
			v = 0.62                                      # filled teeth below it
	if absi(dy) == 11 or absi(dy) == 12:
		v = 0.38                                          # the stripes either side
	if dy == -22:
		v = 0.5                                           # a thin line low down
	if f > 0.8:
		v *= 0.85                                         # speckle in the clay
	return Vector2(v, h)


static func _px_weave(x: int, y: int, a: float, f: float) -> Vector2:
	var cell := 8
	var cx := x / cell
	var cy := y / cell
	var across := float(y % cell) if (cx + cy) % 2 == 0 else float(x % cell)
	var along := float(x % cell) if (cx + cy) % 2 == 0 else float(y % cell)
	var round_ := sin((across + 0.5) / cell * PI)         # the strand's round face
	var v := (0.55 + round_ * 0.4) * (0.92 + (a - 0.5) * 0.2) * (0.96 + (f - 0.5) * 0.1)
	v *= 0.9 + 0.1 * sin(along / cell * PI)               # it dips under its neighbours at each end
	return Vector2(v, round_)


static func _px_tin(x: int, y: int, a: float, f: float) -> Vector2:
	var rib := sin(y * TAU / 8.0)
	var v := 0.82 + rib * 0.08 + (f - 0.5) * 0.06
	var h := 0.5 + rib * 0.4
	if x < 2:
		v *= 0.6                                          # the soldered seam
		h = 0.8
	if a > 0.62:
		v *= 1.0 - (a - 0.62) * 1.4                       # grime and rust
	if f > 0.86:
		v = 1.0                                           # bright scuffs
	return Vector2(v, h)


static func _px_mottle(_x: int, _y: int, a: float, f: float) -> Vector2:
	var v := 0.8 + (a - 0.5) * 0.35
	if f > 0.78:
		v *= 0.82                                         # pores and seeds
	elif f < 0.2:
		v *= 1.08                                         # a sheen
	return Vector2(v, 0.5 + (a - 0.5) * 0.6 - (0.3 if f > 0.78 else 0.0))


static func _px_rug(x: int, y: int, a: float, f: float) -> Vector2:
	var v := 0.8 * (0.97 if (x + y) % 2 == 0 else 1.02) * (0.97 + (f - 0.5) * 0.06)
	var dy := y - 32
	var d := absf(float(x % 16) - 8.0) + absf(float(dy))   # a diamond every 16 px along the row
	if absi(dy) <= 8:
		if d < 5.0:
			v = 1.0                                       # the diamond
		elif d < 6.5:
			v = 0.4                                       # its outline
	if absi(dy) >= 11 and absi(dy) <= 13:
		v = 0.42                                          # stripes either side
	if absi(dy) == 16:
		v = 1.0                                           # a light thread
	if absi(dy) >= 26:
		v = 0.55 + (a - 0.5) * 0.1                        # the darker ground between rows
	return Vector2(v * (0.97 + (a - 0.5) * 0.06), 0.5)


# ------------------------------------------------------------------ textures

static func _triplanar(color: Color, albedo: Texture2D, normal: Texture2D, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = albedo
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE * scale
	if normal != null:
		m.normal_enabled = true
		m.normal_texture = normal
		m.normal_scale = 0.7
	return m


## Seamless fbm noise as an image (red channel 0..1).
static func _noise_img(seed_value: int, freq: float, octaves: int = 4, size: int = SIZE) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.frequency = freq
	var img := n.get_seamless_image(size, size)
	img.convert(Image.FORMAT_RGB8)
	return img


static func _tex_from(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _normal_from(height: Image, strength: float) -> ImageTexture:
	height.bump_map_to_normal_map(strength)
	return _tex_from(height)


## [albedo, normal]
static func _planks_tex() -> Array:
	if _tex.has("planks"):
		return _tex.planks
	var warp := _noise_img(31, 0.04, 3)
	var fine := _noise_img(32, 0.18, 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 355
	var boards := SIZE / BOARD
	var shade: Array = []
	var joint: Array = []
	var knot: Array = []
	for b in boards:
		shade.append(rng.randf_range(0.86, 1.04))
		joint.append(rng.randi_range(0, SIZE - 1))
		knot.append(Vector2(b * BOARD + rng.randf_range(8, BOARD - 8), rng.randf_range(0, SIZE)) if rng.randf() < 0.6 else Vector2(-99, -99))
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var hgt := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in SIZE:
		for x in SIZE:
			var b := x / BOARD
			var bx := x % BOARD
			var w := warp.get_pixel(x, y).r * 6.0
			# Grain: rings along V, periodic over the tile so it wraps.
			var ring := sin((bx + w) * TAU * 3.0 / BOARD) * 0.5 + 0.5
			var v := (0.74 + ring * 0.14 + (fine.get_pixel(x, y).r - 0.5) * 0.16) * float(shade[b])
			var h := 0.75
			var k: Vector2 = knot[b]
			var kd := Vector2(x - k.x, wrapf(y - k.y, -SIZE * 0.5, SIZE * 0.5) * 0.5).length()   # long along the grain
			if kd < 3.5:
				v *= 0.55 + kd * 0.08
			elif kd < 7.0:
				v *= 0.92
			if bx < 2 or bx >= BOARD - 1:
				v *= 0.45                                  # the seam between boards
				h = 0.0
			var jd := absi(y - int(joint[b]))
			if jd < 1 or jd > SIZE - 2:
				v *= 0.5                                   # the board's butt joint
				h = 0.1
			elif jd == 3 and (bx == 7 or bx == BOARD - 8):
				v *= 0.35                                  # its nails
				h = 0.5
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v * 0.97, v * 0.93))
			hgt.set_pixel(x, y, Color(h, h, h))
	_tex.planks = [_tex_from(img), _normal_from(hgt, 3.0)]
	return _tex.planks


static func _canvas_tex() -> ImageTexture:
	if _tex.has("canvas"):
		return _tex.canvas
	var stain := _noise_img(41, 0.03, 3)
	var slub := _noise_img(42, 0.3, 1)
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in SIZE:
		for x in SIZE:
			var v := 0.9
			var sx := x % 64
			if sx >= 6 and sx < 22:
				v = 1.0                                    # a bleached stripe
			elif sx == 4 or sx == 23:
				v = 0.78                                   # its stitched edges
			v *= 0.95 if (x + y) % 2 == 0 else 1.03       # the weave
			v *= 0.94 + slub.get_pixel(x / 2, y).r * 0.1  # uneven threads along the warp
			v *= 1.0 - smoothstep(0.65, 0.95, stain.get_pixel(x, y).r) * 0.1    # faint dirt and water marks
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v * 0.97))
	_tex.canvas = _tex_from(img)
	return _tex.canvas


## [albedo, normal]
static func _metal_tex() -> Array:
	if _tex.has("metal"):
		return _tex.metal
	var chip := _noise_img(51, 0.06, 4)
	var grime := _noise_img(52, 0.02, 3)
	var fine := _noise_img(53, 0.4, 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3550
	var scratches: Array = []
	for k in 14:
		scratches.append(Vector3(rng.randf_range(0, SIZE), rng.randf_range(0, SIZE), rng.randf_range(-0.6, 0.6)))
	var panel := SIZE / 2
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var hgt := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in SIZE:
		for x in SIZE:
			var px := x % panel
			var py := y % panel
			var v := 0.86 + (fine.get_pixel(x, y).r - 0.5) * 0.08
			var h := 0.7
			var g := grime.get_pixel(x, y).r
			v *= 1.0 - maxf(g - 0.5, 0.0) * 0.6
			var c := chip.get_pixel(x, y).r
			if c > 0.7:
				v = 1.18 + (c - 0.7) * 0.4                 # bare metal where the paint chipped
				h = 0.6
			elif c > 0.66:
				v *= 0.7                                   # the chip's dark rim
			if px < 1 or py < 1:
				v *= 0.4                                   # the seam between panels
				h = 0.0
			elif (px == 4 or px == panel - 4) and (py == 4 or py == panel - 4 or py == panel / 2):
				v *= 1.25                                  # a rivet head
				h = 1.0
			for s: Vector3 in scratches:
				var dx := float(x) - (s.x + (float(y) - s.y) * s.z)
				if absf(dx) < 0.6 and absf(float(y) - s.y) < 10.0:
					v *= 1.2
			v = clampf(v * 0.85, 0.0, 1.0)               # bare metal ends up near white
			img.set_pixel(x, y, Color(v, v, v))
			hgt.set_pixel(x, y, Color(h, h, h))
	_tex.metal = [_tex_from(img), _normal_from(hgt, 2.0)]
	return _tex.metal
