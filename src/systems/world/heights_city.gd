extends RefCounted
## The Red Heights' city pieces (docs/planets/red_heights/PLAN.md): what stands
## on the mountains of a city centre. Everything here is boxes and cylinders
## queued on the town building kit (town_buildings.gd: its windows, doors,
## parapets and antennas too), so a centre flushes as one mesh a material
## (kit.flush_merged) and no piece is a node of its own. Numbers and colours are
## in content/look/heights_city.json; nothing here makes a shader or a light.
##
##   dress_centre  blocks along every shelf of a centre's rock, backed onto the
##                 wall above (so a block's upper storeys look over the next
##                 street up, and a block one level tall has a roof plaza level
##                 with it), a lower row along the edge of a wide shelf,
##                 footbridges between neighbours, a rail round every shelf
##   shanty        the shanty belt round a centre's foot: rows of small shacks
##                 stacked a floor at a time, each floor shoved off the one
##                 under it and often its own colour, sheet roofs, tanks
##   tower         a tall tower (setbacks, a crown, a taper, a twin), lit window
##                 bays, a mast
##   deck          the skyway or a merge ramp: a slab along a line of points at
##                 their own heights, kerbs with a glow strip, piers to the ground
##
## Every piece has a plain `far` version (heights_city.json `far`): the same
## shapes with a lit strip a storey, no ledges, parapets, posts or doors. A
## centre is built as wedges (sector_of), a near and a far kit each, swapped by
## far_swap.
##
## Two looks: "stone" (the town's plaster, warm lamps) and "noir" (metal panel
## walls, neon signs and strips, pipes, tanks and vents). A noir centre can be
## a district, which is noir with its own numbers and pieces (look_of):
##   "works"   the city's works: stacks with a hot band, furnace mouths, ducts,
##             a pipe run round every shelf, pipe bridges between blocks
##   "market"  stalls under awnings at the doors and along every shelf's rail,
##             strings of lanterns, lit billboards, more footbridges

const DATA := "res://content/look/heights_city.json"
const TownBuildings := preload("res://src/systems/world/town_buildings.gd")
## How far in from a shelf's edge its rail stands.
const EDGE_M := 1.4

static var _data := {}
static var _glows := {}
static var _looks := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = d if d is Dictionary else {}
	return _data


## One glow a colour and energy, shared by every piece (the render rules' lamps).
static func glow(mats: LookMaterials, c: Color, energy: float) -> StandardMaterial3D:
	var key := "%s/%s" % [c.to_html(), energy]
	if not _glows.has(key) or not is_instance_valid(_glows[key]):
		var m := mats.glow(c)
		m.emission_energy_multiplier = energy
		_glows[key] = m
	return _glows[key]


## The first kit of a list (a material that hangs off the kit is the same on all).
static func kit_of(kits: Array):
	return kits[0]


## Whether `style` is noir or one of its districts.
static func is_noir(style: String) -> bool:
	return style != "stone"


## A noir style's numbers: heights_city.json `noir`, with its district's own
## (`districts.works`, `districts.market`) over them.
static func look_of(style: String) -> Dictionary:
	if not _looks.has(style):
		var d := data()
		var l: Dictionary = (d.noir as Dictionary).duplicate()
		l.merge((d.get("districts", {}) as Dictionary).get(style, {}), true)
		_looks[style] = l
	return _looks[style]


## 0 to 1, the same every run for the same three numbers.
static func _h(a: int, b: int, c: int) -> float:
	return float(absi(hash([a, b, c])) % 10007) / 10007.0


static func _noise(mats: LookMaterials) -> Texture2D:
	return mats.noise if "noise" in mats else null


## A block's wall: the town's plaster, or one of the noir metal panels.
static func wall_mat(mats: LookMaterials, style: String, i: int) -> Material:
	var d := data()
	if is_noir(style):
		var ws: Array = look_of(style).walls
		var w: Array = ws[absi(i) % ws.size()]
		return RanchHouse.finish(str(w[0]), Color(str(w[1])), _noise(mats))
	var ts: Array = d.stone.tints
	return mats.plaster(0.0, -1000.0, LookMaterials.CLOTH_TEAL, Color(str(ts[absi(i) % ts.size()])))


## A shack's wall: painted plaster or scrap metal, by turn (shanty.walls).
static func shanty_mat(mats: LookMaterials, i: int) -> Material:
	var ws: Array = data().shanty.walls
	return _finish(mats, ws[absi(i) % ws.size()])


## [plaster or a metal finish, colour] as a material (one each, shared).
static func _finish(mats: LookMaterials, w: Array) -> Material:
	if str(w[0]) == "plaster":
		return mats.plaster(0.0, -1000.0, LookMaterials.CLOTH_TEAL, Color(str(w[1])))
	return RanchHouse.finish(str(w[0]), Color(str(w[1])), _noise(mats))


static func trim_mat(kit, mats: LookMaterials, style: String) -> Material:
	if is_noir(style):
		var t: Array = look_of(style).trim
		return RanchHouse.finish(str(t[0]), Color(str(t[1])), _noise(mats))
	return kit.trim


static func neon(mats: LookMaterials, i: int, style := "noir") -> StandardMaterial3D:
	var d := look_of(style)
	var ns: Array = d.neons
	return glow(mats, Color(str(ns[absi(i) % ns.size()])), float(d.neon_energy))


## How high a rock stands at `p` (in its own frame): the top of the highest
## shelf over that spot, 0 off its foot.
static func rock_height(plan: Dictionary, p: Vector2) -> float:
	return RockMountain.height_at(plan, p)


## `keep`'s circles binned by where they are (a centre under a road in the air
## has hundreds, and every block and shack asks): { cell, bins: { Vector2i: [circle] },
## wide: [the big ones, asked every time], all }. in_keep and the shanty take
## this in place of the plain list.
static func keep_bins(keep: Array, cell := 24.0) -> Dictionary:
	var bins := {}
	var wide: Array = []
	for kc in keep:
		var r := float(kc[1])
		if r > cell * 2.0:
			wide.append(kc)
			continue
		var c: Vector2 = kc[0]
		for ix in range(floori((c.x - r) / cell), floori((c.x + r) / cell) + 1):
			for iz in range(floori((c.y - r) / cell), floori((c.y + r) / cell) + 1):
				var key := Vector2i(ix, iz)
				if not bins.has(key):
					bins[key] = []
				(bins[key] as Array).append(kc)
	return { "cell": cell, "bins": bins, "wide": wide, "all": keep }


## The lists of `keep`'s circles (a plain list, or keep_bins's) that can reach a
## thing within `reach` of `p`.
static func keep_lists(keep, p: Vector2, reach: float) -> Array:
	if keep is Array:
		return [keep]
	var cell := float(keep.cell)
	var bins: Dictionary = keep.bins
	var out: Array = [keep.wide]
	for ix in range(floori((p.x - reach) / cell), floori((p.x + reach) / cell) + 1):
		for iz in range(floori((p.y - reach) / cell), floori((p.y + reach) / cell) + 1):
			var list = bins.get(Vector2i(ix, iz))
			if list != null:
				out.append(list)
	return out


## Is a box (middle `p` in the rock's frame, turned `a` round, `half` its half
## sizes along and across that turn, its top at `top`) in one of `keep`'s
## circles (a plain list, or keep_bins's)? A circle is [Vector2, radius]
## (nothing stands there) or [Vector2, radius, y] (only what stays under y
## does). `ceiled`: only the second kind.
static func in_keep(keep, p: Vector2, a: float, half: Vector2, top: float, ceiled := false) -> bool:
	for list: Array in keep_lists(keep, p, half.length()):
		for kc in list:
			var has_y := (kc as Array).size() > 2
			if (ceiled and not has_y) or (has_y and top < float(kc[2])):
				continue
			var d := ((kc[0] as Vector2) - p).rotated(-a)
			if Vector2(maxf(absf(d.x) - half.x, 0.0), maxf(absf(d.y) - half.y, 0.0)).length_squared() < float(kc[1]) * float(kc[1]):
				return true
	return false


static func _in_ways(arcs: Array, a: float, margin: float) -> bool:
	for arc in arcs:
		if absf(angle_difference(float(arc[0]), a)) < float(arc[1]) + margin:
			return true
	return false


# ---------------------------------------------------------------- a block

## One city block in frame `at` (its base on the origin, +X its street side),
## `lx` deep and `lz` wide. `plaza`: its roof is a paved plaza with a rail, level
## with the street behind it (no parapet, nothing on the roof).
static func block(kit, mats: LookMaterials, at: Transform3D, lx: float, lz: float, h: float,
		style: String, i: int, plaza := false, far := false) -> void:
	var d := data()
	var fl := float(d.floor_m)
	var noir := is_noir(style)
	var nr := look_of(style)
	var wall := wall_mat(mats, style, i)
	var trim := trim_mat(kit, mats, style)
	kit._xf = at
	if far:
		kit.part(kit.box(lx, h, lz), wall, Vector3(0, h * 0.5, 0))
	else:
		kit.solid_part(kit.box(lx, h, lz), wall, Vector3(0, h * 0.5, 0))
	if far:
		# The far version: the body, a lit strip a storey, a noir block's blade sign.
		var lit: Mesh = kit.box(0.06, 0.8, snappedf(lz * 0.72, 0.5))
		var st := 0
		while st * fl + 1.6 < h - 0.6:
			if _h(i, st, 12) > 0.2:
				kit.part(lit, kit.window_glow, Vector3(lx * 0.5 + 0.03, st * fl + 1.6, 0))
			st += 1
		if noir and _h(i, 5, 0) < float(nr.sign_share):
			var fh := snappedf(clampf(3.0 + _h(i, 6, 0) * 6.0, 3.0, maxf(3.0, h - 5.0)), 0.5)
			var fz := lz * 0.5 - 0.7 if _h(i, 7, 0) < 0.5 else -lz * 0.5 + 0.7
			kit.part(kit.box(0.25, fh, 0.9), neon(mats, i, style), Vector3(lx * 0.5 + 0.6, 3.4 + fh * 0.5, fz))
		if noir:
			_district_block(kit, mats, nr, style, lx, lz, h, i, plaza, true, 0.0)
		return
	var every := maxi(1, int(d.block.ledge_floors))
	var f := every
	while f * fl < h - 1.0:
		kit.part(kit.box(lx + 0.4, 0.22, lz + 0.4), trim if noir else wall, Vector3(0, f * fl, 0))
		f += every
	if plaza:
		kit.part(kit.box(lx + 2.4, 0.14, lz), mats.paving(1.1), Vector3(-1.0, h + 0.07, 0))
		kit.part(kit.box(0.08, 0.08, lz), kit.metal, Vector3(lx * 0.5 - 0.1, h + 1.0, 0))
		for s in [-1.0, 0.0, 1.0]:
			kit.part(kit.box(0.08, 1.0, 0.08), kit.metal, Vector3(lx * 0.5 - 0.1, h + 0.5, s * (lz * 0.5 - 0.1)))
	else:
		kit.parapet(lx + 0.2, lz + 0.2, h, 0.6, wall)
		kit.part(kit.box(1.8, 1.3, 1.5), trim, Vector3(-lx * 0.22, h + 0.65, lz * 0.22))
		if _h(i, 1, 0) < 0.4:
			kit.antennas(Vector3(-lx * 0.25, h, -lz * 0.2), 3.5 + _h(i, 2, 0) * 2.5, PI * 0.5)
	var dz := clampf(-lz * 0.18, -lz * 0.5 + 1.0, 0.0)
	kit.door(TownBuildings.on_wall(lx * 0.5 - 0.02, 0, dz), 1.15)
	# Lit windows: a pane a window on the street side, one a storey on each end.
	var pane: Mesh = kit.box(0.06, 0.8, 1.3)
	var pane_end: Mesh = kit.box(1.3, 0.8, 0.06)
	var n := maxi(1, int(lz / 3.6))
	var storey := 0
	while storey * fl + 1.6 < h - 0.6:
		var wy := storey * fl + 1.6
		for j in n:
			var z := (float(j) + 0.5) / float(n) * lz - lz * 0.5
			if (storey == 0 and absf(z - dz) < 1.7) or _h(i, storey * 16 + j, 3) < 0.28:
				continue                                   # the door, or a dark window
			kit.part(pane, kit.window_glow, Vector3(lx * 0.5 + 0.03, wy, z))
		for s in [-1.0, 1.0]:
			if _h(i, storey * 2 + int(s), 4) < 0.6:
				kit.part(pane_end, kit.window_glow, Vector3(lx * (0.2 if storey % 2 == 0 else -0.2), wy, s * (lz * 0.5 + 0.03)))
		storey += 1
	if not noir:
		return
	if _h(i, 5, 0) < float(nr.sign_share):
		# A blade sign off the front and a strip over the door.
		var sh := snappedf(clampf(3.0 + _h(i, 6, 0) * 6.0, 3.0, maxf(3.0, h - 5.0)), 0.5)
		var sz := lz * 0.5 - 0.7 if _h(i, 7, 0) < 0.5 else -lz * 0.5 + 0.7
		kit.part(kit.box(0.25, sh, 0.9), neon(mats, i, style), Vector3(lx * 0.5 + 0.6, 3.4 + sh * 0.5, sz))
		for by in [3.6, 3.2 + sh]:
			kit.part(kit.box(0.6, 0.08, 0.08), kit.metal, Vector3(lx * 0.5 + 0.3, by, sz))
		kit.part(kit.box(0.12, 0.45, minf(lz * 0.5, 4.0)), neon(mats, i + 1, style), Vector3(lx * 0.5 + 0.08, 2.95, dz))
	if _h(i, 8, 0) < float(nr.pipe_share):
		var side := 1.0 if _h(i, 9, 0) < 0.5 else -1.0
		kit.part(kit.cyl(0.22, 0.22, h - 0.6, 8), kit.metal, Vector3(-lx * 0.3, (h - 0.6) * 0.5, side * (lz * 0.5 + 0.26)))
		kit.part(kit.cyl(0.16, 0.16, h * 0.6, 8), kit.metal, Vector3(-lx * 0.3 + 0.6, h * 0.3, side * (lz * 0.5 + 0.2)))
	if not plaza and _h(i, 10, 0) < float(nr.tank_share):
		kit.part(kit.cyl(1.2, 1.2, 2.2, 10), trim, Vector3(lx * 0.2, h + 1.7, -lz * 0.2))
		kit.part(kit.box(2.0, 0.6, 2.0), kit.metal, Vector3(lx * 0.2, h + 0.3, -lz * 0.2))
	# A vent on an end wall, under a window line: a housing and its grille.
	if h > fl * 3.0 and _h(i, 11, 0) < float(nr.get("vent_share", 0.0)):
		var vs := 1.0 if _h(i, 12, 0) < 0.5 else -1.0
		var vy := fl * float(1 + int(_h(i, 13, 0) * 2.0)) + 0.75
		kit.part(kit.box(1.4, 1.0, 0.6), trim, Vector3(lx * 0.1, vy, vs * (lz * 0.5 + 0.3)))
		kit.part(kit.box(1.0, 0.6, 0.06), kit.metal, Vector3(lx * 0.1, vy, vs * (lz * 0.5 + 0.63)))
	_district_block(kit, mats, nr, style, lx, lz, h, i, plaza, false, dz)


## What a district adds to a block (`nr`: look_of its style): see the top of
## this file. `far`: only what reads from far off (a stack, a furnace's glow, a
## billboard). No face of these lies in a window pane's or a wall's plane
## (docs/RENDER_RULES.md 7b): each stands a few cm prouder or is tilted.
static func _district_block(kit, mats: LookMaterials, nr: Dictionary, style: String, lx: float, lz: float, h: float,
		i: int, plaza: bool, far: bool, dz: float) -> void:
	var trim := trim_mat(kit, mats, style)
	# --- the works
	if nr.has("stack_share") and not plaza and _h(i, 20, 0) < float(nr.stack_share):
		var sw := snappedf(lerpf(float(nr.stack_w[0]), float(nr.stack_w[1]), _h(i, 21, 0)), 0.2)
		var sh := snappedf(lerpf(float(nr.stack_h[0]), float(nr.stack_h[1]), _h(i, 22, 0)), 0.5)
		var sp := Vector3(lx * 0.22, h, lz * 0.24)
		kit.part(kit.box(sw, sh, sw), trim, sp + Vector3(0, sh * 0.5, 0))
		kit.part(kit.box(sw + 0.12, 0.4, sw + 0.12), neon(mats, i + 2, style), sp + Vector3(0, snappedf(sh * 0.82, 0.1), 0))
		if not far:
			# (The lip stands 10 cm over the stack's top, never level with it.)
			kit.part(kit.box(sw + 0.4, 0.5, sw + 0.4), kit.metal, sp + Vector3(0, sh - 0.15, 0))
			kit.part(kit.box(sw + 0.3, 0.3, sw + 0.3), kit.metal, sp + Vector3(0, snappedf(sh * 0.45, 0.1), 0))
	if nr.has("furnace_share") and _h(i, 23, 0) < float(nr.furnace_share):
		# A furnace mouth at the street, on the far side of the door: a low hot slot under a hood.
		var fw := snappedf(minf(lz * 0.32, 3.4), 0.2)
		var fz := lz * 0.5 - fw * 0.5 - 0.6
		kit.part(kit.box(0.1, 1.1, fw), glow(mats, Color(str(nr.furnace)), float(nr.furnace_energy)), Vector3(lx * 0.5 + 0.05, 0.85, fz))
		if not far:
			kit.part(kit.box(0.5, 0.25, fw + 0.4), trim, Vector3(lx * 0.5 + 0.25, 1.55, fz))
	if not far and nr.has("duct_share") and not plaza and _h(i, 24, 0) < float(nr.duct_share):
		kit.part(kit.box(lx * 0.7, 0.5, 0.56), kit.metal, Vector3(-lx * 0.05, h + 0.25, 0))
	# --- the market
	if nr.has("billboard_share") and h >= float(nr.billboard_min_h) and _h(i, 25, 0) < float(nr.billboard_share):
		var bh := snappedf(3.0 + _h(i, 26, 0) * 2.4, 0.2)
		var bw := snappedf(minf(lz * 0.6, 4.0 + _h(i, 27, 0) * 3.0), 0.2)
		var by := snappedf(h * lerpf(0.55, 0.8, _h(i, 28, 0)), 0.1) + 0.13
		kit.part(kit.box(0.18, bh, bw), neon(mats, i + 3, style), Vector3(lx * 0.5 + 0.25, by, 0))
		if not far:
			kit.part(kit.box(0.12, bh + 0.5, bw + 0.5), trim, Vector3(lx * 0.5 + 0.1, by, 0))
	if far:
		return
	if nr.has("awning_share") and _h(i, 29, 0) < float(nr.awning_share):
		# An awning over the front, a stall under it beside the door, a lantern over the stall.
		var aw: Array = nr.awnings
		var al := snappedf(lz * 0.8, 0.2)
		kit.part(kit.box(1.9, 0.08, al), _finish(mats, aw[absi(i) % aw.size()]), Vector3(lx * 0.5 + 0.93, 3.02, 0), Basis(Vector3.BACK, -0.24))
		var sz := lz * 0.5 - 2.0
		kit.part(kit.box(0.9, 1.0, 2.2), trim, Vector3(lx * 0.5 + 1.0, 0.5, sz))
		kit.part(kit.box(0.6, 0.35, 0.6), kit.metal, Vector3(lx * 0.5 + 1.0, 1.18, sz + 0.5))
		kit.part(kit.box(0.5, 0.5, 0.5), kit.metal, Vector3(lx * 0.5 + 1.05, 0.25, sz - 1.6))
	if nr.has("lantern_share") and _h(i, 30, 0) < float(nr.lantern_share):
		# A string of lanterns along the front, off two brackets.
		var ls: Array = nr.lanterns
		var lsz: Array = nr.lantern_size
		var lm := float(nr.lantern_m)
		var ln := maxi(2, int(lz / lm))
		kit.part(kit.box(0.04, 0.04, lz), kit.metal, Vector3(lx * 0.5 + 2.0, 3.72, 0))
		for e in [-1.0, 1.0]:
			kit.part(kit.box(2.0, 0.06, 0.06), kit.metal, Vector3(lx * 0.5 + 1.0, 3.72, e * (lz * 0.5 - 0.05)))
		for j in ln:
			var z := (float(j) + 0.5) / float(ln) * lz - lz * 0.5
			kit.part(kit.box(float(lsz[0]), float(lsz[1]), float(lsz[0])), glow(mats, Color(str(ls[(absi(i) + j) % ls.size()])), float(nr.lantern_energy)),
				Vector3(lx * 0.5 + 2.0, 3.44, z))


# ---------------------------------------------------------------- a tower

## A tall tower in frame `at`, `h` tall and `w` across (the layout's width,
## widened by tower.widen): one of the profiles by turn (setbacks, a crown that
## overhangs, a taper, a twin with a bridge, a wide foot), lit window bays between
## ledge bands, a mast and a beacon. Noir: a neon ring at each step. `far`: no
## ledges, parapets or door.
static func tower(kit, mats: LookMaterials, at: Transform3D, h: float, w: float, style: String, i: int, far := false) -> Array:
	var boxes: Array = []           # [Transform3D in the tower's own frame, size] per section
	var tw: Dictionary = data().tower
	var profs: Array = tw.profiles
	var prof: Dictionary = profs[absi(i) % profs.size()]
	var ww := w * float(tw.widen)
	var top := _shaft(kit, mats, at, Transform3D.IDENTITY, h, ww, prof.sections, style, i, far, boxes)
	kit._xf = at
	var mast := snappedf(lerpf(float(tw.mast[0]), float(tw.mast[1]), _h(i, 11, 0)), 0.5)
	kit.part(kit.cyl(0.12, 0.32, mast, 6), kit.metal, Vector3(0, top + mast * 0.5, 0))
	kit.part(kit.box(0.5, 0.5, 0.5), kit.beacon_glow, Vector3(0, top + mast, 0))
	kit._xf = at
	if not far:
		kit.part(kit.box(1.6, 1.0, 1.6), trim_mat(kit, mats, style), Vector3(0, top + 0.5, 0))
		kit.door(TownBuildings.on_wall(ww * float(prof.sections[0][1]) * 0.5 - 0.02, 0, 0), 1.3)
	if prof.has("twin"):
		# The lower shaft beside it, and a bridge between the two.
		var th := snappedf(h * float(prof.twin), 0.1)
		var tww := ww * 0.62
		var gap := ww * 0.3
		var off := ww * float(prof.sections[0][1]) * 0.5 + gap + tww * 0.5
		_shaft(kit, mats, at, Transform3D(Basis.IDENTITY, Vector3(0, 0, off)), th, tww, [[1.0, 1.0]], style, i + 3, far, boxes)
		kit._xf = at
		kit.part(kit.box(tww * 0.5, 3.2, gap + 1.0), trim_mat(kit, mats, style), Vector3(0, snappedf(th * 0.62, 0.1), off - tww * 0.5 - gap * 0.5))
	return boxes


## A tower's stack of sections in frame `at * off`; the height of its top. Each
## section's box joins `boxes` (in the tower's frame); near, it is solid.
static func _shaft(kit, mats: LookMaterials, at: Transform3D, off: Transform3D, h: float, w: float, secs: Array, style: String, i: int, far: bool, boxes: Array) -> float:
	var d := data()
	var tw: Dictionary = d.tower
	var band := float(d.floor_m) * float(tw.band_floors)
	var bay_w := float(tw.bay_w)
	var noir := is_noir(style)
	var wall := wall_mat(mats, style, i)
	var trim := trim_mat(kit, mats, style)
	kit._xf = at * off
	var y0 := 0.0
	for si in secs.size():
		var sh := snappedf(h * float(secs[si][0]), 0.1)
		var sw := snappedf(maxf(4.0, w * float(secs[si][1])), 0.5)
		if far:
			kit.part(kit.box(sw, sh, sw), wall, Vector3(0, y0 + sh * 0.5, 0))
		else:
			kit.solid_part(kit.box(sw, sh, sw), wall, Vector3(0, y0 + sh * 0.5, 0))
		boxes.append([off * Transform3D(Basis.IDENTITY, Vector3(0, y0 + sh * 0.5, 0)), Vector3(sw, sh, sw)])
		var bays := maxi(1, int(sw / float(tw.bay_m)))
		var nb := int(ceil(sh / band))
		for bi in nb:
			if bi > 0 and not far:
				kit.part(kit.box(sw + 0.5, 0.3, sw + 0.5), trim, Vector3(0, y0 + bi * band, 0))
			var b0 := bi * band + 1.0
			var b1 := minf((bi + 1) * band - 1.0, sh - 0.8)
			var bay_h := snappedf(b1 - b0, 0.4)
			if bay_h < 2.0:
				continue
			var sy := y0 + b0 + bay_h * 0.5
			var across: Mesh = kit.box(0.06, bay_h, bay_w)
			var along: Mesh = kit.box(bay_w, bay_h, 0.06)
			for face in 4:
				for s in bays:
					if _h(i, si * 1000 + bi * 40 + face * 8 + s, 7) < 0.34:
						continue                          # a dark bay
					var side := ((float(s) + 0.5) / float(bays) - 0.5) * (sw - 1.0)
					var out := sw * 0.5 + 0.03
					match face:
						0: kit.part(across, kit.window_glow, Vector3(out, sy, side))
						1: kit.part(across, kit.window_glow, Vector3(-out, sy, side))
						2: kit.part(along, kit.window_glow, Vector3(side, sy, out))
						3: kit.part(along, kit.window_glow, Vector3(side, sy, -out))
		if not far:
			kit.parapet(sw + 0.2, sw + 0.2, y0 + sh, 0.8, wall)
		if noir:
			var ring := neon(mats, i + si, style)
			for s in [-1.0, 1.0]:
				kit.part(kit.box(sw + 0.7, 0.18, 0.12), ring, Vector3(0, y0 + sh + 0.35, s * (sw * 0.5 + 0.3)))
				kit.part(kit.box(0.12, 0.18, sw + 0.7), ring, Vector3(s * (sw * 0.5 + 0.3), y0 + sh + 0.35, 0))
		y0 += sh
	return y0


# ---------------------------------------------------------------- the shanty

## The shanty belt round a centre's foot (`plan` standing in `frame`): see
## heights_city.json `shanty`. `keep`: circles [Vector2 in the rock's frame,
## radius] no shack stands in (neighbouring rocks, roads), a plain list or
## keep_bins's; `gate`: the rock's +X side stays open for a lift and its road.
## `style` "noir" hangs a neon sign on a few. Near, a shack is solid (one box,
## its whole stack). `far`: one plain box a shack. `only`: one wedge of it.
## { shacks, boxes: [[Transform3D in the rock's frame, size]] } of what it built.
static func shanty(kits: Array, mats: LookMaterials, plan: Dictionary, frame: Transform3D, style: String, seed: int,
		far := false, only := -1, gate := false, keep = []) -> Dictionary:
	var d := data()
	var sh: Dictionary = d.shanty
	var ns := kits.size() if only < 0 else int(d.far.sectors)
	var t0: Dictionary = plan.tiers[0]
	var c0: Vector2 = t0.centre
	var fl := float(sh.floor_m)
	var shove := float(sh.shove_m)
	var out := { "shacks": 0, "boxes": [] }
	var boxes: Array = out.boxes
	var roof: Material = _finish(mats, sh.roof)
	var tank: Material = _finish(mats, sh.tank)
	var rows := maxi(1, int((float(sh.out_m) - float(sh.in_m)) / float(sh.row_m)))
	var roof_max := (float(sh.storeys_in) + 1.0) * fl + 2.0
	var noir := is_noir(style)
	var sign_share := float(look_of(style).get("shanty_sign_share", sh.sign_share))
	var tank_share := float(look_of(style).get("shanty_tank_share", sh.tank_share)) if noir else float(sh.tank_share)
	var n := seed * 7919
	for row in rows:
		var off := float(sh.in_m) + float(row) * float(sh.row_m)
		var tall := lerpf(float(sh.storeys_in), float(sh.storeys_out), float(row) / maxf(1.0, float(rows - 1)))
		var a := _h(seed, row, 31) * TAU
		var end := a + TAU
		while a < end:
			n += 1
			var w := snappedf(lerpf(float(sh.width[0]), float(sh.width[1]), _h(n, 0, 32)), 0.5)
			var dp := snappedf(lerpf(float(sh.depth[0]), float(sh.depth[1]), _h(n, 1, 32)), 0.5)
			var r := RockMountain.wall(t0, a, 0.0) + off + dp * 0.5
			var ac := a + w * 0.5 / r
			a += (w + lerpf(float(sh.gap[0]), float(sh.gap[1]), _h(n, 2, 32))) / r
			if a > end or _h(n, 3, 32) < float(sh.alley_share):
				continue                              # an alley, an empty lot
			var p: Vector2 = c0 + Vector2.from_angle(ac) * r
			if gate and p.x > 0.0 and absf(p.y) < float(sh.gate_half_m) + w * 0.5:
				continue
			var sec := sector_of(p, ns)
			if only >= 0 and sec != only:
				continue                              # another wedge's (its own step asks the circles)
			var blocked := false
			for list: Array in keep_lists(keep, p, w * 0.6):
				for kc in list:
					# (under a road in the air a shack may stand, if the deck clears its roof)
					if (kc as Array).size() > 2 and float(kc[2]) > roof_max:
						continue
					if p.distance_squared_to(kc[0]) < (float(kc[1]) + w * 0.6) * (float(kc[1]) + w * 0.6):
						blocked = true
						break
				if blocked:
					break
			if blocked:
				continue
			out.shacks += 1
			var kit = kits[sec if only < 0 else 0]
			var st := 1 + int(_h(n, 4, 32) * _h(n, 5, 32) * tall * 1.6)
			var bx := Transform3D(Basis(Vector3.UP, -ac + deg_to_rad((_h(n, 6, 32) - 0.5) * float(sh.yaw_jitter_deg))), Vector3(p.x, 0.0, p.y))
			var total := float(st) * fl
			boxes.append([bx * Transform3D(Basis.IDENTITY, Vector3(0, total * 0.5, 0)), Vector3(dp, total, w)])
			var wall := shanty_mat(mats, n)
			kit._xf = frame * bx
			if far:
				# Four of the colours do from far off (a draw a colour a wedge). A
				# far shack has no roof sheet, so each colour stands 4 cm taller
				# than the last: two colours that lap never share a top
				# (RENDER_RULES 7b), and none is level with a block's storey.
				var th := total + 0.02 + 0.04 * float(n % 4)
				kit.part(kit.box(dp, th, w), shanty_mat(mats, n % 4), Vector3(0, th * 0.5, 0))
				continue
			kit.add_collider(frame * bx * Transform3D(Basis.IDENTITY, Vector3(0, total * 0.5, 0)), Vector3(dp, total, w))
			var jx := 0.0
			var jz := 0.0
			for s in st:
				if s > 0:
					jx = snappedf((_h(n, 20 + s, 33) - 0.5) * shove, 0.3)
					jz = snappedf((_h(n, 30 + s, 33) - 0.5) * shove, 0.3)
				var wm := shanty_mat(mats, n + s * 3) if s > 0 and _h(n, 40 + s, 33) < float(sh.own_colour_share) else wall
				var y := float(s) * fl
				kit.part(kit.box(dp, fl - 0.1, w), wm, Vector3(jx, y + (fl - 0.1) * 0.5, jz))
				kit.part(kit.box(dp + 0.6, 0.1, w + 0.6), roof, Vector3(jx + 0.15, y + fl - 0.05, jz))
				if _h(n, 50 + s, 33) < float(sh.window_share):
					kit.part(kit.box(0.06, 0.8, 0.9), kit.window_glow,
						Vector3(jx + dp * 0.5 + 0.03, y + 1.5, jz + (_h(n, 60 + s, 33) - 0.5) * (w - 1.6)))
				if _h(n, 70 + s, 33) < float(sh.window_share) * 0.5:
					kit.part(kit.box(0.8, 0.8, 0.06), kit.window_glow,
						Vector3(jx + (_h(n, 80 + s, 33) - 0.5) * (dp - 1.4), y + 1.5, jz + w * 0.5 + 0.03))
			# The door: 2 cm prouder, deeper and taller than a window's pane, which
			# may lie behind it (never in its plane: RENDER_RULES 7b).
			kit.part(kit.box(0.1, 1.96, 0.9), roof, Vector3(dp * 0.5 + 0.03, 0.98, (_h(n, 7, 32) - 0.5) * (w - 1.4)))
			if _h(n, 8, 32) < tank_share:
				kit.part(kit.box(1.0, 0.9, 1.0), tank, Vector3(jx - dp * 0.2, total + 0.45, jz + (_h(n, 9, 32) - 0.5) * (w - 1.4)))
			if noir and _h(n, 10, 32) < sign_share:
				kit.part(kit.box(0.1, 0.5, 1.6), neon(mats, n, style), Vector3(jx + dp * 0.5 + 0.12, total - 0.6, jz))
	return out


# ---------------------------------------------------------------- sectors

## A centre is built as wedges round its middle (far.sectors of them), a kit a
## wedge, so only the wedges near the camera draw in full: the wedge that `p`
## (in the centre's frame) falls in.
static func sector_of(p: Vector2, n: int) -> int:
	if n <= 1:
		return 0
	return int(fposmod(p.angle(), TAU) / TAU * float(n)) % n


## Shows `near` up to far.far_m and `far` past it. The two are measured from
## one box (the union of everything under both), so every mesh of a wedge swaps
## at the same step. How many things it set.
static func far_swap(near: Node3D, far: Node3D) -> int:
	var box := wedge_box(far)
	return set_range(near, box, false) + set_range(far, box, true)


## The box round everything drawn under `root` (in its parent's space): what a
## wedge's two versions are measured from. The far version has every body the
## near one has, so its box does for both.
static func wedge_box(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := ch as GeometryInstance3D
		var b: AABB = gi.transform * gi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


## Everything drawn under `root` measured from `box`: shown past far.far_m (`far`)
## or up to it. How many things it set.
static func set_range(root: Node3D, box: AABB, far: bool) -> int:
	var fr: Dictionary = data().far
	var n := 0
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := ch as GeometryInstance3D
		gi.custom_aabb = gi.transform.affine_inverse() * box
		if far:
			gi.visibility_range_begin = float(fr.far_m)
			gi.visibility_range_begin_margin = float(fr.margin_m)
		else:
			gi.visibility_range_end = float(fr.far_m)
			gi.visibility_range_end_margin = float(fr.margin_m)
		n += 1
	return n


# ---------------------------------------------------------------- a centre

## Dress a centre's rock (`plan`, a RockMountain plan standing in `frame`) with
## the city: see the top of this file. `style` is the centre's look; shelves
## under `noir_below_y` m are noir whatever it is (the Crown's Underways). The
## top shelf is left clear (the port on the Crown, a square elsewhere) but for
## its rail. `low_kit`: what stands with its top under `low_y` goes to that kit
## instead (the Crown: its plateau hides those from the port's streets, so they
## are a node of their own that is not drawn from up there). { blocks, walks, rails }.
static func dress_centre(kits: Array, mats: LookMaterials, plan: Dictionary, frame: Transform3D, style: String,
		noir_below_y: float, seed: int, far := false, only := -1, gate_keep := 0.0, keep = [],
		low_kit = null, low_y := -INF) -> Dictionary:
	var d := data()
	var bk: Dictionary = d.block
	var wk: Dictionary = d.walk
	var level := float(d.level_m)
	var fl := float(d.floor_m)
	var tiers: Array = plan.tiers
	var out := { "blocks": 0, "walks": 0, "pipes": 0, "rails": 0, "boxes": [] }
	var boxes: Array = out.boxes
	var ns := kits.size() if only < 0 else int(d.far.sectors)
	var heights: Array = bk.heights
	var edge_h: Array = bk.edge_heights
	var n_id := seed * 1000
	for k in range(-1 if bool(bk.foot_row) else 0, tiers.size() - 1):
		var y := 0.0 if k < 0 else float(tiers[k].top)
		var st := "noir" if y < noir_below_y - 0.5 else style
		var inner: Dictionary = tiers[k + 1]
		var ic: Vector2 = inner.centre
		var ways: Array = inner.smooth
		var a := _h(seed, k, 20) * TAU
		var end := a + TAU
		var prev := {}
		while a < end:
			n_id += 1
			var wz := snappedf(lerpf(float(bk.width[0]), float(bk.width[1]), _h(n_id, 0, 21)), 1.0)
			var r_in := RockMountain.wall(inner, a, y) + 0.3
			var half := wz * 0.5 / maxf(r_in, 20.0)
			var ac := a + half
			r_in = RockMountain.wall(inner, ac, y) + 0.3
			var r_out := RockMountain.wall(tiers[k], ac, y) if k >= 0 else r_in + float(bk.min_shelf) + 3.0
			var room := r_out - r_in
			var gap := lerpf(float(bk.gap[0]), float(bk.gap[1]), _h(n_id, 1, 21))
			var cave := k < 0 and (plan.get("caves", []) as Array).any(func(ca): return absf(angle_difference(float(ca), ac)) < half + 0.12)
			if room < float(bk.min_shelf) or cave or _in_ways(ways, ac, half + 0.05) or a + 2.0 * half > end:
				a += half
				prev = {}
				continue
			var depth := snappedf(clampf(room - float(bk.street_m), float(bk.depth[0]), float(bk.depth[1])), 1.0)
			var hgt := float(heights[absi(hash([n_id, 2])) % heights.size()])
			if k < 0:
				hgt = float(edge_h[absi(hash([n_id, 2])) % edge_h.size()]) + fl * 2.0
			var plaza := is_equal_approx(hgt, level) and k >= 0
			var rm := r_in + depth * 0.5
			var p: Vector2 = ic + Vector2.from_angle(ac) * rm
			# The foot row keeps off the valley's roads and the next rock (a
			# shallower block where that is enough); every row keeps out from under a
			# road in the air that is lower than its roof.
			var kept := in_keep(keep, p, ac, Vector2(depth, wz) * 0.5, y + hgt, k >= 0)
			if kept and k < 0 and depth > float(bk.depth[0]):
				depth = float(bk.depth[0])
				rm = r_in + depth * 0.5
				p = ic + Vector2.from_angle(ac) * rm
				kept = in_keep(keep, p, ac, Vector2(depth, wz) * 0.5, y + hgt)
			# The gate's side (the rock's +X) stays open: a place's lift and its bridge.
			if kept or (gate_keep > 0.0 and p.x > 0.0 and absf(p.y) < gate_keep + wz * 0.5):
				a += 2.0 * half + gap / maxf(r_in, 20.0)
				prev = {}
				continue
			var sec := sector_of(p, ns)
			var mine := only < 0 or sec == only
			var high = kits[sec if only < 0 else 0]
			var kit = low_kit if low_kit != null and y + hgt < low_y else high
			var bx := Transform3D(Basis(Vector3.UP, -ac), Vector3(p.x, y, p.y))
			if mine:
				block(kit, mats, frame * bx, depth, wz, hgt, st, n_id, plaza, far)
				boxes.append([bx * Transform3D(Basis.IDENTITY, Vector3(0, hgt * 0.5, 0)), Vector3(depth, hgt, wz)])
			out.blocks += 1
			# The market: lines of lanterns from the block across its street to the rail.
			var blk: Dictionary = look_of(st) if is_noir(st) else {}
			if mine and not far and k >= 0 and _h(n_id, 8, 21) < float(blk.get("line_share", 0.0)):
				var rail_at: Vector2 = (tiers[k].centre as Vector2) + Vector2.from_angle(ac) * (RockMountain.wall(tiers[k], ac, y) - EDGE_M)
				var across := snappedf((rail_at - p).length() - depth * 0.5 - 0.4, 0.2)
				if across > 3.0 and across <= float(blk.line_max_m):
					for lz2 in ([-0.3, 0.3] if _h(n_id, 9, 21) < 0.5 else [0.12]):
						lantern_line(kit, mats, frame * bx, depth * 0.5, across, wz * float(lz2), blk, n_id)
			# A footbridge to the neighbour before it, at the lower roof.
			if not prev.is_empty():
				var p0: Vector2 = ic + Vector2.from_angle(float(prev.a1)) * float(prev.rm)
				var p1: Vector2 = ic + Vector2.from_angle(a) * rm
				var span := p0.distance_to(p1)
				# (A district has its own share of footbridges; the works runs
				# pipes across where there is none.)
				var lk: Dictionary = look_of(st) if is_noir(st) else {}
				var wy := y + minf(hgt, float(prev.h))
				var wkit = low_kit if low_kit != null and wy + 2.0 < low_y else high
				if span > 1.0 and span <= float(wk.max_span) and _h(n_id, 3, 21) < float(lk.get("walk_share", wk.share)):
					if mine:
						walk(wkit, mats, frame, Vector3(p0.x, wy, p0.y), Vector3(p1.x, wy, p1.y), float(wk.width), st, n_id, far)
					out.walks += 1
					var low := wy - fl * float(wk.drop_floors)
					if low > y + fl * 1.5 and _h(n_id, 4, 21) < float(lk.get("walk_low_share", wk.low_share)):
						if mine:
							walk(wkit, mats, frame, Vector3(p0.x, low, p0.y), Vector3(p1.x, low, p1.y), float(wk.width), st, n_id + 1, far)
						out.walks += 1
				elif span > 1.0 and span <= float(wk.max_span) and _h(n_id, 7, 21) < float(lk.get("pipe_bridge_share", 0.0)):
					if mine:
						pipes(wkit, mats, frame, Vector3(p0.x, wy, p0.y), Vector3(p1.x, wy, p1.y), st, far)
					out.pipes += 1
			prev = { "a1": a + 2.0 * half, "rm": rm, "h": hgt }
			# The lower row on a wide shelf, an alley behind it and its doors on the
			# paved street along the edge.
			if k >= 0 and room >= float(bk.second_row_shelf) and _h(n_id, 5, 21) < 0.62 \
					and not _in_ways(tiers[k].smooth, ac, half + 0.12):
				var d2 := 6.0
				var oc: Vector2 = tiers[k].centre
				var q: Vector2 = oc + Vector2.from_angle(ac) * (RockMountain.wall(tiers[k], ac, y) - EDGE_M - float(d.street.width_m) - 0.6 - d2 * 0.5)
				var h2 := float(edge_h[absi(hash([n_id, 6])) % edge_h.size()])
				var bx2 := Transform3D(Basis(Vector3.UP, -ac), Vector3(q.x, y, q.y))
				var kept2 := in_keep(keep, q, ac, Vector2(d2, wz) * 0.5, y + h2, true)
				if mine and not kept2:
					block(low_kit if low_kit != null and y + h2 < low_y else high, mats, frame * bx2, d2, wz, h2, st, n_id + 500, false, far)
					boxes.append([bx2 * Transform3D(Basis.IDENTITY, Vector3(0, h2 * 0.5, 0)), Vector3(d2, h2, wz)])
				out.blocks += 1
			a += 2.0 * half + gap / maxf(r_in, 20.0)
	for k in tiers.size():
		var y := float(tiers[k].top)
		out.rails += rail([low_kit] if low_kit != null and y + 8.0 < low_y else kits, mats, tiers[k], frame,
			"noir" if y < noir_below_y - 0.5 else style, k, far, only)
	return out


## A footbridge from `p0` to `p1` (in `frame`): a deck, two rails and a glow
## strip along each edge.
static func walk(kit, mats: LookMaterials, frame: Transform3D, p0: Vector3, p1: Vector3, width: float, style: String, i: int, far := false) -> void:
	var dlt := p1 - p0
	var length := snappedf(Vector2(dlt.x, dlt.z).length() + 0.6, 0.2)
	# (3 cm over the roofs its ends lie on: never level with them, RENDER_RULES 7b.)
	kit._xf = frame * Transform3D(Basis(Vector3.UP, atan2(-dlt.z, dlt.x)), (p0 + p1) * 0.5 + Vector3(0, 0.03, 0))
	var edge: Material = neon(mats, i, style) if is_noir(style) else kit.door_glow
	if far:
		kit.part(kit.box(length, 0.25, width), mats.hull(-50.0, 1.2), Vector3(0, -0.125, 0))
		return
	kit.solid_part(kit.box(length, 0.25, width), mats.hull(-50.0, 1.2), Vector3(0, -0.125, 0))
	kit.part(kit.box(length, 0.35, 0.4), kit.trim, Vector3(0, -0.4, 0))
	for s in [-1.0, 1.0]:
		var z: float = s * (width * 0.5 - 0.06)
		kit.part(kit.box(length, 0.06, 0.06), kit.metal, Vector3(0, 1.0, z))
		kit.part(kit.box(length, 0.05, 0.05), edge, Vector3(0, 0.03, z + s * 0.04))
		for e in [-1.0, 0.0, 1.0]:
			# (The end posts stand clear of the blocks the ends run into: a post
			# inside a wall is flush with its face now and then. RENDER_RULES 7b.)
			kit.part(kit.box(0.06, 1.0, 0.06), kit.metal, Vector3(e * (length * 0.5 - 0.6), 0.5, z))


## A pipe bridge from `p0` to `p1` (the works, where two blocks have no
## footbridge): three pipes half a metre under the lower roof, a hoop near each
## end. `far`: one box.
static func pipes(kit, mats: LookMaterials, frame: Transform3D, p0: Vector3, p1: Vector3, style: String, far := false) -> void:
	var dlt := p1 - p0
	var length := snappedf(Vector2(dlt.x, dlt.z).length() + 0.6, 0.2)
	kit._xf = frame * Transform3D(Basis(Vector3.UP, atan2(-dlt.z, dlt.x)), (p0 + p1) * 0.5)
	if far:
		kit.part(kit.box(length, 0.4, 1.3), kit.metal, Vector3(0, -0.6, 0))
		return
	var trim := trim_mat(kit, mats, style)
	kit.part(kit.box(length, 0.36, 0.36), kit.metal, Vector3(0, -0.5, -0.45))
	kit.part(kit.box(length, 0.26, 0.26), trim, Vector3(0, -0.42, 0.05))
	kit.part(kit.box(length, 0.44, 0.44), kit.metal, Vector3(0, -0.62, 0.5))
	for e in [-1.0, 1.0]:
		kit.part(kit.box(0.14, 0.9, 1.6), trim, Vector3(e * (length * 0.5 - 0.7), -0.55, 0))


## The rail round a shelf's edge (tier `t`, standing in `frame`): posts and a
## top bar, off the ways up; lamps along a stone street, a neon strip under the
## lip of a noir one (shelf `k` picks its colour). How many pieces.
static func rail(kits: Array, mats: LookMaterials, t: Dictionary, frame: Transform3D, style: String, k: int, far := false, only := -1) -> int:
	var d := data()
	var rl: Dictionary = d.rail
	var step := deg_to_rad(float(rl.step_deg))
	var rh := float(rl.height)
	var y := float(t.top)
	var c: Vector2 = t.centre
	var noir := is_noir(style)
	var lk := look_of(style)
	var lamp := glow(mats, Color(str(d.stone.lamp)), float(d.stone.lamp_energy))
	var strip := neon(mats, k, style)
	var trim := trim_mat(kit_of(kits), mats, style)
	var stall_m := float(lk.get("stall_m", 0.0)) if noir else 0.0
	var street_w := float(d.street.width_m)
	var pave: Material = mats.hull(-50.0, 2.0) if noir else mats.paving(1.1)
	var n := int(round(TAU / step))
	var ns := kits.size() if only < 0 else int(d.far.sectors)
	var made := 0
	for i in n:
		var a0 := float(i) * step
		var a1 := a0 + step
		if _in_ways(t.smooth, a0, 0.06) or _in_ways(t.smooth, a1, 0.06):
			continue
		var q0: Vector2 = c + Vector2.from_angle(a0) * (RockMountain.wall(t, a0, y) - EDGE_M)
		var q1: Vector2 = c + Vector2.from_angle(a1) * (RockMountain.wall(t, a1, y) - EDGE_M)
		var dlt := q1 - q0
		var length := snappedf(dlt.length(), 0.2)
		var sec := sector_of(q0, ns)
		made += 1
		if only >= 0 and sec != only:
			continue
		var kit = kits[sec if only < 0 else 0]
		kit._xf = frame * Transform3D(Basis(Vector3.UP, atan2(-dlt.y, dlt.x)), Vector3((q0.x + q1.x) * 0.5, y, (q0.y + q1.y) * 0.5))
		# Local +Z is in toward the rock: the street's paving inside the rail.
		if not far:
			kit.part(kit.box(length, 0.1, 0.1), kit.metal, Vector3(0, rh, 0))
			kit.part(kit.box(0.1, rh, 0.1), kit.metal, Vector3(-length * 0.5, rh * 0.5, 0))
			kit.part(kit.box(length + 0.4, 0.08, street_w), pave, Vector3(0, 0.04, street_w * 0.5 + 0.2))
		if noir:
			kit.part(kit.box(length, 0.14, 0.14), strip, Vector3(0, 0.2, -0.3))
			if not far and bool(lk.get("rail_pipes", false)):
				# The works: a pipe run round the shelf, outside the rail.
				kit.part(kit.box(length + 0.1, 0.34, 0.34), kit.metal, Vector3(0, 0.47, -0.8))
				kit.part(kit.box(length + 0.1, 0.18, 0.18), trim, Vector3(0, 0.84, -0.8))
			if not far and stall_m > 0.0:
				# The market: stalls along the rail, one every stall_m.
				var stalls := int(length / stall_m)
				for j in stalls:
					if _h(i, j, 40 + k) < float(lk.stall_share):
						_rail_stall(kit, mats, lk, trim, i * 7 + j + k * 100, ((float(j) + 0.5) / float(stalls) - 0.5) * length)
		elif i % int(rl.lamp_every) == 0:
			if not far:
				kit.part(kit.box(0.14, 3.2, 0.14), kit.metal, Vector3(-length * 0.5, 1.6, 0.3))
			kit.part(kit.box(0.45, 0.25, 0.45), lamp, Vector3(-length * 0.5, 3.3, 0.3))
	return made


## A line of lanterns from a block's front (frame `at`, the wall at x `x0`) out
## `span` m across its street, to a pole just inside the rail. The lanterns
## hang lower toward the middle.
static func lantern_line(kit, mats: LookMaterials, at: Transform3D, x0: float, span: float, z: float, lk: Dictionary, i: int) -> void:
	var ls: Array = lk.lanterns
	var lsz: Array = lk.lantern_size
	var hy := float(lk.line_h)
	kit._xf = at
	kit.part(kit.box(span, 0.04, 0.04), kit.metal, Vector3(x0 + span * 0.5, hy, z))
	kit.part(kit.box(0.1, hy, 0.1), kit.metal, Vector3(x0 + span, hy * 0.5 + 0.09, z))
	var n := maxi(2, int(span / float(lk.line_lantern_m)))
	for j in n:
		var t := (float(j) + 0.5) / float(n)
		kit.part(kit.box(float(lsz[0]), float(lsz[1]), float(lsz[0])), glow(mats, Color(str(ls[(absi(i) + j) % ls.size()])), float(lk.lantern_energy)),
			Vector3(x0 + span * t, hy - 0.34 - 0.4 * sin(PI * t), z))


## A market stall inside a shelf's rail, in the rail piece's frame (+Z toward
## the rock, the paving's top at 0.08): a counter, a canopy on two posts, a
## lantern, a crate of wares. Not solid.
static func _rail_stall(kit, mats: LookMaterials, lk: Dictionary, trim: Material, i: int, x: float) -> void:
	var aw: Array = lk.awnings
	var ls: Array = lk.lanterns
	var lsz: Array = lk.lantern_size
	kit.part(kit.box(2.0, 0.92, 0.8), trim, Vector3(x, 0.54, 1.0))
	kit.part(kit.box(0.5, 0.3, 0.4), kit.metal, Vector3(x - 0.45, 1.15, 1.0))
	for e in [-1.0, 1.0]:
		kit.part(kit.box(0.08, 2.36, 0.08), kit.metal, Vector3(x + e * 1.05, 1.26, 0.42))
	kit.part(kit.box(2.5, 0.07, 1.7), _finish(mats, aw[absi(i) % aw.size()]), Vector3(x, 2.42, 1.05), Basis(Vector3.RIGHT, 0.2))
	kit.part(kit.box(float(lsz[0]), float(lsz[1]), float(lsz[0])), glow(mats, Color(str(ls[absi(i) % ls.size()])), float(lk.lantern_energy)), Vector3(x + 0.7, 1.9, 1.5))


# ---------------------------------------------------------------- the skyway

## A merge ramp's heights: level with the skyway (`y_from`) for its first
## `level_run` m (the lane pulling out beside the deck), then an even grade to
## `y_to` at its end.
static func ramp_points(pts: Array, y_from: float, y_to: float, level_run: float) -> PackedVector3Array:
	var lens := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		lens.append(lens[i - 1] + Vector2(float(pts[i][0]) - float(pts[i - 1][0]), float(pts[i][1]) - float(pts[i - 1][1])).length())
	var total := lens[lens.size() - 1]
	var out := PackedVector3Array()
	for i in pts.size():
		var t := clampf((lens[i] - level_run) / maxf(1.0, total - level_run), 0.0, 1.0)
		out.append(Vector3(float(pts[i][0]), lerpf(y_from, y_to, t), float(pts[i][1])))
	return out


## A road deck along `pts` (world, each at its own height), `width` wide: a slab
## a stretch, a kerb each side with a glow strip in `strip`, lane dashes, and a
## pier every pillar_every m down to `ground` (a Callable: the ground's height
## under a world (x, z)). A stretch buried deeper than bury_m is left out.
## { slabs, piers }.
static func deck(kit, mats: LookMaterials, pts: PackedVector3Array, width: float, strip: Color, ground: Callable) -> Dictionary:
	var sk: Dictionary = data().skyway
	var thick := float(sk.thick)
	var kerb := float(sk.kerb)
	var every := float(sk.pillar_every)
	var bury := float(sk.bury_m)
	var slab := mats.hull(-50.0, 2.0)
	var edge := glow(mats, strip, float(sk.glow_energy))
	var dash := mats.flat(Color(str(sk.dash)), 0.8)
	var out := { "slabs": 0, "piers": 0 }
	var run := every * 0.5
	for i in pts.size() - 1:
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var dlt := p1 - p0
		var flat := Vector2(dlt.x, dlt.z).length()
		if flat < 0.5:
			continue
		var mid := (p0 + p1) * 0.5
		var g := float(ground.call(Vector2(mid.x, mid.z)))
		run += flat
		if g > mid.y + bury:
			continue
		var length := snappedf(dlt.length() + 0.5, 0.1)
		var basis := Basis(Vector3.UP, atan2(-dlt.z, dlt.x)) * Basis(Vector3(0, 0, 1), atan2(dlt.y, flat))
		kit._xf = Transform3D(basis, mid)
		kit.part(kit.box(length, thick, width), slab, Vector3(0, -thick * 0.5, 0))
		kit.part(kit.box(length * 0.45, 0.04, 0.3), dash, Vector3(0, 0.02, 0))
		for s in [-1.0, 1.0]:
			var z: float = s * (width * 0.5 - 0.2)
			kit.part(kit.box(length, kerb, 0.4), kit.trim, Vector3(0, kerb * 0.5, z))
			kit.part(kit.box(length, 0.12, 0.14), edge, Vector3(0, kerb + 0.06, z))
		out.slabs += 1
		if run >= every and mid.y - thick - g > 3.0:
			run = 0.0
			var ph := snappedf(mid.y - thick - g + 1.0, 0.5)
			var yaw := Basis(Vector3.UP, atan2(-dlt.z, dlt.x))
			kit._xf = Transform3D(yaw, Vector3(mid.x, g - 1.0, mid.z))
			kit.part(kit.box(float(sk.pillar[0]), ph, float(sk.pillar[1])), kit.trim, Vector3(0, ph * 0.5, 0))
			kit.part(kit.box(float(sk.pillar[0]) + 0.8, 1.4, width * 0.8), kit.trim, Vector3(0, ph - 0.7, 0))
			out.piers += 1
	return out
