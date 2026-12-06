extends SceneTree
## Issue #875 trace (headless, real physics, the real town scene): the red desert
## world. It loads (PLACE_*), its town stands with red locals in it (TOWN_*), its
## five Remnant outposts are built (OUTPOSTS_*), its own people walk the desert
## half (NATIVES_*), a skirmish waits on the way up (ENCOUNTER), and standing in
## the thickest mountain pocket costs no more frame than the street (FRAME_*).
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
	# Walk away: they are let go, and the squares' people sleep.
	place(Vector3(0.0, 0.3, 0.0))
	await frames(40)
	place(Vector3(40.0, 0.3, 60.0))
	await frames(260)
	out("LIFE_WALKERS_AFTER_LEAVING", life.walkers.values().filter(func(g): return is_instance_valid(g) and Vector2(g.global_position.x + 45.0, g.global_position.z + 117.0).length() < 60.0).size())
	out("LIFE_FREES", life.frees)
	out("LIFE_PEOPLE_ASLEEP", life.people.filter(func(g): return g.process_mode == Node.PROCESS_MODE_DISABLED).size())
	demo.npc_brains = false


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
