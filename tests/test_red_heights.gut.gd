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
	assert_eq((data.centres as Array).size(), 4, "the Crown, the foundry, the old town and Lantern")
	assert_eq(str(data.centres[0].id), "crown")
	assert_true(data.centres[0].has("road"), "the Crown has the port's road down")
	assert_eq(str(data.crown.rock), str(data.centres[0].rock), "and the ground's drop is round its rock")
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
		assert_eq(e.gate, str(c.rock).begins_with("butte_") or bool(c.get("gate", false)))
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
	var cities := (data.centres as Array).map(func(c): return str(c.id))
	assert_eq(h.centres.size(), cities.size() + (data.villages as Array).size(), "the four centres, then the villages' rocks (issue #1111)")
	var n := int(City.data().far.sectors)
	assert_eq((h.centres[0].wedges as Array).size(), n, "a far version a wedge")
	assert_gt(g.boxes.size() - before, 200, "its blocks and towers are in the ship's ground")
	h.build()
	assert_gt(h.boxes, 4000, "four centres of blocks and shacks")
	assert_gt(h.shacks, 2000, "a shanty belt round each")
	for e in h.centres:
		assert_gt(int(e.shacks), 500 if cities.has(str(e.id)) else 250, "%s has its belt" % e.id)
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
			# (A far block or home wears its near wall, issue #1098: ten walls a
			# look, twelve for the homes, and the Crown wears two looks.)
			assert_lt(far.size(), 48, "the far version is a mesh a material (%d)" % far.size())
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
	assert_true(str(b.id).begins_with("heights/crown/"))
	# The port's road down: meshes a material, colliders in small bodies, and
	# nothing of the city in a speeder's way on it.
	var way: Dictionary = h.centres[0].way
	var root: Node3D = way.root
	assert_lt(root.find_children("*", "GeometryInstance3D", true, false).size(), 6, "deck, trim, posts, heads")
	assert_eq(root.find_children("*", "Light3D", true, false).size(), 0, "its lamps are glows")
	var shapes := 0
	for body in root.find_children("*", "StaticBody3D", true, false):
		assert_lte(body.get_child_count(), 48, "the road's colliders in small bodies")
		shapes += body.get_child_count()
	assert_eq(shapes, Settlements.way_up(way).size() + (way.piers as Array).size(), "every piece and pier is solid")
	var in_way := 0
	var off_deck := 0
	for sg in way.ramp.segments:
		var o: Vector3 = (sg.xf as Transform3D).origin
		var at: Vector3 = (way.rock as Transform3D) * Vector3(o.x, (float(sg.y0) + float(sg.y1)) * 0.5, o.z)
		var up := sp.up_at(at)
		var what := str(g.hit(at + up * 2.6, 2.0))
		if what != "" and not what.contains("/road_"):
			in_way += 1
		# (The road's last piece runs under the bridge's first: half a 9 m piece at 1 in 8, 0.6 m.)
		if absf(g.height_above(at + up * 1.5) - 1.5) > 0.65:
			off_deck += 1
	assert_eq(in_way, 0, "no block, tower or shack in the road down")
	assert_eq(off_deck, 0, "the road down is the ship's ground the whole way")
	# The skyway: meshes a material, glows for lights, colliders in small bodies,
	# and its deck and ramps a speeder's ground with nothing of the city in them.
	var sky: Dictionary = h.sky
	var sroot: Node3D = sky.root
	assert_lt(sroot.find_children("*", "GeometryInstance3D", true, false).size(), 8, "deck, ramp, trim, two glow strips, dashes")
	assert_eq(sroot.find_children("*", "Light3D", true, false).size(), 0, "its strips are glows")
	shapes = 0
	for body in sroot.find_children("*", "StaticBody3D", true, false):
		assert_lte(body.get_child_count(), 48, "the skyway's colliders in small bodies")
		shapes += body.get_child_count()
	assert_eq(shapes, (sky.pieces as Array).size() + (sky.piers as Array).size(), "every piece and pier is solid")
	var lines: Array = [sky.path]
	for r in sky.ramps:
		lines.append((r.path as PackedVector3Array).slice(1))   # a kerb closes the lane's first metre
	in_way = 0
	off_deck = 0
	var what_in := ""
	for line: PackedVector3Array in lines:
		for at in line:
			var up := sp.up_at(at)
			var what := str(g.hit(at + up * 2.6, 2.0))
			if what != "" and not what.contains("/road_"):
				in_way += 1
				what_in = what
			if absf(g.height_above(at + up * 1.5) - 1.5) > 0.6:
				off_deck += 1
	assert_eq(in_way, 0, "no block, tower, shack or pier in the skyway (%s)" % what_in)
	assert_eq(off_deck, 0, "the skyway is the ship's ground the whole way")


## The Crown: the port keeps its floor on a rock 80 m over the valley floor,
## the rock's top hidden a hand under it, its foot on a level floor of sand.
func test_the_crown_holds_the_port_over_the_valley() -> void:
	var crown: Dictionary = Landforms.crown_of(planet.cfg)
	assert_false(crown.is_empty())
	var m: Dictionary = spots[str(data.crown.rock)]
	var rock: Transform3D = Heights.rock_frame(sp, m)
	var plan: Dictionary = m.plan
	assert_almost_eq(rock.origin.y, float(crown.base_y), 0.01, "the rock's foot is the valley floor")
	assert_lt(rock.origin.y, -75.0)
	var over := 0.0
	var top_out := INF
	var floor_off := 0.0
	var foot_off := 0.0
	var pits: Array = []           ## the landing pits and the sand's slope down into them
	for b in planet.town.boxes:
		if str(b.kind) == "bowl":
			pits.append(Rect2(float(b.min[0]), float(b.min[2]), float(b.max[0]) - float(b.min[0]),
				float(b.max[2]) - float(b.min[2])).grow(sp.sink_ramp + 2.5))   # the dip starts 2 m out (the sphere's `grow`), then the ramp
	for i in 72:
		var a := TAU * float(i) / 72.0
		for r0: float in [0.0, 60.0, 120.0, 180.0, 210.0]:
			var q := Vector2.from_angle(a) * r0
			var gy := sp.surface_at(q.x, q.y).y
			if pits.any(func(pr): return (pr as Rect2).has_point(q)):
				continue               # a landing pit: the sand is dug out under it (its own test)
			floor_off = maxf(floor_off, absf(gy))
			top_out = minf(top_out, gy - (rock.origin.y + City.rock_height(plan, q)))
		var r := float(crown.rim) + float(crown.fall) + 1.0
		while r < float(crown.pad):
			var q := Vector2.from_angle(a) * r
			var gy := sp.surface_at(q.x, q.y).y
			over = maxf(over, gy - (rock.origin.y + City.rock_height(plan, q)))
			foot_off = maxf(foot_off, absf(gy - float(crown.base_y)))
			r += 9.0
	assert_lt(floor_off, 0.5, "the port's plateau is its floor (%.2f m)" % floor_off)
	assert_gt(top_out, 0.3, "the rock's top never shows through the port's ground (%.2f m under)" % top_out)
	assert_lt(over, 0.05, "past the rim the sand is never over the rock (%.2f m)" % over)
	assert_lt(foot_off, 0.05, "the valley floor round the foot is level (%.2f m)" % foot_off)


## From the port's streets the plateau hides what stands low round the Crown:
## those parts are not drawn while the eye is up there, and the rule never
## hides what the eye could see over the rim.
func test_the_crown_s_low_city_is_not_drawn_from_the_port() -> void:
	var c: Dictionary = data.centres[0]
	var e: Dictionary = Heights.site(c, sp, spots[str(c.rock)], 1)
	assert_true(e.has("hide"), "the Crown hides its low city from its top")
	var hide: Dictionary = e.hide
	var rock: Transform3D = e.rock
	var crown: Dictionary = Landforms.crown_of(planet.cfg)
	# The worst eye that still hides (furthest out, highest, with the ease a
	# hidden state gets), looking over the rim: where the nearest thing can
	# stand (the top tier's wall), its line is over everything called low.
	var tiers: Array = e.plan.tiers
	var inner := INF
	for i in 72:
		inner = minf(inner, RockMountain.wall(tiers[-1], TAU * float(i) / 72.0, float(e.plan.height)))
	var rim := float(crown.rim)
	var line := (float(hide.under) + 1.5) * (rim - inner) / (rim - float(hide.within) - 4.0)
	assert_gt(line, float(hide.low_y) - float(hide.top), "nothing hidden shows over the rim (line %.1f m, low %.1f m)" % [line, float(hide.low_y) - float(hide.top)])
	assert_true(Heights.on_top(hide, rock, rock * Vector3(100.0, float(hide.top) + 2.0, 40.0), false), "in the port's streets")
	assert_false(Heights.on_top(hide, rock, rock * Vector3(100.0, float(hide.top) + 30.0, 40.0), true), "not from a ship over it")
	assert_false(Heights.on_top(hide, rock, rock * Vector3(float(hide.within) + 20.0, float(hide.top) + 2.0, 0.0), true), "not from the rim")
	assert_false(Heights.on_top(hide, rock, rock * Vector3(300.0, 22.0, 0.0), true), "not from a shelf street")
	# A wedge keeps its low parts as a node of their own.
	var h = Heights.new()
	add_child_autofree(h)
	h.setup(null, _ground(), planet)
	h.build()
	var lows := 0
	for w in h.centre("crown").wedges:
		if w.get("low") != null:
			lows += (w.low as Node3D).find_children("*", "GeometryInstance3D", true, false).size()
			assert_true((w.low as Node3D).visible, "drawn until the eye is on the top")
	assert_gt(lows, 12, "every wedge of the Crown has its low parts apart")
	for id in ["foundry", "old_town", "lantern"]:
		for w in h.centre(id).wedges:
			assert_null(w.get("low"), "the other centres are one piece a wedge")


## The port's road down: a mountain town's lit road, from outside the gate to
## the valley floor, and the valley's roads leave from its foot.
func test_the_port_s_road_goes_down_to_the_valley_roads() -> void:
	var c: Dictionary = data.centres[0]
	var w: Dictionary = Heights.way_of(c, sp, spots[str(c.rock)])
	var rock: Transform3D = w.rock
	var b: Dictionary = w.ramp.bridge
	var start := rock * Vector3(float(b.x0) + 1.0, float(b.y), 0.0)
	assert_almost_eq(start.y, sp.surface_at(start.x, start.z).y, 0.3, "its bridge leaves from the port's ground")
	assert_almost_eq(float(w.ramp.y0), 0.0, 0.3, "and its foot is on the valley floor")
	for sg in w.ramp.segments:
		assert_lt((float(sg.y1) - float(sg.y0)) / float(sg.len), float(c.road.grade) + 0.01, "never steeper than its grade")
	Heights.way_piers(w, sp, RoadNetwork.plan(planet, sp))
	assert_gt((w.piers as Array).size(), 20, "it stands on piers")
	for r in RoadNetwork.plan(planet, sp):
		for q in (r.pts as PackedVector2Array):
			for p in w.piers:
				var at := rock * (p[0] as Transform3D).origin
				assert_gt(Vector2(at.x - q.x, at.z - q.y).length(), 6.0, "no pier on a valley road (%s)" % r.id)
	var ends := RoadNetwork.road_ends(planet, sp)
	assert_true(bool(ends.port.get("junction", false)), "the port's end is the road's foot")
	var a0 := float(w.ramp.start_angle)
	var foot := rock * Vector3(cos(a0) * float(w.ramp.radius), 0.0, sin(a0) * float(w.ramp.radius))
	assert_lt((ends.port.at as Vector2).distance_to(Vector2(foot.x, foot.z)), 40.0)
	for r in planet.cfg.roads.roads:
		assert_true(ends.has(str(r.from)) and ends.has(str(r.to)), "%s joins places, junctions or the port" % r.id)
	var out := {}
	for r in planet.cfg.roads.roads:
		if str(r.from) == "port":
			out[str(r.id)] = true
	assert_gt(out.size(), 2, "roads leave the foot west, east and north")


## The skyway: one level loop of short pieces round the Crown and north between
## the Foundry and the Lantern, 60 m over the valley floor, on piers that stand
## off the valley's roads; three merge ramps spiral down to those roads; and the
## port's road down slips onto the deck where it passes the deck's height.
func test_the_skyway_is_a_level_loop_with_merge_ramps_and_a_slip() -> void:
	var roads := RoadNetwork.plan(planet, sp)
	var c: Dictionary = data.centres[0]
	var way: Dictionary = Heights.way_of(c, sp, spots[str(c.rock)])
	var lamps := (way.ramp.lamps as Array).size()
	var sky: Dictionary = Heights.skyway_of(data, sp, spots.values(), roads, [way])
	assert_false(sky.is_empty(), "the red world has a skyway")
	var loop: PackedVector3Array = sky.path
	var n := loop.size()
	assert_gt(n, 200)
	var km := 0.0
	var longest := 0.0
	var steepest := 0.0
	var low := INF
	var high := 0.0
	var bend := 0.0
	for i in n:
		var a := loop[i]
		var b := loop[(i + 1) % n]
		var up := sp.up_at((a + b) * 0.5)
		km += a.distance_to(b) / 1000.0
		longest = maxf(longest, a.distance_to(b))
		steepest = maxf(steepest, absf((b - a).dot(up)) / a.distance_to(b))
		var q := sp.world_to_map(a)
		var over := (a - sp.surface_at(q.x, q.y)).dot(up)
		low = minf(low, over)
		high = maxf(high, over)
		bend = maxf(bend, (a - loop[posmod(i - 1, n)]).angle_to(b - a))
	assert_gt(km, 2.5, "a loop of %.2f km" % km)
	assert_lt(longest, 13.0, "in short pieces, the last joined to the first (%.1f m)" % longest)
	assert_lt(steepest, 0.002, "level as a speeder feels it (%.5f)" % steepest)
	assert_gt(low, 50.0, "high over the valley floor (%.1f m)" % low)
	assert_lt(high, 72.0, "and never a tower's height over it (%.1f m)" % high)
	assert_lt(bend, 0.2, "no bend tighter than a speeder takes at speed (%.2f rad a piece)" % bend)
	# No tall peak in the deck, and it clears every centre's shelf under it.
	var half := float(sky.width) * 0.5
	for m in spots.values():
		var tall := float(m.plan.height) > 45.0
		var shelves := str(m.id).begins_with("centre_") or str(m.id).begins_with("butte_")
		if not tall or (m.map as Vector2).length() > 900.0:
			continue
		var f := Heights.rock_frame(sp, m)
		var inv := f.affine_inverse()
		for p in loop:
			var q := sp.world_to_map(p)
			if q.distance_to(m.map) > float(m.plan.radius) + half:
				continue
			assert_true(shelves, "%s is a tall peak in the deck" % m.id)
			if not shelves:
				break
			var l := inv * p
			assert_gt(l.y - float(sky.thick) - City.rock_height(m.plan, Vector2(l.x, l.z)), 4.0, "the deck clears %s's shelf" % m.id)
	# Its piers: often enough, never on a valley road.
	var piers := 0
	for b in sky.piers:
		if str(b[2]) != "pier":
			continue
		piers += 1
		var at := sp.world_to_map((b[0] as Transform3D).origin)
		for r in roads:
			for q: Vector2 in r.pts:
				if q.distance_to(at) < 6.0:
					fail_test("a pier on %s" % r.id)
	assert_gt(piers, 60, "a pier about every 40 m")
	# Three merge ramps: a lane beside the deck, a spiral down, a foot on the
	# ground by a valley road, never steep.
	assert_eq((sky.ramps as Array).size(), 3)
	for r in sky.ramps:
		var path: PackedVector3Array = r.path
		var top := path[0]
		var foot := path[path.size() - 1]
		var near_deck := INF
		for p in loop:
			near_deck = minf(near_deck, p.distance_to(top))
		assert_almost_eq(near_deck, half + float(sky.ramp_width) * 0.5, 1.0, "%s: its lane starts beside the deck" % r.id)
		var fq := sp.world_to_map(foot)
		assert_almost_eq((foot - sp.surface_at(fq.x, fq.y)).dot(sp.up_at(foot)), 0.05, 0.2, "%s: its foot is on the ground" % r.id)
		assert_gt((top - foot).dot(sp.up_at(top)), 50.0, "%s comes down from the deck" % r.id)
		# In the air it is never steep; from its foot on it is the ground's own slope.
		var worst := 0.0
		for i in range(1, int(r.foot) + 1):
			var d := path[i] - path[i - 1]
			var rise := absf(d.dot(sp.up_at(path[i])))
			worst = maxf(worst, rise / maxf(0.01, sqrt(maxf(0.0, d.length_squared() - rise * rise))))
		assert_lt(worst, 0.25, "%s is never steep (%.3f)" % [r.id, worst])
		assert_gt(path.size() - int(r.foot), 3, "%s runs out along the ground" % r.id)
		for i in range(int(r.foot), path.size() - 1):
			for side in ["l", "r"]:
				for p in sky.pieces:
					if str(p.id) == "road_%s%03d_kerb_%s" % [str(r.id).substr(0, 1), i, side]:
						fail_test("%s has a kerb on the ground at %d" % [r.id, i])
		var by_road := INF
		for road in roads:
			for q: Vector2 in road.pts:
				by_road = minf(by_road, q.distance_to(fq))
		assert_lt(by_road, 25.0, "%s lands by a valley road (%.1f m)" % [r.id, by_road])
	# The slip: the road down's kerb is open, sloped pieces join it to the deck,
	# the deck's kerb is open there and no lamp stands in the gap.
	var slip: Dictionary = sky.slip
	assert_false(slip.is_empty(), "the port's road down joins the deck")
	var open := 0
	for sg in way.ramp.segments:
		if sg.get("open", false):
			open += 1
	assert_eq(open, int(slip.count))
	var joins := 0
	var kerbs := {}
	for p in sky.pieces:
		if str(p.id).begins_with("road_x"):
			joins += 1
		elif str(p.id).begins_with("road_s") and str(p.kind) == "wall":
			kerbs[str(p.id)] = true
	assert_eq(joins, open * 2, "two sloped pieces a segment")
	assert_lt((way.ramp.lamps as Array).size(), lamps, "no lamp post in the gap")
	var gap := 0
	var j := 0
	for k in n:
		if loop[k].distance_squared_to(slip.at) < loop[j].distance_squared_to(slip.at):
			j = k
	for side in ["l", "r"]:
		if not kerbs.has("road_s%03d_kerb_%s" % [j, side]):
			gap += 1
	assert_eq(gap, 1, "the deck's kerb is open on the road's side only")
	assert_lt(absf((loop[j] - (slip.at as Vector3)).dot(sp.up_at(loop[j]))), 2.0, "where the road is at the deck's height")


## The port on the Crown has no wall (issue #1111): its streets run out into
## the quarter where the gates were, the way points stay, and what stands in
## it is the city's: tower houses on both sides and the ranch's casa.
func test_the_port_has_no_wall_and_city_houses() -> void:
	var town: Dictionary = planet.town
	var tl = load("res://src/systems/world/town_layout.gd").new()
	tl.load_from_dict(town)
	assert_eq(tl.validate(), [], "the town is still a valid town")
	var walls := 0
	var lintels := 0
	var villas := 0
	var plain := 0
	var towers := 0
	var tower_sides := {}
	for b in town.boxes:
		var id := str(b.id)
		if id.begins_with("wall_") or str(b.get("zone", "")) == "perimeter":
			walls += 1
		if id.ends_with("_lintel") and id.begins_with("gate_"):
			lintels += 1
		if b.has("look") and str(b.look).begins_with("hut_"):
			if b.has("villa"):
				villas += 1
			else:
				plain += 1
		if b.has("look") and str(b.look).begins_with("tower_"):
			towers += 1
			tower_sides[signf(float(b.min[2]) + float(b.max[2]))] = true
	assert_eq(walls, 0, "no piece of a wall")
	assert_eq(lintels, 0, "and no gate's lintel")
	assert_gt(villas, 12, "the ranch's casa between the towers (%d)" % villas)
	assert_eq(plain, 0, "no plain hut in the port")
	assert_gt(towers, 50, "tower houses, more than anything else (%d)" % towers)
	assert_gt(towers, villas * 2)
	assert_true(tower_sides.has(1.0) and tower_sides.has(-1.0), "on both sides of the main street")
	var ways := 0
	for m in town.markers:
		if str(m.id).begins_with("gate_"):
			ways += 1
	assert_gte(ways, 8, "a way point where every gate was: the quarter's avenues start at them")
	var ids_here := {}
	for b in town.boxes:
		ids_here[str(b.id)] = true
	assert_true(ids_here.has("gate_apron"), "the apron is still there")
	# Another planet's town keeps its plain three walls.
	var other: Dictionary = PlanetGen.build("port_tide", CoreScript.shared())
	var ids := {}
	for b in other.get("town", {}).get("boxes", []):
		ids[str(b.id)] = true
	if ids.has("wall_east") or ids.has("wall_north"):
		assert_true(ids.has("wall_north") and ids.has("wall_south") and ids.has("wall_west"), "another planet's wall is whole")
		assert_false(ids.has("wall_north_1"))


## The sand lies under the Crown's paving outside the wall, as it does under
## the town's own, and the road down leaves from that paving.
func test_the_sand_lies_under_the_crown_s_paving() -> void:
	var crown: Dictionary = Landforms.crown_of(planet.cfg)
	assert_gt(float(crown.under), 0.05)
	assert_almost_eq(sp.crown_under, float(crown.under), 0.0001)
	for q: Vector2 in [Vector2(0, 150), Vector2(-190, 20), Vector2(140, -160), Vector2(200, 0), Vector2(60, 200)]:
		assert_almost_eq(sp.surface_at(q.x, q.y).y, -float(crown.under), 0.005, "the sand at %s" % q)
		assert_almost_eq(sp.plateau_at(q.x, q.y).y, 0.0, 0.3, "the floor over it")
		assert_almost_eq(sp.paving_over(q.x, q.y), float(crown.under), 0.0001)
	assert_eq(sp.paving_over(0.0, 0.0), 0.0, "none inside the town")
	assert_eq(sp.paving_over(0.0, 400.0), 0.0, "none off the top")
	var c: Dictionary = data.centres[0]
	var m: Dictionary = spots[str(c.rock)]
	var w: Dictionary = Heights.way_of(c, sp, m)
	var top := ((w.rock as Transform3D) * Vector3(float(c.road.from_m) + 3.0, float(w.height), 0.0)).y
	assert_almost_eq(top, float(c.road.lift_m), 0.02, "the road's deck is lift_m over the paving (%.3f)" % top)


## The Crown's top outside the wall: the port's small homes in tight rows
## round it, out to the rim, on one paving that is the floor.
func test_the_crown_s_top_is_a_quarter_of_small_homes_round_the_wall() -> void:
	var c: Dictionary = data.centres[0]
	var e: Dictionary = Heights.site(c, sp, spots[str(c.rock)], 1)
	var q: Dictionary = Heights.quarter_of(c, sp, e, planet.town, data.crown, Heights.life_of(planet, "crown"))
	assert_false(q.is_empty(), "the Crown has a quarter")
	var rock: Transform3D = e.rock
	assert_almost_eq((rock * Vector3(0.0, float(q.y), 0.0)).y, 0.0, 0.01, "it stands on the town's floor, not the sand under it")
	assert_eq((q.gates as Array).size(), 9, "the main gate and the eight new ways")
	var qd: Dictionary = City.data().quarter
	var mats := LookMaterials.new()
	mats.style = TownStyle.parse("red_rock")
	var kits: Array = []
	var Kit = load("res://src/systems/world/town_buildings.gd")
	for i in int(City.data().far.sectors):
		kits.append(Kit.new(mats, null))
	var st: Dictionary = City.quarter(kits, mats, rock, q, int(e.seed), true)
	assert_gt(int(st.homes), 900, "a dense quarter (%d homes)" % int(st.homes))
	assert_eq((st.boxes as Array).size(), int(st.homes), "far, a box a home")
	var rect: Rect2 = q.rect
	var street := rect.grow(float(qd.wall_street_m) - 0.05)
	var in_street := 0
	var off_rim := 0
	var in_avenue := 0
	var in_apron := 0
	var by_side := { "n": 0, "s": 0, "e": 0, "w": 0 }
	for b in st.boxes:
		var xf: Transform3D = b[0]
		var sz: Vector3 = b[1]
		var p := Vector2(xf.origin.x, xf.origin.z)
		by_side["n" if p.y > rect.end.y else ("s" if p.y < rect.position.y else ("e" if p.x > 0.0 else "w"))] += 1
		for sx in [-0.5, 0.5]:
			for sz2 in [-0.5, 0.5]:
				var k3: Vector3 = xf * Vector3(sz.x * sx, 0.0, sz.z * sz2)
				var k := Vector2(k3.x, k3.z)
				if street.has_point(k):
					in_street += 1
				var kc: Vector2 = k - (q.centre as Vector2)
				if kc.length() > City.terrace_edge(q, kc.angle()) - float(qd.edge_m) + 0.05:
					off_rim += 1
				for g in q.gates:
					var v: Vector2 = k - (g[0] as Vector2)
					if v.dot(g[1]) > 0.0 and absf(v.dot((g[1] as Vector2).orthogonal())) < float(qd.avenue_m) * 0.5 - 0.05:
						in_avenue += 1
		for cr in q.clear:
			if (cr as Rect2).has_point(p):
				in_apron += 1
	assert_eq(in_street, 0, "the street along the wall is clear")
	assert_eq(off_rim, 0, "every home is inside the rim's walk")
	assert_eq(in_avenue, 0, "an avenue runs out from every gate")
	assert_eq(in_apron, 0, "the main gate's apron is clear")
	for side in by_side:
		assert_gt(int(by_side[side]), 100, "homes all the way round (%s: %d)" % [side, int(by_side[side])])
	# The paving is the floor: its boxes cover the top from the wall to its edge.
	var boxes: Array = City.terrace_boxes(q)
	assert_lt(boxes.size(), 200, "in a few big pieces (%d)" % boxes.size())
	var hole: Rect2 = q.hole
	var bare := 0
	var tried := 0
	for i in 2400:
		var a := TAU * City._h(i, 1, 9)
		var r := City._h(i, 2, 9) * (City.terrace_edge(q, a) - 2.0)
		var p: Vector2 = (q.centre as Vector2) + Vector2.from_angle(a) * r
		if hole.has_point(p):
			continue
		tried += 1
		var on := false
		for b in boxes:
			var l: Vector3 = (b[0] as Transform3D).affine_inverse() * Vector3(p.x, (b[0] as Transform3D).origin.y, p.y)
			if absf(l.x) <= (b[1] as Vector3).x * 0.5 and absf(l.z) <= (b[1] as Vector3).z * 0.5:
				on = true
				break
		if not on:
			bare += 1
	assert_gt(tried, 900)
	assert_eq(bare, 0, "no hole in the ship's ground up to 2 m from the ragged edge")
	for b in boxes:
		assert_almost_eq((b[0] as Transform3D).origin.y + (b[1] as Vector3).y * 0.5, float(q.y), 0.001, "level with the town's floor")
	var tm: ArrayMesh = City.terrace_mesh(q)
	assert_almost_eq(tm.get_aabb().end.y, float(q.y), 0.001, "the paving's top is that floor")
	# In the world: built by sight like the rest, a mesh a material, the homes
	# solid in small bodies, only their bodies throwing a shadow.
	var g := _ground()
	var h = Heights.new()
	add_child_autofree(h)
	h.setup(null, g, planet)
	h.build()
	var ce: Dictionary = h.centre("crown")
	assert_between(int(ce.homes), int(st.homes) - 40, int(st.homes), "all of them but what the skyway's piers and towers keep off")
	assert_not_null(ce.get("terrace"), "the paving stands")
	var floors := (ce.terrace as Node3D).find_children("*", "CollisionShape3D", true, false)
	assert_eq(floors.size(), 1, "what walks on it stands on the paving itself, one shape")
	assert_true((floors[0] as CollisionShape3D).shape is ConcavePolygonShape3D)
	var casting := 0
	var quiet := 0
	for w in ce.wedges:
		assert_not_null(w.get("quarter"), "every wedge has its part of the quarter")
		var root: Node3D = w.quarter
		assert_true(root.visible, "never hidden from the top")
		var meshes := root.find_children("*", "GeometryInstance3D", true, false)
		assert_lt(meshes.size(), 40, "a mesh a material (%d)" % meshes.size())
		for gi in meshes:
			if (gi as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				quiet += 1
			else:
				casting += 1
		for body in root.find_children("*", "StaticBody3D", true, false):
			assert_lte(body.get_child_count(), 48, "colliders in small bodies")
	assert_gt(casting, 5, "the homes' bodies throw shadows")
	assert_gt(quiet, 10, "their doors, windows and trim do not (%d of %d)" % [quiet, quiet + casting])
	# A walker on the paving stands on the ship's ground at the town's level.
	for at2: Vector2 in [Vector2(0, 118), Vector2(-200, -68), Vector2(120, -180), Vector2(-175, 150), Vector2(0, 240)]:
		var at := Vector3(at2.x, 1.5, at2.y)
		assert_almost_eq(g.height_above(at), 1.5, 0.05, "the floor at %s" % at2)


## The Crown's landing bay: two of the home port's Pit inside the wall, one each
## side of the main street, lined in the panelled metal, with the sand and the
## rock open under them.
func test_the_crown_s_bay_is_two_metal_lined_pits_inside_the_wall() -> void:
	var town: Dictionary = planet.town
	var home_bowl := {}
	for b in _json("res://content/core/towns/port_round.json").boxes:
		if str(b.kind) == "bowl":
			home_bowl = b
	var bowls: Array = town.boxes.filter(func(b): return str(b.kind) == "bowl")
	assert_eq(bowls.size(), 2, "two pits")
	var by_id := {}
	for b in town.boxes:
		by_id[str(b.id)] = b
	var bd: Dictionary = town.bounds
	for b in bowls:
		assert_almost_eq(float(b.max[0]) - float(b.min[0]), float(home_bowl.max[0]) - float(home_bowl.min[0]), 0.01, "as wide as the home Pit")
		assert_almost_eq(float(b.max[2]) - float(b.min[2]), float(home_bowl.max[2]) - float(home_bowl.min[2]), 0.01)
		assert_almost_eq(float(b.min[1]), float(home_bowl.min[1]), 0.01, "and as deep")
		assert_eq(str(b.get("lining", "")), "metal", "lined in metal")
		assert_true(float(b.min[0]) > float(bd.min[0]) + 8.0 and float(b.max[0]) < float(bd.max[0]) - 8.0
			and float(b.min[2]) > float(bd.min[1]) + 8.0 and float(b.max[2]) < float(bd.max[1]) - 8.0, "inside the wall")
		assert_eq((b.gaps as Array).size(), 3, "three ramps up, one of them to the main street")
		for g in b.gaps:
			assert_eq(str(by_id.get(str(g), {}).get("kind", "")), "ramp", "%s is a ramp" % g)
		# No ground-level floor lies over the pit, and the floor round it is metal too.
		for f in town.boxes:
			if str(f.kind) != "floor" or float(f.max[1]) < -0.1:
				continue
			var over := float(f.min[0]) < float(b.max[0]) and float(b.min[0]) < float(f.max[0]) \
				and float(f.min[2]) < float(b.max[2]) and float(b.min[2]) < float(f.max[2])
			assert_false(over, "%s lies over %s" % [f.id, b.id])
	assert_gt(float(bowls[0].min[2]), 6.0, "one north of the main street")
	assert_lt(float(bowls[1].max[2]), -6.0, "one south of it")
	assert_eq(town.boxes.filter(func(b): return str(b.id).begins_with("bay_ring_") and str(b.get("lining", "")) == "metal").size(), 8,
		"the floor round each pit is the same metal")
	# The north pit is the port's own: your ship's pad, the spare pad and the spawn.
	assert_false(by_id.ship.has("ship"), "bay 1 is the player's pad")
	assert_eq(str(by_id.spare_pad.kind), "pad")
	assert_true(by_id.ship_b.has("ship"), "the south pit's bay 1 holds a parked ship")
	var spawn := {}
	for m in town.markers:
		if str(m.id) == "player_spawn":
			spawn = m
	assert_almost_eq(float(spawn.pos[1]), -6.0, 0.01, "you wake on the pit floor")
	assert_true(float(spawn.pos[0]) > float(bowls[0].min[0]) and float(spawn.pos[0]) < float(bowls[0].max[0])
		and float(spawn.pos[2]) > float(bowls[0].min[2]) and float(spawn.pos[2]) < float(bowls[0].max[2]), "in the north pit")
	# The decor lines them in the hull's panelled metal, where the home Pit is plaster.
	var decor = load("res://src/systems/world/town_decor.gd").new()
	decor.mats = LookMaterials.new()
	var tl = load("res://src/systems/world/town_layout.gd").new()
	tl.load_from_dict(town)
	assert_eq((decor.material_for(tl, bowls[0]) as ShaderMaterial).shader, LookMaterials.HULL, "a wall of metal panels")
	for id in ["bay_ring_n", "pit_floor", "pit_floor_b", "ramp_st", "ramp_ne_b"]:
		assert_eq((decor.material_for(tl, by_id[id]) as ShaderMaterial).shader, LookMaterials.PAD_METAL, "%s is the pads' tread plate" % id)
	assert_eq((decor.material_for(tl, home_bowl) as ShaderMaterial).shader, LookMaterials.PLASTER, "the home Pit keeps its plaster")
	decor.free()
	# Under each pit the sand is dug out and the rock's top is open: its floor
	# is the lowest thing there.
	var m: Dictionary = spots[str(data.crown.rock)]
	var rock: Transform3D = Heights.rock_frame(sp, m)
	var surf: Dictionary = RockMountain.top_surface(m.plan)
	var sand_over := -INF
	var rock_over := -INF
	for b in bowls:
		var c := Vector2((float(b.min[0]) + float(b.max[0])) * 0.5, (float(b.min[2]) + float(b.max[2])) * 0.5)
		var r := (float(b.max[0]) - float(b.min[0])) * 0.5
		for i in 24:
			for k: float in [0.0, 0.5, 0.97]:
				var q := c + Vector2.from_angle(TAU * float(i) / 24.0) * r * k
				sand_over = maxf(sand_over, sp.surface_at(q.x, q.y).y)
				rock_over = maxf(rock_over, rock.origin.y + City.rock_height(m.plan, q))
				rock_over = maxf(rock_over, rock.origin.y + RockMountain.top_at(surf, q.x, q.y, INF))
	assert_lt(sand_over, -6.5, "the sand is under the pit's floor (%.2f)" % sand_over)
	assert_lt(rock_over, -7.0, "and so is the rock (%.2f)" % rock_over)


## T-88 keeps the Crown's north pit: T-89's shop to the last number, his own
## name, look and words, and this planet's story.
func test_t88_runs_t89_s_shop_in_the_crown_s_pit_with_his_own_story() -> void:
	var town: Dictionary = planet.town
	assert_eq(str(town.get("salesman", "")), "t88", "the town's salesman")
	var marks: Array = town.markers.filter(func(m): return str(m.id) == "t88")
	assert_eq(marks.size(), 1, "he has a spot")
	assert_eq(str(marks[0].role), "interact")
	assert_almost_eq(float(marks[0].pos[1]), -6.0, 0.01, "on the pit floor")
	var t88: Dictionary = _json("res://content/core/npcs/t88.json")
	var t89: Dictionary = _json("res://content/core/npcs/t89.json")
	assert_eq(str(t88.marker), "t88")
	for k in ["prices", "upgrades", "default_price", "resale_rate", "repair_rate", "rebuild", "pad", "reach",
			"weld_job_s", "weld_walk_speed"]:
		assert_eq(t88[k], t89[k], "%s as T-89's" % k)
	assert_false(town.boxes.filter(func(b): return str(b.id) == str(t88.pad)).is_empty(), "his pad is in the town")
	assert_eq((t88.tutorial as Array).size(), (t89.tutorial as Array).size(), "the whole tutorial")
	assert_true(t88.has("welder_gift") and t88.has("offer_tutorial"), "the welder and the offer")
	for block in ["lines", "labels"]:
		var mine: Array = (t88[block] as Dictionary).keys()
		var his: Array = (t89[block] as Dictionary).keys()
		mine.sort()
		his.sort()
		assert_eq(mine, his, "every one of T-89's %s" % block)
	assert_eq(str(t88.name), "T-88")
	assert_eq(str(t88.met_flag), "met_t88", "his own hello")
	assert_ne(str(t88.look.body), str(t89.look.body), "his own colours")
	assert_ne(t88.remnant_story, t89.remnant_story, "his own story")
	var story := " ".join(PackedStringArray(t88.remnant_story))
	assert_true(story.contains("older than this city") and story.contains("ring in the sky"),
		"here before the city, and before the families moved up to the ring")
	assert_false(JSON.stringify(t88.get("lines", {})).contains("T-89") or JSON.stringify(t88.get("tutorial", [])).contains("Oda"),
		"none of T-89's names in his mouth")
	assert_true(FileAccess.file_exists(str(t88.card)), "his card")
	var card: Dictionary = _json(str(t88.card))
	var card89: Dictionary = _json("res://content/core/npcs/t89_card.json")
	assert_eq(str(card.id), "t88")
	assert_eq(card.actions, card89.actions, "the same things he can do")
	assert_eq(card.ship_notes, card89.ship_notes, "the same ships")
	assert_ne(str(card.backstory), str(card89.backstory))
	assert_true(str(card.backstory).contains("before there was a city") and str(card.backstory).contains("ring station"))


func _box(town: Dictionary, id: String) -> Dictionary:
	for b in town.boxes:
		if str(b.id) == id:
			return b
	return {}


func _zone(town: Dictionary, id: String) -> Dictionary:
	for z in town.zones:
		if str(z.id) == id:
			return z
	return {}


## The west end of the Crown is a palace at the head of the main street: two
## floors you walk, stairs between them, terraces on the wings' roofs and
## balconies inside and out, every drop railed.
func test_the_crown_s_palace_is_walk_in_with_stairs_terraces_and_balconies() -> void:
	var town: Dictionary = planet.town
	var tl = load("res://src/systems/world/town_layout.gd").new()
	tl.load_from_dict(town)
	assert_eq(tl.validate(), [], "the town with its palace is a valid town")
	var pk: Dictionary = town.get("palace", {})
	assert_eq(str(pk.get("style", "")), "casa", "in the casa style")
	var z := _zone(town, "palace")
	assert_false(z.is_empty(), "the palace is a zone")
	var street := _zone(town, "main_street")
	assert_almost_eq(float(z.max[0]), float(street.min[0]), 0.01, "it stands at the head of the main street")
	assert_almost_eq((float(z.min[1]) + float(z.max[1])) * 0.5, 0.0, 0.01, "on the street's line")
	assert_lt(float(z.min[0]), float(town.bounds.min[0]) + 8.0, "at the west wall")
	var up := float(pk.storey)
	# The floors upstairs: a gallery and a balcony in the hall, a terrace a wing, the balcony out front.
	for id in ["gallery", "inner_balcony", "balcony", "terrace_n", "terrace_s"]:
		var f := _box(town, "palace_" + id)
		assert_eq(str(f.get("kind", "")), "floor", "%s is a floor" % id)
		assert_almost_eq(float(f.max[1]), up, 0.01, "%s is upstairs" % id)
	for id in ["terrace_n", "terrace_s"]:
		var f := _box(town, "palace_" + id)
		assert_gt((float(f.max[0]) - float(f.min[0])) * (float(f.max[2]) - float(f.min[2])), 400.0, "a terrace is a roof you can cross")
	assert_gt(float(_box(town, "palace_balcony").max[0]), float(z.max[0]) - 1.0, "the balcony is over the forecourt")
	# The stairs: two flights a body can walk (the navmesh's slope), from the floor to the gallery's edge.
	var gal := _box(town, "palace_gallery")
	for id in ["stair_n", "stair_s"]:
		var st := _box(town, "palace_" + id)
		assert_eq(str(st.get("kind", "")), "ramp")
		assert_almost_eq(float(st.min[1]), 0.0, 0.01)
		assert_almost_eq(float(st.max[1]), up, 0.01, "%s reaches the floor upstairs" % id)
		assert_almost_eq(float(st.min[0]), float(gal.max[0]), 0.01, "and lands on the gallery")
		var slope := rad_to_deg(atan2(up, float(st.max[0]) - float(st.min[0])))
		assert_lt(slope, float(TownNav.DEFAULTS.agent_max_slope) - 5.0, "%s is a slope people climb (%.0f degrees)" % [id, slope])
		# The navmesh joins two cells only if the step between them is no more than a
		# body's climb: a steeper flight bakes as islands and nobody paths up it.
		var step := up / (float(st.max[0]) - float(st.min[0])) * float(TownNav.DEFAULTS.cell_size)
		assert_lte(step, float(TownNav.DEFAULTS.agent_max_climb), "%s rises %.3f m a nav cell" % [id, step])
	# Every edge with a drop has something to stop you: rails inside, parapets outside.
	for id in ["gallery_rail", "inner_rail", "balcony_parapet"]:
		var r := _box(town, "palace_" + id)
		assert_eq(str(r.get("kind", "")), "wall", "%s blocks" % id)
		assert_almost_eq(float(r.min[1]), up, 0.01)
		assert_gte(float(r.max[1]) - up, 0.9, "%s is rail high" % id)
	for id in ["side_s", "side_n_w", "back_n", "back_s"]:
		assert_gte(float(_box(town, "palace_" + id).max[1]) - up, 0.9, "%s stands up round the terrace" % id)
	# The hall is two floors high under its own roof, and its doors are open.
	assert_gt(float(_box(town, "palace_back_hall").max[1]), up * 2.0, "the hall is two floors high")
	for id in ["door_lintel", "balcony_door_lintel", "hall_n_arch_1", "hall_s_arch_2", "wing_n_front_lintel", "side_n_lintel", "hall_n_up_lintel"]:
		var l := _box(town, "palace_" + id)
		assert_eq(str(l.get("kind", "")), "overhead", "%s is over a way through" % id)
		assert_gte(float(l.min[1]) - (up if id.contains("up") or id.begins_with("balcony") else 0.0), 2.2, "%s is over a head" % id)
	# Nothing of the old cantina is left on the street's line, and no house stands in the forecourt.
	for b in town.boxes:
		if not b.has("look") or not (str(b.look).begins_with("hut_") or str(b.look).begins_with("tower_")):
			continue
		var before := float(b.min[0]) < float(z.max[0]) + float(pk.forecourt) and float(b.max[0]) > float(z.min[0]) \
			and float(b.min[2]) < float(z.max[1]) and float(b.max[2]) > float(z.min[1])
		if str(b.id).begins_with("palace_tower_"):
			# The palace's own towers (issue #1111): at its front corners, off the door's line.
			assert_gt(absf(float(b.min[2]) + float(b.max[2])) * 0.5, 20.0, "%s stands at a corner of the face" % b.id)
			assert_gt(float(b.max[1]), float(_box(town, "palace_back_hall").max[1]) + 8.0, "and over the palace's roof")
			continue
		assert_false(before, "%s stands in the palace or right before it" % b.id)


## Every box part waiting in `kit` at its drawn size (the casa's parts are one
## unit box scaled, which the kit's own audit does not measure), for SameLevel.
func _kit_boxes(kit) -> Array:
	var out: Array = []
	for key in kit._groups:
		var g: Array = kit._groups[key]
		if not (g[0] is BoxMesh):
			continue
		var m: Material = g[1]
		var nm := m.resource_name if m.resource_name != "" else m.get_class()
		for w: Transform3D in g[2]:
			var size := Vector3(w.basis.x.length(), w.basis.y.length(), w.basis.z.length()) * (g[0] as BoxMesh).size
			out.append([w, size, "%s %s" % [nm, size.snappedf(0.01)], m.get_instance_id()])
	return out


## TownPalaceLook draws every box of it in the casa's parts, with nothing lying
## on one plane with something else, and gives the roof and the planters bodies.
func test_the_palace_is_drawn_in_the_casa_s_parts_with_no_two_faces_on_one_plane() -> void:
	var Kit = load("res://src/systems/world/town_buildings.gd")
	var Look = load("res://src/systems/world/town_palace_look.gd")
	var SameLevel = load("res://tests/same_level.gd")
	var tl = load("res://src/systems/world/town_layout.gd").new()
	tl.load_from_dict(planet.town)
	assert_true(Look.wanted(tl), "the red port has a palace to draw")
	var mats := LookMaterials.new()
	mats.style = TownStyle.parse("red_rock")
	var kit = Kit.new(mats, null)
	kit.town = tl
	var decor := Node3D.new()
	add_child_autofree(decor)
	Look.dress(decor, tl, kit)
	var all := _kit_boxes(kit)
	var root := Node3D.new()
	root.name = "Palace"
	decor.add_child(root)
	var parts: int = kit.flush(root)
	assert_gt(parts, 1000, "a palace of parts (%d)" % parts)
	assert_lt(root.get_child_count(), 60, "in a batch a material and mesh (%d draws)" % root.get_child_count())
	assert_gt(kit.solids, 4, "the roof and the planters are solid (%d)" % kit.solids)
	var boxes := all.size()
	var bad: Array = SameLevel.seen(SameLevel.find(all))
	var shown := bad.size()
	for h in bad.slice(0, 12):
		gut.p("on one plane: %s | %s at %s (%.2f m2)" % [h.a, h.b, h.at, float(h.area)])
	assert_gt(boxes, 500, "every box was looked at (%d)" % boxes)
	assert_eq(shown, 0, "no two finishes on one plane")
	var lights := decor.get_node_or_null("PalaceLights")
	assert_not_null(lights, "the rooms are lit")
	for l in lights.get_children():
		assert_false((l as Light3D).shadow_enabled, "no shadows from a room's lamp")
		assert_true((l as Light3D).distance_fade_enabled, "and it fades with distance")
	# The cantina beside it wears the same casa, though the town's style is the red rock.
	var Villa = load("res://src/systems/world/town_villa.gd")
	assert_false(Villa.is_villa(kit), "the red port is not a villa town")
	assert_false(Villa.cantina_cfg(kit).is_empty(), "its cantina is dressed as one")
	assert_not_null(Villa.villa_mat(kit, _box(planet.town, "cantina_wall_n")), "the cantina's walls are the casa's")
	assert_null(Villa.villa_mat(kit, _box(planet.town, "house_e_01")), "a house is not the cantina")


## The holo map of the city in the palace's hall: the Heights' own mountains,
## centres, towers and skyway, with a pin on the palace.
func test_the_palace_has_a_holo_map_of_the_city() -> void:
	var Holo = load("res://src/systems/world/city_holo.gd")
	var town: Dictionary = planet.town
	var dais := _box(town, "palace_holo")
	assert_eq(str(dais.get("shape", "")), "round", "a round dais in the hall")
	var z := _zone(town, "palace")
	assert_almost_eq((float(dais.min[2]) + float(dais.max[2])) * 0.5, 0.0, 0.01, "in the hall's middle")
	var variants: Array = _json("res://content/look/desert_landforms.json").mountain_sets.heights.variants
	var pl: Dictionary = Holo.plan(data, variants, float(planet.cfg.sphere_radius), 1500.0)
	var want := (data.peaks as Array).size() + (data.places as Dictionary).size()
	var every: Dictionary = Holo.plan(data, variants, float(planet.cfg.sphere_radius), 1.0e9)
	assert_eq((every.mountains as Array).size(), want, "every mountain of the Heights can go on the map (%d)" % want)
	assert_gt((pl.mountains as Array).size(), 150, "and the ones within its reach do (%d of %d)" % [(pl.mountains as Array).size(), want])
	for q in pl.mountains:
		assert_lt((q.at as Vector2).length(), 1500.01, "nothing past the map's edge")
	var names: Array = (pl.names as Array).map(func(n): return str(n.text))
	for c in data.centres:
		assert_true(names.has(str(c.name)), "%s is named on it" % c.name)
	var towers := 0
	for c in data.centres:
		towers += (c.towers as Array).size()
	assert_eq((pl.towers as Array).size(), towers, "every tower of the centres")
	assert_eq((pl.skyway as PackedVector2Array).size(), (data.skyway.pts as Array).size(), "the skyway's loop")
	# A mountain is where the game puts it: the map is the ground's own.
	var m: Dictionary = spots[str(data.peaks[5][3])]
	var found := false
	for q in pl.mountains:
		if (q.at as Vector2).distance_to(m.map) < 1.0:
			found = true
	assert_true(found, "a peak is on the map where it stands")
	var tl = load("res://src/systems/world/town_layout.gd").new()
	tl.load_from_dict(town)
	var holo: Node3D = Holo.make(tl, town.palace.holo, { "file": str(planet.cfg.heights.file), "radius": float(planet.cfg.sphere_radius) })
	assert_not_null(holo, "the map is made")
	add_child_autofree(holo)
	for part in ["Rocks", "City", "Grid", "Wall", "Pin"]:
		assert_not_null(holo.get_node_or_null(part), "it has its %s" % part.to_lower())
	assert_gt(((holo.get_node("Rocks") as MeshInstance3D).mesh as ArrayMesh).get_surface_count(), 0)
	assert_eq(holo.find_children("*", "Label3D", false, false).size(), (data.centres as Array).size(), "a name a centre")
	var pin := holo.get_node("Pin") as Node3D
	var half := float(town.palace.holo.r)
	assert_lt(Vector2(pin.position.x, pin.position.z).length(), half, "the pin is on the dais")
	var extent := 0.0
	var aabb: AABB = (holo.get_node("Rocks") as MeshInstance3D).mesh.get_aabb()
	extent = maxf(maxf(absf(aabb.position.x), absf(aabb.end.x)), maxf(absf(aabb.position.z), absf(aabb.end.z)))
	assert_lt(extent, half + 0.2, "the map fits its dais (%.2f m)" % extent)
	assert_almost_eq(float(z.min[0]) + float(town.palace.holo.at), (float(dais.min[0]) + float(dais.max[0])) * 0.5, 0.01)
	assert_true(Holo.make(tl, {}, {}) == null, "no heights, no map")


## The Crown's squid cyborgs: a court of them walking the palace's ground floor
## and standing at the holo and out on its balconies, and more at the cantina's tables.
func test_squid_cyborgs_walk_the_palace_and_drink_in_the_cantina() -> void:
	var town: Dictionary = planet.town
	var cc = CoreScript.shared()
	var looks: Dictionary = _json("res://content/look/characters.json").get("archetypes", _json("res://content/look/characters.json"))
	var court: Array = town.markers.filter(func(m): return str(m.id).begins_with("palace_court_"))
	var pk: Dictionary = town.palace
	assert_eq(court.size(), int(pk.court.walkers) + int(pk.court.standing) + int(pk.court.forecourt), "the whole court (%d)" % court.size())
	var z := _zone(town, "palace")
	var walking := 0
	var upstairs := 0
	var seen := {}
	var routes := {}
	for r in town.routes:
		routes[str(r.id)] = r
	for m in court:
		assert_eq(str(m.soldier), "squid_courtier")
		var look := str(m.get("profile", {}).get("archetype", ""))
		assert_true(look.begins_with("suite_boss_"), "%s is a squid cyborg (%s)" % [m.id, look])
		seen[look] = true
		if float(m.pos[1]) > 1.0:
			upstairs += 1
		if not m.has("patrol"):
			continue
		var inside := true
		for p in routes[str(m.patrol)].points:
			if float(p[0]) < float(z.min[0]) or float(p[0]) > float(z.max[0]) or float(p[1]) < float(z.min[1]) or float(p[1]) > float(z.max[1]):
				inside = false
		if inside:
			walking += 1
	assert_gte(walking, 4, "squid cyborgs walk inside the palace (%d)" % walking)
	assert_gte(upstairs, 3, "and stand on the gallery, a balcony and a terrace (%d)" % upstairs)
	assert_gte(seen.size(), 4, "in their own casts (%d)" % seen.size())
	var prof: Dictionary = cc.get_soldier("squid_courtier")
	assert_false(prof.is_empty(), "the courtier's profile is in the manifest")
	assert_gt(float(prof.get("walk_speed", 0.0)), 0.0, "and it walks")
	assert_eq(str(prof.get("faction", "")), "locals")
	# In the cantina: squid patrons at its tables, among the red locals.
	var cz := _zone(town, "cantina")
	var squids: Array = town.markers.filter(func(m): return str(m.id).begins_with("crown_squid_"))
	assert_gte(squids.size(), 4, "squid cyborgs in the cantina (%d)" % squids.size())
	for m in squids:
		assert_eq(str(m.soldier), "squid_patron")
		assert_true(float(m.pos[0]) > float(cz.min[0]) and float(m.pos[0]) < float(cz.max[0])
			and float(m.pos[2]) > float(cz.min[1]) and float(m.pos[2]) < float(cz.max[1]), "%s is in the cantina" % m.id)
	assert_gte(town.markers.filter(func(m): return str(m.id).begins_with("crown_patron_")).size(), 3, "among the locals")
	assert_gte(town.boxes.filter(func(b): return str(b.id).begins_with("cantina_table_")).size(), 4, "at its tables")


## The cantina stands beside the palace, its door on the forecourt's side, with
## the home port's band on its stage playing the home port's set.
func test_the_cantina_is_beside_the_palace_with_the_home_port_s_band() -> void:
	var town: Dictionary = planet.town
	var z := _zone(town, "palace")
	var cz := _zone(town, "cantina")
	assert_gte(float(cz.min[1]), float(z.max[1]), "the cantina is off the palace's north wall")
	assert_lt(float(cz.min[1]) - float(z.max[1]), 10.0, "a lane away (%.0f m)" % (float(cz.min[1]) - float(z.max[1])))
	var door := {}
	for m in town.markers:
		if str(m.id) == "cantina_door":
			door = m
	assert_almost_eq(float(door.pos[0]), float(cz.max[0]) + 1.0, 0.01, "its door faces the forecourt")
	assert_almost_eq(float(door.pos[2]), (float(cz.min[1]) + float(cz.max[1])) * 0.5, 0.01)
	# No house in the yard before its door.
	for b in town.boxes:
		if b.has("look") and (str(b.look).begins_with("hut_") or str(b.look).begins_with("tower_")):
			var before := float(b.min[0]) < float(cz.max[0]) + 20.0 and float(b.max[0]) > float(cz.max[0]) \
				and float(b.min[2]) < float(cz.max[1]) and float(b.max[2]) > float(cz.min[1])
			assert_false(before, "%s stands before the cantina's door" % b.id)
	# The band: the home port's three, on the stage, each with an instrument.
	var home: Dictionary = _json("res://content/core/towns/port_square.json")
	var home_band := {}
	for m in home.markers:
		if str(m.id).begins_with("band_"):
			home_band[str(m.id)] = m
	var stage := _box(town, "cantina_stage")
	var band: Array = town.markers.filter(func(m): return str(m.id).begins_with("band_"))
	assert_eq(band.size(), home_band.size(), "the whole band")
	for m in band:
		var his: Dictionary = home_band.get(str(m.id), {})
		assert_eq(str(m.soldier), str(his.get("soldier", "")), "%s is the home port's" % m.id)
		assert_eq(str(m.prop), str(his.get("prop", "")), "with the same instrument")
		assert_almost_eq(float(m.pos[1]), float(stage.max[1]), 0.01, "on the stage")
		assert_true(float(m.pos[0]) > float(stage.min[0]) and float(m.pos[0]) < float(stage.max[0])
			and float(m.pos[2]) > float(stage.min[2]) and float(m.pos[2]) < float(stage.max[2]))
		assert_lt(float(m.face[2]), float(m.pos[2]), "%s faces the room" % m.id)
	assert_eq(str(town.club.style), str(home.club.style), "the home port's instruments")
	assert_eq(str(town.club.get("room", "")), "casa", "in the casa cantina's own room")
	assert_eq(str(planet.cfg.get("club", "")), str(_json("res://content/core/planets/port_desert.json").club), "playing the home cantina's set")
	# The fixer is still at the far end of the bar, inside.
	for m in town.markers:
		if str(m.id) == "fixer":
			assert_true(float(m.pos[0]) > float(cz.min[0]) + 1.0 and float(m.pos[2]) > float(cz.min[1]) + 1.0 and float(m.pos[2]) < float(cz.max[1]) - 1.0,
				"the fixer is inside the cantina")
