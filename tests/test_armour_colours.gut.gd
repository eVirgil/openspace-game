extends GutTest
## The fences sell the quantonium armour in the guard's other colours: the same
## armour (health, slot, price), each its own item with its own helmet sample on
## its card, so you see the colour before you buy it. Tiny and headless.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const COLOURS := { "quantonium_armour": "desert", "quantonium_armour_white": "white",
	"quantonium_armour_black": "black", "quantonium_armour_navy": "navy",
	"quantonium_armour_oxblood": "oxblood", "quantonium_armour_red": "blood" }
const SAVE := "user://test_armour_colours_outfit.json"

var content


func before_each() -> void:
	WorldState.new_game(WorldState.STORY)
	content = CoreContent.new()
	content.load_from()


func after_each() -> void:
	PlayerOutfit.save_path = SAVE
	PlayerOutfit.clear_before()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	PlayerOutfit.save_path = ""
	WorldState.reset()


func _gear() -> GearController:
	var gear := GearController.new()
	gear.content = content
	gear.labels = CoreContent.read_json("res://content/core/flow/gear.json").labels
	return gear


func test_every_colour_is_the_same_armour_in_the_guards_colour() -> void:
	var desert: Dictionary = content.get_item("quantonium_armour")
	for id in COLOURS:
		var it: Dictionary = content.get_item(id)
		assert_false(it.is_empty(), id + " is loaded")
		for k in ["slot", "value", "health_mult", "kind"]:
			assert_eq(it.get(k), desert.get(k), id + " " + k)
		for part in ["head", "torso", "legs"]:
			assert_eq(str(it.outfit[part]), "guard:" + str(COLOURS[id]), id + " wears the guard's colour")
		var sample := str(it.get("sample", ""))
		assert_true(ResourceLoader.exists(sample), id + " has its helmet sample: " + sample)
		assert_true(ResourceLoader.exists("res://assets/characters/kit/colors/guard_%s.png" % COLOURS[id]), "the kit has that colour")


func test_the_port_fence_shows_one_locked_card_then_every_colour_with_its_helmet() -> void:
	var gear := _gear()
	var fence: Dictionary = content.get_vendor("fence")
	var rows: Array = gear.trade_options(fence)
	var ids := rows.map(func(r): return str(r.id))
	assert_true(ids.has("locked:quantonium_armour"), "the desert one shows locked")
	assert_false(ids.any(func(r): return str(r).begins_with("locked:quantonium_armour_")), "the colours do not clutter it")
	WorldState.bump("bounties_paid")
	rows = gear.trade_options(fence)
	for id in COLOURS:
		var row: Array = rows.filter(func(r): return str(r.id) == "offer:" + id)
		assert_eq(row.size(), 1, "on sale after the bounty: " + id)
		if row.size() == 1:
			assert_eq(str(row[0].get("art", "")), str(content.get_item(id).sample), id + "'s card shows its helmet")
	WorldState.credits = 600
	assert_eq(gear.buy_offer("quantonium_armour_navy"), "bought")
	assert_true(WorldState.inventory.has("quantonium_armour_navy"))
	assert_eq(WorldState.credits, 100, "the same price")
	gear.free()


func test_the_favela_booth_sells_the_port_fences_armour_too() -> void:
	var gear := _gear()
	var booth: Dictionary = content.get_vendor("station_favela_fence")
	var ids: Array = gear.trade_options(booth).map(func(r): return str(r.id))
	assert_true(ids.has("locked:quantonium_armour"), "locked before the bounty, like the port's")
	WorldState.bump("bounties_paid")
	ids = gear.trade_options(booth).map(func(r): return str(r.id))
	for id in COLOURS:
		assert_true(ids.has("offer:" + id), "the booth sells " + id)
	gear.free()


func test_the_station_fences_sell_every_colour_with_its_helmet() -> void:
	var gear := _gear()
	for vid in ["station_fence", "lava_station_fence"]:
		var rows: Array = gear.trade_options(content.get_vendor(vid))
		for id in COLOURS:
			var row: Array = rows.filter(func(r): return str(r.id) == "buy:" + id)
			assert_eq(row.size(), 1, vid + " sells " + id)
			if row.size() == 1:
				assert_eq(str(row[0].get("art", "")), str(content.get_item(id).sample), vid + ": " + id + "'s card shows its helmet")
				assert_string_contains(str(row[0].text), "500", "at the same price")
				assert_eq(str(row[0].get("preview", "")), str(content.get_item(id).sample), "and big when picked")
	gear.free()


func test_the_colours_share_the_armours_maker_name() -> void:
	var first := NameHooks.equipment(content.get_item("quantonium_armour"), "quantonium_armour")
	assert_ne(first, "")
	for id in COLOURS:
		assert_eq(NameHooks.equipment(content.get_item(id), id), first, id)


func test_any_colour_opens_the_guards_pieces_in_free_roam() -> void:
	WorldState.new_game(WorldState.FREEPLAY)
	PlayerOutfit.save_path = SAVE
	assert_false(PlayerOutfit.unlocked("guard"), "locked with no armour")
	assert_eq(PlayerOutfit.locked_items(), ["quantonium_armour"], "the builder names the desert armour")
	WorldState.inventory.add("quantonium_armour_white")
	assert_true(PlayerOutfit.unlocked("guard"), "the white armour opens them")
	assert_eq(PlayerOutfit.locked_items(), [])


func test_putting_a_colour_on_dresses_you_in_it() -> void:
	WorldState.new_game(WorldState.FREEPLAY)
	PlayerOutfit.save_path = SAVE
	var gear := _gear()
	WorldState.inventory.add("quantonium_armour_oxblood")
	gear._dress_in("quantonium_armour_oxblood", content.get_item("quantonium_armour_oxblood"))
	assert_eq(PlayerOutfit.load_outfit(), { "head": "guard:oxblood", "torso": "guard:oxblood", "legs": "guard:oxblood" })
	gear.free()
