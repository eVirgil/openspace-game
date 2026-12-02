extends GutTest
## Locals standing kept ticking down while you fought out in the desert, at the
## outposts or on the sea: every shot anywhere counted as "a blaster fired in the
## street" (-1 locals, -3 Remnant, at most once per 45 s), and with the Remnant
## already at -100 only the locals' line moved. Now a shot costs standing only in
## a town (the planet's own or one of its settlements'). And a droid of the
## locals or the Remnant destroyed by someone else is not your standing.

const TownDemo := preload("res://scenes/town_demo.gd")


func before_each() -> void:
	WorldState.reset()


func after_each() -> void:
	WorldState.reset()


func test_a_shot_out_of_town_costs_nothing() -> void:
	var before := WorldState.standing.duplicate()
	for i in 5:
		WorldState.on_player_fired(false, false)
	assert_eq(WorldState.standing, before, "out in the open nobody minds")
	assert_false(WorldState.has_flag("shots_in_street"))
	assert_eq(WorldState.count("open_shots"), 5)
	assert_eq(WorldState.count("street_shots"), 0)


func test_a_shot_in_town_still_costs_standing_once_per_cooldown() -> void:
	var c: Dictionary = Story.data().get("street_shots", {})
	var r0 := int(WorldState.standing.imperial_remnant)
	var l0 := int(WorldState.standing.locals)
	WorldState.on_player_fired(false, true)
	WorldState.on_player_fired(false, true)
	assert_eq(int(WorldState.standing.imperial_remnant) - r0, int(c.remnant))
	assert_eq(int(WorldState.standing.locals) - l0, int(c.locals))
	assert_true(WorldState.has_flag("shots_in_street"))


func test_the_town_is_the_street_and_the_desert_is_not() -> void:
	var t = TownDemo.new()
	t.use_look = false
	t.npc_brains = false
	add_child_autofree(t)
	await wait_physics_frames(2)
	var b := TownNav.town_bounds(t.town, 0.0)
	var mid := b.get_center()
	var desert := Vector3(b.end.x + 400.0, mid.y, b.end.z + 400.0)
	assert_true(t.in_street(mid), "the middle of town")
	assert_false(t.in_street(desert), "out in the desert")
	assert_false(t.in_street(mid - Vector3(0, 2000, 0)), "x and z under the town, but far below it")
	# The player's guns ask the town (town_demo._attach_body hands them in_street).
	var w := PlayerWeapons.new()
	assert_true(w.in_street(desert), "not told where the town is: every shot counts, as before")
	w.street_zone = t.in_street
	assert_true(w.in_street(mid))
	assert_false(w.in_street(desert))
	w.free()


func test_a_droid_someone_else_destroys_is_not_your_standing() -> void:
	var s := _droids()
	await wait_physics_frames(2)
	var ctl: DroidController = s[0]
	var p: Node3D = s[1]
	var foe := Node3D.new()                 # someone else's bolt, not yours
	add_child_autofree(foe)
	for side in ["locals", "imperial_remnant"]:
		var before := WorldState.standing.duplicate()
		var u := _unit(ctl, side)
		ctl.on_unit_hit(u, 9999.0, foe)
		assert_true(u.dead, "%s: down" % side)
		assert_eq(WorldState.standing, before, "%s: not your kill, not your standing" % side)
		var mine := _unit(ctl, side)
		ctl.on_unit_hit(mine, 9999.0, p)
		assert_lt(int(WorldState.standing.get(side, 0)), int(before.get(side, 0)), "%s: your kill costs you" % side)


func test_your_sword_counts_as_you() -> void:
	var s := _droids()
	await wait_physics_frames(2)
	var ctl: DroidController = s[0]
	var u := _unit(ctl, "locals")
	var l0 := int(WorldState.standing.locals)
	u.apply_blade_hit(9999.0, Vector3.RIGHT)
	assert_true(u.dead)
	assert_lt(int(WorldState.standing.locals), l0, "a cut is yours")


func test_your_speeder_guns_count_as_you() -> void:
	var s := _droids()
	await wait_physics_frames(2)
	var ctl: DroidController = s[0]
	var p: FakePlayer = s[1]
	var ride := FakeSpeeder.new()
	add_child_autofree(ride)
	p.vehicle = ride
	var u := _unit(ctl, "locals")
	var l0 := int(WorldState.standing.locals)
	ctl.on_unit_hit(u, 9999.0, ride.hull)
	assert_true(u.dead)
	assert_lt(int(WorldState.standing.locals), l0, "shot from the speeder you ride: yours")


func _droids() -> Array:
	WorldState.droids.wrecks_seeded = true
	var root := Node3D.new()
	add_child_autofree(root)
	var p := FakePlayer.new()
	root.add_child(p)
	var ctl := DroidController.new()
	ctl.setup(null, p, null)
	root.add_child(ctl)
	return [ctl, p]


func _unit(ctl: DroidController, side: String) -> DroidController.DroidUnit:
	return ctl._spawn_remnant({ "faction": side, "kind": "assassin", "variant": "remnant" if side != "locals" else "locals",
		"hp": 40, "patrol": [Vector3(5, 0, 0)], "respawn": false }, 0)


class FakePlayer extends CharacterBody3D:
	var piloting := false
	var locked := false
	var vehicle: Node = null


class FakeSpeeder extends Node3D:
	var hull := StaticBody3D.new()

	func _ready() -> void:
		add_child(hull)

	func hull_body() -> CollisionObject3D:
		return hull
