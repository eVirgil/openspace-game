class_name HeistCrew
extends Node

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
## Issue #310: who goes with you on a heist (Heist). While one is on:
##   - a crew member: the side's soldier profile (heist_crew_local / _remnant) as
##     a body in no garrison and no townsfolk, so nobody's alarm is theirs and the
##     guards' senses stay on you. They keep a few steps behind you (on the navmesh
##     where there is one, straight over open sand where there is not), catch up
##     when you run, and turn up on your trail when you leave them far behind.
##     They shoot only whoever is fighting you (DroidController.enemies(): a
##     garrison whose alarm is up, someone who shot at you), so sneaking in works
##     with them along. Barks from content/core/story/heist.json; a short AI card
##     (heist_crew_card.json) you can talk to on [E].
##   - an assassin droid lent by DroidController (lend): it follows and fights like
##     one of yours, but is not in your roster.
## Issue #883, on every heist, both crews:
##   - you climb on any speeder with a free rider seat while they are following:
##     they take the nearest free seat (SpeederNode.seat_npc) and say a "ride" bark;
##     you step off and they step off on the other side. Thrown clear when it
##     bursts, the heist goes on (the droid still follows on foot).
##   - they call the waves out loud (call_out: "wave" at the breach, "speeder" for
##     wave 3); RemnantOutposts toasts instead only while they are down.
##   - wave 3's speeder within grenade.range_m, they throw a grenade at it (once a
##     speeder): a hit (grenade.hit_chance) bursts it and "grenade_hit" is said;
##     a miss lands short or wide, said nothing.
## Killed (or knocked out), they stay down for the rest of the heist; the heist
## goes on without them. When it ends (paid, downed, called off, flasks lost) the
## crew member walks off and is gone, and the droid goes home.
##
## The headless test drives tick() with its own player node.

var demo                              ## town_demo.gd (or null in a test)
var player: Node3D
var gear: GearController
var body: NpcBody                     ## the crew member, while one is out
var spot: TalkSpot
var host
var fights := 0                       ## shots fired at enemies, for tests and traces
var _run := -1                        ## the heist run the crew is out for
var _leaving := 0.0                   ## > 0: walking off, seconds left before they go
var _leave_to := Vector3.INF
var _burst := 0.0
var _rest := 0.0
var _bark_cd := 0.0
var _foe: Node3D
var _free_walk_left := 0.0
var _fails_seen := 0
var _was_hacked := false
var seat: SpeederNode                 ## issue #883: the speeder they ride with you on, or null
var rides := 0                        ## times they climbed on (tests, traces)
var grenades := 0                     ## grenades thrown at speeder waves (tests, traces)
var last_grenade: Grenade
var force_hit := -1                   ## tests: 1 every grenade hits, 0 every one misses, -1 the roll
var _grenaded: Array = []             ## the speeders a grenade went at already
var _rng := RandomNumberGenerator.new()


func setup(p_demo, p_player: Node3D, p_gear: GearController) -> void:
	demo = p_demo
	player = p_player
	gear = p_gear
	name = "HeistCrew"
	if demo != null and demo.get("pilot") != null:
		demo.pilot.woke.connect(_on_woke)


func attach_host(h) -> void:
	host = h


func c(key: String, fallback: float) -> float:
	return float(Heist.crew_cfg().get(key, fallback))


func _bark(kind: String) -> bool:
	var lines: Array = Heist.crew_cfg().get("barks", {}).get(kind, [])
	if not alive() or lines.is_empty():
		return false
	last_bark = str(lines[randi() % lines.size()])
	body.say(last_bark, 3.0)
	return true


var last_bark := ""                   ## what they said last (tests)


func alive() -> bool:
	return body != null and is_instance_valid(body) and not body.dead


## Issue #883: a wave called out loud ("wave", "speeder"). False when nobody is
## there to say it (down, or no crew out): the caller toasts instead.
func call_out(kind: String) -> bool:
	return Heist.on() and _bark(kind)


func _toast(text: String) -> void:
	if text != "" and gear != null and gear.hud != null:
		gear.hud.toast(text, 5.0)


## You woke up after being downed: the heist is off, or (issue #550) another
## player's heist goes on without you.
func _on_woke() -> void:
	if Heist.on_downed():
		_toast(Heist.line("downed"))
	elif Heist.on():
		_toast(Heist.line("downed_shared"))


func _physics_process(dt: float) -> void:
	tick(dt)


## One frame: the crew follow the heist's state.
func tick(dt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if Heist.on() and Heist.check_lost():
		_toast(Heist.line("lost"))
	if not Heist.on():
		_dismiss(dt)
		return
	var run := int(WorldState.heist.get("run", 0))
	if run != _run:
		_run = run
		_leaving = 0.0
		_was_hacked = false
	if _ride_along():
		return                          # aboard with you: the speeder carries them
	if bool(player.get("piloting")):
		return                          # they wait while you fly; they catch up on landing
	_sync_droid()
	if body == null and not bool(WorldState.heist.get("crew_down", false)):
		_spawn()
	if body != null and is_instance_valid(body) and not body.dead:
		_tick_grenade()
		_drive(dt)
		if Heist.hacked() and not _was_hacked:
			_bark("hacked")
	_was_hacked = Heist.hacked()


# ------------------------------------------------------------------ riding along (issue #883)

## Climb on with you, ride, get off when you do. True while they are aboard.
func _ride_along() -> bool:
	var veh = player.get("vehicle")
	var on_speeder: bool = player.get("piloting") == true and veh is SpeederNode and is_instance_valid(veh)
	if seat != null:
		if not is_instance_valid(seat) or not alive() or not seat.npc_seats.values().has(body):
			seat = null                 # thrown clear (it burst) or shot off: on foot again
		elif not on_speeder or veh != seat:
			seat.step_off(body, true)   # you got off on the left: they get off on the right
			seat = null
			return false
		else:
			return true
	if on_speeder and alive() and body.global_position.distance_to(player.global_position) <= c("board_m", 15.0):
		var free: Array = (veh as SpeederNode).free_rider_seats(body.global_position)
		if not free.is_empty() and (veh as SpeederNode).seat_npc(body, str(free[0])):
			seat = veh
			rides += 1
			_bark("ride")
			return true
	return false


# ------------------------------------------------------------------ the grenade (issue #883)

## Wave 3's speeder coming in within range: one grenade at it.
func _tick_grenade() -> void:
	var ro = demo.get("outposts") if demo != null else null
	if ro == null or ro.get("speeders") == null:
		return
	var sp: SpeederNode = ro.speeders.incoming()
	if sp == null or _grenaded.has(sp):
		return
	if body.global_position.distance_to(sp.model.position) <= float(Heist.grenade_cfg().get("range_m", 60.0)):
		throw_grenade(sp)


## Throw at speeder `sp`: the roll decides (force_hit in tests). A hit lands on it
## and bursts it; a miss lands miss_m short or wide. Returns the grenade (null
## with nobody to throw it).
func throw_grenade(sp: SpeederNode) -> Grenade:
	if not alive() or sp == null:
		return null
	_grenaded.append(sp)
	var gc := Heist.grenade_cfg()
	var hit := (force_hit == 1) if force_hit >= 0 else _rng.randf() < float(gc.get("hit_chance", 0.4))
	var cfg := CoreContent.read_json(Grenade.CFG_PATH)
	var up := sp.model.up()
	var hand := body.global_position + up * 1.7
	var span: Array = gc.get("flight_s", [0.9, 1.6])
	var t := lerpf(float(span[0]), float(span[1]), clampf(hand.distance_to(sp.model.position) / maxf(float(gc.get("throw_m", 45.0)), 1.0), 0.0, 1.0))
	var land := sp.model.position + sp.model.forward() * sp.model.speed * t
	if not hit:
		var miss: Array = gc.get("miss_m", [8.0, 14.0])
		var off := sp.model.forward().rotated(up, _rng.randf_range(-PI * 0.6, PI * 0.6))
		land = sp.model.position + off * -_rng.randf_range(float(miss[0]), float(miss[1]))
	var g := float(cfg.get("gravity", 20.0))
	var launch := (land - hand) / t + up * (0.5 * g * t)
	var gr := Grenade.new()
	gr.setup(cfg, hand, launch, body)
	gr.player = player
	gr.is_target = func(_c): return false            # it bursts where it lands, on its fuse
	gr.fuse_left = t
	gr.burst.connect(func(_at, _hurt): _grenade_landed(hit, sp))
	var host: Node = demo if demo != null and demo is Node else get_parent()
	if host != null and host.is_inside_tree():
		gr.host = host
		host.add_child(gr)
		gr.global_position = hand
	grenades += 1
	last_grenade = gr
	_bark("grenade")
	return gr


func _grenade_landed(hit: bool, sp: SpeederNode) -> void:
	if not hit:
		return
	var ro = demo.get("outposts") if demo != null else null
	if ro != null and ro.get("speeders") != null and ro.speeders.incoming() == sp:
		ro.speeders.burst_wave()
	elif is_instance_valid(sp) and sp.model.alive():
		sp.apply_damage(float(sp.model.hp) + 1.0)
	_bark("grenade_hit")


# ------------------------------------------------------------------ the droid

func _sync_droid() -> void:
	var dc = demo.get("droids") if demo != null else null
	if dc == null:
		return
	if dc.lent_down:
		WorldState.heist["droid_down"] = true
	if bool(WorldState.heist.get("droid_down", false)):
		return
	var side: Dictionary = Heist.crew_cfg().get(Heist.side(), {})
	dc.lend("assassin", str(side.get("droid", "white")))


# ------------------------------------------------------------------ the crew member

func _spawn() -> void:
	if demo == null or not demo.has_method("make_npc"):
		return
	var side: Dictionary = Heist.crew_cfg().get(Heist.side(), {})
	var soldier: Dictionary = demo._content().get_soldier(str(side.get("soldier", "heist_crew_local")))
	if soldier.is_empty():
		return
	var at := _behind(c("follow", 3.0))
	var key := "npc:heist_crew/%d" % _run
	body = demo.make_npc(soldier, at, player.rotation.y, "heist_crew", key)
	if body == null:
		return
	body.set_meta("heist_crew", true)
	body.died.connect(_on_died)
	if str(WorldState.heist.get("crew", "")) == "":
		WorldState.heist["crew"] = body.display_name if body.display_name != "" else "your crew"
		_toast(Heist.line("joined") % Heist.crew_name())
		_bark("start")
	_add_spot()


func _on_died() -> void:
	WorldState.heist["crew_down"] = true
	_toast(Heist.line("crew_down") % Heist.crew_name())
	_drop_spot()


const BLOCK_PROBE_H := 0.5           ## the wall check runs this high off the ground (m), as the droids'


## A point `back` metres behind you, on the sand. You face +Z (CharacterBody
## walks along its basis.z), so behind is -Z: the old -basis.z put the crew
## member in front of you, behind the bar where Oda stands. Pulled in short of
## a wall between you and the point (a ray at knee height), so they never turn
## up on the far side of a wall or a counter.
func _behind(back: float) -> Vector3:
	var fwd := player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.BACK
	var from: Vector3 = player.global_position
	var at: Vector3 = from - fwd.normalized() * back
	if player.is_inside_tree():
		var lift := Vector3(0, BLOCK_PROBE_H, 0)
		var q := PhysicsRayQueryParameters3D.create(from + lift, at + lift, 1)
		if player is CollisionObject3D:
			q.exclude = [player.get_rid()]
		var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.7:
			var dir := (at - from).normalized()
			at = (hit.position as Vector3) - lift - dir * 0.6
	return at + Vector3(0, 0.3, 0)


## Follow, or fight whoever is fighting you.
func _drive(dt: float) -> void:
	_bark_cd -= dt
	var d := body.global_position.distance_to(player.global_position)
	if d > c("rejoin", 45.0):
		body.global_position = _behind(c("follow", 3.0) + 2.0)      # left far behind: on your trail
		body.stop()
		return
	_walk_mode(dt)
	_foe = _enemy()
	if _foe != null:
		_fight(dt)
		if d > c("catch_up", 9.0):
			body.go_to(_behind(c("follow", 3.0)), true)
		else:
			body.stop()
		return
	body.aim_point = Vector3.INF
	body.hold_fire(dt)
	body.clear_face()
	if d > c("follow", 3.0) + 1.0:
		body.go_to(_behind(c("follow", 3.0)), d > c("catch_up", 9.0))
	elif body.command.go_to != Vector3.INF:
		body.stop()


## The navmesh where it has a path, straight over the sand where it does not
## (the desert between the town and the outposts has none).
func _walk_mode(dt: float) -> void:
	if demo == null:
		return
	if _free_walk_left > 0.0:
		_free_walk_left -= dt
		if _free_walk_left <= 0.0:
			body.nav = demo.nav
			body.free_walk = false
			_fails_seen = body.path_failures
		return
	if body.path_failures > _fails_seen:
		_fails_seen = body.path_failures
		body.nav = null
		body.free_walk = true
		_free_walk_left = 3.0


## The nearest one fighting you, in range with a clear line, or null.
func _enemy() -> Node3D:
	var dc = demo.get("droids") if demo != null else null
	if dc == null:
		return null
	var best: Node3D = null
	var best_d := c("range", 35.0)
	for e in dc.enemies():
		if not is_instance_valid(e) or e == body:
			continue
		var dd: float = body.global_position.distance_to(e.global_position)
		if dd < best_d and _clear(e):
			best = e
			best_d = dd
	return best


func _clear(e: Node3D) -> bool:
	if not body.is_inside_tree():
		return true
	var to := _chest(e)
	var q := PhysicsRayQueryParameters3D.create(body.eye_position(), to)
	q.exclude = [body.get_rid(), player.get_rid()] if player is CollisionObject3D else [body.get_rid()]
	var hit := body.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return true
	var col: Object = hit.collider
	return col == e or (col is Node and (e.is_ancestor_of(col) or (col as Node).is_ancestor_of(e)))


func _chest(e: Node3D) -> Vector3:
	if e.has_method("center"):
		return e.center()
	if e.has_method("eye_position"):
		return e.eye_position() - Vector3(0, 0.3, 0)
	return e.global_position + Vector3(0, 1.2, 0)


## Bursts at the foe's chest once the rifle is up.
func _fight(dt: float) -> void:
	var at := _chest(_foe)
	body.face_point(at)
	body.aim_point = at
	if _bark_cd <= 0.0:
		_bark("fight")
		_bark_cd = c("bark_s", 7.0)
	if _rest > 0.0:
		_rest -= dt
		body.hold_fire(dt)
		return
	_burst += dt
	if _burst >= c("burst_s", 1.2):
		_burst = 0.0
		_rest = c("rest_s", 0.9)
	if body.carry.on_target():
		if body.fire_at(at, dt):
			fights += 1
	else:
		body.hold_fire(dt)


# ------------------------------------------------------------------ talk

func _add_spot() -> void:
	if host == null or body == null:
		return
	var card := NpcBrain._read(str(Heist.crew_cfg().get("card", "res://content/core/npcs/heist_crew_card.json")))
	card["name"] = Heist.crew_name()
	var brain := NpcBrain.new(null, card)
	brain.extra_brief = _brief
	spot = TalkSpot.new(brain, body, body.global_position)
	spot.radius = 2.2
	spot.face_height = 1.6
	host.add_spot(spot)


func _drop_spot() -> void:
	if host != null and spot != null:
		if host.active == spot:
			host.end_talk()
		host.spots.erase(spot)
	spot = null


## What the crew member knows: whose side, the outpost, who holds it, how many guards.
func _brief() -> Array:
	var id := Heist.target()
	var holder := Territory.owner(id)
	var guards := 0
	var ro = demo.get("outposts") if demo != null else null
	if ro != null:
		var o: Dictionary = ro.outpost(id)
		if not o.is_empty():
			guards = ro.people(o, holder).filter(func(g): return not g.dead).size()
	var mine := "the locals (the port's own people)" if Heist.side() == "locals" else "the Remnant (the old empire's army)"
	var them := "the Remnant" if holder == Territory.REMNANT else "the locals"
	var stage := "the flasks are in hand; now get them home" if Heist.holding() else \
		("the console is hacked; the stash lies in front of it" if Heist.hacked() else "you have not got in yet")
	return ["THE JOB: you work for %s. The target is the control room at %s, held by %s with %d guards there. Status: %s. Your cut is %d%% of the pay." % [
		mine, Story.outpost_label(id), them, guards, stage, roundi(Heist.cut() * 100.0)]]


# ------------------------------------------------------------------ the end

## The heist is over: the crew member walks off and is gone; the droid goes home.
func _dismiss(dt: float) -> void:
	if seat != null:
		if is_instance_valid(seat) and alive() and seat.npc_seats.values().has(body):
			seat.step_off(body, true)
		seat = null
	var dc = demo.get("droids") if demo != null else null
	if dc != null and not dc.lent.is_empty():
		dc.give_back()
	if body == null:
		return
	if not is_instance_valid(body):
		body = null
		return
	if _leaving <= 0.0 and not body.dead:
		_drop_spot()
		_leaving = c("leave_s", 8.0)
		if str(WorldState.heist.get("ended", "")) == "paid":
			_bark("paid")
		var away: Vector3 = body.global_position - player.global_position
		away.y = 0.0
		_leave_to = body.global_position + (away.normalized() if away.length() > 0.1 else Vector3.BACK) * 40.0
		body.go_to(_leave_to)
		return
	_leaving -= dt
	if _leaving <= 0.0 or body.dead:
		_drop_spot()
		body.queue_free()
		body = null
		_leaving = 0.0


func _process(_dt: float) -> void:
	if spot != null and body != null and is_instance_valid(body):
		spot.stand = body.global_position
