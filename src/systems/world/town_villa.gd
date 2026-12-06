extends RefCounted
## The villa town: a town style with a "roof" (content/look/town_styles.json, the
## "villa" preset and its "roofs" block) dresses the town kit's houses and towers
## as the ranch's Lydian Casa (src/systems/world/ranch_house_looks.gd _casa, its
## colours in content/look/ranch_homes.json "casa"): walls in the casa's stone or
## in the style's stucco, a stucco plinth, quoins up every corner and a cornice,
## a gable roof of terracotta barrel tiles in two tones with a ridge and rafter
## ends under the eaves, round windows with an iron cross and a keystone, a stucco
## door frame and wooden door with iron lanterns, and a potted shrub by some doors.
## Same boxes as the plain looks: it only changes what is drawn on them.
##
## The rest of the town follows: a terracotta tile coping along the top of the
## town wall and over the gate (coping), the barracks hall and the watchtower keep
## their owner's paint (it changes hands) and get stucco quoins and the coping on
## their parapets, the watchtower a tiled bell roof on stucco posts over the
## sentry (garrison); the cantina is the casa's stone with stucco pilasters, dark
## beams, a terracotta tile floor, quoins, a coped parapet, round windows and a
## stucco portal with lanterns (cantina, and TownDecor.material_for's villa_mat).
## Out front, the speeder pad's deck is terracotta tiles (pad_deck) and the
## speeder seller's house a casa house, his garage's roof tiled (SpeederPost).
##
## Render rules: every part is a unit box or unit cylinder scaled into place (one
## MultiMesh a material for the whole town, not one a size), colours from the
## casa's look file, materials cached here, the rock and plaster shaders the
## planet already uses. Colliders: the roof as stacked slabs whose tops follow the
## tiles (TownBuildings.add_collider), the terrace's parapet and the upper storey.

const LOOKS := ["hut_block", "hut_stepped", "hut_long", "tower_block", "tower_wide"]
const GARRISON := ["hall", "watchtower"]  ## drawn plain (their paint is the owner's), then dressed
const TILE_R := 0.085                  ## a barrel tile's radius
const TILE_UP := 0.2                   ## its axis off the roof slab's middle plane
const SLAB_T := 0.14                   ## the roof slab under the tiles
const QUOIN_STEP := 0.44
const FLOOR_H := 3.2
const AXIS_X := Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1))   ## AXIS_X
const AXIS_Z := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))   ## AXIS_Z


## The roof's numbers for kit `kit`'s town style, or {} (not a villa town).
static func cfg(kit) -> Dictionary:
	var st: TownStyle = kit.mats.style if kit.mats != null else null
	if st == null or st.roof == "":
		return {}
	return TownStyle.data().get("roofs", {}).get(st.roof, {})


## The roof's numbers for box `b`: its own `villa` (a roof's name: one villa in a
## town of another style, the red port's fine houses), or the town style's.
static func cfg_for(kit, b: Dictionary) -> Dictionary:
	if b.has("villa"):
		return TownStyle.data().get("roofs", {}).get(str(b.villa), {})
	return cfg(kit)


## Draws box `b` (look `kind`, `lx` deep, `lz` wide, `h` high, in the kit's current
## frame) as a villa when the town's style (or the box's own `villa`) asks for one and the look is a house or
## tower of the town's own (not a garrison's, not a caller's own walls). False: the
## kit draws its plain look.
static func build(kit, b: Dictionary, kind: String, lx: float, lz: float, h: float) -> bool:
	if not LOOKS.has(kind) or str(b.get("style", "")) != "" or b.get("wall_mat") is Material:
		return false
	var c := cfg_for(kit, b)
	if c.is_empty():
		return false
	var v := V.new(kit, c, b)
	match kind:
		"hut_stepped":
			_stepped(v, lx, lz, h)
		"tower_block", "tower_wide":
			_tower(v, lx, lz, h)
		_:
			_house(v, lx, lz, h, kind == "hut_long")
	return true


## What every villa's drawing needs: the kit, the numbers, the casa's colours and
## this building's wall.
class V:
	const TINTS := [Color("#d8c2a0"), Color("#e2d0b0"), Color("#cdb08a")]   ## TownBuildings.TINTS
	static var mats := {}           ## cache key -> Material (shared by every villa town)

	var kit
	var c: Dictionary
	var cols: Dictionary
	var id := 0
	var wall: Material
	var stucco: Material
	var tile_dark: Material
	var tiles: Array = []
	var beam: Material
	var iron: Material
	var door: Material
	var lantern: Material
	var pot: Material
	var leaf: Material
	var ubox: Mesh
	var ucyl: Mesh                   ## six sides: the tiles, the ridge
	var uround: Mesh                 ## twenty: the round windows

	func _init(k, cf: Dictionary, b: Dictionary = {}) -> void:
		kit = k
		c = cf
		cols = RanchHouse.look_of(str(cf.get("look", "casa"))).get("colors", {})
		id = absi(hash(str(b.get("id", ""))))
		ubox = kit.box(1.0, 1.0, 1.0)
		ucyl = kit.cyl(1.0, 1.0, 1.0, 6)
		uround = kit.cyl(1.0, 1.0, 1.0, 20)
		stucco = _flat("stucco", 0.9)
		tile_dark = _flat("terracotta_dark", 0.88)
		tiles = [_flat("terracotta", 0.8), _flat("terracotta_light", 0.8)]
		beam = _flat("beam", 0.85)
		iron = _flat("iron", 0.75)
		door = _flat("door", 0.8)
		pot = _flat("pot", 0.85)
		leaf = _flat("foliage", 0.9)
		lantern = RanchHouse.glow(kit.mats, col("lantern"), 2.4)
		if float(id % 100) < float(cf.get("stone_share", 0.5)) * 100.0:
			wall = _stone()
		else:
			# The style's stucco: each house one of its palette's colours (TownStyle.wall).
			wall = kit.mats.plaster(0.0, -1000.0, LookMaterials.CLOTH_SAND, TINTS[(id / 7) % TINTS.size()])

	func col(name: String) -> Color:
		return Color(str(cols.get(name, "#808080")))

	## A flat colour of the casa's, as it is (the town's style would pull it toward
	## its own palette and wash the terracotta out).
	func _flat(name: String, rough: float) -> Material:
		var key := "flat/%s/%s" % [col(name).to_html(), rough]
		if not mats.has(key):
			var m := StandardMaterial3D.new()
			m.albedo_color = col(name)
			m.roughness = rough
			mats[key] = m
		return mats[key]

	## The casa's stone: the rock shader the casa wears (a new material, never a
	## new shader), its dark stone lifted toward its middle one: at a town's size
	## the casa's full contrast reads as blotches.
	func _stone() -> Material:
		var s: Array = cols.get("stone", ["#d6bf9c", "#b89a78", "#8a6e54"])
		var key := "stone/%s" % str(s)
		if not mats.has(key):
			var m := (kit.mats.rock(-1.0e7, 0.5) as ShaderMaterial).duplicate() as ShaderMaterial
			var soft := float(c.get("stone_soften", 0.5))
			m.set_shader_parameter("rock_b", Color(str(s[0])))
			m.set_shader_parameter("rock_a", Color(str(s[0])).lerp(Color(str(s[1])), 0.5))
			m.set_shader_parameter("rock_dark", Color(str(s[2])).lerp(Color(str(s[1])), soft))
			mats[key] = m
		return mats[key]

	## The casa's stucco on a big wall (the cantina): the plaster shader in its
	## stucco colour, as it is (the style would pick one of its own).
	func stucco_wall() -> Material:
		var key := "stucco_wall/%s" % col("stucco").to_html()
		if not mats.has(key):
			var m := (kit.mats.plaster(0.0, -1000.0, LookMaterials.CLOTH_SAND, col("stucco")) as ShaderMaterial).duplicate() as ShaderMaterial
			m.set_shader_parameter("plaster", col("stucco"))
			mats[key] = m
		return mats[key]

	## The casa's middle stone as a flat trim (pilasters, quoins and the portal on
	## a stucco wall).
	func stone_trim() -> Material:
		var s: Array = cols.get("stone", ["#d6bf9c", "#b89a78", "#8a6e54"])
		var key := "stone_trim/%s" % str(s[1])
		if not mats.has(key):
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(str(s[1]))
			m.roughness = 0.92
			mats[key] = m
		return mats[key]

	## A unit box scaled to `size`, in the building's frame (or in frame `fr`).
	func box(size: Vector3, mat: Material, pos: Vector3, basis := Basis.IDENTITY, fr := Transform3D.IDENTITY) -> void:
		kit._at(fr, ubox, mat, pos, basis * Basis.from_scale(size))

	## A unit cylinder scaled to radius `r` and length `length` along its own axis
	## (y; `basis` turns it).
	func cyl(r: float, length: float, mat: Material, pos: Vector3, basis := Basis.IDENTITY, fr := Transform3D.IDENTITY) -> void:
		kit._at(fr, ucyl, mat, pos, basis * Basis.from_scale(Vector3(r, length, r)))

	func solid_box(size: Vector3, mat: Material, pos: Vector3) -> void:
		var was: bool = kit.solid
		kit.solid = true
		box(size, mat, pos)
		kit.solid = was


# ------------------------------------------------------------------ the looks

## A one-roof house (hut_block, hut_long): the body, the roof over all of it, the
## door and a window on the front.
static func _house(v: V, lx: float, lz: float, h: float, long: bool, door_z := NAN) -> void:
	_body(v, lx, lz, h)
	_roof(v, Vector3(0, h, 0), lx, lz)
	var dz := clampf(-lz * (0.22 if long else 0.2), -lz * 0.5 + 1.0, 0.0) if is_nan(door_z) else door_z
	_door(v, lx * 0.5, dz, 1.0)
	var wy := minf(h * 0.58, h - 1.0)
	_window(v, _on_wall(lx * 0.5, wy, minf(lz * 0.28, lz * 0.5 - 0.9)))
	_side_windows(v, lx, lz, wy)
	_pot(v, lx * 0.5, dz, lz)
	v.kit._door_clutter(lx * 0.5, dz, lz)


## The stepped house: the body with a terrace on its roof behind a stucco
## parapet, an upper storey at the back under its own tiled roof.
static func _stepped(v: V, lx: float, lz: float, h: float) -> void:
	_body(v, lx, lz, h)
	v.kit.parapet(lx, lz, h, 0.5, v.stucco)
	var ux := lx * 0.48
	var uz := lz * 0.62
	var cx := -lx * 0.22
	var uh := 2.4
	v.solid_box(Vector3(ux, uh, uz), v.wall, Vector3(cx, h + uh * 0.5, 0))
	v.box(Vector3(ux + 0.3, 0.24, uz + 0.3), v.stucco, Vector3(cx, h + uh - 0.1, 0))
	_quoins(v, cx, ux, uz, h + 0.3, h + uh - 0.3)
	_roof(v, Vector3(cx, h + uh, 0), ux, uz)
	_window(v, _on_wall(cx + ux * 0.5, h + 1.3, 0))
	var dz := clampf(lz * 0.18, 0.0, lz * 0.5 - 1.0)
	_door(v, lx * 0.5, dz, 1.0)
	var wy := minf(h * 0.58, h - 1.0)
	_window(v, _on_wall(lx * 0.5, wy, -minf(lz * 0.26, lz * 0.5 - 0.9)))
	_side_windows(v, lx, lz, wy)
	_pot(v, lx * 0.5, dz, lz)
	v.kit._door_clutter(lx * 0.5, dz, lz)


## The tower: the body with a stucco string course at every floor, the tiled
## roof, a round window a floor on the front and one side.
static func _tower(v: V, lx: float, lz: float, h: float) -> void:
	_body(v, lx, lz, h)
	var y := FLOOR_H
	while y < h - 1.0:
		v.box(Vector3(lx + 0.24, 0.2, lz + 0.24), v.stucco, Vector3(0, y, 0))
		y += FLOOR_H
	_roof(v, Vector3(0, h, 0), lx, lz)
	var dz := clampf(-lz * 0.18, -lz * 0.5 + 1.0, 0.0)
	_door(v, lx * 0.5, dz, 1.15)
	_window(v, _on_wall(lx * 0.5, 1.8, minf(lz * 0.3, lz * 0.5 - 0.9)))
	var f := 1
	while f * FLOOR_H + 1.6 < h - 0.8:
		var wy := f * FLOOR_H + 1.6
		_window(v, _on_wall(lx * 0.5, wy, lz * (0.22 if f % 2 == 0 else -0.22)))
		_window(v, Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(lx * (0.18 if f % 2 == 1 else -0.18), wy, lz * 0.5)))
		f += 1
	_pot(v, lx * 0.5, dz, lz)


# ------------------------------------------------------------------ the parts

## The walls (straight, the box's own size), a stucco plinth, quoins up every
## corner and a stucco cornice under the eaves.
static func _body(v: V, lx: float, lz: float, h: float) -> void:
	v.box(Vector3(lx, h, lz), v.wall, Vector3(0, h * 0.5, 0))
	v.box(Vector3(lx + 0.16, 0.5, lz + 0.16), v.stucco, Vector3(0, 0.25, 0))
	_quoins(v, 0.0, lx, lz, 0.75, h - 0.35)
	v.box(Vector3(lx + 0.3, 0.24, lz + 0.3), v.stucco, Vector3(0, h - 0.1, 0))


## Stucco quoins up the four corners of a block `lx` by `lz` centred at x `cx`,
## from `y0` to `y1`: long and short blocks turn and turn about, as the casa's.
static func _quoins(v: V, cx: float, lx: float, lz: float, y0: float, y1: float, lean := 0.0, h := 1.0) -> void:
	var n := int((y1 - y0) / QUOIN_STEP) + 1
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for i in n:
				var y := y0 + i * QUOIN_STEP
				var k := 1.0 - lean * y / h          # a battered wall's corner at this height
				var xc := cx + sx * lx * 0.5 * k
				var zc := sz * lz * 0.5 * k
				var ax := 0.7 if i % 2 == 0 else 0.42
				var az := 0.42 if i % 2 == 0 else 0.7
				var x0 := xc - sx * ax
				var x1 := xc + sx * 0.05
				var z0 := zc - sz * az
				var z1 := zc + sz * 0.05
				v.box(Vector3(absf(x1 - x0), 0.38, absf(z1 - z0)), v.stucco, Vector3((x0 + x1) * 0.5, y, (z0 + z1) * 0.5))


## A gable roof of terracotta barrel tiles over a block `rx` by `rz` whose wall
## tops' middle is `at`: its ridge along the longer side, the slopes `rise` per
## metre of half-width, the gables filled in the wall's material, the tiles in two
## tones down each slope with a ridge of them, rafter ends under the eaves; and
## its colliders, stacked slabs whose tops keep within half a slab of the tiles.
static func _roof(v: V, at: Vector3, rx: float, rz: float) -> void:
	var along_z := rz > rx
	var length := rz if along_z else rx
	var hz := (rx if along_z else rz) * 0.5
	var fr := Transform3D(Basis(Vector3.UP, PI * 0.5) if along_z else Basis.IDENTITY, at)
	var oh := float(v.c.get("overhang", 0.45))
	var rise := hz * float(v.c.get("rise", 0.42))
	var a := atan2(rise, hz)
	var wid := (hz + oh) / cos(a)
	var x0 := -length * 0.5 - oh * 0.6
	var x1 := length * 0.5 + oh * 0.6
	var span := x1 - x0
	# The gables: a diamond in each end wall, its lower half inside the wall.
	for e: float in [-1.0, 1.0]:
		v.kit._at(fr, v.kit.cyl(1.0, 1.0, 1.0, 4), v.wall, Vector3(e * (length * 0.5 - 0.16), 0, 0),
			Basis(Vector3(0, rise, 0), Vector3(0.28, 0, 0), Vector3(0, 0, -hz + 0.02)))
	# The slabs, the ridge, the tiles, the rafter ends.
	for s: float in [-1.0, 1.0]:
		var d := Vector3(0, -sin(a), s * cos(a))
		var n := Vector3(0, cos(a), s * sin(a))
		var tilt := Basis(Vector3.RIGHT, s * a)
		v.box(Vector3(span, SLAB_T, wid), v.tile_dark, Vector3(0, rise, 0) + d * (wid * 0.5) + n * (SLAB_T * 0.5), tilt, fr)
		var cols := int(span / float(v.c.get("tile_pitch", 0.3)))
		var tb := tilt * AXIS_Z
		for i in cols:
			var x := x0 + (float(i) + 0.5) * span / cols
			v.cyl(TILE_R, wid, v.tiles[(i + (0 if s > 0 else 1)) % 2], Vector3(x, rise, 0) + d * (wid * 0.5) + n * TILE_UP, tb, fr)
		var every := float(v.c.get("rafter_every", 1.1))
		var x := -length * 0.5 + 0.3
		while x < length * 0.5 - 0.2:
			v.box(Vector3(0.14, 0.16, oh + 0.1), v.beam, Vector3(x, -0.22, s * (hz + oh * 0.5 + 0.05)), Basis.IDENTITY, fr)
			x += every
	v.box(Vector3(span + 0.04, 0.14, 0.36), v.tile_dark, Vector3(0, rise + SLAB_T * 0.9, 0), Basis.IDENTITY, fr)
	v.cyl(0.15, span + 0.1, v.tiles[0], Vector3(0, rise + 0.22, 0), AXIS_X, fr)
	# Colliders: slab k's top is the tiles' top at its inner edge's middle height.
	var top_off := (TILE_UP + TILE_R) / cos(a)
	var k_n := maxi(2, ceili(rise / 0.4))
	var dy := rise / k_n
	var world: Transform3D = v.kit._xf * fr
	for k in k_n:
		var y0 := 0.0 if k == 0 else top_off + k * dy
		var y1 := top_off + (k + 1) * dy
		var w := 2.0 * hz * (1.0 - (k + 0.5) / k_n)
		v.kit.add_collider(world * Transform3D(Basis.IDENTITY, Vector3(0, (y0 + y1) * 0.5, 0)), Vector3(length, y1 - y0, w))


## The door: the kit's door in a stucco frame with a wooden panel, an iron
## lantern either side.
static func _door(v: V, wall_x: float, dz: float, s: float) -> void:
	var trim: Material = v.kit.trim
	var panel: Material = v.kit.panel
	v.kit.trim = v.stucco
	v.kit.panel = v.door
	v.kit.door(_on_wall(wall_x - 0.02, 0, dz), s)
	v.kit.trim = trim
	v.kit.panel = panel
	for e: float in [-1.0, 1.0]:
		var lz := dz + e * (0.75 * s + 0.45)
		v.box(Vector3(0.3, 0.05, 0.05), v.iron, Vector3(wall_x + 0.15, 2.45 * s, lz))
		v.box(Vector3(0.16, 0.26, 0.16), v.lantern, Vector3(wall_x + 0.3, 2.25 * s, lz))
		v.box(Vector3(0.22, 0.06, 0.22), v.iron, Vector3(wall_x + 0.3, 2.41 * s, lz))


## A round window on a wall frame `at` (+x out of the wall): a stucco ring, the
## lit glass, an iron cross and a keystone.
static func _window(v: V, at: Transform3D) -> void:
	var ax := AXIS_X
	v.kit._at(at, v.uround, v.stucco, Vector3(0.06, 0, 0), ax * Basis.from_scale(Vector3(0.52, 0.14, 0.52)))
	v.kit._at(at, v.uround, v.kit.window_glow, Vector3(0.11, 0, 0), ax * Basis.from_scale(Vector3(0.4, 0.06, 0.4)))
	v.box(Vector3(0.03, 0.8, 0.04), v.iron, Vector3(0.15, 0, 0), Basis.IDENTITY, at)
	v.box(Vector3(0.03, 0.04, 0.8), v.iron, Vector3(0.15, 0, 0), Basis.IDENTITY, at)
	v.box(Vector3(0.18, 0.22, 0.2), v.stucco, Vector3(0.08, 0.58, 0), Basis.IDENTITY, at)


## A round window on each long side wall, at height `wy`.
static func _side_windows(v: V, lx: float, lz: float, wy: float) -> void:
	if lx < 4.5:
		return
	for s: float in [-1.0, 1.0]:
		var x := lx * 0.18 * s
		_window(v, Transform3D(Basis(Vector3.UP, -s * PI * 0.5), Vector3(x, wy, s * lz * 0.5)))


## A terracotta pot with a shrub beside the door, at about half the houses.
static func _pot(v: V, wall_x: float, dz: float, lz: float) -> void:
	if v.id % 2 == 0:
		return
	var side := 1.0 if dz <= 0.0 else -1.0
	var z := clampf(dz + side * 1.6, -lz * 0.5 + 0.5, lz * 0.5 - 0.5)
	var p := Vector3(wall_x + 0.45, 0, z)
	v.kit.part(v.kit.cyl(0.3, 0.22, 0.6, 10), v.pot, p + Vector3(0, 0.3, 0))
	v.kit.part(v.kit.ball(0.36, 0.6, false, 8), v.leaf, p + Vector3(0, 0.82, 0))


## A frame on a flat wall at (x, y, z) facing +x (TownBuildings.on_wall).
static func _on_wall(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


# ------------------------------------------------------------------ the rest of the town

## True when the kit's town is a villa town.
static func is_villa(kit) -> bool:
	return not cfg(kit).is_empty()


## The roof's numbers the cantina is dressed by: the town style's, or in a town of
## another style its palace's (the town data's `palace.style`: the red port's
## cantina stands beside the palace and wears the same casa). {} for neither.
static func cantina_cfg(kit) -> Dictionary:
	var c := cfg(kit)
	if not c.is_empty() or kit.town == null or not (kit.town.data is Dictionary):
		return c
	var name := str((kit.town.data.get("palace", {}) as Dictionary).get("style", ""))
	return TownStyle.data().get("roofs", {}).get(name, {}) if name != "" else {}


## A villa town's material for a town box's kind, or null (TownDecor.material_for):
## the cantina's walls and lintel in the casa's stucco, its roof in stucco, the bar
## counter in the casa's wood; the deck out front of the gate in the town's paving.
static func villa_mat(kit, b: Dictionary) -> Material:
	var cc := cantina_cfg(kit)
	if cc.is_empty():
		return null
	if str(b.get("id", "")) == "gate_apron":
		return kit.mats.paving(2.4) if is_villa(kit) else null     # the deck out front: the town's own paving
	if str(b.get("zone", "")) != "cantina":
		return null
	var v := V.new(kit, cc)
	match str(b.kind):
		"wall", "overhead":
			return v.stucco_wall()
		"roof":
			return v.stucco
		"counter":
			return v._flat("wood", 0.8)
	return null


## A terracotta tile coping along the top of town box `b` (a town wall, the gate's
## lintel), along its longer side, with a stucco band under it, and its collider.
static func coping(kit, b: Dictionary) -> void:
	var v := V.new(kit, cfg(kit), b)
	var mn := Vector3(float(b.min[0]), float(b.min[1]), float(b.min[2]))
	var mx := Vector3(float(b.max[0]), float(b.max[1]), float(b.max[2]))
	var along_z := (mx.z - mn.z) > (mx.x - mn.x)
	var length := (mx.z - mn.z) if along_z else (mx.x - mn.x)
	var thick := (mx.x - mn.x) if along_z else (mx.z - mn.z)
	var was: Transform3D = kit._xf
	kit._xf = Transform3D(Basis(Vector3.UP, PI * 0.5) if along_z else Basis.IDENTITY,
		Vector3((mn.x + mx.x) * 0.5, mx.y, (mn.z + mx.z) * 0.5))
	_coping(v, Transform3D.IDENTITY, length, thick, true)
	kit._xf = was


## A coping `length` long on a wall `thick` thick, along x in frame `fr` (y 0 the
## wall's top): on a thick wall a little gable of barrel tiles across it with a
## ridge, the gaps at its ends filled in stucco; on a parapet a round cap of tiles
## along it. A stucco band just under the top. `solid`: its collider too.
static func _coping(v: V, fr: Transform3D, length: float, thick: float, solid: bool) -> void:
	v.box(Vector3(length + 0.02, 0.24, thick + 0.2), v.stucco, Vector3(0, -0.14, 0), Basis.IDENTITY, fr)
	var top := 0.0
	if thick >= 0.6:
		var hz := thick * 0.5
		var oh := 0.16
		var a := 0.38
		var rise := hz * tan(a)
		var wid := (hz + oh) / cos(a)
		for s: float in [-1.0, 1.0]:
			var d := Vector3(0, -sin(a), s * cos(a))
			var n := Vector3(0, cos(a), s * sin(a))
			var tilt := Basis(Vector3.RIGHT, s * a)
			v.box(Vector3(length, 0.08, wid), v.tile_dark, Vector3(0, rise, 0) + d * (wid * 0.5) + n * 0.04, tilt, fr)
			var cols := int(length / float(v.c.get("tile_pitch", 0.3)))
			for i in cols:
				var x := -length * 0.5 + (float(i) + 0.5) * length / cols
				v.cyl(0.07, wid, v.tiles[(i + (0 if s > 0 else 1)) % 2], Vector3(x, rise, 0) + d * (wid * 0.5) + n * 0.11,
					tilt * AXIS_Z, fr)
		v.cyl(0.12, length + 0.04, v.tiles[0], Vector3(0, rise + 0.1, 0), AXIS_X, fr)
		for e: float in [-1.0, 1.0]:
			v.kit._at(fr, v.kit.cyl(1.0, 1.0, 1.0, 4), v.stucco, Vector3(e * (length * 0.5 - 0.05), 0, 0),
				Basis(Vector3(0, rise, 0), Vector3(0.08, 0, 0), Vector3(0, 0, -hz)))
		top = rise + 0.22
	else:
		v.box(Vector3(length, 0.06, thick + 0.16), v.tile_dark, Vector3(0, 0.03, 0), Basis.IDENTITY, fr)
		var r := thick * 0.5 + 0.06
		v.cyl(r, length, v.tiles[0], Vector3(0, 0.06, 0), AXIS_X, fr)
		var n := int(length / 0.6)
		for i in n:
			var x := -length * 0.5 + (float(i) + 0.5) * length / n
			v.cyl(r + 0.015, 0.07, v.tiles[1], Vector3(x, 0.06, 0), AXIS_X, fr)
		top = 0.06 + r
	if solid:
		v.kit.add_collider(v.kit._xf * fr * Transform3D(Basis.IDENTITY, Vector3(0, top * 0.5, 0)), Vector3(length, top, thick))


## The coping round a parapet of TownBuildings.parapet(w, d, y, h): its four sides.
static func _parapet_coping(v: V, cx: float, w: float, d: float, y: float, t := 0.22) -> void:
	for s: float in [-1.0, 1.0]:
		_coping(v, Transform3D(Basis.IDENTITY, Vector3(cx, y, s * (d * 0.5 - t * 0.5))), w, t, true)
		_coping(v, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(cx + s * (w * 0.5 - t * 0.5), y, 0)), d - 2.0 * t, t, true)


## The barracks hall and the watchtower in a villa town, after their plain looks
## (their walls keep the owner's paint): stucco quoins, the coping on the parapet;
## the watchtower a tiled bell roof on four stucco posts over the sentry.
static func garrison(kit, b: Dictionary, kind: String, lx: float, lz: float, h: float) -> void:
	if not GARRISON.has(kind) or not is_villa(kit):
		return
	var v := V.new(kit, cfg(kit), b)
	v.wall = v.stucco
	match kind:
		"hall":
			if BarracksHall.is_hall(b):              # straight walls (a plain hall leans)
				_quoins(v, 0.0, lx, lz, 0.75, h - 0.35)
			_parapet_coping(v, 0.0, lx * 0.98 + 0.3, lz * 0.98 + 0.3, h + 0.7)
		"watchtower":
			_quoins(v, 0.0, lx, lz, 0.75, h - 0.7, 0.04, h)
			var w := lx + 0.7
			var d := lz + 0.7
			_parapet_coping(v, 0.0, w, d, h + 0.9)
			var post_h := 3.3
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					v.solid_box(Vector3(0.34, post_h, 0.34), v.stucco, Vector3(sx * (w * 0.5 - 0.17), h + post_h * 0.5, sz * (d * 0.5 - 0.17)))
			for s: float in [-1.0, 1.0]:
				v.box(Vector3(w, 0.3, 0.3), v.stucco, Vector3(0, h + post_h - 0.15, s * (d * 0.5 - 0.15)))
				v.box(Vector3(0.3, 0.3, d), v.stucco, Vector3(s * (w * 0.5 - 0.15), h + post_h - 0.15, 0))
			_roof(v, Vector3(0, h + post_h, 0), w, d)


## The square cantina in a villa town, after TownDecor's own dressing: a terracotta
## tile floor, round windows down its long walls outside, stucco quoins at its
## corners, the coping round its roof's parapet and lanterns by its portal. Its
## walls are the casa's stone (villa_mat); the pilasters, beams and portal are
## drawn in stucco and dark wood by TownDecor with the kit's trim swapped.
static func cantina(kit, x0: float, x1: float, z0: float, z1: float, ox0: float, ox1: float, oz0: float, oz1: float,
		top: float, door_z0: float, door_z1: float, gy: float, beams: Array = []) -> void:
	var v := V.new(kit, cantina_cfg(kit))
	v.stucco = v.stone_trim()                     # stone trims on the stucco walls
	var was: Transform3D = kit._xf
	kit._xf = Transform3D.IDENTITY
	# The floor: terracotta tiles (the paving's finish in the casa's patio colour).
	v.box(Vector3(x1 - x0, 0.02, z1 - z0), floor_mat(kit, v), Vector3((x0 + x1) * 0.5, 0.01, (z0 + z1) * 0.5))
	# Inside: an iron lantern on a chain under every beam, two to a beam.
	for bx: float in beams:
		for f: float in [0.33, 0.67]:
			var lz := z0 + (z1 - z0) * f
			v.box(Vector3(0.03, 1.1, 0.03), v.iron, Vector3(bx, top - 1.35, lz))
			v.box(Vector3(0.34, 0.06, 0.34), v.iron, Vector3(bx, top - 1.93, lz))
			v.box(Vector3(0.26, 0.36, 0.26), v.lantern, Vector3(bx, top - 2.14, lz))
			v.box(Vector3(0.3, 0.05, 0.3), v.iron, Vector3(bx, top - 2.34, lz))
	# Outside: quoins at the corners, round windows down the walls, the coping.
	var cx := (ox0 + ox1) * 0.5
	var cz := (oz0 + oz1) * 0.5
	kit._xf = Transform3D(Basis.IDENTITY, Vector3(cx, 0, cz))
	_quoins(v, 0.0, ox1 - ox0, oz1 - oz0, 0.75, top - 0.35)
	var lx := ox1 - ox0
	var lz := oz1 - oz0
	var n := maxi(2, int(lx / 5.0))
	for i in n:
		var x := -lx * 0.5 + (float(i) + 0.5) * lx / n
		for s: float in [-1.0, 1.0]:
			_window(v, Transform3D(Basis(Vector3.UP, -s * PI * 0.5), Vector3(x, minf(top - 1.2, 3.4), s * lz * 0.5)))
	var gcz := (door_z0 + door_z1) * 0.5 - cz
	var ghalf := (door_z1 - door_z0) * 0.5
	var m := maxi(2, int(lz / 4.0))
	for i in m:
		var z := -lz * 0.5 + (float(i) + 0.5) * lz / m
		if absf(z - gcz) > ghalf + 1.8:            # clear of the portal and its lanterns
			_window(v, _on_wall(lx * 0.5, minf(top - 1.2, 3.4), z))
	_parapet_coping(v, 0.0, lx, lz, top + 0.3 + 0.7, 0.3)
	# Lanterns either side of the portal.
	var gc := (door_z0 + door_z1) * 0.5 - cz
	var half := (door_z1 - door_z0) * 0.5
	for e: float in [-1.0, 1.0]:
		var lzp := gc + e * (half + 1.25)
		v.box(Vector3(0.3, 0.05, 0.05), v.iron, Vector3(lx * 0.5 + 0.15, gy - 0.4, lzp))
		v.box(Vector3(0.2, 0.32, 0.2), v.lantern, Vector3(lx * 0.5 + 0.32, gy - 0.62, lzp))
		v.box(Vector3(0.26, 0.06, 0.26), v.iron, Vector3(lx * 0.5 + 0.32, gy - 0.43, lzp))
	kit._xf = was


## The cantina floor's terracotta tiles: the paving shader in the casa's patio colour.
static func floor_mat(kit, v: V) -> Material:
	var key := "floor/%s" % v.col("patio").to_html()
	if not V.mats.has(key):
		var m := (kit.mats.paving(0.6) as ShaderMaterial).duplicate() as ShaderMaterial
		m.set_shader_parameter("plaster", v.col("patio"))
		m.set_shader_parameter("dirt_height", 0.0)
		V.mats[key] = m
	return V.mats[key]


## The cantina's stone trim (the pilasters and portal) and dark beams, for TownDecor.
static func trim_of(kit) -> Material:
	return V.new(kit, cantina_cfg(kit)).stone_trim()


static func beam_of(kit) -> Material:
	return V.new(kit, cantina_cfg(kit)).beam



## The speeder pad's deck in a villa town: terracotta tiles over the pontoon's
## top (the plate box `b`, look only: the pontoon is the sea ball's ground) with
## a stucco kerb round its edge.
static func pad_deck(kit, b: Dictionary) -> void:
	var v := V.new(kit, cfg(kit), b)
	var mn := Vector3(float(b.min[0]), 0.0, float(b.min[2]))
	var mx := Vector3(float(b.max[0]), float(b.max[1]), float(b.max[2]))
	var c := (mn + mx) * 0.5
	var size := mx - mn
	var was: Transform3D = kit._xf
	kit._xf = Transform3D(Basis.IDENTITY, Vector3(c.x, mx.y, c.z))
	v.box(Vector3(size.x, 0.03, size.z), floor_mat(kit, v), Vector3(0, 0.015, 0))
	for s: float in [-1.0, 1.0]:
		v.box(Vector3(size.x, 0.06, 0.5), v.stucco, Vector3(0, 0.03, s * (size.z * 0.5 - 0.25)))
		v.box(Vector3(0.5, 0.06, size.z - 1.0), v.stucco, Vector3(s * (size.x * 0.5 - 0.25), 0.03, 0))
	kit._xf = was


## The speeder seller's house in a villa town (SpeederPost): a casa house `lx` by
## `lz` by `h` in frame `at` (its door side +x, the door at `door_z`).
static func post_house(kit, at: Transform3D, lx: float, lz: float, h: float, door_z: float, id: String) -> void:
	var v := V.new(kit, cfg(kit), { "id": id })
	var was: Transform3D = kit._xf
	kit._xf = at
	_house(v, lx, lz, h, false, door_z)
	kit._xf = was


## The materials the speeder seller's garage wears in a villa town: its walls
## (the casa's stone or the style's stucco) and its roof slab (dark terracotta).
static func post_mats(kit, id: String) -> Dictionary:
	var v := V.new(kit, cfg(kit), { "id": id })
	return { "wall": v.wall, "roof": v.tile_dark }


## Barrel tiles over a flat roof (the garage's) `size` big whose top's middle is
## `at` in frame `fr`: rows of tiles along x, two tones, look only.
static func roof_tiles(kit, fr: Transform3D, at: Vector3, size: Vector3) -> void:
	var v := V.new(kit, cfg(kit))
	var was: Transform3D = kit._xf
	kit._xf = fr
	var n := int(size.z / float(v.c.get("tile_pitch", 0.3)))
	for i in n:
		var z := -size.z * 0.5 + (float(i) + 0.5) * size.z / n
		v.cyl(TILE_R, size.x + 0.2, v.tiles[i % 2], at + Vector3(0, 0.02, z), AXIS_X)
	kit._xf = was
