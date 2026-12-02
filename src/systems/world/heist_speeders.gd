class_name HeistSpeeders
extends Node3D
## Issue #883: the heist's two speeders, run by RemnantOutposts (its child).
##
##   wave 3      send_wave(): with Heist.speeder_wave_cfg().at_left_s left on the
##               breach, a speeder of the side being robbed (its paint) spawns
##               `dist` metres out on the outpost door's side, out of sight, with
##               `count` of the wave's soldier aboard (driver and riders). It comes
##               in at full boost (SpeederBrain PARK), stops within park_m of the
##               door and all of them step off and fight, in the outpost's
##               garrison like wave 2. Once a heist (Heist.take_speeder_wave).
##   the getaway once the vault is breached and you ride a speeder more than
##               getaway.start_m from the outpost, a speeder of the robbed side
##               with a driver and a gunner spawns spawn_m behind you, out of sight,
##               and comes after you: SpeederBrain HARASS (ram, tail and fire, pass,
##               drop back). A ram is a bump to your speeder; its lasers stray
##               (the skill's aim_error_deg). The gate chase's rules (GateChase):
##               once it has closed in, more than escape_m away for give_up_s and it gives up and drives
##               off; get off and it pulls up within pull_up_m and both step off to
##               fight, its speeder left empty and rideable (a loose speeder); burst,
##               they are thrown clear and fight on. Once a heist (Heist.take_chase).
##
## Both drivers go round the outpost's walls and props by its walking paths
## (SpeederNode.nav_route) when they can not see where they are going; a pull-up
## that takes more than pull_up_max_s ends where the speeder is.
##
## The crew partner calls the speeder out and grenades it (HeistCrew). The
## headless test drives tick() and the public calls directly.

enum Chase { NONE, CHASE, PULL_UP, GIVE_UP }

var ro                                ## RemnantOutposts
var demo
var ground: WorldGround
var wave_speeder: SpeederNode         ## wave 3, while it is out
var wave_riders: Array = []           ## its soldiers (NpcBody)
var wave_outpost := ""
var wave_parked := false              ## they are off and fighting
var chaser: SpeederNode               ## the getaway chaser, while it is out
var chase_riders: Array = []
var chase := Chase.NONE
var chases := 0                       ## getaway chases started (tests, traces)
var escapes := 0
var bumps := 0                        ## rams landed on you
var waves_sent := 0
var _far_t := 0.0
var _closed := false                  ## the chaser got within escape_m once (it starts further out)
var _gone_t := 0.0
var _pull_t := 0.0                    ## seconds into this pull-up


func setup(outposts) -> void:
	ro = outposts
	demo = outposts.demo
	ground = outposts.ground
	name = "HeistSpeeders"


# ------------------------------------------------------------------ wave 3

## Wave 3 at outpost `o`: once a heist. Returns the speeder, or null.
func send_wave(o: Dictionary) -> SpeederNode:
	if demo == null or bool(demo.get("lan_shared")) or not Heist.take_speeder_wave():
		return null
	var wc := Heist.speeder_wave_cfg()
	var side := Heist.wave_side()
	var start: Vector3 = ro.world_point(o, (o.room.stand as Vector3) + Vector3(float(wc.get("dist", 500.0)), 0.0, 0.0)) \
		if o.has("room") else (o.xf as Transform3D) * Vector3(float(wc.get("dist", 500.0)), 0, 0)
	var door := door_spot(o)
	var sp := _speeder(str(wc.get("paint", {}).get(side, "remnant")), start, door)
	var soldier := Heist.wave_soldier(side)
	var run := int(WorldState.heist.get("run", 0))
	var seats := ["driver"] + sp.seat_names().filter(func(sn): return str(sn) != "driver")
	var mine: Array = []
	for i in mini(int(wc.get("count", 4)), seats.size()):
		var g: NpcBody = demo.make_soldier(soldier, start, 0.0,
			"%s/heist_speeder_%d" % [str(o.id), i], "npc:%s/heist_speeder/%d#%d" % [str(o.id), run, i])
		if g == null:
			continue
		ro.adopt(g, str(o.id))
		g.set_meta("heist_wave", run)
		g.post_pos = door
		sp.seat_npc(g, str(seats[i]))
		mine.append(g)
	if not sp.npc_driven():
		for g in mine:
			g.queue_free()
		sp.queue_free()
		return null
	wave_speeder = sp
	wave_riders = mine
	wave_outpost = str(o.id)
	wave_parked = false
	sp.brain = SpeederBrain.new(sp.model, str(wc.get("skill", "chaser")), 883)
	sp.brain.may_boost = true
	sp.brain.route = sp.nav_route
	sp.brain.park(door, sp.model.yaw)
	sp.destroyed.connect(_on_wave_burst)
	ro.enlist(o, side, mine)
	waves_sent += 1
	return sp


## Where wave 3 stops: just outside outpost `o`'s door, on the sand.
func door_spot(o: Dictionary) -> Vector3:
	var park := float(Heist.speeder_wave_cfg().get("park_m", 8.0))
	if not o.has("room"):
		return (o.xf as Transform3D) * Vector3(park, 0, 0)
	var d: Vector3 = OutpostRoom.doorway(o.room.b) + Vector3(park, 0.0, 0.0)
	return ro.world_point(o, d) if ground != null else (o.xf as Transform3D) * d


func _tick_wave() -> void:
	if wave_speeder == null or not is_instance_valid(wave_speeder) or wave_parked:
		return
	var brain: SpeederBrain = wave_speeder.brain
	var near := brain != null and brain.park_at != Vector3.INF \
		and wave_speeder.model.position.distance_to(brain.park_at) <= float(Heist.speeder_wave_cfg().get("park_m", 8.0)) + 2.0 \
		and absf(wave_speeder.model.speed) < 3.0
	if brain == null or brain.done or near or not wave_speeder.npc_driven():
		_wave_off()


## Wave 3 is in: everyone steps off and fights.
func _wave_off() -> void:
	wave_parked = true
	if wave_speeder != null and is_instance_valid(wave_speeder):
		wave_speeder.step_off()
		wave_speeder.brain = null
	for g in wave_riders:
		if is_instance_valid(g) and not g.dead:
			g.post_pos = g.global_position
	ro.wave.append_array(wave_riders.filter(func(g): return is_instance_valid(g)))


func _on_wave_burst(_at: Vector3) -> void:
	wave_speeder = null
	if not wave_parked:
		wave_parked = true
		ro.wave.append_array(wave_riders.filter(func(g): return is_instance_valid(g)))


## Wave 3, still riding in (for the crew's grenade): the speeder, or null.
func incoming() -> SpeederNode:
	if wave_parked or wave_speeder == null or not is_instance_valid(wave_speeder) or not wave_speeder.model.alive():
		return null
	return wave_speeder


## A grenade landed on wave 3: it bursts (its riders thrown clear, hurt).
func burst_wave() -> bool:
	var sp := incoming()
	if sp == null:
		return false
	sp.apply_damage(float(sp.model.hp) + 1.0)
	return true


# ------------------------------------------------------------------ the getaway

func _tick_getaway(dt: float, p: Node3D) -> void:
	var veh = p.get("vehicle")
	var riding: bool = p.get("piloting") == true and is_instance_valid(veh) and veh is SpeederNode
	match chase:
		Chase.NONE:
			if riding and _getaway_due(p):
				_start_chase(p)
		Chase.CHASE:
			_tick_chase(dt, p, riding)
		Chase.PULL_UP:
			if chaser == null or not is_instance_valid(chaser) or chaser.brain == null:
				chase = Chase.GIVE_UP
			elif riding:
				chase = Chase.CHASE
				chaser.brain.harass()
			else:
				_pull_t += dt
				if chaser.brain.done or _pull_t >= _g("pull_up_max_s", 6.0) \
						or chaser.model.position.distance_to(p.global_position) <= _g("pull_up_m", 18.0) + 4.0:
					_riders_off()          # there, or as near as it gets
					chase = Chase.GIVE_UP
		Chase.GIVE_UP:
			_tick_gone(dt, p)


## The vault is breached, the heist is on and you ride a speeder more than
## start_m from the outpost, and no getaway chase has run yet this heist.
func _getaway_due(p: Node3D) -> bool:
	if not Heist.on() or not Heist.hacked() or Heist.chased() or bool(demo.get("lan_shared")):
		return false
	var o: Dictionary = ro.outpost(Heist.target())
	if o.is_empty():
		return false
	return p.global_position.distance_to(ro.console_point(o)) > _g("start_m", 150.0)


func _start_chase(p: Node3D) -> SpeederNode:
	if not Heist.take_chase():
		return null
	var mine: SpeederNode = p.get("vehicle")
	var side := Heist.wave_side()
	var back := -mine.model.forward()
	var at: Vector3 = mine.model.position + back * _g("spawn_m", 500.0)
	if ground != null:
		at = ground.surface_below(at + mine.model.up() * 80.0)
	var sp := _speeder(str(Heist.getaway_cfg().get("paint", {}).get(side, "remnant")), at, mine.model.position)
	var ids: Array = Heist.getaway_cfg().get("riders", {}).get(side, ["yard_trooper", "yard_trooper"])
	var run := int(WorldState.heist.get("run", 0))
	var seats := ["driver", "rider"]
	var crew: Array = []
	for i in mini(ids.size(), 2):
		var g: NpcBody = demo.make_soldier(str(ids[i]), at, 0.0,
			"heist_getaway_%d" % i, "npc:heist_getaway/%d#%d" % [run, i])
		if g == null:
			continue
		g.set_meta("heist_wave", run)
		sp.seat_npc(g, seats[i])
		crew.append(g)
	if not sp.npc_driven():
		for g in crew:
			g.queue_free()
		sp.queue_free()
		return null
	var o: Dictionary = ro.outpost(Heist.target())
	if not o.is_empty():
		ro.enlist(o, side, crew)
	chaser = sp
	chase_riders = crew
	var skill := str(Heist.getaway_cfg().get("skill", "getaway"))
	sp.brain = SpeederBrain.new(sp.model, skill, 8830)
	sp.aim_error_deg = SpeederBrain.skill_block(skill).get("aim_error_deg", 6.0)
	sp.brain.route = sp.nav_route
	sp.brain.harass()
	sp.destroyed.connect(_on_chaser_burst)
	chase = Chase.CHASE
	chases += 1
	_far_t = 0.0
	_closed = false
	_toast(Heist.line("getaway_chase"))
	return sp


func _tick_chase(dt: float, p: Node3D, riding: bool) -> void:
	if chaser == null or not is_instance_valid(chaser) or not chaser.npc_driven():
		chase = Chase.GIVE_UP
		return
	var target: Vector3 = p.global_position
	var vel := Vector3.ZERO
	if riding:
		var v: SpeederNode = p.get("vehicle")
		target = v.model.position
		vel = v.model.forward() * v.model.speed
	chaser.brain.target_pos = target
	chaser.brain.target_vel = vel           # HARASS fires only from behind (its tail phases)
	if riding and chaser.brain.rammed_now:
		var block := SpeederBrain.skill_block(str(Heist.getaway_cfg().get("skill", "getaway")))
		(p.get("vehicle") as SpeederNode).bump(float(block.get("ram_slow", 0.55)), float(block.get("ram_damage", 8.0)))
		bumps += 1
	if not riding:
		# You got off: pull up near you, then they get off and fight on foot.
		chaser.brain.shoot_at = Vector3.INF
		chaser.brain.park(chaser.pull_up_spot(target, _g("pull_up_m", 18.0)), chaser.model.yaw)
		chase = Chase.PULL_UP
		_pull_t = 0.0
		return
	var d := chaser.model.position.distance_to(target)
	if d <= _g("escape_m", 260.0):
		_closed = true
	if _closed and d > _g("escape_m", 260.0):
		_far_t += dt
		if _far_t >= _g("give_up_s", 5.0):
			_give_up(p)
	else:
		_far_t = 0.0


## You outran them: they give up and drive off (away from you, then gone).
func _give_up(p: Node3D) -> void:
	escapes += 1
	chase = Chase.GIVE_UP
	_gone_t = 0.0
	chaser.brain.target_pos = p.global_position
	chaser.brain.shoot_at = Vector3.INF
	chaser.brain.pace = 0.7
	chaser.brain.flee()
	_toast(Heist.line("getaway_gave_up"))


## Off on foot, they fight in the outpost's garrison; their speeder stays, empty
## and rideable (a loose speeder: not yours, not saved).
func _riders_off() -> void:
	if chaser == null or not is_instance_valid(chaser):
		return
	chaser.step_off()
	chaser.brain = null
	chaser.aim_error_deg = 0.0
	chaser.set_meta("loose", true)
	for g in chase_riders:
		if is_instance_valid(g) and not g.dead:
			g.post_pos = g.global_position
	chaser = null


## Given up or done: a fleeing chaser is gone once it is far out of sight, and the
## riders go once the heist is over and you are well away.
func _tick_gone(dt: float, p: Node3D) -> void:
	_gone_t += dt
	if chaser != null and is_instance_valid(chaser) and chaser.npc_driven() \
			and chaser.model.position.distance_to(p.global_position) > _g("spawn_m", 500.0) * 1.4:
		for g in chase_riders:
			if is_instance_valid(g):
				g.queue_free()
		chase_riders.clear()
		chaser.queue_free()
		chaser = null


func _on_chaser_burst(_at: Vector3) -> void:
	chaser = null
	if chase == Chase.CHASE or chase == Chase.PULL_UP:
		chase = Chase.GIVE_UP


# ------------------------------------------------------------------ frame

func tick(dt: float, p: Node3D) -> void:
	if p == null:
		return
	_tick_wave()
	_tick_getaway(dt, p)


func _speeder(paint: String, at: Vector3, face: Vector3) -> SpeederNode:
	var sp := SpeederNode.new()
	sp.setup(demo, ground, {}, true, paint)
	add_child(sp)
	var to := face - at
	sp.place(at, atan2(-to.x, -to.z))      # the hover faces (-sin yaw, -cos yaw)
	return sp


func _g(key: String, fallback: float) -> float:
	return float(Heist.getaway_cfg().get(key, fallback))


func _toast(text: String) -> void:
	var g = demo.get("gear") if demo != null else null
	if text != "" and g != null and g.hud != null:
		g.hud.toast(text, 4.0)
