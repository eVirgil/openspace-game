extends GutTest
## The backpack (five slots for what you haul; wearables and equipment ride free),
## the droid merchant's upgrades (health, cargo racks, gun damage; a cargo droid
## starts with two hold slots), your droids taking hits and rebooting, and your
## gun droids walking ten steps toward what they see and coming back.


func before_each() -> void:
	WorldState.reset()


# ---- the backpack (issue #1012: wearables and equipment ride free) ----------------

func test_five_free_slots_for_what_you_haul() -> void:
	var inv := Inventory.new()
	assert_eq(Inventory.backpack_slots(), 5)
	assert_eq(inv.slots_used(), 0, "the pistol is equipment, not a backpack slot")
	for id in ["holocrystals", "food", "quartz", "refined_quantonium", "space_whale_teeth"]:
		assert_true(inv.room_for(id))
		inv.add(id)
	assert_eq(inv.slots_used(), 5)
	assert_false(inv.room_for("unmarked_cells"), "full")
	assert_true(inv.room_for("food"), "a stack takes no new slot")
	assert_true(inv.room_for("sniper_rifle"), "a gun is equipment: always room")
	assert_true(inv.room_for("plasma_welder"), "a tool too")
	assert_true(inv.room_for("grenade"), "grenades are equipment too")
	assert_true(inv.room_for("quantonium_armour"), "armour is wearable: always room")


func test_sections_come_from_the_item_data() -> void:
	assert_eq(Inventory.section_of("jetpack"), "wearable")
	assert_eq(Inventory.section_of("quantonium_armour_red"), "wearable")
	for id in ["rifle_blaster", "sniper_rifle", "seeker_launcher", "energy_blade", "red_energy_saber", "plasma_welder", "grenade"]:
		assert_eq(Inventory.section_of(id), "equipment", id)
	for id in ["food", "quartz", "holocrystals", "unmarked_cells", "no_such_item"]:
		assert_eq(Inventory.section_of(id), "backpack", id)
	assert_eq(Inventory.section_of("x", { "kind": "tool" }), "equipment", "the caller's data wins")


func test_the_issue_loadout_uses_three_of_five() -> void:
	var inv := Inventory.new()
	for id in ["rifle_blaster", "plasma_welder", "jetpack", "quantonium_armour_red", "holocrystals", "unmarked_cells", "food"]:
		inv.add(id)
	inv.attach("quantonium_armour_red", { "slot": "armour" })
	assert_eq(inv.wearable_ids(), ["jetpack", "quantonium_armour_red"], "on or off")
	assert_eq(inv.equipment_ids(), ["plasma_welder", "rifle_blaster"])
	assert_eq(inv.packed_ids(), ["food", "holocrystals", "unmarked_cells"])
	assert_eq(inv.slots_used(), 3)
	assert_true(inv.room_for("sniper_rifle"))
	assert_true(inv.room_for("space_whale_teeth"))


func test_room_for_all_and_paying() -> void:
	var inv := Inventory.new()
	inv.add("food", 2)
	inv.add("holocrystals")
	inv.add("quartz")
	inv.add("refined_quantonium")
	assert_true(inv.room_for_all({ "unmarked_cells": 1, "food": 3, "rifle_blaster": 1 }), "the rifle needs no slot")
	assert_false(inv.room_for_all({ "unmarked_cells": 1, "space_whale_teeth": 1 }))
	inv.add("space_whale_teeth")
	assert_true(inv.room_after_paying("unmarked_cells", "food", 2), "the last food frees its slot")
	assert_false(inv.room_after_paying("unmarked_cells", "food", 1))
	assert_true(inv.room_after_paying("rifle_blaster", "food", 1), "equipment always fits")


# ---- the droid merchant's upgrades -------------------------------------------------

func test_cargo_droid_starts_with_two_slots() -> void:
	var r := WorldState.droids
	var inv := WorldState.inventory
	var d := r.add("cargo", "tan")
	assert_eq(DroidRoster.cargo_slots(d), 2)
	for id in ["holocrystals", "unmarked_cells", "quartz"]:
		inv.add(id, 2)
	assert_true(r.stash(int(d.uid), inv, "holocrystals", 2))
	assert_true(r.stash(int(d.uid), inv, "unmarked_cells", 2))
	assert_false(r.stash(int(d.uid), inv, "quartz", 2), "a third kind does not fit")
	assert_eq(inv.count("quartz"), 2, "and stays in the pockets")
	inv.add("holocrystals")
	assert_true(r.stash(int(d.uid), inv, "holocrystals"), "more of a kind it holds does")
	assert_eq(r.upgrade(int(d.uid), "cargo", 190).get("level"), 1)
	assert_eq(DroidRoster.cargo_slots(d), 8, "one buy: the racks at their top")
	assert_true(r.stash(int(d.uid), inv, "quartz", 2))


func test_upgrades_by_kind_price_and_cap() -> void:
	var r := WorldState.droids
	assert_eq(DroidRoster.upgrades_for("cargo"), ["health", "cargo"])
	assert_eq(DroidRoster.upgrades_for("assassin"), ["health", "damage"])
	assert_eq(DroidRoster.upgrades_for("floating"), ["health", "damage"])
	var a := r.add("assassin", "bone")
	assert_eq(r.upgrade(int(a.uid), "cargo", 999).get("error"), "unknown", "an assassin has no hold")
	assert_eq(r.upgrade(int(a.uid), "damage", 10).get("error"), "cant_afford")
	var base_hp := DroidRoster.health(a)
	assert_eq(base_hp, 120.0)
	assert_eq(DroidRoster.upgrade_max("health"), 1, "one level each")
	assert_eq(int(r.upgrade(int(a.uid), "health", 999).cost), 260)
	assert_eq(r.upgrade(int(a.uid), "health", 999).get("error"), "maxed")
	assert_almost_eq(DroidRoster.health(a), base_hp * 2.5, 0.01)
	r.upgrade(int(a.uid), "damage", 999)
	assert_almost_eq(DroidRoster.damage_mult(a), 2.05, 0.001)


func test_upgrades_survive_a_save() -> void:
	var r := WorldState.droids
	var c := r.add("cargo", "tan")
	r.upgrade(int(c.uid), "cargo", 999)
	WorldState.from_save(JSON.parse_string(JSON.stringify(WorldState.to_save())))
	var back: Dictionary = WorldState.droids.owned[0]
	assert_eq(DroidRoster.level(back, "cargo"), 1)
	assert_eq(DroidRoster.cargo_slots(back), 8)


func test_old_saves_levels_count_as_the_top() -> void:
	WorldState.droids.from_save({ "owned": [{ "uid": 4, "kind": "cargo", "variant": "gold", "cargo": {}, "up": { "cargo": 2, "health": 3 } }] })
	var d: Dictionary = WorldState.droids.owned[0]
	assert_eq(DroidRoster.level(d, "cargo"), 1)
	assert_eq(DroidRoster.cargo_slots(d), 8, "not past the top")
	assert_eq(DroidRoster.upgrade_price(d, "health"), -1, "nothing left to buy")


func test_unload_stops_at_a_full_backpack() -> void:
	var r := WorldState.droids
	var inv := WorldState.inventory
	var c := r.add("cargo", "tan")
	inv.add("holocrystals")
	inv.add("unmarked_cells")
	r.stash(int(c.uid), inv, "holocrystals")
	r.stash(int(c.uid), inv, "unmarked_cells")
	for id in ["food", "quartz", "refined_quantonium", "space_whale_teeth"]:
		inv.add(id)
	assert_eq(inv.slots_free(), 1)
	assert_false(r.cargo_fits(int(c.uid), inv))
	assert_eq(r.unload(int(c.uid), inv), 1, "one kind fits")
	assert_eq(c.cargo.size(), 1, "the other waits in the hold")


func test_take_moves_one_or_all_of_a_held_stack() -> void:
	var r := WorldState.droids
	var inv := WorldState.inventory
	var c := r.add("cargo", "tan")
	inv.add("holocrystals", 3)
	r.stash(int(c.uid), inv, "holocrystals", 3)
	assert_eq(r.take(int(c.uid), inv, "holocrystals"), 1, "one comes out")
	assert_eq(inv.count("holocrystals"), 1)
	assert_eq(int(c.cargo.holocrystals), 2, "two stay in the hold")
	assert_eq(r.take(int(c.uid), inv, "holocrystals", -1), 2, "the rest come out")
	assert_false(c.cargo.has("holocrystals"), "its hold slot is free again")
	assert_eq(r.take(int(c.uid), inv, "holocrystals"), 0, "nothing left to take")


func test_take_stops_at_a_full_backpack() -> void:
	var r := WorldState.droids
	var inv := WorldState.inventory
	var c := r.add("cargo", "tan")
	inv.add("holocrystals", 2)
	r.stash(int(c.uid), inv, "holocrystals", 2)
	for id in ["food", "quartz", "refined_quantonium", "unmarked_cells", "space_whale_teeth"]:
		inv.add(id)
	assert_eq(inv.slots_free(), 0)
	assert_eq(r.take(int(c.uid), inv, "holocrystals"), 0, "no slot for a new kind")
	assert_eq(int(c.cargo.holocrystals), 2, "it stays in the hold")
	inv.add("holocrystals")
	r.stash(int(c.uid), inv, "holocrystals")
	inv.add("food")
	assert_eq(r.take(int(c.uid), inv, "food"), 0, "the hold has none of it")

# ---- your droids in a fight ---------------------------------------------------------

class FakePlayer extends CharacterBody3D:
	var piloting := false
	var locked := false


func _scene() -> Array:
	var root := Node3D.new()
	add_child_autofree(root)
	var p := FakePlayer.new()
	root.add_child(p)
	var ctl := DroidController.new()
	ctl.setup(null, p, null)
	root.add_child(ctl)
	return [ctl, p, root]


func test_hits_knock_your_droid_out_and_it_reboots() -> void:
	var s := _scene()
	var ctl: DroidController = s[0]
	var p: FakePlayer = s[1]
	var d := WorldState.droids.add("floating", "rust")
	var u = ctl._spawn_companion(d, Vector3(2, 0, 0))
	assert_eq(u.max_hp, 40.0)
	ctl.on_unit_hit(u, 30.0, p)
	assert_eq(u.hp, 40.0, "your own shots never hurt it")
	var foe := Node3D.new()
	add_child_autofree(foe)
	ctl.on_unit_hit(u, 30.0, foe)
	assert_eq(u.hp, 10.0)
	ctl.on_unit_hit(u, 30.0, foe)
	assert_true(u.dead, "knocked out")
	ctl._tick_knocked_out(float(DroidRoster.config().get("knocked_out_s", 20.0)) + 0.1)
	var back = ctl.companions[int(d.uid)]
	assert_ne(back, u, "a fresh body")
	assert_false(back.dead)
	assert_eq(back.hp, back.max_hp)


func test_gun_droid_walks_ten_steps_then_comes_back() -> void:
	var s := _scene()
	var ctl: DroidController = s[0]
	var d := WorldState.droids.add("assassin", "bone")
	var u = ctl._spawn_companion(d, Vector3.ZERO)
	var foe := Node3D.new()
	s[2].add_child(foe)
	foe.global_position = Vector3(0, 0, -20)
	u.target = foe
	ctl._engage(u, [foe])
	assert_eq(u.engaged, foe)
	var goal: Vector3 = ctl._advance_goal(u)
	assert_almost_eq(goal.distance_to(Vector3.ZERO), 7.5, 0.01, "about ten steps")
	foe.global_position = Vector3(0, 0, -5)
	assert_almost_eq(ctl._advance_goal(u).distance_to(Vector3.ZERO), 2.0, 0.01, "never closer than the standoff")
	u.target = null
	ctl._engage(u, [])
	assert_null(u.engaged, "its enemy is gone")
	assert_eq(u.engage_from, Vector3.INF)
	assert_true(u.following, "back to you")
	var c = ctl._spawn_companion(WorldState.droids.add("cargo", "tan"), Vector3.ZERO)
	c.target = foe
	ctl._engage(c, [foe])
	assert_null(c.engaged, "a cargo droid never goes after anyone")


# ---- the shiny look ------------------------------------------------------------------

func test_base_look_until_any_upgrade_then_shiny() -> void:
	var r := WorldState.droids
	var picks := { "floating": ["rust", "chrome"], "cargo": ["tan", "gold"], "assassin": ["gunmetal", "chrome"] }
	for kind in picks:
		var d := r.add(kind, DroidRoster.pick_variant(kind, RandomNumberGenerator.new()))
		assert_eq(d.variant, picks[kind][0], "%s starts in its base look" % kind)
		r.upgrade(int(d.uid), "health", 999)
		assert_eq(d.variant, picks[kind][1], "%s: any upgrade makes it shiny" % kind)
		assert_false(DroidRoster.variant_cfg(kind, d.variant).get("shine", {}).is_empty())
		r.remove(int(d.uid))


func test_old_saves_take_the_base_look() -> void:
	WorldState.droids.from_save({ "owned": [{ "uid": 3, "kind": "cargo", "variant": "olive", "cargo": {} }] })
	assert_eq(WorldState.droids.owned[0].variant, "tan")


func test_first_upgrade_rebuilds_it_shiny() -> void:
	var s := _scene()
	var ctl: DroidController = s[0]
	var d := WorldState.droids.add("cargo", "tan")
	var u = ctl._spawn_companion(d, Vector3(3, 0, 0))
	WorldState.credits = 500
	assert_eq(ctl.upgrade(int(d.uid), "cargo"), "upgraded")
	var shiny = ctl.companions[int(d.uid)]
	assert_ne(shiny, u, "a new body")
	assert_eq(shiny.variant, "gold")
	assert_almost_eq(shiny.global_position.x, 3.0, 0.01, "where it stood")
	assert_eq(ctl.upgrade(int(d.uid), "health"), "upgraded")
	assert_eq(ctl.companions[int(d.uid)], shiny, "already shiny: no rebuild")


# ---- stash one, stash all -----------------------------------------------------------

func _hold_row(ctl: DroidController, item: String) -> Dictionary:
	for o in ctl.menu.options:
		if str(o.id) == "stash:" + item:
			return o
	return {}


func test_hold_stashes_one_or_the_whole_stack() -> void:
	var s := _scene()
	var ctl: DroidController = s[0]
	var inv := WorldState.inventory
	var c := WorldState.droids.add("cargo", "tan")
	inv.add("holocrystals", 3)
	inv.add("food")
	ctl.focus = { "kind": "cargo", "uid": int(c.uid) }
	assert_eq(ctl.interact(), "menu")
	var row := _hold_row(ctl, "holocrystals")
	assert_eq(str(row.get("alt", "")), "stash_all:holocrystals", "Shift+Enter stashes the stack")
	var ids := []
	for b in row.get("buttons", []):
		ids.append(str(b.id))
	assert_eq(ids, ["stash:holocrystals", "stash_all:holocrystals"], "Stash one and Stash all buttons")
	assert_false(_hold_row(ctl, "food").has("alt"), "a single item has no stash-all")
	assert_eq((_hold_row(ctl, "food").get("buttons", []) as Array).size(), 1, "just a Stash button")
	assert_true(ctl.menu.hint.text.contains("[A]/[D]"), "the key hint names the button keys")

	ctl.menu.choose("stash:holocrystals")
	assert_eq(inv.count("holocrystals"), 2, "Enter stashes one")
	assert_eq(int(c.cargo.get("holocrystals", 0)), 1)
	assert_true(ctl.menu.is_open(), "the hold stays open for the next one")

	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	key.shift_pressed = true
	ctl.menu.selected = ctl.menu.options.find(_hold_row(ctl, "holocrystals"))
	ctl.menu._input(key)
	assert_eq(inv.count("holocrystals"), 0, "Shift+Enter stashes the rest")
	assert_eq(int(c.cargo.get("holocrystals", 0)), 3)
	assert_true(_hold_row(ctl, "holocrystals").is_empty(), "nothing left of it to stash")

	ctl.menu.choose("stash_all:food")
	assert_eq(int(c.cargo.get("food", 0)), 1, "stash all of one is one")
	ctl.menu.choose("")
	assert_false(ctl.menu.is_open())


func _take_row(ctl: DroidController, item: String) -> Dictionary:
	for o in ctl.menu.options:
		if str(o.id) == "take:" + item:
			return o
	return {}


func _has_row(ctl: DroidController, id: String) -> bool:
	for o in ctl.menu.options:
		if str(o.id) == id:
			return true
	return false


func test_hold_takes_one_or_the_whole_stack() -> void:
	var s := _scene()
	var ctl: DroidController = s[0]
	var inv := WorldState.inventory
	var c := WorldState.droids.add("cargo", "tan")
	inv.add("holocrystals", 3)
	inv.add("food")
	WorldState.droids.stash(int(c.uid), inv, "holocrystals", 3)
	ctl.focus = { "kind": "cargo", "uid": int(c.uid) }
	assert_eq(ctl.interact(), "menu")
	var row := _take_row(ctl, "holocrystals")
	assert_eq(str(row.get("text", "")).contains("x3"), true, "the row says how many it holds")
	assert_eq(str(row.get("alt", "")), "take_all:holocrystals", "Shift+Enter takes the stack")
	var ids := []
	for b in row.get("buttons", []):
		ids.append(str(b.id))
	assert_eq(ids, ["take:holocrystals", "take_all:holocrystals"], "Take one and Take all buttons")
	assert_false(_has_row(ctl, "unload"), "one kind held: Take all is the unload")

	ctl.menu.selected = ctl.menu.options.find(row)
	ctl.menu._show_cursor()
	assert_eq(ctl.menu.picked_id(), "take:holocrystals", "the cursor starts on Take one")
	ctl.menu.move_button(1)
	assert_eq(ctl.menu.picked_id(), "take_all:holocrystals", "D moves it to Take all")
	ctl.menu.move_button(-1)

	ctl.menu.choose("take:holocrystals")
	assert_eq(inv.count("holocrystals"), 1, "Enter takes one")
	assert_eq(int(c.cargo.get("holocrystals", 0)), 2)
	assert_true(ctl.menu.is_open(), "the hold stays open for the next one")
	assert_true(str(_take_row(ctl, "holocrystals").text).contains("x2"))

	ctl.menu.choose("stash:food")
	assert_true(_has_row(ctl, "unload"), "two kinds held: Unload everything is back")
	assert_false(_take_row(ctl, "food").has("alt"), "a single held item has no take-all")
	assert_eq((_take_row(ctl, "food").get("buttons", []) as Array).size(), 1, "just a Take button")

	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	key.shift_pressed = true
	ctl.menu.selected = ctl.menu.options.find(_take_row(ctl, "holocrystals"))
	ctl.menu._input(key)
	assert_eq(inv.count("holocrystals"), 3, "Shift+Enter takes the rest")
	assert_false(c.cargo.has("holocrystals"), "its slot is free")
	assert_true(_take_row(ctl, "holocrystals").is_empty(), "nothing left of it to take")
	ctl.menu.choose("")
	assert_false(ctl.menu.is_open())
