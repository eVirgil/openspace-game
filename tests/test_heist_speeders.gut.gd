extends GutTest
## Issue #883: a heist with a partner. The story's first heist never goes to the
## dry wash; speeders seat more riders; the crew rides along and gets off on the
## other side; he calls the waves; wave 3 comes in by speeder (once a heist) and
## he grenades it; the getaway chase rams, tails, passes and drops back, gives up
## when you boost away, and pulls up when you get off.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const DT := 1.0 / 60.0

var content
var root: Node3D
var demo
var ro: RemnantOutposts
var player


class FakePlayer extends CharacterBody3D:
	var piloting := false
	var vehicle = null
	var locked := false


class FakeGarrison extends RefCounted:
	var members: Array = []
	var alarms := 0
	func add_member(g) -> void:
		members.append(g)
	func join_alarm(_at, _why) -> void:
		alarms += 1


class FakeDemo extends Node3D:
	var content
	var _player
	var terrain = null
	var _rig = null
	var detail = null
	var use_look := false
	var gear = null
	var lan_shared := false
	var nav = null
	var outposts = null
	var heist_crew = null
	var garrison := FakeGarrison.new()
	func make_soldier(id: String, at: Vector3, yaw: float, _post: String, _key: String, _parent = null, _extra = {}) -> NpcBody:
		var n := NpcBody.new()
		n.setup(content.get_soldier(id), at, yaw, null)
		add_child(n)
		return n
	func make_outpost_garrison(_o, mine: Array):
		for g in mine:
			garrison.add_member(g)
		return garrison
	func make_locals_outpost_garrison(o, mine: Array):
		return make_outpost_garrison(o, mine)


func before_each() -> void:
	WorldState.reset()
	WorldState.mode = WorldState.FREEPLAY
	WorldState.story = { "chapter": "free", "told": true }
	GameFlow.planet_id = ""
	content = CoreScript.new()
	content.load_from()


func after_each() -> void:
	WorldState.reset()


## Flat sand, a floor to stand on, a fake town with one outpost at the origin.
func _scene() -> void:
	root = Node3D.new()
	add_child_autofree(root)
	var floor_body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3000, 1, 3000)
	col.shape = box
	col.position = Vector3(0, -0.5, 0)
	floor_body.add_child(col)
	root.add_child(floor_body)
	var g := WorldGround.new()
	g.setup({ "terrain": { "extent": 8000.0 } })
	demo = FakeDemo.new()
	demo.content = content
	root.add_child(demo)
	player = FakePlayer.new()
	root.add_child(player)
	demo._player = player
	ro = RemnantOutposts.new()
	autofree(ro)
	ro.setup(demo, g)
	demo.outposts = ro
	var sp := ro.speeders
	ro.remove_child(sp)
	root.add_child(sp)                   # the speeders in the tree, the outposts' own frame not run


## A heist on the fake outpost.
func _heist() -> Dictionary:
	assert_true(WorldState.accept_job(Heist.LOCALS_JOB), "took the heist")
	var id := Heist.target()
	var b := { "id": "block", "size": [10, 5.5, 7], "position": [0, 0, 0], "room": {} }
	ro.outposts = [{ "id": id, "label": "test", "xf": Transform3D.IDENTITY, "cfg": {},
		"room": { "b": b, "lift": 0.0, "stand": OutpostRoom.stand(b) } }]
	return ro.outposts[0]


func _speeder(at: Vector3, yaw := 0.0) -> SpeederNode:
	var g := WorldGround.new()
	g.setup({ "terrain": { "extent": 8000.0 } })
	var sp := SpeederNode.new()
	sp.setup(null, g, HoverModel.load_config("speeder"))
	root.add_child(sp)
	sp.place(at, yaw)
	return sp


func _crew(at: Vector3) -> HeistCrew:
	var crew := HeistCrew.new()
	crew.player = player
	crew.demo = demo
	add_child_autofree(crew)
	crew.set_physics_process(false)
	var n := NpcBody.new()
	n.setup(content.get_soldier("heist_crew_local"), at, 0.0, null)
	root.add_child(n)
	crew.body = n
	demo.heist_crew = crew
	return crew


# ------------------------------------------------------------------ the story's first heist

func test_the_story_first_heist_never_goes_to_the_dry_wash() -> void:
	WorldState.new_game(WorldState.STORY)
	Story.skip_to("droid_merchant")
	for i in 3:
		Story.on_droid_delivered()
	assert_eq(Story.chapter(), "heist")
	var j := WorldState.job(Heist.LOCALS_JOB)
	assert_eq(Heist.offer_outpost(j), Heist.STORY_FIRST, "the broken ridge while the Remnant hold it")
	WorldState.control[Heist.STORY_FIRST] = { "owner": Territory.LOCALS, "hold": 900.0 }
	var t := Heist.targets(j)
	assert_eq(t.size(), 1, "one place to go")
	assert_false(t.has(Story.OUTPOSTS[0]), "never the dry wash")
	var held: Array = Story.OUTPOSTS.filter(func(o): return Territory.owner(str(o)) == Territory.REMNANT and o != Story.OUTPOSTS[0])
	assert_eq(t[0], Heist.nearest(held), "the nearest the Remnant hold")
	assert_ne(t[0], "remnant_outpost_far", "not one 8 km out")


# ------------------------------------------------------------------ seats

func test_the_sand_boxer_seats_four_and_the_others_a_rider() -> void:
	var sb := HoverModel.load_config("speeder")
	assert_eq((sb.seats as Dictionary).size(), 4, "a driver and three riders")
	assert_true(HoverModel.load_config("hauler").seats.has("rider"), "the box truck's rider seat")
	var racer := HoverModel.load_config("racer")
	assert_true(racer.seats.has("rider"), "the racer's rider seat")
	assert_true(bool(racer.get("sit_riders", false)), "who sits as its driver does")
	assert_gt(float(racer.seats.rider[2]) - float(racer.seats.driver[2]), 0.9, "a metre behind the driver")


# ------------------------------------------------------------------ the chase pattern

func test_harass_rams_tails_passes_and_drops_back() -> void:
	var g := WorldGround.new()
	g.setup({ "terrain": { "extent": 4000.0 } })
	var cfg := HoverModel.load_config("speeder")
	var m := HoverModel.new(cfg, g)
	m.place(Vector3(0, 0, 80), 0.0)           # behind the target, facing its way (-z)
	var b := SpeederBrain.new(m, "getaway", 3)
	b.harass()
	var seen := {}
	var pos := Vector3.ZERO
	var vel := Vector3(0, 0, -20)
	var fired := 0
	for i in 60 * 60:
		pos += vel * DT
		b.target_pos = pos
		b.target_vel = vel
		var c := b.update(DT)
		m.set_command(float(c.throttle), float(c.steer), bool(c.boost))
		m.step(DT)
		seen[b.harass_phase()] = true
		fired += int(bool(c.fire))
		if seen.size() == 4 and b.rammed >= 1 and fired > 0:
			break
	assert_eq(seen.keys().size(), 4, "ram, tail, pass and drop: %s" % [seen.keys()])
	assert_gte(b.rammed, 1, "it rammed")
	assert_gt(fired, 0, "and fired from behind")
	assert_gt(float(SpeederBrain.skill_block("getaway").get("aim_error_deg", 0.0)), 3.0, "with bad aim (data)")


# ------------------------------------------------------------------ riding along

func test_the_crew_rides_along_and_gets_off_the_other_side() -> void:
	_scene()
	_heist()
	var sp := _speeder(Vector3(0, 0, 0))
	var crew := _crew(Vector3(-4, 0, 3))
	player.global_position = Vector3(-2.6, 0, 0)
	await wait_physics_frames(2)
	player.piloting = true
	player.vehicle = sp
	crew.tick(DT)
	assert_eq(crew.seat, sp, "he climbed on")
	assert_true(sp.npc_seats.values().has(crew.body), "in a rider seat")
	assert_eq(crew.last_bark, "Nice ride, comrade.", "and says so")
	sp.place(Vector3(0, 0, -40), 0.0)
	await wait_physics_frames(2)
	assert_lt(crew.body.global_position.distance_to(sp.model.position), 2.5, "he rides with it")
	player.piloting = false
	player.vehicle = null
	crew.tick(DT)
	assert_null(crew.seat, "you got off: so does he")
	assert_true(crew.body.is_physics_processing(), "on his feet")
	var right := sp.model.transform().basis.x
	assert_gt((crew.body.global_position - sp.model.position).dot(right), 1.0, "on the right (you step off on the left)")


func test_he_calls_the_waves_and_the_toast_only_when_he_is_down() -> void:
	_scene()
	_heist()
	var crew := _crew(Vector3(0, 0, 3))
	assert_true(crew.call_out("wave"))
	assert_true(["Here they come!", "Heads up, they're sending people!"].has(crew.last_bark))
	assert_true(crew.call_out("speeder"))
	assert_true(crew.last_bark.begins_with("Speeder"))
	crew.body.dead = true
	assert_false(crew.call_out("wave"), "down: the toast says it instead")
	assert_false(Heist.line("started").contains("sending people"), "the breach toast no longer calls the wave")


# ------------------------------------------------------------------ wave 3

func test_wave_three_rides_in_parks_at_the_door_and_steps_off_once() -> void:
	_scene()
	var o := _heist()
	var sp := ro.speeders.send_wave(o)
	assert_not_null(sp, "the speeder wave")
	assert_eq(sp.npc_seats.size(), 4, "four aboard")
	assert_eq(sp.paint, "remnant", "the robbed side's paint")
	var door := ro.speeders.door_spot(o)
	assert_almost_eq(sp.model.position.distance_to(door), 500.0, 20.0, "500 m out")
	assert_null(ro.speeders.send_wave(o), "once a heist")
	var saved := WorldState.to_save()
	WorldState.from_save(saved)
	assert_false(Heist.take_speeder_wave(), "a reload does not send it again")
	var t := 0
	while not ro.speeders.wave_parked and t < 2400:
		ro.speeders.tick(DT, player)
		await wait_physics_frames(1)
		t += 1
	assert_true(ro.speeders.wave_parked, "it came in")
	assert_lt(sp.model.position.distance_to(door), 12.0, "and stopped by the door")
	assert_true(sp.npc_seats.is_empty(), "all four stepped off")
	assert_eq(ro.wave.size(), 4, "they fight as the wave")
	assert_eq(demo.garrison.members.size(), 4, "in the outpost's garrison")


func test_the_grenade_bursts_it_on_a_hit_and_says_nothing_on_a_miss() -> void:
	_scene()
	var o := _heist()
	var crew := _crew(ro.speeders.door_spot(o))
	var sp := ro.speeders.send_wave(o)
	sp.place(ro.speeders.door_spot(o) + Vector3(50, 0, 0), sp.model.yaw)
	await wait_physics_frames(2)
	crew.force_hit = 0
	var g := crew.throw_grenade(sp)
	assert_not_null(g)
	assert_eq(crew.last_bark, "Grenade out!")
	g._burst(sp.model.position + Vector3(10, 0, 0))
	assert_true(sp.model.alive(), "a miss: still coming")
	assert_eq(crew.last_bark, "Grenade out!", "and he says nothing more")
	var aboard: Array = sp.npc_seats.values()
	crew.force_hit = 1
	g = crew.throw_grenade(sp)
	g._burst(sp.model.position)
	assert_null(ro.speeders.incoming(), "a hit: it burst")
	assert_eq(crew.last_bark, "Got that one taken care of.")
	await wait_physics_frames(10)
	for b: NpcBody in aboard:
		assert_true(b.is_physics_processing(), "%s thrown clear" % b.name)


func test_he_throws_by_himself_once_it_is_close() -> void:
	_scene()
	var o := _heist()
	var crew := _crew(ro.speeders.door_spot(o))
	var sp := ro.speeders.send_wave(o)
	crew.force_hit = 0
	crew._tick_grenade()
	assert_eq(crew.grenades, 0, "500 m out: not yet")
	sp.place(crew.body.global_position + Vector3(40, 0, 0), sp.model.yaw)
	crew._tick_grenade()
	assert_eq(crew.grenades, 1, "within 60 m: grenade out")
	crew._tick_grenade()
	assert_eq(crew.grenades, 1, "one a speeder")


# ------------------------------------------------------------------ the getaway

func _getaway(o: Dictionary) -> SpeederNode:
	Heist.on_hacked(str(o.id), "test")
	var mine := _speeder(ro.console_point(o) + Vector3(0, 0, -160), 0.0)   # the hover faces -z at yaw 0
	player.global_position = mine.model.position
	player.piloting = true
	player.vehicle = mine
	return mine


func test_the_getaway_chase_starts_rams_and_gives_up_when_you_boost_away() -> void:
	_scene()
	var o := _heist()
	var mine := _getaway(o)
	ro.speeders.tick(DT, player)
	var ch: SpeederNode = ro.speeders.chaser
	assert_not_null(ch, "150 m out with the vault breached: they come")
	assert_almost_eq(ch.model.position.distance_to(mine.model.position), 500.0, 25.0, "from 500 m away")
	assert_eq(ch.npc_seats.size(), 2, "a driver and a gunner")
	assert_gt(ch.aim_error_deg, 0.0, "bad shots")
	assert_true(Heist.chased(), "once a heist")
	var t := 0
	while ro.speeders.bumps == 0 and t < 60 * 60:
		mine.model.speed = 18.0
		mine.place(mine.model.position + mine.model.forward() * 18.0 * DT, mine.model.yaw)
		mine.model.speed = 18.0
		player.global_position = mine.model.position
		ro.speeders.tick(DT, player)
		await wait_physics_frames(1)
		t += 1
	assert_gt(ro.speeders.bumps, 0, "it rammed you")
	assert_true(is_instance_valid(mine) and mine.model.alive(), "a bump, not a wreck")
	mine.place(mine.model.position + mine.model.forward() * 300.0, mine.model.yaw)
	t = 0
	while ro.speeders.escapes == 0 and t < 60 * 12:
		mine.place(mine.model.position + mine.model.forward() * 60.0 * DT, mine.model.yaw)   # boosting away
		mine.model.speed = 60.0
		player.global_position = mine.model.position
		ro.speeders.tick(DT, player)
		await wait_physics_frames(1)
		t += 1
	assert_eq(ro.speeders.escapes, 1, "far enough for long enough: they gave up")


func test_get_off_and_they_pull_up_and_step_off() -> void:
	_scene()
	var o := _heist()
	var mine := _getaway(o)
	ro.speeders.tick(DT, player)
	var ch: SpeederNode = ro.speeders.chaser
	var riders: Array = ch.npc_seats.values()
	player.piloting = false
	player.vehicle = null
	var t := 0
	while ro.speeders.chaser != null and t < 60 * 40:
		ro.speeders.tick(DT, player)
		await wait_physics_frames(1)
		t += 1
	assert_null(ro.speeders.chaser, "they pulled up")
	assert_true(ch.npc_seats.is_empty(), "both stepped off")
	assert_true(bool(ch.get_meta("loose", false)), "their speeder is left, loose")
	assert_lt(ch.model.position.distance_to(player.global_position), 30.0, "near you")
	for b: NpcBody in riders:
		assert_true(b.is_physics_processing(), "%s on foot" % b.name)
	assert_eq(demo.garrison.members.size(), 2, "fighting for the outpost")
	ro.speeders.tick(DT, player)
	assert_null(ro.speeders._start_chase(player), "no second chase this heist")
