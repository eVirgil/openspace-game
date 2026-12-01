extends GutTest
## Issue #944: Mathinilyra's villages are bigger, not much busier, and their lanes
## and stalls are dressed. Each mountain place builds with at least twice the houses
## it had and at most 4 more people, on about 1.5 to 2 times the ground, and still
## passes the town validator; every stall has goods on it (its wares, a sign and
## goods behind the counter); the port city's and the villages' lanes get doorsteps,
## goods and washing, never inside a building; the shared kit leaves it off.

const TownLayout := preload("res://src/systems/world/town_layout.gd")
const TownBuildings := preload("res://src/systems/world/town_buildings.gd")
const TownMarket := preload("res://src/systems/world/town_market.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const CoreScript := preload("res://src/systems/dataload/core_content.gd")

## Each place on main before this issue: its houses, its people (markers with a
## soldier) and its ground (the floors' area, m2).
const BEFORE := {
	"pilgrims_rest": { "houses": 9, "people": 18, "ground": 3600.0 },
	"highfold": { "houses": 4, "people": 12, "ground": 3078.0 },
	"sootwell": { "houses": 10, "people": 18, "ground": 3888.0 },
	"ledge_north": { "houses": 2, "people": 4, "ground": 676.0 },
	"ledge_west": { "houses": 2, "people": 4, "ground": 676.0 },
	"ledge_south_east": { "houses": 2, "people": 4, "ground": 676.0 },
	"ledge_south_west": { "houses": 2, "people": 4, "ground": 676.0 },
}

var st: Dictionary
var sites: Dictionary = {}


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	var planet: Dictionary = PlanetGen.build("port_red", cc)
	st = planet.cfg.settlements
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	for p in st.places:
		var m: Dictionary = spots.get("butte_" + str(p.id), {})
		if not m.is_empty():
			sites[str(p.id)] = Settlements.site(p, st, sp, m)


func _houses(lay: Dictionary) -> int:
	return lay.boxes.filter(func(b): return str(b.get("look", "")).begins_with("hut_") or str(b.get("look", "")).begins_with("tower_")).size()


func _people(lay: Dictionary) -> int:
	return lay.markers.filter(func(m): return m.has("soldier")).size()


func test_every_village_has_at_least_twice_the_houses() -> void:
	assert_eq(sites.size(), BEFORE.size(), "every place has its peak")
	for id in BEFORE:
		var n := _houses(sites[id].lay)
		assert_gte(n, 2 * int(BEFORE[id].houses), "%s: %d houses, was %d" % [id, n, BEFORE[id].houses])


func test_only_a_few_more_people() -> void:
	for id in BEFORE:
		var n := _people(sites[id].lay)
		var was := int(BEFORE[id].people)
		assert_gt(n, was, "%s has a few more people (%d, was %d)" % [id, n, was])
		assert_lte(n, was + 4, "%s: at most 4 more (%d, was %d)" % [id, n, was])


func test_each_village_is_on_one_and_a_half_to_twice_the_ground() -> void:
	for id in BEFORE:
		var r := SettlementGen._floors(sites[id].lay)
		var k := r.size.x * r.size.y / float(BEFORE[id].ground)
		assert_between(k, 1.45, 2.1, "%s: %.2f times the ground" % [id, k])


func test_every_village_still_validates_with_two_stalls() -> void:
	for id in sites:
		var t := TownLayout.new()
		t.load_from_dict(sites[id].lay)
		assert_eq(t.validate(), [], id + " passes every layout rule")
		var stalls: Array = sites[id].lay.boxes.filter(func(b): return str(b.get("look", "")) == "stall")
		assert_eq(stalls.size(), 2, id + " has a second stall")
		if str(sites[id].place.kind) != "town":
			assert_true(sites[id].lay.boxes.any(func(b): return str(b.get("look", "")) == "well"), id + " has a well")


func test_every_stall_has_goods_on_it() -> void:
	var kit := TownBuildings.new(LookMaterials.new(), null)
	var root := Node3D.new()
	add_child_autofree(root)
	var market := TownMarket.new(kit)
	var clutter := TownClutter.new(kit, st.get("clutter", {}))
	var ids: Array = []
	for id in sites:
		var stalls: Array = []
		var backs := {}
		for b in sites[id].lay.boxes:
			var box: Dictionary = (b as Dictionary).duplicate()
			box.id = "%s_%s" % [id, b.id]
			if str(b.get("look", "")) == "stall":
				stalls.append(box)
				ids.append(box.id)
			elif str(b.get("look", "")) == "stall_back":
				backs[box.id] = box
		market.dress(root, stalls, backs)
		clutter.dress(sites[id].lay.boxes, sites[id].lay.markers)
	for sid in ids:
		assert_true(market.wares.has(sid), sid + " has wares on its counter")
	assert_eq(int(clutter.counts.get("sign", 0)), ids.size(), "every stall has its hanging sign")
	assert_gt(int(clutter.counts.get("stall_goods", 0)), ids.size(), "goods stacked behind the counters")


func test_the_port_city_lanes_are_dressed_never_inside_a_building() -> void:
	var town: Dictionary = PlanetGen.build("port_red").town
	var over: Dictionary = PlanetGen.build("port_red").cfg.get("town_kit", {}).get("clutter", {})
	assert_true(TownClutter.wanted(over), "the red planet turns the clutter on")
	var kit := TownBuildings.new(LookMaterials.new(), null)
	var clutter := TownClutter.new(kit, over)
	clutter.dress(town.boxes, town.markers)
	var homes := _houses(town)
	assert_gt(int(clutter.counts.get("doorstep", 0)), homes * 0.6, "most houses have a doorstep (%d of %d)" % [clutter.counts.get("doorstep", 0), homes])
	assert_gt(int(clutter.counts.get("washing", 0)), 0, "washing across the lanes")
	assert_gt(int(clutter.counts.get("jar", 0)) + int(clutter.counts.get("crate", 0)) + int(clutter.counts.get("barrel", 0))
		+ int(clutter.counts.get("planter", 0)), homes / 3, "goods by the doors")
	var inside := 0
	for key in kit._groups:
		for xf in kit._groups[key][2]:
			var p: Vector3 = (xf as Transform3D).origin
			for b in town.boxes:
				if str(b.kind) == "floor" or str(b.get("zone", "")) == "perimeter":
					continue
				var r := TownClutter._rect(b).grow(-0.05)
				if r.has_point(Vector2(p.x, p.z)) and p.y < float(b.max[1]):
					inside += 1
	assert_eq(inside, 0, "no piece stands inside a building, counter or stall")


func test_the_shared_kit_leaves_it_off() -> void:
	assert_false(TownClutter.wanted(), "a town is dressed only when its planet turns the clutter on")
	assert_false(TownClutter.wanted(PlanetGen.build("port_desert").cfg.get("town_kit", {}).get("clutter", {})), "the home port stays as it is")
