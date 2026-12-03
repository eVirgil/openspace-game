class_name PalmTree
extends RefCounted
## Issue #1028: one palm tree, made here in code (no model file, no render) and
## reused wherever a place lists palm spots (VolcanicIsland's beach and summit).
##
##   trunk    a tapering, curving trunk with a flared foot, ringed with old leaf
##            scars (a bark texture and its normal map, drawn here once)
##   fronds   a crown of feathered fronds, young ones standing up in the middle and
##            old ones drooping round the outside, each folded in a shallow V along
##            its rib (a leaflet texture with cut-outs: alpha scissor, two-sided,
##            lit through from behind)
##   nuts     a cluster of coconuts under the crown
##
## One mesh (three surfaces, three materials) made once a session from the look
## file's `palm` block (content/look/islands.json): every palm is that mesh in a
## MultiMesh, turned, leant and scaled per spot (render rules 1 and 5). Its trunk
## stands on the origin, growing up +y and curving toward +x.

const SIZE_BARK := 256
const LEAF_W := 256
const LEAF_H := 512

static var _mesh: ArrayMesh
static var _key := ""


## The palm's mesh for look block `look` (made once; the same block gives the same
## mesh). It draws its textures here: VolcanicIsland makes them on a worker with
## prepare() and finishes on the main thread with mesh_from(), so no frame waits.
static func mesh(look: Dictionary = {}) -> ArrayMesh:
	if _mesh != null and _key == str(hash(look)):
		return _mesh
	return mesh_from(prepare(look), look)


## Everything that takes time, safe off the main thread: the three surfaces'
## arrays and the three images.
static func prepare(look: Dictionary = {}) -> Dictionary:
	var height := float(look.get("height_m", 8.5))
	var bend := float(look.get("bend", 0.18))
	var top := _spine(1.0, height, bend)
	var bark := _bark_images()
	return {
		"trunk": _arrays(_trunk(height, bend, look)), "fronds": _arrays(_fronds(top, look)),
		"nuts": _arrays(_nuts(top, look)), "bark": bark[0], "bark_n": bark[1], "leaf": _leaf_image(look),
	}


## The mesh from prepare()'s result (main thread: textures and the mesh).
static func mesh_from(prep: Dictionary, look: Dictionary = {}) -> ArrayMesh:
	var key := str(hash(look))
	if _mesh != null and _key == key:
		return _mesh
	_key = key
	_mesh = ArrayMesh.new()
	var bark_t := ImageTexture.create_from_image(prep.bark)
	var bark_n := ImageTexture.create_from_image(prep.bark_n)
	var leaf_t := ImageTexture.create_from_image(prep.leaf)
	for part in [["trunk", _bark_material(look, bark_t, bark_n)], ["fronds", _leaf_material(look, leaf_t)],
			["nuts", _nut_material(look)]]:
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, prep[part[0]])
		_mesh.surface_set_material(_mesh.get_surface_count() - 1, part[1])
	return _mesh


static func _arrays(st: SurfaceTool) -> Array:
	st.generate_tangents()
	return st.commit_to_arrays()


## The trunk's centre line at t (0 foot, 1 crown): up, curving over toward +x.
static func _spine(t: float, height: float, bend: float) -> Vector3:
	return Vector3(bend * height * t * t, height * t, 0.0)


static func _radius(t: float, look: Dictionary) -> float:
	var base := float(look.get("trunk_r", 0.26))
	var tip := float(look.get("crown_r", 0.17))
	var flare := float(look.get("flare_r", 0.16))
	return lerpf(base, tip, t) + flare * (1.0 - smoothstep(0.0, 0.1, t)) + 0.015 * sin(t * 37.0)


static func _trunk(height: float, bend: float, look: Dictionary) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 18
	var sides := 12
	var tile := float(look.get("bark_tile_m", 0.8))
	var v_at := 0.0
	var prev := _spine(0.0, height, bend)
	var verts: Array = []
	for i in rings + 1:
		var t := float(i) / float(rings)
		var c := _spine(t, height, bend)
		if i == 0:
			c.y -= 0.6                    # its foot a little under the ground
		var ahead := _spine(minf(t + 0.01, 1.0), height, bend) - _spine(maxf(t - 0.01, 0.0), height, bend)
		var fwd := ahead.normalized()
		var side := fwd.cross(Vector3.BACK).normalized()
		var other := side.cross(fwd).normalized()
		v_at += c.distance_to(prev) / tile
		prev = c
		var r := _radius(t, look)
		var ring: Array = []
		for j in sides + 1:
			var a := TAU * float(j) / float(sides)
			var n := (side * cos(a) + other * sin(a)).normalized()
			ring.append([c + n * r, n, Vector2(float(j) / float(sides) * 2.0, v_at)])
		verts.append(ring)
	for i in rings:
		for j in sides:
			var a: Array = verts[i][j]
			var b: Array = verts[i][j + 1]
			var cc: Array = verts[i + 1][j + 1]
			var d: Array = verts[i + 1][j]
			for q in [a, b, cc, a, cc, d]:     # clockwise seen from outside (Godot's front faces)
				st.set_normal(q[1])
				st.set_uv(q[2])
				st.add_vertex(q[0])
	return st


## The crown: `fronds` fronds round the trunk's top by the golden angle, the young
## ones (first) standing up, the old ones (last) drooping past level.
static func _fronds(top: Vector3, look: Dictionary) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := int(look.get("fronds", 15))
	var length: Array = look.get("frond_m", [3.4, 4.6])
	var width := float(look.get("frond_w", 0.75))
	var fold := deg_to_rad(float(look.get("fold_deg", 24.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(look.get("seed", 5))
	var segs := 12
	for k in count:
		var age := float(k) / float(maxi(1, count - 1))          # 0 young .. 1 old
		var az := float(k) * 2.39996 + rng.randf_range(-0.2, 0.2)
		var el := deg_to_rad(lerpf(58.0, -28.0, age) + rng.randf_range(-6.0, 6.0))
		var ln := lerpf(float(length[0]), float(length[1]), clampf(age * 1.3, 0.0, 1.0)) * rng.randf_range(0.92, 1.05)
		var droop := lerpf(0.3, 0.85, age) * rng.randf_range(0.85, 1.15)
		var d0 := Vector3(cos(el) * cos(az), sin(el), cos(el) * sin(az))
		var flat := Vector3(cos(az), 0.0, sin(az))
		var across := Vector3.UP.cross(flat).normalized()
		var start := top + flat * 0.12 + Vector3(0, 0.05, 0)
		var pts: Array = []
		for s in segs + 1:
			var u := float(s) / float(segs)
			pts.append(start + d0 * (u * ln) + Vector3.DOWN * (droop * u * u * ln))
		for s in segs:
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			var p0: Vector3 = pts[s]
			var p1: Vector3 = pts[s + 1]
			var tan := (p1 - p0).normalized()
			var up_l := tan.cross(across).normalized()
			if up_l.y < 0.0:
				up_l = -up_l
			var w0 := _frond_width(u0) * width
			var w1 := _frond_width(u1) * width
			for side: float in [-1.0, 1.0]:
				var out := (across * side * cos(fold) + up_l * sin(fold)).normalized()
				var sag := Vector3.DOWN * 0.18
				var e0 := p0 + (out + sag) * w0
				var e1 := p1 + (out + sag) * w1
				var uv_e: float = 0.0 if side < 0.0 else 1.0
				var n := (p1 - p0).cross(e0 - p0).normalized()
				if n.y < 0.0:
					n = -n
				# rib to edge, two triangles
				var quad := [[p0, Vector2(0.5, u0)], [e0, Vector2(uv_e, u0)], [e1, Vector2(uv_e, u1)],
					[p0, Vector2(0.5, u0)], [e1, Vector2(uv_e, u1)], [p1, Vector2(0.5, u1)]]
				for q in quad:
					st.set_normal(n)
					st.set_uv(q[1])
					st.add_vertex(q[0])
	return st


## How wide a frond is along its rib (0 at its stem, its widest a third of the way, a point at its tip).
static func _frond_width(u: float) -> float:
	return smoothstep(0.0, 0.12, u) * (1.0 - u * 0.55) * (1.0 - smoothstep(0.82, 1.0, u) * 0.85) + 0.03


static func _nuts(top: Vector3, look: Dictionary) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(look.get("nuts", 5))
	var r := float(look.get("nut_r", 0.14))
	for k in n:
		var a := TAU * float(k) / float(n) + 0.4
		var c := top + Vector3(cos(a) * 0.22, -0.28 - 0.08 * float(k % 2), sin(a) * 0.22)
		_sphere(st, c, r * (0.9 + 0.1 * float(k % 3)))
	return st


static func _sphere(st: SurfaceTool, c: Vector3, r: float) -> void:
	var lat := 6
	var lon := 9
	var pts: Array = []
	for i in lat + 1:
		var th := PI * float(i) / float(lat)
		var row: Array = []
		for j in lon + 1:
			var ph := TAU * float(j) / float(lon)
			row.append(Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph) * 1.0))
		pts.append(row)
	for i in lat:
		for j in lon:
			for q in [pts[i][j], pts[i + 1][j + 1], pts[i][j + 1], pts[i][j], pts[i + 1][j], pts[i + 1][j + 1]]:
				st.set_normal(q)
				st.set_uv(Vector2.ZERO)
				st.add_vertex(c + (q as Vector3) * r * Vector3(1.0, 1.15, 1.0))


# ---------------------------------------------------------------- materials

static func _col(look: Dictionary, k: String, fallback: String) -> Color:
	return Color(str(look.get(k, fallback)))


static func _bark_material(look: Dictionary, albedo: Texture2D, normal: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = _col(look, "bark", "#9a8670")
	m.albedo_texture = albedo
	m.normal_enabled = true
	m.normal_texture = normal
	m.normal_scale = 1.2
	m.roughness = 0.95
	return m


static func _leaf_material(look: Dictionary, albedo: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = _col(look, "leaf", "#ffffff")
	m.albedo_texture = albedo
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.45
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.7
	m.backlight_enabled = true
	m.backlight = _col(look, "leaf_back", "#3d6a1c")
	return m


static func _nut_material(look: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = _col(look, "nut", "#5d5a24")
	m.roughness = 0.6
	return m


## The bark: two rings of old leaf scars a tile (a groove and the lip over it), the
## bands between them a little swollen, fibres running up, and its normal map.
static func _bark_images() -> Array:
	var n := FastNoiseLite.new()
	n.seed = 11
	n.frequency = 0.05
	var s := SIZE_BARK
	var hgt := PackedFloat32Array()
	hgt.resize(s * s)
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	for y in s:
		for x in s:
			var v := float(y) / float(s) * 2.0
			var f := v - floorf(v)
			var wav := 0.04 * sin(float(x) / float(s) * TAU * 2.0 + floorf(v) * 1.7)
			var ff := fposmod(f + wav, 1.0)
			var groove := 1.0 - smoothstep(0.0, 0.07, ff) * (1.0 - smoothstep(0.86, 1.0, ff))
			var swell := sin(ff * PI)
			var fib := n.get_noise_2d(float(x) * 3.0, float(y) * 0.25) * 0.5 + 0.5
			var grain := n.get_noise_2d(float(x) * 0.7 + 100.0, float(y) * 0.7) * 0.5 + 0.5
			var h := swell * 0.6 - groove * 0.8 + fib * 0.25
			hgt[y * s + x] = h
			var c := 0.66 + 0.12 * swell - 0.2 * groove + 0.16 * (fib - 0.5) + 0.12 * (grain - 0.5)
			var tint := Color(c * 1.02, c * 0.97, c * 0.9)
			if ff > 0.07 and ff < 0.16:
				tint = tint.lerp(Color(0.5, 0.44, 0.38), 0.25)    # the scar's lip, a little darker and browner
			img.set_pixel(x, y, tint)
	var nrm := Image.create(s, s, false, Image.FORMAT_RGB8)
	for y in s:
		for x in s:
			var dx := hgt[y * s + (x + 1) % s] - hgt[y * s + (x - 1 + s) % s]
			var dy := hgt[((y + 1) % s) * s + x] - hgt[((y - 1 + s) % s) * s + x]
			var nv := Vector3(-dx * 2.0, -dy * 2.0, 1.0).normalized()
			nrm.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5))
	img.generate_mipmaps()
	nrm.generate_mipmaps()
	return [img, nrm]


## A frond's leaflets: the rib down the middle (u 0.5), leaflets off it toward the
## tip on both sides, each tapering to a point with its own midrib and a shade of
## its own, cut out between (alpha), a dry brown tip on some.
static func _leaf_image(look: Dictionary) -> Image:
	var light := _col(look, "leaf_light", "#6f9a33")
	var dark := _col(look, "leaf_dark", "#2c5a1a")
	var dry := _col(look, "leaf_dry", "#9a7a3a")
	var rib := _col(look, "rib", "#b8b060")
	var count := float(look.get("leaflets", 46.0))
	var img := Image.create(LEAF_W, LEAF_H, false, Image.FORMAT_RGBA8)
	for y in LEAF_H:
		var v := float(y) / float(LEAF_H - 1)
		for x in LEAF_W:
			var u := float(x) / float(LEAF_W - 1)
			var du := absf(u - 0.5) * 2.0                      # 0 at the rib, 1 at the edge
			var col := Color(0, 0, 0, 0)
			if du < 0.035:
				col = rib
				col.a = 1.0
			elif v > 0.05:
				var ph: float = v * count - du * 5.5 + (0.5 if u < 0.5 else 0.0)
				var idx := floorf(ph)
				var f := ph - idx
				var hsh: float = fposmod(sin(idx * 12.9898 + (1.0 if u < 0.5 else 0.0) * 78.233) * 43758.5453, 1.0)
				var w := 0.62 * (1.0 - pow(du, 1.6 + hsh * 0.6))
				var lo := 0.5 - w * 0.5
				if f > lo and f < lo + w:
					var across := (f - lo) / maxf(w, 0.001)      # 0..1 across the leaflet
					var mid := 1.0 - absf(across - 0.5) * 2.0
					col = dark.lerp(light, 0.35 + 0.45 * mid + 0.2 * hsh)
					if absf(across - 0.5) < 0.08:
						col = col.lerp(rib, 0.35)                # its midrib
					if du > 0.8 and hsh > 0.6:
						col = col.lerp(dry, smoothstep(0.8, 1.0, du))
					col.a = 1.0
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return img
