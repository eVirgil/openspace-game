extends Node3D
## Traffic on the Red Heights' skyway (the planet's `skyway_traffic`): speeders
## that drive the deck both ways round, go up and down the merge ramps, give way
## to each other and pass, for ever. Heights makes one when the planet has the
## block and the skyway is in the ground.
##
## The driving is TrafficSim's (pure numbers) on SkywayRoutes' tracks. This
## node steps it and carries a speeder (SpeederNode.carry: scenery, no hover step,
## not rideable) for each car near the eye, and lets it go when you leave it
## behind (docs/RENDER_RULES.md 10, 11): `in_m`, `out_m`, at most `max` at once,
## never one appearing within `pop_seen_m` in front of the camera. Shoot one to
## bits and its car is off the road for `respawn_s`. Off in a LAN game, like the
## other people built by distance.
##
## Issue #1106, highway robbery: a hauler carries a load (TrafficSim.rob). Wreck
## one and its two to four crates land on the deck round where it was, lie there
## for `cargo_keep_s` for you to pick up (GearController.drop_item, not saved),
## and the traffic goes round them. Robbing one costs `cargo_standing`. A loaded
## hauler rides `cargo_ride_low_m` lower, so you can tell which are worth it.

const Routes := preload("res://src/systems/world/skyway_routes.gd")
const Sim := preload("res://src/systems/world/traffic_sim.gd")

var demo
var ground: WorldGround
var cfg: Dictionary = {}
var tracks: Array = []
var sim
var nodes := {}                  ## car id -> its SpeederNode
var builds := 0
var frees := 0
var wrecks := 0
var taken := 0                   ## issue #1101: cars hijacked off the road
var robbed := 0                  ## loaded haulers shot to bits
var crates: Array = []           ## the crates lying on the deck: [node, seconds left, where, had a node]
var _drops := 0

var _tick := 0
var _speeders: Array = []        ## the rideable speeders in the world, looked up now and then
var _hover := {}                 ## model -> how high it rides
var _basis := {}                 ## car id -> the basis it was last drawn with (eased)


func setup(town_demo, world_ground: WorldGround, sky: Dictionary, traffic_cfg: Dictionary) -> void:
	demo = town_demo
	ground = world_ground
	cfg = traffic_cfg
	name = "SkywayTraffic"
	var sp := ground.sphere() if ground != null else null
	tracks = Routes.plan(sky, sp, cfg)
	if ground != null:
		for t in tracks:
			_seat(t)
	if not tracks.is_empty():
		sim = Sim.new(tracks, cfg)


## A ramp's foot runs out onto the open ground, which is not as flat as the plan:
## where a track turns round there, lift it onto whatever is under it.
func _seat(t: Dictionary) -> void:
	var n := int(t.n)
	var kind: PackedByteArray = t.kind
	var pts: PackedVector3Array = t.pts
	var ups: PackedVector3Array = t.ups
	var lift := PackedFloat32Array()
	lift.resize(n)
	var any := false
	for i in n:
		if int(kind[i]) != Routes.TURN:
			continue
		for k in range(-24, 25):
			var j := posmod(i + k, n)
			if lift[j] != 0.0 or int(kind[j]) == Routes.DECK:
				continue
			var h := 1.5 - ground.height_above(pts[j] + ups[j] * 1.5)
			lift[j] = clampf(h, 0.0, 1.5) if absf(h) < 1.5 else 0.0
			lift[j] = maxf(lift[j], 0.0001)        # (looked at)
			any = any or lift[j] > 0.02
	if not any:
		return
	# Eased along the line, so it is a rise and not a step.
	for i in n:
		if lift[i] == 0.0:
			continue
		var most := 0.0
		for k in range(-6, 7):
			most = maxf(most, lift[posmod(i + k, n)] * (1.0 - absf(float(k)) / 7.0))
		pts[i] += ups[i] * most
	t.pts = pts


func _eye() -> Vector3:
	return demo.sight_eye() if demo != null and demo.is_inside_tree() and demo.has_method("sight_eye") else Vector3.INF


func _in_view(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam != null and cam.is_position_in_frustum(at)


func _physics_process(dt: float) -> void:
	if sim == null or demo == null:
		return
	if NetSession.active():
		_clear()
		return
	_tick += 1
	_keep_crates(dt)
	var eye := _eye()
	sim.step(dt, eye, _others(eye))
	if _tick % 4 == 0 and eye != Vector3.INF:
		_build_step(eye)
	for id in nodes:
		var s = nodes[id]
		if is_instance_valid(s):
			_carry(sim.cars[id], s, dt)


## What else is on the road: you, and every speeder that can be ridden (yours,
## wherever you left it). [where, velocity, kind] each: you on foot are a person
## (stopped for), a speeder is a vehicle (gone round; you riding it, too).
func _others(eye: Vector3) -> Array:
	var out: Array = []
	if eye == Vector3.INF:
		return out
	if _tick % 30 == 1 or _speeders.is_empty():
		_speeders = get_tree().get_nodes_in_group(SpeederNode.GROUP)
	var reach := float(cfg.get("awake_m", 450.0))
	var riding := false
	for s in _speeders:
		if is_instance_valid(s) and s.model != null:
			riding = riding or s.riding
			if (s.model.position as Vector3).distance_squared_to(eye) < reach * reach:
				out.append([s.model.position, s.threat_velocity(), 0])
	var p = demo.get("_player")
	if p is CharacterBody3D and is_instance_valid(p) and not riding and not bool(p.get("piloting")):
		out.append([(p as CharacterBody3D).global_position, (p as CharacterBody3D).velocity, Sim.PERSON])
	for e in crates:
		out.append([e[2], Vector3.ZERO, 0])    # a crate in the lane: they go round it, as a thing in the road
	return out


func _build_step(eye: Vector3) -> void:
	var in_m := float(cfg.get("in_m", 320.0))
	var out_m := float(cfg.get("out_m", 380.0))
	for id in nodes.keys():
		var s = nodes[id]
		var c = sim.cars[id]
		if not is_instance_valid(s):
			_forget(id)
		elif c.out_s > 0.0 or (c.pos as Vector3).distance_to(eye) > out_m:
			s.queue_free()
			_forget(id)
			frees += 1
	if nodes.size() >= int(cfg.get("max", 12)):
		return
	var best = null
	var best_d := in_m
	var seen := float(cfg.get("pop_seen_m", 60.0))
	for c in sim.cars:
		if c.out_s > 0.0 or nodes.has(c.id):
			continue
		var d := (c.pos as Vector3).distance_to(eye)
		if d >= best_d or (d < seen and _in_view(c.pos)):
			continue
		best = c
		best_d = d
	if best != null:
		_node(best)


func _node(c) -> void:
	var mc := HoverModel.load_config(c.model)
	if mc.is_empty():
		return
	var s := SpeederNode.new()
	s.setup(demo, ground, mc, false, c.paint)
	add_child(s)
	s.name = "Traffic_%d" % c.id
	s.set_physics_process(false)
	s.set_meta("traffic", c.id)
	s.destroyed.connect(_on_wreck.bind(c.id))
	_hover[c.model] = float(mc.get("hover_height", 1.05))
	nodes[c.id] = s
	builds += 1
	_carry(c, s, 0.0)


func _carry(c, s: SpeederNode, dt: float) -> void:
	var up: Vector3 = c.up
	var right := (c.fwd as Vector3).cross(up)
	var fwd: Vector3 = ((c.fwd as Vector3) * maxf(float(c.v), 2.0) + right * float(c.lat_v)).normalized()
	var b := Basis.looking_at(fwd, up)
	if _basis.has(c.id) and dt > 0.0:
		b = (_basis[c.id] as Basis).slerp(b, 0.3).orthonormalized()
	_basis[c.id] = b
	var lean := clampf(float(c.turn) * float(c.v) * float(c.v) * 0.03 - float(c.lat_v) * 0.05, -0.3, 0.3)
	var ride := float(_hover.get(c.model, 1.05)) - (float(cfg.get("cargo_ride_low_m", 0.0)) if int(c.cargo) >= 0 else 0.0)
	s.carry(Transform3D(b, (c.pos as Vector3) + up * ride), float(c.v), lean, dt)


func _on_wreck(_at: Vector3, id: int) -> void:
	wrecks += 1
	var c = sim.cars[id]
	var load: Array = sim.rob(id)
	if not load.is_empty():
		_spill(c, load)
	sim.wreck(id, float(cfg.get("respawn_s", 90.0)))
	_forget(id)


## Issue #1101: car `id`'s speeder was hijacked (Hijack): its car is off the
## road for `respawn_s` (then another drives it), its scenery let go.
func take(id: int) -> void:
	if sim == null or id < 0 or id >= sim.cars.size():
		return
	sim.wreck(id, float(cfg.get("respawn_s", 90.0)))
	var s = nodes.get(id)
	if s != null and is_instance_valid(s):
		s.queue_free()
	_forget(id)
	taken += 1


## A hauler's load on the deck: each crate a pickup within `cargo_scatter_m` of
## where it was, along its lane and towards the deck's middle (never off the
## edge; on a ramp, along its line only), turned to the deck's up. Robbing it is
## a crime the locals hear about.
func _spill(c, load: Array) -> void:
	robbed += 1
	var tr: Dictionary = tracks[int(c.track)]
	var on_deck := int((tr.kind as PackedByteArray)[int(float(c.s) / float(tr.step)) % int(tr.n)]) == Routes.DECK
	var up: Vector3 = c.up
	var fwd: Vector3 = (c.fwd as Vector3).normalized()
	var right := fwd.cross(up).normalized()
	var reach := float(cfg.get("cargo_scatter_m", 4.5))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 1)) + robbed * 7919 + int(c.id)
	var gear = demo.get("gear") if demo != null else null
	var n := load.size()
	var line: Vector3 = (c.pos as Vector3) - right * float(c.lat)    # its lane's own line
	for k in n:
		# Nose to tail along the lane, a little to either side of it: on the deck
		# towards its middle (the kerb is nearer on the right), on a ramp only along it.
		var along := (float(k) - float(n - 1) * 0.5) * 1.8 + rng.randf_range(-0.4, 0.4)
		var side := rng.randf_range(-3.0, 0.8) if on_deck else rng.randf_range(-0.4, 0.4)
		var off := line + fwd * along + right * side - (c.pos as Vector3)
		if off.length() > reach:
			off = off.normalized() * reach      # towards where it was, which is on the road
		var at: Vector3 = (c.pos as Vector3) + off
		_drops += 1
		var e: Dictionary = (load[k] as Dictionary).duplicate()
		e["id"] = "skyway_cargo_%d" % _drops
		e["reach"] = float(cfg.get("cargo_reach_m", 2.4))
		e["loose"] = true
		e["still"] = true
		var node: Node3D = gear.drop_item(e, at) if gear != null and gear.has_method("drop_item") else null
		if node != null:
			node.basis = Basis.looking_at(fwd, up)
			node.position = at
		crates.append([node, float(cfg.get("cargo_keep_s", 120.0)), at, node != null])
	for f in (cfg.get("cargo_standing", {}) as Dictionary):
		WorldState.change_standing(str(f), int(cfg.cargo_standing[f]), "A hauler was robbed on the skyway." if f == "locals" else "")


## Crates lie on the deck for `cargo_keep_s`, then are gone (and so is one you took).
func _keep_crates(dt: float) -> void:
	for k in range(crates.size() - 1, -1, -1):
		var e: Array = crates[k]
		var node = e[0]
		e[1] = float(e[1]) - dt
		var taken: bool = bool(e[3]) and not is_instance_valid(node)
		if float(e[1]) > 0.0 and not taken:
			continue
		if bool(e[3]) and is_instance_valid(node):
			var gear = demo.get("gear") if demo != null else null
			if gear != null and "pickups" in gear:
				gear.pickups.erase(node)
			node.queue_free()
		crates.remove_at(k)


func _forget(id: int) -> void:
	nodes.erase(id)
	_basis.erase(id)


func _clear() -> void:
	_keep_crates(INF)
	for id in nodes.keys():
		if is_instance_valid(nodes[id]):
			nodes[id].queue_free()
	nodes.clear()
	_basis.clear()
