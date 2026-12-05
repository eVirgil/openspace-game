extends SceneTree
## Issue #877 trace (headless, real physics, the real town scene on the red
## desert world): the mountain towns. Every place stands on its peak (PLACES_*),
## the people are there (PEOPLE_*), the lift carries you from the sand to the top
## (LIFT_*), you can stand on its bridge and walk into the town (TOP_*), the road
## up Highfold's peak is ground the whole way with nothing in a speeder's way
## (ROAD_*), the town costs no more frame than the port's street (FRAME_*), and
## the Red Heights' city stands on its centre rocks (HEIGHTS_*: built in wedges,
## its roofs the ship's ground and solid underfoot, the lift's side left open;
## SKYWAY_*: the skyway's deck, merge ramps and slip, and a speeder's ride on them).
## Writes test_results/mountain_towns_trace.txt for tests/test_mountain_towns_trace.gut.gd.
##
## Run: godot --headless --fixed-fps 60 --path . -s res://scenes/mountain_towns_trace.gd

const OUT := "res://test_results/mountain_towns_trace.txt"
const SKY_DT := 1.0 / 60.0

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
	_skyway(h)
	out("FRAME_HEIGHTS_MS", await worst_over(120))


## The Red Heights' skyway (SKYWAY_*): its deck and merge ramps are a speeder's
## ground and solid the whole way with nothing in the way, the port's road down
## slips onto the deck without a step, and a speeder rides up one ramp, round
## the whole loop and down another without leaving it (SKYWAY_DRIVE_*).
func _skyway(h) -> void:
	var sky: Dictionary = h.sky
	out("SKYWAY", not sky.is_empty())
	if sky.is_empty():
		return
	var ground: WorldGround = demo.pilot.ground
	var sp := ground.sphere()
	var loop: Array = Array(sky.path)
	var n := loop.size()
	var lap: Array = loop.duplicate()
	lap.append(loop[0])
	var sd := _road_check(lap, Transform3D.IDENTITY)
	var km := 0.0
	for i in n:
		km += (lap[i] as Vector3).distance_to(lap[i + 1]) / 1000.0
	out("SKYWAY_KM", snappedf(km, 0.01))
	out("SKYWAY_POINTS", (sd.pts as Array).size())
	out("SKYWAY_BAD_GROUND", sd.bad_h)
	out("SKYWAY_WORST_DH", snappedf(sd.worst, 0.01))
	out("SKYWAY_BLOCKED", sd.bad_hit)
	out("SKYWAY_BAD_COLLIDER", sd.bad_ray)
	var over_lo := INF
	for p: Vector3 in loop:
		var q := sp.world_to_map(p)
		over_lo = minf(over_lo, (p - sp.surface_at(q.x, q.y)).dot(sp.up_at(p)))
	out("SKYWAY_OVER_GROUND_M", snappedf(over_lo, 0.1))
	var bad := [0, 0, 0]
	var pts_n := 0
	for r in sky.ramps:
		var rd := _road_check(Array(r.path).slice(1), Transform3D.IDENTITY)   # a kerb closes the lane's first metre
		pts_n += (rd.pts as Array).size()
		bad[0] += int(rd.bad_h)
		bad[1] += int(rd.bad_hit)
		bad[2] += int(rd.bad_ray)
		print("    ramp %s: %d points, %d not ground, %d blocked, %d no collider, worst %.2f m" % [r.id, (rd.pts as Array).size(), rd.bad_h, rd.bad_hit, rd.bad_ray, rd.worst])
	out("SKYWAY_RAMPS", (sky.ramps as Array).size())
	out("SKYWAY_RAMP_POINTS", pts_n)
	out("SKYWAY_RAMP_BAD_GROUND", bad[0])
	out("SKYWAY_RAMP_BLOCKED", bad[1])
	out("SKYWAY_RAMP_BAD_COLLIDER", bad[2])
	var worst_body := 0
	for bd in (sky.root as Node3D).find_children("*", "StaticBody3D", true, false):
		worst_body = maxi(worst_body, bd.get_child_count())
	out("SKYWAY_WORST_BODY", worst_body)
	out("SKYWAY_MESHES", (sky.root as Node3D).find_children("*", "GeometryInstance3D", true, false).size())
	out("SKYWAY_LIGHTS", (sky.root as Node3D).find_children("*", "Light3D", true, false).size())
	# The slip: from the middle of the port's road down across to the deck's
	# middle, the ground has no step and nothing stands in the way.
	var slip: Dictionary = sky.slip
	out("SKYWAY_SLIP", not slip.is_empty())
	if not slip.is_empty():
		var a: Vector3 = slip.at
		var b: Vector3 = loop[0]
		for p: Vector3 in loop:
			if p.distance_squared_to(a) < b.distance_squared_to(a):
				b = p
		var up := sp.up_at(a)
		var step := 0.0
		var blocked := 0
		var last := NAN
		var k := maxi(2, int(a.distance_to(b) / 0.5))
		for i in k + 1:
			var p := a.lerp(b, float(i) / float(k)) + up * 4.0
			var e := p.dot(up) - ground.height_above(p)
			if not is_nan(last):
				step = maxf(step, absf(e - last))
			last = e
			if ground.hit(p - up * 2.5, 1.2) != "":
				blocked += 1
		out("SKYWAY_SLIP_ACROSS_M", snappedf(a.distance_to(b), 0.1))
		out("SKYWAY_SLIP_WORST_STEP_M", snappedf(step, 0.01))
		out("SKYWAY_SLIP_BLOCKED", blocked)
	# A speeder: up a ramp from the valley road, onto the deck, once round the
	# whole loop, and down the next ramp that leaves the way it is going.
	var ramps: Array = sky.ramps
	var half := float(sky.width) * 0.5
	var beside := func(r: Dictionary) -> int:      # how many of a ramp's first points are its lane beside the deck
		var c := 0
		for p: Vector3 in r.path:
			var best := INF
			for q: Vector3 in loop:
				best = minf(best, q.distance_to(p))
			if best > half + float(sky.ramp_width) * 0.5 + 1.5:
				break
			c += 1
		return c
	var nearest := func(p: Vector3) -> int:
		var j := 0
		for i in n:
			if (loop[i] as Vector3).distance_squared_to(p) < (loop[j] as Vector3).distance_squared_to(p):
				j = i
		return j
	var first: Dictionary = ramps[0]
	var lane: int = beside.call(first)
	var fp: PackedVector3Array = first.path
	var j0: int = nearest.call(fp[lane / 2])
	var dir := 1 if ((loop[(j0 + 1) % n] as Vector3) - (loop[j0] as Vector3)).dot(fp[0] - fp[lane - 1]) > 0.0 else -1
	var route: Array = []
	var room := PackedFloat32Array()
	var part: Array = []                           # 0 a ramp, 1 the deck, 2 crossing between a lane and the deck
	for i in range(fp.size() - 1, lane / 2 - 1, -1):
		route.append(fp[i])
		room.append(float(sky.ramp_width) * 0.5 - 1.0)
		part.append(0 if i > lane / 2 + 1 else 2)
	var down: Dictionary = {}
	var j1 := -1
	for r in ramps.slice(1):
		var rp: PackedVector3Array = r.path
		var l: int = beside.call(r)
		var j: int = nearest.call(rp[0])
		if ((loop[posmod(j + dir, n)] as Vector3) - (loop[j] as Vector3)).dot(rp[l - 1] - rp[0]) > 0.0:
			down = r
			j1 = j
			break
	var count := n + (posmod((j1 - j0) * dir, n) if j1 >= 0 else 0) - 3
	for k in range(2, count):
		route.append(loop[posmod(j0 + dir * k, n)])
		room.append(half - 1.0)
		part.append(1)
	if not down.is_empty():
		var rp: PackedVector3Array = down.path
		for k in 3:
			part[part.size() - 1 - k] = 2
		for i in range(2, rp.size()):
			route.append(rp[i])
			room.append(float(sky.ramp_width) * 0.5 - 1.0)
			part.append(0 if i > 4 else 2)
	out("SKYWAY_DRIVE_UP", str(first.id))
	out("SKYWAY_DRIVE_DOWN", str(down.get("id", "")))
	var length := 0.0
	for i in range(1, route.size()):
		length += (route[i] as Vector3).distance_to(route[i - 1])
	out("SKYWAY_DRIVE_KM", snappedf(length / 1000.0, 0.01))
	var end: Vector3 = route[-1]
	var line: Array = []
	for p: Vector3 in route:
		line.append(p + sp.up_at(p) * 1.0)
	var m := HoverModel.new(HoverModel.load_config("speeder"), ground)
	var f: Vector3 = route[1] - route[0]
	m.place(line[0], atan2(-f.x, -f.z))
	var brain := SpeederBrain.new(m, "racer", 3)
	brain.follow_track(line, room)
	var t := 0.0
	var idx := 0
	var off := [0.0, 0.0, 0.0]
	var off_at := [0, 0, 0]
	var fell := 0.0
	var fast := 0.0
	var arrived := false
	while not arrived and t < 900.0 and m.alive():
		brain.pace = 0.7 if part[idx] == 1 else 0.4
		if idx >= route.size() - 3 and m.position.distance_to(end) < 8.0:
			arrived = true
			break
		var c := brain.update(SKY_DT)
		m.set_command(float(c.throttle), float(c.steer), bool(c.boost))
		m.step(SKY_DT)
		t += SKY_DT
		fast = maxf(fast, m.speed)
		var best := INF
		var best_k := idx
		for k in range(maxi(0, idx - 4), mini(route.size(), idx + 12)):
			var dd := m.position.distance_squared_to(route[k])
			if dd < best:
				best = dd
				best_k = k
		idx = best_k
		# How far from the line, square to it, and how far under it.
		var lat := INF
		for k in range(maxi(0, idx - 1), mini(route.size() - 1, idx + 1)):
			var a: Vector3 = route[k]
			var b: Vector3 = route[k + 1]
			var along := clampf((m.position - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
			var d := m.position - a.lerp(b, along)
			var up := sp.up_at(a)
			lat = minf(lat, (d - up * d.dot(up)).length())
			fell = maxf(fell, -d.dot(up))
		if lat > off[part[idx]]:
			off[part[idx]] = lat
			off_at[part[idx]] = idx
	print("    skyway drive: %s in %.0f s, got to point %d of %d, %.1f m off on the deck (point %d), %.1f m on a ramp (point %d), %.1f m under the line at worst, %.0f m/s at most, hp %d of %d" % [
		"done" if arrived else "NOT done", t, idx, route.size(), off[1], off_at[1], off[0], off_at[0], fell, fast, m.hp, m.max_hp])
	out("SKYWAY_DRIVE_DONE", arrived)
	out("SKYWAY_DRIVE_ALIVE", m.alive())
	out("SKYWAY_DRIVE_S", snappedf(t, 1.0))
	out("SKYWAY_DRIVE_DECK_OFF_M", snappedf(off[1], 0.1))
	out("SKYWAY_DRIVE_RAMP_OFF_M", snappedf(off[0], 0.1))
	out("SKYWAY_DRIVE_UNDER_M", snappedf(fell, 0.1))
	out("SKYWAY_DRIVE_HP_LOST", m.max_hp - m.hp)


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
