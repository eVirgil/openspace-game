extends RefCounted
## Fills a piece the generator left torn or hollow with plain shapes, in the fit
## (tools/look/fit_parts.gd, a part's "fill"), instead of a new render. The shapes
## go into the piece's own triangles and take their colour from a few texels of its
## own texture, so the piece stays one mesh on one material and its colour variants
## (tools/look/recolor_fitted.gd) recolour the shapes with it.
##
##   fill: {
##     liner: { center [x, y, z], shell "#hex", tol, floor, inset, rings, sectors,
##              pick, close, pit, smooth, skin, color "#hex", rough, metal },
##     discs: [ { center [x, y, z], normal [x, y, z], offset, radius, bulge, color, rough, metal } ],
##     thin:  { cell, uv, shell "#hex", tol, shell_cell } }
##
## liner: a closed skin just inside the piece's shell, so every hole in the shell
##   shows a surface instead of the far side. The shell is the vertices whose texel
##   is the colour `shell` (chroma within `tol`), above the height `floor`. Its
##   distance from `center` is measured in every direction (rings x sectors, the
##   `pick` share of the way from the nearest to the furthest vertex, so a double
##   wall gives its outer face); directions with no shell (the holes) take their
##   neighbours', and so do pits more than `pit` metres deep and up to `close` grid
##   steps wide (the outer wall gone, the inner one still there); the skin is that,
##   smoothed `smooth` times and drawn in by `inset`
##   metres, and ends where the shell does (its lowest edge, sector by sector;
##   nothing under `floor` counts as shell). What the skin hides is then dropped: triangles
##   inside it, and triangles facing inward within `skin` metres outside it (the
##   shell's inner wall).
## discs: a lens. A round, slightly domed (`bulge` metres) plate facing `normal`,
##   `offset` metres along it from `center`.
## thin: fewer triangles where the mesh optimiser stalls (a shell in shreds is one
##   tangle of borders, which it will not move). Points in the same `cell` (metres)
##   that face the same way move to one place, and those within `uv` of each other
##   in the texture become one vertex. Vertices of the colour `shell` use
##   `shell_cell`: shreds over a liner need less than a mask does.
## color / rough / metal: a shape's finish. A swatch of 8 x 8 texels is painted
##   into the texture where no triangle uses it, and every vertex of the shape
##   reads its middle (one point, so no mip level can bleed into it).

const Prep := preload("res://tools/look/prep_character.gd")
const Recolor := preload("res://tools/look/recolor_fitted.gd")
const SWATCH := 8


## The arrays with the hidden triangles dropped and the shapes added, and the
## material with their swatches painted in: [arrays, material].
static func apply(arr: Array, mat: Material, cfg: Dictionary) -> Array:
	var m := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
	var shapes: Array = []
	var before := (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	if cfg.has("liner"):
		var lc: Dictionary = cfg.liner
		var grid := _measure(arr, m, lc)
		if not grid.is_empty():
			arr = _cull(arr, grid, lc)
			shapes.append(_liner_mesh(grid, lc))
	var culled := (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	if cfg.has("thin"):
		var tc: Dictionary = cfg.thin
		var mask := PackedByteArray()
		mask.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		if tc.has("shell"):
			mask = _shell_mask(arr, m, str(tc.shell), float(tc.get("tol", 0.35)))
		arr = _thin(arr, tc, mask)
	var thinned := (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	for d: Dictionary in cfg.get("discs", []):
		shapes.append(_disc(d))
	var uvs := _swatches(arr, m, shapes)
	var added := 0
	for i in shapes.size():
		added += (shapes[i].idx as PackedInt32Array).size() / 3
		_append(arr, shapes[i], uvs[i])
	print("fill: %d triangles, %d hidden ones dropped, %d thinned away, %d added in %d shapes" % [before, before - culled, culled - thinned, added, shapes.size()])
	return [arr, m]


## The direction grid: vertex (i, j) looks along latitude i (south pole to north) and
## longitude j.
static func _dir(i: int, j: int, rings: int, sectors: int) -> Vector3:
	var lat := -PI * 0.5 + PI * float(i) / rings
	var lon := TAU * float(j) / sectors
	return Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))


## Where a direction falls in the grid: [ring, sector], fractional.
static func _where(d: Vector3, rings: int, sectors: int) -> Vector2:
	var n := d.normalized()
	return Vector2((asin(clampf(n.y, -1.0, 1.0)) + PI * 0.5) / PI * rings, fposmod(atan2(n.z, n.x), TAU) / TAU * sectors)


## The shell's distance from the centre in every direction of the grid, holes filled
## from their neighbours, smoothed and drawn in: { c, floor, rings, sectors, r }.
static func _measure(arr: Array, mat: BaseMaterial3D, lc: Dictionary) -> Dictionary:
	var c := Vector3(lc.center[0], lc.center[1], lc.center[2])
	var rings := int(lc.get("rings", 24))
	var sectors := int(lc.get("sectors", 48))
	var floor_y := float(lc.get("floor", -INF))
	var shell := _shell_mask(arr, mat, str(lc.shell), float(lc.get("tol", 0.35)))
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bins: Array = []
	bins.resize((rings + 1) * sectors)
	var heights: Array = []                ## per sector, the shell's heights there
	heights.resize(sectors)
	for i in v.size():
		if v[i].y < floor_y or shell[i] == 0:
			continue
		var w := _where(v[i] - c, rings, sectors)
		var hj := roundi(w.y) % sectors
		var hs: PackedFloat32Array = heights[hj] if heights[hj] != null else PackedFloat32Array()
		hs.append(v[i].y)
		heights[hj] = hs
		var bi := clampi(roundi(w.x), 0, rings)
		var bj := 0 if bi == 0 or bi == rings else roundi(w.y) % sectors
		var bin: PackedFloat32Array = bins[bi * sectors + bj] if bins[bi * sectors + bj] != null else PackedFloat32Array()
		bin.append((v[i] - c).length())
		bins[bi * sectors + bj] = bin
	var raw := PackedFloat32Array()
	raw.resize(bins.size())
	raw.fill(-1.0)
	var known := 0
	var pick := float(lc.get("pick", 0.8))
	for b in bins.size():
		if bins[b] == null or (bins[b] as PackedFloat32Array).size() < 4:
			continue
		var rs: PackedFloat32Array = bins[b]
		rs.sort()
		raw[b] = rs[clampi(int(rs.size() * pick), 0, rs.size() - 1)]
		known += 1
	if known == 0:
		push_error("fill: no shell of colour %s to line" % str(lc.shell))
		return {}
	_poles(raw, rings, sectors)
	# holes take their neighbours', ring by ring inward from their edges
	var r := raw.duplicate()
	while true:
		var next := r.duplicate()
		var left := 0
		for i in rings + 1:
			for j in sectors:
				if r[i * sectors + j] >= 0.0:
					continue
				var sum := 0.0
				var n := 0
				for nb in _around(i, j, rings, sectors):
					if r[nb] >= 0.0:
						sum += r[nb]
						n += 1
				if n > 0:
					next[i * sectors + j] = sum / n
				else:
					left += 1
		r = next
		_poles(r, rings, sectors)
		if left == 0:
			break
	# a hole in the outer wall with the inner wall still behind it reads as a pit:
	# closed over (the furthest of the neighbours, then the nearest of those), so
	# the skin bridges it at the height of the wall round it
	var closed := r.duplicate()
	var reach := int(lc.get("close", 1))
	for grow: bool in [true, false]:
		for pass_i in reach:
			var next := closed.duplicate()
			for i in rings + 1:
				for j in sectors:
					for nb in _around(i, j, rings, sectors):
						next[i * sectors + j] = maxf(next[i * sectors + j], closed[nb]) if grow else minf(next[i * sectors + j], closed[nb])
			closed = next
			_poles(closed, rings, sectors)
	var pit := float(lc.get("pit", 0.006))
	for b in r.size():
		if raw[b] >= 0.0 and raw[b] < closed[b] - pit:
			raw[b] = -1.0                   # a pit: not the shell's outer face
			r[b] = closed[b]
	for pass_i in int(lc.get("smooth", 2)):
		var next := r.duplicate()
		for i in rings + 1:
			for j in sectors:
				var sum := 0.0
				var nbs := _around(i, j, rings, sectors)
				for nb in nbs:
					sum += r[nb]
				next[i * sectors + j] = r[i * sectors + j] * 0.5 + sum / nbs.size() * 0.5
		r = next
		_poles(r, rings, sectors)
	var inset := float(lc.get("inset", 0.004))
	for b in r.size():
		# never outside the shell that is there: smoothing only fills and rounds
		r[b] = (minf(r[b], raw[b]) if raw[b] >= 0.0 else r[b]) - inset
	_poles(r, rings, sectors)
	# the skin ends where the shell does: its lowest edge in every sector, evened out
	var low := PackedFloat32Array()
	low.resize(sectors)
	var some := 0.0
	var count := 0
	for j in sectors:
		low[j] = NAN
		if heights[j] != null and (heights[j] as PackedFloat32Array).size() >= 8:
			var hs: PackedFloat32Array = heights[j]
			hs.sort()
			low[j] = hs[int(hs.size() * 0.03)]
			some += low[j]
			count += 1
	for j in sectors:
		if is_nan(low[j]):
			low[j] = some / maxi(count, 1)
	for pass_i in 2:
		var next := low.duplicate()
		for j in sectors:
			next[j] = low[j] * 0.5 + (low[(j + 1) % sectors] + low[(j + sectors - 1) % sectors]) * 0.25
		low = next
	print("fill: liner measured on %d of %d directions, its edge from %.3f to %.3f high" % [known, bins.size(), Array(low).min(), Array(low).max()])
	return {"c": c, "low": low, "rings": rings, "sectors": sectors, "r": r}


## The height the skin ends at toward `d` (its sector's edge, between two sectors').
static func _edge(grid: Dictionary, d: Vector3) -> float:
	var sectors: int = grid.sectors
	var low: PackedFloat32Array = grid.low
	var f := fposmod(atan2(d.z, d.x), TAU) / TAU * sectors
	var j0 := int(floorf(f)) % sectors
	return lerpf(low[j0], low[(j0 + 1) % sectors], f - floorf(f))


## A pole is one point: every sector of its ring holds the same distance.
static func _poles(r: PackedFloat32Array, rings: int, sectors: int) -> void:
	for i: int in [0, rings]:
		var sum := 0.0
		var n := 0
		for j in sectors:
			if r[i * sectors + j] >= 0.0:
				sum += r[i * sectors + j]
				n += 1
		for j in sectors:
			r[i * sectors + j] = sum / n if n > 0 else -1.0


## The grid points beside (i, j): two round the ring, and the rings above and below.
static func _around(i: int, j: int, rings: int, sectors: int) -> PackedInt32Array:
	var out := PackedInt32Array([i * sectors + (j + 1) % sectors, i * sectors + (j + sectors - 1) % sectors])
	if i > 0:
		out.append((i - 1) * sectors + j)
	if i < rings:
		out.append((i + 1) * sectors + j)
	return out


## The skin's distance from the centre toward `d` (between the grid's points).
static func _reach(grid: Dictionary, d: Vector3) -> float:
	var rings: int = grid.rings
	var sectors: int = grid.sectors
	var r: PackedFloat32Array = grid.r
	var w := _where(d, rings, sectors)
	var i0 := clampi(int(floorf(w.x)), 0, rings - 1)
	var j0 := int(floorf(w.y)) % sectors
	var fi: float = clampf(w.x - float(i0), 0.0, 1.0)
	var fj: float = w.y - floorf(w.y)
	var j1 := (j0 + 1) % sectors
	return lerpf(lerpf(r[i0 * sectors + j0], r[i0 * sectors + j1], fj), lerpf(r[(i0 + 1) * sectors + j0], r[(i0 + 1) * sectors + j1], fj), fi)


## Drops the triangles the skin hides: those inside it, and those within `skin`
## metres outside it that face inward (the far side of a wall whose near side shows).
static func _cull(arr: Array, grid: Dictionary, lc: Dictionary) -> Array:
	var c: Vector3 = grid.c
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var skin := float(lc.get("skin", 0.006))
	var depth := PackedFloat32Array()      ## how far outside the skin each vertex is
	depth.resize(v.size())
	for i in v.size():
		var d := v[i] - c
		depth[i] = INF if v[i].y < _edge(grid, d) + 0.001 else d.length() - _reach(grid, d)
	var keep := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var a := idx[t]
		var b := idx[t + 1]
		var e := idx[t + 2]
		var far := maxf(depth[a], maxf(depth[b], depth[e]))
		if far < -0.0015:
			continue
		if far < skin:
			var out := ((v[a] + v[b] + v[e]) / 3.0 - c).normalized()
			if (nrm[a] + nrm[b] + nrm[e]).normalized().dot(out) < -0.3:
				continue
		keep.append(a)
		keep.append(b)
		keep.append(e)
	return Prep._compact(arr, keep)


## The skin as triangles: { v, n, idx, cfg }.
static func _liner_mesh(grid: Dictionary, lc: Dictionary) -> Dictionary:
	var c: Vector3 = grid.c
	var rings: int = grid.rings
	var sectors: int = grid.sectors
	var r: PackedFloat32Array = grid.r
	var low: PackedFloat32Array = grid.low
	var mean_low := 0.0
	for j in sectors:
		mean_low += low[j] / sectors
	var v := PackedVector3Array()
	var out := PackedVector3Array()        ## which way is out, per vertex
	for i in rings + 1:
		for j in sectors:
			var d := _dir(i, j, rings, sectors)
			var p := c + d * r[i * sectors + j]
			var floor_y := mean_low if i == 0 else low[j]
			if p.y < floor_y and d.y < -0.0001:
				p = c + d * ((floor_y - c.y) / d.y)
				out.append(Vector3.DOWN)
			else:
				out.append(d)
			v.append(p)
	var n := PackedVector3Array()
	for i in rings + 1:
		for j in sectors:
			var du := v[i * sectors + (j + 1) % sectors] - v[i * sectors + (j + sectors - 1) % sectors]
			var dv := v[mini(i + 1, rings) * sectors + j] - v[maxi(i - 1, 0) * sectors + j]
			var nn := du.cross(dv)
			var o := out[i * sectors + j]
			if nn.length() < 1e-9 or i == 0 or i == rings:
				nn = o
			n.append(nn.normalized() * (1.0 if nn.dot(o) >= 0.0 else -1.0))
	var idx := PackedInt32Array()
	for i in rings:
		for j in sectors:
			var a := i * sectors + j
			var b := i * sectors + (j + 1) % sectors
			var e := (i + 1) * sectors + j
			var f := (i + 1) * sectors + (j + 1) % sectors
			if i > 0:
				_tri(idx, v, a, b, f, out[a])
			if i < rings - 1:
				_tri(idx, v, a, f, e, out[a])
	return {"v": v, "n": n, "idx": idx, "cfg": lc}


## A lens: a round plate facing `normal`, domed by `bulge` metres at its middle.
static func _disc(d: Dictionary) -> Dictionary:
	var c := Vector3(d.center[0], d.center[1], d.center[2])
	var nrm := Vector3(d.normal[0], d.normal[1], d.normal[2]).normalized()
	c += nrm * float(d.get("offset", 0.0))
	var radius := float(d.radius)
	var bulge := float(d.get("bulge", 0.0))
	var seg := int(d.get("segments", 24))
	var side := nrm.cross(Vector3.UP)
	side = (side if side.length() > 0.01 else nrm.cross(Vector3.RIGHT)).normalized()
	var up := side.cross(nrm).normalized()
	var v := PackedVector3Array([c + nrm * bulge])
	var n := PackedVector3Array([nrm])
	var idx := PackedInt32Array()
	var bands := 3
	for k in range(1, bands + 1):
		var t := float(k) / bands
		for s in seg:
			var a := TAU * float(s) / seg
			var radial := side * cos(a) + up * sin(a)
			v.append(c + radial * radius * t + nrm * bulge * (1.0 - t * t))
			n.append((nrm + radial * (2.0 * bulge * t / radius)).normalized())
	for s in seg:
		_tri(idx, v, 0, 1 + s, 1 + (s + 1) % seg, nrm)
		for k in range(1, bands):
			var a := 1 + (k - 1) * seg + s
			var b := 1 + (k - 1) * seg + (s + 1) % seg
			var e := 1 + k * seg + s
			var f := 1 + k * seg + (s + 1) % seg
			_tri(idx, v, a, e, f, nrm)
			_tri(idx, v, a, f, b, nrm)
	return {"v": v, "n": n, "idx": idx, "cfg": d}


## Adds triangle (a, b, e), wound so its front faces `out` (Godot: clockwise from
## the front). A triangle with no area is left out.
static func _tri(idx: PackedInt32Array, v: PackedVector3Array, a: int, b: int, e: int, out: Vector3) -> void:
	var front := (v[e] - v[a]).cross(v[b] - v[a])
	if front.length() < 1e-12:
		return
	idx.append(a)
	if front.dot(out) >= 0.0:
		idx.append(b)
		idx.append(e)
	else:
		idx.append(e)
		idx.append(b)


## Paints each shape's finish into texels no triangle uses, and returns the point
## of the texture each shape reads. Shapes with the same finish share a swatch.
static func _swatches(arr: Array, mat: BaseMaterial3D, shapes: Array) -> Array:
	var uvs: Array = []
	if shapes.is_empty():
		return uvs
	var img := mat.albedo_texture.get_image()
	img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	# the texels in use: each triangle's box in the texture, a texel wider
	var used := PackedByteArray()
	used.resize(w * h)
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for t in range(0, idx.size(), 3):
		var a := uv[idx[t]]
		var b := uv[idx[t + 1]]
		var e := uv[idx[t + 2]]
		var x0 := clampi(int(floor(minf(a.x, minf(b.x, e.x)) * w)) - 1, 0, w - 1)
		var x1 := clampi(int(floor(maxf(a.x, maxf(b.x, e.x)) * w)) + 1, 0, w - 1)
		var y0 := clampi(int(floor(minf(a.y, minf(b.y, e.y)) * h)) - 1, 0, h - 1)
		var y1 := clampi(int(floor(maxf(a.y, maxf(b.y, e.y)) * h)) + 1, 0, h - 1)
		if x1 - x0 > w / 2 or y1 - y0 > h / 2:
			continue                       # wraps round the texture's edge: not a box
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				used[y * w + x] = 1
	var spots := {}                        ## finish -> the swatch's corner
	var order := range(shapes.size())
	# the darkest first: it gets the emptiest spot, furthest from what it could stain
	order.sort_custom(func(p: int, q: int) -> bool: return Color(str(shapes[p].cfg.color)).get_luminance() < Color(str(shapes[q].cfg.color)).get_luminance())
	for si: int in order:
		var sc: Dictionary = shapes[si].cfg
		var key := "%s %s %s" % [str(sc.color), str(sc.get("rough", 0.7)), str(sc.get("metal", 0.0))]
		if spots.has(key):
			continue
		var at := _free_spot(used, w, h)
		if at.x < 0:
			push_error("fill: no free texels for a swatch")
			continue
		spots[key] = at
		for y in range(at.y - 2, at.y + SWATCH + 2):
			for x in range(at.x - 2, at.x + SWATCH + 2):
				used[y * w + x] = 1
	var done := {}                         ## texture -> its image, being painted
	for key: String in spots:
		var at: Vector2i = spots[key]
		var parts := key.split(" ")
		var col := Color(parts[0])
		for prop in ["albedo_texture", "normal_texture", "metallic_texture", "roughness_texture"]:
			var tex := mat.get(prop) as Texture2D
			if tex == null:
				continue
			if not done.has(tex):
				var timg := tex.get_image()
				timg.decompress()
				timg.convert(Image.FORMAT_RGBA8)
				done[tex] = timg
			var timg: Image = done[tex]
			var kx := float(timg.get_width()) / w
			var ky := float(timg.get_height()) / h
			for y in range(int(at.y * ky), int((at.y + SWATCH) * ky)):
				for x in range(int(at.x * kx), int((at.x + SWATCH) * kx)):
					var px := timg.get_pixel(x, y)
					match prop:
						"albedo_texture":
							px = Color(col.r, col.g, col.b, 1.0)
						"normal_texture":
							px = Color(0.5, 0.5, 1.0, 1.0)
						"metallic_texture":
							px[int(mat.metallic_texture_channel)] = float(parts[2])
						"roughness_texture":
							px[int(mat.roughness_texture_channel)] = float(parts[1])
					timg.set_pixel(x, y, px)
	var fresh := {}
	for prop in ["albedo_texture", "normal_texture", "metallic_texture", "roughness_texture"]:
		var tex := mat.get(prop) as Texture2D
		if tex == null or not done.has(tex):
			continue
		if not fresh.has(tex):
			var timg: Image = done[tex]
			if timg.has_mipmaps():
				timg.generate_mipmaps()
			var nt := ImageTexture.create_from_image(timg)
			nt.resource_name = tex.resource_name   # keeps its number in the file
			fresh[tex] = nt
		mat.set(prop, fresh[tex])
	for s: Dictionary in shapes:
		var sc: Dictionary = s.cfg
		var key := "%s %s %s" % [str(sc.color), str(sc.get("rough", 0.7)), str(sc.get("metal", 0.0))]
		var at: Vector2i = spots.get(key, Vector2i.ZERO)
		uvs.append(Vector2((at.x + SWATCH * 0.5) / w, (at.y + SWATCH * 0.5) / h))
	return uvs


## The corner of a free SWATCH x SWATCH block (on a 4-texel grid, so a block
## compressor keeps it whole) with the widest clear margin round it, or (-1, -1).
static func _free_spot(used: PackedByteArray, w: int, h: int) -> Vector2i:
	var sat := PackedInt32Array()          ## sat[(y + 1) * (w + 1) + x + 1]: used texels in [0..x] x [0..y]
	sat.resize((w + 1) * (h + 1))
	for y in h:
		var row := 0
		for x in w:
			row += used[y * w + x]
			sat[(y + 1) * (w + 1) + x + 1] = sat[y * (w + 1) + x + 1] + row
	for margin: int in [24, 16, 12, 8, 6, 4, 2]:
		var span := SWATCH + margin * 2
		for y in range(0, h - span, 4):
			for x in range(0, w - span, 4):
				var n := sat[(y + span) * (w + 1) + x + span] - sat[y * (w + 1) + x + span] - sat[(y + span) * (w + 1) + x] + sat[y * (w + 1) + x]
				if n == 0:
					return Vector2i(x + margin, y + margin)
	return Vector2i(-1, -1)


## Adds a shape's triangles to the arrays, every vertex reading the texture at `uv`.
static func _append(arr: Array, shape: Dictionary, uv: Vector2) -> void:
	var sv: PackedVector3Array = shape.v
	var sn: PackedVector3Array = shape.n
	var base := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for k in Mesh.ARRAY_MAX:
		if arr[k] == null or k == Mesh.ARRAY_INDEX:
			continue
		var per: int = arr[k].size() / base
		match k:
			Mesh.ARRAY_VERTEX:
				var av: PackedVector3Array = arr[k]
				av.append_array(sv)
				arr[k] = av
			Mesh.ARRAY_NORMAL:
				var an: PackedVector3Array = arr[k]
				an.append_array(sn)
				arr[k] = an
			Mesh.ARRAY_TANGENT:
				var tan: PackedFloat32Array = arr[k]
				for n in sn:
					var t := n.cross(Vector3.UP)
					t = (t if t.length() > 0.01 else n.cross(Vector3.RIGHT)).normalized()
					tan.append_array(PackedFloat32Array([t.x, t.y, t.z, 1.0]))
				arr[k] = tan
			Mesh.ARRAY_TEX_UV:
				var uvs: PackedVector2Array = arr[k]
				for i in sv.size():
					uvs.append(uv)
				arr[k] = uvs
			Mesh.ARRAY_COLOR:
				var col: PackedColorArray = arr[k]
				for i in sv.size():
					col.append(Color.WHITE)
				arr[k] = col
			_:
				var a = arr[k]                 # anything else (a second uv): blank
				a.resize(a.size() + sv.size() * per)
				arr[k] = a
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in shape.idx:
		idx.append(base + i)
	arr[Mesh.ARRAY_INDEX] = idx


## Fewer triangles. Points that share a `cell` (metres) and a facing move to one
## place (the point nearest their middle), and of those the ones within `uv` of each
## other in the texture become one vertex, so no triangle is stretched across the
## texture and no seam opens: every vertex that stood at one point still does. The
## triangles that close up are dropped. Shell vertices (`shell`, per vertex) use
## `shell_cell` instead: shreds over a liner need less than a mask does.
static func _thin(arr: Array, tc: Dictionary, shell: PackedByteArray) -> Array:
	var cell := float(tc.get("cell", 0.004))
	var shell_cell := float(tc.get("shell_cell", cell))
	var uv_cell := float(tc.get("uv", 0.02))
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	# the facing of a point: all the vertices standing on it, together
	var at := {}                           ## point -> its number
	var point := PackedInt32Array()
	point.resize(v.size())
	var facing := PackedVector3Array()
	var is_shell := PackedByteArray()
	for i in v.size():
		var k := Vector3i((v[i] * 20000.0).round())
		if not at.has(k):
			at[k] = facing.size()
			facing.append(Vector3.ZERO)
			is_shell.append(0)
		point[i] = at[k]
		facing[point[i]] += nrm[i]
		if shell[i] == 1:
			is_shell[point[i]] = 1
	var groups := {}                       ## [cell, facing] -> the vertices in it
	for i in v.size():
		var n := facing[point[i]]
		var face := 0                      # which of six ways it faces most
		if absf(n.x) >= absf(n.y) and absf(n.x) >= absf(n.z):
			face = 0 if n.x > 0.0 else 1
		elif absf(n.y) >= absf(n.z):
			face = 2 if n.y > 0.0 else 3
		else:
			face = 4 if n.z > 0.0 else 5
		var size := shell_cell if is_shell[point[i]] == 1 else cell
		var key := [Vector3i((v[i] / size).floor()), face, is_shell[point[i]]]
		var g: PackedInt32Array = groups.get(key, PackedInt32Array())
		g.append(i)
		groups[key] = g
	var place := PackedInt32Array()        ## vertex -> the place it moves to (a group's number)
	place.resize(v.size())
	var to := PackedInt32Array()           ## vertex -> the vertex it becomes
	to.resize(v.size())
	var count := 0
	for key in groups:
		var g: PackedInt32Array = groups[key]
		var mid := Vector3.ZERO
		for i in g:
			mid += v[i]
		mid /= g.size()
		var best := g[0]
		for i in g:
			if v[i].distance_squared_to(mid) < v[best].distance_squared_to(mid):
				best = i
		var spot := v[best]
		var by_uv := {}                    ## patch of the texture -> the vertex kept for it
		for i in g:
			place[i] = count
			var uk := Vector2i((uv[i] / uv_cell).floor())
			if not by_uv.has(uk):
				by_uv[uk] = i
			else:
				nrm[by_uv[uk]] += nrm[i]
			to[i] = by_uv[uk]
		for uk in by_uv:
			v[by_uv[uk]] = spot
			nrm[by_uv[uk]] = nrm[by_uv[uk]].normalized()
		count += 1
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	var out := PackedInt32Array()
	var seen := {}
	for t in range(0, idx.size(), 3):
		var pa := place[idx[t]]
		var pb := place[idx[t + 1]]
		var pe := place[idx[t + 2]]
		if pa == pb or pb == pe or pa == pe:
			continue
		var a := to[idx[t]]
		var b := to[idx[t + 1]]
		var e := to[idx[t + 2]]
		var lo := mini(pa, mini(pb, pe))
		var hi := maxi(pa, maxi(pb, pe))
		var tk := Vector3i(lo, pa + pb + pe - lo - hi, hi)
		if seen.has(tk):
			continue                       # the same triangle twice
		seen[tk] = true
		# a sliver can turn over when its corners move: wound to face the way its
		# normals do, or a two-sided material lights it from behind
		if (v[e] - v[a]).cross(v[b] - v[a]).dot(nrm[a] + nrm[b] + nrm[e]) < 0.0:
			var swap := b
			b = e
			e = swap
		out.append(a)
		out.append(b)
		out.append(e)
	return Prep._compact(arr, out)


## Which vertices are the colour `shell` in the piece's texture (chroma within
## `tol`): 1 or 0 per vertex.
static func _shell_mask(arr: Array, mat: BaseMaterial3D, shell_hex: String, tol: float) -> PackedByteArray:
	var img := mat.albedo_texture.get_image()
	img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var sz := img.get_size()
	var shell := Recolor._chroma(Color(shell_hex))
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var out := PackedByteArray()
	out.resize(uv.size())
	for i in uv.size():
		var px := img.get_pixel(clampi(int(fposmod(uv[i].x, 1.0) * sz.x), 0, sz.x - 1), clampi(int(fposmod(uv[i].y, 1.0) * sz.y), 0, sz.y - 1))
		out[i] = 1 if px.get_luminance() >= 0.04 and Recolor._chroma(px).distance_to(shell) <= tol else 0
	return out
