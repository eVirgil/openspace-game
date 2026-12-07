extends SceneTree
## Issue #875 trace (headless, real physics, the real town scene): the red desert
## world. It loads (PLACE_*), its town stands with red locals in it (TOWN_*), its
## five Remnant outposts are built (OUTPOSTS_*), its own people walk the desert
## half (NATIVES_*), a skirmish waits on the way up (ENCOUNTER), and standing in
## the thickest mountain pocket costs no more frame than the street (FRAME_*),
## the Crown's streets are lived in (LIFE_*) and the skyway carries traffic (TRAFFIC_*).
## Writes test_results/red_world_trace.txt for tests/test_red_world_trace.gut.gd.
##
## Run: godot --headless --fixed-fps 60 --path . -s res://scenes/red_world_trace.gd

const OUT := "res://test_results/red_world_trace.txt"
const Landforms := preload("res://src/systems/look/desert_landforms.gd")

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


## The worst frame over `n` frames from here (after `settle` frames to let any
## rebuild land).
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


## City life on the Crown's quarter: stand on the wall street outside the north
## wall and see who and what comes (LIFE_*), that the walkers walk, and what it
## costs a frame while it is all being built.
func _city_life() -> void:
	var life = demo.heights.centre("crown").get("life") if demo.heights != null else null
	out("LIFE_NODE", life != null)
	if life == null:
		return
	out("LIFE_WALKER_SLOTS", (life.plan.walkers as Array).size())
	out("LIFE_PARKED_SLOTS", (life.plan.parked as Array).size())
	demo.npc_brains = true                    # their Townsfolk walks them (the rest of this trace has brains off)
	place(Vector3(-45.0, 0.3, -117.0))
	_worst = 0.0
	_last = 0
	_measuring = true
	await frames(420)
	_measuring = false
	out("FRAME_LIFE_BUILD_MS", snappedf(_worst, 0.01))
	var was := {}
	for id in life.walkers:
		was[id] = life.walkers[id].global_position
	out("LIFE_WALKERS", life.walkers.size())
	out("LIFE_WALKERS_MAX", int(life.cfg.walkers.max))
	out("LIFE_PARKED", life.parked.size())
	var kinds := {}
	var ticking := 0
	var rideable := 0
	var off_floor := 0
	for id in life.parked:
		var s: SpeederNode = life.parked[id]
		kinds["%s/%s" % [s.cfg.get("id", ""), s.paint]] = true
		ticking += 1 if s.is_physics_processing() else 0
		rideable += 1 if s.rideable else 0
		off_floor += 1 if absf(s.global_position.y - float(s.cfg.get("hover_height", 1.05))) > 0.3 else 0
	out("LIFE_PARKED_KINDS", kinds.size())
	out("LIFE_PARKED_TICKING", ticking)
	out("LIFE_PARKED_RIDEABLE", rideable)
	out("LIFE_PARKED_OFF_FLOOR", off_floor)
	out("LIFE_SQUARES", life.built.size())
	out("LIFE_SQUARE_PEOPLE", life.people.size())
	out("LIFE_VENDORS", life.vendors.size())
	out("LIFE_VENDORS_GIVEN", demo.gear.vendors.filter(func(v): return str(v.cfg.get("marker", "")).begins_with("crown_quarter/")).size() if demo.gear != null else 0)
	var open := 0
	for v in life.vendors:
		if demo.gear != null and demo.gear.vendor_open.is_valid() and bool(demo.gear.vendor_open.call(str(v.cfg.marker))):
			open += 1
	out("LIFE_VENDORS_OPEN", open)
	out("LIFE_STALLS", life.stalls().size())
	out("LIFE_STALLS_WATCHED", life.stalls().filter(func(st): return demo.race_stalls().has(st)).size())
	out("LIFE_STALL_SHOPS", ",".join(life.stalls().map(func(st): return str(st.shop_id))))
	# (The squares' people built before this trace turned the brains on are not in it.)
	out("LIFE_FOLK", life.folk != null and life.walkers.values().all(func(g): return life.folk.brains.has(g)))
	out("FRAME_LIFE_MS", await worst_over(240, 0))
	var moved := 0
	var stuck := 0
	var fell := 0
	for id in life.walkers:
		var g = life.walkers[id]
		if was.has(id) and (g.global_position - (was[id] as Vector3)).length() > 2.0:
			moved += 1
		stuck += int(g.stuck_events)
		fell += 1 if absf(g.global_position.y) > 0.5 else 0
	out("LIFE_WALKERS_MOVED", moved)
	out("LIFE_WALKERS_KEPT", was.keys().filter(func(id): return life.walkers.has(id)).size())
	out("LIFE_WALKERS_STUCK", stuck)
	out("LIFE_WALKERS_OFF_FLOOR", fell)
	# (The skyway holds still meanwhile: the traffic section after finds it as it would.)
	var tr = demo.heights.traffic
	if tr != null:
		tr.set_physics_process(false)
	await _street(life)
	await _street_thief(life)
	if tr != null:
		tr.set_physics_process(true)
	# Walk away: they are let go, and the squares' people sleep.
	place(Vector3(0.0, 0.3, 0.0))
	await frames(40)
	place(Vector3(40.0, 0.3, 60.0))
	await frames(260)
	out("LIFE_WALKERS_AFTER_LEAVING", life.walkers.values().filter(func(g): return is_instance_valid(g) and Vector2(g.global_position.x + 45.0, g.global_position.z + 117.0).length() < 60.0).size())
	out("LIFE_FREES", life.frees)
	out("LIFE_PEOPLE_ASLEEP", life.people.filter(func(g): return g.process_mode == Node.PROCESS_MODE_DISABLED).size())
	demo.npc_brains = false


## Issue #1104: the thief. Waits for two walkers near (you back where you stood),
## starts one by name and walks the victim up; out("<key>_...") for each run.
func _thief_start(st, life, spot: Vector3) -> bool:
	place(spot)
	var n := 0
	while st.near_walkers(spot).size() < 2 and n < 900:
		await physics_frame
		place(spot)
		n += 1
	WorldState.credits = 100
	st.force = "thief"
	if not st.try_start():
		return false
	n = 0
	while st.phase == st.Phase.WALK and n < 1600:
		await physics_frame
		n += 1
	return st.phase == st.Phase.CHASE


func _locals() -> int:
	return int(WorldState.standing.get("locals", 0))


## Run them down and give it back; again and keep it; again and let them go.
func _street_thief(life) -> void:
	var st = demo.heights.street
	if st == null:
		return
	var pl = demo._player
	var spot: Vector3 = pl.global_position
	var gear = demo.gear
	# Give it back.
	var ok: bool = await _thief_start(st, life, spot)
	out("THIEF_RUNNING", ok)
	if not ok:
		return
	var runner: NpcBody = st.runner
	var victim: NpcBody = st.who
	out("THIEF_CAST", runner != null and runner != victim and life.walkers.values().has(runner) and life.walkers.values().has(victim))
	out("THIEF_CORNERS", st.chase.corners())
	var at_runner := true
	if demo.get("objective_hud") != null:
		at_runner = demo.objective_hud.where("street:thief").distance_to(runner.global_position) < 0.1
	out("THIEF_ON_MINIMAP", runner.hostile)
	out("THIEF_POINTER", str(Objective.current().get("target", "")) == "street:thief" and at_runner)
	var from: Vector3 = runner.global_position
	await frames(300)
	out("THIEF_RAN_M", snappedf(runner.global_position.distance_to(from), 0.1))
	var off := 0
	for q in st.chase.trail:
		off += 0 if st.chase.on_street(q, 1.5) else 1
	out("THIEF_TRAIL", st.chase.trail.size())
	out("THIEF_OFF_STREET", off)
	# Run them down (stand by them) and hit them: they give up and drop it, once.
	place(runner.global_position + (spot - runner.global_position).normalized() * 3.0)
	runner.apply_damage(4.0)
	await frames(2)
	runner.apply_damage(4.0)
	await frames(2)
	out("THIEF_GAVE_UP", st.chase.gave_up and not runner.dead and st.phase == st.Phase.RETURN)
	out("THIEF_DROPS", st.chase.drops)
	out("THIEF_OFF_MINIMAP_AFTER", not runner.hostile)
	out("THIEF_BACK_AMONG_LOCALS", life.folk.brains.has(runner))
	var goods: Dictionary = st.goods.duplicate()
	out("THIEF_GOODS", str(goods.get("label", "")))
	var cr0: int = WorldState.credits
	gear._take(st.chase.drop)
	out("THIEF_PICKED_UP", st.has_goods())
	var s0 := _locals()
	place(victim.global_position + victim.global_transform.basis.z * 1.6)
	await frames(10)
	out("THIEF_CARD", st.phase == st.Phase.TALK and st.hud.card.visible)
	out("THIEF_GIVEN", st.choose("give"))
	out("THIEF_REWARD_CR", WorldState.credits - cr0)
	out("THIEF_STANDING_UP", _locals() - s0)
	out("THIEF_GOODS_GONE", not st.has_goods())
	# Keep it: walk off with it.
	ok = await _thief_start(st, life, spot)
	out("THIEF_KEEP_RUNNING", ok)
	if ok:
		victim = st.who
		st.runner.apply_damage(4.0)
		await frames(2)
		out("THIEF_KEEP_TAKE", str(gear._take(st.chase.drop)) if st.chase.drop != null else "no drop")
		s0 = _locals()
		place(victim.global_position + (spot - victim.global_position).normalized() * -95.0 + Vector3.UP * 0.3)
		await frames(10)
		out("THIEF_KEPT", str(st.ended[-1]) == str(["thief", "keep"]))
		out("THIEF_STANDING_DOWN", _locals() - s0)
		out("THIEF_SHUT_S", snappedf(life.shut_left, 1.0))
		var mk := str(life.vendors[0].cfg.marker) if not life.vendors.is_empty() else ""
		out("THIEF_STALL_SHUT", mk != "" and not bool(gear.vendor_open.call(mk)))
		life.shut_left = 0.0
	# Let them go.
	ok = await _thief_start(st, life, spot)
	out("THIEF_AWAY_RUNNING", ok)
	if ok:
		var r: NpcBody = st.runner
		place(r.global_position + (r.global_position - spot).normalized() * -130.0 + Vector3.UP * 0.3)
		await frames(5)
		out("THIEF_GOT_AWAY", str(st.ended[-1]) == str(["thief", "got_away"]) and (not is_instance_valid(r) or r.is_queued_for_deletion()))
		out("THIEF_ENDED", not st.busy() and Objective.street.is_empty())
	place(spot)
	WorldState.credits = 60
	await frames(2)


## Issue #1103: street events among the walkers. None inside the gap or while you
## ride; then a grudge (picked by name): a walker walks up and the talk opens with
## no [E]; paying takes the credits and ends it; pushing back makes that one person
## fight and nobody else.
func _street(life) -> void:
	var st = demo.heights.street
	out("STREET_NODE", st != null)
	if st == null:
		return
	var pl = demo._player
	out("STREET_NEAR", st.near_walkers(pl.global_position).size())
	out("STREET_NONE_IN_GAP", not st.try_start() and st.started == 0)
	var rides: Array = demo.get_tree().get_nodes_in_group(SpeederNode.GROUP)
	var s = rides[0] if not rides.is_empty() else null
	out("STREET_RIDEABLE_SPEEDERS", rides.size())
	if s != null:
		s.riding = true
		st.force = "grudge"
		out("STREET_NONE_RIDING", not st.try_start())
		s.riding = false
	pl.piloting = true
	st.force = "grudge"
	out("STREET_NONE_FLYING", not st.try_start())
	pl.piloting = false
	st.force = ""
	# Pay.
	WorldState.credits = 100
	st.force = "grudge"
	out("STREET_CAST", st.try_start() and life.walkers.values().has(st.who))
	var g: NpcBody = st.who
	var from: float = g.global_position.distance_to(pl.global_position) if g != null else -1.0
	out("STREET_CAST_FROM_M", snappedf(from, 0.1))
	out("STREET_CAST_LEFT_STROLL", g != null and not life.folk.brains.has(g))
	var n := 0
	while st.phase == st.Phase.WALK and n < 1600:
		await physics_frame
		n += 1
	out("STREET_WALK_UP_S", snappedf(n / 60.0, 0.1))
	out("STREET_TALK_OPEN", st.phase == st.Phase.TALK and st.hud.card.visible)
	out("STREET_TALK_M", snappedf(g.global_position.distance_to(pl.global_position), 0.1) if g != null else -1.0)
	out("STREET_REASON", st.reason != "")
	out("STREET_PAID", st.choose("pay") and WorldState.credits == 60)
	out("STREET_ENDED", not st.busy() and not st.hud.card.visible)
	out("STREET_BACK_TO_STROLL", g != null and life.folk.brains.has(g))
	out("STREET_NONE_AFTER_IN_GAP", not st.try_start())
	# Push back.
	st.force = "grudge"
	st.try_start()
	n = 0
	while st.phase == st.Phase.WALK and n < 1600:
		await physics_frame
		n += 1
	var f: NpcBody = st.who
	out("STREET_PUSH_OPEN", st.phase == st.Phase.TALK)
	out("STREET_PUSHED", st.choose("push"))
	await frames(120)
	var hostile := {}
	for w in life.walkers.values() + st.fighters:
		if is_instance_valid(w) and w.hostile:
			hostile[w] = true
	out("STREET_HOSTILE", hostile.size())
	out("STREET_HOSTILE_IS_CAST", hostile.has(f))
	out("STREET_FOLK_CALM", not life.folk.alarm.active())
	out("STREET_ENDED_LOG", ",".join(st.ended.map(func(e): return "%s/%s" % e)))
	# Off the street before they shoot: the rest of the trace is not a fight.
	var fight = demo.get_node_or_null("StreetFight_1")
	if fight != null:
		fight.queue_free()
	if is_instance_valid(f):
		life.walkers.erase(life.walkers.find_key(f))
		f.queue_free()
	await frames(2)
	# Walk off mid-talk: that is pushing back.
	st.force = "grudge"
	st.try_start()
	n = 0
	while st.phase == st.Phase.WALK and n < 1600:
		await physics_frame
		n += 1
	var w2: NpcBody = st.who
	var back: Vector3 = pl.global_position
	place(back + Vector3(16.0, 0.0, 0.0))
	await frames(30)
	out("STREET_WALKED_OFF", str(st.ended[-1]) == str(["grudge", "push"]) and st.fighters.has(w2))
	place(back)
	fight = demo.get_node_or_null("StreetFight_2")
	if fight != null:
		fight.queue_free()
	if is_instance_valid(w2):
		life.walkers.erase(life.walkers.find_key(w2))
		w2.queue_free()
	WorldState.credits = 60
	await frames(2)


## Traffic on the skyway: its lines lie on the deck and the ramps (TRAFFIC_OFF_*),
## watched from beside the deck speeders come, drive, pass and stay at their
## height, one shot to bits leaves the road, they go round you standing in the
## lane, and they are let go when you leave.
func _traffic() -> void:
	var tr = demo.heights.traffic if demo.heights != null else null
	out("TRAFFIC_NODE", tr != null and tr.sim != null)
	if tr == null or tr.sim == null:
		return
	out("TRAFFIC_TRACKS", tr.tracks.size())
	out("TRAFFIC_CARS", tr.sim.cars.size())
	var ground: WorldGround = demo.pilot.ground
	var pass_m := float(tr.cfg.lane_m) - float(tr.cfg.pass_m)
	var checked := 0
	var off := 0
	var blocked := 0
	for t in tr.tracks:
		for i in range(0, int(t.n), 2):
			for lat in ([0.0, -pass_m] if int(t.pass[i]) == 1 else [0.0]):
				checked += 1
				var on := false
				var hit := false
				# (Where a ramp's lane meets the deck there is a hair's gap between the two floors.)
				for nudge in [0.0, 0.4, -0.4]:
					var p: Vector3 = t.pts[i] + t.rights[i] * (lat + nudge) + t.ups[i] * 1.5
					if absf(ground.height_above(p) - 1.5) < 0.4:
						on = true
						hit = ground.hit(p, 1.2) != ""
						break
				off += 0 if on else 1
	out("TRAFFIC_POINTS", checked)
	out("TRAFFIC_OFF_GROUND", off)
	out("TRAFFIC_BLOCKED", blocked)
	# Watch from beside a stretch of plain deck.
	var ring: Dictionary = tr.tracks[0]
	var n := int(ring.n)
	var at := 0
	for i in range(0, n, 20):
		var ok := true
		for k in range(-160, 200, 20):
			ok = ok and int(ring.pass[posmod(i + k, n)]) == 1
		if ok:
			at = i
			break
	var up: Vector3 = ring.ups[at]
	var before := get_root().get_camera_3d()
	var cam := Camera3D.new()
	get_root().add_child(cam)
	cam.global_position = (ring.pts[at] as Vector3) + up * 7.0 + (ring.rights[at] as Vector3) * 9.0
	cam.make_current()
	_worst = 0.0
	_last = 0
	_measuring = true
	await frames(600)
	_measuring = false
	out("FRAME_TRAFFIC_BUILD_MS", snappedf(_worst, 0.01))
	var was := {}
	for id in tr.nodes:
		was[id] = tr.nodes[id].global_position
	out("TRAFFIC_SPEEDERS", tr.nodes.size())
	out("TRAFFIC_MAX", int(tr.cfg.max))
	out("FRAME_TRAFFIC_MS", await worst_over(900, 0))
	var moved := 0
	var off_height := 0
	var ticking := 0
	var rideable := 0
	var looks := {}
	var closest := INF
	var ids: Array = tr.nodes.keys()
	for id in ids:
		var s: SpeederNode = tr.nodes[id]
		moved += 1 if was.has(id) and (s.global_position - (was[id] as Vector3)).length() > 20.0 else 0
		off_height += 1 if absf(ground.height_above(s.global_position) - float(s.cfg.get("hover_height", 1.05))) > 0.3 else 0
		ticking += 1 if s.is_physics_processing() else 0
		rideable += 1 if s.rideable else 0
		looks["%s/%s" % [s.cfg.get("id", ""), s.paint]] = true
		for id2 in ids:
			if id2 > id:
				closest = minf(closest, s.global_position.distance_to(tr.nodes[id2].global_position))
	out("TRAFFIC_MOVED", moved)
	out("TRAFFIC_KEPT", was.keys().filter(func(id): return tr.nodes.has(id)).size())
	out("TRAFFIC_OFF_HEIGHT", off_height)
	out("TRAFFIC_TICKING", ticking)
	out("TRAFFIC_RIDEABLE", rideable)
	out("TRAFFIC_LOOKS", looks.size())
	out("TRAFFIC_CLOSEST_M", snappedf(closest, 0.1))
	out("TRAFFIC_PASSES", tr.sim.passes)
	# Shoot one to bits: its car is off the road.
	if not ids.is_empty():
		var shot: SpeederNode = tr.nodes[ids[0]]
		shot.apply_damage(float(shot.model.max_hp) * 2.0)
		await frames(3)
		out("TRAFFIC_WRECKS", tr.wrecks)
		out("TRAFFIC_WRECK_OFF_ROAD", tr.sim.cars[ids[0]].out_s > 0.0 and not tr.nodes.has(ids[0]))
	# Stand in the lane: they go round, nobody drives through you.
	var stand: Vector3 = (ring.pts[at] as Vector3) + up * 0.4
	place(stand)
	var nearest := INF
	for k in 1800:
		await physics_frame
		place(stand)
		if k < 150:
			continue                      # (you did not walk here: one already on top of the spot can not stop)
		for id in tr.nodes:
			var d: Vector3 = tr.nodes[id].global_position - stand
			d -= up * d.dot(up)
			nearest = minf(nearest, d.length())
	out("TRAFFIC_NEAREST_TO_YOU_M", snappedf(nearest, 0.01))
	out("TRAFFIC_FORCED", tr.sim.forced)
	# Leave: they are let go.
	place(Vector3(40.0, 0.3, 60.0))
	cam.global_position += up * 900.0
	await frames(30)
	out("TRAFFIC_AFTER_LEAVING", tr.nodes.size())
	out("TRAFFIC_FREES", tr.frees)
	cam.queue_free()
	if before != null and is_instance_valid(before):
		before.make_current()
	await frames(2)


func _run() -> void:
	await frames(2)
	WorldState.system = "red_reach"
	GameFlow.planet_id = "port_red"
	GameFlow.arrival = {}
	demo = load("res://scenes/town_demo.gd").new()
	demo.npc_brains = false
	demo.use_look = false
	get_root().add_child(demo)
	await frames(40)
	var planet: Dictionary = demo.planet
	out("PLACE", str(planet.get("id", "")))
	out("SYSTEM", PlanetGen.current_system())
	out("TYPE", str(planet.get("type", "")))
	out("BALL_R", PlanetSphere.current.radius if PlanetSphere.current != null else 0.0)
	out("ENCOUNTER", demo.pilot.encounter_id() if demo.pilot != null else "")
	# The town and who lives in it.
	var boxes: Array = demo.town.boxes()
	out("TOWN_BOXES", boxes.size())
	out("TOWN_TOWERS", boxes.filter(func(b): return str(b.get("look", "")).begins_with("tower_")).size())
	out("TOWN_ERRORS", demo.town.validate().size())
	var red: Array = demo.town.markers().filter(func(m): return str(m.get("soldier", "")).begins_with("red_local"))
	out("TOWN_RED_LOCALS", red.size())
	var pl = demo._player
	out("PLAYER_ON_GROUND", pl != null and pl.is_on_floor())
	# The outposts.
	var op = demo.outposts
	out("OUTPOSTS_BUILT", op.outposts.size() if op != null else 0)
	out("OUTPOSTS_GUARDS", op.guards.size() if op != null else 0)
	out("OUTPOSTS_IDS", ",".join((op.outposts if op != null else []).map(func(o): return str(o.id))))
	# The natives.
	var nd = demo.natives
	out("NATIVES_PACKS", nd.packs.size() if nd != null else 0)
	out("NATIVES_LABEL", str(planet.get("natives", {}).get("people", {}).get("label", "")))
	# The mountains: how many, and the worst frame among the thickest pocket.
	var data := Landforms.load_for(planet)
	var sp: PlanetSphere = PlanetSphere.current
	var spots: Array = Landforms.mountain_spots(data, sp)
	out("MOUNTAINS", spots.size())
	out("TUNNEL_RANGES", spots.filter(func(m): return m.has("course")).size())
	out("FRAME_STREET_MS", await worst_over(120))
	await _city_life()
	await _traffic()
	# The pocket with the most peaks within 600 m of its middle.
	var best := Vector2.ZERO
	var most := -1
	for c in data.get("mountain_clusters", []):
		var m := sp.map_from_lat_lon(float(c.lat), float(c.lon))
		var n := spots.filter(func(s): return sp.ground_dist(s.map, m) < 600.0).size()
		if n > most:
			most = n
			best = m
	out("POCKET_PEAKS", most)
	var at := sp.surface_at(best.x, best.y)
	place(at + sp.up_at(at) * 2.0)
	out("FRAME_POCKET_MS", await worst_over(240, 120))
	out("POCKET_ON_GROUND", pl != null and pl.is_on_floor())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://test_results"))
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	demo.queue_free()
	demo = null
	await frames(3)
	GameFlow.reset()
	quit()
