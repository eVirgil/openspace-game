extends Node3D
## The Red Heights' city centres in the game (docs/planets/red_heights/PLAN.md).
## A planet with a `heights` block names a file (content/core/heights/<planet>.json,
## written by tools/planets/red_heights_layout.py). DesertLandforms stands its
## peaks; this node dresses its `centres` with the city pieces
## (heights_city.gd, numbers in content/look/heights_city.json): blocks on every
## shelf of the centre's rock, footbridges, edge streets, towers.
##
## A centre is `far.sectors` wedges round its rock's middle:
##   - from the start: every block and tower section as a box in the ship's
##     ground (WorldGround, so a ship and a speeder know the roofs and walls),
##     and each wedge's plain far version, one mesh a material: the city's
##     shape from the air costs little;
##   - round each rock's foot the shanty belt (heights_city.json `shanty`), off
##     the roads, the lift's side and the neighbouring rocks, a wedge at a time
##     the same way;
##   - by sight: a wedge's full version (windows, ledges, rails, signs) and its
##     colliders, a wedge a step, once the camera is within far_m and `LEAD_M`;
##     from then the far version draws only past far.far_m.
## A centre with a `road` (the Crown, under the port) has a lit road down from
## its top to the valley floor: a mountain town's road up (HillRamp, Settlements'
## pieces) on piers of its own, ground and solid from the start. The planet's
## valley roads leave from its foot (RoadNetwork's "port" end).
## A centre with `hide_low` (the Crown) has a wide top the player stands on:
## from up there the top itself hides what stands low on the shelves and the
## shanty, so a wedge keeps those as nodes of their own and they are not drawn
## while the eye is on the top (one small check a frame for that centre; nothing
## else here ticks).
## A centre that stands on a place's rock (its `rock` is "butte_<place>") keeps
## the place's top clear (the town is there) and the gate's side open (its lift
## and bridge). Render rules: kit boxes merged a material, glows not lights.

const City := preload("res://src/systems/world/heights_city.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
## How far before a wedge's full version shows it is built.
const LEAD_M := 160.0
## Half the width kept clear along the gate's side of a place's rock.
const GATE_KEEP_M := 9.0

var demo                           ## town_demo.gd, may be null (tests)
var ground: WorldGround
var planet: Dictionary = {}
var data: Dictionary = {}          ## the heights file
var centres: Array = []            ## { id, look, plan, rock, gate, seed, towers, wedges: [{ far, near, box, at }] }
var boxes := 0                     ## boxes put in the ship's ground
var shapes := 0                    ## box colliders made so far (the near wedges')
var shacks := 0                    ## shacks in the shanty belts
var _queue: Array = []
var _watched: Array = []           ## the centres with `hide` (see _process)
var _started := false
var _whole := false


## Has the planet any city centre to dress?
static func on_planet(planet_cfg: Dictionary) -> bool:
	return not (DesertLandforms.heights_of(planet_cfg.get("cfg", planet_cfg)).get("centres", []) as Array).is_empty()


func setup(town_demo, world_ground: WorldGround, planet_cfg: Dictionary) -> void:
	demo = town_demo
	ground = world_ground
	planet = planet_cfg
	data = DesertLandforms.heights_of(planet.get("cfg", planet))
	name = "Heights"


## Everything now (a staged handoff calls build_step once a frame instead).
func build() -> void:
	_whole = true
	while not build_step():
		pass


## The next piece: a centre's ground boxes and far version, or one wedge's full
## version. True once what can be seen is built.
func build_step() -> bool:
	if not _started:
		_start()
	_take_in_sight()
	if _queue.is_empty():
		return true
	(_queue.pop_front() as Callable).call()
	return _queue.is_empty()


## After the first build: the next wedge that has come into sight. True if it built one.
func late_step() -> bool:
	if not _started:
		return false
	_take_in_sight()
	if _queue.is_empty():
		return false
	(_queue.pop_front() as Callable).call()
	return true


# ------------------------------------------------------------------ the plan

## Every centre on its rock: the rock's frame (RockMountain's mesh frame) and
## its towers placed on the shelves under them.
func _start() -> void:
	_started = true
	var sp := ground.sphere() if ground != null else null
	if sp == null or data.is_empty():
		return
	var lf: Dictionary = demo.landforms.data if demo != null and demo.get("landforms") != null \
		and not (demo.landforms.data as Dictionary).is_empty() else DesertLandforms.load_for(planet)
	var spots := {}
	for m in DesertLandforms.mountain_spots(lf, sp):
		spots[str(m.id)] = m
	var roads: Array = demo.roads.roads if demo != null and demo.get("roads") != null else RoadNetwork.plan(planet, sp)
	var k := 0
	var ways: Array = []
	for c in data.get("centres", []):
		k += 1
		var m: Dictionary = spots.get(str(c.rock), {})
		if m.is_empty():
			continue
		var e := site(c, sp, m, k)
		var w := way_of(c, sp, m)
		if not w.is_empty():
			way_piers(w, sp, roads)
			e["way"] = w
			ways.append(w)
		centres.append(e)
	for e in centres:
		e["keep"] = keep_out(e, sp, spots.values(), roads, ways)
		e["bins"] = City.keep_bins(e.keep)
		# No tower through a road in the air.
		e.towers = (e.towers as Array).filter(func(t): return not City.in_keep(e.keep, Vector2(t.xf.origin.x, t.xf.origin.z),
			0.0, Vector2.ONE * float(t.w) * 0.7, float(t.xf.origin.y) + float(t.h), true))
		_queue.append(_far.bind(e))
	_watched = centres.filter(func(e): return e.has("hide"))
	set_process(not _watched.is_empty() and demo != null and demo.has_method("sight_eye"))


## A centre on its rock: { id, look, plan, rock (the mesh's frame), gate (it
## stands on a place's rock), seed, towers: [{ xf (in the rock's frame), h, w,
## look, i, sector }] }.
static func site(c: Dictionary, sp: PlanetSphere, m: Dictionary, seed: int) -> Dictionary:
	var p: Dictionary = m.plan
	var g: Transform3D = RockMountain.placement(sp, m.map, p).frame
	var rock := rock_frame(sp, m)
	var gate := str(c.rock).begins_with("butte_") or bool(c.get("gate", false))
	var n := int(City.data().far.sectors)
	var min_h := float(City.data().tower.min_h)
	var inv := rock.affine_inverse()
	var towers: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var i := 0
	for t in c.get("towers", []):
		i += 1
		var yaw := rng.randf() * TAU
		# [m east, m south] of the middle on the map, onto the rock's own frame.
		var local := inv * (g * Vector3(float(t[0]), 0.0, float(t[1])))
		var at := Vector2(local.x, local.z)
		var base := City.rock_height(p, at)
		if gate and (base > float(p.height) - 0.5 or (at.x > 0.0 and absf(at.y) < GATE_KEEP_M + float(t[3]))):
			continue                  # the place's own top, and its lift's side
		towers.append({ "xf": Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, base, at.y)),
			"h": maxf(min_h, float(t[2]) - base), "w": float(t[3]), "look": str(t[4]), "i": seed * 100 + i,
			"sector": City.sector_of(at, n) })
	var e := { "id": str(c.id), "look": str(c.get("look", "stone")), "plan": p, "rock": rock, "gate": gate,
		"noir_below": float(c.get("noir_below_m", 0.0)),
		"seed": seed, "towers": towers, "map": m.map, "wedges": [] }
	if c.has("hide_low"):
		# The top's ground in the rock's frame, and what counts as low under it.
		var top := (inv * sp.surface_at((m.map as Vector2).x, (m.map as Vector2).y)).y
		e["hide"] = { "top": top, "within": float(c.hide_low.within_m), "under": float(c.hide_low.under_m),
			"low_y": top - float(c.hide_low.top_below_m), "on": false }
	return e


## A rock's mesh frame on the ground (RockMountain's placement, turned and sunk).
static func rock_frame(sp: PlanetSphere, m: Dictionary) -> Transform3D:
	var pl := RockMountain.placement(sp, m.map, m.plan)
	var g: Transform3D = pl.frame
	return Transform3D(g.basis * Basis(Vector3.UP, float(pl.yaw)), g.origin - g.basis.y * float(pl.sink))


# ------------------------------------------------------------------ the road down

## A centre's lit road down from its top to the valley floor (its `road` block:
## HillRamp's numbers, `from_m` where its bridge leaves the top, `lift_m` its deck
## over the top's ground), in the shape Settlements' way_up, way_parts and
## way_solids take: { id, height, kerb_h, ramp, rock, cfg, plan, piers: [] }.
## {} with no road.
static func way_of(c: Dictionary, sp: PlanetSphere, m: Dictionary) -> Dictionary:
	if not c.has("road"):
		return {}
	var rc: Dictionary = c.road
	var p: Dictionary = m.plan
	var rock := rock_frame(sp, m)
	var inv := rock.affine_inverse()
	var mid: Vector2 = m.map
	# The top it leaves from: the ground under its bridge's first stretch (the
	# port's plateau, outside its gate), and `lift_m` over the highest of it.
	var from := float(rc.get("from_m", 200.0))
	var top := -INF
	for i in 6:
		var q := sp.world_to_map(rock * Vector3(from + 3.0 * float(i), 0.0, 0.0))
		top = maxf(top, (inv * sp.surface_at(q.x, q.y)).y)
	top += float(rc.get("lift_m", 0.05))
	var r := float(p.radius) + float(rc.get("out_m", 16.0)) + float(rc.get("width_m", 10.0)) * 0.5
	var sand := func(a: float) -> float:
		var q := sp.world_to_map(rock * Vector3(cos(a) * r, 0.0, sin(a) * r))
		return (inv * sp.surface_at(q.x, q.y)).y
	var ramp := HillRamp.plan(rc, float(p.radius), top, from + 3.0, sand)
	return { "id": str(c.id), "height": top, "kerb_h": float(rc.get("kerb_h", 0.8)), "ramp": ramp, "rock": rock,
		"cfg": rc, "plan": p, "piers": [] }


## Where the planet's roads leave the port from when it stands on a rock with a
## road down: `hub_m` on from that road's foot (RoadNetwork.road_ends: a
## junction). `spots`: the planet's mountains by id. {} with no such road.
static func port_end(cfg: Dictionary, sp: PlanetSphere, spots: Dictionary) -> Dictionary:
	for c in DesertLandforms.heights_of(cfg).get("centres", []):
		var m: Dictionary = spots.get(str(c.get("rock", "")), {})
		if not c.has("road") or m.is_empty():
			continue
		var w := way_of(c, sp, m)
		var a0 := float(w.ramp.start_angle)
		var r := float(w.ramp.radius)
		var at := Vector3(cos(a0) * r, 0.0, sin(a0) * r) + Vector3(sin(a0), 0.0, -cos(a0)) * float(c.road.get("hub_m", 26.0))
		var q := sp.world_to_map((w.rock as Transform3D) * at)
		return { "at": q, "centre": q, "junction": true }
	return {}


## The road's piers, into `w.piers` ([Transform3D in the rock's frame, size]): one
## under every `pier_every`-th piece down to a metre under the ground (moved on a
## piece, or left out, where a valley road passes under), and one every
## `bridge_pier_m` under the bridge where it runs over the rock's shelves.
static func way_piers(w: Dictionary, sp: PlanetSphere, roads: Array) -> void:
	var rc: Dictionary = w.cfg
	var rock: Transform3D = w.rock
	var inv := rock.affine_inverse()
	var size: Array = rc.get("pier", [2.6, 3.8])
	var every := maxi(1, int(rc.get("pier_every", 3)))
	var keep := float(rc.get("pier_road_keep_m", 9.0))
	var mid := sp.world_to_map(rock.origin)
	var near: Array = []
	for road in roads:
		for q: Vector2 in road.pts:
			if q.distance_to(mid) < float(w.ramp.radius) + 40.0:
				near.append(q)
	var clear := func(at: Vector3) -> bool:
		var q := sp.world_to_map(rock * at)
		for n: Vector2 in near:
			if q.distance_to(n) < keep:
				return false
		return true
	var piers: Array = w.piers
	var segs: Array = w.ramp.segments
	var i := every - 1
	while i < segs.size():
		for j: int in [i, i + 1, i - 1]:
			if j >= segs.size() or not clear.call((segs[j].xf as Transform3D).origin):
				continue
			var xf: Transform3D = segs[j].xf
			var under := (float(segs[j].y0) + float(segs[j].y1)) * 0.5 - Settlements.SLAB
			var q := sp.world_to_map(rock * xf.origin)
			var foot := (inv * sp.surface_at(q.x, q.y)).y - 1.0
			if under - foot > 1.5:
				piers.append([xf * Transform3D(Basis.IDENTITY, Vector3(0, (under + foot) * 0.5, 0)), Vector3(float(size[0]), under - foot, float(size[1]))])
			break
		i += every
	var b: Dictionary = w.ramp.bridge
	var under := float(b.y) - Settlements.SLAB
	var step := float(rc.get("bridge_pier_m", 30.0))
	var x := float(b.x1) - float(w.ramp.width) - step
	while x > float(b.x0):
		var foot := City.rock_height(w.plan, Vector2(x, 0.0))
		if foot > 0.5 and under - foot > 3.0 and clear.call(Vector3(x, 0.0, 0.0)):
			piers.append([Transform3D(Basis.IDENTITY, Vector3(x, (under + foot - 1.0) * 0.5, 0)), Vector3(float(size[0]), under - foot + 1.0, float(size[1]))])
		x -= step


## What a road in the air keeps clear in centre `e`'s frame, as City.in_keep's
## circles: under each piece and along the bridge nothing as tall as the deck
## ([Vector2, radius, the height things stay under]); at a pier nothing at all.
static func way_keep(w: Dictionary, e: Dictionary) -> Array:
	var to: Transform3D = (e.rock as Transform3D).affine_inverse() * (w.rock as Transform3D)
	var reach := float(e.plan.radius) + float(City.data().shanty.out_m) + 30.0
	var half := float(w.ramp.width) * 0.5 + 4.0
	var out: Array = []
	for sg in w.ramp.segments:
		var o: Vector3 = (sg.xf as Transform3D).origin
		var l := to * Vector3(o.x, (float(sg.y0) + float(sg.y1)) * 0.5, o.z)
		if Vector2(l.x, l.z).length() < reach:
			out.append([Vector2(l.x, l.z), half, l.y - Settlements.SLAB - 2.5])
	# The run in to its foot, from where the valley's roads leave (port_end).
	var a0 := float(w.ramp.start_angle)
	var r := float(w.ramp.radius)
	var d := 0.0
	while d < float(w.cfg.get("hub_m", 26.0)) + 12.0:
		var l := to * (Vector3(cos(a0) * r, 0.0, sin(a0) * r) + Vector3(sin(a0), 0.0, -cos(a0)) * d)
		if Vector2(l.x, l.z).length() < reach:
			out.append([Vector2(l.x, l.z), half])
		d += 5.0
	var b: Dictionary = w.ramp.bridge
	var x := float(b.x0)
	while x <= float(b.x1):
		var l := to * Vector3(x, float(b.y), 0.0)
		if Vector2(l.x, l.z).length() < reach:
			out.append([Vector2(l.x, l.z), half, l.y - Settlements.SLAB - 2.5])
		x += 6.0
	for p in w.piers:
		var l := to * (p[0] as Transform3D).origin
		if Vector2(l.x, l.z).length() < reach:
			out.append([Vector2(l.x, l.z), maxf((p[1] as Vector3).x, (p[1] as Vector3).z) * 0.5 + 1.5])
	return out


## What the city on centre `e` keeps off, as circles in the rock's frame
## (City.in_keep: [Vector2, radius] or [Vector2, radius, the height things stay
## under]): every other rock's foot, every road within reach, and each road in
## the air (`ways`: way_of's).
static func keep_out(e: Dictionary, sp: PlanetSphere, mountains: Array, roads: Array, ways: Array = []) -> Array:
	var sh: Dictionary = City.data().shanty
	var reach := float(e.plan.radius) + float(sh.out_m) + 12.0
	var inv: Transform3D = (e.rock as Transform3D).affine_inverse()
	var here: Vector2 = e.map
	var out: Array = []
	for m in mountains:
		var r := float(m.plan.radius)
		if (m.map as Vector2).distance_to(here) > reach + r or (m.map as Vector2).distance_to(here) < 1.0:
			continue
		var l := inv * sp.surface_at((m.map as Vector2).x, (m.map as Vector2).y)
		out.append([Vector2(l.x, l.z), r + 1.5])
	var half := float(sh.road_half_m)
	for road in roads:
		var pts: PackedVector2Array = road.pts
		for i in range(1, pts.size()):
			if minf(pts[i - 1].distance_to(here), pts[i].distance_to(here)) > reach + pts[i - 1].distance_to(pts[i]):
				continue
			var n := maxi(1, int(pts[i - 1].distance_to(pts[i]) / 4.0))
			for j in n:
				var q := pts[i - 1].lerp(pts[i], float(j) / float(n))
				if q.distance_to(here) < reach:
					var l := inv * sp.surface_at(q.x, q.y)
					out.append([Vector2(l.x, l.z), half])
	for w in ways:
		out.append_array(way_keep(w, e))
	return out


# ------------------------------------------------------------------ building

func _mats() -> LookMaterials:
	var d = demo.get("decor") if demo != null else null
	if d != null and d.get("mats") != null:
		return d.mats
	return demo._flat_mats() if demo != null and demo.has_method("_flat_mats") else LookMaterials.new()


func _look():
	return demo.get("look") if demo != null else null


## A centre's far version planned, every wedge of it, and its boxes in the
## ship's ground. Each wedge's mesh is a step of its own after it.
func _far(e: Dictionary) -> void:
	var n := int(City.data().far.sectors)
	var mats := _mats()
	var kits: Array = []
	for j in n:
		kits.append(Kit.new(mats, _look()))
	var rock: Transform3D = e.rock
	var st: Dictionary = City.dress_centre(kits, mats, e.plan, rock, e.look, float(e.get("noir_below", 0.0)), e.seed, true, -1,
		GATE_KEEP_M if e.gate else 0.0, e.get("bins", []))
	var all: Array = st.boxes
	for t in e.towers:
		for b in City.tower(kits[int(t.sector)], mats, rock * (t.xf as Transform3D), float(t.h), float(t.w), str(t.look), int(t.i), true):
			all.append([(t.xf as Transform3D) * (b[0] as Transform3D), b[1]])
	var sh: Dictionary = City.shanty(kits, mats, e.plan, rock, e.look, e.seed, true, -1, e.gate, e.get("bins", []))
	all.append_array(sh.boxes)
	e["shacks"] = int(sh.shacks)
	shacks += int(sh.shacks)
	if ground != null:
		var i := 0
		for b in all:
			var hh: Vector3 = (b[1] as Vector3) * 0.5
			ground.add_box("heights/%s/%d" % [e.id, i], "building", -hh, hh, "", false, rock * (b[0] as Transform3D))
			i += 1
		if e.has("way"):
			boxes += _way_ground(e.way)
		ground.invalidate_index()
		boxes += all.size()
	e["blocks"] = int(st.blocks)
	if e.has("way"):
		_queue.push_front(_way_look.bind(e.way))
	for j in n:
		(e.wedges as Array).append({ "far": null, "near": null, "shanty": null, "box": AABB(), "at": Vector3.ZERO, "queued": false })
		_queue.push_front(_far_mesh.bind(e, n - 1 - j, kits[n - 1 - j]))


## One wedge's far version as meshes, a material each.
func _far_mesh(e: Dictionary, j: int, kit) -> void:
	var root := Node3D.new()
	root.name = "%sFar%d" % [str(e.id).to_pascal_case(), j]
	add_child(root)
	kit.flush_merged(root, e.rock)
	# Shown at every distance until the wedge's full version is built, so the
	# city never blinks out while a wedge waits its turn.
	var w: Dictionary = (e.wedges as Array)[j]
	w.box = City.wedge_box(root)
	w.at = (w.box as AABB).get_center()
	w.far = root


## The road down in the ship's ground: its pieces (a speeder rides them), its
## kerbs, its bridge and its piers. How many boxes.
func _way_ground(w: Dictionary) -> int:
	var rock: Transform3D = w.rock
	var n := 0
	for p in Settlements.way_up(w):
		ground.add_box("heights/%s/%s" % [w.id, p.id], str(p.kind), p.min, p.max, str(p.get("rise", "")), false, rock * (p.xf as Transform3D))
		n += 1
	for b in w.piers:
		var hh: Vector3 = (b[1] as Vector3) * 0.5
		ground.add_box("heights/%s/pier_%d" % [w.id, n], "building", -hh, hh, "", false, rock * (b[0] as Transform3D))
		n += 1
	return n


## The road down as meshes, a material each (deck, trim, lamp posts, lamp
## heads: glows, never lights), in the rock's frame; its colliders are the next
## steps, a body of Kit.SHAPES_PER_BODY each.
func _way_look(w: Dictionary) -> void:
	var mats := _mats()
	var kit = Kit.new(mats, _look())
	kit.solid = false
	var lk: Dictionary = City.data().way
	var trim := mats.flat(Color(str(lk.trim)), 0.8)
	kit._xf = w.rock
	Settlements.way_parts(kit, w, mats.paving(1.1), trim, func(_q: Vector3) -> float: return 0.0)
	for b in w.piers:
		var sz: Vector3 = b[1]
		kit.part(kit.box(sz.x, sz.y, sz.z), trim, (b[0] as Transform3D).origin, (b[0] as Transform3D).basis)
	Settlements.lamp_parts(kit, w.ramp.lamps, mats.flat(Color(str(lk.post)), 0.7, 0.3),
		City.glow(mats, Color(str(lk.glow)), float(lk.energy)), float(lk.lamp_h))
	var root := Node3D.new()
	root.name = "%sWay" % str(w.id).to_pascal_case()
	add_child(root)
	kit.flush_merged(root, w.rock)
	w["root"] = root
	var n := Settlements.way_up(w).size()
	for k in range(0, n, Kit.SHAPES_PER_BODY):
		_queue.push_front(_way_solid.bind(w, k))
	var piers: Array = (w.piers as Array).map(func(b): return [(w.rock as Transform3D) * (b[0] as Transform3D), b[1]])
	for k in range(0, piers.size(), Kit.SHAPES_PER_BODY):
		_queue.push_front(_solid.bind(root, piers.slice(k, k + Kit.SHAPES_PER_BODY)))
	shapes += n + piers.size()


func _way_solid(w: Dictionary, from: int) -> void:
	var body := StaticBody3D.new()
	body.name = "Way%d" % from
	Settlements.way_solids(body, w, from, Kit.SHAPES_PER_BODY)
	(w.root as Node3D).add_child(body)
	body.global_transform = w.rock


## Is the eye on a centre's wide top, where the top hides what stands low
## round it? (`on`: it was, so a little further before it is not.)
static func on_top(hide: Dictionary, rock: Transform3D, eye: Vector3, on: bool) -> bool:
	var l := rock.affine_inverse() * eye
	var h := l.y - float(hide.top)
	var ease := 1.0 if on else 0.0
	return Vector2(l.x, l.z).length() < float(hide.within) + 4.0 * ease and h < float(hide.under) + 1.5 * ease and h > -3.0


func _ready() -> void:
	set_process(false)


## The one thing checked a frame, and only for a centre with a wide top (the
## Crown): is the eye up on it? Its low parts are drawn or not on the change.
func _process(_dt: float) -> void:
	var eye: Vector3 = demo.sight_eye()
	for e in _watched:
		var on := on_top(e.hide, to_global_xf(e.rock), eye, bool(e.hide.on))
		if on != bool(e.hide.on):
			e.hide.on = on
			for w in e.wedges:
				for part in [w.get("low"), w.get("shanty")]:
					if part != null:
						(part as Node3D).visible = not on


func _take_in_sight() -> void:
	var eye: Vector3 = demo.sight_eye() if demo != null and demo.has_method("sight_eye") else Vector3.ZERO
	var fr: Dictionary = City.data().far
	var reach := float(fr.far_m) + float(fr.margin_m) + LEAD_M
	for e in centres:
		var ws: Array = e.wedges
		for j in ws.size():
			var w: Dictionary = ws[j]
			if w.far == null or bool(w.queued):
				continue                 # its far version first: the swap is off its box
			# The swap is measured from the box's middle, so is this.
			if _whole or eye.distance_to(to_global(w.at)) < reach:
				w.queued = true
				_queue.append(_near.bind(e, j))


## One wedge's full version planned; its meshes are the next step, its
## colliders the steps after.
func _near(e: Dictionary, j: int) -> void:
	var mats := _mats()
	var kit = Kit.new(mats, _look())
	var rock: Transform3D = e.rock
	var low = Kit.new(mats, _look()) if e.has("hide") else null
	City.dress_centre([kit], mats, e.plan, rock, e.look, float(e.get("noir_below", 0.0)), e.seed, false, j, GATE_KEEP_M if e.gate else 0.0,
		e.get("bins", []), low, float(e.hide.low_y) if e.has("hide") else -INF)
	for t in e.towers:
		if int(t.sector) == j:
			City.tower(kit, mats, rock * (t.xf as Transform3D), float(t.h), float(t.w), str(t.look), int(t.i))
	_queue.push_front(_shanty.bind(e, j))
	if low != null:
		_queue.push_front(_near_mesh.bind(e, j, low, "Low"))
	_queue.push_front(_near_mesh.bind(e, j, kit, "Near"))


## One wedge of the shanty belt planned; its meshes and colliders after it.
func _shanty(e: Dictionary, j: int) -> void:
	var mats := _mats()
	var kit = Kit.new(mats, _look())
	City.shanty([kit], mats, e.plan, e.rock, e.look, e.seed, false, j, e.gate, e.get("bins", []))
	_queue.push_front(_near_mesh.bind(e, j, kit, "Shanty"))


func _near_mesh(e: Dictionary, j: int, kit, what: String) -> void:
	var root := Node3D.new()
	root.name = "%s%s%d" % [str(e.id).to_pascal_case(), what, j]
	add_child(root)
	# The colliders in bodies of Kit.SHAPES_PER_BODY, a body a step (render rules:
	# never hundreds of shapes on one frame).
	var solids: Array = (kit._solids as Array).duplicate()
	kit._solids.clear()
	kit.flush_merged(root, e.rock)
	for k in range(0, solids.size(), Kit.SHAPES_PER_BODY):
		_queue.push_front(_solid.bind(root, solids.slice(k, k + Kit.SHAPES_PER_BODY)))
	var w: Dictionary = (e.wedges as Array)[j]
	City.set_range(root, w.box, false)
	shapes += solids.size()
	if what != "Near" and e.has("hide"):
		root.visible = not bool(e.hide.on)
	if what == "Shanty":
		w.shanty = root                 # the wedge is whole: its far version steps back
		City.set_range(w.far, w.box, true)
	elif what == "Low":
		w["low"] = root
	else:
		w.near = root


func to_global_xf(xf: Transform3D) -> Transform3D:
	return global_transform * xf if is_inside_tree() else xf


func _solid(root: Node3D, some: Array) -> void:
	var body := Kit._props_body()
	for sp in some:
		body.add_child(Kit._box_shape(sp))
	root.add_child(body)


## The centre with this id ({} when it is not here).
func centre(id: String) -> Dictionary:
	for e in centres:
		if str(e.id) == id:
			return e
	return {}
