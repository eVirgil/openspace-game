extends GutTest
## The Red Heights' paint (issues #1097, #1098): every floor the city lays and
## every wall it builds names a surface in content/look/heights_city.json, a
## street of homes has its own colours, a home is the same every visit and the
## same far as near, and the paint stays a short list of shared materials.

const City := preload("res://src/systems/world/heights_city.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")

## The most materials the city's paint may make for one planet (a material a
## surface a centre; each is a mesh a wedge it shows in).
const PAINT_CAP := 150


func _mats() -> LookMaterials:
	return LookMaterials.new()


func test_every_floor_has_a_surface() -> void:
	var fl: Dictionary = City.data().get("floors", {})
	for kind in City.FLOORS:
		assert_true(fl.has(kind), "floors has %s" % kind)
		assert_true(City.is_surface(fl.get(kind)), "%s names a real surface: %s" % [kind, fl.get(kind)])
	for kind in fl:
		if kind != "note":
			assert_true(kind in City.FLOORS, "%s is a floor the city lays" % kind)
	# Each kind of street is its own surface: you can tell which you stand on.
	var seen := {}
	for kind in ["terrace", "wall_street", "avenue", "square"]:
		seen[str(fl[kind])] = true
	assert_eq(seen.size(), 4, "the lanes, the wall street, the avenues and the squares differ")
	assert_ne(str(fl.deck), str(fl.ramp), "a ramp is a second tone")
	assert_ne(str(fl.shelf_works), str(fl.shelf_market), "the districts' streets differ")
	var mats := _mats()
	for kind in City.FLOORS:
		assert_not_null(City.floor_mat(mats, kind), kind)
	assert_eq(City.shelf_floor("stone"), "shelf_stone")
	assert_eq(City.shelf_floor("works"), "shelf_works")
	assert_eq(City.shelf_floor("market"), "shelf_market")
	assert_eq(City.shelf_floor("noir"), "shelf_noir")


func test_every_wall_is_a_real_surface() -> void:
	var d := City.data()
	var lists := { "quarter": d.quarter.walls, "stone": d.stone.walls, "shanty": d.shanty.walls,
		"doors": d.quarter.doors, "awnings": d.districts.market.awnings }
	for style in ["noir", "works", "market"]:
		lists[style] = City.look_of(style).walls
		for part in ["base", "roof", "accent", "trim"]:
			assert_true(City.is_surface(City.look_of(style).get(part)), "%s %s" % [style, part])
	assert_true(City.is_surface(d.stone.base), "stone base")
	for id in lists:
		for w in lists[id]:
			assert_true(City.is_surface(w), "%s: %s" % [id, w])
	assert_gte((d.quarter.walls as Array).size(), 8, "eight or more walls for the homes")
	for style in ["noir", "works", "market"]:
		assert_gte((City.look_of(style).walls as Array).size(), 8, "%s has a wider list" % style)
	assert_false(City.is_surface(["nonsense", "#ffffff"]))
	assert_false(City.is_surface(["paint", "not a colour"]))
	# The ship's own finishes take the colour too (they were all one grey).
	var mats := _mats()
	var a: ShaderMaterial = City.surface(mats, ["wall", "#5a4c40"])
	var b: ShaderMaterial = City.surface(mats, ["wall", "#33505a"])
	assert_ne(a, b)
	assert_eq(a.get_shader_parameter("wall_color"), Color("#5a4c40"))
	assert_eq(City.surface(mats, ["wall", "#5a4c40"]), a, "one material a surface, shared")


func test_a_street_has_its_own_colours() -> void:
	var qd: Dictionary = City.data().quarter
	var span := int(qd.per_street)
	assert_lt(span, (qd.walls as Array).size(), "a street takes a part of the list")
	var by_street := {}
	for street in 6:
		var seen := {}
		for i in 400:
			seen[str(City.home_spec(i, street))] = true
			assert_eq(City.home_spec(i, street), City.home_spec(i, street), "the same home, the same wall")
		assert_between(seen.size(), 2, span, "street %d wears %d walls" % [street, seen.size()])
		by_street[street] = seen
	# Next door is a little different; a few streets on, another neighbourhood.
	assert_ne(by_street[0].keys(), by_street[1].keys())
	var shared := 0
	for k in by_street[0]:
		shared += int(by_street[3].has(k))
	assert_lt(shared, span, "street 3 is not street 0")
	# Two homes on one street can differ.
	var differs := false
	for i in 40:
		differs = differs or City.home_spec(i, 0) != City.home_spec(i + 1, 0)
	assert_true(differs)


func test_far_and_near_agree_and_walls_meet_their_ground() -> void:
	var mats := _mats()
	City.use_frame(Transform3D(Basis(Vector3.UP, 0.4), Vector3(300, -40, 120)))
	var near = Kit.new(mats, null)
	var far = Kit.new(mats, null)
	for i in 30:
		City.home(near, mats, 7.0, 8.0, 4.2, i, i % 4, "block", 80.0, false)
		City.home(far, mats, 7.0, 8.0, 4.2, i, i % 4, "block", 80.0, true)
		var want := City.home_mat(mats, i, i % 4, 80.0)
		var in_far := false
		for key in far._groups:
			in_far = in_far or far._groups[key][1] == want
		assert_true(in_far, "home %d is its near wall from far off" % i)
	# The dirt rises from the home's own floor, in the rock's frame.
	var m: ShaderMaterial = City.home_mat(mats, 3, 0, 80.0)
	assert_eq(float(m.get_shader_parameter("ground_y")), 80.0)
	assert_ne(m.get_shader_parameter("local_from_world"), Projection.IDENTITY, "laid in the rock's frame")
	# A shelf block has no ground told: no dirt band (it was all dirt before).
	var w: ShaderMaterial = City.surface(mats, ["paint", "#c08a5c"])
	assert_eq(float(w.get_shader_parameter("dirt_height")), 0.0)
	assert_eq(w.get_shader_parameter("plaster"), Color("#c08a5c"), "paint is the colour as written")
	var s: ShaderMaterial = City.surface(mats, ["stone", "#b98c6c"])
	assert_eq(float(s.get_shader_parameter("stone")), 1.0, "dressed stone blocks")


func test_a_block_is_three_parts() -> void:
	var mats := _mats()
	City.use_frame(Transform3D.IDENTITY)
	for style in ["noir", "works", "market"]:
		var kit = Kit.new(mats, null)
		City.block(kit, mats, Transform3D.IDENTITY, 9.0, 12.0, 26.0, style, 7)
		var used := {}
		for key in kit._groups:
			used[kit._groups[key][1]] = true
		assert_true(used.has(City.part_mat(mats, style, "base")), "%s: a ground floor of its own" % style)
		assert_true(used.has(City.part_mat(mats, style, "roof")), "%s: a roof of its own" % style)
		assert_true(used.has(City.part_mat(mats, style, "accent")), "%s: an accent over the ground floor" % style)
		assert_true(used.has(City.wall_mat(mats, style, 7)), "%s: its wall" % style)
		assert_eq(kit._solids.size() > 0, true, "still solid")
	var st = Kit.new(mats, null)
	City.block(st, mats, Transform3D.IDENTITY, 9.0, 12.0, 26.0, "stone", 7)
	var has_base := false
	for key in st._groups:
		has_base = has_base or st._groups[key][1] == City.part_mat(mats, "stone", "base")
	assert_true(has_base, "a stone block stands on dressed stone")


func test_the_paint_is_a_short_list() -> void:
	var mats := _mats()
	var d := City.data()
	var before := City.paint_count()
	# Everything four centres can ask for: each in its own frame.
	for c in 4:
		City.use_frame(Transform3D(Basis(Vector3.UP, float(c)), Vector3(c * 500.0, 0, 0)))
		for style in ["stone", "noir", "works", "market"]:
			for i in 12:
				City.wall_mat(mats, style, i)
			for part in ["base", "roof", "accent"]:
				City.part_mat(mats, style, part)
		for i in 12:
			City.shanty_mat(mats, i)
		for kind in City.FLOORS:
			City.floor_mat(mats, kind)
	City.use_frame(Transform3D.IDENTITY)
	for street in 8:
		for i in 60:
			City.home_mat(mats, i, street, 80.0)
	var made := City.paint_count() - before
	gut.p("paint materials: %d" % made)
	assert_lte(made, PAINT_CAP, "the city's paint is %d materials" % made)
	assert_lte((d.quarter.walls as Array).size(), 14, "a material a home wall: keep the list short")
