extends GutTest
## Issue #1075: real rocks in the ringed giant's ring (RingRocks, body.ring.rocks).
## A ship flying along the ring's band hits a rock; one flying in along a clear
## lane toward a neighbour hits none; the cells are the same every time, built
## only round the camera and let go behind it; a planet with no rocks block has none.

const BODY_R := 4.0          ## about a fighter's body radius (AtmoFlight.body_radius)

var planet: Dictionary
var cfg: Dictionary
var ring: Dictionary
var r := 0.0
var center := Vector3.ZERO
var _sphere_was: PlanetSphere


func before_each() -> void:
	planet = PlanetGen.build("ringed_giant")
	cfg = RingRocks.cfg_of(planet)
	ring = planet.cfg.body.ring
	r = float(planet.world.terrain.sphere_radius)
	center = Vector3(0, -r, 0)
	_sphere_was = PlanetSphere.current
	PlanetSphere.current = PlanetSphere.new(r)        # the giant's ball, as its scene's


func after_each() -> void:
	PlanetSphere.current = _sphere_was


func _rocks(lanes: Array) -> RingRocks:
	var rr := RingRocks.new()
	var g := WorldGround.new()
	g.setup({ "terrain": { "sphere_radius": r } })      # the giant's ball, as its scene's ground
	rr.setup(center, r, ring, cfg, lanes, g, null)
	autofree(rr)
	return rr


## Fly a straight line from `a` to `b` (this scene's frame), building the cells
## round her as she goes; the first rock she touches, or "".
func _fly(rr: RingRocks, a: Vector3, b: Vector3) -> String:
	var steps := int(a.distance_to(b) / 2.0)
	for i in steps + 1:
		var p := a.lerp(b, float(i) / float(steps))
		if i % 50 == 0:
			for k in 20:
				if rr.update(p):
					break
		var hit := rr.ground.hit(p, BODY_R)
		if hit != "":
			return hit
	return ""


## A point in the ring's plane at `dist` from the centre along ring-local `dir`.
func _in_plane(dir: Vector2, dist: float, up := 0.0) -> Vector3:
	return RingRocks.ring_frame(center, ring) * Vector3(dir.x * dist, up, dir.y * dist)


func test_the_giant_has_a_rocks_block_and_the_home_world_has_none() -> void:
	assert_false(cfg.is_empty(), "the ringed giant's ring has rocks")
	assert_true(RingRocks.cfg_of(PlanetGen.build(PlanetGen.home_id())).is_empty(), "the home world has no ring rocks")


func test_a_cell_is_the_same_every_time() -> void:
	var cell := Vector2i(int(5200.0 / float(cfg.cell_m)), 0)
	var a := RingRocks.cell_rocks(cfg, ring, r, cell, [])
	var b := RingRocks.cell_rocks(cfg, ring, r, cell, [])
	assert_gt(a.size(), 0, "a cell in the band has rocks")
	assert_eq(a.size(), b.size())
	for i in a.size():
		assert_eq(a[i].c, b[i].c, "same spot")
		assert_eq(a[i].r, b[i].r, "same size")


func test_flying_along_the_band_hits_a_rock() -> void:
	var rr := _rocks([])
	var mid := (float(ring.inner) + float(ring.outer)) * 0.5 * r
	var inner := float(ring.inner) * r
	var reach := minf(mid, r + PlanetGen.handoff_altitude("gas_ball"))      # the band inside the giant's own scene
	# Round the ring in its plane, at the radius of the band inside the bubble.
	var dist := (inner + reach) * 0.5
	var a := _in_plane(Vector2(1, 0), dist)
	var b := _in_plane(Vector2(cos(0.6), sin(0.6)), dist)
	var hit := _fly(rr, a, b)
	assert_true(hit.begins_with(RingRocks.ID), "a ship flying along the band meets a rock (%s)" % hit)


func test_a_lane_toward_a_neighbour_is_clear() -> void:
	var fr := RingRocks.ring_frame(center, ring)
	var lanes := RingRocks.lanes_toward(fr, RingRocks.lane_points("ringed_giant"))
	assert_gt(lanes.size(), 0, "a clear lane toward the neighbours")
	var rr := _rocks(lanes)
	var lane: Vector2 = lanes[0]
	var hit := _fly(rr, _in_plane(lane, float(ring.inner) * r - 200.0), _in_plane(lane, float(ring.outer) * r))
	assert_eq(hit, "", "straight out along the lane meets no rock")
	for k in rr.cells:
		for rk in rr.cells[k]:
			assert_false(RingRocks.in_lane(cfg, lanes, (rk.c as Vector3).x, (rk.c as Vector3).z), "no rock in a lane")


func test_only_cells_round_the_camera_are_built_and_far_ones_go() -> void:
	var rr := _rocks([])
	rr.update(center + Vector3(0, r + 200.0, 0))    # the station over the top: far off the band
	assert_eq(rr.cells.size(), 0, "nothing built from the station")
	var p := _in_plane(Vector2(1, 0), 5200.0)
	for i in 100:
		if rr.update(p):
			break
	var n := rr.cells.size()
	assert_gt(n, 0, "cells round a ship in the band")
	assert_eq(rr.boxes().size(), rr.built().size(), "every rock is a box the ship's ground asks")
	assert_true(rr.ground.extra.has(rr), "the ground asks the ring's rocks")
	assert_eq(rr.ground.boxes.size(), 0, "none in the ground's own boxes (no index rebuild)")
	var rk: Dictionary = rr.built()[0]
	var top: Vector3 = rk.xf * Vector3(0, FieldRocks.unit(int(rk.v)).box.end.y * float(rk.r), 0)
	assert_almost_eq(rr.ground.height_above(top + (rk.xf as Transform3D).basis.y * 3.0), 3.0, 0.6, "a ship over a rock's top is that high over it")
	var far := float(cfg.build_m) + float(cfg.release_m) + 2.0 * float(cfg.cell_m)
	rr.update(_in_plane(Vector2(1, 0), 5200.0, far))
	assert_eq(rr.cells.size(), 0, "all let go once she is far from the band")
	assert_eq(rr.boxes().size(), 0, "and their boxes with them")


func test_a_rocks_top_faces_away_from_the_giant() -> void:
	var cell := Vector2i(int(5200.0 / float(cfg.cell_m)), 0)
	var rocks := RingRocks.cell_rocks(cfg, ring, r, cell, [])
	assert_gt(rocks.size(), 0)
	for rk in rocks:
		var out_up := (rk.c as Vector3).normalized()
		var lean := rad_to_deg((rk.basis as Basis).y.normalized().angle_to(out_up))
		assert_lt(lean, float(cfg.tilt_deg) + 0.5, "its top leans no more than tilt_deg off the ball's up")


## Issue: land on a ring rock and step out, or jetpack into one: the rocks near
## you are solid to your body, and only those.
func test_the_rocks_near_you_can_be_stood_on() -> void:
	var rr := RingRocks.new()
	var g := WorldGround.new()
	g.setup({ "terrain": { "sphere_radius": r } })
	rr.setup(center, r, ring, cfg, [], g, null)
	add_child_autofree(rr)
	var p := _in_plane(Vector2(1, 0), 5200.0)
	for i in 100:
		if rr.update(p):
			break
	var rocks := rr.built()
	assert_gt(rocks.size(), 0)
	# The nearest rock to p, and the rest within feet_m all get a body.
	var near: Dictionary = rocks[0]
	for rk in rocks:
		if (rk.xf as Transform3D).origin.distance_to(p) < (near.xf as Transform3D).origin.distance_to(p):
			near = rk
	for i in 20:
		rr.update(p)
	assert_true(rr.feet.has(near.id), "the nearest rock is solid to your body")
	var far_n := 0
	for id in rr.feet:
		var rk: Dictionary = rocks.filter(func(x): return x.id == id)[0]
		if (rk.xf as Transform3D).origin.distance_to(p) > float(cfg.feet_m) + float(rk.r) + 1.0:
			far_n += 1
	assert_eq(far_n, 0, "and none further than feet_m")
	assert_lt(rr.feet.size(), rocks.size(), "far rocks have no body")
	await wait_physics_frames(2)
	# Drop a ray onto its top along the ball's up there: it meets the rock.
	var xf: Transform3D = near.xf
	var up := (xf.origin - center).normalized()
	var top := xf.origin + up * float(near.r) * 3.0
	var q := PhysicsRayQueryParameters3D.create(top, xf.origin)
	var hit := rr.get_world_3d().direct_space_state.intersect_ray(q)
	assert_false(hit.is_empty(), "something solid on the rock's top to stand on")
	# Move far away: the bodies go.
	rr.update(_in_plane(Vector2(1, 0), 5200.0, 3000.0))
	assert_eq(rr.feet.size(), 0, "no bodies once you are far from the band")
