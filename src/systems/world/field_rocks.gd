class_name FieldRocks
extends RefCounted
## Issue #880: an asteroid field's rocks, wrecks and the rock under each outpost,
## laid out from the "field" landmark of a planet on the field type (content/core/
## planets/types.json; the red system's field: content/core/planets/scatter_field.json).
##
## The same layout every time (the landmark's seed), and no look needed for it, so
## the colliders, the traces and the game agree:
##
##   - the home rock under the town's deck (the dock), level, its flat top a few
##     metres under the deck's keel slab
##   - one rock under each outpost (the field's "station" landmarks; their spots in
##     the station's own frame: outpost_rocks)
##   - issue #947: the playable layer, golden spiral arms ("arm") out from the home
##     rock (spiral), a hop apart (gap), mostly level with a few climbs and drops,
##     with clumps beside them; then short chains ("paths") from the nearest rock you
##     can hop to out to any outpost, wreck or the stranded pilot's far rock still
##     out of reach (hop_reach), so you can hop out to each on foot
##   - a cluster of rocks above and below the layer (cluster), and hundreds of small
##     ones that are only seen (small: no collision, they tumble)
##   - the wrecked cruisers among them (wrecks: posed like the belt's, BeltWrecks;
##     "wreck" landmarks the ground adds, or leaves for later on a no-fade handoff)
##
## Every big rock is one of VARIANTS shared meshes (a lumpy ball, squashed, its
## top cut flat so you can stand and land on it), scaled and turned. In the world
## each is a WorldGround box of kind "roof" in its own frame (ships bump into it
## and set down on its top: height_above) carrying its hull's points ("convex": the
## feet's collider, WorldScenery). Issue #947: no rock pulls you onto itself; the
## whole field shares one down (add_gravity).

const KIND := "field"
const VARIANTS := 6
const SQUASH := 0.72               ## a rock is this flat (y over x and z)
const TOP := 0.42                  ## its top is cut flat here (x its radius)
const LUMP := 0.55                 ## how lumpy (the noise's swing, x its radius)

static var _units: Array = []      ## per variant: { tris, points, box }
static var _cache := {}            ## planet id -> layout
static var _tasks := {}            ## planet id -> { task, out }: a layout being worked out on a worker (issue #948)


## The field landmark of a world's settings, or {}.
static func cfg_of(world: Dictionary) -> Dictionary:
	for lm in world.get("landmarks", []):
		if str((lm as Dictionary).get("kind", "")) == KIND:
			return lm
	return {}


# ------------------------------------------------------------------ the shared rocks

## Variant `v`'s rock at radius 1: { tris (every triangle's corners, in order),
## points (each corner once: the hull), box (its bounds) }.
static func unit(v: int) -> Dictionary:
	if _units.is_empty():
		for i in VARIANTS:
			_units.append(_make_unit(i))
	return _units[posmod(v, VARIANTS)]


static func _make_unit(v: int) -> Dictionary:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 14
	sm.rings = 8
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var noise := FastNoiseLite.new()
	noise.seed = 880 + v * 17
	noise.frequency = 0.9
	noise.fractal_octaves = 3
	var moved := PackedVector3Array()
	moved.resize(verts.size())
	var seen := {}
	var points := PackedVector3Array()
	var box := AABB()
	for i in verts.size():
		var d := verts[i].normalized()
		var k := 1.0 + noise.get_noise_3dv(d * 1.6) * LUMP
		var p := d * k
		p.y = minf(p.y * SQUASH, TOP)
		moved[i] = p
		var key := Vector3i(roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0))
		if not seen.has(key):
			seen[key] = true
			points.append(p)
			box = AABB(p, Vector3.ZERO) if points.size() == 1 else box.expand(p)
	var tris := PackedVector3Array()
	for i in idx:
		tris.append(moved[i])
	return { "tris": tris, "points": points, "box": box }


## A shared rock mesh (flat faces) for the looks.
static func unit_mesh(v: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for p in (unit(v).tris as PackedVector3Array):
		st.add_vertex(p)
	st.generate_normals()
	return st.commit()


## A rock's frame (its centre, turned; not scaled).
static func frame_of(rock: Dictionary) -> Transform3D:
	return Transform3D(rock.basis, rock.c)


## Its top's middle in the world (where you stand, where a ship sets down).
static func top_of(rock: Dictionary) -> Vector3:
	return frame_of(rock) * Vector3(0, TOP * float(rock.r), 0)


# ------------------------------------------------------------------ the layout

## The field laid out: { rocks: [{ id, c, r, basis, v, role, to? }], small: [{ c, r,
## basis, spin }], wrecks: [{ id, landmark, xf, level, pad }], deck: Rect2, home,
## sites: { pilot, crate } } (world points). `deck`: the town's floors (xz).
## The same for the same landmark and deck; kept per planet (cached()).
static func layout(world: Dictionary, sp: PlanetSphere, deck: Rect2) -> Dictionary:
	var lm := cfg_of(world)
	var out := { "rocks": [], "small": [], "wrecks": [], "deck": deck, "sites": {}, "cfg": lm }
	if lm.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lm.get("seed", 880))
	var rocks: Array = out.rocks
	# The dock: level under the deck, wide enough that the deck overhangs it a little.
	var hc: Dictionary = lm.get("home", {})
	var half := maxf(deck.size.x, deck.size.y) * 0.5
	var hr := maxf(30.0, half * float(hc.get("scale", 0.9)))
	var face := float(hc.get("face_y", -6.5))
	var dc := deck.get_center()
	var home := _rock("home", Vector3(dc.x, face - TOP * hr, dc.y), hr, Basis.IDENTITY, 0, "home")
	rocks.append(home)
	out["home"] = home
	# The outposts' rocks: each spot in its station's frame, the rock's top just under it.
	var targets: Array = []
	var spots: Array = lm.get("outpost_rocks", [])
	for slm in world.get("landmarks", []):
		if str((slm as Dictionary).get("kind", "")) != StationHull.LANDMARK_KIND or sp == null:
			continue
		var h := StationHull.for_id(str(slm.get("station", "")))
		if h == null:
			continue
		var sxf := h.frame_for(sp, slm, world)
		for j in spots.size():
			var s: Dictionary = spots[j]
			var r := float(s.get("radius", 40.0))
			var top := sxf * _v3(s.get("at", [0, -1.5, 0]))
			var rock := _rock("%s_rock_%d" % [str(slm.get("id", "")), j + 1], top - sxf.basis.y * TOP * r, r,
				sxf.basis, j + 1, "outpost")
			rock["outpost"] = str(slm.get("id", ""))
			rocks.append(rock)
			if j == 0:
				targets.append(rock)
	# The wrecks, posed like the belt's: `at` is the middle of the pad you come in on.
	for i in (lm.get("wrecks", []) as Array).size():
		var w := _wreck(lm.wrecks[i], i)
		out.wrecks.append(w)
		targets.append({ "c": w.pad, "r": 30.0, "id": w.id, "wreck": true, "w": w })
	# The stranded pilot's far rock.
	var pc: Dictionary = (lm.get("sites", {}) as Dictionary).get("pilot", {})
	if not pc.is_empty():
		var pr := float(pc.get("radius", 18.0))
		var prock := _rock("pilot_rock", _v3(pc.get("at", [0, 0, 0])) - Vector3.UP * TOP * pr, pr,
			_tilt(rng, 12.0), 3, "pilot")
		rocks.append(prock)
		targets.append(prock)
		out.sites["pilot"] = top_of(prock) + Vector3(0, 1.0, 0)
	var cc: Dictionary = (lm.get("sites", {}) as Dictionary).get("crate", {})
	if not cc.is_empty():
		out.sites["crate"] = _v3(cc.get("at", [0, 0, 0]))
	# Issue #947: the playable layer, golden spiral arms out from the dock, then
	# short hops out to anything an arm passes by.
	var avoid: Array = out.wrecks
	var path_r: Array = lm.get("path_radius", [12, 26])
	var gap: Array = lm.get("gap", [10, 24])
	var sc: Dictionary = lm.get("spiral", {})
	for k in int(sc.get("arms", 3)):
		_arm(rng, rocks, home, k, sc, gap, face, avoid)
	var reach := float(lm.get("hop_reach", 30.0))
	for t in targets:
		for pass_i in 8:
			var seen := _hops_from(rocks, home, reach)
			var by_gap: Array = []
			for i in seen:
				if str(rocks[i].role) == "cluster":
					continue
				by_gap.append([(rocks[i].c as Vector3).distance_to(t.c) - float(rocks[i].r) - float(t.r), i])
			by_gap.sort_custom(func(x, y): return x[0] < y[0])
			if by_gap.is_empty() or float(by_gap[0][0]) <= reach or reaches(rocks, seen, t, reach):
				break
			# Blocked from the nearest? Set off from one a little further round.
			_chain(rng, rocks, rocks[by_gap[mini(pass_i * 2, by_gap.size() - 1)][1]], t, path_r, gap, avoid)
	# Issue #947: the cluster, rocks above and below the layer, thinning outward.
	var cl: Dictionary = lm.get("cluster", {})
	var crad: Array = cl.get("radius", [10, 36])
	var above: Array = cl.get("above", [60, 220])
	var below: Array = cl.get("below", [60, 240])
	var out_m := float(cl.get("out_m", 1500.0))
	var placed := 0
	var tries := 0
	while placed < int(cl.get("count", 80)) and tries < 6000:
		tries += 1
		var rho := out_m * sqrt(rng.randf())
		if rng.randf() > 1.0 - 0.6 * rho / out_m:
			continue                            # thinner further out
		var ang := rng.randf() * TAU
		var up := rng.randf() < 0.5
		var dy := rng.randf_range(above[0], above[1]) if up else -rng.randf_range(below[0], below[1])
		var c := Vector3(dc.x + cos(ang) * rho, face + dy, dc.y + sin(ang) * rho)
		var r := rng.randf_range(crad[0], crad[1])
		if Vector2(c.x - dc.x, c.z - dc.y).length() < half + 120.0 or not _clear(rocks, avoid, c, r, 18.0):
			continue
		rocks.append(_rock("cluster_%d" % (placed + 1), c, r, _tilt(rng, 30.0), rng.randi_range(0, VARIANTS - 1), "cluster"))
		placed += 1
	var sbox: Array = [-1500, -260, -1500, 1500, 220, 1500]
	# The small ones: only seen.
	var sm: Dictionary = lm.get("small", {})
	var mbox: Array = sm.get("box", sbox)
	var mrad: Array = sm.get("radius", [0.6, 3.5])
	for i in int(sm.get("count", 300)):
		var c := Vector3(rng.randf_range(mbox[0], mbox[3]), rng.randf_range(mbox[1], mbox[4]), rng.randf_range(mbox[2], mbox[5]))
		if Vector2(c.x - dc.x, c.z - dc.y).length() < half + 25.0:
			continue
		var axis := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		out.small.append({ "c": c, "r": rng.randf_range(mrad[0], mrad[1]),
			"basis": Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)),
			"axis": axis.normalized() if axis.length() > 0.01 else Vector3.UP, "spin": rng.randf_range(0.05, 0.35),
			"v": rng.randi_range(0, VARIANTS - 1) })
	return out


## The layout for the ground's world, made once per planet. Issue #948: the one
## open space already worked out (layout_for) when it is for the same deck and the
## same landmark, so arriving does not lay the field out again.
static func for_ground(ground: WorldGround) -> Dictionary:
	var pid := str(ground.world.get("planet", ""))
	var deck := deck_of(ground)
	if _tasks.has(pid):
		_finish(pid)
	if _cache.has(pid) and _fits(_cache[pid], ground.world, deck):
		return _cache[pid]
	var L := layout(ground.world, ground.sphere(), deck)
	_cache[pid] = L
	return L


## The layout already made for a planet ({} before the ground was set up).
static func cached(planet_id: String) -> Dictionary:
	return _cache.get(planet_id, {})


## Issue #948: lay planet `pid`'s field out on a worker thread, from its planet
## data alone (no ground), long before anything draws it: open space starts it as
## it loads (SpaceTravel), so the field you see from far off is ready in a moment
## and the scene you arrive in takes the same layout (for_ground). False when it is
## already made, under way, or not a field.
static func prepare(pid: String) -> bool:
	if _cache.has(pid) or _tasks.has(pid):
		return false
	var a := _inputs(pid)
	if a.is_empty():
		return false
	for slm in (a.world as Dictionary).get("landmarks", []):
		if str((slm as Dictionary).get("side", "")) == "far":
			_cache[pid] = layout(a.world, a.sp, a.deck)   # its frame asks PlanetGen: not off the main thread
			_cache[pid].station = a.station
			return false
	var out := [null]
	var world: Dictionary = a.world
	var sp: PlanetSphere = a.sp
	var deck: Rect2 = a.deck
	var task := WorkerThreadPool.add_task(func(): out[0] = layout(world, sp, deck), false, "field layout")
	_tasks[pid] = { "task": task, "out": out, "station": a.station }
	return true


## Issue #948: planet `pid`'s layout is made (prepare()'s worker has finished).
static func is_ready(pid: String) -> bool:
	if _cache.has(pid):
		return true
	if not _tasks.has(pid) or not WorkerThreadPool.is_task_completed(int(_tasks[pid].task)):
		return false
	_finish(pid)
	return _cache.has(pid)


## Issue #948: planet `pid`'s layout from its planet data alone (open space draws
## it so): prepare()'s, waiting for the worker if it is still going, else made now.
static func layout_for(pid: String) -> Dictionary:
	if _tasks.has(pid):
		_finish(pid)
	if not _cache.has(pid):
		var a := _inputs(pid)
		if a.is_empty():
			return {}
		_cache[pid] = layout(a.world, a.sp, a.deck)
		_cache[pid].station = a.station
	return _cache[pid]


## Forget planet `pid`'s layout (tests: lay it out again from scratch).
static func forget(pid: String) -> void:
	if _tasks.has(pid):
		WorkerThreadPool.wait_for_task_completion(int(_tasks[pid].task))
		_tasks.erase(pid)
	_cache.erase(pid)


static func _finish(pid: String) -> void:
	var t: Dictionary = _tasks[pid]
	_tasks.erase(pid)
	WorkerThreadPool.wait_for_task_completion(int(t.task))
	if (t.out as Array)[0] is Dictionary and not _cache.has(pid):
		_cache[pid] = t.out[0]
		_cache[pid].station = t.station


## A layout made for this landmark and this deck.
static func _fits(L: Dictionary, world: Dictionary, deck: Rect2) -> bool:
	return (L.deck as Rect2).is_equal_approx(deck) and str(L.cfg) == str(cfg_of(world))


## What layout() needs for planet `pid` from its data: its world (a copy, so the
## worker reads nothing the game may change), its ball and the town's deck. The
## stations its outposts hang from are read here, on the main thread, so the
## worker only reads them. {} if `pid` is not a field.
static func _inputs(pid: String) -> Dictionary:
	var planet := PlanetGen.build(pid)
	var world: Dictionary = planet.get("world", {})
	if cfg_of(world).is_empty():
		return {}
	for slm in world.get("landmarks", []):
		if str((slm as Dictionary).get("kind", "")) == StationHull.LANDMARK_KIND:
			StationHull.for_id(str(slm.get("station", "")))
	var r := float(world.get("terrain", {}).get("sphere_radius", 0.0))
	return { "world": world.duplicate(true), "deck": deck_of_town(planet.get("town", {})),
		"station": (planet.get("town", {}).get("station", {}) as Dictionary).duplicate(true),   # issue #949: its sealed port, for open space
		"sp": FieldSphere.new(r, planet.get("type_cfg", {}).get("surface", {})) }


## The town's floors (xz) from its own boxes, as deck_of() reads them off the
## ground (issue #948: open space has the town's data, not its ground).
static func deck_of_town(town: Dictionary) -> Rect2:
	var r := Rect2()
	var any := false
	for b in town.get("boxes", []):
		if str(b.kind) != "floor" or str(b.id).contains("/"):
			continue
		var br := Rect2(float(b.min[0]), float(b.min[2]), float(b.max[0]) - float(b.min[0]), float(b.max[2]) - float(b.min[2]))
		r = br if not any else r.merge(br)
		any = true
	return r if any else Rect2(-40, -40, 80, 80)


## The town's floors (xz) from the ground's own boxes (no "/": not a landmark's).
static func deck_of(ground: WorldGround) -> Rect2:
	var r := Rect2()
	var any := false
	for b in ground.boxes:
		if str(b.kind) != "floor" or str(b.id).contains("/"):
			continue
		var br := Rect2(Vector2(b.min.x, b.min.z), Vector2(b.max.x - b.min.x, b.max.z - b.min.z))
		r = br if not any else r.merge(br)
		any = true
	return r if any else Rect2(-40, -40, 80, 80)


static func _rock(id: String, c: Vector3, r: float, basis: Basis, v: int, role: String) -> Dictionary:
	return { "id": id, "c": c, "r": r, "basis": basis, "v": posmod(v, VARIANTS), "role": role }


## A turn of up to `deg` off level, any heading.
static func _tilt(rng: RandomNumberGenerator, deg: float) -> Basis:
	var yaw := rng.randf() * TAU
	var lean := deg_to_rad(rng.randf_range(0.0, deg))
	var axis := Vector3(cos(yaw), 0, sin(yaw))
	return Basis(axis, lean) * Basis(Vector3.UP, rng.randf() * TAU)


## Is a rock at c (radius r) clear of the rocks and wrecks so far, by `margin`?
static func _clear(rocks: Array, wrecks: Array, c: Vector3, r: float, margin: float) -> bool:
	for o in rocks:
		if c.distance_to(o.c) < r + float(o.r) + margin:
			return false
	for w in wrecks:
		if in_wreck(w, c, r + margin):
			return false
	return true


## Is world point p within `grow` metres of wreck w's hull box?
static func in_wreck(w: Dictionary, p: Vector3, grow: float = 0.0) -> bool:
	var q := (w.xf as Transform3D).affine_inverse() * p
	var h: Vector3 = BeltWrecks.BOX_HALF + Vector3(grow, grow, grow + BeltWrecks.ENGINES_OUT * 0.5)
	return absf(q.x) <= h.x and absf(q.y) <= h.y and absf(q.z) <= h.z


## Issue #947: spiral arm `k` of the layer (the landmark's "spiral"): rocks a hop
## apart along a log spiral (r grows by e^(growth x angle); growth 0.306 is the
## golden spiral, a quarter turn per golden ratio) from beside the dock out to
## out_m, the arms spread evenly round. Their tops follow the layer (the dock's
## face) with this arm's rise_m eased in over rise_over of the way out, so a few
## paths climb or drop. Sizes vary (now and then a big one), and some hops have a
## clump beside them.
static func _arm(rng: RandomNumberGenerator, rocks: Array, home: Dictionary, k: int, sc: Dictionary,
		gap: Array, face: float, wrecks: Array) -> void:
	var arms := maxi(int(sc.get("arms", 3)), 1)
	var b := float(sc.get("growth", 0.3063))
	var out_m := float(sc.get("out_m", 1380.0))
	var rad: Array = sc.get("radius", [14, 30])
	var big: Array = sc.get("big", [0.12, 1.5])
	var rises: Array = sc.get("rise_m", [0.0])
	var rise := float(rises[k % rises.size()]) if not rises.is_empty() else 0.0
	var over: Array = sc.get("rise_over", [0.3, 0.75])
	var tilt := float(sc.get("tilt_deg", 8.0))
	var clump := float(sc.get("clump", 0.25))
	var centre := Vector2((home.c as Vector3).x, (home.c as Vector3).z)
	var theta := deg_to_rad(float(sc.get("start_deg", 0.0))) + TAU * float(k) / float(arms)
	var cur := home
	var dist := float(home.r)        # from the centre, along the spiral
	var n := 0
	var stretch := sqrt(1.0 + b * b)
	while dist < out_m and n < 200:
		var r := rng.randf_range(rad[0], rad[1])
		if rng.randf() < float(big[0]):
			r *= float(big[1])
		var placed := false
		for tryi in 8:
			var g := rng.randf_range(gap[0], gap[1]) * (1.0 - 0.08 * tryi)
			var step := float(cur.r) + maxf(g, 4.0) + r
			var th := theta + step / maxf(dist * stretch, 1.0)
			var d := dist * exp(b * (th - theta)) if n > 0 else step
			var side := rng.randf_range(-0.25, 0.25) * r
			var dir := Vector2(cos(th), sin(th))
			var flat := centre + dir * (d + side)
			var frac := clampf(d / out_m, 0.0, 1.0)
			var top := face + rise * smoothstep(float(over[0]), float(over[1]), frac) + rng.randf_range(-1.5, 1.5)
			var c := Vector3(flat.x, top - TOP * r, flat.y)
			if not _clear_layer(rocks, wrecks, c, r, cur):
				r *= 0.85
				continue
			var rock := _rock("arm_%d_%d" % [k + 1, n + 1], c, r, _tilt(rng, tilt), rng.randi_range(0, VARIANTS - 1), "arm")
			rock["arm"] = k + 1
			rock["to"] = "arm_%d" % (k + 1)
			rocks.append(rock)
			cur = rock
			theta = th
			dist = d
			placed = true
			break
		if not placed:
			# Hop over whatever is in the way: further round, from the same rock.
			theta += 40.0 / maxf(dist * stretch, 1.0)
			dist *= exp(b * 40.0 / maxf(dist * stretch, 1.0))
			n += 1
			continue
		n += 1
		if rng.randf() < clump:
			var cr := rng.randf_range(rad[0], rad[1]) * 0.8
			var out_dir := Vector3(cos(theta), 0.0, sin(theta)) * (1.0 if rng.randf() < 0.5 else -1.0)
			var cc: Vector3 = (cur.c as Vector3) + out_dir * (float(cur.r) + rng.randf_range(gap[0], gap[1]) + cr)
			cc.y = TOP * float(cur.r) + (cur.c as Vector3).y + rng.randf_range(-4.0, 4.0) - TOP * cr
			if _clear_layer(rocks, wrecks, cc, cr, cur):
				var cl := _rock("clump_%d_%d" % [k + 1, n], cc, cr, _tilt(rng, tilt * 2.0), rng.randi_range(0, VARIANTS - 1), "clump")
				cl["arm"] = k + 1
				rocks.append(cl)


## Is a layer rock at c (radius r) clear of everything but `cur` (the rock it hops
## from), and further from the outposts' rocks (their stations stand on them)?
static func _clear_layer(rocks: Array, wrecks: Array, c: Vector3, r: float, cur: Dictionary) -> bool:
	for o in rocks:
		if o == cur:
			continue
		var margin := 18.0 if str(o.role) == "outpost" else 5.0
		if c.distance_to(o.c) < r + float(o.r) + margin:
			return false
	for w in wrecks:
		if in_wreck(w, c, r + 6.0):
			return false
	return true


## Issue #947: does one of the rocks `seen` (indexes) lie a hop from target t? A
## wreck counts from its pad or anywhere on its hull (you walk its decks to the
## pad), anything else from its rock's face.
static func reaches(rocks: Array, seen: Dictionary, t: Dictionary, reach: float) -> bool:
	for i in seen:
		var rk: Dictionary = rocks[i]
		if t.has("w") and in_wreck(t.w, rk.c, float(rk.r) + reach):
			return true
		if (rk.c as Vector3).distance_to(t.c) - float(rk.r) - float(t.r) <= reach:
			return true
	return false


## Issue #947: the rocks you can get to from `from`, hopping no more than `reach`
## metres face to face (their indexes in rocks, as keys). Issue #948: rocks are
## binned in cells as wide as the longest possible hop (centre to centre), so a
## rock is only checked against its own cell and the 26 round it, not every rock.
static func _hops_from(rocks: Array, from: Dictionary, reach: float) -> Dictionary:
	var maxr := 0.0
	for rk in rocks:
		maxr = maxf(maxr, float(rk.r))
	var cell := 2.0 * maxr + reach
	var grid := {}
	for i in rocks.size():
		var k := Vector3i(((rocks[i].c as Vector3) / cell).floor())
		if not grid.has(k):
			grid[k] = []
		grid[k].append(i)
	var start := rocks.find(from)
	var seen := { start: true }
	var todo := [start]
	while not todo.is_empty():
		var i: int = todo.pop_back()
		var a: Dictionary = rocks[i]
		var ac: Vector3 = a.c
		var ar := float(a.r)
		var ak := Vector3i((ac / cell).floor())
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for dz in range(-1, 2):
					for j in grid.get(ak + Vector3i(dx, dy, dz), []):
						if seen.has(j):
							continue
						var b: Dictionary = rocks[j]
						if ac.distance_to(b.c) - ar - float(b.r) <= reach:
							seen[j] = true
							todo.append(j)
	return seen


## Rocks from `from` toward target t ({ c, r }), each a jump past the one before,
## until the last is a jump from t. A rock that would hit another (or a wreck)
## swings aside; the path gives up after a few tries rather than overlap.
static func _chain(rng: RandomNumberGenerator, rocks: Array, from: Dictionary, t: Dictionary, path_r: Array,
		gap: Array, wrecks: Array) -> void:
	var cur := from
	var tid := str(t.get("id", "target"))
	var n := 0
	while n < 80:
		var to: Vector3 = t.c
		var rem: float = (cur.c as Vector3).distance_to(to) - float(cur.r) - float(t.r)
		if rem <= float(gap[1]):
			return
		var r := rng.randf_range(path_r[0], path_r[1])
		var g := rng.randf_range(gap[0], gap[1])
		var placed := false
		for tryi in 8:
			var dir: Vector3 = (to - (cur.c as Vector3)).normalized()
			var yaw := deg_to_rad(rng.randf_range(-18.0, 18.0) * (1.0 + tryi * 0.5))
			dir = dir.rotated(Vector3.UP, yaw)
			dir.y = clampf(dir.y + rng.randf_range(-0.08, 0.08), -0.35, 0.35)
			dir = dir.normalized()
			var c: Vector3 = cur.c + dir * (float(cur.r) + g + r)
			if t.get("wreck", false) and c.distance_to(to) < r + 20.0:
				# The wreck's pad is the last hop: a smaller, nearer rock this time.
				r = float(path_r[0])
				g = float(gap[0])
				if tryi >= 2:
					break
				continue
			var others := rocks.filter(func(o): return o != cur)
			if not _clear(others, wrecks, c, r, 6.0):
				continue
			var rock := _rock("path_%s_%d" % [tid, n + 1], c, r, _tilt(rng, 22.0), rng.randi_range(0, VARIANTS - 1), "path")
			rock["to"] = tid
			rocks.append(rock)
			cur = rock
			placed = true
			break
		if not placed:
			# Issue #947: the way is full of rocks; step onto one of them in reach that
			# is nearer the target instead.
			var step_to: Dictionary = {}
			var best := rem
			for o in rocks:
				if o == cur or str(o.role) == "cluster":
					continue
				var og: float = (cur.c as Vector3).distance_to(o.c) - float(cur.r) - float(o.r)
				var orem: float = (o.c as Vector3).distance_to(to) - float(o.r) - float(t.r)
				if og <= float(gap[1]) and orem < best - 1.0:
					best = orem
					step_to = o
			if step_to.is_empty():
				return
			cur = step_to
		n += 1


## A wreck from its spec: { id, landmark, xf, level, pad }, posed like the belt's
## (BeltWrecks.layout) with its pad's middle at `at`, heading yaw_deg (its stern's
## way, from +z), pitched and listed.
static func _wreck(spec: Dictionary, i: int) -> Dictionary:
	var at := _v3(spec.get("at", [0, 0, 0]))
	var dir := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(float(spec.get("yaw_deg", 0.0))))
	var pitch := float(spec.get("pitch_deg", 0.0))
	var variant: Dictionary = spec.get("variant", {})
	var pose := StarcruiserWreck.Pose.new(pitch, float(variant.get("deck_drop", 0.0)))
	var tangent := Basis(Vector3.UP.cross(dir).normalized(), Vector3.UP, dir) \
		* Basis(Vector3.BACK, deg_to_rad(float(spec.get("roll_deg", 0.0))))
	var pad_d := _v3(spec.get("pad_design", [0, 146, 138]))
	var inside := pad_d + Vector3(0, pose.shift.x, pose.shift.y)
	var origin := at - tangent * inside
	var xf := Transform3D(tangent * Basis(Vector3.RIGHT, deg_to_rad(pitch)), origin)
	var id := str(spec.get("id", "field_wreck_%d" % (i + 1)))
	var lm: Dictionary = spec.duplicate(true)
	lm.erase("at")
	lm.erase("note")
	lm["id"] = id
	lm["kind"] = "wreck"
	lm["adrift"] = true
	lm["frame"] = xf
	return { "id": id, "landmark": lm, "xf": xf,
		"level": Transform3D(tangent, origin) * Transform3D(Basis.IDENTITY, Vector3(0, pose.shift.x, pose.shift.y)),
		"pad": at, "box_half": BeltWrecks.BOX_HALF + Vector3(0, 0, BeltWrecks.ENGINES_OUT * 0.5) }


## Where the field's own up holds round wreck w: level at its middle, turned with
## its heading only (as BeltWrecks.zone_frame), so you walk its decks as built.
static func wreck_zone(w: Dictionary) -> Array:
	return [BeltWrecks.zone_frame(w), BeltWrecks.zone_box(w, 24.0)]


static func _v3(a) -> Vector3:
	if a is Vector3:
		return a
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and a.size() >= 3 else Vector3.ZERO


# ------------------------------------------------------------------ in the world

## Register the field with the ground (WorldGround, for the "field" landmark): each
## big rock a box in its own frame with its hull's points, the ball's pull round
## it, a level zone over the town's deck, the wrecks (now, or left for later) with
## their zones.
static func add_to_ground(ground: WorldGround, _lm: Dictionary) -> void:
	var sp := ground.sphere()
	if sp == null:
		return
	var L := for_ground(ground)
	for rock in L.rocks:
		var r := float(rock.r)
		var u := unit(int(rock.v))
		var box: AABB = u.box
		var pts := PackedVector3Array()
		for p in (u.points as PackedVector3Array):
			pts.append(p * r)
		ground.add_box("field/" + str(rock.id), "roof", box.position * r, box.end * r, "", false, frame_of(rock))
		ground.boxes[-1]["convex"] = pts
		ground.boxes[-1]["field_rock"] = true
	add_gravity(sp, L)
	for w in L.wrecks:
		if ground.defer_kinds.has("wreck"):
			ground.deferred.append(w.landmark)
		else:
			StarcruiserWreck.add_to_ground(ground, w.landmark)


## Issue #947: the field's one down. The deck's zone and each wreck's (their own
## level frames, so you walk them as built), then one zone over the whole field,
## straight up (the field sits straight above Mathinilyra, so that down is toward
## it): from drift_m below the layer to `above_m` over the highest rock, out past
## every rock by `margin_m`. No rock pulls you onto itself; out of the zone you
## drift and are reeled back (FieldWorld).
static func add_gravity(sp: PlanetSphere, L: Dictionary) -> void:
	if sp == null or (L.cfg as Dictionary).is_empty():
		return
	var lm: Dictionary = L.cfg
	var deck: Rect2 = L.deck
	sp.add_gravity_zone(Transform3D.IDENTITY, AABB(Vector3(deck.position.x - 4.0, -9.0, deck.position.y - 4.0),
		Vector3(deck.size.x + 8.0, 70.0, deck.size.y + 8.0)))
	for w in L.wrecks:
		var z := wreck_zone(w)
		sp.add_gravity_zone(z[0], z[1])
	var zc: Dictionary = lm.get("zone", {})
	var margin := float(zc.get("margin_m", 120.0))
	var face := float((lm.get("home", {}) as Dictionary).get("face_y", -6.5))
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var top := face
	for rk in L.rocks:
		var c: Vector3 = rk.c
		var r := float(rk.r)
		lo = Vector2(minf(lo.x, c.x - r), minf(lo.y, c.z - r))
		hi = Vector2(maxf(hi.x, c.x + r), maxf(hi.y, c.z + r))
		top = maxf(top, top_of(rk).y)
	if lo.x == INF:
		return
	var y0 := face - float(lm.get("drift_m", 260.0))
	var y1 := top + float(zc.get("above_m", 120.0))
	var size := Vector3(hi.x - lo.x + 2.0 * margin, y1 - y0, hi.y - lo.y + 2.0 * margin)
	# Its frame sits at the box's middle (still straight up): a zone is known by its
	# frame (PlanetSphere.add_gravity_zone), and the deck's is the identity.
	var mid := Vector3((lo.x + hi.x) * 0.5, (y0 + y1) * 0.5, (lo.y + hi.y) * 0.5)
	sp.add_gravity_zone(Transform3D(Basis.IDENTITY, mid), AABB(-size * 0.5, size))


## The big rocks and the small ones, drawn: a MultiMesh a variant for the big
## ones, in the field's rock colours. Issue #948: the small ones in chunks
## (look's small_chunk_m square), each drawn only within small_far_m of the
## camera (render rules: draw by distance), a chunk one variant's shape. `small_out`
## gets the small ones' MultiMesh instances (so FieldWorld can tumble them).
static func build_look(parent: Node3D, L: Dictionary, mats: LookMaterials, small_out: Array = []) -> void:
	var look: Dictionary = (L.cfg as Dictionary).get("look", {})
	var mat := rock_material(L, mats)
	var root := Node3D.new()
	root.name = "FieldRocks"
	parent.add_child(root)
	for v in VARIANTS:
		var mi := _big_rocks(L, v, mat)
		if mi != null:
			root.add_child(mi)
	var chunk := float(look.get("small_chunk_m", 750.0))
	var far := float(look.get("small_far_m", 900.0))
	var chunks := {}
	for s in L.small:
		var k := Vector2i(floori((s.c as Vector3).x / chunk), floori((s.c as Vector3).z / chunk))
		if not chunks.has(k):
			chunks[k] = []
		chunks[k].append(s)
	for k in chunks:
		var small: Array = chunks[k]
		var sm := MultiMesh.new()
		sm.transform_format = MultiMesh.TRANSFORM_3D
		sm.mesh = unit_mesh(posmod(k.x * 7 + k.y * 3, VARIANTS))
		sm.instance_count = small.size()
		for i in small.size():
			var s: Dictionary = small[i]
			sm.set_instance_transform(i, Transform3D(s.basis * Basis.from_scale(Vector3.ONE * float(s.r)), s.c))
		var smi := MultiMeshInstance3D.new()
		smi.name = "Small_%d_%d" % [k.x, k.y]
		smi.multimesh = sm
		smi.material_override = mat
		smi.visibility_range_end = far
		smi.visibility_range_end_margin = far * 0.1
		smi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(smi)
		small_out.append({ "mm": sm, "list": small })


## The field's rock material, in the landmark's look colours (the same here and
## from open space, issue #948).
static func rock_material(L: Dictionary, mats: LookMaterials) -> ShaderMaterial:
	var look: Dictionary = (L.cfg as Dictionary).get("look", {})
	var mat := mats.rock(-400.0, 0.05)
	var a := Color(str(look.get("rock", "#6e5a50")))
	mat.set_shader_parameter("rock_a", a)
	mat.set_shader_parameter("rock_b", a.lightened(0.15))
	mat.set_shader_parameter("rock_dark", Color(str(look.get("rock_dark", "#2a2220"))))
	mat.set_shader_parameter("dust", Color(str(look.get("dust", "#a27c64"))))
	return mat


## Variant `v`'s big rocks as one MultiMesh, or null if it has none.
static func _big_rocks(L: Dictionary, v: int, mat: Material) -> MultiMeshInstance3D:
	var big: Array = (L.rocks as Array).filter(func(r): return int(r.v) == v)
	if big.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = unit_mesh(v)
	mm.instance_count = big.size()
	var xs: Array = []
	for i in big.size():
		var rk: Dictionary = big[i]
		xs.append(Transform3D(rk.basis * Basis.from_scale(Vector3.ONE * float(rk.r)), rk.c))
		mm.set_instance_transform(i, xs[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Big%d" % v
	mi.multimesh = mm
	mi.material_override = mat
	mi.set_meta("xforms", xs)        # what it draws, readable headless (the dummy renderer keeps no instances)
	return mi


## Issue #948: the field as open space draws it, from the very layout its own scene
## builds (so nothing moves at the handoff): every big rock in its own material,
## each wreck's hull plates (its shape, not its decks), the town's deck and its
## lamps glowing. As steps, one a frame (SpaceTravel), each a MultiMesh or two:
## `root` is the field's root there (its dock at the origin, as in its own scene).
## Issue #949: a field whose port is a sealed station (L.station) draws that
## station's outside instead of a deck (AsteroidWorld.exterior_steps: its rings,
## glass, liner and hallways), a lamp glowing over each dome.
static func far_steps(root: Node3D, L: Dictionary, mats: LookMaterials) -> Array:
	var steps: Array = []
	var mat := rock_material(L, mats)
	for v in VARIANTS:
		steps.append(func():
			var mi := _big_rocks(L, v, mat)
			if mi != null:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(mi))
	if not (L.wrecks as Array).is_empty():
		steps.append(func(): root.add_child(_far_wrecks(L, mats)))
	var station: Dictionary = L.get("station", {})
	if station.is_empty():
		steps.append(func(): root.add_child(_far_town(L, mats)))
		return steps
	var ext := AsteroidWorld.new()
	root.add_child(ext)
	steps.append_array(ext.exterior_steps(station, mats))
	steps.append(func(): root.add_child(_far_station_lamps(L, mats, ext)))
	return steps


## Every wreck's hull plates (StarcruiserWreck's facets, less the breach) as one
## MultiMesh of boxes in the hull material.
static func _far_wrecks(L: Dictionary, mats: LookMaterials) -> MultiMeshInstance3D:
	var xs: Array = []
	for w in L.wrecks:
		var plates: Array = []
		for section in 20:
			var z := -285.0 + section * 30.0
			for facet in 8:
				if z >= -90.0 and z <= 90.0 and facet in [0, 7]:
					continue
				StarcruiserWreck._facet(plates, "plate", StarcruiserWreck._hull_rx(z), 38.0, facet, z, 29.8, 2.0, "hull")
		for p in plates:
			var pxf: Transform3D = p.xf
			xs.append((w.xf as Transform3D) * Transform3D(pxf.basis * Basis.from_scale(p.size), pxf.origin))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Wrecks"
	mi.multimesh = mm
	mi.material_override = mats.hull(-100000.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Issue #949: a sealed port's lamps as open space sees them, one glowing at the
## top of each dome's glass (`ext`: the station's outside, its domes read).
static func _far_station_lamps(L: Dictionary, mats: LookMaterials, ext: AsteroidWorld) -> Node3D:
	var pts: Array = []
	for dm in ext.domes:
		pts.append((dm.c as Vector3) + Vector3(0, ext.wall_h + float(dm.get("h", ext.dome_h)), 0))
	return _far_lamps(L, mats, pts)


## A far lamp at each of `pts` (the field's frame), in one MultiMesh.
static func _far_lamps(L: Dictionary, mats: LookMaterials, pts: Array) -> Node3D:
	var look: Dictionary = (L.cfg as Dictionary).get("look", {})
	var town := Node3D.new()
	town.name = "Town"
	var lamps := MultiMesh.new()
	lamps.transform_format = MultiMesh.TRANSFORM_3D
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 8
	ball.rings = 4
	lamps.mesh = ball
	var r := float(look.get("far_lamp_m", 5.0))
	lamps.instance_count = pts.size()
	for i in pts.size():
		lamps.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * r), (pts[i] as Vector3) + Vector3(0, r, 0)))
	var lmi := MultiMeshInstance3D.new()
	lmi.name = "Lamps"
	lmi.multimesh = lamps
	lmi.material_override = mats.glow(Color(str(look.get("far_lamp", "#ffcf8a"))))
	lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	town.add_child(lmi)
	return town


## The town as a slab the deck's size with a lamp glowing at each corner.
static func _far_town(L: Dictionary, mats: LookMaterials) -> Node3D:
	var deck: Rect2 = L.deck
	var pts: Array = []
	for c in [deck.position, Vector2(deck.end.x, deck.position.y), deck.end, Vector2(deck.position.x, deck.end.y)]:
		pts.append(Vector3(c.x, 0.0, c.y))
	var town := _far_lamps(L, mats, pts)
	var slab := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(deck.size.x, 6.0, deck.size.y)
	slab.mesh = bm
	slab.position = Vector3(deck.get_center().x, -3.0, deck.get_center().y)
	slab.material_override = mats.hull(-100000.0)
	town.add_child(slab)
	return town
