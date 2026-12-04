extends GutTest
## The Red Heights on the ground (docs/planets/red_heights/PLAN.md): the red
## world's `heights` block names content/core/heights/port_red.json, written by
## tools/planets/red_heights_layout.py. Its peaks stand through DesertLandforms,
## the planet's places, outposts and roads are where it puts them, the layout's
## sizes are the real plans', and the Heights node (src/systems/world/heights.gd)
## dresses each centre in wedges with every block in the ship's ground.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const City := preload("res://src/systems/world/heights_city.gd")

var planet: Dictionary
var sp: PlanetSphere
var data: Dictionary
var lf: Dictionary
var spots := {}


func _json(path: String):
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	planet = PlanetGen.build("port_red", cc)
	sp = PlanetTerrain.for_planet(planet).sphere
	data = Landforms.heights_of(planet.cfg)
	lf = Landforms.load_for(planet)
	for m in Landforms.mountain_spots(lf, sp):
		spots[str(m.id)] = m


func test_the_planet_names_its_heights_file() -> void:
	assert_true(Heights.on_planet(planet), "the red world has city centres")
	assert_gt((data.peaks as Array).size(), 150)
	assert_eq((data.centres as Array).size(), 3, "the foundry, the old town and Lantern (the Crown comes later)")
	var home = CoreScript.new()
	home.load_from()
	assert_false(Heights.on_planet(PlanetGen.build("port_red", home).cfg.duplicate().merged({ "heights": {} }, true)), "no file, no city")


func test_every_peak_is_a_named_version_and_stands() -> void:
	var names := {}
	for v in lf.mountain_sets.heights.variants:
		names[str(v.id)] = true
	var seen := {}
	for p in data.peaks:
		assert_true(names.has(str(p[2])), "%s is in the heights set" % p[2])
		assert_true(spots.has(str(p[3])), "%s stands on the world" % p[3])
		seen[str(p[2])] = true
	assert_gt(seen.size(), 10, "more than ten shapes of peak")


func test_the_layout_s_sizes_are_the_real_plans() -> void:
	var sizes: Dictionary = _json("res://docs/planets/red_heights/variants.json")
	for v in lf.mountain_sets.heights.variants:
		var plan := RockMountain.plan(v, lf.mountain)
		var s: Dictionary = sizes.get(str(v.id), {})
		assert_false(s.is_empty(), "%s is in variants.json (run tools/planets/heights_variants.gd)" % v.id)
		if s.is_empty():
			continue
		assert_almost_eq(float(s.foot), float(plan.radius), 0.2, "%s: foot" % v.id)
		assert_almost_eq(float(s.height), float(plan.height), 0.2, "%s: height" % v.id)


func test_the_game_puts_a_peak_where_the_layout_drew_it() -> void:
	var layout: Dictionary = _json("res://docs/planets/red_heights/layout.json")
	var n := 0
	for p in layout.peaks:
		var m: Dictionary = spots.get(str(p.id), {})
		if m.is_empty():
			continue
		n += 1
		assert_lt((m.map as Vector2).distance_to(Vector2(float(p.x), float(p.z))), 1.5, "%s on its spot" % p.id)
		assert_almost_eq(float(m.plan.radius), float(p.r), 0.5, "%s: the foot the layout packed" % p.id)
	assert_gt(n, 150)


func test_places_outposts_and_roads_are_the_heights_own() -> void:
	var by := {}
	for p in planet.cfg.settlements.places:
		by[str(p.id)] = p
	for id in data.places:
		var want: Dictionary = data.places[id]
		assert_true(by.has(id), id + " is a place")
		assert_almost_eq(float(by[id].lat), float(want.ll[0]), 0.001)
		assert_almost_eq(float(by[id].lon), float(want.ll[1]), 0.001)
		assert_eq(str(by[id].butte.version), str(want.version), id + ": its peak")
	var lms := {}
	for lm in planet.world.landmarks:
		lms[str(lm.id)] = lm
	for id in data.outposts:
		assert_true(lms.has(id), id + " is on the world")
		assert_almost_eq(float(lms[id].at[0]), float(data.outposts[id][0]), 0.1)
		assert_almost_eq(float(lms[id].at[2]), float(data.outposts[id][1]), 0.1)
	var ids: Array = (planet.cfg.roads.roads as Array).map(func(r): return str(r.id))
	assert_eq(ids, (data.roads as Array).map(func(r): return str(r.id)))


## Peaks of one group lean on each other (a massif), but no peak's middle is
## inside another's foot, and a rock that carries a town or a centre stands clear.
func test_peaks_lean_but_never_swallow_and_city_rocks_stand_clear() -> void:
	var all: Array = []
	for m in spots.values():
		if str(m.id).begins_with("pk_") or str(m.id).begins_with("butte_") or str(m.id).begins_with("centre_"):
			all.append(m)
	var worst := INF
	var clear := INF
	var who := ""
	for i in all.size():
		for j in range(i + 1, all.size()):
			var d := sp.ground_dist(all[i].map, all[j].map)
			var ri := float(all[i].plan.radius)
			var rj := float(all[j].plan.radius)
			worst = minf(worst, d - maxf(ri, rj))
			if not (str(all[i].id).begins_with("pk_") and str(all[j].id).begins_with("pk_")) and d - ri - rj < clear:
				clear = d - ri - rj
				who = "%s / %s" % [all[i].id, all[j].id]
	assert_gt(worst, 0.0, "no peak's middle in another's foot (%.1f m)" % worst)
	assert_gt(clear, 0.0, "a town's or centre's rock stands clear (%.1f m, %s)" % [clear, who])


## The ground under the packed peaks: a round, level pad a peak, the loose
## peaks' soft, a town's or centre's rock firm; and the valley floor has no step.
func test_the_valley_floor_has_no_cliff_between_pads() -> void:
	var sites: Array = Landforms.mountain_flat_sites(planet, sp)
	var soft := sites.filter(func(e): return bool(e.get("soft", false)))
	var firm := sites.filter(func(e): return e.has("round") and not bool(e.get("soft", false)))
	assert_gt(soft.size(), 150, "the loose peaks")
	assert_eq(firm.size(), 8, "the seven towns' rocks and Lantern's")
	for i in firm.size():
		for j in range(i + 1, firm.size()):
			var a: Vector3 = firm[i].round
			var b: Vector3 = firm[j].round
			assert_gt(Vector2(a.x - b.x, a.y - b.y).length(), a.z + b.z, "firm pads never share ground")
	# Along every road, metre by metre: no step a speeder would hit.
	var worst := 0.0
	for r in RoadNetwork.plan(planet, sp):
		var pts: PackedVector2Array = r.pts
		for i in range(1, pts.size()):
			var n := maxi(1, int(pts[i - 1].distance_to(pts[i])))
			var prev := INF
			for k in n + 1:
				var q := pts[i - 1].lerp(pts[i], float(k) / float(n))
				var h := sp.elevation(sp.map_dir(q.x, q.y))
				if prev != INF:
					worst = maxf(worst, absf(h - prev))
				prev = h
	assert_lt(worst, 1.0, "the roads' ground has no step (%.2f m in a metre)" % worst)


func _ground() -> WorldGround:
	PlanetSphere.current = sp
	var g := WorldGround.new()
	g.setup({ "terrain": { "sphere_radius": sp.radius } })
	return g


func test_a_centre_stands_on_its_rock_gate_side_clear() -> void:
	for c in data.centres:
		assert_true(spots.has(str(c.rock)), "%s has its rock" % c.id)
		var e: Dictionary = Heights.site(c, sp, spots[str(c.rock)], 1)
		assert_eq(e.gate, str(c.rock).begins_with("butte_"))
		assert_gt((e.towers as Array).size(), 1, "%s keeps towers" % c.id)
		for t in e.towers:
			var at := Vector2((t.xf as Transform3D).origin.x, (t.xf as Transform3D).origin.z)
			assert_almost_eq((t.xf as Transform3D).origin.y, City.rock_height(e.plan, at), 0.01, "a tower stands on its shelf")
			assert_gt(float(t.h), 29.9)
			if e.gate:
				assert_lt((t.xf as Transform3D).origin.y, float(e.plan.height) - 0.5, "never on the town's own top")
				assert_false(at.x > 0.0 and absf(at.y) < Heights.GATE_KEEP_M, "never in the lift's way")


func test_the_city_builds_in_wedges_with_every_block_in_the_ship_s_ground() -> void:
	var g := _ground()
	var h = Heights.new()
	add_child_autofree(h)
	h.setup(null, g, planet)
	var before := g.boxes.size()
	assert_false(h.build_step(), "the first step is one centre's far version")
	assert_eq(h.centres.size(), 3)
	var n := int(City.data().far.sectors)
	assert_eq((h.centres[0].wedges as Array).size(), n, "a far version a wedge")
	assert_gt(g.boxes.size() - before, 200, "its blocks and towers are in the ship's ground")
	h.build()
	assert_gt(h.boxes, 3000, "three centres of blocks and shacks")
	assert_gt(h.shacks, 2000, "a shanty belt round each")
	for e in h.centres:
		assert_gt(int(e.shacks), 500, "%s has its belt" % e.id)
		assert_gt((e.keep as Array).size(), 3, "and keeps it off its neighbours and roads")
	assert_eq(g.boxes.size() - before, h.boxes)
	assert_gt(h.shapes, 3000, "the near wedges' colliders")
	for e in h.centres:
		for w in e.wedges:
			assert_not_null(w.near, "every wedge has its full version")
			assert_not_null(w.shanty, "and its shacks")
			var far := (w.far as Node3D).find_children("*", "GeometryInstance3D", true, false)
			var near := (w.near as Node3D).find_children("*", "GeometryInstance3D", true, false)
			assert_gt(far.size(), 0)
			assert_lt(far.size(), 18, "the far version is a mesh a material")
			assert_eq((far[0] as GeometryInstance3D).visibility_range_begin, float(City.data().far.far_m))
			assert_eq((near[0] as GeometryInstance3D).visibility_range_end, float(City.data().far.far_m))
			for body in (w.near as Node3D).find_children("*", "StaticBody3D", true, false):
				assert_lte(body.get_child_count(), 48, "colliders in small bodies")
	# A box of the foundry is where its rock is, on the ball.
	# No shack in a road: a speeder's way along every road is clear of them.
	var hits := 0
	for r in RoadNetwork.plan(planet, sp):
		for q in (r.pts as PackedVector2Array):
			var at := sp.surface_at(q.x, q.y)
			if str(g.hit(at + sp.up_at(at) * 1.5, 1.5)).begins_with("heights/"):
				hits += 1
	assert_eq(hits, 0, "the roads run clear through the shanty")
	var b: Dictionary = g.boxes[before]
	var rock: Transform3D = h.centres[0].rock
	assert_lt(((b.xf as Transform3D).origin - rock.origin).length(), 400.0)
	assert_true(str(b.id).begins_with("heights/foundry/"))
