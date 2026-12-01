extends GutTest
## Issue #947: AZ-406 is a field you can cross. One down everywhere in it, the
## same at the dock, an outpost and a wreck's pad, and pointing at Mathinilyra
## (the red system's main world) hanging below; no rock pulls you onto itself.
## The playable rocks lie on golden (fibonacci) spiral arms round the dock, not
## straight spokes, and every outpost, wreck (onto its hull) and the pilot's rock
## is a path of hops from the dock. Rocks above and below the layer make it a cluster.

const PID := "scatter_field"

var L: Dictionary
var sp: PlanetSphere
var lm: Dictionary


func before_all() -> void:
	var planet := PlanetGen.build(PID)
	var world: Dictionary = planet.get("world", {})
	var r := float(world.get("terrain", {}).get("sphere_radius", 0.0))
	sp = FieldSphere.new(r, planet.get("type_cfg", {}).get("surface", {}))
	L = FieldRocks.layout(world, sp, Rect2(-70, -70, 140, 140))
	lm = L.cfg
	FieldRocks.add_gravity(sp, L)


func _targets() -> Array:
	var out: Array = []
	for rk in L.rocks:
		if str(rk.role) == "outpost" and str(rk.id).ends_with("_rock_1"):
			out.append({ "id": str(rk.id), "c": rk.c, "r": float(rk.r) })
		elif str(rk.role) == "pilot":
			out.append({ "id": "pilot", "c": rk.c, "r": float(rk.r) })
	for w in L.wrecks:
		out.append({ "id": str(w.id), "c": w.pad, "r": 30.0, "w": w })
	return out


func _gap(a: Dictionary, b: Dictionary) -> float:
	return (a.c as Vector3).distance_to(b.c) - float(a.r) - float(b.r)


func test_one_down_everywhere_toward_mathinilyra() -> void:
	var below: Vector3 = PlanetGen.system_centre("port_red")
	var here: Vector3 = PlanetGen.system_centre(PID)
	var away := (here - below).normalized()
	var spots := [FieldRocks.top_of(L.home) + Vector3(0, 1, 0)]
	for rk in L.rocks:
		if str(rk.role) == "outpost":
			spots.append(FieldRocks.top_of(rk) + Vector3(0, 1, 0))
			break
	spots.append((L.wrecks[0].pad as Vector3) + Vector3(0, 1, 0))
	spots.append(FieldRocks.top_of(L.rocks[L.rocks.size() / 2]) + Vector3(0, 1, 0))
	for p in spots:
		assert_true(sp.in_zone(p), "held by the field's zone at %s, not the ball's own up" % p)
		var up := sp.up_at(p)
		assert_almost_eq(up.dot(sp.up_at(spots[0])), 1.0, 0.001, "the same down at %s" % p)
		assert_gt(up.dot(away), 0.999, "up points away from Mathinilyra at %s" % p)


func test_no_rock_pulls_you_onto_itself() -> void:
	assert_eq(sp.gravity_bodies.size(), 0, "no per-rock gravity")


func test_every_target_is_a_path_of_hops_from_the_dock() -> void:
	var reach := float(lm.get("hop_reach", 30.0))
	var rocks: Array = L.rocks
	var home_i := rocks.find(L.home)
	var seen := { home_i: true }
	var todo := [home_i]
	while not todo.is_empty():
		var i: int = todo.pop_back()
		for j in rocks.size():
			if not seen.has(j) and _gap(rocks[i], rocks[j]) <= reach:
				seen[j] = true
				todo.append(j)
	for t in _targets():
		var ok := false
		for i in seen:
			ok = _gap(rocks[i], t) <= reach
			if t.has("w"):
				ok = ok or FieldRocks.in_wreck(t.w, rocks[i].c, float(rocks[i].r) + reach)   # onto its hull
			if ok:
				break
		assert_true(ok, "%s is reachable by hops of at most %d m" % [t.id, int(reach)])


func test_the_playable_rocks_lie_on_spiral_arms() -> void:
	var arms := {}
	for rk in L.rocks:
		if str(rk.role) == "arm":
			var k := str(rk.arm)
			if not arms.has(k):
				arms[k] = []
			arms[k].append(rk)
	assert_eq(arms.size(), int(lm.spiral.arms), "the arms in the data")
	for k in arms:
		var turn := 0.0
		var last := INF
		for rk in arms[k]:
			var a := atan2((rk.c as Vector3).z, (rk.c as Vector3).x)
			if last != INF:
				turn += absf(wrapf(a - last, -PI, PI))
			last = a
		assert_gt(turn, PI, "arm %s winds round, not a straight spoke" % k)


func test_most_hops_are_level_with_a_few_climbs() -> void:
	var face := float(lm.home.face_y)
	var lo := INF
	var hi := -INF
	for rk in L.rocks:
		if str(rk.role) == "arm":
			var y := FieldRocks.top_of(rk).y
			lo = minf(lo, y)
			hi = maxf(hi, y)
	assert_gt(hi - lo, 20.0, "some paths rise or drop a few tens of metres")
	assert_lt(hi - face, 80.0)
	assert_gt(lo - face, -80.0)


func test_a_cluster_not_a_plate() -> void:
	var face := float(lm.home.face_y)
	var off := 0
	for rk in L.rocks:
		if absf(FieldRocks.top_of(rk).y - face) > 50.0:
			off += 1
	assert_gt(float(off) / float(L.rocks.size()), 0.2, "at least a fifth above or below the layer")
