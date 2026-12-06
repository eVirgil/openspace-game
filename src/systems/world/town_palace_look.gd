extends RefCounted
## The palace as the eye sees it (the town data's "palace" block, its boxes laid
## out by src/systems/planets/town_palace.gd): the ranch's Lydian Casa grown to a
## palace, in the villa town's own parts and colours (TownVilla.V: the casa's
## stone, stucco, terracotta, dark wood and iron from content/look/ranch_homes.json).
##
##   the hall      the casa's stone with stucco quoins, a gable roof of barrel
##                 tiles over open tie beams, round windows high in its walls,
##                 the holo map of the city on a stone dais (CityHolo);
##   the wings     stucco, their roofs tiled terraces behind a coped parapet with
##                 a pergola and potted shrubs;
##   the loggia    stone piers with stucco bases and capitals, an arch a bay, a
##                 lantern hanging in each, the front balcony over it;
##   inside        terracotta tile floors, an arch in every doorway, stairs in
##                 stone with tiled treads, wooden balustrades round the gallery
##                 and the inside balcony, beams under every floor, tables.
##
## Every town box of the palace is drawn here as its own size (its greybox is
## hidden by TownDecor, its collision stays), so what you see is what you bump
## into; the rest is look only except the pergolas' posts and the planters.
##
## Render rules: unit boxes and cylinders scaled into place in the town kit's
## batches (one MultiMesh a material for the whole town), an arch panel a size,
## no new shader. The lights have no shadows and fade out with distance; the holo
## is made when you come near and hidden when you leave.

const TownVilla := preload("res://src/systems/world/town_villa.gd")
const CityHolo := preload("res://src/systems/world/city_holo.gd")
const PRE := "palace_"
const HALL_IDS := ["back_hall", "hall_", "front_hall", "door_lintel", "balcony_door_lintel"]

static var _panels := {}          ## "w/drop/depth" -> ArrayMesh (an arch panel)
static var _glows := {}


static func wanted(town) -> bool:
	return town != null and town.data is Dictionary and not (town.data.get("palace", {}) as Dictionary).is_empty()


## Draws the palace into `kit` and hangs its lights and its holo on `decor`.
static func dress(decor: Node3D, town, kit) -> void:
	var pk: Dictionary = town.data.get("palace", {})
	var cfg: Dictionary = TownStyle.data().get("roofs", {}).get(str(pk.get("style", "casa")), {})
	if pk.is_empty() or cfg.is_empty():
		return
	var v := TownVilla.V.new(kit, cfg, { "id": "palace" })
	var g := _numbers(pk)
	var stone: Material = v._stone()
	var stucco: Material = v.stucco_wall()
	var trim: Material = v.stone_trim()
	var tile: Material = TownVilla.floor_mat(kit, v)
	v.wall = stone
	var was: Transform3D = kit._xf
	var was_solid: bool = kit.solid
	kit.solid = false
	kit._xf = Transform3D(Basis.IDENTITY, Vector3(float(g.x0), 0, 0))
	var floors: Array = []
	for b in town.boxes():
		if str(b.get("zone", "")) != "palace":
			continue
		var id := str(b.id).trim_prefix(PRE)
		var mn := Vector3(float(b.min[0]) - float(g.x0), float(b.min[1]), float(b.min[2]))
		var mx := Vector3(float(b.max[0]) - float(g.x0), float(b.max[1]), float(b.max[2]))
		var c := (mn + mx) * 0.5
		var size := mx - mn
		var kind := str(b.kind)
		if kind == "ramp":
			_stairs(v, mn, mx, trim, tile)
		elif kind == "floor":
			v.box(size, v.stucco, c)
			v.box(Vector3(size.x, 0.02, size.z), tile, Vector3(c.x, mx.y + 0.01, c.z))
			floors.append([mn, mx, id])
		elif id.ends_with("_rail"):
			_balustrade(v, mn, mx)
		elif id.begins_with("column_"):
			v.box(size, trim, c)
			v.box(Vector3(size.x + 0.2, 0.3, size.z + 0.2), v.stucco, Vector3(c.x, 0.15, c.z))
			v.box(Vector3(size.x + 0.16, 0.26, size.z + 0.16), v.stucco, Vector3(c.x, mx.y - 0.43, c.z))
		elif id == "holo":
			_dais(v, c, size, trim)
		elif id.begins_with("table_"):
			_table(v, mn, mx, str(b.get("table", "")), kit)
		elif id.begins_with("stair_") and id.contains("_wall_"):
			v.box(size, stucco, c)
			v.box(Vector3(size.x + 0.02, 0.1, size.z + 0.1), trim, Vector3(c.x, mx.y + 0.05, c.z))
		else:
			v.box(size, stone if _is_hall(id) else stucco, c)
	_ground(v, g, tile, trim)
	_arches(v, g, stone, stucco)
	_hall(v, g, trim)
	_outside(v, g, trim)
	_beams(v, g, floors)
	_terraces(v, g)
	_lanterns(v, g)
	kit._xf = was
	kit.solid = was_solid
	_lights(decor, g)
	var holo := Tick.new()
	holo.name = "PalaceHolo"
	holo.at = Vector3(float(g.x0) + float(g.hx), float(g.hy), 0.0)
	holo.spec = pk.get("holo", {})
	holo.town = town
	decor.add_child(holo)


## The plan's numbers, as TownPalace reads them.
static func _numbers(pk: Dictionary) -> Dictionary:
	var holo: Dictionary = pk.get("holo", {})
	var d := float(pk.get("depth", 40.0))
	var lg := float(pk.get("loggia", 6.0))
	return {
		"x0": float(pk.get("x0", 0.0)), "d": d, "w": float(pk.get("width", 60.0)), "hw": float(pk.get("width", 60.0)) * 0.5,
		"t": float(pk.get("wall", 0.6)), "h1": float(pk.get("storey", 4.5)), "slab": float(pk.get("slab", 0.3)),
		"h2": float(pk.get("hall_height", 9.5)), "par": float(pk.get("parapet", 1.0)), "hh": float(pk.get("hall_half", 10.0)),
		"xf": d - lg, "col": float(pk.get("column", 0.8)), "col_h": float(pk.get("column_height", 3.6)), "bay": float(pk.get("bay", 6.0)),
		"gd": float(pk.get("door_half", 2.5)), "gd_h": float(pk.get("great_door_height", 3.6)), "bd": float(pk.get("balcony_door_half", 1.5)),
		"door_h": float(pk.get("door_height", 3.2)), "arches": pk.get("arches", []), "arch_h": float(pk.get("arch_height", 3.4)),
		"up": pk.get("upper_door", [2.0, 5.0]), "up_h": float(pk.get("upper_door_height", 2.7)), "wd": pk.get("wing_door", [18.0, 21.0]),
		"cross": float(pk.get("cross_wall", 17.0)), "sd": pk.get("side_door", []), "gal": float(pk.get("gallery", 6.0)),
		"inb": float(pk.get("inner_balcony", 3.0)), "hx": float(holo.get("at", 22.0)), "hr": float(holo.get("r", 3.0)),
		"hy": float(holo.get("h", 0.5)), "rug_x": float((pk.get("rug", [8.0, 22.0]) as Array)[0]), "rug_z": float((pk.get("rug", [8.0, 22.0]) as Array)[1]),
	}


static func _is_hall(id: String) -> bool:
	for p in HALL_IDS:
		if id.begins_with(p):
			return true
	return false


## A material that glows `c` (the holo's emitter, a candle).
static func _glow(kit, c: Color, energy: float) -> Material:
	var key := "%s/%s" % [c.to_html(), energy]
	if not _glows.has(key):
		var m: StandardMaterial3D = kit.mats.glow(c)
		m.emission_energy_multiplier = energy
		_glows[key] = m
	return _glows[key]


# ------------------------------------------------------------------ the parts

## The tiles on the ground, wall to wall, and a ring of stone round the holo.
static func _ground(v, g: Dictionary, tile: Material, trim: Material) -> void:
	var d := float(g.d)
	var w := float(g.w)
	v.box(Vector3(d - 0.04, 0.02, w - 0.04), tile, Vector3(d * 0.5, 0.01, 0))
	var r := float(g.hr) + 1.5
	v.kit._at(Transform3D.IDENTITY, v.uround, trim, Vector3(float(g.hx), 0.02, 0), Basis.from_scale(Vector3(r, 0.04, r)))
	# A step along the loggia's front edge, out to the forecourt.
	v.box(Vector3(0.5, 0.06, w - 0.04), trim, Vector3(d + 0.25, 0.03, 0))


## A flight of stairs in the ramp box `mn`..`mx` (it rises toward -x): stone
## steps to the floor, a terracotta tread on each.
static func _stairs(v, mn: Vector3, mx: Vector3, trim: Material, tile: Material) -> void:
	var run := mx.x - mn.x
	var rise := mx.y - mn.y
	var n := maxi(4, roundi(rise / 0.25))
	var tread := run / n
	var zc := (mn.z + mx.z) * 0.5
	var zw := mx.z - mn.z
	for i in n:
		var top := mn.y + rise * (float(i) + 0.5) / n
		var xc := mx.x - (float(i) + 0.5) * tread
		v.box(Vector3(tread, top - mn.y, zw), trim, Vector3(xc, mn.y + (top - mn.y) * 0.5, zc))
		v.box(Vector3(tread - 0.03, 0.03, zw - 0.06), tile, Vector3(xc - 0.015, top + 0.015, zc))


## A wooden balustrade in the rail box `mn`..`mx`: a hand rail, a foot rail and
## turned balusters between them.
static func _balustrade(v, mn: Vector3, mx: Vector3) -> void:
	var along_z := (mx.z - mn.z) > (mx.x - mn.x)
	var length := (mx.z - mn.z) if along_z else (mx.x - mn.x)
	var c := (mn + mx) * 0.5
	var h := mx.y - mn.y
	var rail := Vector3(0.14, 0.1, length) if along_z else Vector3(length, 0.1, 0.14)
	v.box(rail, v.beam, Vector3(c.x, mx.y - 0.05, c.z))
	v.box(Vector3(rail.x * 0.7, 0.08, rail.z) if along_z else Vector3(rail.x, 0.08, rail.z * 0.7), v.beam, Vector3(c.x, mn.y + 0.12, c.z))
	var n := maxi(2, int(length / 0.28))
	for i in n:
		var o := -length * 0.5 + (float(i) + 0.5) * length / n
		var p := Vector3(c.x, mn.y + h * 0.5 + 0.02, c.z + o) if along_z else Vector3(c.x + o, mn.y + h * 0.5 + 0.02, c.z)
		v.cyl(0.035, h - 0.24, v.door, p)
	# A newel post at each end.
	for e: float in [-1.0, 1.0]:
		var p := Vector3(c.x, mn.y + h * 0.5 + 0.06, c.z + e * (length * 0.5 - 0.09)) if along_z \
			else Vector3(c.x + e * (length * 0.5 - 0.09), mn.y + h * 0.5 + 0.06, c.z)
		v.box(Vector3(0.18, h + 0.12, 0.18), v.beam, p)


## The holo map's dais: a stone drum with a dark iron ring and the emitter's
## glass in its top.
static func _dais(v, c: Vector3, size: Vector3, trim: Material) -> void:
	var r := size.x * 0.5
	v.kit._at(Transform3D.IDENTITY, v.uround, trim, c, Basis.from_scale(Vector3(r, size.y, r)))
	v.kit._at(Transform3D.IDENTITY, v.uround, v.iron, Vector3(c.x, c.y + size.y * 0.5 + 0.02, c.z), Basis.from_scale(Vector3(r - 0.18, 0.04, r - 0.18)))
	v.kit._at(Transform3D.IDENTITY, v.uround, _glow(v.kit, Color("#0d4556"), 0.45), Vector3(c.x, c.y + size.y * 0.5 + 0.05, c.z),
		Basis.from_scale(Vector3(r - 0.4, 0.02, r - 0.4)))


## A table in the cover box `mn`..`mx`: `what` is what stands on it.
static func _table(v, mn: Vector3, mx: Vector3, what: String, kit) -> void:
	var c := (mn + mx) * 0.5
	var size := mx - mn
	var top := mx.y
	if what == "round":
		var r := size.x * 0.5
		v.kit._at(Transform3D.IDENTITY, v.uround, v.door, Vector3(c.x, top - 0.04, c.z), Basis.from_scale(Vector3(r, 0.08, r)))
		v.cyl(0.14, top - 0.08, v.beam, Vector3(c.x, (top - 0.08) * 0.5, c.z))
		v.kit._at(Transform3D.IDENTITY, v.uround, v.beam, Vector3(c.x, 0.04, c.z), Basis.from_scale(Vector3(r * 0.55, 0.08, r * 0.55)))
		v.kit.part(v.kit.cyl(0.2, 0.15, 0.36, 10), v.pot, Vector3(c.x, top + 0.18, c.z))
		v.kit.part(v.kit.ball(0.3, 0.5, false, 8), v.leaf, Vector3(c.x, top + 0.56, c.z))
		return
	v.box(Vector3(size.x, 0.1, size.z), v.door, Vector3(c.x, top - 0.05, c.z))
	var along_x := size.x >= size.z
	for e: float in [-1.0, 1.0]:
		var leg := Vector3(0.16, top - 0.1, size.z - 0.3) if along_x else Vector3(size.x - 0.3, top - 0.1, 0.16)
		var off := Vector3(e * (size.x * 0.5 - 0.6), 0, 0) if along_x else Vector3(0, 0, e * (size.z * 0.5 - 0.6))
		v.box(leg, v.beam, Vector3(c.x, (top - 0.1) * 0.5, c.z) + off)
	var length := size.x if along_x else size.z
	if what == "banquet":
		# A runner down its middle, candles and bowls along it.
		v.box(Vector3(size.x - 0.5, 0.02, 0.5) if along_x else Vector3(0.5, 0.02, size.z - 0.5), v.tiles[0], Vector3(c.x, top + 0.01, c.z))
		var n := maxi(2, int(length / 1.6))
		for i in n:
			var o := -length * 0.5 + (float(i) + 0.5) * length / n
			var p := Vector3(c.x + o, top, c.z) if along_x else Vector3(c.x, top, c.z + o)
			if i % 2 == 0:
				v.cyl(0.03, 0.26, v.iron, p + Vector3(0, 0.14, 0))
				v.box(Vector3(0.05, 0.07, 0.05), v.lantern, p + Vector3(0, 0.3, 0))
			else:
				v.cyl(0.17, 0.08, v.pot, p + Vector3(0, 0.05, 0))
	elif what == "maps":
		# Charts laid out, and a small light table at one end.
		for i in 3:
			var o := -length * 0.25 + i * length * 0.2
			var p := Vector3(c.x + o, top + 0.004, c.z) if along_x else Vector3(c.x, top + 0.004, c.z + o)
			v.box(Vector3(0.9, 0.008, 0.62), v.stucco, p, Basis(Vector3.UP, 0.3 * (i - 1)))
		var q := Vector3(c.x + length * 0.36, top, c.z) if along_x else Vector3(c.x, top, c.z + length * 0.36)
		v.box(Vector3(0.7, 0.06, 0.7), v.iron, q + Vector3(0, 0.03, 0))
		v.box(Vector3(0.56, 0.012, 0.56), _glow(kit, Color("#3fd8ff"), 1.4), q + Vector3(0, 0.066, 0))


## An arch in every opening: a panel hung under its lintel (the loggia's bays, the
## hall's arches and doors, the wings' doorways, the doors upstairs).
static func _arches(v, g: Dictionary, stone: Material, stucco: Material) -> void:
	var t := float(g.t)
	var d := float(g.d)
	var hw := float(g.hw)
	var hh := float(g.hh)
	var xf := float(g.xf)
	var h1 := float(g.h1)
	# The loggia: from pier to pier, and from the last pier to the end wall.
	var col := float(g.col)
	var edges: Array = [-(hw - t)]
	var zc := float(g.bay) * 0.5
	var piers: Array = []
	while zc + col * 0.5 < hw - t:
		piers.append(zc)
		zc += float(g.bay)
	for i in range(piers.size() - 1, -1, -1):
		edges.append(-float(piers[i]) - col * 0.5)
		edges.append(-float(piers[i]) + col * 0.5)
	for p in piers:
		edges.append(float(p) - col * 0.5)
		edges.append(float(p) + col * 0.5)
	edges.append(hw - t)
	for i in range(0, edges.size() - 1, 2):
		var a := float(edges[i])
		var b := float(edges[i + 1])
		_panel(v, b - a, minf(1.25, (b - a) * 0.3), col - 0.16, stucco, Vector3(d - col * 0.5, float(g.col_h), (a + b) * 0.5), true)
	# The hall's arches to the wings, its doors up to the terraces.
	for sg: float in [1.0, -1.0]:
		var z := sg * (hh - t * 0.5)
		for a in g.arches:
			_panel(v, float(a[1]) - float(a[0]), 1.1, t - 0.04, stone, Vector3((float(a[0]) + float(a[1])) * 0.5, float(g.arch_h), z), false)
		_panel(v, float(g.up[1]) - float(g.up[0]), 0.7, t - 0.04, stone, Vector3((float(g.up[0]) + float(g.up[1])) * 0.5, h1 + float(g.up_h), z), false)
		# The wings' doorways: off the loggia and through the cross wall.
		var wz := sg * (float(g.wd[0]) + float(g.wd[1])) * 0.5
		var ww := float(g.wd[1]) - float(g.wd[0])
		_panel(v, ww, 0.8, t - 0.04, stucco, Vector3(xf - t * 0.5, float(g.door_h), wz), true)
		_panel(v, ww, 0.8, t - 0.04, stucco, Vector3(float(g.cross), float(g.door_h), wz), true)
	# The great door and the balcony door over it; the north wall's side door.
	_panel(v, float(g.gd) * 2.0, 1.2, t - 0.04, stone, Vector3(xf - t * 0.5, float(g.gd_h), 0), true)
	_panel(v, float(g.bd) * 2.0, 0.7, t - 0.04, stone, Vector3(xf - t * 0.5, h1 + float(g.up_h), 0), true)
	var sd: Array = g.sd
	if sd.size() == 2:
		_panel(v, float(sd[1]) - float(sd[0]), 0.8, t - 0.04, stucco, Vector3((float(sd[0]) + float(sd[1])) * 0.5, float(g.door_h), hw - t * 0.5), false)


## One arch panel `w` wide hung from `top` (its middle), `drop` deep at its ends,
## `depth` thick; `along_z`: the opening runs along z (a wall facing x).
static func _panel(v, w: float, drop: float, depth: float, mat: Material, top: Vector3, along_z: bool) -> void:
	var key := "%.2f/%.2f/%.2f" % [w, drop, depth]
	if not _panels.has(key):
		_panels[key] = _panel_mesh(w, drop, depth)
	v.kit._at(Transform3D.IDENTITY, _panels[key], mat, top, Basis(Vector3.UP, PI * 0.5) if along_z else Basis.IDENTITY)


## The panel: flat on top (y 0), an arc cut out of its underside (it meets the top
## at the middle), along x, `depth` thick along z.
static func _panel_mesh(w: float, drop: float, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	var hz := depth * 0.5
	var pts: Array = []
	for i in n + 1:
		var u := -1.0 + 2.0 * i / n
		pts.append(Vector2(u * w * 0.5, -drop * (1.0 - sqrt(maxf(0.0, 1.0 - u * u)))))
	for i in n:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		for s: float in [1.0, -1.0]:
			var quad := [Vector3(a.x, 0, s * hz), Vector3(b.x, 0, s * hz), Vector3(b.x, b.y, s * hz), Vector3(a.x, a.y, s * hz)]
			if s < 0.0:
				quad.reverse()
			_quad(st, quad)
		# The underside of the arc.
		_quad(st, [Vector3(a.x, a.y, hz), Vector3(b.x, b.y, hz), Vector3(b.x, b.y, -hz), Vector3(a.x, a.y, -hz)])
	st.generate_normals()
	return st.commit()


static func _quad(st: SurfaceTool, q: Array) -> void:
	for i in [0, 2, 1, 0, 3, 2]:
		st.add_vertex(q[i])


## The hall: its tiled gable roof, tie beams across under it, quoins up its
## corners above the wings, a cornice under its eaves and round windows high up.
static func _hall(v, g: Dictionary, trim: Material) -> void:
	var xf := float(g.xf)
	var hh := float(g.hh)
	var h1 := float(g.h1)
	var h2 := float(g.h2)
	var t := float(g.t)
	TownVilla._roof(v, Vector3(xf * 0.5, h2, 0), xf, hh * 2.0)
	TownVilla._quoins(v, xf * 0.5, xf, hh * 2.0, h1 + float(g.par) + 0.5, h2 - 0.35)
	for s: float in [-1.0, 1.0]:
		v.box(Vector3(xf + 0.3, 0.24, 0.15), v.stucco, Vector3(xf * 0.5, h2 - 0.12, s * (hh + 0.075)))
		v.box(Vector3(0.15, 0.24, hh * 2.0), v.stucco, Vector3(xf * 0.5 + s * (xf * 0.5 + 0.075), h2 - 0.12, 0))
	# Tie beams and their king posts, the open timber roof.
	var x := 3.0
	while x < xf - 2.0:
		v.box(Vector3(0.32, 0.36, (hh - t) * 2.0), v.beam, Vector3(x, h2 - 0.4, 0))
		v.box(Vector3(0.22, 1.6, 0.22), v.beam, Vector3(x, h2 + 0.58, 0))
		x += 4.0
	# Round windows high in the hall's walls, lit from inside.
	var wy := h1 + (h2 - h1) * 0.6
	x = 9.0
	while x < xf - 3.0:
		for s: float in [-1.0, 1.0]:
			TownVilla._window(v, Transform3D(Basis(Vector3.UP, -s * PI * 0.5), Vector3(x, wy, s * hh)))
		x += 5.0
	for z: float in [-5.5, 0.0, 5.5]:
		TownVilla._window(v, Transform3D(Basis(Vector3.UP, PI), Vector3(0, wy, z)))
	for z: float in [-6.0, 6.0]:
		TownVilla._window(v, Transform3D(Basis.IDENTITY, Vector3(xf, wy, z)))
	# A rug before the door and one under the gallery.
	v.box(Vector3(4.6, 0.02, 3.4), v.tiles[0], Vector3(xf - 3.6, 0.03, 0))
	v.box(Vector3(4.0, 0.02, 2.8), v.tile_dark, Vector3(xf - 3.6, 0.05, 0))
	v.box(Vector3(3.0, 0.02, 8.0), v.tiles[0], Vector3(3.4, 0.03, 0))
	# The wings' rooms: a runner from door to door in the front room, a rug under
	# the back room's table, a potted tree each side of the cross wall.
	var cross := float(g.cross)
	var dz := (float(g.wd[0]) + float(g.wd[1])) * 0.5
	var run := xf - t - cross - 3.0
	for s: float in [-1.0, 1.0]:
		v.box(Vector3(run, 0.02, 3.0), v.tiles[0], Vector3((cross + xf - t) * 0.5, 0.03, s * dz))
		v.box(Vector3(run - 0.6, 0.02, 2.4), v.tile_dark, Vector3((cross + xf - t) * 0.5, 0.05, s * dz))
		v.box(Vector3(5.6, 0.02, 5.6), v.tiles[0], Vector3(float(g.rug_x), 0.03, s * float(g.rug_z)))
		v.box(Vector3(5.0, 0.02, 5.0), v.tile_dark, Vector3(float(g.rug_x), 0.05, s * float(g.rug_z)))
		for px: float in [cross - 1.3, cross + 1.3]:
			_pot(v, Vector3(px, 0.0, s * (float(g.hw) - t - 1.0)))


## Outside: quoins up the four corners, a stone plinth, a string course at the
## floor upstairs, the tile coping along every parapet and round windows.
static func _outside(v, g: Dictionary, trim: Material) -> void:
	var d := float(g.d)
	var w := float(g.w)
	var hw := float(g.hw)
	var hh := float(g.hh)
	var h1 := float(g.h1)
	var top := h1 + float(g.par)
	var t := float(g.t)
	TownVilla._quoins(v, d * 0.5, d, w, 0.75, top - 0.75)
	for s: float in [-1.0, 1.0]:
		v.box(Vector3(d + 0.16, 0.5, 0.08), trim, Vector3(d * 0.5, 0.25, s * (hw + 0.04)))
		v.box(Vector3(d + 0.2, 0.2, 0.1), v.stucco, Vector3(d * 0.5, h1 - 0.1, s * (hw + 0.05)))
		# The side walls' coping, and the back wall's over each wing.
		TownVilla._coping(v, Transform3D(Basis.IDENTITY, Vector3(d * 0.5, top, s * (hw - t * 0.5))), d, 0.5, false)
		TownVilla._coping(v, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(t * 0.5, top, s * (hh + hw - t) * 0.5)), hw - hh - t, 0.5, false)
	v.box(Vector3(0.08, 0.5, w), trim, Vector3(-0.04, 0.25, 0))
	v.box(Vector3(0.1, 0.2, w), v.stucco, Vector3(-0.05, h1 - 0.1, 0))
	TownVilla._coping(v, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(d - 0.25, top, 0)), w - 2.0 * t, 0.45, false)
	# Round windows down the side walls and across the back of each wing.
	var wy := 2.7
	var sd: Array = g.sd
	var x := 5.0
	while x < float(g.xf) - 1.0:
		for s: float in [-1.0, 1.0]:
			var at_door: bool = s > 0.0 and sd.size() == 2 and x > float(sd[0]) - 1.2 and x < float(sd[1]) + 1.2
			if not at_door:
				TownVilla._window(v, Transform3D(Basis(Vector3.UP, -s * PI * 0.5), Vector3(x, wy, s * hw)))
		x += 6.0
	for s: float in [-1.0, 1.0]:
		for z: float in [hh + 4.0, hh + 10.0, hh + 16.0]:
			TownVilla._window(v, Transform3D(Basis(Vector3.UP, PI), Vector3(0, wy, s * z)))
	# Planters out front, either side of the way in.
	var was: bool = v.kit.solid
	for z: float in [-19.5, -7.5, 7.5, 19.5]:
		var p := Vector3(d + 1.3, 0, z)
		v.kit.part(v.kit.cyl(0.55, 0.4, 0.9, 12), v.pot, p + Vector3(0, 0.45, 0))
		v.kit.part(v.kit.ball(0.7, 1.2, false, 10), v.leaf, p + Vector3(0, 1.35, 0))
		v.kit.add_collider(v.kit._xf * Transform3D(Basis.IDENTITY, p + Vector3(0, 0.45, 0)), Vector3(0.9, 0.9, 0.9))
	v.kit.solid = was


## Dark beams under every floor upstairs, across its shorter span.
static func _beams(v, g: Dictionary, floors: Array) -> void:
	for f in floors:
		var mn: Vector3 = f[0]
		var mx: Vector3 = f[1]
		var size := mx - mn
		var along_x := size.x > size.z          # beams cross the short way
		var length := size.x if along_x else size.z
		var n := maxi(2, int(length / 2.0))
		for i in n:
			var o := (float(i) + 0.5) * length / n
			if along_x:
				v.box(Vector3(0.2, 0.24, size.z - 0.04), v.beam, Vector3(mn.x + o, mn.y - 0.12, (mn.z + mx.z) * 0.5))
			else:
				v.box(Vector3(size.x - 0.04, 0.24, 0.2), v.beam, Vector3((mn.x + mx.x) * 0.5, mn.y - 0.12, mn.z + o))


## The terraces: a pergola on each wing's roof, shrubs in pots along the
## parapets and the front balcony.
static func _terraces(v, g: Dictionary) -> void:
	var h1 := float(g.h1) + 0.02
	var hh := float(g.hh)
	var hw := float(g.hw)
	var t := float(g.t)
	var d := float(g.d)
	var zm := (hh + hw) * 0.5
	for s: float in [-1.0, 1.0]:
		# The pergola: four posts, two long beams, slats across, a lantern under it.
		var px := 9.0
		var pl := 9.0
		var pz := 6.0
		var ph := 2.7
		for ex: float in [0.0, 1.0]:
			for ez: float in [-1.0, 1.0]:
				var p := Vector3(px + ex * pl, h1, s * zm + ez * pz * 0.5)
				v.box(Vector3(0.2, ph, 0.2), v.beam, p + Vector3(0, ph * 0.5, 0))
				v.kit.add_collider(v.kit._xf * Transform3D(Basis.IDENTITY, p + Vector3(0, ph * 0.5, 0)), Vector3(0.2, ph, 0.2))
		for ez: float in [-1.0, 1.0]:
			v.box(Vector3(pl + 1.0, 0.2, 0.16), v.beam, Vector3(px + pl * 0.5, h1 + ph + 0.1, s * zm + ez * pz * 0.5))
		var n := int(pl / 0.75)
		for i in n + 1:
			v.box(Vector3(0.1, 0.12, pz + 0.9), v.door, Vector3(px + i * pl / n, h1 + ph + 0.26, s * zm))
		v.box(Vector3(0.03, 0.5, 0.03), v.iron, Vector3(px + pl * 0.5, h1 + ph - 0.25, s * zm))
		v.box(Vector3(0.24, 0.32, 0.24), v.lantern, Vector3(px + pl * 0.5, h1 + ph - 0.62, s * zm))
		# Pots along the outer parapet.
		var x := 4.0
		while x < float(g.xf) - 1.0:
			_pot(v, Vector3(x, h1, s * (hw - t - 0.5)))
			x += 7.5
	# The front balcony: a pot over every pier.
	var z := float(g.bay) * 0.5
	while z + float(g.col) * 0.5 < hw - t:
		for s: float in [-1.0, 1.0]:
			_pot(v, Vector3(d - 1.0, h1, s * z))
		z += float(g.bay)


static func _pot(v, p: Vector3) -> void:
	v.kit.part(v.kit.cyl(0.3, 0.22, 0.6, 10), v.pot, p + Vector3(0, 0.3, 0))
	v.kit.part(v.kit.ball(0.36, 0.6, false, 8), v.leaf, p + Vector3(0, 0.82, 0))


## Iron lanterns: one hanging in each bay of the loggia, two chandeliers of them
## in the hall, one over each room.
static func _lanterns(v, g: Dictionary) -> void:
	var d := float(g.d)
	var xf := float(g.xf)
	var low := float(g.h1) - float(g.slab)
	var z := -floorf((float(g.hw) - float(g.t)) / float(g.bay)) * float(g.bay)
	while z < float(g.hw) - float(g.t) - 1.0:
		_lantern(v, Vector3((xf + d - float(g.col)) * 0.5, low - 0.24, z), 0.7)
		z += float(g.bay)
	for x: float in [float(g.gal) + 6.0, xf - 7.0]:
		var top := float(g.h2) - 0.58
		var y := float(g.h1) + 1.6
		v.box(Vector3(0.04, top - y, 0.04), v.iron, Vector3(x, (top + y) * 0.5, 0))
		v.kit._at(Transform3D.IDENTITY, v.kit.ring(0.95, 1.05, -0.04, 0.04, 20), v.iron, Vector3(x, y, 0))
		for k in 6:
			var a := TAU * k / 6.0
			v.box(Vector3(0.16, 0.24, 0.16), v.lantern, Vector3(x + cos(a), y - 0.16, sin(a)))
	var zm := (float(g.hh) + float(g.hw)) * 0.5
	for s: float in [-1.0, 1.0]:
		for x: float in [float(g.cross) * 0.5, (float(g.cross) + xf) * 0.5]:
			_lantern(v, Vector3(x, low - 0.24, s * zm), 0.9)


## A lantern on a chain `drop` long hung from `at`.
static func _lantern(v, at: Vector3, drop: float) -> void:
	v.box(Vector3(0.03, drop, 0.03), v.iron, at - Vector3(0, drop * 0.5, 0))
	v.box(Vector3(0.3, 0.05, 0.3), v.iron, at - Vector3(0, drop + 0.02, 0))
	v.box(Vector3(0.22, 0.32, 0.22), v.lantern, at - Vector3(0, drop + 0.2, 0))
	v.box(Vector3(0.26, 0.05, 0.26), v.iron, at - Vector3(0, drop + 0.38, 0))


## Warm light in the rooms day and night (no window lets the sun in), and the
## holo's own glow on the hall. No shadows; each fades out with distance.
static func _lights(decor: Node3D, g: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "PalaceLights"
	root.position = Vector3(float(g.x0), 0, 0)
	decor.add_child(root)
	var xf := float(g.xf)
	var zm := (float(g.hh) + float(g.hw)) * 0.5
	var warm := Color("#ffc27a")
	var spots: Array = [
		[Vector3(float(g.gal) + 6.0, float(g.h1) + 1.2, 0), 15.0, 1.5, warm],
		[Vector3(float(g.gal) * 0.5, float(g.h1) + 2.8, 0), 10.0, 1.3, warm],           # over the gallery
		[Vector3(xf - 7.0, float(g.h1) + 1.2, 0), 15.0, 1.5, warm],
		[Vector3(float(g.hx), float(g.hy) + 1.4, 0), 9.0, 1.1, Color("#5fdcff")],
		[Vector3((xf + float(g.d)) * 0.5, 3.2, 0), 14.0, 1.1, warm],
	]
	for s: float in [-1.0, 1.0]:
		spots.append([Vector3(float(g.cross) * 0.5, 3.2, s * zm), 16.0, 1.8, warm])
		spots.append([Vector3((float(g.cross) + xf) * 0.5, 3.2, s * zm), 16.0, 1.8, warm])
		spots.append([Vector3((xf + float(g.d)) * 0.5, 3.2, s * (zm + 2.0)), 13.0, 1.0, warm])
	for sp in spots:
		var l := OmniLight3D.new()
		l.light_color = sp[3]
		l.light_energy = float(sp[2])
		l.omni_range = float(sp[1])
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 55.0
		l.distance_fade_length = 12.0
		root.add_child(l)
		l.position = sp[0]


## The holo map, made when the camera comes within `show_within` of it and hidden
## when it leaves (BarracksLook does the same with its table's map).
class Tick extends Node3D:
	var at := Vector3.ZERO
	var spec: Dictionary = {}
	var town
	var holo: Node3D
	var _tried := false
	var _wait := 0.0

	func _process(dt: float) -> void:
		_wait -= dt
		if _wait > 0.0:
			return
		_wait = 0.25
		var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
		if cam == null:
			return
		var near := cam.global_position.distance_to(to_global(at)) <= float(spec.get("show_within", 70.0))
		if near and holo == null and not _tried:
			_tried = true                      # with no heights to show, never again
			holo = CityHolo.make(town, spec, CityHolo.source_of(self))
			if holo != null:
				add_child(holo)
				holo.position = at
		if holo != null:
			holo.visible = near
			holo.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
