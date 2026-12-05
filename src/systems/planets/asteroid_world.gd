class_name AsteroidWorld
extends PlatformWorld
## The asteroid station's enclosure (issue #99). The asteroid itself is a real
## ball (AsteroidSphere, built by PlanetTerrain like the home planet: rock all the
## way round, gravity toward its centre). This builds the station on top of it,
## sealed, because the locals cannot breathe outside:
##
##   - a round wall round the whole town, a glass dome springing from its top
##   - the gate: a gap in the wall on the main street, closed by a transparent
##     energy shield you walk through, and a covered hallway beyond it
##   - the hallway: wide windows for walls, lit along its ceiling, out to the
##     landing pit, in through a door in the pit's tall round liner and down over
##     the pit's ramp, opening on the pit floor through a square energy shield
##   - the pit: the port's own round pit, its wall carried up above the rock as a
##     tall liner, an energy shield over the top that ships fly through
##   - more domes (the station's "domes", a planet's own "domes"): each like the
##     first, at the end of a tunnel of its own out of the pit (its own door in
##     the liner, its own ramp, a shield at each end)
##   - blocky boulders strewn over the rock round the station
##
## Internally every dome is { c, r, g (unit, its middle toward its gate) } and
## every tunnel { d (unit, from the pit's middle out toward its dome), s_end (its
## shield on the pit floor), s_rim (the liner), s_far (the dome's gate), hw, h }:
## distances in metres from the pit's middle along d. The first dome and hallway
## come from the block's own keys (center, radius, hall), the others from "domes".
##
## Every number comes from the town's "station" block (TownGen, from the type's
## "station" in content/core/planets/types.json). Colliders are built in the
## greybox too (the traces walk it); dress() adds the looks.

const TownDecor := preload("res://src/systems/world/town_decor.gd")
const FarmDressing := preload("res://src/systems/planets/farm_dressing.gd")
const BreakerYard := preload("res://src/systems/planets/breaker_yard.gd")
const Ladders := preload("res://src/systems/world/ladders.gd")
const RING_SEG := 128
const LINER_SEG := 96
const DOME_SEG := 64
const DOME_RINGS := 16

var st: Dictionary = {}                ## the town's "station" block
var sphere: PlanetSphere
var rc := Vector3.ZERO                 ## the ring's centre
var rw := 36.0                         ## the ring's radius
var wall_h := 6.0
var dome_h := 30.0
var gate_half := 4.5
var hall: Dictionary = {}
var pit_c := Vector3.ZERO
var pit_r := 28.0
var liner_h := 13.0
var dome_tris := 0                     ## triangles in the domes' colliders (traces, tests)
var domes: Array = []                  ## { id, c: Vector3, r, g: Vector2 } (the town's dome first)
var halls: Array = []                  ## { id, d: Vector2, s_end, s_rim, s_far, hw, h } (the town's hallway first)
var shields: Array = []                ## MeshInstance3D: every energy shield
var boulders: Array = []               ## { xform: Transform3D, size: Vector3 }


func setup(town_scene, p: Dictionary) -> void:
	super.setup(town_scene, p)
	sphere = demo.terrain.sphere if demo.terrain is PlanetTerrain else PlanetSphere.current
	_read_station(demo.town.data.get("station", {}))
	_place_boulders()


var exterior_only := false             ## issue #99: seen from another planet's sky (no colliders)


## Issue #99: the station as seen from space, from the home planet's scene: the
## ring, the dome, the liner, the hallway and the shields, no colliders, no floors
## or boulders. Coordinates are the station planet's own (place this node at its
## port's offset).
func build_exterior(station: Dictionary, mats: LookMaterials) -> void:
	for step in exterior_steps(station, mats):
		(step as Callable).call()


## Issue #573: build_exterior as pieces (each dome, the liner, the pit's shield,
## each hallway), so a ball seen from open space can be built one a frame.
func exterior_steps(station: Dictionary, mats: LookMaterials) -> Array:
	exterior_only = true
	name = "StationExterior"
	_read_station(station)
	if st.is_empty():
		return []
	var metal := mats.hull(-50.0, 3.0)
	var panel := mats.hull(-50.0, 1.6)
	var trim := mats.flat(_col("trim", "#899195"), 0.6, 0.7)
	var dark := mats.flat(_col("dark", "#252a2d"), 0.88, 0.55)
	var status := mats.glow(_col("status", "#f0c77c"))
	var steps: Array = []
	for i in domes.size():
		var dm: Dictionary = domes[i]
		# Issue #949: a dome is four steps (its wall, its panels, its glass, its ribs), so a
		# field's port drawn from open space keeps every frame inside its budget.
		steps.append(func(): _mesh(_nm("RingWall", i), _cylinder(dm.c, dm.r, 0.0, wall_h, RING_SEG / 2, 1, _ring_gap.bind(dm)), metal, true))
		steps.append(func(): _panelled_wall(_nm("RingWallExteriorPanels", i), dm.c, dm.r, wall_h, RING_SEG / 2, dm.doors, panel, trim, dark, status, 1))
		steps.append(func():
			var dome := _mesh(_nm("Dome", i), _dome_triangles(dm), _glass(), true)
			dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		steps.append(func(): _dome_ribs(dm, metal))
	steps.append(func(): _mesh("Liner", _cylinder(pit_c, pit_r, 0.0, liner_h, LINER_SEG / 2, 1, _liner_gap), metal, true))
	steps.append(func():
		_panelled_wall("LinerExteriorPanels", pit_c, pit_r, liner_h, LINER_SEG / 2, _liner_doors(), panel, trim, dark, status, 1)
		_pit_shield())
	for i in halls.size():
		var hl: Dictionary = halls[i]
		steps.append(func(): _dress_hall(hl, i, metal, _glass(), null, mats))
	return steps


func _read_station(station: Dictionary) -> void:
	st = station
	rc = _v(st.get("center", [0, 0, 0]))
	rw = float(st.get("radius", 36.0))
	wall_h = float(st.get("wall_height", 6.0))
	dome_h = float(st.get("dome_height", rw * 0.85))
	gate_half = float(st.get("gate_half", 4.5))
	hall = st.get("hall", {})
	var pit: Dictionary = st.get("pit", {})
	pit_c = _v(pit.get("center", [0, 0, 0]))
	pit_r = float(pit.get("radius", 28.0))
	liner_h = float(pit.get("liner_height", 13.0))
	domes = []
	halls = []
	if st.is_empty():
		return
	domes.append({ "id": "town", "c": rc, "r": rw, "h": dome_h, "fill": "", "g": Vector2.RIGHT, "back": Vector2.ZERO, "doors": [Vector2.RIGHT] })
	if not hall.is_empty():
		halls.append({ "id": "", "d": Vector2.LEFT, "s_end": pit_c.x - float(hall.end), "s_rim": pit_c.x - float(hall.rim),
			"s_far": pit_c.x - float(hall.x0), "hw": float(hall.half), "h": float(hall.height) })
	for w in st.get("domes", []):
		var hb: Dictionary = w.get("hall", {})
		var g := Vector2(float(w.gate[0]), float(w.gate[1])).normalized()
		# A barracks dome's back door ("back": its way out onto the rock), as well as its gate.
		var back := Vector2(float(w.back[0]), float(w.back[1])).normalized() if w.has("back") else Vector2.ZERO
		# Issue #949: a bulb's own glass height over its wall (else the first dome's, to its size).
		var h := float(w.get("dome_height", dome_h * float(w.radius) / rw))
		domes.append({ "id": str(w.id), "c": _v(w.center), "r": float(w.radius), "h": h, "fill": str(w.get("fill", "")), "g": g, "back": back,
			"doors": [g] if back == Vector2.ZERO else [g, back] })
		halls.append({ "id": str(w.id), "d": Vector2(float(hb.dir[0]), float(hb.dir[1])).normalized(), "s_end": float(hb.end),
			"s_rim": float(hb.rim), "s_far": float(hb.far), "hw": float(hb.half), "h": float(hb.height) })


## A node name for dome or tunnel `i`: the first keeps the old name, the others add theirs.
func _nm(base: String, i: int) -> String:
	return base if i == 0 else "%s_%d" % [base, i]


func _ready() -> void:
	if exterior_only:
		return
	name = "Platform"
	if st.is_empty():
		return
	_build_colliders()


## Issue #298: is `p` under cover: inside the dome's ring, the hallway or the
## landing pit (whose liner and shield close it)? Outside on the rock you can't
## breathe (HarmfulSurface).
## Under the glass, the roof or the shield, not just inside their circle: on top of
## a dome, a tunnel's roof or above the pit's shield there is no air.
func sheltered(p: Vector3) -> bool:
	if st.is_empty():
		return true
	for dm in domes:
		var off := Vector2(p.x - dm.c.x, p.z - dm.c.z).length()
		if off <= float(dm.r) + 0.5 and p.y < dome_top(dm, off) - 0.3:
			return true
	var q := Vector2(p.x - pit_c.x, p.z - pit_c.z)
	for hl in halls:
		var s: float = q.dot(hl.d)
		var t: float = q.dot(Vector2(-hl.d.y, hl.d.x))
		if s >= float(hl.s_end) - 1.0 and s <= float(hl.s_far) + 1.0 and absf(t) <= float(hl.hw) + 0.5 and p.y < float(hl.h):
			return true
	return q.length() <= pit_r + 0.5 and p.y < liner_h - 0.1


## The glass's height over a dome's floor `off` metres from its middle (the wall's top at its edge).
func dome_top(dm: Dictionary, off: float) -> float:
	return wall_h + sqrt(maxf(0.0, 1.0 - pow(minf(off / float(dm.r), 1.0), 2.0))) * float(dm.h)


static func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


# ------------------------------------------------------------------ shapes

## Is dome `dm`'s ring wall quad at angle a, height y (its middle) its gate (or its back door)?
func _ring_gap(a: float, y: float, dm: Dictionary) -> bool:
	return y < float(hall.get("height", 5.0)) + 0.3 and (dm.doors as Array).any(func(dv): return _in_door(a, dv, float(dm.r), gate_half))


## The liner's doors, one where each tunnel comes in.
func _liner_gap(a: float, y: float) -> bool:
	for hl in halls:
		if _in_door(a, hl.d, pit_r, gate_half + 0.2) and y < float(hl.h) + 0.3:
			return true
	return false


## Angle `a` round a circle of radius r is within `half` metres of the door facing `toward`.
static func _in_door(a: float, toward: Vector2, r: float, half: float) -> bool:
	var u := Vector2(cos(a), sin(a))
	return u.dot(toward) > 0.0 and absf(u.cross(toward) * r) < half


## Which way each of the liner's doors faces (from the pit's middle).
func _liner_doors() -> Array:
	return halls.map(func(hl): return hl.d)


## A wall round a circle, as triangles (both faces), leaving out what `gap` says.
static func _cylinder(c: Vector3, r: float, y0: float, y1: float, segs: int, rows: int, gap: Callable) -> PackedVector3Array:
	var tris := PackedVector3Array()
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		for k in rows:
			var ya := lerpf(y0, y1, float(k) / rows)
			var yb := lerpf(y0, y1, float(k + 1) / rows)
			if gap.is_valid() and gap.call((a0 + a1) * 0.5, (ya + yb) * 0.5):
				continue
			var p00 := c + Vector3(cos(a0) * r, ya, sin(a0) * r)
			var p10 := c + Vector3(cos(a1) * r, ya, sin(a1) * r)
			var p11 := c + Vector3(cos(a1) * r, yb, sin(a1) * r)
			var p01 := c + Vector3(cos(a0) * r, yb, sin(a0) * r)
			tris.append_array([p00, p10, p11, p00, p11, p01])
	return tris


func _dome_point(dm: Dictionary, i: int, j: int) -> Vector3:
	var el := (PI * 0.5) * float(i) / float(DOME_RINGS)
	var az := TAU * float(j) / float(DOME_SEG)
	var r: float = dm.r
	return (dm.c as Vector3) + Vector3(cos(az) * cos(el) * r, wall_h + sin(el) * float(dm.h), sin(az) * cos(el) * r)


func _dome_triangles(dm: Dictionary) -> PackedVector3Array:
	var tris := PackedVector3Array()
	for i in DOME_RINGS:
		for j in DOME_SEG:
			var a := _dome_point(dm, i, j)
			var b := _dome_point(dm, i, j + 1)
			var c := _dome_point(dm, i + 1, j + 1)
			var d := _dome_point(dm, i + 1, j)
			tris.append_array([a, b, c, a, c, d])
	return tris


## A point in tunnel `hl`'s frame: `s` metres out from the pit's middle along it,
## `y` up, `t` across.
func _hp(hl: Dictionary, s: float, y: float, t: float) -> Vector3:
	var d: Vector2 = hl.d
	return pit_c + Vector3(d.x * s - d.y * t, y, d.y * s + d.x * t)


## A box `ls` long along tunnel `hl`, `lt` across: its size in the town's axes
## (every tunnel runs along x or z).
static func _hsize(hl: Dictionary, ls: float, ly: float, lt: float) -> Vector3:
	return Vector3(ls, ly, lt) if absf((hl.d as Vector2).x) > 0.5 else Vector3(lt, ly, ls)


## A tunnel's solid parts as boxes: [centre, size] each (walls full height, the
## roof, and the end wall round its square shield). The last three are the end wall.
func _hall_boxes(hl: Dictionary) -> Array:
	var out: Array = []
	var a := float(hl.s_far) + 0.6          # a little into the dome's gate
	var rim := float(hl.s_rim)
	var e := float(hl.s_end)
	var hw := float(hl.hw)
	var h := float(hl.h)
	var bottom := pit_c.y - 6.0
	for sg in [-1.0, 1.0]:
		# Level part, from the gate to the pit's rim; then down beside the ramp.
		out.append([_hp(hl, (a + rim) * 0.5, h * 0.5, sg * (hw + 0.15)), _hsize(hl, a - rim, h, 0.3)])
		out.append([_hp(hl, (rim + e) * 0.5, (bottom + h) * 0.5, sg * (hw + 0.15)), _hsize(hl, rim - e, h - bottom, 0.3)])
	out.append([_hp(hl, (a + e) * 0.5, h + 0.15, 0.0), _hsize(hl, a - e, 0.3, hw * 2.0 + 0.6)])
	# The end wall: round the shield's square opening (sr either side, up to cy + sr).
	var sr := 3.0
	var cy := bottom + 3.2
	out.append([_hp(hl, e - 0.15, (cy + sr + h) * 0.5, 0.0), _hsize(hl, 0.3, h - cy - sr, hw * 2.0)])
	for sg in [-1.0, 1.0]:
		out.append([_hp(hl, e - 0.15, (bottom + cy + sr) * 0.5, sg * (sr + hw) * 0.5), _hsize(hl, 0.3, cy + sr - bottom, hw - sr)])
	return out


## The gate's frame, round a tunnel's mouth into its dome. The ring wall's gate is
## cut in whole panels, wider and taller than the tunnel, so this fills the rest:
## a jamb either side and a lintel over the roof, deep enough to bury the wall's
## curve. What it leaves open is the tunnel's own section, which the gate shield
## fills edge to edge.
func _gate_frame_boxes(hl: Dictionary) -> Array:
	var out: Array = []
	var hw := float(hl.hw)
	var h := float(hl.h)
	var outer := gate_half + 2.2         # past the panels the wall leaves off round the gate
	var s0 := float(hl.s_far) - 0.4
	var s1 := float(hl.s_far) + 1.0
	for sg in [-1.0, 1.0]:
		out.append([_hp(hl, (s0 + s1) * 0.5, h * 0.5, sg * (hw + outer) * 0.5), _hsize(hl, s1 - s0, h, outer - hw)])
	out.append([_hp(hl, (s0 + s1) * 0.5, (h + wall_h) * 0.5, 0.0), _hsize(hl, s1 - s0, wall_h - h, outer * 2.0)])
	return out


## A barracks dome's back door frame: like a gate's (_gate_frame_boxes), a jamb
## either side and a lintel over the opening, deep enough to bury the wall's curve,
## leaving a gate-sized opening (gate_half either side, the tunnels' height) that
## its shield fills. [centre, size] each; none for a dome with no back door.
func _back_door_boxes(dm: Dictionary) -> Array:
	var u: Vector2 = dm.back
	if u == Vector2.ZERO:
		return []
	var h := float(hall.get("height", 5.0))
	var outer := gate_half + 2.2
	var s0 := float(dm.r) - 1.0          # inside the dome
	var s1 := float(dm.r) + 0.4          # a little outside
	var out: Array = []
	for sg in [-1.0, 1.0]:
		out.append([_dp(dm, (s0 + s1) * 0.5, h * 0.5, sg * (gate_half + outer) * 0.5), _dsize(u, s1 - s0, h, outer - gate_half)])
	out.append([_dp(dm, (s0 + s1) * 0.5, (h + wall_h) * 0.5, 0.0), _dsize(u, s1 - s0, wall_h - h, outer * 2.0)])
	return out


## A point in dome `dm`'s back door frame: `s` metres out from its middle toward
## the back door, `y` up, `t` across.
static func _dp(dm: Dictionary, s: float, y: float, t: float) -> Vector3:
	var u: Vector2 = dm.back
	return (dm.c as Vector3) + Vector3(u.x * s - u.y * t, y, u.y * s + u.x * t)


## A box `ls` long along `u`, `lt` across, in the town's axes (doors face along x or z).
static func _dsize(u: Vector2, ls: float, ly: float, lt: float) -> Vector3:
	return Vector3(ls, ly, lt) if absf(u.x) > 0.5 else Vector3(lt, ly, ls)


func _build_colliders() -> void:
	var body := StaticBody3D.new()
	body.name = "Station"
	add_child(body)
	dome_tris = 0
	for dm in domes:
		_add_trimesh(body, _cylinder(dm.c, dm.r, 0.0, wall_h, RING_SEG, 4, _ring_gap.bind(dm)))
		var dome := _dome_triangles(dm)
		dome_tris += dome.size() / 3
		_add_trimesh(body, dome)
	_add_trimesh(body, _cylinder(pit_c, pit_r, 0.0, liner_h, LINER_SEG, 6, _liner_gap))
	for hl in halls:
		for b in _hall_boxes(hl) + _gate_frame_boxes(hl):
			_add_box(body, b)
	for dm in domes:
		for b in _back_door_boxes(dm):
			_add_box(body, b)
	var rocks := StaticBody3D.new()
	rocks.name = "Boulders"
	add_child(rocks)
	for b in boulders:
		if (b.size as Vector3).y < 1.6:
			continue                   # small stones: step over them
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = b.size
		cs.shape = shape
		cs.transform = Transform3D((b.xform as Transform3D).basis.orthonormalized(), (b.xform as Transform3D).origin)
		rocks.add_child(cs)


## A box collider: b is [centre, size].
static func _add_box(body: StaticBody3D, b: Array) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = b[1]
	cs.shape = shape
	cs.position = b[0]
	body.add_child(cs)


static func _add_trimesh(body: StaticBody3D, tris: PackedVector3Array) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(tris)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)


## Blocky boulders on the rock round the station (none on the station itself).
func _place_boulders() -> void:
	boulders = []
	if sphere == null:
		return
	var count := maxi(0, int(surface.get("boulders", 20)))
	if count == 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 9945
	var site := sphere.site_rect.grow(14.0)
	var phase := rng.randf() * TAU
	var golden_angle := PI * (3.0 - sqrt(5.0))
	for i in count:
		# Fibonacci directions cover the whole sphere with near-uniform spacing.
		# PlanetSphere's inverse projection maps each direction onto its cratered
		# surface while keeping the station's authored site rectangle meaningful.
		var y := 1.0 - 2.0 * (float(i) + 0.5) / float(count)
		var ring := sqrt(maxf(0.0, 1.0 - y * y))
		var a := phase + golden_angle * float(i)
		var direction := Vector3(cos(a) * ring, y, sin(a) * ring)
		var m := sphere.dir_map(direction)
		# A small deterministic azimuth adjustment avoids the station footprint
		# without clustering rocks or changing their latitude band.
		var attempts := 0
		while site.has_point(m) and attempts < 24:
			attempts += 1
			a += golden_angle
			direction = Vector3(cos(a) * ring, y, sin(a) * ring)
			m = sphere.dir_map(direction)
		if site.has_point(m):
			# This can only happen if the keep-out covers the entire latitude band.
			# Keep the requested count by moving this one sample one band farther
			# from the pole, then retain the same deterministic azimuth search.
			y = clampf(y - signf(y) * 0.08, -0.99, 0.99)
			ring = sqrt(maxf(0.0, 1.0 - y * y))
			for attempt in 24:
				a += golden_angle
				direction = Vector3(cos(a) * ring, y, sin(a) * ring)
				m = sphere.dir_map(direction)
				if not site.has_point(m):
					break
		if site.has_point(m):
			continue
		var s := rng.randf_range(0.5, 1.0)
		s = s * s * 3.6 + 0.35
		var size := Vector3(s * rng.randf_range(0.8, 1.7), s * rng.randf_range(0.5, 1.1), s * rng.randf_range(0.8, 1.7))
		var g := sphere.surface_at(m.x, m.y)
		var up := sphere.up_at(g)
		var basis := PlanetSphere.tilt_to(up) * Basis(Vector3(rng.randf() - 0.5, 2.0, rng.randf() - 0.5).normalized(), rng.randf() * TAU)
		boulders.append({ "xform": Transform3D(basis, g + up * size.y * 0.25), "size": size })


## Ships: each dome is a glass column they bump into (the rock is the ball's own
## ground, which WorldTerrain already asks).
func add_to_ground(ground: WorldGround) -> void:
	if st.is_empty():
		return
	for i in domes.size():
		var dm: Dictionary = domes[i]
		# Solid to ships as the glass is shaped (WorldGround.column_top): the wall's
		# height at the rim, the crown's at the middle. A flat cylinder at the crown's
		# height stood tens of metres over the curving glass round the rim: a ship
		# lifting out of the pit and turning over a dome hit nothing you could see.
		ground.columns.append({ "id": _nm("glass_dome", i), "kind": "glass", "center": dm.c, "radius": dm.r,
			"top": (dm.c as Vector3).y + dome_top(dm, 0.0), "dome": { "wall": wall_h, "rise": float(dm.h) } })


func ground_at(x: float, z: float) -> float:
	return demo.terrain.ground_at(x, z) if demo.terrain != null else 0.0


## No edge to fall off: the ball's gravity holds you everywhere. Issue #272: but
## where the ball has lava, stepping in it kills you: the platform's fall (a fade,
## the type's fall_text) and you wake by the landing pit.
const LAVA_FADE_S := 1.2
var lava_deaths := 0                   ## times the player stepped in the lava (traces, tests)


func _physics_process(dt: float) -> void:
	var lava_sphere := sphere as AsteroidSphere if sphere is AsteroidSphere else null
	if exterior_only or lava_sphere == null or not lava_sphere.has_lava():
		return
	var p: Node3D = demo._player if demo != null else null
	if p == null or not is_instance_valid(p) or bool(p.get("piloting")):
		return
	if _falling:
		_fade_t += dt
		_set_fade(clampf(_fade_t / LAVA_FADE_S, 0.0, 1.0))
		if _fade_t > LAVA_FADE_S + 0.3:
			_respawn(p)
		return
	if bool(p.get("is_downed")):
		return
	if lava_sphere.in_lava(p.global_position):
		_falling = true
		_fade_t = 0.0
		lava_deaths += 1
		WorldState.bump("lava_deaths")


# ------------------------------------------------------------------ looks

func dress(env: LookEnvironment, mats: LookMaterials) -> void:
	dress_outside(env, mats)
	dress_inside()


## What shows from space: the walls' outsides, the dome, the pit's liner, the
## hallway and the shields. A handoff builds this on its first frame (it is what
## the parent's sky was already drawing) and dress_inside() a few frames later.
func dress_outside(env: LookEnvironment, mats: LookMaterials) -> void:
	if st.is_empty():
		return
	var metal := mats.hull(-50.0, 3.0)
	var panel := mats.hull(-50.0, 1.6)
	var trim := mats.flat(_col("trim", "#899195"), 0.6, 0.7)
	var dark := mats.flat(_col("dark", "#252a2d"), 0.88, 0.55)
	var status := mats.glow(_col("status", "#f0c77c"))
	status.emission_energy_multiplier = 1.8
	var glass := _glass()
	_dressing = { "env": env, "mats": mats, "panel": panel, "trim": trim, "dark": dark, "status": status }
	for i in domes.size():
		var dm: Dictionary = domes[i]
		_mesh(_nm("RingWall", i), _cylinder(dm.c, dm.r, 0.0, wall_h, RING_SEG, 4, _ring_gap.bind(dm)), metal, true)
		_mesh(_nm("RingCap", i), _cylinder(dm.c, float(dm.r) + 0.01, wall_h - 0.25, wall_h + 0.15, RING_SEG, 1, Callable()), metal, true)
		_panelled_wall(_nm("RingWallExteriorPanels", i), dm.c, dm.r, wall_h, RING_SEG / 2, dm.doors, panel, trim, dark, status, 1)
		# Issue #261: a club dome is smoked glass that keeps the sun off the dance floor.
		var club := i == 0 and club_dim() < 1.0
		var dome := _mesh(_nm("Dome", i), _dome_triangles(dm), _club_glass() if club else glass, true)
		dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if club else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dome_ribs(dm, metal)
		var g: Vector2 = dm.g
		var h := float(hall.get("height", 5.0))
		_shield(_nm("GateShield", i), (dm.c as Vector3) + Vector3(g.x, 0.0, g.y) * float(dm.r) + Vector3(0, h * 0.5, 0),
			Vector3(0.08, h, gate_half * 2.0), _turn_to(g))
		_dress_back_door(dm, metal, trim)
	_mesh("Liner", _cylinder(pit_c, pit_r, 0.0, liner_h, LINER_SEG, 6, _liner_gap), metal, true)
	_mesh("LinerCap", _cylinder(pit_c, pit_r + 0.02, liner_h - 0.3, liner_h + 0.2, LINER_SEG, 1, Callable()), metal, true)
	_panelled_wall("LinerExteriorPanels", pit_c, pit_r, liner_h, LINER_SEG / 2, _liner_doors(), panel, trim, dark, status, 1)
	_pit_shield()
	for i in halls.size():
		_dress_hall(halls[i], i, metal, glass, env, mats)
	# Issue #272: heat shimmer over a lava ball, near the ground.
	var haze = surface.get("haze", {})
	if sphere is AsteroidSphere and (sphere as AsteroidSphere).has_lava() and haze is Dictionary and not haze.is_empty():
		add_child(LavaHaze.new().setup(sphere as AsteroidSphere, haze))


## A barracks dome's back door: its frame (the colliders' boxes, one mesh), a trim
## reveal round the opening on both faces, and the shield you walk through out
## onto the rock.
func _dress_back_door(dm: Dictionary, metal: Material, trim: Material) -> void:
	var boxes := _back_door_boxes(dm)
	if boxes.is_empty():
		return
	var u: Vector2 = dm.back
	var h := float(hall.get("height", 5.0))
	var pb := PrimBatch.new()
	for b in boxes:
		pb.add_box(b[1], Transform3D(Basis.IDENTITY, b[0]))
	var frame := MeshInstance3D.new()
	frame.name = "BackDoorFrame_%s" % dm.id
	frame.mesh = pb.commit()
	frame.material_override = metal
	add_child(frame)
	var tb := PrimBatch.new()
	for fs in [float(dm.r) + 0.43, float(dm.r) - 1.03]:
		for sg in [-1.0, 1.0]:
			tb.add_box(_dsize(u, 0.06, h + 0.24, 0.24), Transform3D(Basis.IDENTITY, _dp(dm, fs, (h + 0.24) * 0.5, sg * (gate_half + 0.12))))
		tb.add_box(_dsize(u, 0.06, 0.24, gate_half * 2.0 + 0.48), Transform3D(Basis.IDENTITY, _dp(dm, fs, h + 0.12, 0.0)))
	var reveal := MeshInstance3D.new()
	reveal.name = "BackDoorTrim_%s" % dm.id
	reveal.mesh = tb.commit()
	reveal.material_override = trim
	add_child(reveal)
	_shield("BackShield_%s" % dm.id, _dp(dm, float(dm.r), h * 0.5, 0.0), Vector3(0.08, h, gate_half * 2.0), _turn_to(u))


## Issue #949: a colour of the station's own look (its "station" block's "look":
## the field port's salvage and hazard paint), or the moon's.
func _col(key: String, moon: String) -> Color:
	return Color(str(st.get("look", {}).get(key, moon)))


## Every lamp's energy x the look's lamp_scale (1 on the moon).
func _lamp_scale() -> float:
	return float(st.get("look", {}).get("lamp_scale", 1.0))


## The basis that turns a thing facing +x to face along `v` (x, z).
static func _turn_to(v: Vector2) -> Basis:
	return Basis(Vector3.UP, -atan2(v.y, v.x))


## Inside the dome and the pit: floors, the walls' inner panels, the lamps and the
## boulders round the station, and the extra fill light a sealed dome needs.
func dress_inside() -> void:
	if st.is_empty() or _dressing.is_empty():
		return
	var d := _dressing
	_dressing = {}
	_floors(d.mats)
	for i in domes.size():
		var dm: Dictionary = domes[i]
		_panelled_wall(_nm("RingWallPanels", i), dm.c, dm.r, wall_h, RING_SEG / 2, dm.doors, d.panel, d.trim, d.dark, d.status, -1)
	_panelled_wall("LinerPanels", pit_c, pit_r, liner_h, LINER_SEG / 2, _liner_doors(), d.panel, d.trim, d.dark, d.status, -1)
	_station_lighting(d.env, d.status, d.trim)
	_dress_bulbs(d.mats, d.env)
	_dress_boulders()
	if d.env != null:
		(d.env as LookEnvironment).set_ambient_energy_scale(float(st.get("look", {}).get("ambient_scale", 1.6)) * maxf(club_dim(), 0.3))


var _dressing: Dictionary = {}       ## dress_outside()'s materials, for dress_inside()


## Issue #261: when the whole dome is the club (the town's "club"), its house
## lights are turned down by "dim" (1 = as built).
func club_dim() -> float:
	return float(demo.town.data.get("club", {}).get("dim", 1.0))


## Repeated hull plates, seams, and service lights give the station walls the
## layered, manufactured surface already used on the town's metal structures.
func _panelled_wall(node_name: String, center: Vector3, radius: float, height: float, count: int,
		doors: Array, panel: Material, trim: Material, dark: Material,
		status: StandardMaterial3D, face_sign: int) -> void:
	var root := Node3D.new()
	root.name = node_name
	add_child(root)
	var arc := TAU * radius / float(count)
	var width := arc - 0.42
	var panel_h := maxf(1.0, height - 1.4)
	var panel_xforms: Array[Transform3D] = []
	var dark_xforms: Array[Transform3D] = []
	var trim_xforms: Array[Transform3D] = []
	var status_xforms: Array[Transform3D] = []
	for i in count:
		var angle := TAU * (float(i) + 0.5) / float(count)
		if doors.any(func(dv): return _in_door(angle, dv, radius, gate_half + 2.0)):
			continue
		var basis := _radial_basis(angle)
		if face_sign < 0:
			basis = Basis(-basis.x, basis.y, -basis.z)
		var panel_radius := radius + float(face_sign) * 0.06
		var at := center + Vector3(cos(angle) * panel_radius, height * 0.5, sin(angle) * panel_radius)
		panel_xforms.append(Transform3D(basis, at))
		dark_xforms.append(Transform3D(basis, at + basis.z * 0.027))
		trim_xforms.append(Transform3D(basis,
			at + Vector3(0, panel_h * 0.5 - 0.08, 0) + basis.z * 0.025))
		trim_xforms.append(Transform3D(basis,
			at - Vector3(0, panel_h * 0.5 - 0.08, 0) + basis.z * 0.025))
		if i % 4 == 0:
			status_xforms.append(Transform3D(basis,
				at + Vector3(width * 0.34, 0, 0) + basis.z * 0.025))
	_instances(root, "PanelPlates", Vector3(width, panel_h, 0.1), panel, panel_xforms)
	_instances(root, "PanelInserts", Vector3(width * 0.5, panel_h * 0.72, 0.035), dark, dark_xforms)
	_instances(root, "PanelTrim", Vector3(width, 0.1, 0.04), trim, trim_xforms)
	_instances(root, "PanelStatus", Vector3(0.12, 0.22, 0.035), status, status_xforms)


func _instances(root: Node3D, node_name: String, size: Vector3, mat: Material,
		transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var mesh := BoxMesh.new()
	mesh.size = size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	var bounds := AABB(transforms[0].origin, Vector3.ZERO)
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		bounds = bounds.expand(transforms[i].origin)
	mm.custom_aabb = bounds.grow(size.length() * 0.5)
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = mm
	instance.material_override = mat
	root.add_child(instance)


func _radial_basis(angle: float) -> Basis:
	return Basis(Vector3(sin(angle), 0, -cos(angle)), Vector3.UP,
		Vector3(cos(angle), 0, sin(angle)))


## The station's lights are its own, not the sun's: they stay on round the
## clock (the day presets switch the town's street lamps off, and the sunk pit
## and the roofed hallway get almost no sky light), so none is handed to the
## time-of-day lamp switch.
func _station_lighting(env: LookEnvironment, status: StandardMaterial3D, cable: Material) -> void:
	if env == null:
		return
	status.emission_energy_multiplier = 2.4
	for i in domes.size():
		var dm: Dictionary = domes[i]
		var dim := club_dim() if i == 0 else 1.0
		_add_wall_lamps(dm.c, dm.r, wall_h, 8, dm.doors, status, 1.45 * dim, 15.0, _nm("StationLamps_%d" % int(dm.r), i))
		# The moon rave's dome: the floods' light stays, low, but their lamps and
		# cables do not hang over the club (its light pillars are its lamps).
		_town_floods(dm, dim, status, cable, _nm("TownFloods", i), not (i == 0 and TownDecor.club_fills(demo.town)))
	_add_wall_lamps(pit_c, pit_r, liner_h, 8, _liner_doors(), status, 1.6, 22.0, "StationLamps_%d" % int(pit_r))
	_pit_floor_lights(status)


func _add_wall_lamps(center: Vector3, radius: float, height: float,
		count: int, doors: Array, status: StandardMaterial3D, energy: float,
		range_m: float, node_name: String) -> void:
	var root := Node3D.new()
	root.name = node_name
	add_child(root)
	for i in count:
		var angle := TAU * (float(i) + 0.5) / float(count)
		if doors.any(func(dv): return _in_door(angle, dv, radius, gate_half + 2.0)):
			continue
		var basis := _radial_basis(angle)
		var at := center + Vector3(cos(angle) * (radius - 0.3), height - 0.85,
			sin(angle) * (radius - 0.3))
		LookMeshKit.mi(root, LookMeshKit.box(Vector3(0.55, 0.34, 0.12)), status, at, basis)
		var lamp := OmniLight3D.new()
		lamp.light_color = _col("wall_lamp", "#ffe1ac")
		lamp.light_energy = energy * _lamp_scale()
		lamp.omni_range = range_m
		lamp.shadow_enabled = false
		lamp.position = at - Vector3(cos(angle) * 1.2, 0.2, sin(angle) * 1.2)
		root.add_child(lamp)


## The town under the dome: the grey sky gives little light through the glass and
## the sun is low or gone half the day, and the wall lamps only reach the edge.
## Flood lamps hang from the dome on cables over a grid across the whole floor
## (none over a roof), so the streets, the square and the homes stay lit. Issue
## #1016: none within DARK_CLEAR_M of a cantina with its house lights down
## (AZ-406's): they have no shadows, so they would light it through its roof. One
## that falls there moves out to the nearest edge of that clearing instead (the
## square in front of the door stays lit), unless that is over a roof or next to
## another lamp.
func _town_floods(dm: Dictionary, dim: float, status: StandardMaterial3D, cable: Material, node_name: String, fixtures := true) -> void:
	var root := Node3D.new()
	root.name = node_name
	add_child(root)
	var roofs: Array = []
	for b in demo.town.boxes():
		if str(b.get("kind", "")) in ["wall", "solid"] and float(b.max[1]) > 2.5:
			roofs.append(Rect2(float(b.min[0]), float(b.min[2]), float(b.max[0]) - float(b.min[0]),
				float(b.max[2]) - float(b.min[2])).grow(1.5))
	var dark := _dark_cantina()
	var step := 15.0
	var r: float = dm.r
	var c: Vector3 = dm.c
	# Issue #949: hung 4 m over the bulb's highest floor (a catwalk, a terrace), not into it.
	var lamp_y := maxf(wall_h + 3.0, _top_floor(dm) + 4.0)
	var n := int(ceil(r / step))
	var spots: Array = []
	var moved: Array = []
	for i in range(-n, n + 1):
		for k in range(-n, n + 1):
			var off := Vector2(i * step, k * step)
			if off.length() > r - 6.0:
				continue
			var q := Vector2(c.x + off.x, c.z + off.y)
			if dark.has_point(q):
				moved.append(_out_of(dark, q))
			else:
				spots.append(q)
	for q in moved:
		if (q - Vector2(c.x, c.z)).length() <= r - 6.0 and spots.all(func(o): return (o as Vector2).distance_to(q) >= step * 0.5):
			spots.append(q)
	for q in spots:
		var off: Vector2 = (q as Vector2) - Vector2(c.x, c.z)
		var at := Vector3(q.x, lamp_y, q.y)
		var over_roof := false
		for rr in roofs:
			if (rr as Rect2).has_point(q):
				over_roof = true
				break
		if over_roof:
			continue
		var top := dome_top(dm, off.length())
		if fixtures:
			LookMeshKit.mi(root, LookMeshKit.box(Vector3(0.06, top - lamp_y, 0.06)), cable, Vector3(at.x, (lamp_y + top) * 0.5, at.z))
			LookMeshKit.mi(root, LookMeshKit.box(Vector3(1.4, 0.18, 1.4)), status, at)
		var lamp := OmniLight3D.new()
		lamp.light_color = _col("flood", "#f2f4f7")
		lamp.light_energy = 2.2 * dim * _lamp_scale()
		lamp.omni_range = 21.0
		lamp.omni_attenuation = 0.7
		lamp.shadow_enabled = false
		lamp.position = at - Vector3(0, 0.6, 0)
		root.add_child(lamp)


const DARK_CLEAR_M := 12.0


## Issue #1016: `q` moved straight out to the nearest edge of `rect`.
static func _out_of(rect: Rect2, q: Vector2) -> Vector2:
	var to := [rect.position.x - q.x, rect.end.x - q.x, rect.position.y - q.y, rect.end.y - q.y]
	var best := 0
	for i in 4:
		if absf(to[i]) < absf(to[best]):
			best = i
	return q + (Vector2(to[best], 0) if best < 2 else Vector2(0, to[best]))


## Issue #1016: the cantina's floor plan grown by DARK_CLEAR_M, when its house
## lights are down ("cantina": { "dim" } under 1); else an empty rect.
func _dark_cantina() -> Rect2:
	if float((demo.town.data.get("cantina", {}) as Dictionary).get("dim", 1.0)) >= 1.0:
		return Rect2()
	for z in demo.town.zones():
		if str(z.get("id", "")) == "cantina":
			return Rect2(float(z.min[0]), float(z.min[1]), float(z.max[0]) - float(z.min[0]), float(z.max[1]) - float(z.min[1])).grow(DARK_CLEAR_M)
	return Rect2()


## The highest floor top inside dome `dm` (0 for a flat one).
func _top_floor(dm: Dictionary) -> float:
	var top := 0.0
	for b in demo.town.boxes():
		if str(b.get("kind", "")) in ["floor", "ramp"] and str(b.get("zone", "")) == "dome_%s" % dm.id:
			top = maxf(top, float(b.max[1]))
	return top


## The pit floor sits 6 m under the rock with the liner's lamps far above it:
## a ring of flood lamps low on the bowl wall (clear of the ramps) and one
## big fill over the middle light the floor, the pads and the ships on them.
func _pit_floor_lights(status: StandardMaterial3D) -> void:
	var root := Node3D.new()
	root.name = "PitFloorLights"
	add_child(root)
	var floor_y := pit_c.y - 6.0
	var count := 12
	for i in count:
		var angle := TAU * (float(i) + 0.5) / float(count)
		if absf(sin(angle) * pit_r) < 5.0 or halls.any(func(hl): return _in_door(angle, hl.d, pit_r, 5.0)):
			continue                   # clear of the ramps
		var basis := _radial_basis(angle)
		basis = Basis(-basis.x, basis.y, -basis.z)
		var at := pit_c + Vector3(cos(angle) * (pit_r - 0.1), floor_y - pit_c.y + 3.2,
			sin(angle) * (pit_r - 0.1))
		LookMeshKit.mi(root, LookMeshKit.box(Vector3(0.9, 0.3, 0.12)), status, at, basis)
		var lamp := OmniLight3D.new()
		lamp.light_color = _col("pit_lamp", "#ffe6bd")
		lamp.light_energy = 1.8 * _lamp_scale()
		lamp.omni_range = 20.0
		lamp.omni_attenuation = 0.7
		lamp.shadow_enabled = false
		lamp.position = at - Vector3(cos(angle) * 1.5, 0.0, sin(angle) * 1.5)
		root.add_child(lamp)
	var fill := OmniLight3D.new()
	fill.name = "PitFill"
	fill.light_color = _col("pit_lamp", "#fff0d8") if st.get("look", {}).has("pit_lamp") else Color("#fff0d8")
	fill.light_energy = 1.4 * _lamp_scale()
	fill.omni_range = pit_r + 8.0
	fill.omni_attenuation = 0.5
	fill.shadow_enabled = false
	fill.position = Vector3(pit_c.x, floor_y + 11.0, pit_c.z)
	root.add_child(fill)


func _pit_shield() -> void:
	var top := MeshInstance3D.new()
	top.name = "PitShield"
	var cm := CylinderMesh.new()
	cm.top_radius = pit_r
	cm.bottom_radius = pit_r
	cm.height = 0.1
	cm.radial_segments = 64
	top.mesh = cm
	top.material_override = _shield_mat(Vector3(pit_r * 2.0, 0.1, pit_r * 2.0), true)
	top.position = pit_c + Vector3(0, liner_h, 0)
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(top)
	shields.append(top)


func _glass() -> StandardMaterial3D:
	var g := StandardMaterial3D.new()
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.albedo_color = Color(0.72, 0.88, 0.96, 0.12)
	g.metallic = 0.3
	g.roughness = 0.05
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	return g


## Issue #261: the club dome's smoked glass: dark, still see-through to the stars.
func _club_glass() -> StandardMaterial3D:
	var g := _glass()
	g.albedo_color = Color(0.08, 0.06, 0.12, 0.55)
	g.roughness = 0.1
	return g


## The cruiser bay's shield look: scan lines and a glowing rim round its frame.
func _shield_mat(size: Vector3, disc := false) -> ShaderMaterial:
	var r := minf(3.0, minf(size.x if disc else size.y, size.z) * 0.1)
	return LookMaterials.energy_shield(size, Vector3(r, 0, r) if disc else Vector3(0, r, r), Vector3.RIGHT if disc else Vector3.UP, disc)


func _shield(n: String, at: Vector3, size: Vector3, basis := Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _shield_mat(size)
	mi.position = at
	mi.basis = basis
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	shields.append(mi)
	return mi


## Triangles as a mesh (flat normals), optionally both faces.
func _mesh(n: String, tris: PackedVector3Array, mat: Material, both: bool) -> MeshInstance3D:
	# Issue #949: straight into arrays (no SurfaceTool, a vertex at a time), so a
	# dome's glass is quick enough to build in a frame from open space.
	var per := 6 if both else 3
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(tris.size() / 3 * per)
	norms.resize(verts.size())
	var k := 0
	for t in range(0, tris.size(), 3):
		var a := tris[t]
		var b := tris[t + 1]
		var c := tris[t + 2]
		var nrm := (b - a).cross(c - a).normalized()
		verts[k] = a
		verts[k + 1] = b
		verts[k + 2] = c
		norms[k] = -nrm
		norms[k + 1] = -nrm
		norms[k + 2] = -nrm
		if both:
			verts[k + 3] = a
			verts[k + 4] = c
			verts[k + 5] = b
			norms[k + 3] = nrm
			norms[k + 4] = nrm
			norms[k + 5] = nrm
		k += per
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var am := ArrayMesh.new()
	if verts.size() > 0:
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = am
	mi.material_override = mat
	add_child(mi)
	return mi


## The floor inside each ring drawn round (the square paving under it hidden), and
## the tunnels' and the pit ring's decks in metal.
func _floors(mats: LookMaterials) -> void:
	var paving := mats.paving(2.4)
	for i in domes.size():
		var dm: Dictionary = domes[i]
		var sq := demo.get_node_or_null("Town/%s/Mesh" % ("ground" if i == 0 else "dome_%s_ground" % dm.id)) as MeshInstance3D
		if sq != null:
			sq.visible = false
		elif i > 0:
			continue                   # issue #949: a bulb with its own floors (the dug barracks): they are drawn as deck
		var disc := MeshInstance3D.new()
		disc.name = _nm("StationFloor", i)
		var cm := CylinderMesh.new()
		cm.top_radius = dm.r
		cm.bottom_radius = dm.r
		cm.height = 0.5
		cm.radial_segments = 96
		disc.mesh = cm
		disc.material_override = paving
		disc.position = (dm.c as Vector3) + Vector3(0, -0.25, 0)
		add_child(disc)
	var deck := mats.hull(-50.0, 2.0)
	var ids := ["hall_floor", "bay_ground_n", "bay_ground_s", "bay_ground_w", "bay_ground_e"]
	for i in range(1, domes.size()):
		ids.append("hall_%s_floor" % domes[i].id)
		if domes[i].back != Vector2.ZERO:
			ids.append("dome_%s_apron" % domes[i].id)      # the speeders' apron outside its back door
	# Issue #949: a bulb's own floors, catwalks, terraces and ramps are deck plate too.
	for b in demo.town.boxes():
		if str(b.get("kind", "")) in ["floor", "ramp"] and str(b.get("zone", "")).begins_with("dome_") \
				and not str(b.id).ends_with("_ground"):
			ids.append(str(b.id))
	for id in ids:
		var mi := demo.get_node_or_null("Town/%s/Mesh" % id) as MeshInstance3D
		if mi != null:
			mi.material_override = deck


## Ribs over a dome: every eighth meridian and three rings.
func _dome_ribs(dm: Dictionary, metal: Material) -> void:
	var stl := SurfaceTool.new()
	stl.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mid := (dm.c as Vector3) + Vector3(0, wall_h, 0)
	for j in range(0, DOME_SEG, 8):
		for i in DOME_RINGS:
			_strip(stl, mid, _dome_point(dm, i, j), _dome_point(dm, i + 1, j), 0.22)
	for i in [0, DOME_RINGS / 3, 2 * DOME_RINGS / 3]:
		for j in DOME_SEG:
			_strip(stl, mid, _dome_point(dm, i, j), _dome_point(dm, i, j + 1), 0.18)
	var mi := MeshInstance3D.new()
	mi.name = "DomeRibs" if dm.id == "town" else "DomeRibs_%s" % dm.id
	mi.mesh = stl.commit()
	mi.material_override = metal
	add_child(mi)


func _strip(stl: SurfaceTool, mid: Vector3, a: Vector3, b: Vector3, w: float) -> void:
	var out := ((a + b) * 0.5 - mid).normalized()
	var side := (b - a).cross(out).normalized() * w
	var o := out * 0.06
	for v in [a - side + o, b - side + o, b + side + o, a - side + o, b + side + o, a + side + o]:
		stl.set_normal(out)
		stl.add_vertex(v)
	for v in [a - side - o, b + side - o, b - side - o, a - side - o, a + side - o, b + side - o]:
		stl.set_normal(-out)
		stl.add_vertex(v)


## A tunnel: metal sills and headers with wide windows between, posts, a roof,
## strip lights down both sides of the ceiling and lamps along it, and the square
## shield it opens through onto the pit floor.
func _dress_hall(hl: Dictionary, i: int, metal: Material, glass: Material, _env: LookEnvironment, mats: LookMaterials) -> void:
	var root := Node3D.new()
	root.name = _nm("Hallway", i)
	add_child(root)
	var a := float(hl.s_far) + 0.6
	var rim := float(hl.s_rim)
	var e := float(hl.s_end)
	var hw := float(hl.hw)
	var h := float(hl.h)
	var bottom := pit_c.y - 6.0
	for sg in [-1.0, 1.0]:
		var t: float = sg * (hw + 0.15)
		LookMeshKit.mi(root, LookMeshKit.box(_hsize(hl, a - rim, 1.0, 0.3)), metal, _hp(hl, (a + rim) * 0.5, 0.5, t))
		LookMeshKit.mi(root, LookMeshKit.box(_hsize(hl, rim - e, 1.0 - bottom, 0.3)), metal, _hp(hl, (rim + e) * 0.5, (bottom + 1.0) * 0.5, t))
		LookMeshKit.mi(root, LookMeshKit.box(_hsize(hl, a - e, 0.8, 0.3)), metal, _hp(hl, (a + e) * 0.5, h - 0.4, t))
		LookMeshKit.mi(root, LookMeshKit.box(_hsize(hl, a - e, h - 1.8, 0.08)), glass, _hp(hl, (a + e) * 0.5, (1.0 + h - 0.8) * 0.5, t))
		var s := a - 4.0
		while s > e:
			var low := bottom if s < rim else 0.0
			LookMeshKit.mi(root, LookMeshKit.box(_hsize(hl, 0.25, h - low, 0.35)), metal, _hp(hl, s, low * 0.5 + h * 0.5, t))
			s -= 4.0
	LookMeshKit.mi(root, LookMeshKit.box(_hsize(hl, a - e, 0.3, hw * 2.0 + 0.6)), metal, _hp(hl, (a + e) * 0.5, h + 0.15, 0.0))
	# The gate's frame, a trim reveal round the opening on both faces.
	for b in _gate_frame_boxes(hl):
		LookMeshKit.mi(root, LookMeshKit.box(b[1]), metal, b[0])
	var trim := mats.flat(Color("#899195"), 0.6, 0.7)
	for fs in [float(hl.s_far) + 1.03, float(hl.s_far) - 0.43]:
		for sg in [-1.0, 1.0]:
			LookMeshKit.mi(root, LookMeshKit.box(_hsize(hl, 0.06, h + 0.24, 0.24)), trim, _hp(hl, fs, (h + 0.24) * 0.5, sg * (hw + 0.12)))
		LookMeshKit.mi(root, LookMeshKit.box(_hsize(hl, 0.06, 0.24, hw * 2.0 + 0.48)), trim, _hp(hl, fs, h + 0.12, 0.0))
	# The end wall round its shield (the same boxes as the collider).
	var boxes := _hall_boxes(hl)
	for k in range(boxes.size() - 3, boxes.size()):
		LookMeshKit.mi(root, LookMeshKit.box(boxes[k][1]), metal, boxes[k][0])
	# A square shield filling the end wall's whole opening (floor to the lintel).
	var top: float = boxes[boxes.size() - 3][0].y - boxes[boxes.size() - 3][1].y * 0.5
	var jamb: Vector3 = boxes[boxes.size() - 1][1]
	var door_w: float = hw * 2.0 - (jamb.z if absf((hl.d as Vector2).x) > 0.5 else jamb.x) * 2.0
	_shield(_nm("HallShield", i), _hp(hl, e - 0.15, (bottom + top) * 0.5, 0.0), Vector3(0.08, top - bottom, door_w),
		_turn_to(hl.d))
	# Lights: two glowing strips under the roof, and a lamp every 7 m, always on
	# (see _station_lighting); past the rim the floor drops beside the ramp, so a
	# second lamp hangs lower there.
	var lamp_glow := mats.glow(Color("#bfefff"))
	lamp_glow.emission_energy_multiplier = 3.2
	for sg in [-1.0, 1.0]:
		LookMeshKit.mi(root, LookMeshKit.box(_hsize(hl, a - e, 0.08, 0.25)), lamp_glow, _hp(hl, (a + e) * 0.5, h - 0.05, sg * (hw - 0.6)))
	var s := a - 3.5
	while s > e:
		_hall_lamp(root, _hp(hl, s, h - 0.6, 0.0))
		if s < rim:
			_hall_lamp(root, _hp(hl, s, lerpf(0.0, bottom, clampf((rim - s) / maxf(rim - e, 0.1), 0.0, 1.0)) + 2.6, 0.0))
		s -= 7.0


func _hall_lamp(root: Node3D, at: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color("#d8f4ff")
	l.light_energy = 1.8
	l.omni_range = 12.0
	l.omni_attenuation = 0.8
	l.shadow_enabled = false
	l.position = at
	root.add_child(l)


func _dress_boulders() -> void:
	if boulders.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = boulders.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var look: Dictionary = surface.get("look", {})
	var base := Color(str(look.get("rock_mid", "#76767b")))
	for i in boulders.size():
		var b: Dictionary = boulders[i]
		var xf: Transform3D = b.xform
		mm.set_instance_transform(i, Transform3D(xf.basis * Basis.from_scale(b.size), xf.origin))
		mm.set_instance_color(i, base * rng.randf_range(0.7, 1.15))
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = LookEnvironment.make_noise_texture(256, 75, 0.05)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.4, 0.4, 0.4)
	m.roughness = 1.0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BoulderLook"
	mmi.multimesh = mm
	mmi.material_override = m
	add_child(mmi)


# ------------------------------------------------------------------ issue #949: the field port's bulbs

## What a bulb's parts draw that no building look does (town boxes with "draw"):
## the breaker yard's hull, decks, bridges, scaffold and props (issue #1015,
## BreakerYard, from the bulb's "hull" block; the boxes it lays are hidden under
## its own drawing and its ladders are climbable) and the hydro garden's beds
## ("bed": a planter with a grow light hung over it). Each kind is one or two
## batched meshes; the beds' light is a few lamps.
func _dress_bulbs(mats: LookMaterials, env: LookEnvironment) -> void:
	var grow := PrimBatch.new()
	var beds: Array = []
	# Issue #1014: a farm bulb's crops, pipes, tanks and harvest (FarmDressing),
	# from its station block's "farm" numbers; ramps break its pipes.
	var farm_cfg := {}
	for w in st.get("domes", []):
		if w.has("farm"):
			farm_cfg["dome_" + str(w.id)] = w.farm
	var farms := {}
	var ramps := {}
	# Issue #1015: a breaker yard per bulb with a hull.
	var yards := {}
	for w in st.get("domes", []):
		if w.has("hull"):
			var cv: Array = w.center
			var gv: Array = w.gate
			var y := BreakerYard.new(w.hull, Vector3(float(cv[0]), 0.0, float(cv[2])), Vector2(float(gv[0]), float(gv[1])))
			y.build()
			yards["dome_" + str(w.id)] = y
	if not farm_cfg.is_empty():
		for b in demo.town.boxes():
			if str(b.get("kind", "")) == "ramp" and farm_cfg.has(str(b.get("zone", ""))):
				(ramps.get_or_add(str(b.zone), []) as Array).append(
					[Vector3(float(b.min[0]), float(b.min[1]), float(b.min[2])), Vector3(float(b.max[0]), float(b.max[1]), float(b.max[2]))])
	for b in demo.town.boxes():
		var draw := str(b.get("draw", ""))
		if draw == "":
			continue
		var mn := Vector3(float(b.min[0]), float(b.min[1]), float(b.min[2]))
		var mx := Vector3(float(b.max[0]), float(b.max[1]), float(b.max[2]))
		var zone := str(b.get("zone", ""))
		var farm: FarmDressing = null
		if farm_cfg.has(zone):
			if not farms.has(zone):
				farms[zone] = FarmDressing.new(farm_cfg[zone])
			farm = farms[zone]
		match draw:
			"deck", "bridge", "scaffold", "hull_wall", "scrap":
				var grey := demo.get_node_or_null("Town/%s/Mesh" % str(b.id)) as MeshInstance3D
				if grey != null:
					grey.visible = false
				if draw == "scrap" and yards.has(zone):
					(yards[zone] as BreakerYard).add_scrap(mn, mx, str(b.get("style", "bin")))
			"bed":
				beds.append([mn, mx])
				var top := mx.y
				var along_x := mx.x - mn.x >= mx.z - mn.z
				var len := (mx.x - mn.x) if along_x else (mx.z - mn.z)
				var mid := Vector3((mn.x + mx.x) * 0.5, top + 2.4, (mn.z + mx.z) * 0.5)
				grow.add_box(Vector3(len - 1.0, 0.18, 0.6) if along_x else Vector3(0.6, 0.18, len - 1.0), Transform3D(Basis.IDENTITY, mid))
				if farm != null:
					farm.add_bed(mn, mx, str(b.get("crop", "low")), str(b.id))
			"terrace":
				if farm != null:
					farm.add_terrace(mn, mx, str(b.get("face", "")), ramps.get(zone, []))
			"tank", "harvest":
				var grey := demo.get_node_or_null("Town/%s/Mesh" % str(b.id)) as MeshInstance3D
				if grey != null:
					grey.visible = false
				if farm != null and draw == "tank":
					farm.add_tank(mn, mx)
				elif farm != null:
					farm.add_harvest(mn, mx, str(b.get("style", "crates")), str(b.id))
	for zone in yards:
		var root := Node3D.new()
		root.name = "BreakerYard_" + str(zone)
		add_child(root)
		var yard: BreakerYard = yards[zone]
		yard.commit(root, mats, _lamp_scale())
		for spec in yard.ladder_specs():
			Ladders.add(self, spec)      # climbable (PlayerClimber), in this node's frame: the town's
	for zone in farms:
		var root := Node3D.new()
		root.name = "Farm_" + str(zone)
		add_child(root)
		(farms[zone] as FarmDressing).commit(root, mats)
	if beds.is_empty():
		return
	var soil := mats.flat(Color("#3a2c1e"), 0.95, 0.0)
	for b in demo.town.boxes():
		if str(b.get("draw", "")) == "bed":
			var mi := demo.get_node_or_null("Town/%s/Mesh" % str(b.id)) as MeshInstance3D
			if mi != null:
				mi.material_override = soil
	var gl := mats.glow(_col("grow", "#9cff7a"))
	gl.emission_energy_multiplier = 2.2
	_batch("GrowLights", grow, gl)
	var root := Node3D.new()
	root.name = "GrowLamps"
	add_child(root)
	for bd in beds:
		var mn: Vector3 = bd[0]
		var mx: Vector3 = bd[1]
		var lamp := OmniLight3D.new()
		lamp.light_color = _col("grow", "#9cff7a").lerp(Color.WHITE, 0.5)
		lamp.light_energy = 1.3 * _lamp_scale()
		lamp.omni_range = 11.0
		lamp.omni_attenuation = 0.8
		lamp.shadow_enabled = false
		lamp.position = Vector3((mn.x + mx.x) * 0.5, mx.y + 2.1, (mn.z + mx.z) * 0.5)
		root.add_child(lamp)


func _batch(n: String, pb: PrimBatch, mat: Material) -> void:
	if pb.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = pb.commit()
	mi.material_override = mat
	add_child(mi)
