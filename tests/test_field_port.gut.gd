extends GutTest
## Issue #949: AZ-406's port is a sealed, lit station of its own, not a copy of the
## moon's. It is enclosed (a station block: wall, glass, a pit you fly down into)
## and its three bulbs hold their own fills (a salvage hall round a wreck, terraced
## hydroponic gardens and a dug-in barracks), none laid out like the moon's bulbs.
## At noon and at golden hour it reads at least as bright as the moon's port; and
## from the pit floor you can walk to the barracks door and the cantina.

const TownDemo := preload("res://scenes/town_demo.gd")
const TownLayout := preload("res://src/systems/world/town_layout.gd")
const PID := "scatter_field"
const MOON := "grit_station"


func before_each() -> void:
	WorldState.reset()
	GameFlow.reset()


func after_each() -> void:
	WorldState.reset()
	GameFlow.reset()


## A bulb's own layout: its size to the town ring's, its glass height to its size
## and the shapes laid in it (its zone's boxes, in its own frame: metres toward the
## gate and across, to the metre), so two bulbs can be told apart.
func _bulb_shape(town: Dictionary, st: Dictionary, w: Dictionary) -> Dictionary:
	var c := Vector3(float(w.center[0]), float(w.center[1]), float(w.center[2]))
	var g := Vector2(float(w.gate[0]), float(w.gate[1])).normalized()
	var boxes: Array = []
	for b in town.get("boxes", []):
		if str(b.get("zone", "")) != "dome_" + str(w.id) or str(b.id).ends_with("_ground"):
			continue
		var mid := (Vector3(b.min[0], b.min[1], b.min[2]) + Vector3(b.max[0], b.max[1], b.max[2])) * 0.5 - c
		boxes.append("%d,%d,%d" % [roundi(mid.x * g.x + mid.z * g.y), roundi(-mid.x * g.y + mid.z * g.x), roundi(mid.y)])
	boxes.sort()
	var r := float(w.radius)
	return { "size": snappedf(r / float(st.radius), 0.01), "glass": snappedf(float(w.get("dome_height", 0.0)) / r, 0.01), "boxes": boxes }


func test_it_is_an_enclosed_station_with_three_bulbs_of_its_own() -> void:
	var field := PlanetGen.build(PID)
	var st: Dictionary = field.town.get("station", {})
	assert_false(st.is_empty(), "the field's port is a sealed station")
	assert_true(bool(field.get("type_cfg", {}).get("enclosed", false)), "its type says enclosed")
	var bulbs: Array = st.get("domes", [])
	assert_eq(bulbs.size(), 3, "three bulbs off the pit")
	var fills := {}
	for w in bulbs:
		fills[str(w.fill)] = true
		assert_false(str(w.fill) in ["barracks", "homes"], "%s is not the moon's %s fill" % [w.id, w.fill])
	assert_eq(fills.size(), 3, "each bulb its own fill")
	var moon := PlanetGen.build(MOON)
	var mst: Dictionary = moon.town.station
	var theirs: Array = []
	for w in mst.get("domes", []):
		theirs.append(_bulb_shape(moon.town, mst, w))
	for w in bulbs:
		var mine := _bulb_shape(field.town, st, w)
		assert_gt((mine.boxes as Array).size(), 4, "%s is filled, not empty" % w.id)
		for t in theirs:
			assert_ne(JSON.stringify(mine), JSON.stringify(t), "%s is not laid out like a moon bulb" % w.id)


## The light on the floors of every dome, at one time of day: the scene's ambient
## fill plus each lamp's energy over its range, averaged over sample points a metre
## above the floor of the town dome and every bulb (Godot's omni falloff, 1 at the
## lamp to 0 at its range).
func _reading(t, st: Dictionary, boxes: Array) -> float:
	var amb: float = t.look.env.ambient_light_energy
	var lamps := (t.platform as Node).find_children("*", "OmniLight3D", true, false)
	var spots: Array = []
	var rings := [{ "c": st.center, "r": float(st.radius) }]
	for w in st.get("domes", []):
		rings.append({ "c": w.center, "r": float(w.radius) })
	for d in rings:
		var c := Vector3(float(d.c[0]), float(d.c[1]), float(d.c[2]))
		for k in 12:
			var a := TAU * k / 12.0
			for f in [0.25, 0.6]:
				var p: Vector3 = c + Vector3(cos(a), 0, sin(a)) * float(d.r) * f
				spots.append(Vector3(p.x, _floor_top(boxes, p) + 1.0, p.z))
	var total := 0.0
	for p in spots:
		var lit := amb
		for l in lamps:
			var ol := l as OmniLight3D
			if not ol.visible:
				continue
			var dist := ol.global_position.distance_to(p)
			if dist < ol.omni_range:
				lit += ol.light_energy * pow(1.0 - dist / ol.omni_range, ol.omni_attenuation)
		total += lit
	return total / float(spots.size())


## The top of the highest floor (or ramp, terrace, catwalk) under `p`.
func _floor_top(boxes: Array, p: Vector3) -> float:
	var top := 0.0
	var found := false
	for b in boxes:
		if not str(b.kind) in ["floor", "ramp"]:
			continue
		if p.x >= float(b.min[0]) and p.x <= float(b.max[0]) and p.z >= float(b.min[2]) and p.z <= float(b.max[2]):
			top = float(b.max[1]) if not found else maxf(top, float(b.max[1]))
			found = true
	return top


func _built(pid: String) -> Node:
	GameFlow.planet_id = pid
	var t = TownDemo.new()
	t.use_look = true
	t.lookdev_mode = true
	t.npc_brains = false
	add_child_autofree(t)
	for i in 600:
		if t.platform != null and t.look != null and t.platform.find_children("*", "OmniLight3D", true, false).size() > 0:
			break
		await wait_frames(1)
	await wait_frames(2)
	return t


func test_it_reads_as_bright_as_the_moon_port_at_noon_and_golden_hour() -> void:
	var readings := {}
	for pid in [PID, MOON]:
		var t = await _built(pid)
		assert_true(t.platform is AsteroidWorld, "%s is built as a sealed station" % pid)
		if not t.platform is AsteroidWorld:
			return
		var town: Dictionary = PlanetGen.build(pid).town
		for preset in ["noon", "golden"]:
			t.set_preset(preset)
			await wait_frames(1)
			readings["%s/%s" % [pid, preset]] = _reading(t, town.station, town.boxes)
		t.queue_free()
		await wait_frames(2)
	gut.p("light on the floors: %s" % [readings])
	for preset in ["noon", "golden"]:
		assert_gte(readings["%s/%s" % [PID, preset]], readings["%s/%s" % [MOON, preset]],
			"the field port at %s is at least as bright as the moon's" % preset)


func test_the_barracks_door_and_the_cantina_are_a_walk_from_the_pit() -> void:
	var town: Dictionary = PlanetGen.build(PID).town
	var st: Dictionary = town.station
	var pit := Vector3(float(st.pit.center[0]), 0.0, float(st.pit.center[2]))
	var layout := TownLayout.new()
	layout.load_from_dict(town)
	var nav := TownNav.new()
	add_child_autofree(nav)
	nav.build(layout, false)
	for i in 600:                          # the map takes the baked region on a later sync
		if nav.is_ready:
			break
		await wait_physics_frames(1)
	assert_true(nav.is_ready, "the town's walk mesh baked")
	var door := Vector3.INF
	var cantina := Vector3.INF
	for m in town.get("markers", []):
		var at := Vector3(float(m.pos[0]), float(m.pos[1]), float(m.pos[2]))
		if str(m.id) == "field_trooper_door":
			door = at
		elif str(m.id) == "bar_front":
			cantina = at
	assert_ne(door, Vector3.INF, "the barracks has a door post")
	assert_ne(cantina, Vector3.INF, "the cantina has its bar")
	for goal in [door, cantina]:
		if goal == Vector3.INF:
			continue
		var path: PackedVector3Array = nav.path(pit, goal)
		assert_gt(path.size(), 1, "a path from the pit floor to %s" % goal)
		if path.size() > 1:
			assert_lt(path[path.size() - 1].distance_to(goal), 3.0, "it ends at %s" % goal)


## From open space the field's port is its sealed station, glass and all, as its
## own scene builds it, with a lamp glowing over every dome.
func test_open_space_shows_the_sealed_port() -> void:
	GameFlow.planet_id = PlanetGen.open_space_id()
	WorldState.system = "red_reach"
	var n := {}
	for nb in PlanetGen.build(PlanetGen.open_space_id()).neighbours:
		if str(nb.id) == PID:
			n = nb
	assert_false(n.is_empty(), "open space in the red system draws AZ-406")
	if n.is_empty():
		return
	FieldRocks.layout_for(PID)
	var st := SpaceTravel.new()
	add_child_autofree(st)
	var root: Node3D = st._field_body(n)
	st.add_child(root)
	var ext := root.find_child("StationExterior", true, false)
	assert_not_null(ext, "the station's outside")
	var domes := 0
	var glass := RegEx.create_from_string("^Dome(_\\d+)?$")
	for mi in root.find_children("Dome*", "MeshInstance3D", true, false):
		if glass.search(str(mi.name)) != null:
			domes += 1
	assert_eq(domes, 1 + (_station_domes()), "the town's glass and every bulb's")
	var lamps := root.find_child("Lamps", true, false) as MultiMeshInstance3D
	assert_not_null(lamps, "its lamps")
	if lamps != null:
		assert_eq(lamps.multimesh.instance_count, domes, "a lamp over every dome")
	assert_null(root.find_child("Town", true, false).find_child("*", false, false) as MeshInstance3D, "no deck slab for a sealed port")


func _station_domes() -> int:
	return (PlanetGen.build(PID).town.station.get("domes", []) as Array).size()
