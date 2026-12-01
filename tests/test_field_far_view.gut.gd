extends GutTest
## Issue #948: AZ-406 seen from open space is the field you arrive in, and it is
## there in time. The far view's rocks are the real layout's (FieldRocks.layout,
## the one the field's own scene builds), within a metre; flying in at the
## fleet's top cruise speed from 6 km, it is all drawn before you are 3 km from
## its nearest rock; and no frame of drawing it is over half a 60 fps frame.

const PID := "scatter_field"
const BUDGET_MS := 8.0               ## half of a 60 fps frame
const START_M := 6000.0


func before_all() -> void:
	WorldState.reset()
	GameFlow.planet_id = PlanetGen.open_space_id()
	WorldState.system = "red_reach"


func after_all() -> void:
	WorldState.reset()
	GameFlow.reset()


func _neighbour() -> Dictionary:
	for n in PlanetGen.build(PlanetGen.open_space_id()).neighbours:
		if str(n.id) == PID:
			return n
	return {}


## The real field as its own scene lays it out (FieldWorld: the ground's deck).
func _real_layout() -> Dictionary:
	var planet := PlanetGen.build(PID)
	var world: Dictionary = planet.get("world", {})
	var sp := FieldSphere.new(float(world.terrain.sphere_radius), planet.get("type_cfg", {}).get("surface", {}))
	return FieldRocks.layout(world, sp, FieldRocks.deck_of_town(planet.town))


## Every rock centre the far view draws, in the field's own frame (its dock at the origin).
func _far_centres(root: Node3D) -> Array:
	var out: Array = []
	for mi in root.find_children("*", "MultiMeshInstance3D", true, false):
		if not str(mi.name).begins_with("Big"):
			continue                         # the rocks (Big<variant>), not the wrecks, lamps or the port's plates
		var mm: MultiMesh = mi.multimesh
		var xs: Array = mi.get_meta("xforms", [])
		for i in mm.instance_count:
			var xf: Transform3D = xs[i] if i < xs.size() else mm.get_instance_transform(i)
			out.append((mi.transform * xf).origin)
	return out


## The fastest any ship of the fleet cruises in open space (m/s).
func _top_cruise() -> float:
	var top := 0.0
	var dir := DirAccess.open("res://content/core/ships")
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://content/core/ships/" + f))
		if d is Dictionary and d.get("atmosphere") is Dictionary:
			var a: Dictionary = d.atmosphere
			top = maxf(top, float(a.get("max_speed", 0.0)) * float(a.get("cruise_mult", 1.0)))
	return top


## Metres from `p` (the field's frame) to the nearest rock's face.
func _to_nearest(p: Vector3, L: Dictionary) -> float:
	var best := INF
	for rk in L.rocks:
		best = minf(best, p.distance_to(rk.c) - float(rk.r))
	return best


func test_the_far_view_is_the_real_layout() -> void:
	var n := _neighbour()
	assert_false(n.is_empty(), "open space in the red system draws AZ-406")
	var L := _real_layout()
	FieldRocks.layout_for(PID)
	var st := SpaceTravel.new()
	add_child_autofree(st)
	var root: Node3D = st._field_body(n)
	st.add_child(root)
	assert_eq(root.position, n.get("offset", n.at) as Vector3, "placed at the dock, as its scene is")
	var far := _far_centres(root)
	assert_eq(far.size(), (L.rocks as Array).size(), "every big rock of the real field, no more")
	var off := 0
	for rk in L.rocks:
		var best := INF
		for c in far:
			best = minf(best, (c as Vector3).distance_to(rk.c))
		if best > 1.0:
			off += 1
	assert_eq(off, 0, "every real rock has a far rock within a metre")
	assert_not_null(root.find_child("Wrecks", true, false), "the wrecks' hulls")
	assert_not_null(root.find_child("Lamps", true, false), "the town's lamps")


func test_it_is_drawn_before_you_are_3km_from_it_and_never_hitches() -> void:
	var n := _neighbour()
	var L := _real_layout()
	var dock: Vector3 = n.get("offset", n.at)
	# Come in from +x, level with the dock, from START_M past the outermost rock.
	var way := Vector3(1, 0, 0)
	var edge := -INF
	for rk in L.rocks:
		edge = maxf(edge, (rk.c as Vector3).dot(way) + float(rk.r))
	var speed := _top_cruise()
	assert_gt(speed, 100.0, "the fleet's top cruise speed, from the ships' data")
	FieldRocks.forget(PID)                 # laid out from scratch, as on the first visit of a session
	var st := SpaceTravel.new()
	add_child_autofree(st)
	var root: Node3D = st._field_body(n)
	st.add_child(root)
	var ship := dock + way * (edge + START_M)
	var drawn_at := -1.0
	var last := Time.get_ticks_usec()
	var frames := 0
	while frames < 2000:
		frames += 1
		var t0 := Time.get_ticks_usec()
		st._process(1.0 / 60.0)
		if not st.field_drawing() and _far_centres(root).size() == (L.rocks as Array).size():
			drawn_at = _to_nearest(ship - dock, L)
			break
		OS.delay_msec(16)
		var now := Time.get_ticks_usec()
		ship -= way * speed * maxf((now - last) / 1e6, 1.0 / 60.0)
		last = now
	gut.p("drawn %.0f m out, %d frames, longest frame %.2f ms, top cruise %.0f m/s" % [drawn_at, frames, st.field_step_ms, speed])
	assert_gt(drawn_at, 3000.0, "all drawn before you are 3 km from its nearest rock")
	assert_lt(st.field_step_ms, BUDGET_MS, "no frame of drawing it over the budget")


func test_the_scene_you_arrive_in_takes_the_same_layout() -> void:
	FieldRocks.forget(PID)
	FieldRocks.prepare(PID)
	var made := FieldRocks.layout_for(PID)
	var L := _real_layout()
	assert_eq((made.rocks as Array).size(), (L.rocks as Array).size())
	for i in (L.rocks as Array).size():
		assert_almost_eq((made.rocks[i].c as Vector3).distance_to(L.rocks[i].c), 0.0, 0.001)
	assert_eq(FieldRocks.cached(PID), made, "kept for the field's own scene (for_ground)")


func test_the_small_rocks_are_drawn_by_distance() -> void:
	var L := FieldRocks.layout_for(PID)
	var parent := Node3D.new()
	add_child_autofree(parent)
	var small: Array = []
	FieldRocks.build_look(parent, L, LookMaterials.new(), small)
	var count := 0
	for mi in parent.find_children("Small*", "MultiMeshInstance3D", true, false):
		assert_gt((mi as GeometryInstance3D).visibility_range_end, 0.0, "%s has a range" % mi.name)
		count += (mi as MultiMeshInstance3D).multimesh.instance_count
	assert_eq(count, (L.small as Array).size(), "every small rock, in its chunk")
	assert_gt(small.size(), 1, "in more than one chunk")
