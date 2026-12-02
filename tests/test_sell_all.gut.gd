extends GutTest
## Selling a stack: "Sell one" / "Sell all" buttons on its card (Shift+Enter sells
## the lot), like the cargo droid's "Stash one" / "Stash all". One of a kind keeps
## the single "Sell" button.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const VENDOR := { "id": "test_buyer", "buys": ["*"] }

var content


func before_each() -> void:
	WorldState.reset()
	content = CoreScript.new()
	content.load_from()


func after_each() -> void:
	WorldState.reset()


func _gear() -> GearController:
	var gear := GearController.new()
	gear.content = content
	gear.labels = CoreScript.read_json(GearController.LABELS_PATH).get("labels", {})
	autofree(gear)
	return gear


func _row(rows: Array, id: String) -> Dictionary:
	for r in rows:
		if str(r.id) == id:
			return r
	return {}


func test_a_stack_gets_sell_one_and_sell_all() -> void:
	var gear := _gear()
	WorldState.inventory.add("quartz", 3)
	var row := _row(gear._sell_rows(VENDOR), "sell:quartz")
	assert_eq(str(row.get("alt", "")), "sell_all:quartz", "Shift+Enter sells the lot")
	assert_eq(str(row.get("alt_hint", "")), "Sell all")
	var btns: Array = row.get("buttons", [])
	assert_eq(btns.map(func(b): return str(b.id)), ["sell:quartz", "sell_all:quartz"])
	assert_eq(btns.map(func(b): return str(b.text)), ["Sell one", "Sell all"])


func test_one_of_a_kind_keeps_the_plain_sell_button() -> void:
	var gear := _gear()
	WorldState.inventory.add("quartz")
	var row := _row(gear._sell_rows(VENDOR), "sell:quartz")
	assert_false(row.has("buttons"), "the card's own Sell button")
	assert_false(row.has("alt"))


func test_sell_all_sells_the_whole_stack_in_one_go() -> void:
	var gear := _gear()
	WorldState.inventory.add("quartz", 4)
	var each := Inventory.sell_price(content.get_item("quartz"), VENDOR)
	var before := WorldState.credits
	assert_eq(gear.sell_all("quartz", VENDOR), "sold")
	assert_eq(WorldState.inventory.count("quartz"), 0)
	assert_eq(WorldState.credits, before + each * 4)
	assert_eq(gear._trade_said, "Sold 4 x %s for %d cr" % [str(content.get_item("quartz").label), each * 4])


func test_sell_one_leaves_the_rest() -> void:
	var gear := _gear()
	WorldState.inventory.add("quartz", 4)
	assert_eq(gear.sell_item("quartz", VENDOR), "sold")
	assert_eq(WorldState.inventory.count("quartz"), 3)


func test_the_sell_all_button_on_the_card_sells_the_lot() -> void:
	var gear := _gear()
	gear.menu = TalkCard.new()
	add_child_autofree(gear.menu)
	WorldState.inventory.add("quartz", 2)
	var rows := gear._sell_rows(VENDOR)
	gear.menu.open("Trade", rows, func(id: String): gear._on_trade(id, VENDOR))
	gear.menu.selected = rows.find(_row(rows, "sell:quartz"))
	gear.menu.move_button(1)
	assert_eq(gear.menu.picked_id(), "sell_all:quartz", "D lights Sell all")
	assert_string_contains(gear.menu.hint.text, "Sell all", "the hint names the lit button")
	assert_string_contains(gear.menu.hint.text, "[A]/[D] Button", "and the keys that move between them")
	gear.menu.choose(gear.menu.picked_id())
	assert_eq(gear.last_trade, "sold")
	assert_eq(WorldState.inventory.count("quartz"), 0)


func test_nothing_to_sell_is_not_a_sale() -> void:
	assert_eq(_gear().sell_all("quartz", VENDOR), "")
