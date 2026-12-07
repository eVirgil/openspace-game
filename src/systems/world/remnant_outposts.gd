class_name RemnantOutposts
extends Node3D
## The Remnant's desert outposts: three out the front gate (issue #64), near, mid
## and far, and four round the other sides of the town (issue #187: north, south,
## west, southwest), each a little different. Their footprints are world data (landmarks
## in content/core/worlds/port_desert.json, buildings in
## content/core/locations/remnant_outpost_*.json), so ships and speeders already
## collide with them. This node adds, for each one:
##   - the ground: a heightmap collider of the sand round it, so the people there
##     stand on something even when the town's terrain collider (which follows the
##     player) is far away,
##   - the look: one dark, panelled metal building in black and red (the far ones
##     add a comms mast and a lookout), and a cargo ship parked beside it,
##   - issue #76: crates, canisters and drums lying about ("props"), solid, so
##     they are cover,
##   - three troopers (soldiers/outpost_trooper.json) for the town's Garrison, and
##     the routes of its droids: an assassin droid, a floating droid and a cargo
##     droid (DroidController reads droid_specs()),
##   - the bounty target: whoever Oda's contract names (WorldState.bounty_target)
##     stands at the outpost it names, in red. Killing them is
##     WorldState.on_bounty_killed().
## Before the fleet is beaten they are like the town's garrison (standing decides);
## after, they shoot on sight (Story.remnant_hostile, read by the Garrison).
## Dead troopers come back after a few minutes (the town's respawn rule).
##
## Issue #187: an outpost changes hands (Territory). Kill every trooper at one and
## the locals have it: their desert guards (territory.json "outposts" posts) and a
## white assassin droid move in, run by the outpost's own Townsfolk. When the
## Remnant take it back their troopers and droids return the same way. Either way
## the swap waits until the outpost has been cleared for move_in_s, you are at
## least swap_away_m away and it is not on your screen; lines.cleared is toasted
## the moment the last defender dies (whichever side they were). Issue
## #393: the outpost's red band, door frame, lamps and banner turn the locals'
## green with the swap, and back (LookMaterials.repaint, this outpost's group).
## Issue #425: once the cruiser has fallen the Remnant run short here too; a
## friend of theirs pointed at the outpost's resupply quest hands a load over
## on walking up (Territory.deliver_remnant).
## A ranch village's outpost (its location's "village") also holds the village's
## guard spots (the ranch's "points" "locals": round the fire and by the gate):
## whoever holds the outpost stands there too, the ranch's "remnant" profile
## (outpost troopers, in the outpost's Garrison) or its "local" one (armed
## ranchers, in the locals' garrison there). They change hands with the outpost
## and count toward taking it (or losing it).
##
## Each outpost keeps two quantonium refineries behind it (QuantoniumRefinery): a
## globe tank and a reactor column, glowing, that go up like ships when shot enough
## (one sets off the other), hurting everyone round them, guards and you included,
## and are built again with the outpost (a swap, or the outposts' respawn time,
## out of sight).
##
## The moon has outposts of its own (Territory's "moon" front, landmarks in its
## planet file): the same building, people and rules, on the moon's ball.
##
## Issue #309: each building is a control room you can walk into (OutpostRoom):
## walls, a roof and a doorway toward the town, consoles, a holo table and red and
## blue light like the cruiser's bridge, and one trooper (guard_c) inside at the
## consoles with his back to the door. Issue #722: the hack console is the vault:
## with the plasma welder drawn, hold [E] at it for
## Heist.hack_seconds() while a heist names the outpost and the hack starts: stay
## within Heist.stay_m() of the console for Heist.run_seconds() and it drops the
## stash. When it starts the outpost sends a wave (Heist.wave_cfg()) from out in
## the sand, running in to kill you. [RMB] starts the breach as well as [E] held.
## While the heist is on the outpost keeps its holder (Territory.frozen): the
## wave is theirs, and killing everyone there changes nothing yet. It changes
## hands after the heist, once you are well away and cannot see it
## (Heist.hand_over, then the swap at once).

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const TownDecor := preload("res://src/systems/world/town_decor.gd")
const TownBuildings := preload("res://src/systems/world/town_buildings.gd")   # issue #1028: the far outpost's watchtowers
const ROOM_SHADER := preload("res://src/systems/look/shaders/cruiser_metal.gdshader")
const ROOM_FINISHES := { "console": 7, "screen": 12, "bridge": 9, "wall": 3 }   ## CruiserHull's finishes
const GROUND_HALF := 40.0          ## metres of sand collider either side of the anchor
const GROUND_STEP := 2.0
const WAKE_DIST := 320.0           ## bodies further than this from the player sleep

var runner: BountyRunner             ## issue #614: a running bounty's speeder and its flight (null if the target stands and fights)
var demo                           ## town_demo.gd
var ground: WorldGround
var outposts: Array = []           ## { id, label, origin, yaw, cfg }
var guards: Array = []             ## NpcBody at the outposts (also in demo.npcs)
var garrisons: Dictionary = {}     ## outpost id -> its own Garrison (the town builds them)
var folks: Dictionary = {}         ## issue #187: outpost id -> the locals' garrison there (Garrison on the locals' side)
var held_by: Array = []            ## issue #187: NpcBody, the locals' guards at the outposts (also in demo.locals)
var swaps := 0                     ## issue #187: outposts that changed hands in this scene, for traces
var target: NpcBody                ## the bounty target, while one is out there
var target_run := -1               ## which contract it is
var bounty_kills := 0              ## for tests and traces
var hacking := 0.0                 ## issue #309: seconds [E] has been held at a console so far
var hack_at := ""                  ## ... the outpost whose console is in reach ("" = none)
var clicked_on := false            ## ... [RMB] started it: it goes on with nothing held
var hacks := 0                     ## ... consoles hacked in this scene, for tests and traces
var running := -1.0                ## the started hack's seconds left (-1 = none running)
var running_at := ""               ## ... the outpost whose console it runs on ("" = none)
var wave: Array = []               ## NpcBody, the wave the outpost sent when the hack started
var speeders: HeistSpeeders         ## issue #883: wave 3 (the speeder) and the getaway chase
var waves := 0                     ## ... waves sent in this scene, for tests and traces
var _bar_up := false
var _stash: Node3D                 ## the stash lying at a hacked console (GearController's pickup)
var _room_mats: Dictionary = {}    ## finish -> material, shared by every room
var _room_draw: Dictionary = {}    ## world.json's draw_distance block (room_m), read once


func setup(town_demo, world_ground: WorldGround) -> void:
	demo = town_demo
	ground = world_ground
	name = "RemnantOutposts"
	process_physics_priority = 10      # issue #309: after GearController, so the console's prompt wins
	speeders = HeistSpeeders.new()
	speeders.setup(self)
	add_child(speeders)


## Read the outposts and build them, troopers included. Called by the town before
## its Garrison is set up (the troopers join it).
func build() -> void:
	_whole = true
	while not build_step():
		pass
	_start_late_brains()


## Issue #693: set once the town's brains step has run: outposts built from now
## on (come into sight late) start their own garrison and droids.
var late := false


var _cc: CoreContent                ## issue #121: the content a staged build reads from
var _queue: Array = []              ## issue #162: the pieces still to build, in order (Callables)
var _pending: Array = []            ## issue #693: outposts not in sight yet: { id, at, call }
var _whole := false                 ## build(): every outpost now, in sight or not
var _late_ready: Array = []         ## issue #693: outposts built after the town's brains, still to start theirs


## Issue #121: build the next piece of an outpost. True once all are built. A
## staged handoff calls this once a frame. Issue #162: a piece is the ground,
## the nav, the look, the ship or one trooper, not a whole outpost (~55 ms).
func build_step() -> bool:
	if _cc == null:
		_cc = CoreContent.shared()
		# The port's seven (its desert world), or the moon's (its own landmarks:
		# Territory's "moon" front).
		var f := Territory.front_for_planet(str(demo.planet.get("id", ""))) if demo != null else Territory.HOME
		var world: Dictionary = _cc.world_for_town("port_town") if f == Territory.HOME else ground.world
		for id in Territory.outposts(f):
			_pending.append({ "id": str(id), "at": _site(str(id), world), "call": _build_outpost.bind(str(id), world) })
	_take_in_sight()
	if _queue.is_empty():
		return true                      # issue #693: what can be seen is built; late_step() does the rest
	(_queue.pop_front() as Callable).call()
	return _queue.is_empty()


## Issue #693: build by sight. The outposts the ship could see now join the queue
## (all of them on a normal arrival); the rest wait over the horizon.
func _take_in_sight() -> void:
	for p in _pending.duplicate():
		if _whole or demo == null or not demo.has_method("could_see") or demo.could_see(p.at):
			_pending.erase(p)
			_queue.append(p.call)
			if not _whole:
				_prepare_ground(str(p.id), p.at)      # ready before it is needed


## Issue #693: after the town's first build (StagedBuild's trickle): the next
## piece of an outpost that has come into sight. True when one was built. An
## outpost finished now starts its own garrison (the town's brains are up).
func late_step() -> bool:
	if _cc == null:
		return false
	_take_in_sight()
	if _queue.is_empty():
		_start_late_brains()
		return false
	(_queue.pop_front() as Callable).call()
	if _queue.is_empty():
		_start_late_brains()
	return true


## Outposts still over the horizon (tests, traces).
func pending_ids() -> Array:
	return _pending.map(func(p): return str(p.id))


## Where outpost `id` stands on the ground (its landmark), for the sight check.
func _site(id: String, world: Dictionary) -> Vector3:
	for lm in world.get("landmarks", []):
		if str(lm.get("location", "")) == id:
			var at := WorldGround._v3(lm.get("at", [0, 0, 0]))
			var sp := ground.sphere()
			return sp.surface_at(at.x, at.z) if sp != null else Vector3(at.x, ground.terrain.height_at(at.x, at.z), at.z)
	return Vector3.ZERO


## Issue #693: each outpost built late gets what the town's brains step gives the
## others: its garrison (or the locals' one) and its droids.
func _start_late_brains() -> void:
	for o in _late_ready:
		var id := str(o.id)
		if demo.npc_brains and not garrisons.has(id) and not folks.has(id):
			var mine: Array = guards.filter(func(g): return is_instance_valid(g) and str(g.get_meta("outpost", "")) == id)
			if not mine.is_empty():
				garrisons[id] = demo.make_outpost_garrison(o, mine)
			var held: Array = held_by.filter(func(g): return is_instance_valid(g) and str(g.get_meta("outpost", "")) == id)
			if not held.is_empty():
				folks[id] = demo.make_locals_outpost_garrison(o, held)
		if demo.droids != null and demo.droids.has_method("build_outpost_units"):
			demo.droids.build_outpost_units(id)
	_late_ready.clear()


func _build_outpost(id: String, world: Dictionary) -> void:
	for lm in world.get("landmarks", []):
		if str(lm.get("location", "")) != id:
			continue
		var at := WorldGround._v3(lm.get("at", [0, 0, 0]))
		var loc: Dictionary = _cc.get_location(id)
		var yaw := deg_to_rad(float(lm.get("yaw_deg", 0.0)))
		var o := { "id": id, "label": str(loc.get("label", id)), "cfg": loc, "side": Territory.owner(id), "wait": 0.0,
			"origin": Vector3(at.x, ground.terrain.height_at(at.x, at.z), at.z), "yaw": yaw }
		# Issue #77: on the home planet's ball the outpost stands along the ground's
		# up there, in the same frame WorldGround gives its buildings.
		var sp := ground.sphere()
		if sp != null:
			o.origin = sp.surface_at(at.x, at.z)
		o.xf = Transform3D(PlanetSphere.tilt_to(ground.up_at(o.origin)) * Basis(Vector3.UP, yaw), o.origin)
		outposts.append(o)
		var parts: Array = [_build_room.bind(o), _build_nav.bind(o), _build_props.bind(o)]
		if demo.use_look:
			parts.append(_dress.bind(o))
		parts.append(_build_refinery.bind(o))   # after the look: it wears the outpost's wall and mark
		parts.append(_park_ship.bind(o))
		parts.append(_build_ground.bind(o))   # issue #693: its heights come from a worker, so after the rest; before the people
		if o.side == Territory.LOCALS:
			var posts: Dictionary = Territory.cfg().get("outposts", {}).get("posts", {})
			for p in posts:
				parts.append(_add_local.bind(o, str(p), str(posts[p])))
		else:
			for p in TROOPER_POSTS:
				parts.append(_add_guard.bind(o, p, [], _trooper_for(p)))
		for i in village_spots(o).size():
			parts.append(_add_village_guard.bind(o, i, str(o.side)))
		if late:
			_late_ready.append(o)          # issue #693: built after the town's brains: starts its own
		_queue = parts + _queue          # this outpost's pieces next, then the others


func outpost(id: String) -> Dictionary:
	for o in outposts:
		if str(o.id) == id:
			return o
	return {}


## A point from an outpost's location file, in the world, on the sand.
func world_point(o: Dictionary, local) -> Vector3:
	var lp: Vector3 = local if local is Vector3 else WorldGround._v3(local)
	var p: Vector3 = (o.xf as Transform3D) * Vector3(lp.x, 0.0, lp.z)
	var sp := ground.sphere()
	if sp != null:
		var dir := (p - sp.center).normalized()
		return sp.center + dir * (sp.radius + sp.elevation(dir))   # on the sand, along up
	p.y = ground.terrain.height_at(p.x, p.z)
	return p


func point(o: Dictionary, key: String) -> Vector3:
	return world_point(o, o.cfg.get("points", {}).get(key, [0, 0, 0]))


## The droids each outpost keeps: where they walk. "patrol" (the assassin's) and
## "routes": every point list in the location's points by name (issue #76: the
## floating droid's "floater", the cargo droid's "cargo").
func droid_specs() -> Array:
	var out: Array = []
	for o in outposts:
		var routes := {}
		var pts: Dictionary = o.cfg.get("points", {})
		for k in pts:
			if pts[k] is Array and not (pts[k] as Array).is_empty() and pts[k][0] is Array:
				routes[str(k)] = (pts[k] as Array).map(func(p): return world_point(o, p))
		out.append({ "outpost": o.id, "patrol": routes.get("patrol", []), "routes": routes, "origin": o.origin })
	return out


# ------------------------------------------------------------------ people

const TROOPER_POSTS := ["guard_a", "guard_b", "guard_c"]
## The one trooper post at each outpost that carries the seeker launcher
## (soldiers/outpost_launcher.json). The locals' own is territory.json's posts.
const OUTPOST_LAUNCHER_POST := "guard_c"


func _trooper_for(post: String) -> String:
	return "outpost_launcher" if post == OUTPOST_LAUNCHER_POST else "outpost_trooper"


func _add_guard(o: Dictionary, key: String, post: Array = [], soldier := "outpost_trooper") -> NpcBody:
	if post.is_empty():
		post = _post(o, key)
	var g: NpcBody = demo.make_soldier(soldier, post[0], post[1],
		"%s/%s" % [o.id, key], "npc:%s/%s" % [o.id, key])
	if g == null:
		return null
	adopt(g, str(o.id))
	guards.append(g)
	return g


## Issue #187: one of the locals' guards on an outpost post, facing out like a trooper.
func _add_local(o: Dictionary, key: String, soldier: String, post: Array = []) -> NpcBody:
	if post.is_empty():
		post = _post(o, key)
	var g: NpcBody = demo.make_soldier(soldier, post[0], post[1],
		"%s/%s" % [o.id, key], "npc:%s/locals/%s#%d" % [o.id, key, WorldState.count("outposts_taken")])
	if g == null:
		return null
	adopt(g, str(o.id))
	held_by.append(g)
	return g


## The ranch village round outpost `o` ({} = none): its "village" location,
## laid out in the same frame as the outpost (both landmarks share a spot and yaw).
## Issue #1028: or the outpost's own "garrison" (the far outpost's barracks guards):
## the same spots ("points" "locals") and profiles ("remnant", "local"), in its file.
func village(o: Dictionary) -> Dictionary:
	if o.cfg.get("garrison") is Dictionary:
		return o.cfg.garrison
	if not o.cfg.has("village"):
		return {}
	if _cc == null:
		_cc = CoreContent.shared()
	return _cc.get_location(str(o.cfg.village))


## The village's guard spots (its "points" "locals"): the outpost's holders stand there too.
func village_spots(o: Dictionary) -> Array:
	return village(o).get("points", {}).get("locals", [])


## One of `side`'s guards on village spot `i`: the Remnant's trooper (the ranch's
## "remnant" profile) or an armed rancher (its "local" one).
func _add_village_guard(o: Dictionary, i: int, side: String) -> NpcBody:
	var v := village(o)
	var key := "village_%d" % i
	var post := _village_post(o, i)
	if side == Territory.LOCALS:
		return _add_local(o, key, str(v.get("local", "ranch_local")), post)
	return _add_guard(o, key, post, str(v.get("remnant", "outpost_trooper")))


## Where village spot `i` is and the way its guard faces: at the fire, into it;
## anywhere else (the gate, the back wall), out, away from the outpost.
func _village_post(o: Dictionary, i: int) -> Array:
	var pts: Dictionary = village(o).get("points", {})
	var here := world_point(o, pts.locals[i])
	var face: Vector3 = here + (here - (o.origin as Vector3)).normalized()
	if pts.has("fire"):
		var fire := world_point(o, pts.fire)
		if here.distance_to(fire) <= 12.0:
			face = fire
	return [here, atan2(face.x - here.x, face.z - here.z)]


## Where someone on post `key` stands and the way they face: [position, yaw].
## Outside, looking out, away from the building. Issue #309: one posted inside the
## control room stands on its floor with their back to the door, at the consoles.
func _post(o: Dictionary, key: String) -> Array:
	var lp := WorldGround._v3(o.cfg.get("points", {}).get(key, [0, 0, 0]))
	var room: Dictionary = o.get("room", {})
	if not room.is_empty() and OutpostRoom.contains(room.b, lp):
		var xf: Transform3D = o.xf
		var at := xf * Vector3(lp.x, float(room.lift) + 0.05, lp.z)
		var fwd := xf.basis * Vector3.LEFT
		return [at, atan2(fwd.x, fwd.z)]
	var here := point(o, key)
	var face: Vector3 = here + (here - (o.origin as Vector3)).normalized()
	return [here, atan2(face.x - here.x, face.z - here.z)]


## The people standing at outpost `o` for one side, alive or not.
func people(o: Dictionary, side: String) -> Array:
	var list: Array = held_by if side == Territory.LOCALS else guards
	return list.filter(func(g): return is_instance_valid(g) and str(g.get_meta("outpost", "")) == str(o.id))


func _alive_at(o: Dictionary, side: String) -> int:
	return people(o, side).filter(func(g): return not g.dead).size()


## Outposts sleep their people while the player is far; who holds each one is
## checked every frame (three of them: nothing to it).
## A LAN guest's town on the host's planet only takes supply runs here: clearing an
## outpost and handing it over are the host's game's (its people are the host's).
func _tick_control(dt: float, p: Node3D) -> void:
	var shared := demo != null and bool(demo.get("lan_shared"))
	for o in outposts:
		var id := str(o.id)
		var away: float = p.global_position.distance_to(o.origin) if p != null else INF
		if shared:
			_tick_supply(o, away)
			continue
		# Cleared during a heist that is over now: it changes hands once you are well
		# away and cannot see it, the new side moving in at the same moment.
		if Heist.handover_due(id) and away >= Territory.n("swap_away_m", 1000.0) and not _on_screen(o):
			Heist.hand_over(id)
			o.swap_now = true
		var want := Territory.owner(id)
		if o.get("told", false) and _alive_at(o, o.side) > 0:
			o.told = false                      # they are back: say it again next time
		if want == o.side:
			if not bool(o.get("restock", false)):
				o.wait = 0.0
			if not people(o, o.side).is_empty() and _alive_at(o, o.side) == 0:
				if o.side == Territory.REMNANT and Territory.locked(id):
					# Issue #941: they answer to the body's barracks (a ranch village's
					# to the cruiser too). Nothing changes hands; the troopers come back
					# on the outposts' respawn.
					if not bool(o.get("told", false)):
						o.told = true
						_toast(Territory.fline(Territory.front_of(id), "locked") % o.label)
				elif o.side == Territory.LOCALS and Territory.locals_locked(id):
					# The locals hold the cruiser this front answers to: nothing changes
					# hands, and a fresh lot moves in out of sight (below).
					if not bool(o.get("told", false)):
						o.told = true
						_toast(Territory.fline(Territory.front_of(id), "locals_locked") % o.label)
					o.restock = true
				elif Heist.holds(id):
					# A heist on it: the side that held it when you came keeps it (its wave
					# included) till the heist is over and you are well away (Heist.hand_over).
					Heist.note_cleared(id)
					if not bool(o.get("cleared", false)):
						o.cleared = true
						_toast(Heist.line("cleared") % o.label)
				else:
					if o.side == Territory.REMNANT:
						Territory.take(id)          # every trooper dead: the locals have it
					else:
						Territory.guards_lost(id)   # the locals' guards dead: the Remnant will be back
					if not bool(o.get("cleared", false)):
						o.cleared = true            # said once, whichever side you cleared
						_toast(Territory.line("cleared") % o.label)
			_tick_supply(o, away)
			if bool(o.get("restock", false)):
				o.wait = float(o.wait) + dt
				if ready_to_swap(float(o.wait), away) and not _on_screen(o):
					o.restock = false
					swap(o, o.side, true)       # the same side again: the dead go, fresh guards come
			continue
		o.wait = float(o.wait) + dt
		# Change hands out of sight only: cleared a while (or just handed over after a
		# heist), you well away, not on screen.
		var now: bool = o.get("swap_now", false) and away >= Territory.n("swap_away_m", 1000.0)
		if (now or ready_to_swap(float(o.wait), away)) and not _on_screen(o):
			swap(o, want)


## A load for whoever holds outpost `o`, handed over on walking up to it.
func _tick_supply(o: Dictionary, away: float) -> void:
	var id := str(o.id)
	if o.side == Territory.LOCALS and Territory.can_deliver(id) and away <= Territory.n("supply_reach", 25.0):
		var pay := Territory.deliver(id)
		_toast(Territory.line("supplied") % [o.label, pay])
	elif o.side == Territory.REMNANT and Territory.can_deliver_remnant(id) and away <= Territory.n("supply_reach", 25.0):
		var pay := Territory.deliver_remnant(id)     # issue #425: a load for the Remnant
		_toast(Territory.line("remnant_supplied") % [o.label, pay])


## Cleared for at least move_in_s and you at least swap_away_m off (territory.json).
## The screen check is separate (it needs the camera).
static func ready_to_swap(waited: float, away: float) -> bool:
	return waited >= Territory.n("move_in_s", 45.0) and away >= Territory.n("swap_away_m", 1000.0)


## Outpost `o` is in the camera's view and not hidden over the planet's curve.
func _on_screen(o: Dictionary) -> bool:
	return _seen(o.origin, o.origin + _up_at(o.origin) * 6.0)


## A thing standing at `at` with its top at `top` is in the camera's view and not
## hidden over the planet's curve.
func _seen(at: Vector3, top: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return false
	if not cam.is_position_in_frustum(top) and not cam.is_position_in_frustum(at):
		return false
	return demo == null or not demo.has_method("could_see") or demo.could_see(at)


## Up at `at`: away from the planet's centre on a ball, else +Y.
func _up_at(at: Vector3) -> Vector3:
	var sp: PlanetSphere = _ball(ground.terrain) if ground != null and ground.terrain != null else null
	return (at - sp.center).normalized() if sp != null else Vector3.UP


## Outpost `o` is `side`'s now: the other side's people and droids go, this side's come.
## `restock`: the same side again (Territory.locals_locked): its dead go and fresh
## guards come, with no toast and no swap counted.
func swap(o: Dictionary, side: String, restock := false) -> void:
	var id := str(o.id)
	var p: Node3D = demo._player if demo != null else null
	var seen: bool = p != null and p.global_position.distance_to(o.origin) <= Territory.n("swap_dist", 110.0)
	for g in people(o, o.side):
		if g.dead and seen:
			continue                       # the fallen stay where they fell while you are looking
		_drop(g, id)
	var g0 = garrisons.get(id, null)
	if g0 != null:
		g0.respawns = g0.respawns.filter(func(r): return str(r.get("outpost", "")) != id)
	o.side = side
	o.wait = 0.0
	o.cleared = false
	o.restock = false
	o.swap_now = false
	for ref in refineries(o):
		ref.rebuild()                          # the outpost's respawn brings its refineries back
	if not restock:
		swaps += 1
	if demo.use_look:
		demo._flat_mats().repaint(side, id)      # issue #393: the band, door frame, lamps and banner
		_repaint_ship(o, side)                   # and the ship parked beside it
	if side == Territory.LOCALS:
		var posts: Dictionary = Territory.cfg().get("outposts", {}).get("posts", {})
		var mine: Array = []
		for k in posts:
			var g := _add_local(o, str(k), str(posts[k]))
			if g != null:
				mine.append(g)
		for i in village_spots(o).size():
			var g := _add_village_guard(o, i, side)
			if g != null:
				mine.append(g)
		var folk = folks.get(id, null)
		if folk == null:
			folks[id] = demo.make_locals_outpost_garrison(o, mine)
		else:
			for g in mine:
				folk.add_member(g)
		if not restock:
			_toast(Territory.line("taken") % o.label)
	else:
		var mine: Array = []
		for k in TROOPER_POSTS:
			var g := _add_guard(o, k, [], _trooper_for(k))
			if g != null:
				mine.append(g)
		for i in village_spots(o).size():
			var g := _add_village_guard(o, i, side)
			if g != null:
				mine.append(g)
		var gar = garrisons.get(id, null)
		if gar == null:
			garrisons[id] = demo.make_outpost_garrison(o, mine)
		else:
			for g in mine:
				gar.add_member(g)
		_toast(Territory.line("retaken") % o.label)
	if demo.droids != null:
		demo.droids.clear_outpost_units(id)
		demo.droids.build_outpost_units(id)


## The outpost's ship in `side`'s paint (the locals': the same model, a little green).
func _repaint_ship(o: Dictionary, side: String) -> void:
	var ship = o.get("ship", null)
	if ship == null or not is_instance_valid(ship) or not o.has("look"):
		return
	var kit := ShipKit.new()
	kit.repaint(ship, kit.look_for(str(o.look), side))


## One body leaves outpost `id` for good.
func _drop(g: NpcBody, id: String) -> void:
	var gar = garrisons.get(id, null)
	if gar != null:
		gar.remove_member(g)
	var folk = folks.get(id, null)
	if folk != null:
		folk.remove_member(g)
	guards.erase(g)
	held_by.erase(g)
	demo.npcs.erase(g)
	demo.locals.erase(g)
	g.queue_free()


func _toast(text: String) -> void:
	if text != "" and demo != null and demo.gear != null and demo.gear.hud != null:
		demo.gear.hud.toast(text, 5.0)


## Outpost guards use the shared map, which includes a small terrain tile around
## each outpost; they still sleep while the player is far away.
func adopt(g: NpcBody, outpost_id: String) -> void:
	g.nav = demo.nav
	g.set_meta("outpost", outpost_id)


func _physics_process(dt: float) -> void:
	_sync_target()
	var p: Node3D = demo._player if demo != null else null
	_bounty_dist(p)
	if p == null:
		return
	_tick_control(dt, p)
	_tick_refineries(p)
	_tick_hack(dt, p)
	_tick_wave(p)
	if speeders != null:
		speeders.tick(dt, p)
	var spots := NetSession.players_here(p)      # LAN: every player here, not only the host
	for g in guards + held_by + ([target] if target != null else []):
		if is_instance_valid(g) and not g.dead:
			var far: bool = NetSession.nearest_m(g.global_position, spots) > WAKE_DIST
			g.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT
	guards = guards.filter(func(g): return is_instance_valid(g))
	held_by = held_by.filter(func(g): return is_instance_valid(g))


## Put the contract's officer at its outpost, or take them away when the contract
## is gone (a story reset).
func _sync_target() -> void:
	var b := WorldState.bounty_target()
	var alive := target != null and is_instance_valid(target) and not target.dead
	if demo != null and bool(demo.get("lan_shared")):
		# A LAN guest's town: the host's game puts the officer there, and this one
		# shows a copy (NetWorld). One of its own would be thrown away and put back.
		if alive:
			_drop_target()
		return
	if b.is_empty():
		if alive:
			_drop_target()
		return
	if alive and target_run == int(b.run):
		return
	if alive:
		_drop_target()
	var o := outpost(str(b.outpost))
	if not o.is_empty():
		spawn_target(o, b)


func spawn_target(o: Dictionary, b: Dictionary) -> NpcBody:
	var here := point(o, "target")
	var t: NpcBody = demo.make_soldier("bounty_target", here, float(o.yaw) - PI * 0.5, "%s/target" % o.id, str(b.key))
	if t == null:
		return null
	adopt(t, str(o.id))
	t.set_meta("bounty", int(b.run))
	t.died.connect(_on_target_died.bind(t))
	var g = garrisons.get(str(o.id), demo.garrison)
	if g != null:
		g.add_member(t)
	target = t
	target_run = int(b.run)
	if bool(b.get("runner", false)):
		# Issue #614: a runner keeps a speeder by them, and flees on it.
		var r := BountyRunner.new()
		r.setup(demo, demo.pilot.ground if demo.get("pilot") != null else null, t, here, float(o.yaw) - PI * 0.5)
		add_child(r)
		runner = r
	return t


func _drop_target() -> void:
	if runner != null and is_instance_valid(runner):
		runner.queue_free()
	runner = null
	var g = garrisons.get(str(target.get_meta("outpost", "")), demo.garrison)
	if g != null:
		g.remove_member(target)
	demo.npcs.erase(target)
	target.queue_free()
	target = null


func _on_target_died(t: NpcBody) -> void:
	if int(t.get_meta("bounty", -1)) != int(WorldState.bounty.get("run", -2)):
		return
	bounty_kills += 1
	WorldState.on_bounty_killed()
	if demo.gear != null and demo.gear.hud != null:
		demo.gear.hud.toast(str(Story.bounty_cfg().get("killed_toast", "%s is dead.")) % t.display_name, 5.0)


# ------------------------------------------------------------------ ground

## Bake only this outpost's clearing, not the whole planet. Geometry uses the same
## terrain height source as the collision and the outpost's tangent frame for local
## ground-up on the spherical home world.
func _build_nav(o: Dictionary) -> void:
	if demo.nav == null or demo.terrain == null:
		return
	var obstructions: Array = []
	# Issue #309: a control room's walls, not its lintel and roof (the floor under
	# them is walkable), and the solid things inside it.
	var blocks: Array = []
	for b in WorldGround.pieces(o.cfg):
		if bool(b.get("nav", true)):
			blocks.append([WorldGround._v3(b.get("size", [1, 1, 1])), WorldGround._v3(b.get("position", [0, 0, 0]))])
	for b in o.cfg.get("buildings", []):
		for part in OutpostRoom.inside(b):
			if bool(part.solid):
				var ps: Vector3 = part.size
				blocks.append([ps, (part.center as Vector3) - Vector3(0, ps.y * 0.5, 0)])
	# A ranch village's outpost: the houses, walls and stands round it (its
	# "village" location, same spot and frame) block the way too.
	if o.cfg.has("village") and _cc != null:
		for b in WorldGround.pieces(_cc.get_location(str(o.cfg.village))):
			blocks.append([WorldGround._v3(b.get("size", [1, 1, 1])), WorldGround._v3(b.get("position", [0, 0, 0]))])
	for bk in blocks:
		var size: Vector3 = bk[0]
		var pos: Vector3 = bk[1]
		var outline := PackedVector3Array([
			Vector3(pos.x - size.x * 0.5, 0.0, pos.z - size.z * 0.5),
			Vector3(pos.x + size.x * 0.5, 0.0, pos.z - size.z * 0.5),
			Vector3(pos.x + size.x * 0.5, 0.0, pos.z + size.z * 0.5),
			Vector3(pos.x - size.x * 0.5, 0.0, pos.z + size.z * 0.5),
		])
		obstructions.append({ "outline": outline, "bottom": pos.y, "height": size.y + 1.0 })
	var rr := QuantoniumRefinery.footprint()
	for u in refinery_units(o):           # the refineries' plinths
		var rs: Vector3 = u.at
		obstructions.append({ "outline": PackedVector3Array([rs + Vector3(-rr, 0, -rr), rs + Vector3(rr, 0, -rr),
			rs + Vector3(rr, 0, rr), rs + Vector3(-rr, 0, rr)]), "bottom": 0.0, "height": 20.0 })
	for pr in props(o):
		var r: float = pr.radius
		var at: Vector3 = pr.at
		obstructions.append({ "outline": PackedVector3Array([at + Vector3(-r, 0, -r), at + Vector3(r, 0, -r),
			at + Vector3(r, 0, r), at + Vector3(-r, 0, r)]), "bottom": 0.0, "height": float(pr.height) + 0.5 })
	demo.nav.add_terrain_region(demo.terrain, o.origin, GROUND_HALF, GROUND_STEP,
		o.xf, obstructions)

## The sand round the outpost as a heightmap, at the terrain's own heights.
func _build_ground(o: Dictionary) -> void:
	var n := int(GROUND_HALF * 2.0 / GROUND_STEP) + 1
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	var c: Vector3 = o.origin
	var job: Dictionary = _heights.get(str(o.id), {})
	_heights.erase(str(o.id))
	var heights: PackedFloat32Array
	if not job.is_empty() and (job.at as Vector3).is_equal_approx(c):
		WorkerThreadPool.wait_for_task_completion(int(job.task))      # issue #693: worked out since it came into sight
		heights = job.out[0]
	else:
		heights = _ground_heights(ground.terrain, c)
	hm.map_data = heights
	var body := StaticBody3D.new()
	body.name = "Ground_" + str(o.id)
	var cs := CollisionShape3D.new()
	cs.shape = hm
	body.add_child(cs)
	add_child(body)
	var sp := _ball(ground.terrain)
	if sp != null:
		# Issue #802: a uniform scale with the heights in cells, as the near ground
		# does (_ground_heights divides them by the step).
		cs.scale = Vector3(GROUND_STEP, GROUND_STEP, GROUND_STEP)
		var m := sp.world_to_map(c)
		body.global_transform = sp.patch_frame(m.x, m.y)   # on the ball's own up there (see _ground_heights)
	else:
		cs.scale = Vector3(GROUND_STEP, 1.0, GROUND_STEP)
		body.global_position = Vector3(c.x, 0.0, c.z)


var _heights := {}                  ## issue #693: outpost id -> { at, task, out }: its ground's heights on a worker


## The sand round an outpost's anchor, GROUND_STEP apart (~1,700 samples: work
## for a worker thread, started when the outpost comes into sight). On a ball, a
## patch on the plane tangent to it there (heights along its up), as the near
## ground is built: far round the ball "up" is nowhere near the world's +y (on the
## far side it points nearly down), and a world-vertical heightmap of an outpost
## out there stood on the other side of the planet, so its people fell through.
## Issue #802: on a ball it sits PlanetTerrain.TOWN_SINK under the true sand, as
## the town's collider does, so wherever the player's near ground is (it reaches
## 128 m round them) its exact heights are the ones underfoot, not whichever of
## the two grids is a hair higher. Heights in cells (divided by the step), for a
## uniform scale.
static func _ground_heights(terrain: WorldTerrain, c: Vector3) -> PackedFloat32Array:
	var n := int(GROUND_HALF * 2.0 / GROUND_STEP) + 1
	var sp := _ball(terrain)
	if sp != null:
		var m := sp.world_to_map(c)
		var hs: PackedFloat32Array = sp.patch_rows(m.x, m.y, n - 1, GROUND_STEP, 2.0, 0, n).heights   # 2.0: height_at's own grow
		for i in hs.size():
			hs[i] = (hs[i] - PlanetTerrain.TOWN_SINK) / GROUND_STEP
		return hs
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for j in n:
		for i in n:
			var x := c.x - GROUND_HALF + i * GROUND_STEP
			var z := c.z - GROUND_HALF + j * GROUND_STEP
			heights[j * n + i] = terrain.height_at(x, z)
	return heights


static func _ball(terrain: WorldTerrain) -> PlanetSphere:
	return terrain.sphere if terrain != null else null


func _prepare_ground(id: String, at: Vector3) -> void:
	if _heights.has(id) or ground == null or ground.terrain == null:
		return
	var out := [PackedFloat32Array()]
	var terrain := ground.terrain
	var task := WorkerThreadPool.add_task(func(): out[0] = _ground_heights(terrain, at), false, "outpost ground")
	_heights[id] = { "at": at, "task": task, "out": out }


## Issue #711: how far the player is from the officer's outpost, for the pointer
## (Objective.bounty_dist); INF while no officer is out.
func _bounty_dist(p: Node3D) -> void:
	Objective.bounty_dist = INF
	if p == null or target == null or not is_instance_valid(target) or target.dead:
		return
	var o := outpost(str(target.get_meta("outpost", "")))
	if not o.is_empty():
		Objective.bounty_dist = p.global_position.distance_to(o.origin)


func _exit_tree() -> void:
	Objective.bounty_dist = INF
	for id in _heights:
		WorkerThreadPool.wait_for_task_completion(int(_heights[id].task))
	_heights.clear()


# ------------------------------------------------------------------ the refinery

## Outpost `o`'s refineries: [{ style, at (its frame, on y = 0) }], territory.json
## outposts.refinery "units", each moved by the location's "refinery_<style>" point.
## A location's "refineries" (a list of styles) keeps only those.
func refinery_units(o: Dictionary) -> Array:
	var pts: Dictionary = o.cfg.get("points", {})
	var out: Array = []
	var only = o.cfg.get("refineries")           # issue #1111: a small yard says which stand in it
	for u in QuantoniumRefinery.game_cfg().get("units", [{ "style": "globe", "at": [-8, 0, -17] }]):
		var st := str(u.get("style", "globe"))
		if only is Array and not (only as Array).has(st):
			continue
		var v := WorldGround._v3(pts.get("refinery_" + st, u.get("at", [0, 0, 0])))
		out.append({ "style": st, "at": Vector3(v.x, 0.0, v.z) })
	return out


## The refineries (QuantoniumRefinery): their hit bodies always, their looks when
## the town is dressed, each on the sand at its own spot (not level with each other),
## upright in the outpost's frame, each other's partners (one going up sets off the rest).
func _build_refinery(o: Dictionary) -> void:
	var r := QuantoniumRefinery.footprint()
	var made: Array = []
	for u in refinery_units(o):
		var at := world_point(o, u.at)
		var local := (o.xf as Transform3D).affine_inverse() * at
		var ref := QuantoniumRefinery.new()
		ref.name = "Refinery_%s_%s" % [o.id, u.style]
		ref.label = str(o.label)
		ref.host = demo
		add_child(ref)
		ref.global_transform = Transform3D((o.xf as Transform3D).basis, at)
		ref.build(str(u.style), demo._flat_mats() if demo.use_look else null,
			o.get("wall", null), o.get("red", null), _sink(o, local, r, r), "%s/%s" % [o.id, u.style])
		made.append(ref)
	for ref in made:
		ref.partners = made.filter(func(x): return x != ref)
	if not made.is_empty():
		made[0].blown.connect(func(): _toast(Territory.line("refinery_blown") % o.label))   # said once for the pair
	o["refineries"] = made


## The live refineries at outpost `o`.
func refineries(o: Dictionary) -> Array:
	return (o.get("refineries", []) as Array).filter(func(x): return is_instance_valid(x))


## A blown refinery is built again once the outposts' respawn time has passed,
## out of sight: you well away and it off your screen.
## LAN: every player well away, and a guest's town builds none of its own (the
## host's game says when, NetWorld).
func _tick_refineries(p: Node3D) -> void:
	if demo != null and bool(demo.get("lan_shared")):
		return
	var away_m := float(QuantoniumRefinery.game_cfg().get("back_away_m", 120.0))
	var spots := NetSession.players_here(p)
	for o in outposts:
		for ref in refineries(o):
			if not ref.due() or NetSession.nearest_m(o.origin, spots) < away_m or _seen(ref.global_position, ref.top()):
				continue
			ref.rebuild()


# ------------------------------------------------------------------ the look

## Issue #76: cleaner and more metallic, same footprint. Panelled dark metal walls
## (the hull shader, a little sand at the foot), steel corner posts and ribs, a
## black roof and plinth, a red band and door frame, a lit door, vents, a roof
## unit, red corner lamps and a banner. look.mast: a comms mast on the roof;
## look.tower: a lookout at one corner.
func _dress(o: Dictionary) -> void:
	var mats: LookMaterials = demo._flat_mats()
	var y0: float = (o.origin as Vector3).y
	var wall := mats._shader(LookMaterials.HULL, "outpost_wall_%s" % y0, {
		"sand_y": y0 - 3.5, "panel_size": 1.5, "marking_y": -1000.0,
		"metal": Dressing.c("outpost", "wall_metal", "#34373d"), "metal_light": Dressing.c("outpost", "wall_metal_light", "#4a4e55"), "scorch": Dressing.c("outpost", "wall_scorch", "#2f3238"),
		"sand": Dressing.c("outpost", "wall_sand", "#b89468"), "metal_scale": 0.8, "rough_add": 0.05 })
	var black := mats.flat(Dressing.c("outpost", "black", "#141416"), 0.55, 0.4)
	var red := mats.faction_flat("mark", str(o.id), 0.6, 0.2)       # issue #393: this outpost's own
	var steel := mats.flat(Dressing.c("outpost", "steel", "#5d6168"), 0.35, 0.75)
	var grille := mats.flat(Dressing.c("outpost", "grille", "#0c0c0e"), 0.7, 0.5)
	var lamp := mats.faction_glow("lamp", str(o.id))
	o["wall"] = wall                      # the refinery wears them too
	o["red"] = red
	var look: Dictionary = o.cfg.get("look", {})
	var kit: TownBuildings = null           # issue #1028: buildings with a town "look" (the far outpost's watchtowers)
	for b in o.cfg.get("buildings", []):
		var s := WorldGround._v3(b.get("size", [1, 1, 1]))
		var c := WorldGround._v3(b.get("position", [0, 0, 0]))
		if b.has("look"):
			if kit == null:
				kit = TownBuildings.new(mats, demo.look)
				kit.trim = black
			if kit.has_method("_look_" + str(b.look)):
				_dress_town_look(o, kit, b, s, c, mats, red, black)
				continue
		var hx := s.x * 0.5
		var hz := s.z * 0.5
		# On a slope the walls run down to the lowest sand under them, so no edge floats.
		var skirt := 1.0 + _sink(o, c, hx + 0.2, hz + 0.2)
		var room := OutpostRoom.is_room(b)
		# Issue #309: a control room's walls are its shell's pieces, with the doorway
		# open; the plinth and the red band go round the outside only.
		for piece in OutpostRoom.shell(b):
			var ps := WorldGround._v3(piece.get("size", [1, 1, 1]))
			var pc := WorldGround._v3(piece.get("position", [0, 0, 0]))
			var down := skirt if pc.y - c.y <= 0.001 else 0.0
			_mesh(o, LookMeshKit.box(ps + Vector3(0, down, 0)), wall, pc + Vector3(0, (ps.y - down) * 0.5, 0))
		_mesh(o, LookMeshKit.box(Vector3(s.x + 0.6, 0.35, s.z + 0.6)), black, c + Vector3(0, s.y + 0.17, 0))
		if room:
			_ring(o, c, s, 0.3, 0.5 + skirt - 1.0, 0.1 - (skirt - 1.0) * 0.5, black, OutpostRoom.door_width(b) + 0.4)
			_ring(o, c, s, 0.04, 0.3, s.y - 0.6, red)
		else:
			_mesh(o, LookMeshKit.box(Vector3(s.x + 0.3, 0.5 + skirt - 1.0, s.z + 0.3)), black, c + Vector3(0, 0.1 - (skirt - 1.0) * 0.5, 0))
			_mesh(o, LookMeshKit.box(Vector3(s.x + 0.04, 0.3, s.z + 0.04)), red, c + Vector3(0, s.y - 0.6, 0))
		# Corner posts, and steel ribs down the long sides.
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_mesh(o, LookMeshKit.box(Vector3(0.34, s.y + 0.1, 0.34)), steel, c + Vector3(hx * sx, s.y * 0.5, hz * sz))
		var ribs := maxi(1, int(s.x / 2.4))
		for i in range(1, ribs):
			var x := -hx + s.x * float(i) / float(ribs)
			for sz in [-1.0, 1.0]:
				_mesh(o, LookMeshKit.box(Vector3(0.14, s.y - 0.4, 0.1)), steel, c + Vector3(x, s.y * 0.5, (hz + 0.03) * sz))
		if room:
			# Issue #309: the doorway, open, in a red frame, a lamp over it.
			var dw := OutpostRoom.door_width(b)
			var dh := OutpostRoom.door_height(b)
			for sz: float in [-1.0, 1.0]:
				_mesh(o, LookMeshKit.box(Vector3(0.14, dh + 0.2, 0.2)), red, c + Vector3(hx + 0.02, (dh + 0.2) * 0.5, (dw * 0.5 + 0.1) * sz))
			_mesh(o, LookMeshKit.box(Vector3(0.14, 0.2, dw + 0.4)), red, c + Vector3(hx + 0.02, dh + 0.1, 0))
			_mesh(o, LookMeshKit.box(Vector3(0.22, 0.12, 0.7)), mats.glow(Dressing.c("outpost", "door_lamp", "#ffb04a")), c + Vector3(hx + 0.12, dh + 0.35, 0))
		else:
			# The door, toward the town: a red frame, a dark door with a seam, a step, a lamp over it.
			_mesh(o, LookMeshKit.box(Vector3(0.14, 2.5, 1.8)), red, c + Vector3(hx + 0.02, 1.25, 0))
			_mesh(o, LookMeshKit.box(Vector3(0.16, 2.2, 1.4)), black, c + Vector3(hx + 0.06, 1.1, 0))
			_mesh(o, LookMeshKit.box(Vector3(0.17, 2.1, 0.03)), steel, c + Vector3(hx + 0.07, 1.1, 0))
			var step := 0.18 + _sink(o, c + Vector3(hx + 0.4, 0, 0), 0.4, 1.0)
			_mesh(o, LookMeshKit.box(Vector3(0.8, step, 2.0)), steel, c + Vector3(hx + 0.4, 0.18 - step * 0.5, 0))
			_mesh(o, LookMeshKit.box(Vector3(0.22, 0.12, 0.7)), mats.glow(Dressing.c("outpost", "door_lamp", "#ffb04a")), c + Vector3(hx + 0.12, 2.75, 0))
		_mesh(o, LookMeshKit.box(Vector3(0.05, 2.6, 0.9)), red, c + Vector3(hx + 0.05, s.y - 1.7, hz - 0.9))
		# Vents: two on the back, one on each side.
		for v in [Vector3(-hx - 0.05, 1.4, -hz * 0.45), Vector3(-hx - 0.05, 1.4, hz * 0.45)]:
			_vent(o, c + v, Basis.IDENTITY, grille, steel)
		for sz in [-1.0, 1.0]:
			_vent(o, c + Vector3(-hx * 0.35, 1.9, (hz + 0.05) * sz), Basis(Vector3.UP, PI * 0.5), grille, steel)
		# Red lamps at the front corners of the roof.
		for sz in [-1.0, 1.0]:
			_mesh(o, LookMeshKit.box(Vector3(0.18, 0.18, 0.18)), lamp, c + Vector3(hx + 0.1, s.y + 0.45, (hz + 0.1) * sz))
		# A roof unit with a fan and a hatch.
		var ru := c + Vector3(hx * 0.3, s.y + 0.35, -hz * 0.35)
		_mesh(o, LookMeshKit.box(Vector3(1.4, 0.6, 1.0)), steel, ru + Vector3(0, 0.3, 0))
		_mesh(o, LookMeshKit.cyl(0.38, 0.38, 0.04, 8), grille, ru + Vector3(0, 0.62, 0))
		_mesh(o, LookMeshKit.box(Vector3(0.9, 0.12, 0.9)), black, c + Vector3(-hx * 0.4, s.y + 0.41, hz * 0.3))
		if bool(look.get("mast", false)):
			_mesh(o, LookMeshKit.cyl(0.12, 0.12, 6.0, 8), steel, c + Vector3(-s.x * 0.25, s.y + 3.0, -s.z * 0.25))
			_mesh(o, LookMeshKit.box(Vector3(1.6, 0.1, 0.1)), steel, c + Vector3(-s.x * 0.25, s.y + 5.4, -s.z * 0.25))
			_mesh(o, LookMeshKit.box(Vector3(0.25, 0.25, 0.25)), lamp, c + Vector3(-s.x * 0.25, s.y + 6.1, -s.z * 0.25))
		else:
			_mesh(o, LookMeshKit.cyl(0.04, 0.04, 1.6, 8), steel, c + Vector3(-hx + 0.5, s.y + 1.1, -hz + 0.5))
		if bool(look.get("tower", false)):
			var t := c + Vector3(-hx - 1.2, 0, hz + 1.2)
			for dx in [-1.0, 1.0]:
				for dz in [-1.0, 1.0]:
					_mesh(o, LookMeshKit.box(Vector3(0.25, 7.0, 0.25)), black, t + Vector3(dx, 3.5, dz))
			_mesh(o, LookMeshKit.box(Vector3(2.8, 0.25, 2.8)), steel, t + Vector3(0, 7.0, 0))
			_mesh(o, LookMeshKit.box(Vector3(2.8, 0.9, 0.12)), red, t + Vector3(0, 7.5, 1.35))
	if kit != null:
		var held := Node3D.new()
		held.name = "TownLook_" + str(o.id)
		held.top_level = true
		add_child(held)
		kit.flush_merged(held, o.xf)
	# The light over the door, so the outpost reads at night.
	var light := OmniLight3D.new()
	light.light_color = Dressing.c("outpost", "door_light", "#ff9a50")
	light.light_energy = 1.2
	light.omni_range = 7.0
	add_child(light)
	var b0: Dictionary = (o.cfg.get("buildings", []) as Array).front()
	var s0 := WorldGround._v3(b0.get("size", [1, 1, 1]))
	light.global_position = (o.xf as Transform3D) * (WorldGround._v3(b0.get("position", [0, 0, 0])) + Vector3(s0.x * 0.5 + 0.8, 2.6, 0))
	mats.repaint(str(o.side), str(o.id))         # issue #393: painted for whoever holds it now


## Issue #1028: an outpost building drawn as one of the town's looks (TownBuildings:
## the far outpost's two watchtowers, the port gate's towers, and its village's
## huts), facing `face`, in
## the outpost's own hull metal tinted `tint` (the volcano's basalt), not the
## town's plaster (its bands go by world height, which tilts this far round the
## ball). Its crown and a band under it wear the outpost's mark (`red`), so it
## changes colours with the outpost; "mark": false (a hut) wears none. Solid as
## every outpost building (WorldGround).
func _dress_town_look(o: Dictionary, kit: TownBuildings, b: Dictionary, s: Vector3, c: Vector3,
		mats: LookMaterials, red: Material, black: Material) -> void:
	var tint := Color(str(b.get("tint", "#34373d")))
	var y0: float = (o.origin as Vector3).y
	var wall := mats._shader(LookMaterials.HULL, "outpost_tint_%s_%s" % [tint.to_html(), y0], {
		"sand_y": y0 - 3.5, "panel_size": 1.5, "marking_y": -1000.0,
		"metal": tint, "metal_light": tint.lightened(0.14), "scorch": tint.darkened(0.3),
		"sand": tint.darkened(0.1), "metal_scale": 0.8, "rough_add": 0.05 })   # its foot's dust dark too: the hull's sand line goes by world height, tilted out here
	var face := str(b.get("face", "+x"))
	var yaw: float = { "+x": 0.0, "-x": PI, "+z": -PI * 0.5, "-z": PI * 0.5 }.get(face, 0.0)
	var along_x := face.ends_with("x")
	var lx := s.x if along_x else s.z
	var lz := s.z if along_x else s.x
	var bb: Dictionary = b.duplicate()
	bb["wall_mat"] = wall
	kit.build_at(bb, (o.xf as Transform3D) * Transform3D(Basis(Vector3.UP, yaw), c), lx, lz, s.y)
	if not bool(b.get("mark", true)):
		return                       # a villager's hut: nobody's colours
	# The mark: a band round the tower under its crown, and the crown's lip.
	_ring(o, c, Vector3(s.x * 0.97, s.y, s.z * 0.97), 0.12, 0.45, s.y - 1.6, red)
	_ring(o, c, Vector3(s.x + 0.7, s.y, s.z + 0.7), 0.06, 0.12, s.y + 0.02, red)
	_mesh(o, LookMeshKit.box(Vector3(s.x + 0.4, 0.5, s.z + 0.4)), black, c + Vector3(0, 0.15, 0))


## Issue #309: a band round a room's outside (the plinth, the red stripe) as four
## strips no deeper than its walls, so none of it shows inside; `gap` leaves the
## doorway open in the front strip.
func _ring(o: Dictionary, c: Vector3, s: Vector3, grow: float, h: float, y: float, mat: Material, gap := 0.0) -> void:
	var t := grow * 0.5 + 0.15
	var ox := s.x * 0.5 + grow * 0.5 - t * 0.5
	var oz := s.z * 0.5 + grow * 0.5 - t * 0.5
	var lz := s.z + grow - 2.0 * t
	for sz: float in [-1.0, 1.0]:
		_mesh(o, LookMeshKit.box(Vector3(s.x + grow, h, t)), mat, c + Vector3(0, y, oz * sz))
	_mesh(o, LookMeshKit.box(Vector3(t, h, lz)), mat, c + Vector3(-ox, y, 0))
	if gap <= 0.0:
		_mesh(o, LookMeshKit.box(Vector3(t, h, lz)), mat, c + Vector3(ox, y, 0))
		return
	var seg := (lz - gap) * 0.5
	for sz: float in [-1.0, 1.0]:
		_mesh(o, LookMeshKit.box(Vector3(t, h, seg)), mat, c + Vector3(ox, y, (gap + seg) * 0.5 * sz))


## How far the sand falls below the outpost's floor (local y = 0) at the corners and
## edge midpoints of a footprint centred at `c` (local), or 0.
func _sink(o: Dictionary, c: Vector3, hx: float, hz: float) -> float:
	var inv := (o.xf as Transform3D).affine_inverse()
	var low := 0.0
	for sx in [-1.0, 0.0, 1.0]:
		for sz in [-1.0, 0.0, 1.0]:
			low = minf(low, (inv * world_point(o, Vector3(c.x + hx * sx, 0, c.z + hz * sz))).y - c.y)
	return -low


## A vent grille facing out of a wall (its basis turns +X to the wall's normal).
func _vent(o: Dictionary, at: Vector3, basis: Basis, grille: Material, frame: Material) -> void:
	_mesh(o, LookMeshKit.box(Vector3(0.08, 0.6, 1.0)), frame, at, basis)
	for k in 3:
		_mesh(o, LookMeshKit.box(Vector3(0.1, 0.07, 0.86)), grille, at + basis * Vector3(0.0, -0.18 + k * 0.18, 0.0), basis)


## Issue #309: how far the sand rises above the outpost's floor (local y = 0)
## anywhere under a footprint centred at `c` (local), or 0.
func _rise(o: Dictionary, c: Vector3, hx: float, hz: float) -> float:
	var inv := (o.xf as Transform3D).affine_inverse()
	var high := 0.0
	for i in 5:
		for j in 5:
			var at := Vector3(c.x + hx * (-1.0 + 0.5 * i), 0, c.z + hz * (-1.0 + 0.5 * j))
			high = maxf(high, (inv * world_point(o, at)).y - c.y)
	return high


# ------------------------------------------------------------------ the control room (issue #309)

const FLOOR_CLEAR := 0.15          ## the room's floor over the highest sand inside (the drawn sand is a little rough)

## The outpost's control room, if its building is one (OutpostRoom): a floor
## lifted just over the highest sand inside (no dune pokes through), a ramp from
## the sand up to the doorway, and the consoles and holo table as solid shapes,
## always (cover with or without the look); with the look on, the bridge's
## finishes, screens, a holo map and a red and a blue light.
## o.room = { b: the building, lift: the floor's height, stand: where you hack (local) }.
func _build_room(o: Dictionary) -> void:
	var b := {}
	for bb in o.cfg.get("buildings", []):
		if OutpostRoom.is_room(bb):
			b = bb
			break
	if b.is_empty():
		return
	var s := WorldGround._v3(b.get("size", [1, 1, 1]))
	var c := WorldGround._v3(b.get("position", [0, 0, 0]))
	var w := OutpostRoom.wall(b)
	var lift := _rise(o, c, s.x * 0.5 - w, s.z * 0.5 - w) + FLOOR_CLEAR
	var up := Vector3(0, lift, 0)
	o["room"] = { "b": b, "lift": lift, "stand": OutpostRoom.stand(b) + up }
	var body := StaticBody3D.new()
	body.name = "Room_" + str(o.id)
	add_child(body)
	body.global_transform = o.xf
	var parts := OutpostRoom.inside(b)
	for part in parts:
		if bool(part.solid):
			_box_shape(body, part.size, Transform3D(part.basis, (part.center as Vector3) + up))
	# The floor, from the back wall out under the doorway, down past the lowest sand.
	var thick := 0.4 + lift + _sink(o, c, s.x * 0.5, s.z * 0.5)
	var fx0 := c.x - s.x * 0.5 + w
	var fx1 := c.x + s.x * 0.5
	_box_shape(body, Vector3(fx1 - fx0, thick, s.z - 2.0 * w),
		Transform3D(Basis.IDENTITY, Vector3((fx0 + fx1) * 0.5, c.y + lift - thick * 0.5, c.z)))
	var ramp := _door_ramp(o, b, lift)
	if not ramp.is_empty():
		_box_shape(body, ramp.size, ramp.xf)
	if demo.use_look:
		_room_look(o, b, parts, up, ramp)


func _box_shape(body: StaticBody3D, size: Vector3, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	cs.transform = xf
	body.add_child(cs)


## A ramp from the sand in front of the doorway up to the room's floor, so nobody
## trips on the sill: { size, xf } (local), or {} when the floor is level with the sand.
func _door_ramp(o: Dictionary, b: Dictionary, lift: float) -> Dictionary:
	var d := OutpostRoom.doorway(b)
	var run := clampf(lift * 5.0, 0.8, 2.4)
	var foot := ((o.xf as Transform3D).affine_inverse() * world_point(o, d + Vector3(run, 0, 0))).y - 0.05
	var top := d + Vector3(0, lift, 0)
	var low := Vector3(d.x + run, foot, d.z)
	if top.y - low.y < 0.06:
		return {}
	var along := (low - top).normalized()
	var n := Vector3(-along.y, along.x, 0.0)          # up, out of its top
	var thick := 0.25
	return { "size": Vector3((low - top).length(), thick, OutpostRoom.door_width(b) + 0.4),
		"xf": Transform3D(Basis(along, n, Vector3.BACK), (top + low) * 0.5 - n * thick * 0.5) }


## The room's look: every part of a finish as one mesh in the outpost's frame
## (the cruiser's shader, so the consoles, screens, floor and bulkheads are the
## bridge's), the holo table's map, the lights and the ramp.
func _room_look(o: Dictionary, b: Dictionary, parts: Array, up: Vector3, ramp: Dictionary) -> void:
	var groups := {}
	for part in parts:
		var f := str(part.finish)
		if not groups.has(f):
			groups[f] = []
		groups[f].append(part)
	for f in groups:
		var batch := PrimBatch.new()      # issue #693: nothing read back from the GPU
		for part in groups[f]:
			batch.add_box(part.size, Transform3D(part.basis, (part.center as Vector3) + up))
		var mi := MeshInstance3D.new()
		mi.name = "Room_%s_%s" % [o.id, f]
		mi.mesh = batch.commit()
		mi.material_override = _room_mat(str(f))
		if f in ["screen", "glow"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.global_transform = o.xf
		_near_only(mi)
	var s := WorldGround._v3(b.get("size", [1, 1, 1]))
	var c := WorldGround._v3(b.get("position", [0, 0, 0]))
	var holo := OutpostRoom.holo(b) + up
	var cone := CylinderMesh.new()                    # the map's light, widening up off the table
	cone.top_radius = 0.55
	cone.bottom_radius = 0.3
	cone.height = 0.7
	cone.radial_segments = 20
	cone.cap_top = false
	cone.cap_bottom = false
	var map := _mesh(o, cone, _holo_mat(), holo + Vector3(0, 1.38, 0))
	map.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_near_only(map)
	var reach := maxf(s.x, s.z) * 0.85
	for l in [[Dressing.c("outpost", "alarm_light", "#ff3a2a"), 1.8, c + up + Vector3(-s.x * 0.5 + 1.3, s.y - 1.6, 0)],
			[Dressing.c("outpost", "holo_light", "#4aa8ff"), 1.4, holo + Vector3(0, 2.2, 0)]]:
		var light := OmniLight3D.new()
		light.light_color = l[0]
		light.light_energy = l[1]
		light.omni_range = reach
		light.shadow_enabled = false
		add_child(light)
		light.global_position = (o.xf as Transform3D) * (l[2] as Vector3)
		_near_only(light)
	if not ramp.is_empty():
		var xf: Transform3D = ramp.xf
		_mesh(o, LookMeshKit.box(ramp.size), demo._flat_mats().flat(Dressing.c("outpost", "steel", "#5d6168"), 0.35, 0.75), xf.origin, xf.basis)


## The room's inside is drawn only up close (content/look/world.json
## draw_distance.room_m): its own range, so DrawDistance's size rules leave it be;
## the "draw_distance_m" meta lets Low graphics scale it with the rest.
func _near_only(n: Node3D) -> void:
	var dd: Dictionary = CoreContent.read_json(DrawDistance.LOOK_PATH).get("draw_distance", {}) if _room_draw.is_empty() else _room_draw
	_room_draw = dd
	var end := float(dd.get("room_m", 50.0))
	n.set_meta(DrawDistance.BASE, end)
	if n is Light3D:
		var l := n as Light3D
		l.distance_fade_enabled = true
		l.distance_fade_begin = end
		l.distance_fade_length = float(dd.get("light_fade_m", 20.0))
	elif n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		gi.visibility_range_end = end
		gi.visibility_range_end_margin = end * float(dd.get("fade_margin", 0.1))


func _room_mat(f: String) -> Material:
	if _room_mats.has(f):
		return _room_mats[f]
	var m: Material
	if ROOM_FINISHES.has(f):
		var sm := ShaderMaterial.new()
		sm.shader = ROOM_SHADER
		sm.set_shader_parameter("finish", ROOM_FINISHES[f])
		sm.set_shader_parameter("noise_tex", demo._flat_mats().noise)
		m = sm
	else:                                   # "glow": the ceiling's light bars
		var g := StandardMaterial3D.new()
		g.albedo_color = Dressing.c("outpost", "ceiling_glow", "#e8f6ff")
		g.emission_enabled = true
		g.emission = Dressing.c("outpost", "ceiling_glow", "#e8f6ff")
		g.emission_energy_multiplier = 3.0
		g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m = g
	_room_mats[f] = m
	return m


func _holo_mat() -> Material:
	if _room_mats.has("holo"):
		return _room_mats.holo
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.3, 0.65, 1.0, 0.14)
	_room_mats["holo"] = m
	return m


## The outpost whose hack console the player at `p` (world) stands in front of, or {}.
func console_in_reach(p: Vector3) -> Dictionary:
	for o in outposts:
		var room: Dictionary = o.get("room", {})
		if room.is_empty():
			continue
		var l: Vector3 = (o.xf as Transform3D).affine_inverse() * p - (room.stand as Vector3)
		if Vector2(l.x, l.z).length() <= Heist.reach() and absf(l.y) <= 1.6:
			return o
	return {}


## Where you stand to hack outpost `o`'s console, in the world.
func console_point(o: Dictionary) -> Vector3:
	return (o.xf as Transform3D) * (o.room.stand as Vector3)


## Issue #722: the vault door's face, where the welder's sparks land: the console
## in front of where you stand, about chest height.
func vault_point(o: Dictionary) -> Vector3:
	return (o.xf as Transform3D) * ((o.room.stand as Vector3) + Vector3(-OutpostRoom.STAND, 1.0, 0.0))


## One frame at a console: what the player at `p` holding [E] (`held`) gets. ""
## (no console in reach), "locked" (no heist here), "wiped" (this heist's console,
## hacked already), "ready", "hacking" (holding [E] to start it), "started" (held
## long enough: the hack runs and the wave is sent), "running" (it runs: you are
## within Heist.stay_m() of the console, anywhere), "broken" (you went further:
## it dropped, start it again) or "done" (it ran its time: the stash is out).
## Letting go or stepping away while starting starts that over. Being seen
## changes nothing. Issue #722: the console is the vault, breached with the plasma
## welder: without it drawn (`welder_out`) it says "no_welder" and nothing starts.
## `clicked` ([RMB] down): in reach with the welder out, the breach starts and
## goes on by itself, no [E] held, till it starts the hack or you step away.
func hack_step(dt: float, held: bool, p: Vector3, welder_out := true, clicked := false) -> String:
	if running_at != "":
		var ro := outpost(running_at)
		if not Heist.armed(running_at) or ro.is_empty():
			_stop_run()                  # the heist ended under it (downed, called off)
		elif p.distance_to(console_point(ro)) > Heist.stay_m():
			_stop_run()
			_toast(Heist.line("broken"))
			return "broken"
		else:
			running -= dt
			# Issue #883: wave 3, the speeder, with at_left_s to go (once a heist).
			if running > 0.0 and running <= float(Heist.speeder_wave_cfg().get("at_left_s", 30.0)) \
					and speeders != null and speeders.send_wave(ro) != null:
				_callout("speeder", "speeder_toast")
			return "running" if running > 0.0 else _finish(ro)
	var o := console_in_reach(p)
	if o.is_empty():
		hacking = 0.0
		hack_at = ""
		clicked_on = false
		return ""
	hack_at = str(o.id)
	if not Heist.armed(hack_at):
		hacking = 0.0
		clicked_on = false
		return "wiped" if Heist.target() == hack_at else "locked"
	if not welder_out:
		hacking = 0.0
		clicked_on = false
		return "no_welder"
	if clicked:
		clicked_on = true
	if not held and not clicked_on:
		hacking = 0.0
		return "ready"
	hacking += dt
	if hacking < Heist.hack_seconds():
		return "hacking"
	hacking = 0.0
	clicked_on = false
	if Heist.run_seconds() <= 0.0:
		return _finish(o)
	running_at = hack_at
	running = Heist.run_seconds()
	var sent := waves
	_send_wave(o)
	_toast(Heist.line("started") % [roundi(Heist.stay_m()), roundi(Heist.run_seconds())])
	if waves > sent:
		_callout("wave", "wave_toast")
	return "started"


## Issue #883: the crew partner calls a wave out loud ("wave", "speeder"); with
## them down (or none out), the heist's toast `toast_key` says it instead.
func _callout(kind: String, toast_key: String) -> void:
	var crew = demo.get("heist_crew") if demo != null else null
	if crew != null and is_instance_valid(crew) and crew.call_out(kind):
		return
	_toast(Heist.line(toast_key))


func _stop_run() -> void:
	running = -1.0
	running_at = ""


## The hack on outpost `o`'s console ran its time: the stash is out.
func _finish(o: Dictionary) -> String:
	_stop_run()
	Heist.on_hacked(str(o.id), str(o.label))
	hacks += 1
	_toast(Heist.line("hacked") % [Heist.stash_count(), str(WorldState._item(Heist.stash_item()).get("label", "")).to_lower()])
	_sync_stash()
	return "done"


func _tick_hack(dt: float, p: Node3D) -> void:
	_sync_stash()
	var gear = demo.gear
	var busy: bool = p.get("locked") == true or p.get("piloting") == true \
		or (gear != null and (not gear.focus.is_empty() or gear.menu.is_open()))
	var held := not busy and InputMap.has_action("interact") and Input.is_action_pressed("interact")
	# Issue #722: the vault is breached with the plasma welder in your hand.
	var kit = demo.get("player_kit")
	var weapons: PlayerWeapons = kit.weapons if kit != null and is_instance_valid(kit) else null
	var welder_out := weapons != null and weapons.holder.current == Welder.ITEM and weapons.holder.is_ready()
	# [RMB] at the vault breaches it too (no holding needed once it starts).
	var clicked := not busy and InputMap.has_action("alt_fire") and Input.is_action_pressed("alt_fire") \
		and not (weapons != null and weapons.wheel.is_open)
	# A started hack keeps running whatever you are doing, as long as you stay close.
	var state := "" if busy and running_at == "" else hack_step(dt, held, p.global_position, welder_out, clicked)
	if weapons != null and (state == "hacking" or _bar_up):
		weapons.welding = state == "hacking"       # sparks off the tip while you burn it open...
		var w = demo.get("welder")
		var o := outpost(hack_at) if hack_at != "" else {}
		if w != null and is_instance_valid(w):     # ...and off the vault door
			w.spark_target(vault_point(o) if not o.is_empty() else Vector3.ZERO, state == "hacking" and not o.is_empty())
	if gear == null or gear.hud == null:
		return
	var talking: bool = not gear.focus.is_empty() or gear.menu.is_open()
	match state:
		"locked", "wiped":
			gear.hud.set_prompt(Heist.line(state))
		"no_welder":
			gear.hud.set_prompt(Heist.line("draw_welder" if Welder.owned() else "need_welder"))
		"ready":
			gear.hud.set_prompt(Heist.line("ready") % roundi(Heist.hack_seconds()))
		"hacking":
			gear.hud.set_prompt(Heist.line("hacking") % int(100.0 * hacking / Heist.hack_seconds()))
		"running":
			if not talking:
				gear.hud.set_prompt(Heist.line("running") % [ceili(running), roundi(Heist.stay_m())])
	var bar := state == "hacking" or state == "running"
	if bar or _bar_up:
		var frac := -1.0
		if state == "hacking":
			frac = hacking / Heist.hack_seconds()
		elif state == "running":
			frac = 1.0 - running / maxf(0.001, Heist.run_seconds())
		gear.hud.set_progress(frac)
	_bar_up = bar


## Where the wave starts: Heist.wave_cfg() count of points, dist metres from
## outpost `o`'s console, spread over arc_deg round the door's side (+x local,
## toward the town), on the sand.
func wave_points(o: Dictionary) -> Array:
	var wc := Heist.wave_cfg()
	var n := maxi(0, int(wc.get("count", 4)))
	var dist := float(wc.get("dist", 50.0))
	var arc := deg_to_rad(float(wc.get("arc_deg", 150.0)))
	var c: Vector3 = o.room.stand if o.has("room") else Vector3.ZERO
	var out: Array = []
	for i in n:
		var a := 0.0 if n == 1 else -arc * 0.5 + arc * float(i) / float(n - 1)
		var lp := c + Vector3(cos(a), 0.0, sin(a)) * dist
		out.append(world_point(o, lp) if ground != null else (o.xf as Transform3D) * lp)
	return out


## The hack started at outpost `o`: whoever holds it sends a wave at you, once a
## heist. They run in on the outpost's alarm (home: the console, so their leash
## is the room), join its garrison, and never come back when killed. Issue #550:
## the heist book says it was sent (Heist.take_wave), so a town built again (a
## trip, a save switch, a LAN arrival) never sends a second.
func _send_wave(o: Dictionary) -> void:
	if demo == null or bool(demo.get("lan_shared")):
		return                           # a LAN guest's town: bodies are the host's (NetWorld)
	if not Heist.take_wave():
		return
	var run := int(WorldState.heist.get("run", 0))
	var id := str(o.id)
	var holder := Heist.wave_side()      # the side robbed, not whoever holds it now
	var soldier := Heist.wave_soldier(holder)
	var home := console_point(o)
	var mine: Array = []
	var pts := wave_points(o)
	for i in pts.size():
		var at: Vector3 = pts[i]
		var g: NpcBody = demo.make_soldier(soldier, at, atan2(home.x - at.x, home.z - at.z),
			"%s/heist_wave_%d" % [id, i], "npc:%s/heist_wave/%d#%d" % [id, run, i])
		if g == null:
			continue
		adopt(g, id)
		g.set_meta("heist_wave", run)
		g.post_pos = home
		mine.append(g)
	if mine.is_empty():
		return
	wave.append_array(mine)
	waves += 1
	enlist(o, holder, mine)


## Soldiers `mine` join outpost `o`'s garrison on `holder`'s side (made for them if
## it has none) and its alarm goes up at the console: a heist wave (issue #883: the
## speeder wave and the getaway chase's riders too).
func enlist(o: Dictionary, holder: String, mine: Array) -> void:
	var id := str(o.id)
	var gar = (garrisons if holder == Territory.REMNANT else folks).get(id, null)
	if gar == null:
		gar = demo.make_outpost_garrison(o, mine) if holder == Territory.REMNANT else demo.make_locals_outpost_garrison(o, mine)
		(garrisons if holder == Territory.REMNANT else folks)[id] = gar
	else:
		for g in mine:
			gar.add_member(g)
	gar.join_alarm(console_point(o), "heist")    # its own alarm: the klaxon and the toast say where


## The wave goes once you are well away from it (alive or dead), and the hack is
## not running.
func _tick_wave(p: Node3D) -> void:
	if wave.is_empty():
		return
	for g in wave.duplicate():
		if not is_instance_valid(g):
			wave.erase(g)
		elif running_at == "" and g.global_position.distance_to(p.global_position) > Territory.n("swap_dist", 110.0):
			wave.erase(g)
			_drop(g, str(g.get_meta("outpost", "")))


## The hacked console's stash lies in front of it until you take it (and is put
## back there after a load, or when you come back to the outpost).
func _sync_stash() -> void:
	var e := Heist.stash_entry()
	if _stash != null and (not is_instance_valid(_stash) or e.is_empty() or str(_stash.pickup.get("id", "")) != str(e.get("id", ""))):
		if is_instance_valid(_stash) and not WorldState.inventory.is_taken(str(_stash.pickup.get("id", ""))):
			demo.gear.pickups.erase(_stash)           # issue #310: the heist ended with it still lying there
			_stash.queue_free()
		_stash = null
	if e.is_empty() or demo == null or demo.gear == null or demo.gear.pickup_node(str(e.id)) != null:
		return
	var o := outpost(Heist.target())
	if o.is_empty() or not o.has("room"):
		return
	var at: Vector3 = (o.xf as Transform3D) * ((o.room.stand as Vector3) + Vector3(0, 0.02, 0.8))
	var n: Node3D = demo.gear.drop_item(e, at)
	if n != null:
		n.transform = Transform3D((o.xf as Transform3D).basis, at)
		_stash = n


# ------------------------------------------------------------------ props (issue #76)

const PROP_SIZE := {                ## kind -> [radius (half width), height]: crate is a box
	"crate": [0.5, 0.9], "canister": [0.28, 1.0], "drum": [0.38, 0.95],
}


## The outpost's crates, canisters and drums ("props" in its location file), each
## { kind, at (local, on the sand), yaw, lying, height, radius }; a stack is one per crate.
func props(o: Dictionary) -> Array:
	var out: Array = []
	for pr in o.cfg.get("props", []):
		var kind := str(pr.get("kind", "crate"))
		var size: Array = PROP_SIZE.get(kind, PROP_SIZE.crate)
		var lp := WorldGround._v3(pr.get("at", [0, 0, 0]))
		var at := (o.xf as Transform3D).affine_inverse() * world_point(o, lp)   # sitting on the sand
		var lying := bool(pr.get("lying", false))
		var yaw := deg_to_rad(float(pr.get("yaw", 0.0)))
		var base := 0.0
		for k in maxi(1, int(pr.get("stack", 1))):
			var shrink := 1.0 - 0.12 * k
			var h := float(size[1]) * shrink
			out.append({ "kind": kind, "at": at, "yaw": yaw + 0.35 * k, "lying": lying, "level": k,
				"radius": float(size[0]) * shrink, "height": h, "base": base })
			base += h
	return out


## The props as solid shapes (always: cover with or without the look), and their
## looks when the town is dressed.
func _build_props(o: Dictionary) -> void:
	var list := props(o)
	if list.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "Props_" + str(o.id)
	add_child(body)
	body.global_transform = o.xf
	var mats: LookMaterials = demo._flat_mats() if demo.use_look else null
	for pr in list:
		var xf := _prop_xf(pr)
		var cs := CollisionShape3D.new()
		var r: float = pr.radius
		var h: float = pr.height
		if str(pr.kind) == "crate":
			var bx := BoxShape3D.new()
			bx.size = Vector3(r * 2.0, h, r * 2.0)
			cs.shape = bx
		else:
			var cy := CylinderShape3D.new()
			cy.radius = r
			cy.height = h
			cs.shape = cy
		cs.transform = xf
		body.add_child(cs)
		if mats != null:
			_prop_look(body, pr, xf, mats)


## Where a prop's centre sits, in the outpost's frame: turned by its yaw, a lying
## one tipped onto its side, a stacked one on the one below.
func _prop_xf(pr: Dictionary) -> Transform3D:
	var b := Basis(Vector3.UP, float(pr.yaw))
	var lift: float = float(pr.base) + float(pr.height) * 0.5
	if bool(pr.lying):
		b = b * Basis(Vector3.RIGHT, PI * 0.5)
		lift = float(pr.radius)
	return Transform3D(b, (pr.at as Vector3) + Vector3(0, lift, 0))


func _prop_look(parent: Node3D, pr: Dictionary, xf: Transform3D, mats: LookMaterials) -> void:
	var r: float = pr.radius
	var h: float = pr.height
	var add := func(mesh: Mesh, mat: Material, local: Transform3D) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.transform = xf * local
		parent.add_child(mi)
	match str(pr.kind):
		"crate":
			var body_mat := mats.flat(Dressing.c("outpost", "crate_a", "#3d4046") if int(pr.level) % 2 == 0 else Dressing.c("outpost", "crate_b", "#2a2c30"), 0.5, 0.55)
			var band := mats.flat(Dressing.c("outpost", "crate_band", "#1a1a1c"), 0.6, 0.4)
			add.call(LookMeshKit.box(Vector3(r * 2.0, h, r * 2.0)), body_mat, Transform3D.IDENTITY)
			for y in [-h * 0.36, h * 0.36]:
				add.call(LookMeshKit.box(Vector3(r * 2.04, 0.08, r * 2.04)), band, Transform3D(Basis.IDENTITY, Vector3(0, y, 0)))
			add.call(LookMeshKit.box(Vector3(r * 0.9, h * 0.25, 0.02)), mats.flat(Dressing.c("outpost", "crate_mark", "#a81e1a"), 0.7), Transform3D(Basis.IDENTITY, Vector3(0, 0, r + 0.01)))
		"canister":
			var shell := mats.flat(Dressing.c("outpost", "canister", "#4f535a"), 0.35, 0.8)
			add.call(LookMeshKit.cyl(r, r, h * 0.82, 8), shell, Transform3D(Basis.IDENTITY, Vector3(0, -h * 0.05, 0)))
			add.call(LookMeshKit.cyl(r * 0.55, r * 0.55, h * 0.14, 8), mats.flat(Dressing.c("outpost", "canister_cap", "#1a1a1c"), 0.5, 0.6), Transform3D(Basis.IDENTITY, Vector3(0, h * 0.42, 0)))
			add.call(LookMeshKit.cyl(r * 1.02, r * 1.02, 0.1, 8), mats.flat(Dressing.c("outpost", "canister_band", "#c8a02a"), 0.6, 0.3), Transform3D(Basis.IDENTITY, Vector3(0, h * 0.12, 0)))
		"drum":
			add.call(LookMeshKit.cyl(r, r, h, 8), mats.flat(Dressing.c("outpost", "drum", "#202226"), 0.55, 0.5), Transform3D.IDENTITY)
			for y in [-h * 0.3, h * 0.3]:
				add.call(LookMeshKit.cyl(r * 1.03, r * 1.03, 0.06, 8), mats.flat(Dressing.c("outpost", "drum_band", "#8a1a16"), 0.6, 0.3), Transform3D(Basis.IDENTITY, Vector3(0, y, 0)))


## The outpost's ship (the location's "ship"; issue #76: the Remnant's dark
## interceptor or freighter): its model on the sand at the ship point, or a bare
## node in the greybox. The pilot makes it a berth you can fly (its own hull is
## what you bump into); boarding it sets off this outpost's alarm.
func _park_ship(o: Dictionary) -> void:
	var ship_id := str(o.cfg.get("ship", ""))
	var remnant_look := str(_cc.get_ship(ship_id).get("look", ""))
	if remnant_look == "":
		return
	o["look"] = remnant_look
	var kit := ShipKit.new()
	var look_id := kit.look_for(remnant_look, str(o.side))      # painted for whoever holds it now
	var at := point(o, "ship")
	var b: Basis = (o.xf as Transform3D).basis * Basis(Vector3.UP, PI * 0.5)
	var ship: Node3D
	if demo.use_look:
		ship = kit.build(look_id)
		add_child(ship)
		# Measured upright at the origin, then stood on the sand in the outpost's frame.
		var a := TownDecor.visual_aabb(ship)
		var lift := Vector3(-a.get_center().x, -a.position.y, -a.get_center().z)
		ship.global_transform = Transform3D(b, at + b * lift)
	else:
		ship = Node3D.new()
		add_child(ship)
		ship.global_transform = Transform3D(b, at + b * Vector3(0, 1.0, 0))
	ship.name = "Ship_" + str(o.id)
	ship.set_meta("ship_id", ship_id)
	ship.set_meta("outpost", str(o.id))
	o["ship"] = ship
	if demo.pilot != null:
		demo.pilot.add_outpost_berth(ship, ship_id, str(o.id))


func _mesh(o: Dictionary, mesh: Mesh, mat: Material, local: Vector3, basis := Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	mi.global_transform = (o.xf as Transform3D) * Transform3D(basis, local)
	return mi
