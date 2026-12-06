class_name RanchHomeSite
extends Node3D
## The ranch you can buy (issues #917-#920), standing in the world. Ranches makes
## one for the "ranch_home" location and builds its parts in its queue like any
## other ranch's; HomeRanch says what is where (the layout, the rules, whether
## you own it). This node builds it and keeps it up to date:
##   - the walls and the gate (barred while it is not yours), and every piece of
##     the layout: the home (RanchHouse: a walk-in house, the station's studio
##     inside), the garage, the pad, the refinery (QuantoniumRefinery, the cold
##     ruin until you buy it), houses, stalls, the camp and the decor. Wrecked
##     until bought: dirty plaster, empty stalls, a shut door, nobody inside.
##   - its colliders (one body, built with the look off too: render rule 9) and
##     its boxes in the ship's ground (HomeRanch.add_to_ground), so ships and
##     speeders hit what is there now,
##   - the people: a keeper behind each stall in the yard and each piece of
##     "people" (an armed rancher, a local who walks a small loop), once it is
##     yours; the keepers of the market row outside the gate always. All on the
##     ranch's own Townsfolk (their own alarm, Ranches.start_brains),
##   - T-52 at the gate (RanchDroid), the speeder stall outside (SpeederStall,
##     a cousin of Dorrin's),
##   - [E] at the bed (a shot of you getting into bed, then morning: BedShot, #918) and at the refinery's tank (empty
##     it into your inventory, #919); the house's door sliding open as you come.
## apply() rebuilds it after you buy it or close T-52's plan: the yard's own parts
## torn down and built again over a few physics ticks (render rule 8), the
## market row, the speeder stall and T-52 kept.
##
## Render rules: the look through the ranch's building kit (one MultiMesh a mesh
## and material), everything drawn to Ranches.DRAW_M; people sleep past
## Ranches.WAKE_DIST (Ranches does it for all of its people); no lights but the
## camp's fire and the refinery's lamp (no shadows, fading out).

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const KEEPER_BACK := 1.3
const SHOP_FRONT := 1.4
const DOOR_OPEN_M := 3.5               ## the house's door slides open as you come this close
const STEP_MS := 4.0                   ## a rebuild builds pieces until this much of a tick is used

var ranches: Ranches
var demo                               ## town_demo.gd
var ground: WorldGround
var r: Dictionary = {}                 ## the ranch's entry in Ranches.ranches (id, label, cfg, xf, origin, root)
var lay: Dictionary = {}               ## the layout it was built from
var lived := false                     ## built as yours (clean, open, people) or the wreck
var body: StaticBody3D                 ## the yard's colliders
var look_root: Node3D                  ## the yard's look (torn down by apply)
var refinery: QuantoniumRefinery
var droid: RanchDroid                  ## T-52 (kept across rebuilds)
var stall: SpeederStall                ## the speeder stall outside (kept)
var door: MeshInstance3D               ## the house's door while it is yours (look only)
var _door_shut := Transform3D()
var _door_k := 0.0
var _glow: Dictionary = {}             ## the refinery's own glow { mat, light, lights } (RanchYardLook.own_glow)
var _glow_base := 2.4
var _light_base := 2.2
var inside_posts: Array = []           ## the yard's people's posts (torn down by apply)
var _outside_built := false
var _queue: Array = []                 ## a rebuild's pieces still to build
var rebuilding := false
var builds := 0                        ## times the yard was built (tests, traces)
var bed_in_reach := false
var tank_in_reach := false
var slept := 0                         ## times you slept here (tests)
var emptied := 0                       ## units taken out of the tank (tests)
var last_toast := ""


func setup(p_ranches, entry: Dictionary) -> void:
	ranches = p_ranches
	demo = p_ranches.demo
	ground = p_ranches.ground
	r = entry
	name = "RanchHomeSite"


func _cfg() -> Dictionary:
	return r.get("cfg", {})


## The pieces Ranches builds, in order: the yard's own (parts_yard) and, the first
## time, what stands outside it.
func parts() -> Array:
	var out := parts_yard()
	if not _outside_built:
		_outside_built = true
		out.append(_build_droid)
		var o: Dictionary = _cfg().get("outside", {})
		for sid in o.get("stalls", {}):
			out.append(_outside_keeper.bind(str(sid)))
		out.append(_build_stall)
	out.append(_finish)
	return out


## The yard's pieces for the layout and ownership as they are now.
func parts_yard() -> Array:
	lay = HomeRanch.layout()
	lived = HomeRanch.owned()
	var out: Array = [_build_solids]
	if demo.use_look:
		out.append(_dress)
	out.append(_build_refinery)
	if lived:
		for p in lay.get("pieces", []):
			var k := str(p.get("kind", ""))
			var kc := HomeRanch.kind_cfg(k)
			if bool(kc.get("npc", false)):
				out.append(_add_person.bind(p))
			elif kc.has("keeper"):
				out.append(_add_keeper.bind(p))
	return out


## Rebuild after buying it or closing T-52's plan: the yard's parts torn down,
## the ship's ground updated now, the rest built over the next physics ticks.
func apply() -> void:
	_teardown()
	HomeRanch.add_to_ground(ground, r.xf)
	_queue = parts_yard()
	_queue.append(_finish)
	rebuilding = true
	if droid != null:
		droid.place_at(HomeRanch.t52_local(float(lay.get("size", 64))))
	set_physics_process(true)


## A headless test (and a no-frame build): the rebuild, all at once.
func apply_now() -> void:
	apply()
	while not _queue.is_empty():
		(_queue.pop_front() as Callable).call()
	rebuilding = false


func _teardown() -> void:
	for n in [body, look_root, refinery, door]:
		if n != null and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.queue_free()
	body = null
	look_root = null
	refinery = null
	door = null
	_glow = {}
	# The yard's people go; the market row's keepers outside stay.
	var gone: Array = []
	for g in ranches.people:
		if is_instance_valid(g) and str(g.get_meta("ranch", "")) == str(r.id) and inside_posts.has(str(g.post_id)):
			gone.append(g)
	for g in gone:
		ranches.people.erase(g)
		if demo != null and "locals" in demo:
			demo.locals.erase(g)
		g.queue_free()
	ranches.drop_posts(inside_posts)
	inside_posts.clear()
	var f = ranches.folks.get(str(r.id), null)
	if f != null and is_instance_valid(f):
		f.queue_free()
	ranches.folks.erase(str(r.id))


## Everything built: the ranch's own director again (if the town's brains are
## running), and its stalls open for trade.
func _finish() -> void:
	builds += 1
	rebuilding = false
	if demo.npc_brains and ranches.brains_on and not ranches.folks.has(str(r.id)):
		var mine: Array = ranches.people.filter(func(g): return is_instance_valid(g) and str(g.get_meta("ranch", "")) == str(r.id))
		if not mine.is_empty():
			ranches.folks[str(r.id)] = demo.make_townsfolk("Ranch_" + str(r.id), mine, str(r.label))
			brains_started(ranches.folks[str(r.id)])
	ranches.give_out()


## The ranch's Townsfolk is up: the locals get their loops.
func brains_started(folk) -> void:
	if folk == null or not ("brains" in folk):
		return
	for g in ranches.people:
		if is_instance_valid(g) and g.has_meta("ranch_loop") and folk.brains.has(g):
			folk.brains[g].patrol_points = g.get_meta("ranch_loop")


# ------------------------------------------------------------------ frame

func _physics_process(_dt: float) -> void:
	if rebuilding and not _queue.is_empty():
		var t0 := Time.get_ticks_usec()
		while not _queue.is_empty():
			(_queue.pop_front() as Callable).call()
			if (Time.get_ticks_usec() - t0) / 1000.0 > STEP_MS:
				break
		return
	var p: Node3D = demo._player if demo != null and "_player" in demo else null
	if p == null or not is_instance_valid(p) or r.is_empty():
		return
	var local: Vector3 = (r.xf as Transform3D).affine_inverse() * p.global_position
	if local.length() > 120.0:
		bed_in_reach = false
		tank_in_reach = false
		return
	_tick_door(local)
	_tick_glow()
	_tick_prompts(p, local)


func _tick_door(local: Vector3) -> void:
	if door == null or not is_instance_valid(door):
		return
	var homes := HomeRanch.pieces_of(lay, "home")
	if homes.is_empty():
		return
	var at := HomeRanch.home_door_local(homes[0])
	var want := 1.0 if Vector2(local.x - at.x, local.z - at.z).length() < DOOR_OPEN_M else 0.0
	var dt := get_physics_process_delta_time()
	_door_k = move_toward(_door_k, want, dt * 2.5)
	var w := OutpostRoom.door_width({ "room": HomeRanch.kind_cfg("home").get("room", {}) })
	door.transform = _door_shut * Transform3D(Basis.IDENTITY, Vector3(0, 0, -w * _door_k))


func _tick_glow() -> void:
	var m = _glow.get("mat", null)
	if m == null:
		return
	var f := HomeRanch.fill()
	var breath := 1.0 + 0.2 * sin(Time.get_ticks_msec() * 0.001 * TAU * 0.5)
	(m as StandardMaterial3D).emission_energy_multiplier = _glow_base * (0.12 + 0.88 * f) * breath
	for l in _glow.get("lights", []):
		if l != null and is_instance_valid(l):
			(l as OmniLight3D).light_energy = _light_base * (0.1 + 0.9 * f)


## [E] at the bed and the tank (while nothing else has the E key).
func _tick_prompts(p: Node3D, local: Vector3) -> void:
	bed_in_reach = false
	tank_in_reach = false
	var gear = demo.get("gear")
	if not lived or gear == null or p.get("piloting") == true or p.get("locked") == true:
		return
	if not gear.focus.is_empty():
		return
	var sl: Dictionary = _cfg().get("sleep", {})
	var bed := HomeRanch.bed_local(lay)
	if Vector2(local.x - bed.x, local.z - bed.z).length() <= float(sl.get("reach", 2.2)) and absf(local.y - bed.y) < 2.0:
		bed_in_reach = true
		gear.hud.set_prompt(_l("sleep_prompt"))
		if InputMap.has_action("interact") and Input.is_action_just_pressed("interact"):
			sleep()
		return
	for c: Vector3 in HomeRanch.tank_spots(lay):
		if Vector2(local.x - c.x, local.z - c.z).length() <= float(HomeRanch.refinery_cfg().get("reach", 7.5)):
			tank_in_reach = true
			var n := HomeRanch.tank()
			gear.hud.set_prompt(_l("tank_prompt") % [n, HomeRanch.cap()] if n > 0 else _l("tank_empty") % _mmss(HomeRanch.next_in()))
			if n > 0 and InputMap.has_action("interact") and Input.is_action_just_pressed("interact"):
				empty_tank()
			return


static func _mmss(s: float) -> String:
	var t := int(ceil(s))
	return "%d:%02d" % [t / 60, t % 60]


func _l(key: String) -> String:
	return str(RanchDroid.config().get("labels", {}).get(key, key))


func _toast(text: String) -> void:
	last_toast = text
	var gear = demo.get("gear") if demo != null else null
	if gear != null and gear.hud != null:
		gear.hud.toast(text, 4.0)


## [E] at the bed: a shot of you getting into bed, black, and it is morning
## (BedShot; a short fade where there is no camera or body to film: headless,
## the greybox). Not while anyone is fighting you, nor while a story chapter holds
## the time.
func sleep() -> bool:
	if not lived:
		return false
	if fighting():
		_toast(_l("sleep_fight"))
		return false
	if not DayClock.can_sleep():
		_toast(_l("sleep_story"))
		return false
	var morning := str(_cfg().get("sleep", {}).get("morning", "golden"))
	slept += 1
	var p = demo._player
	var rig = demo.get("_rig")
	var kit = demo.get("player_kit")
	if is_inside_tree() and DisplayServer.get_name() != "headless" and p != null and rig != null \
			and kit != null and kit.avatar != null:
		var shot := BedShot.start(demo, p, rig, kit.avatar, (r.xf as Transform3D) * HomeRanch.bed_xf_local(lay),
			RanchHouse.bed_aisle(), _morning.bind(morning))
		shot.done.connect(func(): _toast(_l("slept")))
		return true
	var fade_s := float(_cfg().get("sleep", {}).get("fade_s", 1.2))
	var gear = demo.get("gear")
	var fade = gear.hud.get("fade") if gear != null and gear.hud != null else null
	if fade != null and is_inside_tree() and DisplayServer.get_name() != "headless":
		if p != null:
			p.locked = true
		var tw := create_tween()
		tw.tween_property(fade, "color:a", 1.0, fade_s * 0.4)
		tw.tween_callback(_morning.bind(morning))
		tw.tween_interval(fade_s * 0.2)
		tw.tween_property(fade, "color:a", 0.0, fade_s * 0.4)
		tw.tween_callback(func():
			if p != null and is_instance_valid(p):
				p.locked = false
			_toast(_l("slept")))
	else:
		_morning(morning)
		_toast(_l("slept"))
	return true


## The day starts again at `morning` (in the black).
func _morning(morning: String) -> void:
	var pre := DayClock.sleep(morning)
	if pre != "" and demo.has_method("set_preset"):
		demo.set_preset(pre)


## Someone is after you: an alarm up (the town's, an outpost's, the locals', the
## ranch's own) that last saw you near the ranch, or does not know where you are.
func fighting() -> bool:
	var alarms: Array = []
	for key in ["garrison", "townsfolk", "locals_garrison"]:
		var g = demo.get(key) if demo != null else null
		if g != null and is_instance_valid(g) and g.get("alarm") != null:
			alarms.append(g.alarm)
	var outs = demo.get("outposts") if demo != null else null
	if outs != null and is_instance_valid(outs):
		for g in outs.garrisons.values() + outs.folks.values():
			if is_instance_valid(g) and g.get("alarm") != null:
				alarms.append(g.alarm)
	for f in ranches.folks.values():
		if is_instance_valid(f) and f.alarm != null:
			alarms.append(f.alarm)
	for a in alarms:
		if (a as TownAlarm).active() and ((a as TownAlarm).last_known == Vector3.INF \
				or HomeRanch.near(ground, (a as TownAlarm).last_known, 400.0)):
			return true
	return false


## [E] at the tank: everything in it into your inventory.
func empty_tank() -> int:
	var n := HomeRanch.empty_tank()
	if n > 0:
		emptied += n
		_toast(_l("tank_took") % [n, str(WorldState._item(HomeRanch.item()).get("label", HomeRanch.item()))])
	return n


# ------------------------------------------------------------------ colliders

## One body for the walls, the gate and every piece's boxes (HomeRanch.all_solids),
## in the ranch's frame, and the house's furniture while it is yours (whole
## pieces: HomeRanch.home_inside_solids). Built with the look off too.
func _build_solids() -> void:
	body = StaticBody3D.new()
	body.name = "RanchSolids"
	for b in HomeRanch.all_solids(lay, not lived):
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = b.size
		cs.shape = sh
		cs.position = (b.center as Vector3) + Vector3(0, (b.size as Vector3).y * 0.5, 0)
		body.add_child(cs)
	if lived:
		for b in HomeRanch.home_inside_solids(lay):
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = b.size
			cs.shape = sh
			cs.transform = Transform3D(b.basis, (b.center as Vector3) + Vector3(0, (b.size as Vector3).y * 0.5, 0))
			body.add_child(cs)
	for p in HomeRanch.pieces_of(lay, "camp"):         # the crates round the fire, to sit on
		var xf := HomeRanch.piece_xf(p)
		for i in 4:
			var a := TAU * (float(i) + 0.35) / 4.0
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(0.7, 0.45, 0.6)
			cs.shape = sh
			cs.transform = xf * Transform3D(Basis(Vector3.UP, a + 0.4), Vector3(cos(a), 0, sin(a)) * 2.6 + Vector3(0, 0.22, 0))
			body.add_child(cs)
	(r.root as Node3D).add_child(body)       # filled first: one body build (Jolt)


# ------------------------------------------------------------------ the look

func _mats() -> LookMaterials:
	var d = demo.get("decor")
	return d.mats if d != null and d.get("mats") != null else demo._flat_mats()


## The walls, every piece and the market row, through the ranch's building kit
## (RanchYardLook: the same pieces T-52's 3D miniature shows).
func _dress() -> void:
	look_root = Node3D.new()
	look_root.name = "RanchLook"
	(r.root as Node3D).add_child(look_root)
	var mats := _mats()
	var yl := RanchYardLook.new(mats, demo.look, _cfg().get("look", {}), lived)
	yl.walls(float(lay.get("size", 64)), HomeRanch.wall_style(lay))
	for p in lay.get("pieces", []):
		yl.piece(p)
		if lived and demo.use_look and str(HomeRanch.kind_cfg(str(p.get("kind", ""))).get("look", "")) == "home":
			var h: Array = yl.homes.back()
			door = yl.door(h[0], h[1], h[2], h[3])
			_door_shut = door.get_meta("shut")
	# The market row outside the gate: open whoever owns the ranch.
	var o: Dictionary = _cfg().get("outside", {})
	for b in o.get("buildings", []):
		var s := WorldGround._v3(b.get("size", [1, 1, 1]))
		var c := WorldGround._v3(b.get("position", [0, 0, 0]))
		var box := { "id": "ranch_%s" % b.id, "face": str(b.get("face", "+x")), "look": str(b.get("look", "")),
			"min": [c.x - s.x * 0.5, 0, c.z - s.z * 0.5], "max": [c.x + s.x * 0.5, s.y, c.z + s.z * 0.5] }
		if str(b.get("look", "")) == "stall":
			yl.stalls.append(box)
			var sc: Dictionary = o.get("stalls", {}).get(str(b.id), {})
			yl.add_trade(box.id, "droid_merchant" if bool(sc.get("droid", false)) else str(sc.get("vendor", "")))
		else:
			yl.kit._xf = Transform3D.IDENTITY
			yl.kit.build(box)
	# Render rule 1: every box, cylinder and ring merged into one mesh a material
	# (forty piece sizes would otherwise be forty MultiMeshes).
	yl.flush(look_root)
	if door != null:
		look_root.add_child(door)
	# The house's inside on its own node, drawn only within the control rooms'
	# room_m (render rule 6: no occlusion culling, so an inside seen from the yard
	# would cost its every material).
	var dd: Dictionary = CoreContent.read_json(DrawDistance.LOOK_PATH).get("draw_distance", {})
	for h in yl.homes:
		var inside := Node3D.new()
		inside.name = "HomeInside"
		look_root.add_child(inside)
		RanchHouse.dress_inside(yl.kit, mats, h[0], h[1], h[2], h[3], lived)
		yl.kit.flush_merged(inside, Transform3D.IDENTITY)
		for n in inside.find_children("*", "GeometryInstance3D", true, false):
			var gi := n as GeometryInstance3D
			gi.visibility_range_end = float(dd.get("room_m", 50.0))
			gi.visibility_range_end_margin = float(dd.get("room_m", 50.0)) * float(dd.get("fade_margin", 0.1))
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	ranches._draw_range(look_root)


# ------------------------------------------------------------------ the refinery

## The tank (QuantoniumRefinery in the ranch's style): its hit body always, its
## look with the look on. The cold ruin until you own it; then lit, never going
## up (invulnerable), its glow showing how full it is.
func _build_refinery() -> void:
	var ps := HomeRanch.pieces_of(lay, "refinery")
	if ps.is_empty():
		return
	refinery = RanchYardLook.refinery(ps[0], str(r.label), demo)
	(r.root as Node3D).add_child(refinery)
	var mats: LookMaterials = _mats() if demo.use_look else null
	RanchYardLook.build_refinery(refinery, mats, lived)
	if not lived:
		return
	_glow = RanchYardLook.own_glow(refinery)
	_glow_base = float(QuantoniumRefinery.look_cfg().get("glow_energy", 2.4))
	_light_base = float(QuantoniumRefinery.look_cfg().get("light", {}).get("energy", 2.2))
	if mats != null:
		ranches._draw_range(refinery)


# ------------------------------------------------------------------ people

func _post(id: String) -> String:
	return "%s/%s" % [r.id, id]


## A keeper behind a stall piece (and its trade: the port's vendor, or a droid
## merchant), facing the customer's side.
func _add_keeper(p: Dictionary) -> NpcBody:
	var kc := HomeRanch.kind_cfg(str(p.kind))
	var xf := HomeRanch.piece_xf(p)
	var s := HomeRanch.size_of(str(p.kind))
	var counter_x := 0.0 if str(kc.get("look", "")) == "stall" else s.x * 0.5 - 0.4
	var counter := xf * Vector3(counter_x, 0, 0)
	var f := xf.basis * Vector3(1, 0, 0)
	var post := _post(str(p.id))
	inside_posts.append(post)
	return _keeper(post, str(kc.get("keeper", "local_merchant")), counter, f, kc, str(kc.get("label", "")))


func _outside_keeper(sid: String) -> NpcBody:
	var o: Dictionary = _cfg().get("outside", {})
	var sc: Dictionary = o.get("stalls", {}).get(sid, {})
	for b in o.get("buildings", []):
		if str(b.get("id", "")) == sid:
			var c := WorldGround._v3(b.get("position", [0, 0, 0]))
			return _keeper(_post(sid), str(sc.get("keeper", "local_merchant")), c, Ranches._face_dir(str(b.get("face", "+z"))), sc,
				str(sc.get("label", "Droid merchant")))
	return null


func _keeper(post: String, soldier: String, counter: Vector3, f: Vector3, sc: Dictionary, label: String) -> NpcBody:
	var here := ranches.world_point(r, counter - f * KEEPER_BACK)
	var front := ranches.world_point(r, counter + f * SHOP_FRONT)
	var g: NpcBody = ranches._person(r, soldier, here, front, post)
	var at := ranches.world_point(r, counter)
	if bool(sc.get("droid", false)):
		var up := ground.up_at(here)
		var face := front - here
		face = (face - up * face.dot(up)).normalized()
		ranches.droid_sites.append({ "id": post, "label": label if label != "" else "Droid merchant", "pos": at,
			"face": face, "open": ranches.vendor_open.bind(post) })
	else:
		var v: Dictionary = CoreContent.shared().get_vendor(str(sc.get("vendor", "")))
		if not v.is_empty():
			v = v.duplicate(true)
			v["marker"] = post
			ranches.vendors.append({ "cfg": v, "pos": at })
	return g


## A person piece: an armed rancher at their spot, or a local with a small loop.
func _add_person(p: Dictionary) -> NpcBody:
	var kc := HomeRanch.kind_cfg(str(p.kind))
	var xf := HomeRanch.piece_xf(p)
	var post := _post(str(p.id))
	inside_posts.append(post)
	var here := ranches.world_point(r, xf.origin)
	var face := ranches.world_point(r, xf * Vector3(3, 0, 0))
	var g: NpcBody = ranches._person(r, str(kc.get("soldier", "ranch_local")), here, face, post)
	if g != null and str(kc.get("role", "")) == "wander":
		g.set_meta("ranch_loop", _loop(xf.origin))
	return g


## A small loop round `c` (the ranch's frame) that keeps off every piece and
## inside the walls: the points in the world.
func _loop(c: Vector3) -> Array:
	var inner := HomeRanch.inner_rect(float(lay.get("size", 64)))
	var feet: Array = []
	for p in lay.get("pieces", []):
		if not HomeRanch.is_npc(str(p.get("kind", ""))):
			feet.append(HomeRanch.foot_of(p).grow(0.6))
	var out: Array = []
	for i in 6:
		var a := TAU * float(i) / 6.0
		for rad: float in [5.0, 3.5, 2.0]:
			var q := c + Vector3(cos(a), 0, sin(a)) * rad
			var q2 := Vector2(q.x, q.z)
			if inner.has_point(q2) and not feet.any(func(f): return (f as Rect2).has_point(q2)):
				out.append(ranches.world_point(r, q))
				break
	return out


# ------------------------------------------------------------------ outside

func _build_droid() -> void:
	droid = RanchDroid.new()
	droid.setup(demo, self)
	add_child(droid)
	droid.place_at(HomeRanch.t52_local(float(lay.get("size", 64))))


## The speeder stall in the market row: a cousin of Dorrin's (SpeederStall).
func _build_stall() -> void:
	var sc: Dictionary = _cfg().get("outside", {}).get("speeder_stall", {})
	if sc.is_empty() or demo.get("gear") == null or SpeederUpgrades.shop(str(sc.get("shop", ""))).is_empty():
		return
	var at := WorldGround._v3(sc.get("at", [0, 0, 0]))
	var xf: Transform3D = r.xf
	var frame := Transform3D(xf.basis * Basis(Vector3.UP, deg_to_rad(float(sc.get("yaw_deg", 0.0)))), ranches.world_point(r, at))
	stall = SpeederStall.new()
	stall.setup(demo, ground, frame, str(sc.get("shop", "")), func(p: Vector3) -> Vector3:
		return HomeRanch.on_sand(ground, xf, xf.affine_inverse() * p))
	add_child(stall)


# ------------------------------------------------------------------ where

## Ranch-frame point `local` in the world, on the sand.
func world_point(local: Vector3) -> Vector3:
	return ranches.world_point(r, local)
