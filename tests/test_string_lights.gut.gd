extends GutTest
## Issue #946: the market's string lights hang above the player's head. The
## villagers are shorter than the player, so a string that cleared them sat at
## face height for the player. Every bulb's bottom is now at least 2.35 m above
## the floor, measured from the tallest walker's height in characters.json.

const TownDemo := preload("res://scenes/town_demo.gd")
const TownMarket := preload("res://src/systems/world/town_market.gd")

const MIN_LOW := 2.35


func after_each() -> void:
	GameFlow.reset()


func _town(planet: String) -> Node:
	GameFlow.reset()
	GameFlow.planet_id = planet
	GameFlow.change_scene = func(_p: String) -> void: pass
	var d = TownDemo.new()
	d.use_look = true
	d.lookdev_mode = true
	d.npc_brains = false
	add_child_autofree(d)
	return d


func _check(planet: String) -> void:
	var d = _town(planet)
	assert_not_null(d.decor, "%s: the town has its decor" % planet)
	if d.decor == null:
		return
	var market = d.decor.market
	assert_not_null(market, "%s: and a market" % planet)
	if market == null:
		return
	assert_gt(market.strings.size(), 0, "%s: strings are hung" % planet)
	for s in market.strings:
		assert_gte(float(s.low) - float(s.floor), MIN_LOW,
			"%s: the string from %s hangs its lowest bulb %.2f m up" % [planet, s.from, float(s.low) - float(s.floor)])
	# The drawn cables agree with the record: no tube dips under the line.
	var low_floor := INF
	for s in market.strings:
		low_floor = minf(low_floor, float(s.floor))
	for mi in _cables(d.decor, []):
		var box: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).mesh.get_aabb()
		assert_gte(box.position.y - low_floor, MIN_LOW - 0.15,
			"%s: a cable's lowest point clears the walkers" % planet)


func _cables(n: Node, out: Array) -> Array:
	if n is MeshInstance3D and str(n.get_meta("decor", "")) == "string_light":
		out.append(n)
	for c in n.get_children():
		_cables(c, out)
	return out


func test_the_clearance_comes_from_the_tallest_walker() -> void:
	assert_gte(TownMarket.lights_low(), MIN_LOW, "1.94 m plus the clearance")


func test_home_port_strings_clear_the_player() -> void:
	_check("")


func test_red_port_strings_clear_the_player() -> void:
	_check("port_red")
