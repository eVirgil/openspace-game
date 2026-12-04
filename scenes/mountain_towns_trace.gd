extends SceneTree
## Issue #877 trace (headless, real physics, the real town scene on the red
## desert world): the mountain towns. Every place stands on its peak (PLACES_*),
## the people are there (PEOPLE_*), the lift carries you from the sand to the top
## (LIFT_*), you can stand on its bridge and walk into the town (TOP_*), the road
## up Highfold's peak is ground the whole way with nothing in a speeder's way
## (ROAD_*), the town costs no more frame than the port's street (FRAME_*), and
## the Red Heights' city stands on its centre rocks (HEIGHTS_*: built in wedges,
## its roofs the ship's ground and solid underfoot, the lift's side left open).
## Writes test_results/mountain_towns_trace.txt for tests/test_mountain_towns_trace.gut.gd.
##
## Run: godot --headless --fixed-fps 60 --path . -s res://scenes/mountain_towns_trace.gd

const OUT := "res://test_results/mountain_towns_trace.txt"

var demo
var lines := PackedStringArray()
var _last := 0
var _worst := 0.0
var _measuring := false


func _initialize() -> void:
	WorldState.reset()
	GameFlow.reset()
	GameFlow.dogfight_override = false
	GameFlow.change_scene = func(_p: String) -> void: pass
	_run()


func _process(_d: float) -> bool:
	var now := Time.get_ticks_usec()
	if _measuring and _last > 0:
		_worst = maxf(_worst, (now - _last) / 1000.0)
	_last = now
	return false


func out(k: String, v) -> void:
	lines.append("%s=%s" % [k, str(v)])
	print("  ", k, "=", v)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func worst_over(n: int, settle := 60) -> float:
	await frames(settle)
	_worst = 0.0
	_last = 0
	_measuring = true
	await frames(n)
	_measuring = false
	return snappedf(_worst, 0.01)


func place(p: Vector3) -> void:
	var pl = demo._player
	pl.global_position = p
	pl.velocity = Vector3.ZERO
	if "controller" in pl and pl.controller != null:
		pl.controller.velocity = Vector3.ZERO
		pl.controller.body_pos = p


func _run() -> void:
	await frames(2)
	WorldState.system = "red_reach"
	GameFlow.planet_id = "port_red"
	GameFlow.arrival = {}
	demo = load("res://scenes/town_demo.gd").new()
	demo.npc_brains = true                       # each town's own folk (their Townsfolk)
	demo.use_look = false
	get_root().add_child(demo)
	await frames(40)
	var st = demo.settlements
	out("PLACE", str(demo.planet.get("id", "")))
	out("PLACES", st.places.size() if st != null else 0)
	if st == null:
		_write()
		return
	st.build()                                   # everything, as if every peak were in sight
	await frames(30)
	out("PLACES_BUILT", st.places.filter(func(s): return s.has("root")).size())
	out("PEOPLE", st.people.size())
	out("VENDORS", st.vendors.size())
	out("LIFTS", st.lifts.size())
	st.start_brains()                            # the places built after the town's brains step
	out("FOLKS", st.folks.size())
	var walkers := 0
	for f in st.folks.values():
		for g in f.brains:
			if (f.brains[g].patrol_points as Array).size() >= 2:
				walkers += 1
	out("FOLKS_WALKERS", walkers)
	var gear = demo.get("gear")
	out("VENDORS_GIVEN", gear.vendors.filter(func(v): return str(v.cfg.get("marker", "")).contains("/") and st.place_by_id(str(v.cfg.marker).get_slice("/", 0)).size() > 0).size() if gear != null else 0)
	var sp: PlanetSphere = PlanetSphere.current
	var pl = demo._player
	out("FRAME_STREET_MS", await worst_over(120))

	# The lift at the Pilgrims' Rest: on at the sand, off at the top.
	var s: Dictionary = st.place_by_id("pilgrims_rest")
	var lift: Lift = s.get("lift_node")
	var rock: Transform3D = s.rock
	var up := rock.basis.y.normalized()
	out("LIFT_CLIMB_M", snappedf(float(s.lift.top) - float(s.lift.bottom), 0.1))
	place(rock * Vector3(lift.at.x, float(s.lift.bottom) + 1.2, 0.0))
	var t := 0
	while t < 60 * 30 and not (lift.i == 1 and not lift.moving):
		await physics_frame
		t += 1
	await frames(20)
	var lp: Vector3 = rock.affine_inverse() * pl.global_position
	out("LIFT_SECONDS", snappedf(t / 60.0, 0.1))
	out("LIFT_AT_TOP", lift.i == 1)
	out("LIFT_RIDES", lift.rides)
	out("LIFT_PLAYER_DY", snappedf(lp.y - float(s.lift.top), 0.01))
	out("LIFT_ON_FLOOR", pl.is_on_floor())

	# Off onto the bridge, then in at the town's gate.
	var deck: Array = s.lift.deck
	place(rock * Vector3((float(deck[0]) + float(deck[1])) * 0.5, float(s.height) + 1.0, 0.0))
	await frames(60)
	lp = rock.affine_inverse() * pl.global_position
	out("TOP_BRIDGE_ON_FLOOR", pl.is_on_floor())
	out("TOP_BRIDGE_DY", snappedf(lp.y - float(s.height), 0.01))
	var gate: Vector3 = Settlements.marker_point(s, "gate")
	place(gate + up * 1.0)
	await frames(60)
	out("TOP_GATE_ON_FLOOR", pl.is_on_floor())
	out("TOP_GATE_HEIGHT", snappedf(demo.pilot.ground.height_above(pl.global_position), 0.01))
	out("FRAME_TOWN_MS", await worst_over(120))

	# The road up Highfold's peak: ground all the way, nothing in a speeder's way.
	var so: Dictionary = st.place_by_id("highfold")
	var road: Dictionary = so.get("ramp", {})
	var srock: Transform3D = so.rock
	var sup := srock.basis.y.normalized()
	var path: Array = road.get("path", [])
	var rd := _road_check(path, srock)
	var pts: Array = rd.pts
	var bad_h: int = rd.bad_h
	var bad_hit: int = rd.bad_hit
	var bad_ray: int = rd.bad_ray
	var worst: float = rd.worst
	out("ROAD_POINTS", pts.size())
	out("ROAD_CLIMB_M", snappedf(float(so.height) - float(road.get("y0", 0.0)), 0.1))
	out("ROAD_LEN_M", snappedf(float(road.get("radius", 0.0)) * -float(road.get("start_angle", 0.0)), 1.0))
	out("ROAD_BAD_GROUND", bad_h)
	out("ROAD_WORST_DH", snappedf(worst, 0.01))
	out("ROAD_BLOCKED", bad_hit)
	out("ROAD_BAD_COLLIDER", bad_ray)
	# Its top end runs into the town's gate.
	var sg: Vector3 = srock.affine_inverse() * Settlements.marker_point(so, "gate")
	out("ROAD_END_TO_GATE_M", snappedf(Vector2(sg.x, sg.z).distance_to(Vector2((path[-1] as Vector3).x, (path[-1] as Vector3).z)), 0.1))
	out("ROAD_START_SAND_DY", snappedf(float(road.y0) - float(st._sand_y(so, path[0])), 0.01))
	await _heights(s)
	_write()


## A lit road's middle line (`path`, in `rock`'s frame) every 2 m: how many
## points are not a speeder's ground (bad_h), have something solid in the way
## (bad_hit) or nothing to walk on (bad_ray), and the worst ground error.
func _road_check(path: Array, rock: Transform3D) -> Dictionary:
	var up := rock.basis.y.normalized()
	var pts: Array = []
	for i in range(1, path.size()):
		var a: Vector3 = path[i - 1]
		var b: Vector3 = path[i]
		var n := maxi(1, int(a.distance_to(b) / 2.0))
		for k in n:
			pts.append(a.lerp(b, float(k) / float(n)))
	pts.append(path[-1])
	var o := { "pts": pts, "bad_h": 0, "bad_hit": 0, "bad_ray": 0, "worst": 0.0 }
	var space: PhysicsDirectSpaceState3D = demo.get_world_3d().direct_space_state
	for q in pts:
		var w: Vector3 = rock * q
		var hover := w + up * 1.5
		var h: float = demo.pilot.ground.height_above(hover)
		o.worst = maxf(o.worst, absf(h - 1.5))
		if absf(h - 1.5) > 0.6:
			o.bad_h += 1
		if demo.pilot.ground.hit(hover, 1.2) != "":
			o.bad_hit += 1
		var ray := PhysicsRayQueryParameters3D.create(w + up * 3.0, w - up * 3.0)
		var hit: Dictionary = space.intersect_ray(ray)
		if hit.is_empty() or absf((hit.position - w).dot(up)) > 0.7:
			o.bad_ray += 1
	return o


## The Red Heights' city on its centre rocks. `s` is the Pilgrims' Rest (its
## rock carries the old town's shelves under it).
func _heights(s: Dictionary) -> void:
	var h = demo.get("heights")
	out("HEIGHTS", h != null)
	if h == null:
		return
	h.build()                                    # every wedge, as if all were in sight
	await frames(20)
	out("HEIGHTS_CENTRES", h.centres.size())
	out("HEIGHTS_BOXES", h.boxes)
	out("HEIGHTS_SHAPES", h.shapes)
	out("HEIGHTS_SHACKS", h.shacks)
	var wedges := 0
	var worst_body := 0
	for e in h.centres:
		for w in e.wedges:
			if w.near != null:
				wedges += 1
				for b in (w.near as Node3D).find_children("*", "StaticBody3D", true, false):
					worst_body = maxi(worst_body, b.get_child_count())
	out("HEIGHTS_WEDGES", wedges)
	out("HEIGHTS_WORST_BODY", worst_body)
	# A roof on the old town's first shelf: the ship's ground knows it and the
	# player stands on it.
	var e: Dictionary = h.centre("old_town")
	var rock: Transform3D = e.rock
	var up := rock.basis.y.normalized()
	var pick: Dictionary = {}
	for b in demo.pilot.ground.boxes:
		if str(b.id).begins_with("heights/old_town/") and (b.max as Vector3).x > 5.0 and (b.max as Vector3).z > 5.0:
			pick = b
			break
	out("HEIGHTS_ROOF_FOUND", not pick.is_empty())
	if not pick.is_empty():
		var top: Vector3 = (pick.xf as Transform3D) * Vector3(0, (pick.max as Vector3).y, 0)
		out("HEIGHTS_ROOF_GROUND_DY", snappedf(demo.pilot.ground.height_above(top + up * 2.0) - 2.0, 0.01))
		place(top + up * 1.2)
		await frames(60)
		out("HEIGHTS_ROOF_ON_FLOOR", demo._player.is_on_floor())
		out("HEIGHTS_ROOF_PLAYER_DY", snappedf((demo._player.global_position - top).dot(up), 0.01))
	# The lift's side of the rock is open: nothing of the city in the shaft or
	# over the bridge from the lift to the town.
	var blocked := 0
	var lx := float(s.lift.x)
	for i in 40:
		var y := lerpf(float(s.lift.bottom) + 2.0, float(s.lift.top) + 2.0, i / 39.0)
		if str(demo.pilot.ground.hit((s.rock as Transform3D) * Vector3(lx, y, 0.0), 1.0)).begins_with("heights/"):
			blocked += 1
	var deck: Array = s.lift.deck
	for i in 40:
		var x := lerpf(float(deck[0]), float(deck[1]), i / 39.0)
		if str(demo.pilot.ground.hit((s.rock as Transform3D) * Vector3(x, float(s.height) + 1.5, 0.0), 1.0)).begins_with("heights/"):
			blocked += 1
	out("HEIGHTS_GATE_BLOCKED", blocked)
	# The Crown: the port's road down to the valley floor is a speeder's ground
	# and solid the whole way, with nothing of the city in it.
	var cw: Dictionary = (h.centre("crown") as Dictionary).get("way", {})
	out("CROWN_WAY", not cw.is_empty())
	if not cw.is_empty():
		var rd := _road_check(cw.ramp.path, cw.rock)
		out("CROWN_WAY_POINTS", (rd.pts as Array).size())
		out("CROWN_WAY_DROP_M", snappedf(float(cw.height) - float(cw.ramp.y0), 0.1))
		out("CROWN_WAY_BAD_GROUND", rd.bad_h)
		out("CROWN_WAY_WORST_DH", snappedf(rd.worst, 0.01))
		out("CROWN_WAY_BLOCKED", rd.bad_hit)
		out("CROWN_WAY_BAD_COLLIDER", rd.bad_ray)
		var worst_way := 0
		for bd in (cw.root as Node3D).find_children("*", "StaticBody3D", true, false):
			worst_way = maxi(worst_way, bd.get_child_count())
		out("CROWN_WAY_WORST_BODY", worst_way)
		# The valley floor at its foot is 80 m under the port's street.
		var foot: Vector3 = (cw.rock as Transform3D) * (cw.ramp.path[0] as Vector3)
		out("CROWN_FOOT_UNDER_PORT_M", snappedf(-foot.y, 0.1))
	out("FRAME_HEIGHTS_MS", await worst_over(120))


func _write() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://test_results"))
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	demo.queue_free()
	demo = null
	await frames(3)
	GameFlow.reset()
	quit()
