extends GutTest
## The named mountain sets (content/look/desert_landforms.json `mountain_sets`):
## the Heights' peaks are taller and more varied than the four numbered
## versions, any planet stands one by naming it, and the numbered versions keep
## their numbers and their shapes.

const Landforms := preload("res://src/systems/look/desert_landforms.gd")

## [least, most] m to the top shelf, by size class.
const HEIGHTS := {
	"spur": [20.0, 60.0], "mid": [55.0, 90.0], "giant": [100.0, 150.0],
	"tooth": [150.0, 250.0], "mesa": [70.0, 110.0], "terrace": [80.0, 100.0],
}


func _heights() -> Array:
	return Landforms.load_data().mountain_sets.heights.variants


func test_the_heights_set_has_every_size_and_each_fits_its_class() -> void:
	var data := Landforms.load_data()
	var cfg: Dictionary = data.mountain
	var ids := {}
	var sizes := {}
	var tallest := 0.0
	for v in _heights():
		assert_false(ids.has(v.id), "%s: one of a kind" % v.id)
		ids[v.id] = true
		sizes[v.size] = int(sizes.get(v.size, 0)) + 1
		var p := RockMountain.plan(v, cfg)
		var band: Array = HEIGHTS[v.size]
		assert_between(float(p.height), float(band[0]), float(band[1]), "%s: a %s's height" % [v.id, v.size])
		assert_gt((p.tiers as Array).size(), 3, "%s: shelves to climb" % v.id)
		assert_gt((p.caves as Array).size(), 0, "%s: a cave" % v.id)
		# A terrace is a city centre's rock (the Crown's is the widest); the rest pack close.
		assert_lte(float(p.radius), 130.0 if v.size != "terrace" else 370.0, "%s: its foot" % v.id)
		tallest = maxf(tallest, float(p.height))
	for size in HEIGHTS:
		assert_gt(int(sizes.get(size, 0)), 0, "a %s in the set" % size)
	assert_gte(int(sizes.spur) + int(sizes.mid) + int(sizes.giant) + int(sizes.tooth), 12, "a dozen peaks to mix")
	assert_gt(tallest, 200.0, "a spire over 200 m")
	for v in data.mountain_variants:
		assert_lt(float(RockMountain.plan(v, cfg).height), tallest * 0.4, "far taller than the numbered versions")


func test_a_village_mesa_and_a_city_terrace_have_room_on_top() -> void:
	var cfg: Dictionary = Landforms.load_data().mountain
	for v in _heights():
		if v.size != "mesa" and v.size != "terrace":
			continue
		var p := RockMountain.plan(v, cfg)
		var top: Dictionary = p.tiers[-1]
		var least := INF
		for r in top.table:
			least = minf(least, r)
		assert_gt(least, 50.0, "%s: a top wide enough for a village" % v.id)
		if v.size == "terrace":
			for k in range(1, (p.tiers as Array).size()):
				assert_almost_eq(float(p.tiers[k].top) - float(p.tiers[k - 1].top), 20.0, 0.01, "a street every 20 m")


func test_cliff_bands_arches_and_ways() -> void:
	var cfg: Dictionary = Landforms.load_data().mountain
	var arches := 0
	for v in _heights():
		var p := RockMountain.plan(v, cfg)
		for k in v.get("cliff_tiers", []):
			if int(k) + 1 < (p.tiers as Array).size():
				var rise := float(p.tiers[int(k) + 1].top) - float(p.tiers[int(k)].top)
				assert_gte(rise, float(v.cliff_rise[0]) - 0.01, "%s: a cliff over shelf %d" % [v.id, int(k)])
		for a in p.get("arches", []):
			arches += 1
			assert_gte(float(a.clear), 7.0, "%s: room to walk under an arch" % v.id)
		if v.has("ways_to"):
			var ramps := 0
			for pc in p.pieces:
				if str(pc.get("way", "")) == "ramp":
					ramps += 1
			assert_lte(ramps, int(v.ways_to), "%s: ramps on its first shelves only" % v.id)
	assert_gt(arches, 4, "rock gateways in the set")


func test_any_planet_stands_a_named_version_and_the_numbers_stay() -> void:
	var base: Array = Landforms.load_data().mountain_variants
	assert_eq(base.size(), 4, "nobody names one in the shared file: the four numbered versions alone")
	var lf := {
		"planet_mountains": [[40.0, 10.0, "giant_crown"], [42.0, 14.0, 1], [44.0, 18.0, "tooth_king", "the_king"]],
		"course_mountains": [],
		"mountain_clusters": [{ "lat": -30.0, "lon": 90.0, "count": 4, "spread_deg": 6.0, "gap_m": 10.0,
			"versions": ["spur_knob", "mid_fin", 0], "seed": 3 }],
	}
	var planet := { "id": "test_named_mountains", "cfg": { "id": "test_named_mountains", "sphere_radius": 4000.0, "landforms": lf } }
	var d := Landforms.load_for(planet)
	var vs: Array = d.mountain_variants
	for i in base.size():
		assert_eq(hash(vs[i]), hash(base[i]), "version %d is still version %d" % [i, i])
	var named := {}
	for e in d.planet_mountains:
		assert_true(e[2] is int or e[2] is float, "every version a number once loaded")
		assert_lt(int(e[2]), vs.size())
		named[str(vs[int(e[2])].get("id", int(e[2])))] = true
	for id in ["giant_crown", "tooth_king", "spur_knob", "mid_fin"]:
		assert_true(named.has(id), "%s stands on the planet" % id)
	assert_eq((d.planet_mountains as Array).size(), 7, "three placed and a cluster of four")
	assert_eq(str(lf.planet_mountains[0][2]), "giant_crown", "the planet's own file is not written to")
	assert_eq(str(lf.mountain_clusters[0].versions[0]), "spur_knob")


func test_the_home_world_can_use_them_too() -> void:
	var d := Landforms.load_data()
	var n := (d.mountain_variants as Array).size()
	(d.planet_mountains as Array).append([10.0, 20.0, "tooth_horn"])
	Landforms._name_versions(d)
	assert_eq(int(d.planet_mountains[-1][2]), n, "it joins after the numbered versions")
	assert_eq(str(d.mountain_variants[n].id), "tooth_horn")
	var ball := PlanetTerrain.for_planet(PlanetGen.build(PlanetGen.home_id())).sphere
	var spots := Landforms.mountain_spots(d, ball)
	assert_gt(float(spots[(d.planet_mountains as Array).size() - 1].plan.height), 150.0, "a spire on the home ball")
	assert_true(Landforms.set_ids("heights", "tooth").has("tooth_horn"))
	assert_eq(Landforms.set_ids("heights").size(), _heights().size())
