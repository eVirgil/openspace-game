extends GutTest
## Issue #915: on LAN the party barge is the host's for everyone. Here, with no
## network: the host's half (a guest's hit starts the fight where the guest stands,
## its fighters are what NetWorld sends, who is down and how many times it went up
## are in its state) and the guest's half (a copy sends its hits, its fight and
## its blast to the host's instead of acting on them, makes the host's fighter
## from its own dancer and lets it go, and is wrecked, rebuilt and has its people
## fall when the host's state says). The network itself is NetWorld's rpcs.

const TownDemo := preload("res://scenes/town_demo.gd")
const NetWorld := preload("res://src/systems/net/net_world.gd")

var _sphere_before: PlanetSphere


func before_each() -> void:
	WorldState.reset()
	_sphere_before = PlanetSphere.current


func after_each() -> void:
	PlanetSphere.current = _sphere_before
	GameFlow.reset()
	WorldState.reset()


## The home planet's town with its barge's party built (the player stood aboard).
func _barge():
	GameFlow.reset()
	GameFlow.change_scene = func(_p: String) -> void: pass
	var t = TownDemo.new()
	t.use_look = false
	t.npc_brains = true
	add_child_autofree(t)
	for i in 300:
		if t.barge != null and t.get("garrison") != null:
			break
		await wait_physics_frames(1)
	var b = t.barge
	if b == null:
		return null
	await wait_physics_frames(5)             # its first ticks put it where it parks
	var at: Vector3 = b.to_global(Vector3(0, b._y[2] + 0.1, 14.0))
	t._player.global_position = at
	t._player.controller.body_pos = at
	for i in 600:
		if b.party_built:
			break
		await wait_physics_frames(1)
	return b


func _armed_dancer(b) -> int:
	for p in b.people:
		if p.kind == "dancer" and p.armed and not p.dead:
			return int(p.i)
	return -1


func test_the_host_runs_a_guests_fight_and_the_guest_copies_it() -> void:
	var b = await _barge()
	assert_not_null(b, "the home planet has a barge")
	if b == null or not b.party_built:
		return
	var town = b.demo
	# ---- the host: a guest's shot on a dancer, from the stern
	var i := _armed_dancer(b)
	assert_ne(i, -1, "an armed dancer")
	var stern: Vector3 = b.to_global(Vector3(0, b._y[2], 18.0))
	b.net_hurt(i, 10.0, null, stern)
	assert_eq(b.fights, 1, "the guest's hit starts the fight in the host's game")
	assert_lt(float(b.people[i].hp), float(b.cfg.person_hp), "and hurts that dancer there")
	await wait_physics_frames(10)
	var fighters: Array = b.net_fighters()
	assert_gt(fighters.size(), 0, "the barge is up in arms")
	assert_eq(NetWorld.fighters(town).size(), fighters.size(), "NetWorld sends the barge's fighters with the town's people")
	assert_true(NetWorld.crowds(town).has("barge"), "the barge is a crowd NetWorld knows")
	var g = fighters[0]
	var who: Array = g.get_meta("net_rouse", [])
	assert_eq(str(who[0]), "barge", "a fighter names its crowd")
	var dancer: Dictionary = b.people[int(who[1])]
	assert_eq(dancer.fighter, g, "and its place in it")
	var dead_i := -1
	for p in b.people:
		if p.kind == "dancer" and p.fighter == null and not p.dead:
			dead_i = int(p.i)
			break
	b.net_hurt(dead_i, 1000.0, null, stern)
	assert_true((b.net_state()[2] as Array).has(dead_i), "who is down is in the host's state")
	# ---- the guest: the same barge as a copy (its own fight stood down first)
	for p in b.people:
		if p.fighter != null:
			b._settle(p)
	b._folk = null
	var hits: Array = []
	var fights: Array = []
	var blows := [0]
	b.net_hit = func(k: int, amount: float): hits.append([k, amount])
	b.net_provoke = func(at: Vector3): fights.append(at)
	b.net_blow = func(): blows[0] += 1
	b.net_hear(false, false, [])
	assert_false(b.people[dead_i].dead, "standing in the host's game: standing here")
	var j := _armed_dancer(b)
	var hp := float(b.people[j].hp)
	b.people[j].hit.apply_damage(15.0)
	assert_eq(hits, [[j, 15.0]], "your shot on a dancer goes to the host")
	assert_eq(float(b.people[j].hp), hp, "and is not taken here")
	assert_eq(fights.size(), 0, "a hit on a copy starts no fight of its own here")
	b._provoke()
	assert_eq(fights.size(), 1, "a fight started here is sent to the host")
	assert_null(b._folk, "and none is run here")
	var copy = b.net_rouse(j)
	assert_not_null(copy, "the host's fighter: made from this game's own dancer")
	assert_false(b.people[j].node.visible, "the dancer swapped for it")
	assert_eq(str(copy.get_meta("net_rouse", [""])[0]), "barge")
	b.net_gone(copy)
	assert_null(b.people[j].fighter, "the host's went back to dancing: so does the copy")
	assert_true(b.people[j].node.visible, "the dancer is back")
	b.net_hear(false, false, [j])
	assert_true(b.people[j].dead, "down in the host's game: down here")
	# ---- the guest: the barge goes up when the host's does
	b.explode()
	assert_eq(blows[0], 1, "a blast here asks the host's barge")
	assert_false(b.wrecked, "and does not blow this one up")
	b.net_hear(true, true, [])
	assert_true(b.wrecked, "the host's went up: this one goes up")
	assert_eq(b.wrecks, 1)
	WorldState.clock += float(b.cfg.get("rebuild_s", 240.0)) + 1.0
	await wait_physics_frames(3)
	assert_true(b.wrecked, "a copy is not built again on its own clock")
	b.net_hear(false, false, [])
	assert_false(b.wrecked, "it is built again when the host's is")
	b.net_hear(true, false, [])
	assert_true(b.wrecked and b.wrecks == 2, "wrecked before you heard of it: the wreck, with no blast")
