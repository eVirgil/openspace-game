extends GutTest
## Issue #910: the garment merchant in the port market sells whole outfits. A story
## save buys one (credits go, a flag set), tries before it pays, changes at his
## stall or in the settings' Player tab (the Outfits row), the armour on or not
## (issue #996). Oda's tip offers "Get new clothes"; the first outfit bought
## finishes it.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const SAVE := "user://test_garment_merchant_outfit.json"
const PORT := "res://content/core/towns/port_round.json"

var content
var gear: GearController
var player
var avatar: PlayerAvatar
var v: Dictionary


class FakePlayer extends CharacterBody3D:
	var max_health := 100
	var health = preload("res://src/systems/combat/health.gd").new(100)
	var jetpack
	var piloting := false
	var locked := false


class FakeDemo extends Node:
	var gear
	var player_kit
	var town


func before_each() -> void:
	PlayerOutfit.save_path = SAVE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	WorldState.new_game(WorldState.STORY)
	WorldState.credits = 500
	content = CoreContent.new()
	content.load_from()
	player = FakePlayer.new()
	add_child_autofree(player)
	avatar = PlayerAvatar.new()
	player.add_child(avatar)
	gear = GearController.new()
	gear.content = content
	gear.player = player
	gear.labels = CoreContent.read_json(GearController.LABELS_PATH).get("labels", {})
	gear.hud = GearHud.new()
	gear.menu = DroidMenu.new()
	add_child_autofree(gear.hud)
	add_child_autofree(gear.menu)
	gear.sync_gear()        # the scene's first sync: nothing worn yet
	v = content.get_vendor("garment_merchant")


func after_each() -> void:
	gear.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	PlayerOutfit.clear_before()
	PlayerOutfit.save_path = ""
	WorldState.reset()


func _ids(rows: Array) -> Array:
	return rows.map(func(r): return str(r.id))


func _worn(part: String) -> String:
	return str(avatar.worn_outfit().get(part, ""))


func test_he_stands_at_vendor_5_in_the_port_market() -> void:
	assert_eq(str(v.get("location", "")), "port_town")
	assert_eq(str(v.get("marker", "")), "vendor_5")
	var town = JSON.parse_string(FileAccess.get_file_as_string(PORT))
	var m: Array = town.markers.filter(func(mk): return str(mk.id) == "vendor_5")
	assert_eq(m.size(), 1, "his marker")
	assert_eq(str(m[0].soldier), "garment_merchant", "his own keeper")
	assert_false(content.get_soldier("garment_merchant").is_empty(), "on the manifest")
	assert_eq(GlobeMap.vendor_kind("garment_merchant"), "garment", "the map names him")
	assert_eq(str(GlobeMap.cfg().kinds.garment.label), "Garment merchant")


func test_every_outfit_is_wearable_and_none_is_the_armour() -> void:
	assert_eq(PlayerOutfit.shop_outfits().size(), 5, "a starting set of five")
	WorldState.mode = WorldState.FREEPLAY
	for o in PlayerOutfit.shop_outfits():
		var fit: Dictionary = o.outfit
		for part in PlayerOutfit.PARTS:
			assert_false(str(fit[part]).begins_with("guard"), "%s: never the armour's pieces" % o.id)
		assert_eq(PlayerOutfit.sanitize(fit), fit, "%s: every piece and colour is one the kit has" % o.id)


func test_his_menu_buy_try_on_and_back() -> void:
	assert_eq(_ids(gear.trade_options(v)), ["page:buy", "page:change"])
	var rows := gear.trade_options(v, "buy")
	assert_true(_ids(rows).has("try:port_worker"))
	assert_eq(str(rows.back().id), "back")
	gear._on_trade("try:port_worker", v)
	assert_eq(gear.trade_page, "try:port_worker")
	assert_eq(_worn("torso"), "local:blue", "tried on: shown on you before you pay")
	assert_eq(WorldState.credits, 500, "nothing paid yet")
	assert_false(PlayerOutfit.owned("port_worker"))
	gear._on_trade("back", v)
	assert_eq(gear.trade_page, "buy")
	assert_eq(_worn("torso"), "player", "back: your own clothes go back on")
	gear._on_trade("try:cantina_host", v)
	gear._on_trade("", v)
	assert_eq(_worn("torso"), "player", "walking away takes the try-on off too")


func test_a_story_save_buys_and_changes_with_the_armour_on_or_off() -> void:
	# Oda's tip offers the quest.
	Story.event("told:smuggle_1")
	assert_eq(Quests.state("get_clothes"), "open", "offered with smuggle_1")
	assert_eq(str(Quests.cfg("get_clothes").target), "marker:vendor_5")
	# Buy the port worker: the credits go, the flag is set, you wear it.
	gear._on_trade("page:buy", v)
	gear._on_trade("try:port_worker", v)
	gear._on_trade("outfit_buy:port_worker", v)
	assert_eq(gear.last_trade, "bought")
	assert_eq(WorldState.credits, 420, "80 cr")
	assert_true(WorldState.has_flag("outfit_owned_port_worker"))
	assert_eq(Quests.state("get_clothes"), "done", "the first outfit bought finishes it")
	assert_eq(_worn("torso"), "local:blue")
	assert_eq(PlayerOutfit.load_outfit(), { "head": "local:blue", "torso": "local:blue", "legs": "local:blue" },
		"saved to the story outfit file, and sanitize keeps it")
	assert_false(_ids(gear.trade_options(v, "buy")).has("try:port_worker"), "not for sale twice")
	assert_eq(PlayerOutfit.buy("port_worker"), "owned")
	# Change at his stall: your own clothes are always there.
	assert_eq(_ids(gear.trade_options(v, "change")), ["wear:smuggler", "wear:port_worker", "back"])
	gear._on_trade("wear:smuggler", v)
	assert_eq(_worn("torso"), "player", "your own clothes")
	gear._on_trade("wear:port_worker", v)
	assert_eq(_worn("legs"), "local:blue")
	# The armour's pieces stay out of a story save until you have had the armour.
	assert_false(PlayerOutfit.sanitize({ "torso": "guard:gunmetal" }).has("torso"))
	assert_false(PlayerOutfit.pickable().torso.has("guard"))
	# Issue #996: the armour dresses you once; its protection stays whatever you wear.
	WorldState.inventory.add("quantonium_armour")
	assert_eq(gear.toggle_gear(), "attached")
	assert_eq(_worn("torso"), "guard:desert", "put on: dressed in the armour's look")
	assert_eq(player.health.max_hp, 300, "three times the health")
	gear._on_trade("wear:smuggler", v)
	assert_eq(gear._trade_said, "You change into your own clothes.", "no 'when the armour comes off'")
	assert_eq(_worn("torso"), "player", "changed with the armour on: worn at once")
	assert_eq(player.health.max_hp, 300, "and still armoured")
	assert_eq(gear.toggle_gear(), "detached")
	assert_eq(_worn("torso"), "player", "off after a change: you keep what you picked")
	assert_eq(player.health.max_hp, 100)
	gear._on_trade("wear:port_worker", v)
	assert_eq(gear.toggle_gear(), "attached")
	assert_eq(_worn("torso"), "guard:desert", "on again: its look again")
	assert_eq(gear.toggle_gear(), "detached")
	assert_eq(_worn("torso"), "local:blue", "off still in its look: the clothes from before go back on")
	assert_eq(player.health.max_hp, 100)
	# Had once, the armour's pieces are the story save's to pick, every colour.
	assert_true(PlayerOutfit.pickable().torso.has("guard"))
	assert_eq(PlayerOutfit.sanitize({ "torso": "guard:gunmetal" }).get("torso"), "guard:gunmetal")


func test_too_dear_is_said_and_nothing_changes() -> void:
	WorldState.credits = 50
	assert_eq(gear.buy_outfit("cantina_host"), "cant_afford")
	assert_eq(WorldState.credits, 50)
	assert_false(PlayerOutfit.owned("cantina_host"))
	assert_string_contains(str(gear.trade_options(v, "try:cantina_host")[0].text), "you have 50")


func test_the_player_tabs_outfits_row() -> void:
	var panel := DevSettingsPanel.new()
	add_child_autofree(panel)
	var demo := FakeDemo.new()
	autofree(demo)
	demo.gear = gear
	panel.demo = demo
	var page := VBoxContainer.new()
	add_child_autofree(page)
	panel._character_page(page)     # the Player tab's Outfit group (the tabs are built on first open)
	panel.fill_outfits()
	assert_eq(panel.outfit_choices(), ["smuggler"], "nothing bought: only your own clothes")
	assert_true(panel._outfit_note.visible, "and a line pointing to the garment merchant")
	assert_eq(PlayerOutfit.buy("port_worker"), "bought")
	panel.fill_outfits()
	assert_eq(panel.outfit_choices(), ["smuggler", "port_worker"], "what you bought, never what you did not")
	assert_false(panel._outfit_note.visible)
	panel.wear_owned_outfit("port_worker")
	assert_eq(_worn("torso"), "local:blue", "picked in the row: worn at once")
	assert_eq(PlayerOutfit.load_outfit().get("torso"), "local:blue", "and saved")
	panel.wear_owned_outfit("smuggler")
	assert_eq(_worn("torso"), "player", "your own clothes back")
	panel.wear_owned_outfit("port_worker")
	assert_eq(_worn("torso"), "local:blue")
	panel.wear_owned_outfit("cantina_host")
	assert_eq(_worn("torso"), "local:blue", "an outfit you never bought is not yours to wear")


func test_a_story_save_wears_the_smugglers_pieces_plus_owned_outfits() -> void:
	assert_false(PlayerOutfit.pickable().torso.has("local"), "nothing bought: the smuggler's pieces only")
	WorldState.set_flag("outfit_owned_worn_traveller")
	var p := PlayerOutfit.pickable()
	assert_true(p.torso.has("local"), "a bought outfit opens its pieces")
	assert_true((p.torso.local as Array).has("worn_sand"), "every colour of them, the worn cloth too")
	assert_true((p.torso.local as Array).has("blue"), "so the builder can swap colours on it")
	assert_false(p.head.has("nomad"), "an outfit not bought opens nothing")
