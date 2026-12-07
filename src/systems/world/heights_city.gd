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


# ---------------------------------------------------------------- paint

## Every kind of floor the city lays; each has a surface in heights_city.json
## `floors` (tests/test_heights_paint.gut.gd checks the table has them all).
const FLOORS := ["terrace", "wall_street", "avenue", "square", "shelf_stone", "shelf_noir", "shelf_works",
	"shelf_market", "plaza", "plaza_noir", "footbridge", "deck", "ramp", "way", "kerb", "pier", "pad", "pad_rim", "forecourt"]
## The surfaces a look can name besides the metal shader's finishes.
const PLASTERS := ["plaster", "paint", "stone", "flags", "slabs"]
const KINDS := ["plaster", "paint", "stone", "flags", "slabs", "paving", "wood", "enamel"]

static var _paints := {}
## The frame the pieces being queued stand in (a centre's rock): a wall's stone
## courses and its dirt band are laid in it, so they are level on a rock far
## round the ball. use_frame() sets it; every builder here does.
static var _frame := Transform3D.IDENTITY
static var _frame_key := ""


static func use_frame(frame: Transform3D) -> void:
	_frame = frame
	_frame_key = "%d" % hash([frame.origin.snappedf(0.01), frame.basis.get_euler().snappedf(0.0001)])


## Whether `spec` ([kind, colour, ...]) names a surface there is.
static func is_surface(spec) -> bool:
	if not (spec is Array) or (spec as Array).is_empty():
		return false
	var kind := str(spec[0])
	if kind not in KINDS and not SpaceStation.FINISHES.has(kind):
		return false
	return kind == "paving" or ((spec as Array).size() > 1 and Color.html_is_valid(str(spec[1])))


## A surface from the look, one material each, shared: [kind, colour, size].
##   plaster  the town's plaster, coloured through its style (the red rock)
##   paint    plaster in the colour as written
##   stone    dressed stone blocks in the colour as written (size: a block's length)
##   flags    flagstones in the colour as written (size: a slab)
##   slabs    plain square slabs in the colour as written (size: a slab)
##   paving   the town's own paving (size: a slab; no colour)
##   wood     the stalls' planks
##   enamel   painted metal (doors, shutters)
##   anything else: a finish of the metal shader we already compile
## `opt`: ground_y (where the wall meets its ground, in the frame: the dirt
## rises from there; none without it), band (a painted band's colour) and
## band_y (its height in the frame).
static func surface(mats: LookMaterials, spec: Array, opt := {}) -> Material:
	var kind := str(spec[0])
	var c := Color(str(spec[1])) if spec.size() > 1 and Color.html_is_valid(str(spec[1])) else Color("#c4a882")
	var size := float(spec[2]) if spec.size() > 2 else 0.0
	match kind:
		"paving":
			return mats.paving(size if size > 0.0 else 1.1)
		"wood":
			return mats.wood(c)
		"enamel":
			return StallTextures.painted(c, 0.6, 0.3)
	if kind in PLASTERS:
		return _plaster(mats, kind, c, size, opt)
	return _metal(mats, kind, c)


static func _plaster(mats: LookMaterials, kind: String, c: Color, size: float, opt: Dictionary) -> Material:
	var gy := float(opt.get("ground_y", -1.0e7))
	var band_y := float(opt.get("band_y", -1000.0))
	var band: Color = opt.get("band", LookMaterials.CLOTH_TEAL)
	var key := "%s/%s/%s/%s/%s/%s/%s/%d" % [kind, c.to_html(), size, gy, band_y, band.to_html(), _frame_key, mats.get_instance_id()]
	if _paints.has(key) and is_instance_valid(_paints[key]):
		return _paints[key]
	# The town's own plaster (its style's dirt, drift and finish), then ours over it.
	var base: Material = mats.plaster(gy, band_y, band, c)
	var m: Material = base
	if base is ShaderMaterial and (base as ShaderMaterial).shader == LookMaterials.PLASTER:
		var sm: ShaderMaterial = base.duplicate()
		sm.set_shader_parameter("local_from_world", Projection(_frame.affine_inverse()))
		if kind != "plaster":
			sm.set_shader_parameter("plaster", c)
			sm.set_shader_parameter("band_color", band)
		if gy < -1.0e6:
			sm.set_shader_parameter("dirt_height", 0.0)
		match kind:
			"stone":
				sm.set_shader_parameter("stone", 1.0)
				sm.set_shader_parameter("block_size", Vector2(size if size > 0.0 else 1.1, (size if size > 0.0 else 1.1) * 0.42))
				sm.set_shader_parameter("mortar_color", c.darkened(0.5))
			"flags", "slabs":
				sm.set_shader_parameter("stone", 1.0 if kind == "flags" else 0.0)
				sm.set_shader_parameter("tile_size", size if size > 0.0 else 1.1)
				sm.set_shader_parameter("dirt_height", 0.0)
				sm.set_shader_parameter("mortar_color", c.darkened(0.55))
				sm.set_shader_parameter("metallic_amount", 0.0)
		m = sm
	_paints[key] = m
	return m


## A finish of the metal shader in `c`. The room finishes (tile, plate, rubber,
## pavers...) take the colour as their tint; the ship's own (hull, wall, deck,
## trim) take it as their metal's colour, which RanchHouse.finish leaves grey.
static func _metal(mats: LookMaterials, name: String, c: Color) -> Material:
	var key := "metal/%s/%s" % [name, c.to_html()]
	if _paints.has(key) and is_instance_valid(_paints[key]):
		return _paints[key]
	var sm := ShaderMaterial.new()
	sm.shader = RanchHouse.SHADER
	sm.set_shader_parameter("finish", int(SpaceStation.FINISHES.get(name, 3)))
	sm.set_shader_parameter("tint", c)
	sm.set_shader_parameter("hull_color", c)
	sm.set_shader_parameter("wall_color", c)
	sm.set_shader_parameter("deck_color", c)
	sm.set_shader_parameter("trim_color", c if name == "trim" else c.darkened(0.35))
	sm.set_shader_parameter("room_n", 0.0)
	var noise := _noise(mats)
	if noise != null:
		sm.set_shader_parameter("noise_tex", noise)
	_paints[key] = sm
	return sm


## How many materials the city's paint has made (a cap in the test).
static func paint_count() -> int:
	return _paints.size()


## A kind of floor's surface (heights_city.json `floors`).
static func floor_mat(mats: LookMaterials, kind: String) -> Material:
	var fl: Dictionary = data().get("floors", {})
	var spec = fl.get(kind, ["paving", "", 1.1])
	var m := surface(mats, spec if spec is Array else ["paving", "", 1.1])
	_lies_flat[m.get_instance_id()] = true
	return m


## What lies flat on something bigger (a street's paving, a roof's finish, a
## ledge) throws no shadow of its own: the block or the rock under it does.
## Turns the shadow pass off for those meshes under `root`; how many.
static var _lies_flat := {}
static func flat_shadows_off(root: Node3D) -> int:
	var off := 0
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := ch as GeometryInstance3D
		var m: Material = gi.material_override
		if m != null and _lies_flat.has(m.get_instance_id()):
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			off += 1
	return off


## A shelf street's floor by the look of its centre.
static func shelf_floor(style: String) -> String:
	if not is_noir(style):
		return "shelf_stone"
	return "shelf_%s" % style if (data().get("floors", {}) as Dictionary).has("shelf_%s" % style) else "shelf_noir"


## The walls of a look: stone's, or a noir look's with its district's over them.
static func walls_of(style: String) -> Array:
	return look_of(style).walls if is_noir(style) else data().stone.walls


## A block's wall: one of its look's walls by turn.
static func wall_mat(mats: LookMaterials, style: String, i: int) -> Material:
	var ws := walls_of(style)
	return surface(mats, ws[absi(i) % ws.size()])


## A part of a block in its look's own finish (`base`: its ground floor,
## `roof`, `accent`: the band over the ground floor); null where the look has
## none.
static func part_mat(mats: LookMaterials, style: String, part: String) -> Material:
	var lk: Dictionary = look_of(style) if is_noir(style) else data().stone
	var spec = lk.get(part)
	if not (spec is Array):
		return null
	var m := surface(mats, spec)
	if part != "base":
		_lies_flat[m.get_instance_id()] = true
	return m


## A shack's wall: painted plaster or scrap metal, by turn (shanty.walls); the
## dirt rises from the valley floor it stands on.
static func shanty_mat(mats: LookMaterials, i: int) -> Material:
	var ws: Array = data().shanty.walls
	# (No dirt band: a shack stands on its own ground, anywhere from the rock's
	# foot down the slope, and one material is every shack's.)
	return surface(mats, ws[absi(i) % ws.size()])


## [plaster or a metal finish, colour] as a material (one each, shared).
static func _finish(mats: LookMaterials, w: Array) -> Material:
	return surface(mats, w)


static func trim_mat(kit, mats: LookMaterials, style: String) -> Material:
	if is_noir(style):
		return surface(mats, look_of(style).trim)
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
	var base := part_mat(mats, style, "base")
	if far:
		kit.part(kit.box(lx, h, lz), wall, Vector3(0, h * 0.5, 0))
	elif base != null and h > fl * 2.0:
		# The ground floor in its own finish: the body in two boxes, one on the
		# other (the same faces as one box, so nothing new shares a plane), and
		# one collider for both.
		kit.part(kit.box(lx, fl, lz), base, Vector3(0, fl * 0.5, 0))
		kit.part(kit.box(lx, h - fl, lz), wall, Vector3(0, fl + (h - fl) * 0.5, 0))
		kit.add_collider(at * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(lx, h, lz))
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
	var accent := part_mat(mats, style, "accent")
	var f := every
	while f * fl < h - 1.0:
		# (The ledge over the ground floor is the look's accent, where it has one.)
		kit.part(kit.box(lx + 0.4, 0.22, lz + 0.4), accent if f == every and accent != null else (trim if noir else wall), Vector3(0, f * fl, 0))
		f += every
	var roof := part_mat(mats, style, "roof")
	if plaza:
		kit.part(kit.box(lx + 2.4, 0.14, lz), floor_mat(mats, "plaza_noir" if noir else "plaza"), Vector3(-1.0, h + 0.07, 0))
		kit.part(kit.box(0.08, 0.08, lz), kit.metal, Vector3(lx * 0.5 - 0.1, h + 1.0, 0))
		for s in [-1.0, 0.0, 1.0]:
			kit.part(kit.box(0.08, 1.0, 0.08), kit.metal, Vector3(lx * 0.5 - 0.1, h + 0.5, s * (lz * 0.5 - 0.1)))
	else:
		kit.parapet(lx + 0.2, lz + 0.2, h, 0.6, wall)
		if roof != null:
			# The roof's own finish, inside the parapet, 5 cm over the body's top.
			kit.part(kit.box(lx - 0.5, 0.05, lz - 0.5), roof, Vector3(0, h + 0.025, 0))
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
## Where a shack's ground is asked: its middle and its four corners.
const SEAT := [[0.0, 0.0], [0.5, 0.5], [0.5, -0.5], [-0.5, 0.5], [-0.5, -0.5]]


## The shanty belt round a centre's foot (`plan` standing in `frame`): see
## heights_city.json `shanty`. `keep`: circles [Vector2 in the rock's frame,
## radius] no shack stands in (neighbouring rocks, roads), a plain list or
## keep_bins's; `gate`: the rock's +X side stays open for a lift and its road.
## `ground`: the land's height at a point of the rock's frame (none: the
## rock's foot level), what a shack stands on.
## `style` "noir" hangs a neon sign on a few. Near, a shack is solid (one box,
## its whole stack). `far`: one plain box a shack. `only`: one wedge of it.
## { shacks, boxes: [[Transform3D in the rock's frame, size]] } of what it built.
static func shanty(kits: Array, mats: LookMaterials, plan: Dictionary, frame: Transform3D, style: String, seed: int,
		far := false, only := -1, gate := false, keep = [], ground := Callable()) -> Dictionary:
	var d := data()
	var sh: Dictionary = d.shanty
	use_frame(frame)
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
			# It stands on the ground under it (issue #1111): `ground` is the land's
			# height at a point, in the rock's frame (the ball curves away from the
			# rock's foot, and the sand rolls). Its floor is its lowest corner's
			# ground, so no corner hangs in the air; where the ground falls more
			# than seat_m across it, there is no shack.
			var gy := 0.0
			if ground.is_valid():
				var ux := Vector2.from_angle(ac)
				var uz := ux.orthogonal()
				var lo := INF
				var hi := -INF
				for cs in SEAT:
					var g := float(ground.call(p + ux * dp * float(cs[0]) + uz * w * float(cs[1])))
					lo = minf(lo, g)
					hi = maxf(hi, g)
				if hi - lo > float(sh.get("seat_m", 1.5)):
					out["unseated"] = int(out.get("unseated", 0)) + 1
					continue
				gy = lo
			out.shacks += 1
			var kit = kits[sec if only < 0 else 0]
			var st := 1 + int(_h(n, 4, 32) * _h(n, 5, 32) * tall * 1.6)
			var bx := Transform3D(Basis(Vector3.UP, -ac + deg_to_rad((_h(n, 6, 32) - 0.5) * float(sh.yaw_jitter_deg))), Vector3(p.x, gy, p.y))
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


# ---------------------------------------------------------------- the quarter on a top

## The quarter round a walled town on a centre's top (the Crown: the port's
## small homes, outside its wall): see heights_city.json `quarter`. Rows of
## homes round the town's wall, each row a set distance from it (straight along
## a side, an arc round a corner), back to back in pairs with a lane between
## pairs, their doors on the lanes; a street along the wall, a walk along the
## rim, an avenue from each of the wall's gates straight out to the rim.
## `q` (Heights.quarter_of, all in the rock's frame): { y (the top's floor),
## centre, rect (the town's wall, its outer faces), gates: [[Vector2 at,
## Vector2 out]], clear: [Rect2 nothing stands in], tier (the rock's top tier:
## the rim) }. `keep`: as the shanty's. Near, a home is solid (a box, two with
## an upper storey). `far`: one plain box a home. `only`: one wedge of it.
## { homes, boxes: [[Transform3D in the rock's frame, size]] } of what it built.
static func quarter(kits: Array, mats: LookMaterials, frame: Transform3D, q: Dictionary, seed: int,
		far := false, only := -1, keep = []) -> Dictionary:
	var d := data()
	var qd: Dictionary = d.quarter
	use_frame(frame)
	var ns := kits.size() if only < 0 else int(d.far.sectors)
	var out := { "homes": 0, "boxes": [] }
	var rect: Rect2 = q.rect
	var c: Vector2 = q.centre
	var tier: Dictionary = q.tier
	var top := float(tier.top)
	var dmax := float(qd.depth[1])
	var back := float(qd.back_m)
	# How far a row can stand from the wall: the rim's farthest reach from it.
	var far_off := 0.0
	for i in 96:
		var a := TAU * float(i) / 96.0
		var pr: Vector2 = c + Vector2.from_angle(a) * RockMountain.wall(tier, a, top)
		far_off = maxf(far_off, _rect_dist(rect, pr))
	# The wall's sides and corners, going round: [from, along, length, out].
	var x0 := rect.position.x
	var x1 := rect.end.x
	var z0 := rect.position.y
	var z1 := rect.end.y
	var sides := [
		[Vector2(x0, z0), Vector2.RIGHT, x1 - x0, Vector2.UP],
		[Vector2(x1, z0), Vector2.DOWN, z1 - z0, Vector2.RIGHT],
		[Vector2(x1, z1), Vector2.LEFT, x1 - x0, Vector2.DOWN],
		[Vector2(x0, z1), Vector2.UP, z1 - z0, Vector2.LEFT]]
	var off := float(qd.wall_street_m)
	var row := 0
	var st := { "n": seed * 9973 }
	# The first rows are city blocks, not homes (`tall_rows`: [storeys from, to]
	# a row, counting out from the town; `tall_width`: how much wider their lots).
	var tall: Array = q.get("tall_rows", qd.get("tall_rows", []))
	var tall_w := float(qd.get("tall_width", 1.5))
	while off + float(qd.depth[0]) < far_off:
		var facing_in := row % 2 == 0
		# A block's ledges and parapet stand out from its body: a tall row keeps
		# that much more between two of them, so none cross at a corner.
		var pad := float(qd.get("tall_pad", 0.6)) if row < tall.size() else 0.0
		for k in 4:
			var sd: Array = sides[k]
			var from: Vector2 = sd[0]
			var along: Vector2 = sd[1]
			var outw: Vector2 = sd[3]
			# Along the side.
			var s := _h(seed, row * 8 + k, 71) * float(qd.gap[1]) + pad * 0.5
			while s < float(sd[2]):
				var lot := _lot(qd, st)
				if row < tall.size():
					_tall_lot(lot, tall[row], tall_w, dmax)
				var w: float = lot.w
				var dp: float = lot.dp
				var at := s + w * 0.5
				s += w + float(lot.gap)
				if s - float(lot.gap) + pad * 0.5 > float(sd[2]) or lot.yard:
					continue
				# A row's fronts stand in line on its lane; its backs wander.
				var oc := off + dp * 0.5 if facing_in else off + dmax - dp * 0.5
				lot["row"] = row
				_quarter_home(kits, mats, frame, q, out, from + along * at + outw * oc, outw, lot, facing_in, far, only, ns, keep)
			# Round the corner at the side's end: the next side's first corner.
			var corner: Vector2 = (sides[(k + 1) % 4] as Array)[0]
			var a0 := outw.angle()
			var a := 0.0
			while a < PI * 0.5:
				var lot := _lot(qd, st)
				if row < tall.size():
					# Round a corner a block is a home's width and a little shallower:
					# a wide box's back corners would reach into the row behind.
					_tall_lot(lot, tall[row], 1.0, dmax - float(qd.get("tall_corner_cut", 1.5)))
				var w: float = lot.w
				var dp: float = lot.dp
				var oc := off + dp * 0.5 if facing_in else off + dmax - dp * 0.5
				# The angle a home takes is by its inner face (its corners must not cross).
				var inner := oc - dp * 0.5
				if inner < (w + pad) * 0.5 + 0.5:
					break
				var half := asin(minf(1.0, (w + pad) * 0.5 / inner))
				var ac := a + half
				a += 2.0 * half + float(lot.gap) / inner
				if a - float(lot.gap) / inner > PI * 0.5 or lot.yard:
					continue
				var u := Vector2.from_angle(a0 + ac)
				if row == 0:
					# The wall street turns a square corner: nothing stands in it.
					var nx: Vector2 = (sides[(k + 1) % 4] as Array)[3]
					var in_corner := false
					for sgn in [-0.5, 0.5]:
						var v: Vector2 = u * inner + u.orthogonal() * w * float(sgn)
						if v.dot(outw) < off and v.dot(nx) < off:
							in_corner = true
					if in_corner:
						continue
				lot["row"] = row
				_quarter_home(kits, mats, frame, q, out, corner + u * oc, u, lot, facing_in, far, only, ns, keep)
		# Back to back, then a lane.
		off += dmax + (back if facing_in else lerpf(float(qd.lane_m[0]), float(qd.lane_m[1]), _h(seed, row, 73)))
		row += 1
	return out


## The next lot of a row: { w, dp, gap, yard, n }.
static func _lot(qd: Dictionary, st: Dictionary) -> Dictionary:
	st.n = int(st.n) + 1
	var n: int = st.n
	return { "n": n,
		"w": snappedf(lerpf(float(qd.width[0]), float(qd.width[1]), _h(n, 0, 72)), 0.5),
		"dp": snappedf(lerpf(float(qd.depth[0]), float(qd.depth[1]), _h(n, 1, 72)), 0.5),
		"gap": lerpf(float(qd.gap[0]), float(qd.gap[1]), _h(n, 2, 72)),
		"yard": _h(n, 3, 72) < float(qd.yard_share) }


## A lot of a tall row: wider, the row's full depth, never a yard, and its
## storeys ([from, to]).
static func _tall_lot(lot: Dictionary, storeys: Array, wider: float, depth: float) -> void:
	lot["w"] = snappedf(float(lot.w) * wider, 0.5)
	lot["dp"] = depth
	lot["yard"] = false
	lot["storeys"] = storeys


## How far `p` is outside `r` (0 inside it).
static func _rect_dist(r: Rect2, p: Vector2) -> float:
	return Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)).length()


## One home of the quarter at `p`, its back or its door (`facing_in`) to the
## town along `u` (out from the wall): built if it is whole inside the rim's
## walk, off the gates' avenues, off `q.clear` and `keep`.
static func _quarter_home(kits: Array, mats: LookMaterials, frame: Transform3D, q: Dictionary, out: Dictionary,
		p: Vector2, u: Vector2, lot: Dictionary, facing_in: bool, far: bool, only: int, ns: int, keep) -> void:
	var qd: Dictionary = data().quarter
	var c: Vector2 = q.centre
	var tier: Dictionary = q.tier
	var top := float(tier.top)
	var y := float(q.y)
	var w: float = lot.w
	var dp: float = lot.dp
	var n: int = lot.n
	var t := u.orthogonal()
	# Inside the rim's walk: every corner of it.
	var edge := float(qd.edge_m) + float(qd.terrace.inset_m)
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			var pc: Vector2 = p + u * dp * sx + t * w * sz - c
			if pc.length() + edge > RockMountain.wall(tier, pc.angle(), top):
				return
	# Off the avenues out from the gates.
	var street := float(qd.wall_street_m)
	var ave := float(qd.avenue_m) * 0.5
	for g in q.gates:
		var v: Vector2 = p - (g[0] as Vector2)
		var gd: Vector2 = g[1]
		var perp := gd.orthogonal()
		var reach := absf(perp.dot(u)) * dp * 0.5 + absf(perp.dot(t)) * w * 0.5
		if v.dot(gd) > -street and absf(v.dot(perp)) < ave + reach:
			return
	for cr in q.clear:
		if (cr as Rect2).grow(Vector2(dp, w).length() * 0.5).has_point(p):
			return
	var heights: Array = qd.heights
	var kinds: Array = qd.looks
	var kind_sum := 0.0
	for k in kinds:
		kind_sum += float(k[1])
	var level := int(_h(n, 4, 72) * float(heights.size())) % heights.size()
	var h := float(heights[level])
	var pick := _h(n, 5, 72) * kind_sum
	var kind := str(kinds[0][0])
	for k in kinds:
		pick -= float(k[1])
		if pick < 0.0:
			kind = str(k[0])
			break
	# A tall row's lot is a city block in the stone look, so many storeys.
	var storeys: Array = lot.get("storeys", [])
	var is_block := storeys.size() >= 2
	if is_block:
		var span := maxi(1, int(storeys[1]) - int(storeys[0]) + 1)
		h = float(data().floor_m) * float(int(storeys[0]) + int(_h(n, 4, 72) * float(span)) % span)
		kind = "block"
	var ac := u.angle()
	if in_keep(keep, p, ac, Vector2(dp, w) * 0.5, y + h + (float(qd.upper_m) if kind == "stepped" else 0.0)):
		return
	var sec := sector_of(p - c, ns)
	out.homes += 1
	if is_block:
		out["blocks"] = int(out.get("blocks", 0)) + 1
	if only >= 0 and sec != only:
		return
	var kit = kits[sec if only < 0 else 0]
	var bx := Transform3D(Basis(Vector3.UP, -ac + (PI if facing_in else 0.0)), Vector3(p.x, y, p.y))
	kit._xf = frame * bx
	if is_block:
		# Its wall is one of a few of the stone look's (`tall_walls`: which), so
		# the far quarter stays a handful of meshes a wedge.
		var ws := walls_of("stone")
		var picks: Array = qd.get("tall_walls", [0])
		var bi := n * ws.size() + int(picks[n % picks.size()]) % ws.size()
		var wm := wall_mat(mats, "stone", bi)
		_bodies[wm.get_instance_id()] = true           # a block's body throws a shadow, as a home's
		var bm := part_mat(mats, "stone", "base")
		if bm != null:
			_bodies[bm.get_instance_id()] = true
		if far:
			kit.part(kit.box(dp, h, w), wm, Vector3(0, h * 0.5, 0))
		else:
			# One collider a block: its body. (The parapet's four are on a roof
			# nobody walks; render rules, few colliders.)
			var s0: int = (kit._solids as Array).size()
			block(kit, mats, frame * bx, dp, w, h, "stone", bi)
			(kit._solids as Array).resize(s0 + 1)
		(out.boxes as Array).append([bx * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(dp, h, w)])
		return
	# Its street: the pair of rows it stands in (they face the same lane).
	for b in home(kit, mats, dp, w, h, n, (int(lot.get("row", 0)) + 1) / 2, kind, y, far):
		(out.boxes as Array).append([bx * (b[0] as Transform3D), b[1]])


## Which of the quarter's walls home `i` on street `street` wears: a street
## picks from `per_street` of them in a row, and the next street starts
## `street_step` further down the list, so a street has its own colours and
## the next one is a little different. The same home, the same wall.
static func home_spec(i: int, street: int) -> Array:
	var qd: Dictionary = data().quarter
	var ws: Array = qd.walls
	var span := clampi(int(qd.get("per_street", ws.size())), 1, ws.size())
	return ws[(maxi(street, 0) * int(qd.get("street_step", 1)) + absi(hash([i, 77])) % span) % ws.size()]


## A home's wall ([kind, colour, band colour, band height]): the dirt rises
## from `ground_y` (the top's floor, in the frame) and its painted band is that
## high over it.
static func home_mat(mats: LookMaterials, i: int, street: int, ground_y: float) -> Material:
	var w := home_spec(i, street)
	var opt := { "ground_y": ground_y }
	if w.size() > 3 and Color.html_is_valid(str(w[2])):
		opt["band"] = Color(str(w[2]))
		opt["band_y"] = ground_y + float(w[3])
	var m := surface(mats, [w[0], w[1]], opt)
	_bodies[m.get_instance_id()] = true
	return m


## A home's plain door and the visor over it: one of the quarter's `doors`.
static func door_mat(kit, i: int) -> Material:
	var ds: Array = data().quarter.get("doors", [])
	return surface(kit.mats, ds[absi(hash([i, 78])) % ds.size()]) if not ds.is_empty() else kit.panel


## Only a home's body throws a shadow: its door, visor, windows and parapet sit
## on that body, and a shadow pass a home for each of them is what a top of a
## thousand homes can not pay (render rules: budget what is drawn).
static var _bodies := {}
static func body_shadows_only(root: Node3D) -> int:
	var off := 0
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := ch as GeometryInstance3D
		var m: Material = gi.material_override
		if m == null or not _bodies.has(m.get_instance_id()):
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			off += 1
	return off


## One small home in the kit's frame (its base on the origin, +X its door
## side), `lx` deep and `lz` wide: the town's huts in a few boxes, with the
## town's own door and window. `kind`: block (a flat roof behind a parapet),
## stepped (an upper storey at the back, a terrace in front of it), long (a
## barrel roof), round (a drum under a dome). `street`: which of the quarter's
## streets it is on (home_spec: its wall); `ground_y`: the floor it stands on,
## in the frame. `far`: one plain box in the same wall. What stands in the
## ship's ground: [[Transform3D in the home's frame, size]].
static func home(kit, mats: LookMaterials, lx: float, lz: float, h: float, i: int, street: int, kind: String,
		ground_y: float, far := false) -> Array:
	var qd: Dictionary = data().quarter
	var out: Array = [[Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(lx, h, lz)]]
	var mat := home_mat(mats, i, street, ground_y)
	if far:
		kit.part(kit.box(lx, h, lz), mat, Vector3(0, h * 0.5, 0))
		return out
	var at: Transform3D = kit._xf
	var front := lx * 0.5
	var dz := clampf((_h(i, 6, 74) - 0.5) * (lz - 2.4), -lz * 0.5 + 1.2, lz * 0.5 - 1.2)
	var win_y := minf(h * 0.58, h - 1.0)
	var win_z := dz + (2.2 if dz < 0.0 else -2.2)
	var window := _h(i, 7, 74) < float(qd.window_share) and absf(win_z) < lz * 0.5 - 0.8
	if kind == "round":
		var r := minf(lx, lz) * 0.5
		kit.part(kit.cyl(r * 0.97, r, h, 14), mat, Vector3(0, h * 0.5, 0))
		kit.part(kit.ball(snappedf(r * 0.86, 0.25), snappedf(r * 0.5, 0.25), true, 12), mat, Vector3(0, h, 0))
		kit.part(kit.cyl(0.22, 0.32, 0.35, 8), kit.trim, Vector3(0, h + snappedf(r * 0.5, 0.25) + 0.1, 0))
		_home_door(kit, TownBuildings.on_round(r - 0.04, 0, 0.0), i)
		if window:
			kit.window(TownBuildings.on_round(r - 0.02, win_y, 0.9), 0.9, 0.55)
		out[0] = [Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(r * 1.7, h, r * 1.7)]
		out.append([Transform3D(Basis.IDENTITY, Vector3(0, h + r * 0.2, 0)), Vector3(r * 1.2, r * 0.4, r * 1.2)])
	else:
		var hb := h - 0.6 if kind == "long" else h
		kit.part(kit.box(lx, hb, lz), mat, Vector3(0, hb * 0.5, 0))
		out[0] = [Transform3D(Basis.IDENTITY, Vector3(0, hb * 0.5, 0)), Vector3(lx, hb, lz)]
		_home_door(kit, TownBuildings.on_wall(front - 0.02, 0, dz), i)
		kit.part(kit.box(0.8, 0.1, 2.0), door_mat(kit, i), Vector3(front + 0.25, 2.65, dz))      # the visor over the door
		match kind:
			"stepped":
				# The upper storey at the back, a terrace in front of it.
				var up := float(qd.upper_m)
				var ux := snappedf(lx * 0.5, 0.5)
				var uz := snappedf(lz * 0.64, 0.5)
				var cx := -lx * 0.5 + ux * 0.5 + 0.2
				kit.part(kit.box(ux, up, uz), mat, Vector3(cx, hb + up * 0.5, 0))
				kit.part(kit.box(ux + 0.3, 0.18, uz + 0.3), kit.trim, Vector3(cx, hb + up + 0.09, 0))
				kit.part(kit.box(0.22, 0.45, lz - 0.1), mat, Vector3(front - 0.16, hb + 0.225, 0))
				kit.window(TownBuildings.on_wall(cx + ux * 0.5, hb + up * 0.55, 0), 1.0, 0.55)
				out.append([Transform3D(Basis.IDENTITY, Vector3(cx, hb + up * 0.5, 0)), Vector3(ux, up, uz)])
			"long":
				# A barrel roof along the long side.
				var long_z := lz >= lx
				var vr := snappedf(minf(lx, lz) * 0.46, 0.25)
				var length := maxf(lx, lz) - 0.3
				kit.part(kit.cyl(vr, vr, length, 10), mat, Vector3(0, hb - 0.05, 0), TownBuildings.AXIS_Z if long_z else TownBuildings.AXIS_X)
				out.append([Transform3D(Basis.IDENTITY, Vector3(0, hb + vr * 0.35, 0)),
					Vector3(vr * 1.4, vr * 0.7, length) if long_z else Vector3(length, vr * 0.7, vr * 1.4)])
			_:
				# A flat roof behind a parapet, something standing on it.
				var pt := 0.22
				var ph := 0.45
				kit.part(kit.box(lx, ph, pt), mat, Vector3(0, hb + ph * 0.5, lz * 0.5 - pt * 0.5))
				kit.part(kit.box(lx, ph, pt), mat, Vector3(0, hb + ph * 0.5, -lz * 0.5 + pt * 0.5))
				kit.part(kit.box(pt, ph, lz - 2.0 * pt), mat, Vector3(front - pt * 0.5, hb + ph * 0.5, 0))
				kit.part(kit.box(pt, ph, lz - 2.0 * pt), mat, Vector3(-front + pt * 0.5, hb + ph * 0.5, 0))
				if _h(i, 8, 74) < float(qd.roof_box_share):
					kit.part(kit.box(1.2, 0.8, 1.0), kit.trim, Vector3(-lx * 0.2, hb + 0.4, lz * 0.18))
		if window and kind != "stepped":
			kit.window(TownBuildings.on_wall(front, win_y, win_z), 1.0, 0.6)
	for b in out:
		kit.add_collider(at * (b[0] as Transform3D), b[1])
	return out


## A home's door on the wall frame `on` (+X out of the wall, its foot on the
## origin): the town's arched door on `door_share` of them, a plain one on the
## rest (a frame, a panel 2 cm prouder, the same light bar), a sixth the
## triangles.
static func _home_door(kit, on: Transform3D, i: int) -> void:
	if _h(i, 9, 74) < float(data().quarter.door_share):
		kit.door(on)
		return
	kit._at(on, kit.box(0.12, 2.3, 1.7), kit.trim, Vector3(0.02, 1.15, 0))
	kit._at(on, kit.box(0.1, 2.1, 1.3), door_mat(kit, i), Vector3(0.05, 1.05, 0))
	kit._at(on, kit.box(0.04, 0.08, 0.9), kit.door_glow, Vector3(0.12, 1.85, 0))


## The quarter's streets painted on its paving (`plan`: QuarterStreets.plan):
## a thin slab a stretch of the wall street and of every avenue, and one a
## square, each in its own surface (floors: wall_street, avenue, square). The
## lanes are the paving itself. Each kind lies at its own height over the
## paving, so where an avenue crosses the wall street no two share a plane
## (RENDER_RULES 7b); what walks there stands on the paving under it. A
## forecourt (`q.forecourts`: the ground out front of the town's gate, which
## the town leaves as sand) is paved the same way, over them all. `only`:
## one wedge's. How many slabs.
const STREET_LIFT := { "wall": 0.02, "avenue": 0.035, "square": 0.05, "forecourt": 0.065 }
static func street_paint(kit, mats: LookMaterials, frame: Transform3D, q: Dictionary, plan: Dictionary, only := -1) -> int:
	var ns := int(data().far.sectors)
	var c: Vector2 = q.centre
	var y := float(q.y)
	var made := 0
	use_frame(frame)
	for st in plan.get("stretches", []):
		var kind := str(st.kind)
		if not STREET_LIFT.has(kind):
			continue
		var a: Vector2 = st.a
		var b: Vector2 = st.b
		var length := a.distance_to(b)
		if length < 1.0:
			continue
		var mat := floor_mat(mats, "wall_street" if kind == "wall" else kind)
		var lift := float(STREET_LIFT[kind])
		var dir := (b - a) / length
		# In pieces of 24 m or so, each in the wedge its middle is in.
		var n := maxi(1, int(ceil(length / 24.0)))
		var piece := snappedf(length / float(n), 0.01)
		for i in n:
			var m := a + dir * (float(i) + 0.5) * length / float(n)
			if only >= 0 and sector_of(m - c, ns) != only:
				continue
			kit._xf = frame * Transform3D(Basis(Vector3.UP, atan2(-dir.y, dir.x)), Vector3(m.x, y, m.y))
			kit.part(kit.box(piece, 0.1, float(st.w)), mat, Vector3(0, lift - 0.05, 0))
			made += 1
	for sq in plan.get("squares", []):
		var r: Rect2 = sq.rect
		var m := r.get_center()
		if only >= 0 and sector_of(m - c, ns) != only:
			continue
		kit._xf = frame * Transform3D(Basis.IDENTITY, Vector3(m.x, y, m.y))
		kit.part(kit.box(snappedf(r.size.x, 0.01), 0.1, snappedf(r.size.y, 0.01)), floor_mat(mats, "square"), Vector3(0, float(STREET_LIFT.square) - 0.05, 0))
		made += 1
	for fc in q.get("forecourts", []):
		# In pieces of 24 m or so along its length, each in the wedge its middle is in.
		var r: Rect2 = fc
		var long_z := r.size.y >= r.size.x
		var length := r.size.y if long_z else r.size.x
		var n := maxi(1, int(ceil(length / 24.0)))
		var piece := snappedf(length / float(n), 0.01)
		for i in n:
			var t := (float(i) + 0.5) * length / float(n)
			var m := r.position + (Vector2(r.size.x * 0.5, t) if long_z else Vector2(t, r.size.y * 0.5))
			if only >= 0 and sector_of(m - c, ns) != only:
				continue
			kit._xf = frame * Transform3D(Basis.IDENTITY, Vector3(m.x, y, m.y))
			kit.part(kit.box(snappedf(r.size.x, 0.01) if long_z else piece, 0.1, piece if long_z else snappedf(r.size.y, 0.01)),
				floor_mat(mats, "forecourt"), Vector3(0, float(STREET_LIFT.forecourt) - 0.05, 0))
			made += 1
	return made


## How far the top's paving reaches at angle `a` from its middle: `inset`
## inside the rock's rim.
static func terrace_edge(q: Dictionary, a: float) -> float:
	var tier: Dictionary = q.tier
	return RockMountain.wall(tier, a, float(tier.top)) - float(data().quarter.terrace.inset_m)


## The top's paving round the town's wall, one piece, out to the rim: the
## streets the quarter stands on, level with the town's own floor (the sand
## lies under it: PlanetSphere.crown_under), butted to the wall and the gate's
## apron (`q.hole`), with a skirt down to the rock's own top. In the rock's frame.
static func terrace_mesh(q: Dictionary) -> ArrayMesh:
	var td: Dictionary = data().quarter.terrace
	var rect: Rect2 = q.get("hole", q.rect)
	var c: Vector2 = q.centre
	var y := float(q.y)
	var y0 := y - float(td.thick_m)
	var n := int(td.segments)
	var angles: Array = []
	for i in n:
		angles.append(TAU * float(i) / float(n) - PI)
	for corner in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
		angles.append((corner - c).angle())
	angles.sort()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ring: Array = []                  # [inner, outer] at each angle
	for a: float in angles:
		var dir := Vector2.from_angle(a)
		var tx := ((rect.end.x if dir.x > 0.0 else rect.position.x) - c.x) / dir.x if absf(dir.x) > 1e-6 else INF
		var tz := ((rect.end.y if dir.y > 0.0 else rect.position.y) - c.y) / dir.y if absf(dir.y) > 1e-6 else INF
		# (A hole that reaches the rim, an outpost's yard on a village's top:
		# nothing is paved past the edge.)
		var edge := terrace_edge(q, a)
		var pi: Vector2 = c + dir * minf(minf(tx, tz), edge)
		var po: Vector2 = c + dir * edge
		ring.append([Vector3(pi.x, y, pi.y), Vector3(po.x, y, po.y)])
	for i in ring.size():
		var p: Array = ring[i]
		var p2: Array = ring[(i + 1) % ring.size()]
		if (p[0] as Vector3).distance_squared_to(p2[0]) < 1e-8 and (p[1] as Vector3).distance_squared_to(p2[1]) < 1e-8:
			continue                              # a corner's angle that was on the round too
		LookMeshKit.add_quad(st, p[0], p2[0], p2[1], p[1], Vector3.UP)
		var o: Vector3 = p[1]
		var o2: Vector3 = p2[1]
		var outw := Vector3(o.x + o2.x - 2.0 * c.x, 0.0, o.z + o2.z - 2.0 * c.y).normalized()
		LookMeshKit.add_quad(st, o, o2, Vector3(o2.x, y0, o2.z), Vector3(o.x, y0, o.z), outw)
	st.generate_normals()
	return st.commit()


## The paving as boxes for the ship's ground (what walks on it stands on the
## mesh itself; these are not drawn, so they lap): [[Transform3D in the rock's
## frame, size]]. Rows `row_m` deep across the top, clear of the town and its
## apron (`q.hole`), as far as fits inside the paving's edge, then a box a
## sector from inside what the rows cover out to that edge (the middle of the
## edge's reach across the sector: the rock's rim is ragged).
static func terrace_boxes(q: Dictionary) -> Array:
	var td: Dictionary = data().quarter.terrace
	var c: Vector2 = q.centre
	var hole: Rect2 = q.get("hole", q.rect)
	var n := int(td.solid_sectors)
	var thick := float(td.thick_m)
	var y := float(q.y) - thick * 0.5
	var g := maxf(float(td.get("row_m", 20.0)), 2.0)
	var reach := INF                              # the paving's nearest edge
	for i in n * 4:
		reach = minf(reach, terrace_edge(q, TAU * float(i) / float(n * 4)))
	reach -= 1.0
	var out: Array = []
	# A row from z0 to z1 (from the middle) holds x out to where its far side
	# meets `reach`; the rows beside the hole stop at it.
	var row := func(z0: float, z1: float, beside: bool) -> void:
		var far := maxf(absf(z0), absf(z1))
		if far >= reach or z1 - z0 < 0.01:
			return
		var x := sqrt(reach * reach - far * far)
		var runs: Array = [[-x, x]]
		if beside:
			runs = [[-x, hole.position.x - c.x], [hole.end.x - c.x, x]]
		for r in runs:
			if float(r[1]) - float(r[0]) < 0.5:
				continue
			out.append([Transform3D(Basis.IDENTITY, Vector3(c.x + (float(r[0]) + float(r[1])) * 0.5, y, c.y + (z0 + z1) * 0.5)),
				Vector3(float(r[1]) - float(r[0]), thick, z1 - z0)])
	var h0 := hole.position.y - c.y
	var h1 := hole.end.y - c.y
	row.call(h0, h1, true)
	var z := h1
	while z < reach:
		row.call(z, minf(z + g, reach - 0.01), false)
		z += g
	z = h0
	while z > -reach:
		row.call(maxf(z - g, -reach + 0.01), z, false)
		z -= g
	# What the rows cover for sure: every point this far from the middle.
	var covered := sqrt(maxf(reach * reach - 2.0 * g * reach, 1.0))
	var r0 := minf(float(q.rim), covered) - float(td.lap_m)
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var lo := INF
		var hi := 0.0
		for k in 5:
			var te := terrace_edge(q, lerpf(a0, a1, float(k) / 4.0))
			lo = minf(lo, te)
			hi = maxf(hi, te)
		var r1 := (lo + hi) * 0.5
		if r1 < r0 + 1.0:
			continue
		var am := (a0 + a1) * 0.5
		var mid: Vector2 = c + Vector2.from_angle(am) * (r0 + r1) * 0.5
		out.append([Transform3D(Basis(Vector3.UP, -am), Vector3(mid.x, y, mid.y)),
			Vector3(r1 - r0, thick, 2.0 * r1 * tan(PI / float(n)) + 0.2)])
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
		low_kit = null, low_y := -INF, ground := Callable()) -> Dictionary:
	var d := data()
	var bk: Dictionary = d.block
	var wk: Dictionary = d.walk
	use_frame(frame)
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
			# A foot-row block stands on the ground under it (`ground`: the land's
			# height in the rock's frame, as the shanty's): its base goes down to
			# its lowest corner's ground and its roof stays where it was.
			var base_y := y
			var hb := hgt
			if mine and k < 0 and ground.is_valid():
				var ux := Vector2.from_angle(ac)
				var lo := 0.0
				for cs in SEAT:
					lo = minf(lo, float(ground.call(p + ux * depth * float(cs[0]) + ux.orthogonal() * wz * float(cs[1]))))
				base_y = floorf(lo * 10.0) / 10.0
				hb = hgt - base_y
			var bx := Transform3D(Basis(Vector3.UP, -ac), Vector3(p.x, base_y, p.y))
			if mine:
				block(kit, mats, frame * bx, depth, wz, hb, st, n_id, plaza, far)
				boxes.append([bx * Transform3D(Basis.IDENTITY, Vector3(0, hb * 0.5, 0)), Vector3(depth, hb, wz)])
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
			"noir" if y < noir_below_y - 0.5 else style, k, far, only, keep, minf(gate_keep, float(d.rail.get("gate_half_m", 4.0))))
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
		kit.part(kit.box(length, 0.25, width), floor_mat(mats, "footbridge"), Vector3(0, -0.125, 0))
		return
	kit.solid_part(kit.box(length, 0.25, width), floor_mat(mats, "footbridge"), Vector3(0, -0.125, 0))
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
static func rail(kits: Array, mats: LookMaterials, t: Dictionary, frame: Transform3D, style: String, k: int, far := false, only := -1,
		keep = [], gate_half := 0.0) -> int:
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
	var pave: Material = floor_mat(mats, shelf_floor(style))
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
		# No rail (or lamp post) across a way through (issue #1111): a road or a
		# bridge that meets this edge, the gate side's lift and its bridge.
		if rail_open(keep, q0, q1, y, rh, gate_half):
			continue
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


## Does a way through cross the rail piece from `q0` to `q1` (the rock's frame)
## on a shelf at `y`? A road in `keep` (a circle with a height: way_keep's and
## the skyway's, a road's half width and 4 m) whose deck is at this shelf's
## level, within its own width and a metre; or, with `gate_half`, the strip
## that wide each side of the rock's +X line (a place's lift and its bridge).
static func rail_open(keep, q0: Vector2, q1: Vector2, y: float, rail_h: float, gate_half := 0.0) -> bool:
	if gate_half > 0.0 and maxf(q0.x, q1.x) > 0.0 and minf(q0.y, q1.y) < gate_half and maxf(q0.y, q1.y) > -gate_half:
		return true
	var mid := (q0 + q1) * 0.5
	var along := q1 - q0
	var len2 := maxf(along.length_squared(), 0.0001)
	for list: Array in keep_lists(keep, mid, along.length()):
		for kc in list:
			if (kc as Array).size() < 3:
				continue
			# (A road's circle is cut 2.5 m and a slab under its deck: way_keep.)
			var ky := float(kc[2])
			if ky > y + rail_h or ky < y - 6.0:
				continue
			var cp: Vector2 = kc[0]
			var near := q0 + along * clampf((cp - q0).dot(along) / len2, 0.0, 1.0)
			var reach := maxf(float(kc[1]) - 3.0, 1.0)
			if near.distance_squared_to(cp) < reach * reach:
				return true
	return false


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
	var slab := floor_mat(mats, "deck")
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
