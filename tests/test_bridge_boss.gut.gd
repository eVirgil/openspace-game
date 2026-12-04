extends GutTest
## Issue #902: the bridge fight on the red cruiser over the red port. Its general
## is a warlord (soldiers/red_warlord.json) whose "phases" the bridge's BossFight
## runs: the duel, the call (the door opens, a wave runs in), the lockdown (the
## shutters drop, the lights go red, a shield that only the two banks in the pits
## take down). Downed, the fight starts again; the warlord dead, the cruiser is
## taken and the purse paid on top. Without the boarding codes (issue #901's last
## heist) Z will not dock you.

const TownDemo := preload("res://scenes/town_demo.gd")
const CODES := "red_cruiser_codes"

var _sphere_before: PlanetSphere


func before_each() -> void:
	WorldState.reset()
	WorldState.mode = WorldState.FREEPLAY
	WorldState.story = { "chapter": "free", "told": true }
	_sphere_before = PlanetSphere.current


func after_each() -> void:
	PlanetSphere.current = _sphere_before
	GameFlow.reset()
	WorldState.reset()


func _port():
	GameFlow.reset()
	GameFlow.resumed = true
	GameFlow.planet_id = "port_red"
	GameFlow.change_scene = func(_p: String) -> void: pass
	var t = TownDemo.new()
	t.use_look = false
	t.npc_brains = false
	add_child_autofree(t)
	for i in 240:
		var c = t.get("cruiser")
		if c != null and is_instance_valid(c) and c.is_processing():
			return t
		await wait_physics_frames(1)
	return t


## The crew aboard, built now (the cruiser builds a body a frame once you are near).
func _woke(c) -> void:
	c._wake()
	while not c._queue.is_empty():
		(c._queue.pop_front() as Callable).call()


func _bridge(c) -> Vector3:
	return c.to_world(Vector3(0, CruiserHull.BRIDGE_Y + 0.1, 250))


func _hurt_to(g: NpcBody, frac: float) -> void:
	var to := int(ceil(frac * g.health.max_hp))
	g.apply_damage_from(float(g.health.hp - to), null)


func _cut(f: BossFight, i: int) -> String:
	var state := ""
	for k in 80:
		state = f.step(0.1, f.console_point(i), true)
		if state in ["cut", "broken"]:
			break
	return state


func test_the_bay_stays_shut_without_the_boarding_codes() -> void:
	var t = await _port()
	var c = t.get("cruiser")
	assert_not_null(c, "the red cruiser hangs over the red port")
	if c == null:
		return
	assert_eq(c.cfg_id, "red_cruiser")
	var near: Vector3 = c.frame * Vector3(400, 0, 0)
	assert_true(c.in_dock_reach(near), "within Z's reach")
	assert_false(c.can_dock(near), "no codes: Z will not take you in")
	assert_true(Objective.other_cruiser().get("text", "").contains("fixer"), "the pointer says where the codes are")
	WorldState.set_flag(CODES)
	assert_true(c.can_dock(near), "with the codes it lets you in")
	assert_eq(Objective.other_cruiser().get("target", ""), "cruiser:bay", "and points at its bay")


func test_the_warlord_fights_in_phases_and_the_bridge_changes() -> void:
	WorldState.set_flag(CODES)
	var t = await _port()
	var c = t.get("cruiser")
	assert_not_null(c)
	if c == null:
		return
	_woke(c)
	var g: NpcBody = c.general
	assert_not_null(g, "the warlord is aboard")
	if g == null:
		return
	assert_eq(str(g.profile.get("id", "")), "red_warlord")
	assert_true(g.display_name.contains("Warlord"), "a warlord's title (%s)" % g.display_name)
	var f: BossFight = c.fight
	assert_not_null(f, "the bridge has its fight")
	if f == null:
		return
	assert_eq(f.step(0.1, c.to_world(Vector3(0, CruiserHull.DECK_Y + 0.1, 0)), false), "", "nothing in the bay")
	assert_false(f.started)
	f.step(0.1, _bridge(c), false)
	assert_true(f.started, "onto the bridge: the fight starts")
	assert_eq(f.phase_id(), "duel")
	assert_false(f.doors_open, "the door seals behind you")
	assert_ne(f.last_said, "", "the warlord says so")
	var crew_before: int = c.crew.size()
	_hurt_to(g, 0.6)
	f.step(0.1, _bridge(c), false)
	assert_eq(f.phase_id(), "call", "two thirds down: the call")
	assert_true(f.doors_open, "the door opens")
	assert_eq(f.wave.size(), 6, "six troopers run in")
	assert_eq(c.crew.size(), crew_before + 6, "and join the crew")
	assert_true(f.wave.all(func(w): return c.to_local_point(w.global_position).z > CruiserHull.BRIDGE_Z.y), "from the landing behind the door")
	_hurt_to(g, 0.3)
	f.step(0.1, _bridge(c), false)
	assert_eq(f.phase_id(), "reinforce", "one hit takes him no further than the next phase's mark")
	assert_eq(g.health.hp, int(0.45 * g.health.max_hp), "held at the reinforce mark")
	_hurt_to(g, 0.3)
	f.step(0.1, _bridge(c), false)
	assert_eq(f.phase_id(), "lockdown", "a third left: the lockdown")
	assert_true(f.shutters_down, "the shutters drop")
	assert_true(f.lights_red, "the lights go red")
	assert_true(f.shield, "the shield is up")
	var hp: int = g.health.hp
	g.apply_damage_from(200.0, null)
	assert_eq(g.health.hp, hp, "nothing gets through the shield")
	assert_eq(f.step(0.1, f.console_point(0), false), "ready", "at a bank")
	assert_eq(_cut(f, 0), "cut", "held: one bank cut")
	assert_true(f.shield, "one bank is not enough")
	assert_eq(_cut(f, 1), "broken", "both: the shield falls")
	assert_false(f.shield)
	g.apply_damage_from(10.0, null)
	assert_eq(g.health.hp, hp - 10, "now it hurts")
	f.step(19.0, _bridge(c), false)
	assert_true(f.shield, "too slow: the shield comes back")
	assert_false(f.consoles.any(func(k): return k.cut), "and both banks are to cut again")
	_cut(f, 0)
	_cut(f, 1)
	assert_false(f.shield)
	var before := WorldState.credits
	g.apply_damage_from(float(g.health.hp) + 10.0, null)
	assert_true(g.dead, "the warlord falls")
	assert_true(WorldState.has_flag("red_cruiser_taken"), "the cruiser is taken")
	assert_eq(WorldState.credits - before, 18000 + 12000, "the cruiser's reward and the warlord's purse")
	assert_true(f.done)
	assert_true(f.doors_open, "the door opens")
	assert_false(f.shutters_down, "the shutters lift")
	assert_false(f.lights_red, "the lights come back")
	assert_eq(f.step(0.1, _bridge(c), false), "", "and it is over")


func test_a_hit_before_the_fight_starts_it_or_does_nothing() -> void:
	WorldState.set_flag(CODES)
	var t = await _port()
	var c = t.get("cruiser")
	if c == null:
		fail_test("no cruiser")
		return
	_woke(c)
	var g: NpcBody = c.general
	var f: BossFight = c.fight
	var p = t.get("_player")
	if g == null or f == null or p == null:
		fail_test("no warlord fight")
		return
	p.global_position = c.frame.origin + Vector3(0, -5000, 0)
	g.apply_damage_from(300.0, null)
	assert_eq(g.health.hp, g.health.max_hp, "from off the bridge: nothing")
	assert_false(f.started)
	p.global_position = c.to_world(Vector3(0, CruiserHull.BRIDGE_Y + 0.1, CruiserHull.BRIDGE_Z.y - 3.0))
	assert_false(f.on_bridge(c.to_local_point(p.global_position)), "the strip by the door, short of start_z")
	g.apply_damage_from(float(g.health.max_hp), null)
	assert_true(f.started, "a hit from the strip starts the fight")
	assert_false(g.dead, "and cannot kill him unsealed")
	assert_eq(g.health.hp, int(0.66 * g.health.max_hp), "held at the call's mark")


func test_downed_on_the_bridge_it_starts_again() -> void:
	WorldState.set_flag(CODES)
	var t = await _port()
	var c = t.get("cruiser")
	if c == null:
		fail_test("no cruiser")
		return
	_woke(c)
	var g: NpcBody = c.general
	var f: BossFight = c.fight
	if g == null or f == null:
		fail_test("no warlord fight")
		return
	f.step(0.1, _bridge(c), false)
	_hurt_to(g, 0.6)
	f.step(0.1, _bridge(c), false)
	assert_eq(f.wave.size(), 6)
	var killed: NpcBody = f.wave[0]
	killed.apply_damage_from(9999.0, null)
	var trooper: NpcBody = null
	for m in c.crew:
		if m != g and not f.wave.has(m) and is_instance_valid(m):
			trooper = m
			break
	trooper.apply_damage_from(9999.0, null)
	var p = t.get("_player")
	assert_not_null(p, "a player")
	p.global_position = _bridge(c)
	var wake: Vector3 = f.wake_spot()
	assert_true(wake.is_finite(), "downed aboard: you wake in the bay")
	assert_true(c.aboard(wake), "by your ship")
	assert_lt(c.to_local_point(wake).y, CruiserHull.BRIDGE_Y - 10.0, "down on the bay's deck, not the bridge")
	f.on_player_downed()
	assert_false(f.started, "the fight is back at the start")
	assert_eq(f.phase, -1)
	assert_eq(g.health.hp, g.health.max_hp, "the warlord whole again")
	assert_true(f.doors_open, "the door open")
	assert_true(f.wave.is_empty(), "the wave's living troopers gone")
	assert_eq(f.resets, 1)
	assert_true(trooper.dead, "the crew you killed stay dead")
	f.step(0.1, _bridge(c), false)
	assert_eq(f.phase_id(), "duel", "back onto the bridge: the duel again")
	p.global_position = c.frame.origin + Vector3(0, -5000, 0)
	assert_eq(f.wake_spot(), Vector3.INF, "downed anywhere else: the pit")
