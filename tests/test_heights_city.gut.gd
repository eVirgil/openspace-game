extends GutTest
## The Red Heights' city pieces (src/systems/world/heights_city.gd, numbers in
## content/look/heights_city.json): blocks on a centre rock's shelves with
## footbridges between, the shanty belt, towers, the edge street, the skyway's deck and ramps,
## and the plain far version of each, all from the town building kit.

const City := preload("res://src/systems/world/heights_city.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")


func _mats() -> LookMaterials:
	var m := LookMaterials.new()
	m.style = TownStyle.parse("red_rock")
	return m


func _plan(id: String) -> Dictionary:
	var data := Landforms.load_data()
	for v in data.mountain_sets.heights.variants:
		if v.id == id:
			return RockMountain.plan(v, data.mountain)
	return {}


func _kits(mats: LookMaterials, n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append(Kit.new(mats, null))
	return out


func _flush(kits: Array) -> Array:
	var roots: Array = []
	for k in kits:
		var root := Node3D.new()
		add_child_autofree(root)
		k.flush_merged(root, Transform3D.IDENTITY)
		roots.append(root)
	return roots


func _tris(roots: Array) -> int:
	var n := 0
	for root in roots:
		for ch in root.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = (ch as MeshInstance3D).mesh
			for s in m.get_surface_count():
				var idx: int = m.surface_get_array_index_len(s)
				n += (idx if idx > 0 else m.surface_get_array_len(s)) / 3
	return n


func test_the_numbers_load_and_every_tower_profile_adds_up() -> void:
	var d := City.data()
	assert_gt(float(d.level_m), 0.0)
	assert_gt(int(d.far.sectors), 1, "a centre is built in wedges")
	assert_gt((d.tower.profiles as Array).size(), 3, "more than one tower shape")
	for prof in d.tower.profiles:
		var sum := 0.0
		for sec in prof.sections:
			sum += float(sec[0])
		assert_almost_eq(sum, 1.0, 0.001, "a profile's sections share the whole height")
	assert_eq((d.noir.neons as Array).size(), 3)


func test_rock_height_is_the_shelf_under_a_spot() -> void:
	var plan := _plan("terrace_city")
	assert_almost_eq(City.rock_height(plan, plan.tiers[-1].centre), float(plan.height), 0.01, "the top over the middle")
	assert_eq(City.rock_height(plan, Vector2(float(plan.radius) + 50.0, 0.0)), 0.0, "sand outside the foot")
	var t0: Dictionary = plan.tiers[0]
	var edge := RockMountain.wall(t0, 0.0, float(t0.top)) - 2.0
	assert_almost_eq(City.rock_height(plan, t0.centre + Vector2(edge, 0.0)), float(t0.top), 0.01, "the first shelf at its edge")


func test_sectors_cover_the_circle() -> void:
	var seen := {}
	for i in 360:
		seen[City.sector_of(Vector2.from_angle(deg_to_rad(float(i))) * 100.0, 6)] = true
	assert_eq(seen.size(), 6)
	assert_eq(City.sector_of(Vector2(-40, 12), 1), 0)


func test_a_centre_fills_its_shelves_and_merges_a_material() -> void:
	var mats := _mats()
	var plan := _plan("terrace_city")
	var n := int(City.data().far.sectors)
	var near := _kits(mats, n)
	var st: Dictionary = City.dress_centre(near, mats, plan, Transform3D.IDENTITY, "noir", 0.0, 3)
	assert_gt(int(st.blocks), 200, "blocks on every shelf")
	assert_gt(int(st.walks), 60, "footbridges between neighbours")
	assert_gt(int(st.rails), 150, "a rail round every shelf")
	var far := _kits(mats, n)
	var st_far: Dictionary = City.dress_centre(far, mats, plan, Transform3D.IDENTITY, "noir", 0.0, 3, true)
	assert_eq(st_far, st, "the far version is the same city")
	var near_roots := _flush(near)
	var far_roots := _flush(far)
	for root in near_roots:
		assert_gt(root.get_child_count(), 0, "every wedge has buildings")
		assert_lt(root.get_child_count(), 30, "one mesh a material, not one a box")
	var nt := _tris(near_roots)
	var ft := _tris(far_roots)
	assert_lt(nt, 400000, "a centre near stays under 400k triangles (%d)" % nt)
	assert_lt(ft * 5, nt, "the far version is a fifth of that or less (%d)" % ft)
	# The two versions of a wedge swap at one distance, off one box.
	assert_gt(City.far_swap(near_roots[0], far_roots[0]), 2)
	var far_m := float(City.data().far.far_m)
	var a := near_roots[0].get_child(0) as GeometryInstance3D
	var b := far_roots[0].get_child(0) as GeometryInstance3D
	assert_eq(a.visibility_range_end, far_m)
	assert_eq(b.visibility_range_begin, far_m)
	assert_true((a.transform * a.custom_aabb).is_equal_approx(b.transform * b.custom_aabb), "measured from the same box")


func test_shelves_under_the_noir_line_are_noir_and_the_rest_stone() -> void:
	var mats := _mats()
	var plan := _plan("terrace_crown")
	var kits := _kits(mats, 1)
	City.dress_centre(kits, mats, plan, Transform3D.IDENTITY, "stone", 40.0, 1)
	var root: Node3D = _flush(kits)[0]
	var finishes := 0
	var plaster := 0
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		var mat := (ch as GeometryInstance3D).material_override
		if mat == City.wall_mat(mats, "noir", 0):
			finishes += 1
		if mat == City.wall_mat(mats, "stone", 0):
			plaster += 1
	assert_eq(finishes, 1, "metal panel walls below the line")
	assert_eq(plaster, 1, "the town's plaster above it")


## A noir centre's district (heights_city.json `districts`) is noir with its
## own numbers and pieces: the works has stacks, furnace mouths and pipe
## bridges, the market lanterns, stalls and more footbridges. A district moves
## no block, costs a bounded share more, and none of its pieces lies in
## another's plane (docs/RENDER_RULES.md 7b), near or far.
func test_a_district_is_noir_with_its_own_pieces() -> void:
	var SameLevel = load("res://tests/same_level.gd")
	var mats := _mats()
	var plan := _plan("terrace_city")
	var d := City.data()
	var n := int(d.far.sectors)
	assert_true(City.is_noir("works") and City.is_noir("market") and City.is_noir("noir"))
	assert_false(City.is_noir("stone"))
	assert_eq(City.look_of("noir").neons, d.noir.neons)
	assert_eq(City.look_of("works").neons, d.districts.works.neons, "a district's own colours")
	assert_eq(float(City.look_of("works").neon_energy), float(d.noir.neon_energy), "what a district does not say is noir's")
	var wk := City.look_of("works")
	var mk := City.look_of("market")
	var furnace := City.glow(mats, Color(str(wk.furnace)), float(wk.furnace_energy)).get_instance_id()
	var lantern := City.glow(mats, Color(str(mk.lanterns[0])), float(mk.lantern_energy)).get_instance_id()
	var made := {}
	for far in [false, true]:
		for style in ["noir", "works", "market"]:
			Kit.audit = []
			var kits := _kits(mats, n)
			var st: Dictionary = City.dress_centre(kits, mats, plan, Transform3D.IDENTITY, style, 0.0, 3, far)
			var roots := _flush(kits)
			var audit: Array = Kit.audit
			Kit.audit = null
			var shown := 0
			var by := { furnace: 0, lantern: 0 }
			for e in audit:
				shown += SameLevel.seen(SameLevel.find(e.boxes)).size()
				for b in e.boxes:
					if by.has(b[3]):
						by[b[3]] += 1
			assert_eq(shown, 0, "%s%s: no two finishes on one plane" % [style, " far" if far else ""])
			made["%s%s" % [style, "_far" if far else ""]] = { "st": st, "tris": _tris(roots), "furnaces": by[furnace], "lanterns": by[lantern] }
	var no: Dictionary = made.noir
	var wo: Dictionary = made.works
	var ma: Dictionary = made.market
	assert_eq(int(wo.st.blocks), int(no.st.blocks), "a district moves no block")
	assert_eq(int(ma.st.blocks), int(no.st.blocks))
	assert_eq(int(no.st.pipes), 0)
	assert_gt(int(wo.st.pipes), 20, "the works: pipe bridges where there is no footbridge (%d)" % int(wo.st.pipes))
	assert_eq(int(wo.st.walks), int(no.st.walks), "and the same footbridges")
	assert_gt(int(ma.st.walks), int(no.st.walks) * 13 / 10, "the market: the busiest footbridges (%d over %d)" % [int(ma.st.walks), int(no.st.walks)])
	assert_gt(int(wo.furnaces), 20, "furnace mouths (%d)" % int(wo.furnaces))
	assert_eq(int(no.furnaces) + int(ma.furnaces), 0)
	assert_gt(int(ma.lanterns), 300, "lanterns (%d)" % int(ma.lanterns))
	assert_eq(int(no.lanterns) + int(wo.lanterns), 0)
	# What it costs: boxes only, a bounded share over plain noir, little from far.
	assert_lt(int(wo.tris), int(no.tris) * 125 / 100, "the works near (%d over %d)" % [int(wo.tris), int(no.tris)])
	assert_lt(int(ma.tris), int(no.tris) * 135 / 100, "the market near (%d over %d)" % [int(ma.tris), int(no.tris)])
	assert_lt(int(made.works_far.tris), int(made.noir_far.tris) * 115 / 100, "the works far (%d over %d)" % [int(made.works_far.tris), int(made.noir_far.tris)])
	assert_lt(int(made.market_far.tris), int(made.noir_far.tris) * 115 / 100, "the market far (%d over %d)" % [int(made.market_far.tris), int(made.noir_far.tris)])
	assert_gt(int(made.works_far.tris), int(made.noir_far.tris), "a stack and a furnace's glow still read from far off")


## No two faces on one plane that show (docs/RENDER_RULES.md 7b), near or far:
## shacks lap each other, so a door is off its window pane's plane, a storey's
## top is under its own roof sheet, and a far shack (no roof sheet) is a few cm
## taller a colour.
func test_the_shanty_has_no_two_finishes_on_one_plane() -> void:
	var SameLevel = load("res://tests/same_level.gd")
	var mats := _mats()
	var plan := _plan("terrace_city")
	var n := int(City.data().far.sectors)
	for far in [false, true]:
		Kit.audit = []
		var kits := _kits(mats, n)
		var st: Dictionary = City.shanty(kits, mats, plan, Transform3D.IDENTITY, "noir", 2, far, -1, true, [])
		_flush(kits)
		var audit: Array = Kit.audit
		Kit.audit = null
		var boxes := 0
		var laps := 0
		var shown := 0
		for e in audit:
			var hits: Array = SameLevel.find(e.boxes)
			boxes += (e.boxes as Array).size()
			laps += hits.size()
			shown += SameLevel.seen(hits).size()
		assert_gt(boxes, int(st.shacks) - 1, "every box of %d shacks was looked at (%d; far, a box a shack)" % [int(st.shacks), boxes])
		assert_gt(laps, 0, "shacks do lap (%d faces on one plane)" % laps)
		assert_eq(shown, 0, "none of them shows (%s)" % ("far" if far else "near"))


## The shanty belt: dense small shacks round the rock's foot, stacked higher
## against the rock, off the lift's side and whatever it is told to keep off.
func test_the_shanty_crowds_the_foot_and_keeps_off_the_gate_and_the_roads() -> void:
	var mats := _mats()
	var plan := _plan("terrace_city")
	var sh: Dictionary = City.data().shanty
	var n := int(City.data().far.sectors)
	var keep := [[Vector2(-290.0, 0.0), 30.0]]
	var near := _kits(mats, n)
	var st: Dictionary = City.shanty(near, mats, plan, Transform3D.IDENTITY, "noir", 2, false, -1, true, keep)
	assert_gt(int(st.shacks), 700, "a crowd of shacks (%d)" % int(st.shacks))
	assert_eq((st.boxes as Array).size(), int(st.shacks), "a box a shack for the ship's ground")
	var far := _kits(mats, n)
	var st_far: Dictionary = City.shanty(far, mats, plan, Transform3D.IDENTITY, "noir", 2, true, -1, true, keep)
	assert_eq(int(st_far.shacks), int(st.shacks), "the far belt is the same belt")
	var t0: Dictionary = plan.tiers[0]
	var tallest_in := 0.0
	var tallest_out := 0.0
	for b in st.boxes:
		var o: Vector3 = (b[0] as Transform3D).origin
		var p := Vector2(o.x, o.z)
		var rel: Vector2 = p - (t0.centre as Vector2)
		var past := rel.length() - RockMountain.wall(t0, rel.angle(), 0.0)
		assert_between(past, float(sh.in_m), float(sh.out_m) + 1.0, "in the belt")
		assert_false(p.x > 0.0 and absf(p.y) < float(sh.gate_half_m), "off the lift's side")
		assert_gt(p.distance_to(keep[0][0]), float(keep[0][1]), "off what it is told to keep off")
		if past < float(sh.in_m) + float(sh.row_m):
			tallest_in = maxf(tallest_in, (b[1] as Vector3).y)
		elif past > float(sh.out_m) - float(sh.row_m) * 1.5:
			tallest_out = maxf(tallest_out, (b[1] as Vector3).y)
	assert_gt(tallest_in, tallest_out, "stacked higher against the rock")
	var near_roots := _flush(near)
	var far_roots := _flush(far)
	var solids := 0
	for root in near_roots:
		assert_lt(root.get_child_count(), 20, "a mesh a material")
		for body in root.find_children("*", "StaticBody3D", true, false):
			solids += body.get_child_count()
	assert_eq(solids, int(st.shacks), "one collider a shack")
	assert_lt(_tris(far_roots) * 3, _tris(near_roots), "the far belt is a box a shack")
	# One wedge on its own is that wedge of the whole: the wedges add up to it.
	var one := _kits(mats, 1)
	var st1: Dictionary = City.shanty(one, mats, plan, Transform3D.IDENTITY, "noir", 2, false, 2, true, keep)
	assert_between(int(st1.shacks), 60, int(st.shacks) / 3)
	assert_eq((st1.boxes as Array).size(), int(st1.shacks), "a box a shack")
	var sum := 0
	for j in int(City.data().far.sectors):
		sum += int(City.shanty(_kits(mats, 1), mats, plan, Transform3D.IDENTITY, "noir", 2, false, j, true, keep).shacks)
	assert_eq(sum, int(st.shacks), "every shack is in one wedge")
	# The circles looked up by cell keep the same shacks out.
	var st2: Dictionary = City.shanty(_kits(mats, n), mats, plan, Transform3D.IDENTITY, "noir", 2, false, -1, true, City.keep_bins(keep))
	assert_eq(int(st2.shacks), int(st.shacks))


func test_towers_differ_by_profile_and_have_a_far_version() -> void:
	var mats := _mats()
	var tris: Array = []
	for i in (City.data().tower.profiles as Array).size():
		var kits := _kits(mats, 1)
		City.tower(kits[0], mats, Transform3D.IDENTITY, 120.0, 14.0, "noir", i)
		tris.append(_tris(_flush(kits)))
		assert_gt(int(tris[i]), 500, "profile %d builds" % i)
	var kf := _kits(mats, 1)
	City.tower(kf[0], mats, Transform3D.IDENTITY, 120.0, 14.0, "noir", 0, true)
	assert_lt(_tris(_flush(kf)), int(tris[0]), "the far tower is plainer")


func test_a_merge_ramp_leaves_level_and_comes_down_evenly() -> void:
	var pts: Array = []
	for i in 21:
		pts.append([float(i) * 20.0, 0.0])
	var out := City.ramp_points(pts, 60.0, 20.0, 100.0)
	assert_eq(out.size(), 21)
	assert_eq(out[0].y, 60.0)
	assert_eq(out[5].y, 60.0, "level beside the skyway for its first stretch")
	assert_almost_eq(out[20].y, 20.0, 0.001)
	for i in range(1, out.size()):
		assert_true(out[i].y <= out[i - 1].y + 0.001, "never back up")


func test_the_deck_stands_on_piers_over_open_ground_and_stops_in_rock() -> void:
	var mats := _mats()
	var pts := PackedVector3Array()
	for i in 21:
		pts.append(Vector3(float(i) * 20.0, 60.0, 0.0))
	var kits := _kits(mats, 1)
	var open: Dictionary = City.deck(kits[0], mats, pts, 16.0, Color.CYAN, func(_p: Vector2) -> float: return 0.0)
	assert_eq(int(open.slabs), 20)
	assert_gt(int(open.piers), 5, "a pier every so often")
	var root: Node3D = _flush(kits)[0]
	assert_lt(root.get_child_count(), 8, "the deck is a mesh a material")
	var k2 := _kits(mats, 1)
	var buried: Dictionary = City.deck(k2[0], mats, pts, 16.0, Color.CYAN, func(_p: Vector2) -> float: return 90.0)
	assert_eq(int(buried.slabs), 0, "inside rock it is a tunnel, later")
	assert_eq(int(buried.piers), 0)


## A quarter on a top, as Heights.quarter_of makes it for the Crown: a walled
## town's rect in the middle, a gate a side.
func _quarter_site() -> Dictionary:
	var plan := _plan("terrace_crown")
	var tiers: Array = plan.tiers
	var tier: Dictionary = tiers[tiers.size() - 1]
	var c: Vector2 = tier.centre
	var rect := Rect2(c.x - 150.0, c.y - 113.0, 300.0, 226.0)
	return { "y": float(plan.height) + 0.8, "centre": c, "rect": rect, "hole": rect, "tier": tier, "rim": 218.0,
		"gates": [[Vector2(rect.end.x, c.y), Vector2.RIGHT], [Vector2(c.x, rect.end.y), Vector2.DOWN],
			[Vector2(rect.position.x, c.y - 60.0), Vector2.LEFT], [Vector2(c.x + 80.0, rect.position.y), Vector2.UP]],
		"clear": [Rect2(rect.end.x, c.y - 20.0, 30.0, 60.0)] }


## The quarter on a top: small homes in rows round the wall, no two finishes
## on one plane, a box a home from far off, and a near budget a home.
func test_the_quarter_is_rows_of_small_homes_with_no_two_finishes_on_one_plane() -> void:
	var SameLevel = load("res://tests/same_level.gd")
	var mats := _mats()
	var q := _quarter_site()
	var n := int(City.data().far.sectors)
	var tris := {}
	var homes := 0
	var blocks := 0
	for far in [false, true]:
		Kit.audit = []
		var kits := _kits(mats, n)
		var st: Dictionary = City.quarter(kits, mats, Transform3D.IDENTITY, q, 3, far)
		var solids := 0
		for k in kits:
			solids += (k._solids as Array).size()
		var roots := _flush(kits)
		var audit: Array = Kit.audit
		Kit.audit = null
		var shown := 0
		for e in audit:
			shown += SameLevel.seen(SameLevel.find(e.boxes)).size()
		assert_eq(shown, 0, "no two finishes on one plane show (%s)" % ("far" if far else "near"))
		tris[far] = _tris(roots)
		homes = int(st.homes)
		blocks = int(st.get("blocks", 0))
		assert_gt(homes, 900, "a dense quarter (%d)" % homes)
		# The first rows round the town are city blocks, taller than any home.
		assert_gt(int(st.get("blocks", 0)), 150, "rows of blocks round the town (%d)" % int(st.get("blocks", 0)))
		var tallest_home := float((City.data().quarter.heights as Array).max()) + float(City.data().quarter.upper_m)
		var over := 0
		for b in st.boxes:
			if float((b[1] as Vector3).y) > tallest_home + 0.5:
				over += 1
		assert_gte(over, int(st.blocks) / 2, "and they stand over the homes (%d)" % over)
		if far:
			assert_eq((st.boxes as Array).size(), homes, "far, a box a home")
			assert_eq(solids, 0, "and nothing solid")
			var draws := 0
			for root in roots:
				draws += root.find_children("*", "GeometryInstance3D", true, false).size()
			# (A far home wears its near wall, so nothing changes colour as you
			# walk up: issue #1098. The list is short, tests/test_heights_paint.)
			# The first rows' blocks wear a few of the stone look's walls (#1111).
			var qd: Dictionary = City.data().quarter
			assert_lte(draws, ((qd.walls as Array).size() + (qd.tall_walls as Array).size()) * n, "a mesh a wall a wedge (%d)" % draws)
		else:
			assert_between(solids, homes, homes * 2, "a home is solid: a box, two with an upper storey")
			var quiet := 0
			for root in roots:
				quiet += City.body_shadows_only(root)
			assert_gt(quiet, n, "what is not a home's body throws no shadow")
	# (A block of the first rows is a home's budget and half again: its storeys' windows.)
	assert_lt(int(tris[false]), homes * 320 + blocks * 160, "a home near is a few boxes and a door (%d triangles a home)" % (int(tris[false]) / homes))
	assert_lt(int(tris[true]), homes * 14, "far, one box (%d)" % (int(tris[true]) / homes))
	# One wedge of it is that wedge's homes and no others.
	var one := _kits(mats, 1)
	var s1: Dictionary = City.quarter(one, mats, Transform3D.IDENTITY, q, 3, true, 2)
	assert_eq(int(s1.homes), homes, "it counts the whole quarter")
	assert_between((s1.boxes as Array).size(), homes / (n * 3), homes / 2, "and builds a wedge of it")
	for b in s1.boxes:
		var o: Vector3 = (b[0] as Transform3D).origin
		assert_eq(City.sector_of(Vector2(o.x, o.z) - (q.centre as Vector2), n), 2)
