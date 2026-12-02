extends GutTest
## The Ledger's item icons: every item in the manifest names an "icon" that exists,
## so no row falls back to InventoryPanel.ICON_FALLBACK (the seeker launcher used
## to: it had no icon and the Ledger drew the carry case).

const CoreContent := preload("res://src/systems/dataload/core_content.gd")


func test_every_item_has_its_own_icon() -> void:
	var content = CoreContent.new()
	assert_true(content.load_from(), "core content loads")
	assert_gt(content.items.size(), 0, "items loaded")
	for id in content.items:
		var it: Dictionary = content.get_item(str(id))
		var path := str(it.get("icon", ""))
		assert_ne(path, "", "%s names an icon" % id)
		assert_ne(path, InventoryPanel.ICON_FALLBACK, "%s has an icon of its own" % id)
		assert_true(ResourceLoader.exists(path), "%s's icon %s exists" % [id, path])


func test_the_pistol_slot_has_its_icon() -> void:
	var path := Inventory.fixed_icon("Pistol")
	assert_ne(path, "", "the pistol slot names an icon")
	assert_true(ResourceLoader.exists(path), "the pistol's icon exists")
