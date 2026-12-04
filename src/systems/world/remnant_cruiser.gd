class_name RemnantCruiser
extends Node3D
## Issue #193: the Remnant's star cruiser, in orbit over the home planet far to the
## east: past the curve from the port, plain to see from space. It is part of the
## home planet's map (a landmark of its world, like the wreck), not a planet of its
## own: the fight on the way up, the flight across and the landing in its bay are
## one sky, with nothing loaded or faded on the way. Its shapes are CruiserHull's
## (already solid to ships and to feet, through WorldGround and WorldScenery); this
## node adds, in the town scene:
##   - the look: the hull, decks and bridge merged into a few meshes on one shader
##     (cruiser_metal), glass, light strips, a beacon on every mast, the engines'
##     glow, the bay's energy shield (open to ships and to you, solid to the crew)
##     and the lights inside,
##   - the ships on the bay's pads: two interceptors (flyable: taking one sounds the
##     alarm), a frigate, and the empty pad Z sets you down on (ShipPilot.dock),
##   - the crew: troopers and sentries in the bay, the corridor and its rooms and the
##     ramp shaft, an honour guard on the bridge, and the general at the great window,
##     plus the Remnant droids, all built a body a frame once your ship comes within
##     wake_distance, on a navmesh baked from the cruiser's own decks, run by a
##     garrison of their own that shoots on sight,
##   - the general's death: the cruiser is taken (WorldState.on_cruiser_taken): the
##     locals' purse, the port's love, and the end of Oda's story. From then on
##     nobody is aboard; anyone left alive is gone the next time you come back
##     (issue #303: but the dark master, DarkMasterPost, waits in the bay),
##   - the label naming it in the sky while you fly; out through the bay's shield
##     on foot you float round the hull in low gravity, the jetpack refuelling as
##     you go (the data's "outside"), and drift too far and you are pulled back aboard.
## Everything else is data: content/core/cruiser/remnant_cruiser.json.
##
## Issue #327: there can be more than one. Each "cruiser" landmark names its config
## ("cruiser", default remnant_cruiser); the second one, belt_cruiser.json, holds
## station near the ringed giant's space station. Only the home one is the story's:
## its general's death ends Oda's story, its steps are the fleet chapter's and the
## dark master waits in its bay. Any other is taken on its own (its config's "flag",
## saved with the world), pays its own reward and touches nothing else; once taken
## the locals crew it as they do the home one (its "holders", RemnantCruiser.holder_of).

const SHADER := preload("res://src/systems/look/shaders/cruiser_metal.gdshader")
const TownDecor := preload("res://src/systems/world/town_decor.gd")
const FINISHES := { "hull": 0, "trim": 1, "deck": 2, "wall": 3, "grate": 4, "ramp": 5, "cargo": 6,
	"console": 7, "rail": 8, "bridge": 9, "pad": 10, "beacon": 11, "screen": 12, "turret": 13 }
const NAV_BOUNDS := AABB(Vector3(-52, -20, -152), Vector3(118, 100, 484))

var demo                               ## town_demo.gd
var ground: WorldGround
var cfg: Dictionary = {}
var cfg_id := CruiserHull.HOME_ID       ## which config (content/core/cruiser/<cfg_id>.json)
var id := "remnant_cruiser"
var frame := Transform3D.IDENTITY      ## the cruiser's own frame in the world
var inv := Transform3D.IDENTITY
var vessel_name := ""
var garrison: Garrison
var crew: Array = []                   ## NpcBody aboard (the general too)
var general: NpcBody
var units: Array = []                  ## the Remnant droids aboard (DroidUnit)
var ships: Array = []                  ## { pad, node, berth (or -1) }
var woke := false                      ## the crew has been (or is being) built
var nav_ready := false
var taken_here := false                ## the general died in this scene
var falls := 0                         ## times you were pulled back aboard (traces, tests)

var _queue: Array = []                 ## crew still to build (Callables), a body a frame
var _hull: Node3D                      ## the look, in the cruiser's frame
var _inside: Node3D                    ## its interior lights (off from far away)
var _layer: CanvasLayer
var _label: Label
var _was_aboard := false
var _shield: StaticBody3D             ## the bay's shield: the crew's wall, not yours
var _shield_skips: Node                ## the player it lets through
var _floating := false                 ## we set the player's space gravity (to clear it)
var _stairs_reached := false           ## the fleet chapter's "infiltrate" step was reported
var _last_aboard := Vector3.INF
var _mats: Dictionary = {}
static var _kept_mats: Dictionary = {}     ## issue #716: the glass and glows, shared by every cruiser
var _flames: Array = []                ## the engines' flame nodes (Node3D), to flicker
var holo: CruiserHolo                  ## the bridge's planet map, built the first time you are near it
var fight: BossFight                   ## issue #902: the bridge's boss fight, when its general is a boss
var _refused_said := false             ## issue #902: the "no boarding codes" toast, once an approach
var door_hp := 0.0                     ## the bay shield's strength while it is shut to you (dock "shield")
var _door_box: Dictionary = {}         ## its ground box while shut (ships bump off it)
var _door_quiet := 0.0                 ## seconds since it was last hit
var _bounce_said := false              ## the "it throws you back" toast, once an approach
var _shield_look: MeshInstance3D

static var _meshes: Dictionary = {}    ## finish -> ArrayMesh, built once a session


## `lm` is its landmark in the world ({} = the home cruiser's, as before issue #327).
func setup(town_demo, world_ground: WorldGround, lm: Dictionary = {}) -> void:
	demo = town_demo
	ground = world_ground
	cfg_id = CruiserHull.config_id(lm)
	cfg = CruiserHull.data_for(cfg_id)
	id = str(cfg.get("id", cfg_id))
	frame = CruiserHull.frame(ground, str(lm.get("id", id)))
	inv = frame.affine_inverse()
	name = "RemnantCruiser" if is_home() else "RemnantCruiser_" + id
	vessel_name = NameHooks.vessel(cfg, "vessel:" + id)


var build_later := false              ## issue #574: the town calls build(st) itself, over frames


func _ready() -> void:
	if not build_later:
		build(null)


## Issue #574: `st` (a StagedBuild, may be null) spreads the look over frames; the
## cruiser only ticks once it is whole.
func build(st: StagedBuild) -> void:
	set_process(false)
	set_physics_process(false)
	_hull = Node3D.new()
	_hull.name = "Hull"
	add_child(_hull)
	_hull.transform = frame
	if demo.use_look:
		await _build_look(st)
	_build_shield()
	_park_ships()
	await StagedBuild.slice_of(st)
	_bake_nav()
	_build_label()
	set_process(true)
	set_physics_process(true)


# ------------------------------------------------------------------ queries

func to_local_point(p: Vector3) -> Vector3:
	return inv * p


func to_world(local: Vector3) -> Vector3:
	return frame * local


## Somewhere in its walkable interior.
func aboard(p: Vector3) -> bool:
	return CruiserHull.aboard(inv * p)


## The home planet's cruiser, the story's (issue #327).
func is_home() -> bool:
	return cfg_id == CruiserHull.HOME_ID


## The WorldState flag set when its general dies.
func flag() -> String:
	return str(cfg.get("flag", "cruiser_taken"))


func taken() -> bool:
	return Story.cruiser_taken() if is_home() else WorldState.has_flag(flag())


## Issue #497: who holds the home cruiser, from flags alone (nothing new in the
## save): Territory.REMNANT before it falls and on the dark master's oath,
## Territory.LOCALS once it is taken and he has left it, "" while he is aboard.
static func home_holder() -> String:
	if not Story.cruiser_taken():
		return Territory.REMNANT
	if DarkPact.on_cruiser():
		return ""
	return Territory.REMNANT if DarkPact.joined() else Territory.LOCALS


## Who holds the cruiser config `cfg_id` names, from flags alone: the home one by
## home_holder; any other (the belt cruiser) the Remnant's until its general dies
## (its config's flag), then the locals', as the home one once the dark master has
## left it, or his Remnant's on his oath (he never waits aboard any but the home one).
static func holder_of(cfg_id: String) -> String:
	if cfg_id == "" or cfg_id == CruiserHull.HOME_ID:
		return home_holder()
	if not WorldState.has_flag(str(CruiserHull.data_for(cfg_id).get("flag", ""))):
		return Territory.REMNANT
	return Territory.REMNANT if DarkPact.joined() else Territory.LOCALS


## Who crews this cruiser now: "remnant" (its own crew, before it falls), "locals"
## or "oath" (its "holders" block, once taken), "" (nobody: the dark master is
## aboard, or a cruiser with no holders).
func holder() -> String:
	if not taken():
		return "remnant"
	if (cfg.get("holders", {}) as Dictionary).is_empty():
		return ""
	match holder_of(cfg_id):
		Territory.LOCALS:
			return "locals"
		Territory.REMNANT:
			return "oath"
	return ""


## The holders block for `h` ("locals", "oath"), or {}.
func holder_cfg(h: String) -> Dictionary:
	return cfg.get("holders", {}).get(h, {})


## Issue #497: the faction that lends you a bay ship (no alarm, no chase), or "":
## you steal it. The locals lend to a friend of theirs; the oath's crew to you.
func lender() -> String:
	var h := holder()
	var hc := holder_cfg(h)
	if h == "locals" and int(WorldState.standing.get("locals", 0)) >= int(hc.get("friend_standing", 15)):
		return "locals"
	if h == "oath":
		return "imperial_remnant"
	return ""


## What borrowing a bay ship costs in the lender's standing.
func borrow_cost() -> int:
	return int(holder_cfg(holder()).get("borrow_standing", -2))


## Whether a climb out to space here meets its escort: the home one's while Oda has
## you on it; any other's while it is not taken and you are flying for it (nose
## within the approach's cone, or already within Z's docking reach of it). Leaving
## the station for another planet the other way meets nobody.
func wants_escort(at: Vector3, forward: Vector3) -> bool:
	if escort_id() == "":
		return false
	if is_home():
		return Story.cruiser_mission()
	if taken():
		return false
	if distance(at) <= float(dock_cfg().get("radius", 3200.0)):
		return true
	var ap: Dictionary = cfg.get("approach", {})
	return forward.dot((frame.origin - at).normalized()) >= cos(deg_to_rad(float(ap.get("cone_deg", 40.0))))


func label() -> String:
	var l := str(cfg.get("label", "cruiser"))
	return "%s %s" % [l, vessel_name] if vessel_name != "" else l


## How far `p` is from the cruiser's middle (metres).
func distance(p: Vector3) -> float:
	return p.distance_to(frame.origin)


## Close enough for Z to dock you, and let aboard.
func can_dock(p: Vector3) -> bool:
	return in_dock_reach(p) and let_aboard()


func in_dock_reach(p: Vector3) -> bool:
	return distance(p) <= float(cfg.get("dock", {}).get("radius", 3200.0)) and not aboard(p)


## Issue #902: a cruiser whose dock "requires" a flag (the red cruiser's boarding
## codes) opens its bay to you only with it, or once you shot its bay shield down;
## once taken, to everyone.
func let_aboard() -> bool:
	var need := str(dock_cfg().get("requires", ""))
	return need == "" or WorldState.has_flag(need) or taken() or WorldState.has_flag(door_flag())


## The flag shooting the bay shield down sets (saved with the world: it stays down).
func door_flag() -> String:
	return id + "_bay_broken"


## The bay shield's numbers (dock "shield"): {} for a cruiser whose shield never shuts.
func door_cfg() -> Dictionary:
	return dock_cfg().get("shield", {})


## The bay shield is shut to you: a wall your ship bumps off and your guns can
## bring down (a dock that "requires" codes you do not have, and a "shield" block).
func door_shut() -> bool:
	return not door_cfg().is_empty() and not let_aboard()


func door_id() -> String:
	return id + "/bay_shield"


## A hit on the shut bay shield (BayShieldBody: your ship's bolts and missiles,
## your blaster from outside; never the crew's own). Down to nothing, it blows.
func door_hit(amount: float, shooter: Node = null) -> void:
	if not door_shut() or amount <= 0.0:
		return
	if shooter != null and is_instance_valid(shooter) and str(shooter.get("faction")) in ["imperial_remnant", "remnant"]:
		return                         # the crew's own bolts (troopers and droids are "imperial_remnant")
	door_hp -= amount
	_door_quiet = 0.0
	if door_hp <= 0.0:
		_break_door()


func door_frac() -> float:
	return clampf(door_hp / maxf(1.0, float(door_cfg().get("hp", 2400.0))), 0.0, 1.0)


## The first time you are on foot on this planet without the boarding codes (out
## of your ship, off the cruiser): a "New Lead" banner and a toast naming who deals
## in them (dock "lead_flag", lines "lead_banner" and "lead"), once a world. The
## objective points at them from then (Objective.other_cruiser, dock "codes_at").
func _lead(p: Node3D) -> void:
	var flag := str(dock_cfg().get("lead_flag", ""))
	if flag == "" or WorldState.has_flag(flag) or let_aboard() or WorldState.opening_due():
		return
	if p.get("piloting") == true or p.get("is_downed") == true or aboard(p.global_position):
		return
	WorldState.set_flag(flag)
	QuestNews.push("new_lead", line("lead_banner"))
	_toast(line("lead"), 9.0)


## Your ship (or you) in the bay's mouth, where the shut shield's wall would stand.
func _in_doorway() -> bool:
	var pts: Array = []
	var pl = demo.get("pilot") if demo != null else null
	if pl != null and pl.atmo != null:
		pts.append(pl.atmo.position())
	var p = demo.get("_player") if demo != null else null
	if p != null and is_instance_valid(p):
		pts.append(p.global_position)
	var z := CruiserHull.BAY_Z
	var x := CruiserHull.BAY_X.y + 0.5
	var reach := float(door_cfg().get("depth", 6.0)) * 0.5 + 12.0
	for at in pts:
		var l := inv * (at as Vector3)
		if absf(l.x - x) < reach and l.z > z.x - 12.0 and l.z < z.y + 12.0 and absf(l.y) < 26.0:
			return true
	return false


func _break_door() -> void:
	door_hp = 0.0
	WorldState.set_flag(door_flag())
	_sync_door()
	_toast(line("bay_broken"), 5.0)
	if demo.use_look:
		var z := CruiserHull.BAY_Z
		for k in 3:
			ExplosionFx.big(demo, frame * Vector3(CruiserHull.BAY_X.y + 0.5, -6.0 + k * 6.0, lerpf(z.x, z.y, 0.2 + k * 0.3)), 2.0, true)


## While shut: a ground box across the bay's mouth (soft: ships bump off it),
## bolts stop on the shield, and it heals after a quiet spell. Open: as before.
func _sync_door(dt: float = 0.0) -> void:
	if _shield == null:
		return
	var shut := door_shut()
	if shut and _door_box.is_empty() and _in_doorway():
		shut = false                     # not over your ship's head: it waits till the mouth is clear
	if shut and _door_box.is_empty():
		var z := CruiserHull.BAY_Z
		var depth := float(door_cfg().get("depth", 6.0))
		var x := CruiserHull.BAY_X.y + 0.5
		ground.add_box(door_id(), "wall", Vector3(x - depth * 0.5, -14.0, z.x), Vector3(x + depth * 0.5, 14.0, z.y), "", false, frame)
		_door_box = ground.boxes.back()
		ground.soft_hits[door_id()] = true
		_shield.remove_meta("bolts_pass")
		door_hp = float(door_cfg().get("hp", 2400.0))
	elif not shut and not _door_box.is_empty():
		ground.boxes.erase(_door_box)
		ground.invalidate_index()
		ground.soft_hits.erase(door_id())
		_door_box = {}
		_shield.set_meta("bolts_pass", true)
	if shut and dt > 0.0:
		_door_quiet += dt
		if _door_quiet > float(door_cfg().get("regen_after_s", 15.0)):
			door_hp = minf(float(door_cfg().get("hp", 2400.0)), door_hp + float(door_cfg().get("regen_per_s", 150.0)) * dt)
	if _shield_look != null:
		_shield_look.visible = not WorldState.has_flag(door_flag())


## The world points the docking autopilot flies through from `p` (CruiserHull.dock_path).
func dock_path(p: Vector3) -> Array:
	return CruiserHull.dock_path(inv * p).map(func(l): return frame * (l as Vector3))


## The dock pad's heading (a yaw about world up: the cruiser is level with the port).
func dock_yaw() -> float:
	var pd := CruiserHull.dock_pad()
	return (frame.basis * Basis(Vector3.UP, float(pd.get("yaw", 0.0)))).get_euler().y


func dock_cfg() -> Dictionary:
	return cfg.get("dock", {})


func line(key: String) -> String:
	return str(cfg.get("lines", {}).get(key, ""))


func escort_id() -> String:
	return str(cfg.get("escort", ""))


## Where the objective arrow points: the bay from outside, the general once aboard;
## or `part` by name: "bay" (the dock pad), "stairs" (the foot of the ramp stack),
## "general" (him alive, else his place on the bridge), "bank" (the nearest shield
## bank still to cut in a boss fight, else the general), or a place on the F11 map's
## side view ("armoury", "crew", "bridge": CruiserHull.map_places).
func objective_point(from: Vector3, part: String = "") -> Vector3:
	var alive := general != null and is_instance_valid(general) and not general.dead
	match part:
		"bay":
			return frame * (CruiserHull.dock_pad().get("at", Vector3.ZERO) as Vector3)
		"stairs":
			return frame * CruiserHull.stairs_foot()
		"general":
			return general.global_position if alive else frame * WorldGround._v3(cfg.get("general", {}).get("at", [0, 58, 219]))
		"bank":
			# Issue #902: the warlord's shield is up: the nearest of its banks still to cut.
			var b: Vector3 = fight.bank_point(from) if fight != null else Vector3.INF
			if b.is_finite():
				return b
			return general.global_position if alive else frame * WorldGround._v3(cfg.get("general", {}).get("at", [0, 58, 219]))
		"armoury", "crew", "bridge":
			return frame * CruiserHull.map_place(part)
	if alive and aboard(from):
		return general.global_position
	if aboard(from):
		return frame * WorldGround._v3(cfg.get("general", {}).get("at", [0, 58, 219]))
	return frame * (CruiserHull.dock_pad().get("at", Vector3.ZERO) as Vector3)


# ------------------------------------------------------------------ frame

func _physics_process(_dt: float) -> void:
	_sync_door(_dt)
	var p: Node3D = demo._player if demo != null else null
	if p == null or not is_instance_valid(p):
		return
	var at: Vector3 = p.global_position
	if _inside != null:
		_inside.visible = distance(at) < 3000.0
	# LAN: a guest in the host's town builds no crew of its own (NetWorld would free
	# bodies the host does not have, under this garrison's feet): the host's crew,
	# woken for whoever comes near, are shown here as copies like the town's people.
	if not bool(demo.get("lan_shared")):
		_tick_crew(_players(at))
	_fall_guard(p)
	_float(p)
	_steps(p)
	_lead(p)
	if demo.look != null:
		demo.look.set_shadow_cap(float(cfg.get("aboard_shadow_distance", 0.0)) if aboard(at) else 0.0)


## Where the players here are: you, and on the LAN host every guest in this town
## (on foot or in their ship), so a guest flying up alone finds the crew awake.
func _players(at: Vector3) -> Array:
	var out: Array = [at]
	for o in NetSession.others():
		out.append(o.pos)
	return out


func _nearest(to: Vector3, spots: Array) -> float:
	var best := INF
	for s in spots:
		best = minf(best, (s as Vector3).distance_to(to))
	return best


## The crew wake, sleep and (once it is taken) leave by the nearest player.
func _tick_crew(spots: Array) -> void:
	var wake := float(cfg.get("wake_distance", 2600.0))
	var near := spots.any(func(s): return distance(s) <= wake)
	if near and not woke and holder() != "":
		_wake()
	if not _queue.is_empty():
		(_queue.pop_front() as Callable).call()
	if taken() and not near and woke:
		# The survivors took the pods while you were away (issue #497: and whoever
		# holds it now is aboard the next time you come).
		_abandon()
		woke = false
	var sleep := float(cfg.get("sleep_distance", 460.0))
	var now := Time.get_ticks_usec()
	for g in crew:
		if not is_instance_valid(g):
			continue
		# Awake while dying or just hit (a shot from your ship far off), so they fall
		# or answer it; asleep they are still solid to bolts (_enlist).
		var awake: bool = g.dead or _nearest(g.global_position, spots) <= sleep or now - g.damage_usec < 5000000
		g.process_mode = Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED
	crew = crew.filter(func(g): return is_instance_valid(g))


func _exit_tree() -> void:
	if demo != null and demo.look != null:
		demo.look.set_shadow_cap(0.0)
	var p: Node = demo._player if demo != null else null
	if _floating and p != null and is_instance_valid(p):
		p.set("space_gravity", -1.0)
		p.set("space_recharge", -1.0)
	_floating = false


## The fleet chapter's steps (Story "steps"): on foot aboard is "landed", once; in
## the ramp shaft is "infiltrated", once a session (the story ignores repeats).
func _steps(p: Node3D) -> void:
	if p.get("piloting") == true or _stairs_reached:
		return
	var local := inv * p.global_position
	if CruiserHull.aboard(local) and CruiserHull.at_stairs(local):
		_stairs_reached = true
		if is_home():
			Story.event("cruiser_infiltrated")


## Drifted off from the cruiser (out of its gravity, round the hull and a margin):
## back aboard by the dock pad. Out on the hull or floating near it is fine.
func _fall_guard(p: Node3D) -> void:
	if p.get("piloting") == true:
		_was_aboard = false
		return
	var here := aboard(p.global_position)
	if here:
		if not _was_aboard:
			if is_home():
				Story.event("cruiser_landed")      # on foot aboard: the fleet chapter's first step
			else:
				WorldState.set_flag(id + "_boarded")   # its pointer moves on to the general (Objective)
		_was_aboard = true
		_last_aboard = p.global_position
		return
	if not _was_aboard:
		return
	if distance(p.global_position) > 1000.0:
		_was_aboard = false            # moved away (woken in the pit, towed home), not fallen
		return
	if CruiserHull.GRAVITY_BOX.has_point(inv * p.global_position):
		return
	var pd := CruiserHull.dock_pad()
	var back := frame * ((pd.get("at", Vector3.ZERO) as Vector3) + Vector3(-16, 0.1, 0))
	p.global_position = back
	if p.has_method("align_to_ground"):
		p.call("align_to_ground", true)
	if p is CharacterBody3D:
		(p as CharacterBody3D).velocity = Vector3.ZERO
	falls += 1
	_toast(line("fell"), 3.0)


## Out through the bay's shield on foot (not aboard, still in the cruiser's
## gravity): the data's "outside" gravity, light enough to jetpack round the hull,
## and the jetpack refuels in the air. Back aboard, as before. The shield lets
## this player through (the crew it still holds in).
func _float(p: Node3D) -> void:
	if _shield != null and p is PhysicsBody3D and _shield_skips != p:
		(p as PhysicsBody3D).add_collision_exception_with(_shield)
		_shield_skips = p
	if not ("space_gravity" in p):
		return
	var out: Dictionary = cfg.get("outside", {})
	var local := inv * p.global_position
	var floating: bool = not out.is_empty() and p.get("piloting") != true and not CruiserHull.aboard(local) \
		and CruiserHull.GRAVITY_BOX.has_point(local)
	if floating:
		p.set("space_gravity", float(out.get("gravity", 4.0)))
		p.set("space_recharge", float(out.get("jet_recharge", 0.9)))
	elif _floating:
		p.set("space_gravity", -1.0)
		p.set("space_recharge", -1.0)
	_floating = floating


# ------------------------------------------------------------------ the crew

## Your ship is close: the crew comes aboard, a body a frame (the bay first).
func _wake() -> void:
	woke = true
	if not demo.has_method("make_soldier"):
		return
	for c in crew_plan():
		_queue.append(_add_crew.bind(c, int(c.post)))
	if holder() != "remnant":
		return                         # issue #497: its new holders bring no general, no droids
	if not cfg.get("general", {}).is_empty():
		_queue.append(_add_general)
	_queue.append(_add_droids)


## Who stands where when it wakes: [{ post (its index in "crew"), soldier, at,
## face, route?, name_key? }]. Its own crew before it falls; once taken, its
## holders on their posts only (issue #497: the bay and the bridge); nobody while
## the dark master is aboard.
func crew_plan() -> Array:
	var all: Array = cfg.get("crew", [])
	var out: Array = []
	var h := holder()
	if h == "remnant":
		for i in all.size():
			var c: Dictionary = (all[i] as Dictionary).duplicate(true)
			c["post"] = i
			out.append(c)
		return out
	var posts: Dictionary = holder_cfg(h).get("posts", {})
	for k in posts:
		var idx := int(k)
		if idx < 0 or idx >= all.size():
			continue
		var c: Dictionary = (all[idx] as Dictionary).duplicate(true)
		c["post"] = idx
		c["soldier"] = str(posts[k])
		c["name_key"] = "npc:%s/%s_%d" % [id, h, idx]     # their own names, not the troopers' they replace
		out.append(c)
	return out


## Whether its crew shoot you on sight: the Remnant's own crew (issue #193), not
## on the oath (#303); the locals aboard go by your standing with them (#497).
func crew_always_hostile() -> bool:
	return holder() == "remnant" and not DarkPact.joined()


func _add_crew(c: Dictionary, i: int) -> NpcBody:
	var here := frame * WorldGround._v3(c.get("at", [0, 0, 0]))
	var face := frame.basis * WorldGround._v3(c.get("face", [0, 0, -1]))
	var g: NpcBody = demo.make_soldier(str(c.get("soldier", "cruiser_trooper")), here + Vector3(0, 0.05, 0),
		atan2(face.x, face.z), "%s/crew_%d" % [id, i], str(c.get("name_key", "npc:%s/crew_%d" % [id, i])), self)
	if g == null:
		return null
	_enlist(g)
	var route: Array = c.get("route", [])
	if route.size() >= 2 and garrison != null and garrison.brains.has(g):
		garrison.brains[g].patrol_points = route.map(func(r): return frame * WorldGround._v3(r))
	return g


func _add_general() -> void:
	var c: Dictionary = cfg.get("general", {})
	var here := frame * WorldGround._v3(c.get("at", [0, 58, 219]))
	var face := frame.basis * WorldGround._v3(c.get("face", [0, 0, -1]))
	general = demo.make_soldier(str(c.get("soldier", "cruiser_general")), here + Vector3(0, 0.05, 0),
		atan2(face.x, face.z), "%s/general" % id, "npc:%s/general" % id, self)
	if general == null:
		return
	_enlist(general)
	general.died.connect(_on_general_died)
	if BossFight.wants(general):
		fight = BossFight.new()            # issue #902: the warlord's phases, the bridge changing round you
		add_child(fight)
		fight.setup(self, general)


## A body joins the cruiser's garrison (made by the first one aboard).
func _enlist(g: NpcBody) -> void:
	g.set_meta("cruiser", id)
	# Asleep (far from you) a body's process is off, which by default takes it out
	# of physics too: bolts would pass through a trooper you can see.
	g.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	g.nav = demo.nav
	crew.append(g)
	if garrison == null:
		if not demo.npc_brains:
			return
		# Fights your ship as an outpost's does (vehicles_anywhere): a ship flown into
		# the bay is shot at, not only you once you climb out of it.
		garrison = demo._make_garrison("Garrison_" + id, [g], false,
			frame * Vector3(0, CruiserHull.DECK_Y, (CruiserHull.BAY_Z.x + CruiserHull.BAY_Z.y) * 0.5), true)
		# Issue #303: his crew is yours on the oath. Issue #497: the locals aboard go by
		# your standing with them (the garrison takes their faction from its first body).
		garrison.always_hostile = crew_always_hostile()
		garrison.place = label()               # which alarm: "Remnant star cruiser <name>"
		var outposts = demo.outposts
		if outposts != null:
			outposts.garrisons[id] = garrison      # a ship taken from its bay sounds its alarm
	else:
		garrison.add_member(g)


## The Remnant droids aboard (DroidController), on routes in the cruiser's frame.
func _add_droids() -> void:
	var dc = demo.droids
	if dc == null:
		return
	for d in cfg.get("droids", []):
		var spec: Dictionary = (d as Dictionary).duplicate(true)
		spec["patrol"] = (spec.get("route", []) as Array).map(func(r): return frame * WorldGround._v3(r))
		spec.erase("route")
		spec["site"] = id
		spec["hostile"] = true
		spec["respawn"] = false
		if garrison != null:
			spec["garrison"] = garrison
		var u = dc.spawn_site_unit(spec)
		if u != null:
			units.append(u)


## The general is dead: the cruiser is taken.
func _on_general_died() -> void:
	if taken():
		return
	taken_here = true
	var who := general.display_name if general != null and general.display_name != "" else "The general"
	var pay := WorldState.on_cruiser_taken(who, cfg.get("reward", {}), line("event_taken"), flag())
	_toast(line("general_dead") % who, 6.0)
	if pay > 0:
		_toast(line("taken") % pay, 6.0)
	if fight != null and is_instance_valid(fight):
		var purse := fight.finish()        # issue #902: the boss's own purse on top
		if purse > 0:
			WorldState.credits += purse
			_toast(line("purse") % purse, 6.0)
	# The fight in its sky ends with him: landing in the bay only took you out of it.
	if demo.pilot != null and demo.pilot.fight != null:
		demo.pilot.end_fight("general")
		_toast(line("escort_gone"), 6.0)
	Sound.end_battle()                 # the climb's music ends at the top; the dark master starts it again


## Taken, and you are away: whoever was left aboard is gone.
func _abandon() -> void:
	for g in crew:
		if not is_instance_valid(g):
			continue
		if garrison != null:
			garrison.remove_member(g)
		demo.npcs.erase(g)
		demo.locals.erase(g)
		g.queue_free()
	crew.clear()
	general = null
	if fight != null and is_instance_valid(fight):
		fight.finish()
		fight.queue_free()
	fight = null
	for u in units:
		if is_instance_valid(u) and demo.droids != null:
			demo.droids.remove_site_unit(u)
	units.clear()
	_queue.clear()
	# Issue #497: the next crew may be someone else's, on a garrison of their own.
	if garrison != null and is_instance_valid(garrison):
		if demo.outposts != null and demo.outposts.garrisons.get(id) == garrison:
			demo.outposts.garrisons.erase(id)
		garrison.queue_free()
	garrison = null


# ------------------------------------------------------------------ the navmesh

func _bake_nav() -> void:
	if demo.nav == null:
		return
	var boxes := CruiserHull.parts().filter(func(p): return bool(p.get("nav", false)))
	demo.nav.add_faces_region(TownNav.oriented_box_faces(boxes), frame, NAV_BOUNDS,
		func(_r): nav_ready = true)


# ------------------------------------------------------------------ ships on the pads

func _park_ships() -> void:
	var cc = demo._content()
	var root := Node3D.new()
	root.name = "ParkedShips"
	add_child(root)
	for pd in CruiserHull.pads():
		var ship_id := str(pd.ship)
		if ship_id == "":
			continue
		var look_id := str(cc.get_ship(ship_id).get("look", ""))
		var ship: Node3D
		if demo.use_look and look_id != "":
			ship = (demo.pilot.kit if demo.pilot != null and demo.pilot.kit != null else ShipKit.new(demo._flat_mats())).build(look_id)
		else:
			ship = Node3D.new()
		var s := float(pd.scale)
		var a := footprint(cc.get_ship(ship_id), ship)
		root.add_child(ship)
		var b := (frame.basis * Basis(Vector3.UP, float(pd.yaw))).scaled(Vector3.ONE * s)
		var lift := Vector3(-a.get_center().x, -a.position.y + 0.1, -a.get_center().z)
		ship.global_transform = Transform3D(b, frame * (pd.at as Vector3) + b * lift)
		ship.name = "Ship_" + str(pd.id)
		ship.set_meta("ship_id", ship_id)
		var entry := { "pad": pd.id, "node": ship, "berth": -1 }
		if bool(pd.flyable) and demo.pilot != null:
			entry.berth = demo.pilot.add_outpost_berth(ship, ship_id, id)
			demo.pilot.berths[entry.berth]["where"] = label()
		else:
			_solid_ship(root, ship, a, s, str(pd.id))
		ships.append(entry)


## A ship that only stands there (the frigate): solid to feet and to ships. The
## body is not under the (scaled) model: a box its size, in its place.
## Issue #543: a parked ship's bounds at scale 1, the same with the look layer on
## or off: the ship's data ("footprint": { position, size }), else the model's
## (look on), else a fighter-sized box.
static func footprint(ship_cfg: Dictionary, model: Node3D = null) -> AABB:
	var fp: Dictionary = ship_cfg.get("footprint", {})
	if fp.has("position") and fp.has("size"):
		return AABB(WorldGround._v3(fp.position), WorldGround._v3(fp.size))
	if model != null and model.get_child_count() > 0:
		return TownDecor.visual_aabb(model)
	return AABB(Vector3(-4, -1, -4), Vector3(8, 3, 8))


func _solid_ship(root: Node3D, ship: Node3D, a: AABB, s: float, pad_id: String) -> void:
	var xf := ship.global_transform * Transform3D(Basis.IDENTITY, a.get_center())
	xf = Transform3D(xf.basis.orthonormalized(), xf.origin)
	var half := a.size * s * 0.5
	var body := StaticBody3D.new()
	body.name = "Hull_" + pad_id
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = half * 2.0
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)
	body.global_transform = xf
	ground.add_box("%s/ship_%s" % [id, pad_id], "solid", -half, half, "", false, xf)


# ------------------------------------------------------------------ the bay's shield

## Across the bay's mouth: a ship flies straight through, and so do bolts both
## ways (your ship's guns into the bay, theirs out), and so do you on foot (_float
## lets the player through: out to jetpack round the hull). The crew it holds in.
## Issue #902 follow-up: while it is shut to you (door_shut: no boarding codes)
## your ship bumps off it and your bolts stop on it and wear it down (_sync_door).
func _build_shield() -> void:
	var z := CruiserHull.BAY_Z
	var size := Vector3(0.4, 28.0, z.y - z.x)
	var at := Vector3(CruiserHull.BAY_X.y + 0.5, 0.0, (z.x + z.y) * 0.5)
	var body := BayShieldBody.new()
	body.cruiser = self
	body.name = "BayShield"
	body.set_meta("bolts_pass", true)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size + Vector3(1.6, 0, 0)
	cs.shape = shape
	body.add_child(cs)
	_hull.add_child(body)
	body.position = at
	_shield = body
	if not demo.use_look:
		return
	var mi := MeshInstance3D.new()
	mi.name = "ShieldLook"
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = LookMaterials.energy_shield(size, Vector3(0, 3, 6))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hull.add_child(mi)
	mi.position = at
	_shield_look = mi


## The bay shield's body: bolts call these (bolt.gd) when it is not "bolts_pass".
class BayShieldBody extends StaticBody3D:
	var cruiser

	func apply_damage_from(amount: float, shooter: Node) -> void:
		if cruiser != null:
			cruiser.door_hit(amount, shooter)

	func apply_damage(amount: float) -> void:
		if cruiser != null:
			cruiser.door_hit(amount, null)


# ------------------------------------------------------------------ the look

func _build_look(st: StagedBuild = null) -> void:
	var noise: Texture2D = demo._flat_mats().noise
	for f in FINISHES:
		if f == "pad":
			continue
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("finish", FINISHES[f])
		m.set_shader_parameter("noise_tex", noise)
		_mats[f] = m
	# Issue #716: kept for the session (made new, their shaders died with each scene).
	if _kept_mats.is_empty():
		_kept_mats = { "glass": _glass(), "glow": _emissive(Color("#e8f6ff"), 3.0), "reactor": _emissive(Color("#9fdcff"), 6.0) }
	_mats.merge(_kept_mats, true)
	var groups := {}
	for p in CruiserHull.parts():
		var f := str(p.finish)
		if f == "hidden":
			continue                       # solid only (the bells' boxes): drawn round
		if f == "pad":
			_pad(p, noise)
			continue
		if not groups.has(f):
			groups[f] = []
		groups[f].append(p)
	for f in groups:
		var mi := MeshInstance3D.new()
		mi.name = "Cruiser_" + str(f)
		mi.mesh = _merged(str(f), groups[f])
		mi.material_override = _mats.get(f, _mats["hull"])
		if f in ["glass", "glow", "screen", "reactor", "beacon"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 50.0
		_hull.add_child(mi)
		await StagedBuild.slice_of(st)
	_engines()
	await StagedBuild.slice_of(st)
	_globes()
	await StagedBuild.slice_of(st)
	_turrets()
	await StagedBuild.slice_of(st)
	_lights()


## Every part of a finish as one mesh in the cruiser's frame (made once a session).
static func _merged(finish: String, list: Array) -> ArrayMesh:
	if _meshes.has(finish):
		return _meshes[finish]
	var batch := PrimBatch.new()          # issue #693: nothing read back from the GPU
	for p in list:
		batch.add_box(p.size, p.xf)
	var mesh := batch.commit()
	_meshes[finish] = mesh
	return mesh


func _pad(p: Dictionary, noise: Texture2D) -> void:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("finish", FINISHES.pad)
	m.set_shader_parameter("noise_tex", noise)
	m.set_shader_parameter("plate_half", (p.size as Vector3) * 0.5)
	var mi := MeshInstance3D.new()
	mi.name = "Cruiser_" + str(p.id)
	var bm := BoxMesh.new()
	bm.size = p.size
	mi.mesh = bm
	mi.material_override = m
	mi.transform = p.xf
	_hull.add_child(mi)


static func _glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.45, 0.62, 0.75, 0.16)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.9
	m.roughness = 0.04
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _emissive(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## The engines on the stern (CruiserHull.engines; their housings are hull parts).
## Each bell flares from a throat deep in its housing out to its mouth: plated
## outside with a rim and stiffening rings, a liner inside glowing blue toward a
## white-hot throat, and its flame out of the mouth.
func _engines() -> void:
	var trim: Material = _mats["trim"]
	var liner := _emissive(Color("#1a4f9c"), 1.6)
	liner.cull_mode = BaseMaterial3D.CULL_DISABLED
	var throat := _emissive(Color("#eefaff"), 9.0)
	var ring_glow := _emissive(Color("#4aa8ff"), 2.4)
	var aft := Basis(Vector3.RIGHT, PI * 0.5)         # a cylinder's +y turned aft (+z)
	for e in CruiserHull.engines():
		var c: Vector3 = e.at                        # the mouth
		var r := float(e.radius)
		var aux := bool(e.aux)
		var length := CruiserHull.BELL_LENGTH * (0.5 if aux else 1.0)
		var tr := r * 0.55                           # the throat
		var mid := c - Vector3(0, 0, length * 0.5)
		_mesh(LookMeshKit.cyl(r, tr, length, 40, 1, false), trim, Transform3D(aft, mid))
		_mesh(LookMeshKit.cyl(r * 0.94, tr * 0.92, length, 40, 1, false), liner, Transform3D(aft, mid))
		_mesh(LookMeshKit.cyl(tr * 0.92, tr * 0.92, 0.3, 32, 1), throat, Transform3D(aft, c - Vector3(0, 0, length - 0.4)))
		# The rim round the mouth, and rings round the bell (the last one glowing).
		_mesh(_ring(r, r * 0.1), trim, Transform3D(aft, c))
		for k in 3:
			var d := length * (0.22 + k * 0.2)
			var rr := lerpf(r, tr, d / length) + 0.15
			_mesh(_ring(rr, r * (0.05 if k < 2 else 0.035)), trim if k < 2 else ring_glow, Transform3D(aft, c - Vector3(0, 0, d)))
		_flame(c, r * 0.95, r * (5.0 if aux else 6.5))
		var light := OmniLight3D.new()
		light.light_color = Color("#7cc4ff")
		light.light_energy = 2.5 if aux else 4.0
		light.omni_range = r * 8.0
		_hull.add_child(light)
		light.position = c + Vector3(0, 0, r * 1.5)


## A flame out of a bell's mouth at `at`, aft: the jetpack's flame grown to the
## cruiser's size and burning blue (EngineFlame, which the ships' engines share).
## `nr` is its radius at the mouth, `fh` its length; _flicker() makes it waver.
func _flame(at: Vector3, nr: float, fh: float) -> void:
	_flames.append(EngineFlame.build(_hull, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at), nr, fh, EngineFlame.ION))


## The flames waver, each out of step with the others (as the jetpack's do).
func _flicker() -> void:
	var t := Time.get_ticks_msec() * 0.001
	for i in _flames.size():
		var k := 1.0 + 0.07 * sin(t * 17.0 + i * 2.1) + 0.04 * sin(t * 43.0 + i * 0.7)
		var w := 1.0 + 0.025 * sin(t * 29.0 + i * 1.3)
		(_flames[i] as Node3D).scale = Vector3(w, k, w)


## A ring of radius `r` (to its tube's middle), `tube` thick, round its own y.
static func _ring(r: float, tube: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = r - tube
	t.outer_radius = r + tube
	t.rings = 48
	t.ring_segments = 8
	return t


## The gun turrets on the dorsal deck (CruiserHull.turrets; their colliders are
## hull parts): a round barbette, a faceted gun house on it with a roof plate, a
## sensor pod and cooling fins aft, a mantlet, and three long barrels with
## sleeves and muzzle brakes, raised a little, their bores glowing. All ten are
## three meshes (house, dark metal, glow), made once a session.
func _turrets() -> void:
	if not _meshes.has("turret_house"):
		var house := PrimBatch.new()      # issue #693: nothing read back from the GPU
		var metal := PrimBatch.new()
		var glow := PrimBatch.new()
		var fwd := Basis(Vector3.RIGHT, -PI * 0.5)        # a cylinder's +y to the bow (-z)
		var oct := Basis(Vector3.UP, PI / 8.0)            # a flat face of the octagon forward
		var stretch := Basis.from_scale(Vector3(1.0, 1.0, 1.22))
		var b_h := CruiserHull.TURRET_BARBETTE
		var h_h := CruiserHull.TURRET_HOUSE
		var pivot_y := b_h + h_h * 0.48
		var grow := Basis.from_scale(Vector3.ONE * CruiserHull.TURRET_SCALE)
		for t in CruiserHull.turrets():
			var base := Transform3D(grow, t.at)
			var turn := Transform3D(Basis(Vector3.UP, float(t.yaw)) * grow, t.at)
			metal.add(LookMeshKit.cyl(4.0, 4.3, b_h, 32, 1), base * Transform3D(Basis.IDENTITY, Vector3(0, b_h * 0.5, 0)))
			metal.add(_ring(4.05, 0.12), base * Transform3D(Basis.IDENTITY, Vector3(0, b_h * 0.75, 0)))
			house.add(LookMeshKit.cyl(2.7, 3.3, h_h, 8, 1), turn * Transform3D(stretch * oct, Vector3(0, b_h + h_h * 0.5, 0)))
			house.add(LookMeshKit.cyl(2.1, 2.6, 0.45, 8, 1), turn * Transform3D(stretch * oct, Vector3(0, b_h + h_h + 0.22, 0)))
			# The sensor pod on the roof's aft end, and its whip.
			house.add(_box_mesh(Vector3(1.3, 0.8, 1.7)), turn * Transform3D(Basis.IDENTITY, Vector3(-1.0, b_h + h_h + 0.85, 1.6)))
			metal.add(LookMeshKit.cyl(0.05, 0.07, 2.4, 6, 1), turn * Transform3D(Basis.IDENTITY, Vector3(-1.0, b_h + h_h + 2.4, 2.2)))
			# Cooling fins down the back.
			for k in 4:
				metal.add(_box_mesh(Vector3(0.18, h_h * 0.7, 1.2)),
					turn * Transform3D(Basis.IDENTITY, Vector3(-1.2 + k * 0.8, b_h + h_h * 0.5, 3.9)))
			# The mantlet across the house's face, and the barrels through it.
			var e := float(t.elev)
			var gun := Basis(Vector3.RIGHT, e)
			var face := turn * Transform3D(gun, Vector3(0, pivot_y, -3.3))
			metal.add(_box_mesh(Vector3(4.4, 1.9, 1.2)), face)
			for bx: float in [-1.25, 0.0, 1.25]:
				var lay := func(m: Mesh, z0: float, z1: float, st: PrimBatch) -> void:
					st.add(m, face * Transform3D(fwd, Vector3(bx, 0, -(z0 + z1) * 0.5)))
				lay.call(LookMeshKit.cyl(0.55, 0.62, 2.6, 14, 1), 0.4, 3.0, metal)
				lay.call(LookMeshKit.cyl(0.3, 0.36, 10.5, 12, 1), 3.0, 13.5, metal)
				lay.call(LookMeshKit.cyl(0.46, 0.46, 1.1, 12, 1), 12.6, 13.7, metal)
				lay.call(LookMeshKit.cyl(0.24, 0.24, 0.06, 10, 1), 13.7, 13.76, glow)
		_meshes["turret_house"] = house.commit()
		_meshes["turret_metal"] = metal.commit()
		_meshes["turret_glow"] = glow.commit()
	var top: float = (CruiserHull.HULL[2] as Vector2).y
	(_mats["turret"] as ShaderMaterial).set_shader_parameter("turret_foot", top + CruiserHull.TURRET_BARBETTE * CruiserHull.TURRET_SCALE)
	(_mats["turret"] as ShaderMaterial).set_shader_parameter("turret_band", CruiserHull.TURRET_HOUSE * 0.84 * CruiserHull.TURRET_SCALE)
	var lit := _mesh(_meshes["turret_house"], _mats["turret"], Transform3D.IDENTITY)
	lit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	lit.extra_cull_margin = 50.0
	var dark := _mesh(_meshes["turret_metal"], _mats["trim"], Transform3D.IDENTITY)
	dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	dark.extra_cull_margin = 50.0
	_mesh(_meshes["turret_glow"], _emissive(Color("#ff6a3a"), 2.6), Transform3D.IDENTITY).extra_cull_margin = 50.0


static func _box_mesh(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


## The sensor globes on the tower's roof, in the hull's own grey.
func _globes() -> void:
	for g in CruiserHull.globes():
		var sphere := SphereMesh.new()
		sphere.radius = float(g.radius)
		sphere.height = float(g.radius) * 2.0
		sphere.radial_segments = 32
		sphere.rings = 16
		var mi := _mesh(sphere, _mats["hull"], Transform3D(Basis.IDENTITY, g.at))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _mesh(mesh: Mesh, mat: Material, xf: Transform3D, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = xf
	(parent if parent != null else _hull).add_child(mi)
	return mi


## The lights inside: floods in the bay, lamps down the corridor and in its rooms,
## up the shaft (and the reactor's blue through its grille), and over the bridge.
func _lights() -> void:
	_inside = Node3D.new()
	_inside.name = "InteriorLights"
	_hull.add_child(_inside)
	var d := CruiserHull.DECK_Y
	var list: Array = []
	for x: float in [-20.0, 24.0]:
		for z: float in [-120.0, -64.0, -8.0]:
			list.append([Vector3(x, CruiserHull.BAY_TOP - 6.0, z), "#e4edff", 11.0, 80.0])
	for x: float in [-24.0, 20.0]:
		for z: float in [-128.0, -92.0, -56.0, -20.0, 14.0]:
			list.append([Vector3(x, d + 12.0, z), "#dbe7ff", 5.0, 40.0])     # low fill over the pads
	for z in [-110.0, -40.0, 10.0]:
		list.append([Vector3(-38.0, d + 8.0, z), "#ffcf9a", 3.5, 32.0])      # warm fill along the cargo
	for i in 16:
		list.append([Vector3(0, CruiserHull.HALL_TOP - 1.5, 36.0 + i * 15.0), "#cfe6ff", 3.5, 20.0])
	for z: float in [116.0, 128.0]:
		list.append([Vector3(16, CruiserHull.HALL_TOP - 1.5, z), "#ffd9a8", 5.0, 20.0])
	for z: float in [182.0, 194.0]:
		list.append([Vector3(-16, CruiserHull.HALL_TOP - 1.5, z), "#ffd9a8", 5.0, 20.0])
	for i in CruiserHull.FLIGHTS:
		list.append([Vector3(0, d + 6.0 + i * CruiserHull.FLIGHT_RISE, 298), "#c3dbff", 6.0, 36.0])
	for x: float in [-18.0, 18.0]:
		for y in [d + 14.0, d + 38.0, d + 62.0]:
			list.append([Vector3(x, y, 298), "#c3dbff", 4.0, 30.0])         # fill on the landings
	list.append([Vector3(0, 12, 318), "#7fc8ff", 5.0, 42.0])
	for z: float in [226.0, 242.0, 258.0]:
		list.append([Vector3(0, CruiserHull.BRIDGE_TOP - 2.0, z), "#dce8ff", 3.5, 30.0])
	for x: float in [-16.0, 16.0]:
		for z: float in [228.0, 256.0]:
			list.append([Vector3(x, CruiserHull.BRIDGE_TOP - 2.0, z), "#dce8ff", 2.5, 26.0])
	for x: float in [-18.0, 18.0]:
		list.append([Vector3(x, CruiserHull.PIT_Y + 2.0, 242), "#38c8ff", 2.0, 16.0])
	for l in list:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.light_color = Color(str(l[1]))
		o.light_energy = float(l[2])
		o.omni_range = float(l[3])
		o.omni_attenuation = 0.8
		_inside.add_child(o)


# ------------------------------------------------------------------ the label and toasts

func _build_label() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", Color("#ffb08a"))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 5)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.visible = false
	_layer.add_child(_label)


func _process(_dt: float) -> void:
	_flicker()
	_holo_near()
	if _label == null:
		return
	var pilot = demo.pilot
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var flying: bool = pilot != null and pilot.piloting and pilot.atmo.state in [AtmoFlight.State.FLYING, AtmoFlight.State.LIFTOFF]
	var at: Vector3 = frame.origin
	if cam == null or not flying or cam.is_position_behind(at) or aboard(pilot.atmo.position()):
		_label.visible = false
		return
	var d := distance(pilot.atmo.position())
	var text := line("label") % label()
	if can_dock(pilot.atmo.position()):
		text = line("dock_hint") % [text, d / 1000.0]
	elif in_dock_reach(pilot.atmo.position()) and line("dock_refused") != "":
		text = line("dock_refused") % [text, d / 1000.0]     # issue #902: no boarding codes
		if door_shut() and line("bay_shield") != "":
			text += line("bay_shield") % roundi(100.0 * door_frac())
		if not _refused_said:
			_refused_said = true
			_toast(line("refused"), 6.0)
		if door_shut() and pilot.atmo.last_hit == door_id() and not _bounce_said:
			_bounce_said = true
			_toast(line("bay_bounced"), 4.0)
	else:
		text += "  %.1f km" % (d / 1000.0)
		_refused_said = false
		_bounce_said = false
	_label.text = text
	_label.position = cam.unproject_position(at) + Vector2(14, -10)
	_label.visible = true


## The holo table's map: built the first time you come within holo.show_within of
## it, shown only then (it spins every frame).
func _holo_near() -> void:
	var spec: Dictionary = cfg.get("holo", {})
	if not demo.use_look or spec.is_empty() or demo._player == null or not is_instance_valid(demo._player):
		return
	var table := CruiserHull.holo_table()
	var near: bool = (inv * (demo._player.global_position as Vector3)).distance_to(table) <= float(spec.get("show_within", 400.0))
	if near and holo == null and str(spec.get("kind", "")) == "system":
		holo = _system_holo(spec, table)
	if near and holo == null:
		var names := { "town": NameHooks.town(ground.world), "cruiser": vessel_name }
		var moons: Array = []
		var travel = demo.pilot.travel if demo.pilot != null else null
		if travel != null:
			for b in travel.bodies:
				moons.append(b)
				names[str(b.id)] = str(b.name)
		elif "planet" in demo:
			moons = demo.planet.get("neighbours", [])
		holo = CruiserHolo.new()
		holo.setup(spec, ground.sphere(), frame, table + Vector3(0, float(spec.get("lift", 1.75)), 0), ground.world, moons, names)
		_hull.add_child(holo)
	if holo != null:
		holo.visible = near
		holo.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED


## Issue #327: the holo table's map of the whole system this cruiser hangs in (the
## planet under it, its ring, its space stations, its moons and the cruiser itself),
## each saying who holds it (CruiserHolo.setup_system).
func _system_holo(spec: Dictionary, table: Vector3) -> CruiserHolo:
	var sp := ground.sphere()
	var stations: Array = []
	var live: Array = demo.get("stations") if demo.get("stations") is Array else []
	for lm in StationHull.landmarks(ground.world):
		var hull := StationHull.for_id(str(lm.get("station", "")))
		if hull == null:
			continue
		var lm_id := str(lm.get("id", ""))
		var station_name := ""
		for st in live:
			if is_instance_valid(st) and st.id == lm_id:
				station_name = st.label()
		var at := StationHull.frame(ground, lm_id)
		if at == Transform3D.IDENTITY:
			at = hull.frame_for(sp, lm, ground.world)
		stations.append({ "id": Territory.STATION + lm_id, "hull": hull, "frame": at, "name": station_name })
	var moons: Array = []
	var travel = demo.pilot.travel if demo.pilot != null else null
	if travel != null:
		moons = travel.bodies
	elif "planet" in demo:
		moons = demo.planet.get("neighbours", [])
	var body: Dictionary = demo.planet.get("cfg", {}).get("body", {}) if "planet" in demo else {}
	var h := CruiserHolo.new()
	var pid := str(demo.planet.get("id", "")) if "planet" in demo else ""
	h.setup_system(spec, sp, body, frame, table + Vector3(0, float(spec.get("lift", 1.6)), 0), stations, moons,
		{ "cruiser": vessel_name, "town": NameHooks.town(ground.world) }, flag(), ground.world, pid, cfg_id)
	_hull.add_child(h)
	return h


func _toast(text: String, secs: float) -> void:
	if text == "":
		return
	if demo.gear != null and demo.gear.hud != null:
		demo.gear.hud.toast(text, secs)
	elif demo.pilot != null:
		demo.pilot.hud.toast(text, secs)
