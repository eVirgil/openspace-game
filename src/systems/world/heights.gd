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
## A centre that stands on a place's rock (its `rock` is "butte_<place>") keeps
## the place's top clear (the town is there) and the gate's side open (its lift
## and bridge). Render rules: kit boxes merged a material, glows not lights,
## nothing ticks here.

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
	for c in data.get("centres", []):
		k += 1
		var m: Dictionary = spots.get(str(c.rock), {})
		if m.is_empty():
			continue
		var e := site(c, sp, m, k)
		e["keep"] = keep_out(e, sp, spots.values(), roads)
		centres.append(e)
		_queue.append(_far.bind(e))


## A centre on its rock: { id, look, plan, rock (the mesh's frame), gate (it
## stands on a place's rock), seed, towers: [{ xf (in the rock's frame), h, w,
## look, i, sector }] }.
static func site(c: Dictionary, sp: PlanetSphere, m: Dictionary, seed: int) -> Dictionary:
	var p: Dictionary = m.plan
	var pl := RockMountain.placement(sp, m.map, p)
	var g: Transform3D = pl.frame
	var rock := Transform3D(g.basis * Basis(Vector3.UP, float(pl.yaw)), g.origin - g.basis.y * float(pl.sink))
	var gate := str(c.rock).begins_with("butte_")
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
	return { "id": str(c.id), "look": str(c.get("look", "stone")), "plan": p, "rock": rock, "gate": gate,
		"seed": seed, "towers": towers, "map": m.map, "wedges": [] }


## What the shanty belt round centre `e` keeps off, as circles in the rock's
## frame [Vector2, radius]: every other rock's foot and every road within reach.
static func keep_out(e: Dictionary, sp: PlanetSphere, mountains: Array, roads: Array) -> Array:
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
	var st: Dictionary = City.dress_centre(kits, mats, e.plan, rock, e.look, 0.0, e.seed, true, -1,
		GATE_KEEP_M if e.gate else 0.0)
	var all: Array = st.boxes
	for t in e.towers:
		for b in City.tower(kits[int(t.sector)], mats, rock * (t.xf as Transform3D), float(t.h), float(t.w), str(t.look), int(t.i), true):
			all.append([(t.xf as Transform3D) * (b[0] as Transform3D), b[1]])
	var sh: Dictionary = City.shanty(kits, mats, e.plan, rock, e.look, e.seed, true, -1, e.gate, e.get("keep", []))
	all.append_array(sh.boxes)
	e["shacks"] = int(sh.shacks)
	shacks += int(sh.shacks)
	if ground != null:
		var i := 0
		for b in all:
			var hh: Vector3 = (b[1] as Vector3) * 0.5
			ground.add_box("heights/%s/%d" % [e.id, i], "building", -hh, hh, "", false, rock * (b[0] as Transform3D))
			i += 1
		ground.invalidate_index()
		boxes += all.size()
	e["blocks"] = int(st.blocks)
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
	City.dress_centre([kit], mats, e.plan, rock, e.look, 0.0, e.seed, false, j, GATE_KEEP_M if e.gate else 0.0)
	for t in e.towers:
		if int(t.sector) == j:
			City.tower(kit, mats, rock * (t.xf as Transform3D), float(t.h), float(t.w), str(t.look), int(t.i))
	_queue.push_front(_shanty.bind(e, j))
	_queue.push_front(_near_mesh.bind(e, j, kit, "Near"))


## One wedge of the shanty belt planned; its meshes and colliders after it.
func _shanty(e: Dictionary, j: int) -> void:
	var mats := _mats()
	var kit = Kit.new(mats, _look())
	City.shanty([kit], mats, e.plan, e.rock, e.look, e.seed, false, j, e.gate, e.get("keep", []))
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
	if what == "Shanty":
		w.shanty = root                 # the wedge is whole: its far version steps back
		City.set_range(w.far, w.box, true)
	else:
		w.near = root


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
