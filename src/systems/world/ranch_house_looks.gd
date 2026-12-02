extends RefCounted
## The ranch home's three outsides (RanchHouse: the room, the inside, the rules).
## One function a style, all drawn on the ranch's building kit in the house's
## frame (x out through the door, the middle of the piece's floor at the origin):
##   - bungalow: a frontier homestead in wood and steel. Plank siding in a steel
##     frame on a steel plinth, a standing-seam metal roof with gutters over the
##     room and a plank porch on steel I-beam posts with a truss and a pipe rail;
##     its chimney is a small refinery stack (the quantonium core glowing in a
##     steel cage, like the ranch's refinery) with a tank on cradles, and pipes
##     run from it into the walls, along the eave, out into the sand and through
##     the roof; shuttered windows with steel visors; caged lamps by the door.
##   - casa: stone walls with stucco quoins and cornice, a low terracotta roof of
##     barrel tiles with rafter ends under the eaves, round windows and a round
##     window in the gable, an arched doorway, a tiled patio under a pergola hung
##     with string lights (more along the eaves), pots and a climbing vine.
##   - noir: the station's metal and neon. A raised skirt with an underglow,
##     pilasters with neon strips, slit windows with brows, a flat roof running
##     out over the landing as a canopy with neon edges, runner lights along
##     every band and edge, a rooftop module, a lattice mast with beacons, whips,
##     two dishes, a yagi array, heat-sink fins and sensor domes up top, a lit
##     sign over the door and a tall one down the side, pipes, an air unit, a
##     grated landing with a hazard edge.
## Not lived in (the wreck): weathered colours, no lights, the windows boarded
## (the noir's dark), the doorway nailed shut (the noir's locked).
##
## solids() and inside_solids() are each style's colliders as data (RanchHouse
## adds the room's): what you see is what you hit. Render rules: boxes, cylinders
## and balls only (merged by the kit: one mesh a material), colours from
## content/look/ranch_homes.json, no lights, no new shaders.

const TownBuildings := preload("res://src/systems/world/town_buildings.gd")
const TownMarket := preload("res://src/systems/world/town_market.gd")
const AXIS_X := TownBuildings.AXIS_X
const AXIS_Z := TownBuildings.AXIS_Z
const LIGHT_SAG := 0.28
const BULB_DROP := 0.08

static var _rocks: Dictionary = {}       ## the rock shader in a style's stone colours, one a palette


## What every style's drawing needs: the kit, the house's numbers, its colours.
class H:
	var kit
	var mats: LookMaterials
	var size: Vector3
	var kc: Dictionary
	var lk: Dictionary
	var cols: Dictionary
	var lived := true
	var rs: Vector3                 ## the room's box
	var rm: Vector3                 ## the room's middle
	var w := 0.3                    ## wall
	var dx := 0.0                   ## the front wall's outside face
	var bx := 0.0                   ## the back wall's outside face
	var fx := 0.0                   ## the porch's front edge
	var hz := 0.0                   ## half the width
	var dw := 1.8
	var dh := 2.5
	var top := 3.8
	var porch := 0.0
	var rocks: Dictionary            ## the script's _rocks (shared)

	func col(name: String, fallback := "#808080") -> Color:
		var c := Color(str(cols.get(name, fallback)))
		return c if lived else RanchHouse.aged(c)

	func flat(name: String, rough := 0.85, metal := 0.0) -> Material:
		return mats.flat(col(name), rough, metal)

	func wood(name: String) -> Material:
		return mats.wood(col(name))

	func plaster(name: String) -> Material:
		return mats.plaster(-1.0e7, -1.0e7, LookMaterials.CLOTH_SAND, col(name))

	func station(finish: String, name: String) -> Material:
		return RanchHouse.finish(finish, col(name, "#ffffff"), mats.noise if "noise" in mats else null)

	## A fixed glow; dark glass on the wreck.
	func lit(name: String, energy := 2.0) -> Material:
		if not lived:
			return dark()
		return RanchHouse.glow(mats, Color(str(cols.get(name, "#ffffff"))), energy)

	## The windows' light, on the town's lamp clock; dark glass on the wreck.
	func lamp() -> Material:
		return kit.window_glow if lived else dark()

	func dark() -> Material:
		return mats.flat(Color(str(cols.get("glass_dark", "#1c2024"))), 0.3, 0.2)

	## The rock shader in this style's stone colours (one material a palette,
	## kept by the script: a new material, never a new shader).
	func stone() -> Material:
		var s: Array = cols.get("stone", ["#9a9286", "#7a7268", "#4e4842"])
		var key := "%s/%s" % [str(s), lived]
		var keep := rocks
		if not keep.has(key):
			var m := (mats.rock(-1.0e7, 0.5) as ShaderMaterial).duplicate() as ShaderMaterial
			m.set_shader_parameter("rock_b", _c(s[0]))
			m.set_shader_parameter("rock_a", _c(s[1]))
			m.set_shader_parameter("rock_dark", _c(s[2]))
			keep[key] = m
		return keep[key]

	func _c(v) -> Color:
		var c := Color(str(v))
		return c if lived else RanchHouse.aged(c)

	func box(sx: float, sy: float, sz: float, mat: Material, pos: Vector3, basis := Basis.IDENTITY) -> void:
		kit.part(kit.box(sx, sy, sz), mat, pos, basis)

	func cyl(r: float, h: float, mat: Material, pos: Vector3, basis := Basis.IDENTITY, seg := 8) -> void:
		kit.part(kit.cyl(r, r, h, seg), mat, pos, basis)

	func ball(r: float, mat: Material, pos: Vector3, seg := 8) -> void:
		kit.part(kit.ball(r, r * 2.0, false, seg), mat, pos)

	## A part in a wall's frame `fr` (+x out of the wall, z along it, y up).
	func at(fr: Transform3D, mesh: Mesh, mat: Material, pos: Vector3, basis := Basis.IDENTITY) -> void:
		kit._at(fr, mesh, mat, pos, basis)


static func _h(kit, mats: LookMaterials, size: Vector3, kc: Dictionary, lk: Dictionary, lived: bool) -> H:
	var h := H.new()
	h.kit = kit
	h.mats = mats
	h.size = size
	h.kc = kc
	h.lk = lk
	h.cols = lk.get("colors", {})
	h.lived = lived
	h.rocks = _rocks
	h.rs = RanchHouse.room_size(size, kc)
	h.rm = RanchHouse.room_mid(size, kc)
	h.w = RanchHouse.wall_of(kc)
	h.dx = RanchHouse.door_x(size, kc)
	h.bx = -size.x * 0.5
	h.fx = size.x * 0.5
	h.hz = size.z * 0.5
	h.porch = RanchHouse.porch_of(kc)
	var b := RanchHouse.room_b("home", size, kc)
	h.dw = OutpostRoom.door_width(b)
	h.dh = OutpostRoom.door_height(b)
	h.top = size.y
	return h


static func dress(kit, mats: LookMaterials, size: Vector3, kc: Dictionary, style: String, lk: Dictionary, lived: bool) -> void:
	var h := _h(kit, mats, size, kc, lk, lived)
	match style:
		"lookout":
			_lookout(h)
		"casa":
			_casa(h)
		"noir":
			_noir(h)
		_:
			_bungalow(h)


static func dress_inside(kit, mats: LookMaterials, size: Vector3, kc: Dictionary, style: String, lk: Dictionary, lived: bool) -> void:
	var h := _h(kit, mats, size, kc, lk, lived)
	_windows_in(h, style)
	var stw := stair_of(h)
	if not stw.is_empty():
		# The ceiling round the stairwell (RanchHouse leaves it to us).
		var ceil_m := RanchHouse.surface(mats, lk.get("ceiling", ["plaster", "#efe4cc"]), lived)
		for rp in roof_parts(h, stw):
			var rs: Vector3 = rp[0]
			h.box(rs.x, 0.04, rs.z, ceil_m, (rp[1] as Vector3) + Vector3(0, -0.02, 0))
	if not lived:
		return
	var sx := RanchHouse.studio_xf(size, kc)
	var d := RanchHouse.depth(size, kc)
	var ceil := size.y - h.w
	match style:
		"lookout":
			var st := stair_of(h)
			var ramp := h.wood("ramp")
			for b in ramp_boxes(st):
				var bs: Vector3 = b.size
				h.box(bs.x, bs.y, bs.z, ramp, b.center, b.basis)
			var cc: Vector3 = st.c
			h.cyl(float(st.rc), size.y, h.plaster("plaster_dark"), cc + Vector3(0, size.y * 0.5, 0), Basis.IDENTITY, 8)
			# A rail round the stair's open side, at hand height above each piece.
			for b in ramp_boxes(st):
				var bc: Vector3 = b.center
				var rad := Vector3(bc.x - cc.x, 0, bc.z - cc.z).normalized()
				var bs: Vector3 = b.size
				var top_p := cc + rad * float(st.rc + 0.06) + Vector3(0, bc.y + 0.95, 0)
				h.box(0.04, 0.04, bs.z * 0.95, h.flat("pole", 0.6, 0.4), top_p, b.basis)
		"bungalow":
			var steel := h.mats.painted(h.col("steel"), 0.5, 0.6)
			var black := h.flat("black", 0.7, 0.3)
			var span := size.z - 2.0 * h.w
			for x: float in _beams_at(d):
				h.box(0.14, 0.24, span, steel, sx * Vector3(x, ceil - 0.12, 0))
				h.box(0.26, 0.03, span, steel, sx * Vector3(x, ceil - 0.225, 0))
			# The stack's heat comes in at the back: a steel heater with a lit grille,
			# its pipe up to a run along the ceiling and out through the front wall.
			var hc := Vector3(d - 0.17, 0, 0)
			h.box(0.34, 1.1, 1.4, steel, sx * (hc + Vector3(0, 0.55, 0)))
			for i in 4:
				h.box(0.03, 0.06, 1.0, h.lit("core", 2.2), sx * (hc + Vector3(-0.18, 0.3 + i * 0.15, 0)))
			h.box(0.4, 0.06, 1.5, black, sx * (hc + Vector3(0, 1.12, 0)))
			var pz := -(size.z * 0.5 - h.w - 0.25)
			_pipe(h, sx * Vector3(d - 0.17, 1.15, -0.5), sx * Vector3(d - 0.17, ceil - 0.4, -0.5), 0.07, steel)
			_pipe(h, sx * Vector3(d - 0.17, ceil - 0.4, -0.5), sx * Vector3(d - 0.17, ceil - 0.4, pz), 0.07, steel)
			_pipe(h, sx * Vector3(d - 0.17, ceil - 0.4, pz), sx * Vector3(0.05, ceil - 0.4, pz), 0.07, steel)
			for x: float in [d * 0.2, d * 0.45, d * 0.7]:
				h.box(0.05, 0.3, 0.05, black, sx * Vector3(x, ceil - 0.25, pz))
		"casa":
			for x: float in _beams_at(d):
				h.cyl(0.12, size.z - 2.0 * h.w, h.wood("beam"), sx * Vector3(x, ceil - 0.14, 0), AXIS_Z, 7)
			for p: Vector3 in _casa_pots_in(h):
				_pot(h, sx * p, 0.26, 0.5)
		"noir":
			var hz := size.z * 0.5 - h.w
			for s: float in [-1.0, 1.0]:
				h.box(d - 0.4, 0.03, 0.03, h.lit("neon_a", 2.6), sx * Vector3(d * 0.5, 0.05, s * (hz - 0.06)))
				h.box(d - 0.4, 0.04, 0.04, h.lit("neon_b", 2.0), sx * Vector3(d * 0.5, ceil - 0.12, s * (hz - 0.05)))


## Where the inside's ceiling beams go (metres in from the door), clear of the
## studio's light panels.
static func _beams_at(d: float) -> Array:
	return [d * 0.25, d * 0.5, d * 0.71, d * 0.93]


static func _casa_pots_in(h: H) -> Array:
	var hz := h.size.z * 0.5 - h.w
	return [Vector3(0.6, 0, -(hz - 0.45)), Vector3(6.4, 0, -(hz - 0.45))]


# ------------------------------------------------------------------ colliders

## Each style's boxes beyond the room (the house's frame, [{ id, size, center,
## nav }], center the middle of the box's foot): its roof as stacked slabs (a
## ship hits the roof it sees; nav false), and the porch's posts, rails and
## props, the chimney, the canopy, the rooftop module.
static func solids(size: Vector3, kc: Dictionary, style: String, lk: Dictionary) -> Array:
	var h := _h(null, null, size, kc, lk, true)
	var out: Array = []
	var add := func(id: String, s: Vector3, c: Vector3, nav := true) -> void:
		out.append({ "id": id, "size": s, "center": c, "nav": nav })
	var roof: Dictionary = lk.get("roof", {})
	match style:
		"lookout":
			_lookout_solids(add, h)
		"casa":
			_gable_solids(add, h, float(roof.get("rise", 1.2)), h.bx, h.dx, 3)
			for p: Vector3 in _pergola_posts(h):
				add.call("post_%d" % out.size(), Vector3(0.28, 3.0, 0.28), p)
			add.call("pergola", Vector3(h.porch, 0.3, h.size.z), Vector3((h.dx + h.fx) * 0.5, 2.95, 0), false)
			for s: float in [-1.0, 1.0]:
				add.call("pot_%d" % out.size(), Vector3(0.64, 0.6, 0.64), Vector3(h.dx + 0.45, 0, s * 1.55))
			add.call("bench", Vector3(0.5, 0.5, 1.6), Vector3(h.dx + 0.3, 0, -2.7))
		"noir":
			var slab := float(roof.get("slab", 0.35))
			add.call("roof", Vector3(h.size.x, slab, h.size.z), Vector3(0, h.top, 0), false)
			var m := _noir_module(h)
			add.call("module", m[1], m[0] + Vector3(0, h.top + slab, 0), false)
			for v: Vector3 in _noir_vents(h):
				add.call("vent_%d" % out.size(), Vector3(1.2, 0.7, 1.0), v + Vector3(0, h.top + slab, 0), false)
			for s: float in [-1.0, 1.0]:
				add.call("column_%d" % out.size(), Vector3(0.26, h.top, 0.26), Vector3(h.fx - 0.25, 0, s * (h.hz - 0.25)))
			add.call("terminal", Vector3(0.5, 1.2, 0.4), Vector3(h.dx + 0.3, 0, -1.9))
			var lm := _noir_lattice(h)
			add.call("mast", Vector3(0.9, float(lm[1]), 0.9), lm[0] + Vector3(0, h.top + slab, 0), false)
			add.call("dish", Vector3(1.5, 1.5, 1.5), Vector3(h.dx - 3.6, h.top + slab, 0.2), false)
		_:
			_gable_solids(add, h, float(roof.get("rise", 1.9)), h.bx, h.fx, 4)
			for s: float in [-1.0, 1.0]:
				add.call("post_%d" % out.size(), Vector3(0.26, h.top, 0.26), Vector3(h.fx - 0.22, 0, s * (h.hz - 0.22)))
				add.call("rail_%d" % out.size(), Vector3(0.12, 1.0, h.hz - 0.22 - 1.3), Vector3(h.fx - 0.22, 0, s * (1.3 + (h.hz - 1.52) * 0.5)))
				add.call("rail_%d" % out.size(), Vector3(h.porch - 0.22, 1.0, 0.12), Vector3(h.dx + (h.porch - 0.22) * 0.5, 0, s * (h.hz - 0.22)))
			var st := _stack(h)
			add.call("stack", Vector3(1.2, float(st[1]), 1.2), st[0])
			var tk := _stack_tank(h)
			add.call("tank", Vector3(0.92, 1.2, float(tk[1]) + 0.9), tk[0])
			add.call("canisters", Vector3(0.5, 0.95, 1.3), Vector3(h.dx + 0.35, 0, 2.47))
			add.call("drum", Vector3(0.62, 0.9, 0.62), Vector3(h.dx + 0.45, 0, h.hz - 0.55))
	return out


## A gable roof's colliders over x0..x1: `n` slabs stacked from the wall tops to
## the ridge, each as wide as the roof at its middle height.
static func _gable_solids(add: Callable, h: H, rise: float, x0: float, x1: float, n: int) -> void:
	for k in n:
		var wz := 2.0 * h.hz * (1.0 - (float(k) + 0.5) / n)
		add.call("roof_%d" % k, Vector3(x1 - x0, rise / n, wz), Vector3((x0 + x1) * 0.5, h.top + rise * k / n, 0), false)


static func inside_solids(size: Vector3, kc: Dictionary, style: String) -> Array:
	var h := _h(null, null, size, kc, RanchHouse.look_of(style), true)
	var sx := RanchHouse.studio_xf(size, kc)
	var d := RanchHouse.depth(size, kc)
	var out: Array = []
	var st := stair_of(h)
	if not st.is_empty():
		for b in ramp_boxes(st):
			var bs: Vector3 = b.size
			out.append({ "size": bs, "center": (b.center as Vector3) - Vector3(0, bs.y * 0.5, 0), "basis": b.basis })
		var cc: Vector3 = st.c
		out.append({ "size": Vector3(st.rc * 2.0, h.top, st.rc * 2.0), "center": cc })
	match style:
		"bungalow":
			out.append({ "size": Vector3(0.36, 1.15, 1.5), "center": sx * Vector3(d - 0.17, 0, 0) })
		"casa":
			for p: Vector3 in _casa_pots_in(h):
				out.append({ "size": Vector3(0.56, 0.6, 0.56), "center": sx * p })
	return out


# ------------------------------------------------------------------ shared parts

## The room's walls and roof (OutpostRoom.shell) in `mat`, their feet a little
## under the sand.
static func _shell(h: H, mat: Material) -> void:
	var st := stair_of(h)
	for part in OutpostRoom.shell(RanchHouse.room_b("home", h.size, h.kc)):
		if not st.is_empty() and str(part.id).ends_with("_roof"):
			continue                       # cut for the stairwell: roof_parts below
		var s := WorldGround._v3(part.size)
		var p := WorldGround._v3(part.position)
		var under := 0.4 if p.y < 0.01 else 0.0
		h.box(s.x, s.y + under, s.z, mat, p + Vector3(0, (s.y - under) * 0.5, 0))
	if not st.is_empty():
		for rp in roof_parts(h, st):
			var rs: Vector3 = rp[0]
			h.box(rs.x, rs.y, rs.z, mat, (rp[1] as Vector3) + Vector3(0, rs.y * 0.5, 0))


## A footing round the room's foot: `tall` high (from 0.4 under the sand), as
## thick as the wall and `proud` past its outside face, cut for the doorway (a
## solid block would fill the room's floor).
static func _footing(h: H, mat: Material, tall: float, proud: float) -> void:
	var y := (tall - 0.4) * 0.5
	var t := h.w + proud
	for s: float in [-1.0, 1.0]:
		h.box(h.rs.x + proud * 2.0, tall + 0.4, t, mat, Vector3(h.rm.x, y, s * (h.hz - h.w + t * 0.5)))
	var inner := h.rs.z - 2.0 * h.w
	h.box(t, tall + 0.4, inner, mat, Vector3(h.bx + h.w - t * 0.5, y, 0))
	var z0 := h.dw * 0.5
	var z1 := h.hz - h.w
	for s: float in [-1.0, 1.0]:
		h.box(t, tall + 0.4, z1 - z0, mat, Vector3(h.dx - h.w + t * 0.5, y, s * (z0 + z1) * 0.5))


## A wall's frame at window `c` on side `side` (+x out of the wall), `y` up.
static func _wall_fr(c: Vector3, side: float, y: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3(c.x, y, c.z))


## A gable roof over x0..x1: two slabs from the ridge reaching `oh` past the
## walls (in `slab`) and their ridge, and the gable's triangle in `fill` in each
## end wall named in `ends` (the x of that wall's middle). The attic needs no
## fill: the slabs meet the wall tops. Returns [slope angle, ridge y, slab width
## down the slope].
static func _gable(h: H, rise: float, oh: float, x0: float, x1: float, fill: Material, slab: Material,
		ridge_mat: Material, ends: Array, t := 0.16) -> Array:
	var a := atan2(rise, h.hz)
	var wid := (h.hz + oh) / cos(a)
	var ridge := h.top + rise
	var length := x1 - x0
	var xm := (x0 + x1) * 0.5
	for x: float in ends:
		_gable_end(h, fill, x, rise)
	for s: float in [-1.0, 1.0]:
		var d := Vector3(0, -sin(a), s * cos(a))
		var n := Vector3(0, cos(a), s * sin(a))
		h.box(length, t, wid, slab, Vector3(xm, ridge, 0) + d * (wid * 0.5) + n * (t * 0.5), Basis(Vector3.RIGHT, s * a))
	h.box(length + 0.04, 0.14, 0.36, ridge_mat, Vector3(xm, ridge + t * 0.9, 0))
	return [a, ridge, wid]


## A gable's triangle in the end wall whose middle is at `x`: a diamond (a
## four-sided cylinder, its corners up, down and either side) as thin as the wall
## less a little, its side corners on the wall tops at the corners and its top
## at the ridge. Its lower half is inside the wall, so only the triangle over the
## wall shows, a hair behind the wall's face.
static func _gable_end(h: H, mat: Material, x: float, rise: float) -> void:
	h.kit.part(h.kit.cyl(1.0, 1.0, 1.0, 4), mat, Vector3(x, h.top, 0),
		Basis(Vector3(0, rise, 0), Vector3(h.w - 0.04, 0, 0), Vector3(0, 0, -h.hz)))


## A thin cable from `a` to `b` sagging `sag`, with a bulb at each of its inner
## points (the town's lamp clock lights them, as the market's).
static func _string(h: H, a: Vector3, b: Vector3, sag: float, n: int, cable: Material) -> void:
	var pts := LookMeshKit.catenary(a, b, sag, n)
	for i in pts.size() - 1:
		var d: Vector3 = pts[i + 1] - pts[i]
		var l := d.length()
		if l < 0.001:
			continue
		var up := Vector3.UP if absf(d.y / l) < 0.98 else Vector3.RIGHT
		h.box(0.02, 0.02, l, cable, (pts[i] + pts[i + 1]) * 0.5, Basis.looking_at(d / l, up))
	var bulb: Mesh = h.kit.ball(0.055, 0.11, false, 6)
	for k in range(1, pts.size() - 1):
		h.kit.part(bulb, h.kit.window_glow, pts[k] + Vector3(0, -BULB_DROP, 0))


## How high a string's ends must be over the floor for its lowest bulb to clear
## every walker's head (the market's rule, issue #946).
static func _string_ends_y(sag: float) -> float:
	return TownMarket.lights_low() + sag + BULB_DROP + 0.12


## A terracotta pot with a shrub, `r` round at the rim and `tall` high, at `p`.
static func _pot(h: H, p: Vector3, r: float, tall: float) -> void:
	h.kit.part(h.kit.cyl(r, r * 0.72, tall, 10), h.flat("pot", 0.8), p + Vector3(0, tall * 0.5, 0))
	h.ball(r * 1.5, h.flat("foliage", 0.85), p + Vector3(0, tall + r * 1.1, 0))
	h.ball(r * 0.8, h.flat("foliage_light", 0.85), p + Vector3(r * 0.6, tall + r * 1.9, r * 0.3))
	if h.cols.has("blossom"):
		for i in 3:
			var a := TAU * i / 3.0 + 0.4
			h.ball(r * 0.3, h.flat("blossom", 0.7), p + Vector3(cos(a) * r * 1.1, tall + r * 1.5, sin(a) * r * 1.1), 6)


# ------------------------------------------------------------------ the bungalow

static func _bungalow(h: H) -> void:
	var roof: Dictionary = h.lk.get("roof", {})
	var rise := float(roof.get("rise", 1.9))
	var oh := float(roof.get("overhang", 0.45))
	var planks := [h.wood("plank"), h.wood("plank_dark")]
	var trim := h.wood("trim")
	var steel := h.mats.painted(h.col("steel"), 0.5, 0.6)
	var dark := h.mats.painted(h.col("steel_dark"), 0.6, 0.5)
	var black := h.flat("black", 0.7, 0.3)
	var mark := h.flat("mark", 0.6, 0.2)
	# A steel plinth, the room in planks, and plank siding over it in two tones,
	# held in a steel frame: corner columns, ribs down the long walls clear of
	# the windows, a rail under the windows and a ring beam round the top.
	_footing(h, dark, 0.5, 0.12)
	_shell(h, planks[1])
	var row := 0.28
	var k := 0
	var y := 0.5 + row * 0.5
	while y + row * 0.5 < h.top - 0.28:
		var m: Material = planks[k % 2]
		for s: float in [-1.0, 1.0]:
			h.box(h.rs.x, row - 0.02, 0.05, m, Vector3(h.rm.x, y, s * (h.hz + 0.025)))
		h.box(0.05, row - 0.02, h.size.z, m, Vector3(h.bx - 0.025, y, 0))
		if y - row * 0.5 > h.dh + 0.1:
			h.box(0.05, row - 0.02, h.size.z, m, Vector3(h.dx + 0.025, y, 0))
		else:
			var z0 := h.dw * 0.5 + 0.2
			for s: float in [-1.0, 1.0]:
				h.box(0.05, row - 0.02, h.hz - z0, m, Vector3(h.dx + 0.025, y, s * (z0 + h.hz) * 0.5))
		y += row
		k += 1
	for xc: float in [h.bx, h.dx]:
		for sz: float in [-1.0, 1.0]:
			h.box(0.34, h.top + 0.05, 0.34, steel, Vector3(xc, (h.top + 0.05) * 0.5, sz * h.hz))
			h.box(0.06, h.top - 0.6, 0.06, black, Vector3(xc + (0.17 if xc > h.rm.x else -0.17), h.top * 0.5, sz * (h.hz + 0.1)))
	var wins := RanchHouse.windows(h.size, h.kc)
	for s: float in [-1.0, 1.0]:
		for x: float in _ribs_at(h, wins, s):
			h.box(0.2, h.top - 0.5, 0.1, steel, Vector3(x, 0.5 + (h.top - 0.5) * 0.5, s * (h.hz + 0.08)))
		h.box(h.rs.x, 0.1, 0.08, steel, Vector3(h.rm.x, 1.0, s * (h.hz + 0.07)))
	h.box(0.08, 0.1, h.rs.z, steel, Vector3(h.bx - 0.07, 1.0, 0))
	h.box(h.rs.x + 0.36, 0.3, h.rs.z + 0.36, steel, Vector3(h.rm.x, h.top - 0.15, 0))
	# The roof: standing-seam metal over the room and the porch (short at the back,
	# where the stack stands), the gable infill in planks, seams down each slope,
	# a steel ridge, gutters and fascia.
	var x0 := h.bx - 0.15
	var x1 := h.fx + 0.35
	var g := _gable(h, rise, oh, x0, x1, planks[1], h.mats.painted(h.col("roof"), 0.55, 0.55), steel, [h.bx + h.w * 0.5])
	var a: float = g[0]
	var ridge: float = g[1]
	var wid: float = g[2]
	var rib := h.mats.painted(h.col("rib"), 0.5, 0.6)
	var nseam := int((x1 - x0) / 0.55)
	for s: float in [-1.0, 1.0]:
		var d := Vector3(0, -sin(a), s * cos(a))
		var n := Vector3(0, cos(a), s * sin(a))
		for i in nseam + 1:
			var x := x0 + 0.05 + i * (x1 - x0 - 0.1) / nseam
			h.box(0.05, 0.07, wid, rib, Vector3(x, ridge, 0) + d * (wid * 0.5) + n * 0.19, Basis(Vector3.RIGHT, s * a))
		var eave := Vector3(0, ridge, 0) + d * wid
		h.box(x1 - x0, 0.2, 0.05, steel, Vector3((x0 + x1) * 0.5, eave.y - 0.02, eave.z + s * 0.02))
		h.cyl(0.08, x1 - x0, dark, Vector3((x0 + x1) * 0.5, eave.y - 0.12, eave.z + s * 0.1), AXIS_X)
		# A downpipe at the front corner, into the sand.
		_pipe(h, Vector3(h.fx + 0.25, eave.y - 0.12, eave.z + s * 0.1), Vector3(h.fx + 0.25, 0.0, eave.z + s * 0.1), 0.06, dark)
		for xe: float in [x0, x1]:
			h.box(0.06, 0.24, wid, steel, Vector3(xe, ridge, 0) + d * (wid * 0.5) + n * 0.1, Basis(Vector3.RIGHT, s * a))
	# The gables: plank courses stepping in toward the ridge, front and back.
	var t := 0.14
	while true:
		var half := h.hz * (1.0 - (t + 0.14) / rise) - 0.02
		if half < 0.25:
			break
		for x: float in [h.bx - 0.025, h.dx + 0.025]:
			h.box(0.05, row - 0.02, half * 2.0, planks[int(t / row) % 2], Vector3(x, h.top + t, 0))
		t += row
	# The porch: a plank deck in a steel channel, steel I-beam posts, a steel
	# truss under the roof's front, a pipe rail round it open in the middle.
	h.box(h.porch, 0.3, h.size.z, h.wood("deck"), Vector3((h.dx + h.fx) * 0.5, -0.06, 0))
	h.box(0.1, 0.32, h.size.z, dark, Vector3(h.fx - 0.05, -0.05, 0))
	var px := h.fx - 0.22
	for s: float in [-1.0, 1.0]:
		var pz := s * (h.hz - 0.22)
		h.box(0.08, h.top, 0.24, steel, Vector3(px, h.top * 0.5, pz))
		for e: float in [-1.0, 1.0]:
			h.box(0.24, h.top, 0.04, steel, Vector3(px, h.top * 0.5, pz + e * 0.1))
		h.box(0.36, 0.06, 0.36, black, Vector3(px, 0.05, pz))
	h.box(0.24, 0.26, h.size.z + 0.3, steel, Vector3(px, h.top - 0.1, 0))
	h.box(0.12, rise - 0.15, 0.12, steel, Vector3(px, h.top + (rise - 0.15) * 0.5, 0))
	for s: float in [-1.0, 1.0]:
		var dz := h.hz * 0.55
		var l := Vector2(dz, rise * 0.55).length()
		h.box(0.08, 0.1, l, steel, Vector3(px, h.top + rise * 0.3, s * dz * 0.5), Basis(Vector3.RIGHT, s * atan2(rise * 0.55, dz)))
	for s: float in [-1.0, 1.0]:
		var zf := h.hz - 0.22
		var z0 := 1.3
		h.cyl(0.04, zf - z0, steel, Vector3(px, 0.95, s * (z0 + zf) * 0.5), AXIS_Z)
		h.cyl(0.03, zf - z0, steel, Vector3(px, 0.5, s * (z0 + zf) * 0.5), AXIS_Z)
		h.cyl(0.04, h.porch - 0.22, steel, Vector3(h.dx + (h.porch - 0.22) * 0.5, 0.95, s * zf), AXIS_X)
		h.cyl(0.03, h.porch - 0.22, steel, Vector3(h.dx + (h.porch - 0.22) * 0.5, 0.5, s * zf), AXIS_X)
		h.cyl(0.04, 0.95, steel, Vector3(px, 0.475, s * z0), Basis.IDENTITY, 6)
	# The doorway: a steel frame, a door light over it, a caged lamp either side.
	for s: float in [-1.0, 1.0]:
		h.box(0.3, h.dh + 0.14, 0.2, steel, Vector3(h.dx + 0.1, (h.dh + 0.14) * 0.5, s * (h.dw * 0.5 + 0.1)))
		var lz := s * (h.dw * 0.5 + 0.55)
		h.box(0.2, 0.06, 0.06, black, Vector3(h.dx + 0.12, 2.05, lz))
		h.box(0.14, 0.22, 0.14, h.lit("core", 2.4), Vector3(h.dx + 0.3, 1.92, lz))
		for e: float in [-1.0, 1.0]:
			h.box(0.02, 0.26, 0.02, black, Vector3(h.dx + 0.3 + e * 0.08, 1.92, lz + 0.08))
			h.box(0.02, 0.26, 0.02, black, Vector3(h.dx + 0.3 + e * 0.08, 1.92, lz - 0.08))
		h.box(0.2, 0.04, 0.2, black, Vector3(h.dx + 0.3, 2.06, lz))
	h.box(0.32, 0.26, h.dw + 0.6, steel, Vector3(h.dx + 0.11, h.dh + 0.13, 0))
	h.box(0.04, 0.06, h.dw * 0.7, h.kit.door_glow if h.lived else h.dark(), Vector3(h.dx + 0.28, h.dh + 0.13, 0))
	if not h.lived:
		for i in 4:
			h.box(0.06, 0.22, h.dw + 0.5, h.kit.crate_woods[i % h.kit.crate_woods.size()],
				Vector3(h.dx + 0.27, 0.5 + i * 0.6, 0), Basis(Vector3.RIGHT, 0.06 * (i - 1.5)))
	# On the porch: a plank bench on steel legs, a rack of fuel canisters with lit
	# sight glasses, a steel drum.
	var bz := -2.4
	h.box(0.45, 0.07, 1.6, trim, Vector3(h.dx + 0.4, 0.48, bz))
	h.box(0.06, 0.42, 1.6, trim, Vector3(h.dx + 0.16, 0.78, bz))
	for e: float in [-0.7, 0.7]:
		h.box(0.4, 0.45, 0.06, black, Vector3(h.dx + 0.4, 0.225, bz + e))
	for i in 3:
		var cc := Vector3(h.dx + 0.35, 0, 2.05 + i * 0.42)
		h.cyl(0.18, 0.9, dark, cc + Vector3(0, 0.45, 0), Basis.IDENTITY, 10)
		h.cyl(0.19, 0.05, mark, cc + Vector3(0, 0.7, 0), Basis.IDENTITY, 10)
		h.box(0.04, 0.5, 0.06, h.lit("core", 2.0), cc + Vector3(0.17, 0.42, 0))
	h.box(0.5, 0.06, 1.3, black, Vector3(h.dx + 0.35, 0.93, 2.47))
	var bc := Vector3(h.dx + 0.45, 0, h.hz - 0.55)
	h.cyl(0.3, 0.9, h.mats.painted(h.col("drum"), 0.6, 0.4), bc + Vector3(0, 0.45, 0), Basis.IDENTITY, 10)
	for yb: float in [0.15, 0.75]:
		h.cyl(0.31, 0.05, black, bc + Vector3(0, yb, 0), Basis.IDENTITY, 10)
	# The stack up the back: a small refinery (the ranch's own, in miniature): a
	# black base, a tank, the quantonium core glowing in a steel cage, black bands
	# and a teal ring, a cap with a vent. A tank on cradles beside it, and pipes:
	# stack to tank, stack into the back wall, tank up the corner and along the
	# eave, out of the side wall into the sand, a vent through the roof.
	var st := _stack(h)
	var sc: Vector3 = st[0]
	var sh: float = st[1]
	h.cyl(0.7, 0.5, black, sc + Vector3(0, 0.15, 0), Basis.IDENTITY, 8)
	h.cyl(0.55, 1.3, steel, sc + Vector3(0, 1.05, 0), Basis.IDENTITY, 14)
	for yb: float in [0.55, 1.6]:
		h.cyl(0.57, 0.08, black, sc + Vector3(0, yb, 0), Basis.IDENTITY, 14)
	h.cyl(0.58, 0.1, mark, sc + Vector3(0, 1.1, 0), Basis.IDENTITY, 14)
	var c0 := 1.7
	var c1 := sh - 0.5
	h.cyl(0.24, c1 - c0, h.lit("core", 2.6), sc + Vector3(0, (c0 + c1) * 0.5, 0), Basis.IDENTITY, 10)
	for i in 6:
		var an := TAU * i / 6.0
		h.cyl(0.035, c1 - c0, steel, sc + Vector3(cos(an) * 0.36, (c0 + c1) * 0.5, sin(an) * 0.36), Basis.IDENTITY, 5)
	var yr := c0 + 0.6
	while yr < c1:
		h.cyl(0.4, 0.06, black, sc + Vector3(0, yr, 0), Basis.IDENTITY, 12)
		yr += 1.1
	h.cyl(0.42, 0.12, mark, sc + Vector3(0, c1 - 0.6, 0), Basis.IDENTITY, 12)
	h.cyl(0.5, 0.4, black, sc + Vector3(0, c1 + 0.2, 0), Basis.IDENTITY, 12)
	h.cyl(0.2, 0.35, steel, sc + Vector3(0, c1 + 0.55, 0), Basis.IDENTITY, 10)
	h.cyl(0.26, 0.05, black, sc + Vector3(0, c1 + 0.74, 0), Basis.IDENTITY, 10)
	var tk := _stack_tank(h)
	var tc: Vector3 = tk[0]
	var tl: float = tk[1]
	h.cyl(0.45, tl, steel, tc + Vector3(0, 0.75, 0), AXIS_Z, 14)
	for e: float in [-1.0, 1.0]:
		h.ball(0.45, steel, tc + Vector3(0, 0.75, e * tl * 0.5), 12)
		h.box(0.9, 0.35, 0.2, black, tc + Vector3(0, 0.17, e * tl * 0.3))
	h.cyl(0.47, 0.08, mark, tc + Vector3(0, 0.75, 0), AXIS_Z, 14)
	var flow := h.lit("core", 2.2)
	# Tank to stack, low.
	_pipe(h, tc + Vector3(0, 0.75, tl * 0.5 + 0.3), Vector3(sc.x, 0.75, sc.z - 0.55), 0.08, dark)
	# Stack into the back wall, twice, with flanges at the wall.
	for yp: float in [1.25, 2.4]:
		var from := Vector3(sc.x + 0.3, yp, sc.z + (0.25 if yp > 2.0 else -0.25))
		var to := Vector3(h.bx - 0.12, yp, from.z)
		_pipe(h, from, to, 0.09, steel)
		h.cyl(0.15, 0.06, black, to + Vector3(0.02, 0, 0), AXIS_X, 10)
	# The tank's far end up the back corner, round it and along the eave to the
	# front: a sight glass glowing in the run.
	var ez := -(h.hz + 0.28)
	var up0 := tc + Vector3(0, 0.75, -tl * 0.5 - 0.3)
	var corner := Vector3(h.bx - 0.28, up0.y, ez)
	_pipe(h, up0, Vector3(up0.x, up0.y, ez), 0.07, dark)
	_pipe(h, Vector3(up0.x, up0.y, ez), Vector3(up0.x, 3.35, ez), 0.07, dark)
	_pipe(h, Vector3(up0.x, 3.35, ez), Vector3(h.dx - 0.6, 3.35, ez), 0.07, dark)
	h.cyl(0.075, 0.9, flow, Vector3(h.rm.x + 1.5, 3.35, ez), AXIS_X, 8)
	for x: float in [corner.x - 0.3, h.rm.x - 2.0, h.rm.x + 3.0]:
		h.box(0.06, 0.2, 0.32, black, Vector3(x, 3.35, ez + 0.14))
	# Into the wall near the front, and down out of the side wall into the sand.
	_pipe(h, Vector3(h.dx - 0.6, 3.35, ez), Vector3(h.dx - 0.6, 3.35, -(h.hz + 0.05)), 0.07, dark)
	h.cyl(0.12, 0.05, black, Vector3(h.dx - 0.6, 3.35, -(h.hz + 0.07)), AXIS_Z, 10)
	var out_x := h.rm.x - 1.0
	_pipe(h, Vector3(out_x, 0.7, -(h.hz + 0.05)), Vector3(out_x, 0.7, -(h.hz + 0.6)), 0.1, steel)
	_pipe(h, Vector3(out_x, 0.7, -(h.hz + 0.6)), Vector3(out_x, -0.3, -(h.hz + 0.6)), 0.1, steel)
	h.cyl(0.17, 0.06, black, Vector3(out_x, 0.7, -(h.hz + 0.1)), AXIS_Z, 10)
	h.cyl(0.2, 0.08, black, Vector3(out_x, 0.04, -(h.hz + 0.6)), Basis.IDENTITY, 10)
	# A vent pipe through the roof over the kitchen.
	var vx := h.rm.x + 0.8
	var vz := -h.hz * 0.45
	var roof_y := h.top + rise * (1.0 - absf(vz) / h.hz)
	h.cyl(0.09, 1.1, steel, Vector3(vx, roof_y + 0.4, vz), Basis.IDENTITY, 8)
	h.cyl(0.18, 0.08, black, Vector3(vx, roof_y + 0.05, vz), Basis.IDENTITY, 10)
	h.cyl(0.16, 0.1, black, Vector3(vx, roof_y + 1.0, vz), Basis.IDENTITY, 10)
	# The windows: a steel frame, a lit pane with a cross bar, a steel visor,
	# plank shutters open either side and a steel flower box (boarded over on the
	# wreck).
	for wd in wins:
		var fr := _wall_fr(wd[0], wd[1], 1.7)
		h.at(fr, h.kit.box(0.16, 1.12, 1.54), steel, Vector3(0.14, 0, 0))
		h.at(fr, h.kit.box(0.04, 0.9, 1.3), h.lamp(), Vector3(0.23, 0, 0))
		h.at(fr, h.kit.box(0.05, 0.9, 0.06), black, Vector3(0.25, 0, 0))
		h.at(fr, h.kit.box(0.05, 0.06, 1.3), black, Vector3(0.25, 0, 0))
		h.at(fr, h.kit.box(0.45, 0.06, 1.7), steel, Vector3(0.3, 0.68, 0), Basis(Vector3.BACK, -0.25))
		for e: float in [-1.0, 1.0]:
			h.at(fr, h.kit.box(0.05, 1.05, 0.6), h.wood("shutter"), Vector3(0.24, 0, e * 1.08))
			for yb: float in [-0.3, 0.3]:
				h.at(fr, h.kit.box(0.03, 0.06, 0.62), black, Vector3(0.27, yb, e * 1.08))
		h.at(fr, h.kit.box(0.26, 0.2, 1.3), dark, Vector3(0.3, -0.68, 0))
		if h.lived:
			var fl: Array = h.cols.get("flowers", ["#c8432e"])
			for i in 6:
				var m: Material = h.flat("foliage", 0.85) if i % 2 == 1 else h.mats.flat(Color(str(fl[(i / 2) % fl.size()])), 0.7)
				h.at(fr, h.kit.ball(0.1, 0.18, false, 6), m, Vector3(0.32, -0.52, -0.5 + i * 0.2))
		else:
			for e: float in [-1.0, 1.0]:
				h.at(fr, h.kit.box(0.04, 0.16, 1.62), h.kit.crate_woods[0], Vector3(0.3, 0, 0), Basis(Vector3.RIGHT, e * 0.5))


## The x of each steel rib down long wall `side`, clear of its windows.
static func _ribs_at(h: H, wins: Array, side: float) -> Array:
	var out: Array = []
	for x: float in [h.rm.x - h.rs.x * 0.3, h.rm.x - h.rs.x * 0.1, h.rm.x + h.rs.x * 0.1, h.rm.x + h.rs.x * 0.3]:
		var clear := true
		for wd in wins:
			if float(wd[1]) == side and absf((wd[0] as Vector3).x - x) < 1.45:
				clear = false
		if clear:
			out.append(x)
	return out


## A straight pipe from `a` to `b`, `r` round, a collar at each end.
static func _pipe(h: H, a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return
	var y := d / l
	var x := y.cross(Vector3.UP) if absf(y.y) < 0.98 else y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y)
	h.kit.part(h.kit.cyl(r, r, l, 8), mat, (a + b) * 0.5, Basis(x, y, z))
	for p: Vector3 in [a, b]:
		h.ball(r * 1.15, mat, p, 8)


## The bungalow's stack: [foot middle, height] behind the back wall.
static func _stack(h: H) -> Array:
	var rise := float(h.lk.get("roof", {}).get("rise", 1.9))
	return [Vector3(h.bx - 0.75, 0, 0.0), h.top + rise + 1.4]


## The tank beside it: [foot middle, length (along z)].
static func _stack_tank(h: H) -> Array:
	return [Vector3(h.bx - 0.7, 0, -2.3), 1.8]


# ------------------------------------------------------------------ the casa

static func _casa(h: H) -> void:
	var roof: Dictionary = h.lk.get("roof", {})
	var rise := float(roof.get("rise", 1.2))
	var oh := float(roof.get("overhang", 0.55))
	var stone := h.stone()
	var stucco := h.plaster("stucco")
	var iron := h.flat("iron", 0.8, 0.3)
	var beam := h.wood("beam")
	# A stucco plinth, stone walls, stucco quoins up every corner and a cornice
	# under the eaves.
	_footing(h, stucco, 0.5, 0.08)
	_shell(h, stone)
	for xc: float in [h.bx, h.dx]:
		var sx := 1.0 if xc > h.rm.x else -1.0
		for sz: float in [-1.0, 1.0]:
			for i in 7:
				var lx := 0.7 if i % 2 == 0 else 0.42
				var lz := 0.42 if i % 2 == 0 else 0.7
				var x0 := xc - sx * lx
				var x1 := xc + sx * 0.05
				var z0 := sz * h.hz - sz * lz
				var z1 := sz * h.hz + sz * 0.05
				h.box(absf(x1 - x0), 0.38, absf(z1 - z0), stucco, Vector3((x0 + x1) * 0.5, 0.75 + i * 0.44, (z0 + z1) * 0.5))
	h.box(h.rs.x + 0.3, 0.24, h.rs.z + 0.3, stucco, Vector3(h.rm.x, h.top - 0.1, 0))
	# The roof over the room: the attic in stone, slabs, terracotta barrel tiles in
	# two tones down each slope, a ridge of them, rafter ends under the eaves.
	var x0 := h.bx - oh
	var x1 := h.dx + oh
	var g := _gable(h, rise, oh, x0, x1, stone, h.flat("terracotta_dark", 0.9), h.flat("terracotta_dark", 0.85),
		[h.bx + h.w * 0.5, h.dx - h.w * 0.5], 0.14)
	var a: float = g[0]
	var ridge: float = g[1]
	var wid: float = g[2]
	var tiles := [h.flat("terracotta", 0.8), h.flat("terracotta_light", 0.8)]
	var pitch := 0.3
	var n := int((x1 - x0) / pitch)
	for s: float in [-1.0, 1.0]:
		var d := Vector3(0, -sin(a), s * cos(a))
		var nn := Vector3(0, cos(a), s * sin(a))
		var bas := Basis(Vector3.RIGHT, s * a) * AXIS_Z
		for i in n:
			var x := x0 + (float(i) + 0.5) * (x1 - x0) / n
			h.kit.part(h.kit.cyl(0.085, 0.085, wid, 6), tiles[(i + (0 if s > 0 else 1)) % 2],
				Vector3(x, ridge, 0) + d * (wid * 0.5) + nn * 0.2, bas)
		for i in int(h.rs.x / 1.1) + 1:
			var x := h.bx + 0.3 + i * 1.1
			if x > h.dx - 0.2:
				break
			var e := Vector3(x, h.top - 0.22, s * (h.hz + oh * 0.5 + 0.05))
			h.box(0.14, 0.16, oh + 0.1, beam, e)
	h.kit.part(h.kit.cyl(0.15, 0.15, x1 - x0 + 0.1, 8), tiles[0], Vector3((x0 + x1) * 0.5, ridge + 0.22, 0), AXIS_X)
	# A round window in each gable.
	for e: float in [-1.0, 1.0]:
		var gx := h.dx if e > 0.0 else h.bx
		var fr := Transform3D(Basis(Vector3.UP, 0.0 if e > 0.0 else PI), Vector3(gx, h.top + rise * 0.36, 0))
		h.at(fr, h.kit.cyl(0.4, 0.4, 0.12, 14), stucco, Vector3(0.06, 0, 0), AXIS_X)
		h.at(fr, h.kit.cyl(0.29, 0.29, 0.06, 14), h.lamp(), Vector3(0.11, 0, 0), AXIS_X)
		h.at(fr, h.kit.box(0.03, 0.58, 0.04), iron, Vector3(0.15, 0, 0))
		h.at(fr, h.kit.box(0.03, 0.04, 0.58), iron, Vector3(0.15, 0, 0))
	# The round windows down the walls: a stucco ring, a lit disc, an iron cross,
	# a keystone; boarded on the wreck.
	for wd in RanchHouse.windows(h.size, h.kc):
		var fr := _wall_fr(wd[0], wd[1], 1.75)
		h.at(fr, h.kit.cyl(0.62, 0.62, 0.14, 18), stucco, Vector3(0.08, 0, 0), AXIS_X)
		h.at(fr, h.kit.cyl(0.48, 0.48, 0.06, 18), h.lamp(), Vector3(0.14, 0, 0), AXIS_X)
		h.at(fr, h.kit.box(0.03, 0.96, 0.05), iron, Vector3(0.18, 0, 0))
		h.at(fr, h.kit.box(0.03, 0.05, 0.96), iron, Vector3(0.18, 0, 0))
		h.at(fr, h.kit.box(0.2, 0.24, 0.22), stucco, Vector3(0.1, 0.68, 0))
		if not h.lived:
			for e: float in [-1.0, 1.0]:
				h.at(fr, h.kit.box(0.04, 0.15, 1.3), h.kit.crate_woods[1], Vector3(0.22, 0, 0), Basis(Vector3.RIGHT, e * 0.6))
	# The arched doorway in stucco, iron lanterns either side.
	h.kit.part(h.kit.arch(h.dw * 0.5, h.dw * 0.5 + 0.34, 0.36), stucco, Vector3(h.dx + 0.1, h.dh - h.dw * 0.5, 0))
	for s: float in [-1.0, 1.0]:
		h.box(0.36, h.dh - h.dw * 0.5, 0.34, stucco, Vector3(h.dx + 0.1, (h.dh - h.dw * 0.5) * 0.5, s * (h.dw * 0.5 + 0.17)))
		var lz := s * (h.dw * 0.5 + 0.75)
		h.box(0.3, 0.05, 0.05, iron, Vector3(h.dx + 0.15, 2.25, lz))
		h.box(0.16, 0.26, 0.16, h.lit("lantern", 2.4), Vector3(h.dx + 0.3, 2.05, lz))
		h.box(0.22, 0.06, 0.22, iron, Vector3(h.dx + 0.3, 2.21, lz))
	if not h.lived:
		for i in 4:
			h.box(0.06, 0.22, h.dw + 0.4, h.kit.crate_woods[i % h.kit.crate_woods.size()],
				Vector3(h.dx + 0.26, 0.5 + i * 0.55, 0), Basis(Vector3.RIGHT, 0.07 * (i - 1.5)))
	# The patio: terracotta tiles in a stucco kerb, a bench against the wall.
	h.box(h.porch, 0.2, h.size.z, h.station("tile", "patio"), Vector3((h.dx + h.fx) * 0.5, -0.04, 0))
	h.box(0.16, 0.24, h.size.z, stucco, Vector3(h.fx - 0.08, -0.02, 0))
	h.box(0.5, 0.42, 1.6, stucco, Vector3(h.dx + 0.3, 0.21, -2.7))
	h.box(0.56, 0.06, 1.66, h.station("tile", "patio"), Vector3(h.dx + 0.3, 0.45, -2.7))
	# The pergola: stucco posts, a beam across their tops, joists back to a ledger
	# on the wall.
	for p: Vector3 in _pergola_posts(h):
		h.box(0.28, 2.9, 0.28, stucco, p + Vector3(0, 1.45, 0))
		h.box(0.38, 0.12, 0.38, stucco, p + Vector3(0, 2.92, 0))
	var by := 3.05
	var bxp := h.fx - 0.2
	h.box(0.22, 0.26, h.size.z + 0.5, beam, Vector3(bxp, by, 0))
	h.box(0.14, 0.2, h.size.z, beam, Vector3(h.dx + 0.07, by + 0.1, 0))
	var joists: Array = []
	for i in 7:
		joists.append(-h.hz + 0.4 + i * (h.size.z - 0.8) / 6.0)
	for z: float in joists:
		h.box(h.porch + 0.3, 0.16, 0.1, beam, Vector3((h.dx + h.fx + 0.3) * 0.5, by + 0.21, z))
	# Pots by the door and at the front, a vine climbing the wall by the patio.
	for s: float in [-1.0, 1.0]:
		_pot(h, Vector3(h.dx + 0.45, 0.1, s * 1.55), 0.3, 0.6)
		_pot(h, Vector3(h.fx - 0.55, 0.1, s * (h.hz - 0.75)), 0.26, 0.5)
	if h.lived:
		var vine := [h.flat("foliage", 0.85), h.flat("blossom", 0.7), h.flat("foliage_light", 0.85)]
		for i in 14:
			var u := float(i) / 13.0
			var p := Vector3(h.dx - 0.4 - u * 1.6 - 0.2 * sin(i * 2.1), 0.6 + u * 2.8 + 0.25 * cos(i * 1.7), h.hz + 0.12)
			h.ball(0.22 + 0.08 * sin(i * 1.3), vine[i % 3], p, 6)
	# String lights: zigzag across the pergola, and scalloped along both eaves.
	if not h.lived:
		return
	var cable := h.flat("cable", 0.7)
	var ey := maxf(by + 0.05, _string_ends_y(LIGHT_SAG))
	for i in joists.size() - 1:
		var za: float = joists[i]
		var zb: float = joists[i + 1]
		var near := Vector3(h.dx + 0.15, ey, za if i % 2 == 0 else zb)
		var far := Vector3(bxp - 0.05, ey, zb if i % 2 == 0 else za)
		_string(h, near, far, LIGHT_SAG, 8, cable)
	for s: float in [-1.0, 1.0]:
		var ez := s * (h.hz + oh - 0.08)
		var eyy := h.top - 0.24
		var xs: Array = []
		var x := h.bx + 0.3
		while x < h.dx:
			xs.append(x)
			x += 2.2
		xs.append(h.dx + oh * 0.5)
		for i in xs.size() - 1:
			_string(h, Vector3(xs[i], eyy, ez), Vector3(xs[i + 1], eyy, ez), 0.3, 6, cable)


static func _pergola_posts(h: H) -> Array:
	var px := h.fx - 0.2
	return [Vector3(px, 0, -(h.hz - 0.2)), Vector3(px, 0, -1.6), Vector3(px, 0, 1.6), Vector3(px, 0, h.hz - 0.2)]


# ------------------------------------------------------------------ the noir hab

static func _noir(h: H) -> void:
	var roof: Dictionary = h.lk.get("roof", {})
	var slab := float(roof.get("slab", 0.35))
	var oh := float(roof.get("overhang", 0.6))
	var hull := h.station("wall", "hull")         # the station's wall panels (its hull finish paints windows)
	var trim := h.station("trim", "trim")
	var neon_a := h.lit("neon_a", 3.0)
	var neon_b := h.lit("neon_b", 3.0)
	var cable := h.flat("cable", 0.6, 0.4)
	# A raised skirt round the room with a cyan underglow, the shell in hull
	# plate, pilasters at the corners with neon down them, a band round the top.
	_footing(h, trim, 0.375, 0.15)
	for s: float in [-1.0, 1.0]:
		h.box(h.rs.x + 0.2, 0.05, 0.04, neon_b, Vector3(h.rm.x, 0.05, s * (h.hz + 0.17)))
	h.box(0.04, 0.05, h.rs.z + 0.2, neon_b, Vector3(h.bx - 0.17, 0.05, 0))
	_shell(h, hull)
	for xc: float in [h.bx, h.dx]:
		for sz: float in [-1.0, 1.0]:
			h.box(0.42, h.top + 0.1, 0.42, trim, Vector3(xc, (h.top + 0.1) * 0.5, sz * h.hz))
			h.box(0.04, h.top - 0.8, 0.06, neon_a, Vector3(xc, 0.5 + (h.top - 0.8) * 0.5, sz * (h.hz + 0.22)))
	h.box(h.rs.x + 0.14, 0.18, h.rs.z + 0.14, trim, Vector3(h.rm.x, 3.0, 0))
	# The roof: a flat slab over the room and out over the landing, neon on its
	# edges, a light panel under the canopy.
	var rx0 := h.bx - oh
	var rx1 := h.fx + 0.2
	var rz := h.hz + oh
	h.box(rx1 - rx0, slab, rz * 2.0, trim, Vector3((rx0 + rx1) * 0.5, h.top + slab * 0.5, 0))
	h.box(0.05, 0.06, rz * 2.0, neon_a, Vector3(rx1 + 0.03, h.top + slab * 0.5, 0))
	for s: float in [-1.0, 1.0]:
		h.box(rx1 - rx0, 0.06, 0.05, neon_b, Vector3((rx0 + rx1) * 0.5, h.top + slab * 0.5, s * (rz + 0.03)))
	h.box(h.porch - 0.4, 0.03, 2.4, h.lit("slit", 2.2), Vector3((h.dx + h.fx) * 0.5, h.top - 0.02, 0))
	# On the roof: a module with a lit slit, a mast with a beacon, a dish, vents.
	var m := _noir_module(h)
	var mc: Vector3 = m[0] + Vector3(0, h.top + slab, 0)
	var ms: Vector3 = m[1]
	h.box(ms.x, ms.y, ms.z, hull, mc + Vector3(0, ms.y * 0.5, 0))
	h.box(ms.x + 0.1, 0.1, ms.z + 0.1, trim, mc + Vector3(0, ms.y + 0.05, 0))
	h.box(0.05, 0.2, ms.z - 1.0, neon_b, mc + Vector3(ms.x * 0.5 + 0.03, ms.y * 0.6, 0))
	var mast := mc + Vector3(-ms.x * 0.5 + 0.5, ms.y, -ms.z * 0.5 + 0.5)
	h.kit.part(h.kit.cyl(0.04, 0.07, 2.6, 6), h.kit.metal, mast + Vector3(0, 1.3, 0))
	h.box(0.5, 0.04, 0.04, h.kit.metal, mast + Vector3(0, 1.9, 0))
	h.ball(0.08, h.lit("neon_a", 3.5), mast + Vector3(0, 2.66, 0), 6)
	h.kit.part(h.kit.ball(0.42, 0.21, true, 12), h.kit.metal, mc + Vector3(0.6, ms.y + 0.3, ms.z * 0.5 - 0.7),
		Basis(Vector3.BACK, deg_to_rad(120)))
	for v: Vector3 in _noir_vents(h):
		var vc := v + Vector3(0, h.top + slab, 0)
		h.box(1.2, 0.7, 1.0, trim, vc + Vector3(0, 0.35, 0))
		h.cyl(0.36, 0.05, cable, vc + Vector3(0, 0.71, 0), Basis.IDENTITY, 12)
	_noir_rooftop(h, slab, mc, ms)
	_noir_runners(h, slab, oh, mc, ms)
	# Slit windows: a frame, a lit slit and a brow over it, runner lines above
	# and below.
	for wd in RanchHouse.windows(h.size, h.kc):
		var fr := _wall_fr(wd[0], wd[1], 2.15)
		h.at(fr, h.kit.box(0.12, 0.46, 2.6), trim, Vector3(0.08, 0, 0))
		for e: float in [-1.0, 1.0]:
			h.at(fr, h.kit.box(0.03, 0.025, 2.62), neon_b, Vector3(0.15, e * 0.235, 0))
		h.at(fr, h.kit.box(0.04, 0.24, 2.4), h.lit("slit", 2.4), Vector3(0.15, 0, 0))
		h.at(fr, h.kit.box(0.34, 0.05, 2.8), trim, Vector3(0.2, 0.27, 0), Basis(Vector3.BACK, -0.2))
	# The doorway: a heavy frame with neon in its jambs, a lit sign over it, a
	# locked station door on the wreck.
	for s: float in [-1.0, 1.0]:
		h.box(0.26, h.dh + 0.24, 0.26, trim, Vector3(h.dx + 0.08, (h.dh + 0.24) * 0.5, s * (h.dw * 0.5 + 0.13)))
		h.box(0.03, h.dh - 0.1, 0.05, neon_b, Vector3(h.dx + 0.22, (h.dh - 0.1) * 0.5 + 0.05, s * (h.dw * 0.5 + 0.03)))
	h.box(0.26, 0.24, h.dw + 0.52, trim, Vector3(h.dx + 0.08, h.dh + 0.12, 0))
	h.box(0.06, 0.62, 2.3, h.flat("sign_dark", 0.4, 0.3), Vector3(h.dx + 0.05, h.dh + 0.68, 0))
	for i in 5:
		h.box(0.03, 0.3, 0.26, neon_a, Vector3(h.dx + 0.1, h.dh + 0.72, -0.8 + i * 0.4))
	h.box(0.03, 0.04, 2.1, neon_b, Vector3(h.dx + 0.1, h.dh + 0.45, 0))
	if not h.lived:
		h.kit.door(TownBuildings.on_wall(h.dx + 0.02, 0, 0), h.dw / 1.5, false, true)
	# A tall sign down the long wall, between its windows.
	var sz := h.hz + 0.1
	var sxp := -1.6
	h.box(0.9, 2.0, 0.08, h.flat("sign_dark", 0.4, 0.3), Vector3(sxp, 2.3, sz))
	for i in 4:
		h.box(0.5, 0.3, 0.03, neon_a if i % 2 == 0 else h.lit("amber", 2.6), Vector3(sxp, 1.6 + i * 0.45, sz + 0.06))
	for e: float in [-1.0, 1.0]:
		h.box(0.03, 2.0, 0.03, neon_b, Vector3(sxp + e * 0.46, 2.3, sz + 0.06))
	# Pipes up the other wall, a junction box, an air unit.
	var pz := -(h.hz + 0.08)
	for i in 3:
		h.cyl(0.05, h.top + slab, cable, Vector3(-1.0 + i * 0.15, (h.top + slab) * 0.5, pz), Basis.IDENTITY, 6)
	h.box(0.5, 0.6, 0.16, trim, Vector3(-0.85, 1.5, pz - 0.05))
	h.box(0.9, 0.6, 0.5, trim, Vector3(-2.8, 2.7, -(h.hz + 0.25)))
	h.cyl(0.24, 0.04, cable, Vector3(-2.8, 2.7, -(h.hz + 0.51)), AXIS_Z, 12)
	# The landing: a grated deck with a hazard edge, columns with neon under the
	# canopy, a terminal by the door.
	h.box(h.porch, 0.2, h.size.z, h.station("grate", "deck"), Vector3((h.dx + h.fx) * 0.5, 0.0, 0))
	h.box(0.3, 0.21, h.size.z, h.station("hazard", "hazard"), Vector3(h.fx - 0.15, 0.0, 0))
	for s: float in [-1.0, 1.0]:
		var c := Vector3(h.fx - 0.25, 0, s * (h.hz - 0.25))
		h.box(0.26, h.top, 0.26, trim, c + Vector3(0, h.top * 0.5, 0))
		h.box(0.03, h.top - 0.6, 0.05, neon_a, c + Vector3(0.145, h.top * 0.5, 0))
	var tc := Vector3(h.dx + 0.3, 0, -1.9)
	h.box(0.5, 1.2, 0.4, trim, tc + Vector3(0, 0.6, 0))
	h.box(0.03, 0.36, 0.3, h.station("screen", "screen") if h.lived else h.dark(), tc + Vector3(0.26, 0.95, 0))


## What sticks up off the noir's roof besides the module: a lattice mast with
## beacons, whip antennas, a big dish on a pedestal and a small one, a yagi
## array, heat-sink fins, sensor domes on the canopy's corners, a cable run.
static func _noir_rooftop(h: H, slab: float, mc: Vector3, ms: Vector3) -> void:
	var metal: Material = h.kit.metal
	var trim := h.station("trim", "trim")
	var red := h.lit("beacon", 3.5)
	var tip := h.lit("neon_b", 3.0)
	var ry := h.top + slab
	# The lattice mast at the back corner: four legs leaning in, cross bars,
	# a beacon half way and one on top.
	var lm := _noir_lattice(h)
	var base: Vector3 = lm[0] + Vector3(0, ry, 0)
	var tall: float = lm[1]
	var foot := 0.45
	var top_w := 0.1
	for cx: float in [-1.0, 1.0]:
		for cz: float in [-1.0, 1.0]:
			_rod(h, base + Vector3(cx * foot, 0, cz * foot), base + Vector3(cx * top_w, tall, cz * top_w), 0.03, metal)
	var yb := 0.5
	while yb < tall - 0.3:
		var w := lerpf(foot, top_w, yb / tall)
		for e: float in [-1.0, 1.0]:
			h.box(w * 2.0, 0.03, 0.03, metal, base + Vector3(0, yb, e * w))
			h.box(0.03, 0.03, w * 2.0, metal, base + Vector3(e * w, yb, 0))
		yb += 0.7
	h.box(foot * 2.4, 0.12, foot * 2.4, trim, base + Vector3(0, 0.06, 0))
	h.cyl(0.02, 1.2, metal, base + Vector3(0, tall + 0.6, 0), Basis.IDENTITY, 5)
	h.ball(0.09, red, base + Vector3(0, tall + 1.24, 0), 6)
	h.ball(0.07, red, base + Vector3(lerpf(foot, top_w, 0.5) + 0.05, tall * 0.5, 0), 6)
	# Whips on the module, each with a lit tip.
	var mtop := mc + Vector3(0, ms.y + 0.1, 0)
	for i in 3:
		var p := mtop + Vector3(ms.x * 0.5 - 0.4 - i * 0.35, 0, -ms.z * 0.5 + 0.35)
		var hh := 1.6 + i * 0.7
		h.cyl(0.015, hh, metal, p + Vector3(0, hh * 0.5, 0), Basis.IDENTITY, 4)
		h.box(0.08, 0.06, 0.08, trim, p + Vector3(0, 0.03, 0))
		h.ball(0.035, tip, p + Vector3(0, hh, 0), 5)
	# A big dish on a pedestal on the main roof, a small one on the module.
	var dp := Vector3(h.dx - 3.6, ry, 0.2)
	h.cyl(0.12, 0.9, trim, dp + Vector3(0, 0.45, 0), Basis.IDENTITY, 8)
	h.box(0.5, 0.12, 0.5, trim, dp + Vector3(0, 0.06, 0))
	h.kit.part(h.kit.ball(0.75, 0.32, true, 14), metal, dp + Vector3(0.15, 1.15, 0), Basis(Vector3.BACK, deg_to_rad(125)))
	_rod(h, dp + Vector3(0.15, 1.15, 0), dp + Vector3(0.75, 1.6, 0), 0.02, metal)
	h.ball(0.05, tip, dp + Vector3(0.75, 1.6, 0), 5)
	# A yagi array: a boom on a pole, its rods across.
	var yp := mtop + Vector3(-ms.x * 0.5 + 0.6, 0, ms.z * 0.5 - 0.5)
	h.cyl(0.03, 1.4, metal, yp + Vector3(0, 0.7, 0), Basis.IDENTITY, 5)
	h.box(1.6, 0.04, 0.04, metal, yp + Vector3(0, 1.4, 0))
	for i in 6:
		h.box(0.03, 0.03, 0.7 - i * 0.07, metal, yp + Vector3(-0.7 + i * 0.28, 1.4, 0))
	# Heat-sink fins behind the canopy, sensor domes on its front corners.
	for i in 7:
		h.box(0.04, 0.5, 1.4, trim, Vector3(h.dx - 0.9 - i * 0.14, ry + 0.25, -1.9))
	h.box(1.1, 0.06, 1.5, h.lit("neon_a", 2.0), Vector3(h.dx - 1.32, ry + 0.03, -1.9))
	for s: float in [-1.0, 1.0]:
		var sp := Vector3(h.fx - 0.3, ry, s * (h.hz + 0.2))
		h.kit.part(h.kit.ball(0.18, 0.18, true, 10), h.flat("glass_dark", 0.2, 0.4), sp)
		h.ball(0.04, red, sp + Vector3(0, 0.16, 0), 5)
	# A cable run from the module's side down to the dish.
	_rod(h, mc + Vector3(ms.x * 0.5, ms.y * 0.3, 0.6), dp + Vector3(0, 0.8, 0), 0.025, h.flat("cable", 0.6, 0.4))


## Runner lights along the noir's trim: the plinth's top edge, the band round
## the walls (top and bottom), the canopy's underside, the module's top edge,
## the vents, and a row of amber dots along the landing's hazard edge.
static func _noir_runners(h: H, slab: float, oh: float, mc: Vector3, ms: Vector3) -> void:
	var a := h.lit("neon_a", 2.6)
	var b := h.lit("neon_b", 2.6)
	var amber := h.lit("amber", 2.6)
	var t := 0.03
	for s: float in [-1.0, 1.0]:
		h.box(h.rs.x + 0.3, t, t, b, Vector3(h.rm.x, 0.39, s * (h.hz + 0.16)))
		for yb: float in [2.9, 3.1]:
			h.box(h.rs.x + 0.14, t, t, a, Vector3(h.rm.x, yb, s * (h.hz + 0.08)))
	h.box(t, t, h.rs.z + 0.3, b, Vector3(h.bx - 0.16, 0.39, 0))
	for yb: float in [2.9, 3.1]:
		h.box(t, t, h.rs.z + 0.14, a, Vector3(h.bx - 0.08, yb, 0))
		for s: float in [-1.0, 1.0]:
			h.box(t, t, h.hz - h.dw * 0.5 - 0.3, a, Vector3(h.dx + 0.08, yb, s * (h.hz + h.dw * 0.5 + 0.3) * 0.5))
	# The canopy's underside: a line along its front and down both sides.
	var uy := h.top - 0.03
	var rz := h.hz + oh
	h.box(t, t, rz * 2.0 - 0.2, b, Vector3(h.fx + 0.1, uy, 0))
	for s: float in [-1.0, 1.0]:
		h.box(h.size.x + oh, t, t, b, Vector3(h.fx - (h.size.x + oh) * 0.5 + 0.1, uy, s * (rz - 0.1)))
	# Amber dots round the roof's top edge.
	var x := h.bx - oh + 0.3
	while x < h.fx + 0.1:
		for s: float in [-1.0, 1.0]:
			h.box(0.08, 0.04, 0.08, amber, Vector3(x, h.top + slab + 0.02, s * (rz - 0.12)))
		x += 0.8
	# The module's top edge and the vents' status lights.
	for s: float in [-1.0, 1.0]:
		h.box(ms.x + 0.12, t, t, a, mc + Vector3(0, ms.y + 0.02, s * (ms.z * 0.5 + 0.06)))
		h.box(t, t, ms.z + 0.12, a, mc + Vector3(s * (ms.x * 0.5 + 0.06), ms.y + 0.02, 0))
	for v: Vector3 in _noir_vents(h):
		h.box(0.04, 0.08, 0.6, b, v + Vector3(0.62, h.top + slab + 0.45, 0))
	# Amber dots along the landing's hazard edge.
	var z := -h.hz + 0.4
	while z < h.hz - 0.3:
		h.box(0.06, 0.03, 0.1, amber, Vector3(h.fx - 0.02, 0.115, z))
		z += 0.6


static func _noir_lattice(h: H) -> Array:
	return [Vector3(h.bx + 0.9, 0, h.hz - 0.9), 4.2]


## A thin rod from `a` to `b`.
static func _rod(h: H, a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return
	var y := d / l
	var x := y.cross(Vector3.UP) if absf(y.y) < 0.98 else y.cross(Vector3.RIGHT)
	x = x.normalized()
	h.kit.part(h.kit.cyl(r, r, l, 5), mat, (a + b) * 0.5, Basis(x, y, x.cross(y)))


## The noir's rooftop module: [foot middle on the roof (y 0), size].
static func _noir_module(h: H) -> Array:
	return [Vector3(h.bx + 3.0, 0, 0), Vector3(4.8, 1.3, 4.4)]


static func _noir_vents(h: H) -> Array:
	return [Vector3(h.dx - 2.0, 0, -2.4), Vector3(h.dx - 2.0, 0, 2.4)]


# ------------------------------------------------------------------ the lookout house

## The Lookout House's spiral (from the look's "stair"): { c (its middle on the
## floor, house frame), r (its outer radius, clear of the walls), rc (its column),
## rise (metres a turn), th0 and th1 (its foot's and top's angles, unwrapped:
## 0 out the door, +90 degrees across), turret (the lookout's height over the
## roof), n (its pieces), hole (the stairwell cut in the ceiling and roof, x and
## z) }, or {} for a style with none.
static func stair_of(h: H) -> Dictionary:
	var sd: Dictionary = h.lk.get("stair", {})
	if sd.is_empty():
		return {}
	var at: Array = sd.get("at", [1.2, 2.5])
	var c: Vector3 = RanchHouse.studio_xf(h.size, h.kc) * Vector3(float(at[0]), 0, float(at[1]))
	var r := float(sd.get("r", 1.2)) - 0.03
	var turns := float(sd.get("turns", 1.75))
	var rise := h.top / turns
	var th0 := deg_to_rad(float(sd.get("foot_deg", 180.0)))
	var th1 := th0 + TAU * turns
	var hr := r + 0.08
	var inner := Rect2(h.bx + h.w, -h.hz + h.w, h.rs.x - 2.0 * h.w, h.size.z - 2.0 * h.w)
	var hole := Rect2(c.x - hr, c.z - hr, hr * 2.0, hr * 2.0).intersection(inner)
	return { "c": c, "r": r, "rc": float(sd.get("core", 0.15)), "rise": rise, "th0": th0, "th1": th1,
		"turret": float(sd.get("turret", 2.6)), "n": int(ceil(turns * float(sd.get("per_turn", 24)))), "hole": hole }


## Rect `a` less rect `b` (inside it), as up to four rects.
static func _rect_minus(a: Rect2, b: Rect2) -> Array:
	var out: Array = []
	if b.position.x > a.position.x:
		out.append(Rect2(a.position.x, a.position.y, b.position.x - a.position.x, a.size.y))
	if b.end.x < a.end.x:
		out.append(Rect2(b.end.x, a.position.y, a.end.x - b.end.x, a.size.y))
	var x0 := maxf(a.position.x, b.position.x)
	var x1 := minf(a.end.x, b.end.x)
	if b.position.y > a.position.y:
		out.append(Rect2(x0, a.position.y, x1 - x0, b.position.y - a.position.y))
	if b.end.y < a.end.y:
		out.append(Rect2(x0, b.end.y, x1 - x0, a.end.y - b.end.y))
	return out.filter(func(r): return (r as Rect2).size.x > 0.01 and (r as Rect2).size.y > 0.01)


## The room's roof with the stairwell cut out: [[size, foot middle]] (house frame).
static func roof_parts(h: H, st: Dictionary) -> Array:
	var inner := Rect2(h.bx + h.w, -h.hz + h.w, h.rs.x - 2.0 * h.w, h.size.z - 2.0 * h.w)
	var out: Array = []
	for r: Rect2 in _rect_minus(inner, st.hole):
		out.append([Vector3(r.size.x, h.w, r.size.y), Vector3(r.get_center().x, h.top - h.w, r.get_center().y)])
	return out


## The spiral's pieces: [{ size, center (the box's own middle), basis }] in the
## house frame. Each a slab tilted up the turn, as wide as the ramp, as long as
## its outer edge (so the pieces meet there and overlap inside), its top the
## walking surface at its middle. Drawn and collided the same.
static func ramp_boxes(st: Dictionary) -> Array:
	var out: Array = []
	var c: Vector3 = st.c
	var r: float = st.r
	var rc: float = st.rc
	var th0: float = st.th0
	var th1: float = st.th1
	var n: int = st.n
	var total := th1 - th0
	var height: float = float(st.rise) * total / TAU
	var rm := (r + rc) * 0.5
	var t := 0.14
	for i in n:
		var a0 := th0 + total * float(i) / n
		var a1 := th0 + total * float(i + 1) / n
		var am := (a0 + a1) * 0.5
		var da := a1 - a0
		var y0 := height * float(i) / n
		var y1 := height * float(i + 1) / n
		var slope := (y1 - y0) / (rm * da)
		var radial := Vector3(cos(am), 0, sin(am))
		var tangent := Vector3(-sin(am), 0, cos(am))
		var z := (tangent + Vector3.UP * slope).normalized()
		var y := z.cross(radial)
		var length := r * da * 1.06 * sqrt(1.0 + slope * slope)
		var mid := c + radial * rm + Vector3(0, (y0 + y1) * 0.5, 0) - y * (t * 0.5)
		out.append({ "size": Vector3(r - rc, t, length), "center": mid, "basis": Basis(radial, y, z) })
	return out


static func _lookout(h: H) -> void:
	var roof: Dictionary = h.lk.get("roof", {})
	var par := float(roof.get("parapet", 0.95))
	var st := stair_of(h)
	var wall := h.plaster("plaster")
	var dark := h.plaster("plaster_dark")
	var cap := h.plaster("cap")
	var band := h.flat("band", 0.8)
	var pole := h.flat("pole", 0.6, 0.4)
	# A battered plinth, the room in the town's plaster, buttresses at the corners,
	# the locals' painted band round the top.
	_footing(h, dark, 0.55, 0.14)
	_shell(h, wall)
	for xc: float in [h.bx, h.dx]:
		for sz: float in [-1.0, 1.0]:
			var p := Vector3(xc, 0, sz * h.hz)
			h.kit.part(h.kit.frustum(0.9, 0.9, h.top * 0.75, 0.35), dark, p + Vector3(0, h.top * 0.375, 0))
	for s: float in [-1.0, 1.0]:
		h.box(h.rs.x + 0.06, 0.32, 0.03, band, Vector3(h.rm.x, h.top - 0.55, s * (h.hz + 0.015)))
	h.box(0.03, 0.32, h.size.z + 0.06, band, Vector3(h.bx - 0.015, h.top - 0.55, 0))
	for s: float in [-1.0, 1.0]:
		h.box(0.03, 0.32, h.hz - h.dw * 0.5 - 0.6, band, Vector3(h.dx + 0.015, h.top - 0.55, s * (h.hz + h.dw * 0.5 + 0.6) * 0.5))
	# The roof terrace: a paved deck round the stairwell, a parapet with a cap and
	# the band, a bench and a table under a canvas shade, the town's antenna relays.
	var paving := h.mats.paving(1.2)
	for rp in roof_parts(h, st):
		var rs: Vector3 = rp[0]
		h.box(rs.x, 0.04, rs.z, paving, (rp[1] as Vector3) + Vector3(0, h.w + 0.02, 0))
	var pt := 0.3
	for s: float in [-1.0, 1.0]:
		h.box(h.rs.x + 0.1, par, pt, wall, Vector3(h.rm.x, h.top + par * 0.5, s * (h.hz - pt * 0.5 + 0.05)))
		h.box(h.rs.x + 0.2, 0.1, pt + 0.12, cap, Vector3(h.rm.x, h.top + par + 0.05, s * (h.hz - pt * 0.5 + 0.05)))
	for x: float in [h.bx - 0.05 + pt * 0.5, h.dx + 0.05 - pt * 0.5]:
		h.box(pt, par, h.size.z - 2.0 * pt, wall, Vector3(x, h.top + par * 0.5, 0))
		h.box(pt + 0.12, 0.1, h.size.z - 2.0 * pt, cap, Vector3(x, h.top + par + 0.05, 0))
	var tb := h.bx + 0.6
	h.box(0.5, 0.45, 2.6, dark, Vector3(tb, h.top + 0.225, 0.4))
	h.box(0.56, 0.06, 2.66, h.wood("seat"), Vector3(tb, h.top + 0.48, 0.4))
	var tc := Vector3(h.bx + 2.0, h.top, 0.6)
	h.cyl(0.45, 0.06, h.wood("seat"), tc + Vector3(0, 0.72, 0), Basis.IDENTITY, 12)
	h.cyl(0.06, 0.7, pole, tc + Vector3(0, 0.35, 0), Basis.IDENTITY, 6)
	for e: float in [-1.0, 1.0]:
		h.cyl(0.2, 0.45, h.mats.cloth(h.col("awning")), tc + Vector3(0.1, 0.225, e * 0.85), Basis.IDENTITY, 8)
	var shade := Rect2(h.bx + 0.35, -1.0, 3.0, 3.2)
	for px: float in [shade.position.x, shade.end.x]:
		for pz: float in [shade.position.y, shade.end.y]:
			h.cyl(0.04, 2.4, pole, Vector3(px, h.top + 1.2, pz), Basis.IDENTITY, 6)
	h.box(shade.size.x + 0.2, 0.04, shade.size.y + 0.2, h.mats.canvas(h.col("shade")),
		Vector3(shade.get_center().x, h.top + 2.42, shade.get_center().y), Basis(Vector3.BACK, -0.06))
	h.kit.antennas(Vector3(h.bx + 0.9, h.top, -h.hz + 1.0), 3.4, 0.4)
	h.kit.antennas(Vector3(h.rm.x + 0.8, h.top, h.hz - 0.9), 2.4, -0.3)
	# The lookout over the stair: posts round the stairwell, a ringed dome on them,
	# the column running up to it, a whip and a beacon on top.
	var c: Vector3 = st.c
	var tr: float = st.turret
	var r: float = st.r
	for i in 6:
		var a := TAU * float(i) / 6.0          # a post every 60 degrees from 0: the top comes out at 90, between two
		h.box(0.18, tr, 0.18, wall, Vector3(c.x + cos(a) * (r + 0.02), h.top + tr * 0.5, c.z + sin(a) * (r + 0.02)))
	h.cyl(r + 0.3, 0.2, cap, Vector3(c.x, h.top + tr + 0.1, c.z), Basis.IDENTITY, 16)
	h.cyl(r + 0.32, 0.08, band, Vector3(c.x, h.top + tr + 0.06, c.z), Basis.IDENTITY, 16)
	h.kit.part(h.kit.ball(r + 0.2, (r + 0.2) * 0.8, true, 16), wall, Vector3(c.x, h.top + tr + 0.2, c.z))
	h.cyl(float(st.rc), tr, dark, Vector3(c.x, h.top + tr * 0.5, c.z), Basis.IDENTITY, 8)
	var dome_top := h.top + tr + 0.2 + (r + 0.2) * 0.8
	h.cyl(0.02, 1.4, h.kit.metal, Vector3(c.x, dome_top + 0.7, c.z), Basis.IDENTITY, 5)
	h.ball(0.07, h.lit("beacon", 3.2), Vector3(c.x, dome_top + 1.42, c.z), 6)
	h.box(0.12, 0.3, 0.12, cap, Vector3(c.x, dome_top + 0.1, c.z))
	# The windows: the town's (a framed amber pane with a visor), boarded on the wreck.
	for wd in RanchHouse.windows(h.size, h.kc):
		var fr := _wall_fr(wd[0], wd[1], 1.75)
		if h.lived:
			h.kit.window(fr, 1.3, 0.75)
		else:
			h.at(fr, h.kit.box(0.3, 0.99, 1.54), h.kit.trim, Vector3.ZERO)
			h.at(fr, h.kit.box(0.04, 0.75, 1.3), h.dark(), Vector3(0.16, 0, 0))
			for e: float in [-1.0, 1.0]:
				h.at(fr, h.kit.box(0.04, 0.15, 1.5), h.kit.crate_woods[2], Vector3(0.2, 0, 0), Basis(Vector3.RIGHT, e * 0.45))
	# The doorway in the town's arched frame (lit while it is yours), boarded on the wreck.
	if h.lived:
		h.kit.door(TownBuildings.on_wall(h.dx + 0.02, 0, 0), h.dw / 1.5, true, false)
	if not h.lived:
		for i in 4:
			h.box(0.06, 0.22, h.dw + 0.5, h.kit.crate_woods[i % h.kit.crate_woods.size()],
				Vector3(h.dx + 0.24, 0.5 + i * 0.6, 0), Basis(Vector3.RIGHT, 0.06 * (i - 1.5)))
	# The porch: paved, a striped awning on two poles over the door, pots and jars.
	h.box(h.porch, 0.2, h.size.z, paving, Vector3((h.dx + h.fx) * 0.5, -0.04, 0))
	var aw := 4.2
	var ay0 := h.top - 0.5
	var ay1 := 2.55
	var ax1 := h.fx - 0.15
	var alen := Vector2(ax1 - h.dx, ay0 - ay1).length()
	var ang := atan2(ay0 - ay1, ax1 - h.dx)
	for i in 6:
		var stripe := h.mats.canvas(h.col("awning") if i % 2 == 0 else h.col("awning_stripe"))
		h.box(alen + 0.1, 0.03, aw / 6.0, stripe, Vector3((h.dx + ax1) * 0.5, (ay0 + ay1) * 0.5, -aw * 0.5 + (i + 0.5) * aw / 6.0),
			Basis(Vector3.BACK, -ang))
	for s: float in [-1.0, 1.0]:
		h.cyl(0.04, ay1, pole, Vector3(ax1, ay1 * 0.5, s * aw * 0.5), Basis.IDENTITY, 6)
	h.box(0.08, 0.08, aw, pole, Vector3(ax1, ay1, 0))
	for s: float in [-1.0, 1.0]:
		_pot(h, Vector3(h.dx + 0.45, 0.06, s * 1.6), 0.28, 0.55)
		var jz := s * (h.hz - 0.7)
		h.ball(0.26, h.plaster("jar"), Vector3(h.dx + 0.4, 0.4, jz), 10)
		h.ball(0.2, h.plaster("jar"), Vector3(h.dx + 0.5, 0.3, jz - s * 0.45), 10)


## The Lookout House's colliders beyond the room: the parapet, the lookout's
## posts and dome, the bench up top, the awning's poles, the pots by the door.
static func _lookout_solids(add: Callable, h: H) -> void:
	var st := stair_of(h)
	var par := float(h.lk.get("roof", {}).get("parapet", 0.95))
	var pt := 0.3
	for s: float in [-1.0, 1.0]:
		add.call("parapet_%d" % int(s), Vector3(h.rs.x + 0.1, par, pt), Vector3(h.rm.x, h.top, s * (h.hz - pt * 0.5 + 0.05)), false)
	add.call("parapet_back", Vector3(pt, par, h.size.z - 2.0 * pt), Vector3(h.bx - 0.05 + pt * 0.5, h.top, 0), false)
	add.call("parapet_front", Vector3(pt, par, h.size.z - 2.0 * pt), Vector3(h.dx + 0.05 - pt * 0.5, h.top, 0), false)
	var c: Vector3 = st.c
	var r: float = st.r
	var tr: float = st.turret
	for i in 6:
		var a := TAU * float(i) / 6.0
		add.call("lookout_post_%d" % i, Vector3(0.18, tr, 0.18), Vector3(c.x + cos(a) * (r + 0.02), h.top, c.z + sin(a) * (r + 0.02)), false)
	add.call("lookout_dome", Vector3(r * 2.0 + 0.6, (r + 0.2) * 0.8 + 0.2, r * 2.0 + 0.6), Vector3(c.x, h.top + tr, c.z), false)
	add.call("terrace_bench", Vector3(0.56, 0.5, 2.66), Vector3(h.bx + 0.6, h.top, 0.4), false)
	for s: float in [-1.0, 1.0]:
		add.call("awning_pole_%d" % int(s), Vector3(0.1, 2.55, 0.1), Vector3(h.fx - 0.15, 0, s * 2.1))
		add.call("pot_%d" % int(s), Vector3(0.6, 0.6, 0.6), Vector3(h.dx + 0.45, 0, s * 1.6))


# ------------------------------------------------------------------ inside

## Each window seen from inside: a pane of daylit glass in the style's frame on
## the lining (a rectangle with a cross bar, a ring, or a slit).
static func _windows_in(h: H, style: String) -> void:
	var glass := h.mats.flat(h.col("glass_in", "#a9c4d4"), 0.15, 0.1)
	var lining := RanchHouse.surface(h.mats, h.lk.get("furniture", {}).get("trim", ["wood", "#4e3422"]), h.lived)
	for wd in RanchHouse.windows(h.size, h.kc):
		var c: Vector3 = wd[0]
		var side: float = wd[1]
		var face := Vector3(c.x, 0, side * (h.hz - h.w - 0.04))
		match style:
			"casa":
				var fr := _wall_fr(face, -side, 1.75)
				h.at(fr, h.kit.cyl(0.58, 0.58, 0.06, 18), h.plaster("stucco"), Vector3(0.03, 0, 0), AXIS_X)
				h.at(fr, h.kit.cyl(0.46, 0.46, 0.04, 18), glass, Vector3(0.05, 0, 0), AXIS_X)
				h.at(fr, h.kit.box(0.02, 0.92, 0.04), h.flat("iron", 0.8), Vector3(0.075, 0, 0))
				h.at(fr, h.kit.box(0.02, 0.04, 0.92), h.flat("iron", 0.8), Vector3(0.075, 0, 0))
			"noir":
				var fr := _wall_fr(face, -side, 2.15)
				h.at(fr, h.kit.box(0.06, 0.4, 2.56), h.station("trim", "trim"), Vector3(0.03, 0, 0))
				h.at(fr, h.kit.box(0.04, 0.24, 2.4), glass, Vector3(0.05, 0, 0))
			_:
				var fr := _wall_fr(face, -side, 1.7)
				h.at(fr, h.kit.box(0.06, 1.1, 1.5), lining, Vector3(0.03, 0, 0))
				h.at(fr, h.kit.box(0.04, 0.9, 1.3), glass, Vector3(0.05, 0, 0))
				h.at(fr, h.kit.box(0.03, 0.9, 0.05), lining, Vector3(0.075, 0, 0))
				h.at(fr, h.kit.box(0.03, 0.05, 1.3), lining, Vector3(0.075, 0, 0))
				h.at(fr, h.kit.box(0.2, 0.05, 1.6), lining, Vector3(0.1, -0.5, 0))
