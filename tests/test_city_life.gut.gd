extends GutTest
## City life on the Crown's quarter (the red world's `city_life` block): the
## squares cleared out of the rows of homes, the streets planned from the same
## numbers the homes stand by (QuarterStreets), and what is put on them: slots
## for walkers and parked speeders, markets with their vendors, speeder sellers'
## lots and tuners' benches with their shops. The quarter in the world (who is
## built, who walks) is the red world trace's (tests/test_red_world_trace.gut.gd).

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const City := preload("res://src/systems/world/heights_city.gd")
const Streets := preload("res://src/systems/world/quarter_streets.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const Market := preload("res://src/systems/world/town_market.gd")

var cc
var planet: Dictionary
var sp: PlanetSphere
var life: Dictionary
var e: Dictionary
var q: Dictionary
var keep
var plan: Dictionary
var homes: Array = []          ## [Transform3D in the rock's frame, size] a home


func before_all() -> void:
	cc = CoreScript.new()
	cc.load_from()
	planet = PlanetGen.build("port_red", cc)
	sp = PlanetTerrain.for_planet(planet).sphere
	var data: Dictionary = Landforms.heights_of(planet.cfg)
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	var c: Dictionary = data.centres[0]
	e = Heights.site(c, sp, spots[str(c.rock)], 1)
	life = Heights.life_of(planet, "crown")
	q = Heights.quarter_of(c, sp, e, planet.town, data.crown, life)
	# What the roads in the air and the road down keep clear, as the Heights node works it out.
	var roads: Array = RoadNetwork.plan(planet, sp)
	var w := Heights.way_of(c, sp, spots[str(c.rock)])
	Heights.way_piers(w, sp, roads)
	e["way"] = w
	var ways: Array = [w]
	var sky := Heights.skyway_of(data, sp, spots.values(), roads, ways)
	if not sky.is_empty():
		ways.append(sky)
	keep = City.keep_bins(Heights.keep_out(e, sp, spots.values(), roads, ways))
	plan = Streets.plan(q, int(e.seed), life, keep)
	var mats := LookMaterials.new()
	mats.style = TownStyle.parse("red_rock")
	var kits: Array = []
	for i in int(City.data().far.sectors):
		kits.append(Kit.new(mats, null))
	homes = City.quarter(kits, mats, e.rock, q, int(e.seed), true, -1, keep).boxes


## Whether the box `half` (x, z) at `p` turned to `dir` touches a home, `gap` to spare.
func _in_a_home(p: Vector2, half := Vector2.ZERO, dir := Vector2.RIGHT, gap := 0.25) -> bool:
	var side := dir.orthogonal()
	for b in homes:
		var xf: Transform3D = b[0]
		var sz: Vector3 = b[1]
		var o := Vector2(xf.origin.x, xf.origin.z)
		if o.distance_to(p) > 9.0 + half.length():
			continue
		var inv := xf.affine_inverse()
		for sx in [-1.0, 0.0, 1.0]:
			for sz2 in [-1.0, 0.0, 1.0]:
				var c: Vector2 = p + dir * half.x * sx + side * half.y * sz2
				var l := inv * Vector3(c.x, xf.origin.y, c.y)
				if absf(l.x) < sz.x * 0.5 + gap and absf(l.z) < sz.z * 0.5 + gap:
					return true
	return false


func _kinds() -> Dictionary:
	var out := {}
	for s in plan.squares:
		if not out.has(s.kind):
			out[s.kind] = []
		(out[s.kind] as Array).append(s)
	return out


func test_the_red_world_has_city_life_for_the_crown() -> void:
	assert_false(life.is_empty(), "port_red's city_life has the Crown")
	assert_true(Heights.life_of(planet, "nowhere").is_empty())
	assert_eq((q.squares as Array).size(), (life.squares as Array).size(), "every square of the data is on the top")
	assert_eq(q.life, life, "the quarter carries it to the node that builds it")


## Markets in the neighbourhoods, speeder sellers and tuners scattered round the
## wall: small squares where a pair of rows would stand, with no home on them.
func test_squares_are_cleared_out_of_the_rows_all_round_the_wall() -> void:
	var kinds := _kinds()
	assert_gte((kinds.get("market", []) as Array).size(), 5, "little markets")
	assert_eq((kinds.get("speeder_seller", []) as Array).size(), 2, "speeder sellers")
	assert_gte((kinds.get("speeder_tuner", []) as Array).size(), 3, "speeder upgraders")
	var sides := {}
	var deep := 0
	for s in plan.squares:
		sides[s.side] = true
		deep += 1 if int(s.ring) > 0 else 0
		var r: Rect2 = s.rect
		assert_true((q.clear as Array).has(r), "%s is kept clear of homes" % s.id)
		assert_almost_eq(minf(r.size.x, r.size.y), float(s.depth), 0.01, "%s is a pair of rows deep" % s.id)
		for ix in 5:
			for iz in 5:
				var p := r.position + r.size * Vector2(ix / 4.0, iz / 4.0)
				assert_true(Streets.on_top(q, p, 1.0), "%s is on the top (%s)" % [s.id, p])
				assert_false(City.in_keep(keep, p, 0.0, Vector2.ONE, float(q.y) + 3.0), "%s is clear of the roads in the air" % s.id)
				assert_false(_in_a_home(p, Vector2.ZERO, Vector2.RIGHT, 0.0), "no home on %s (%s)" % [s.id, p])
		# Off the avenues and the gates.
		for g in q.gates:
			var v: Vector2 = r.get_center() - (g[0] as Vector2)
			if v.dot(g[1]) < 0.0:
				continue                # behind that gate: the town is between them
			var across := absf(v.dot((g[1] as Vector2).orthogonal()))
			assert_gt(across, maxf(r.size.x, r.size.y) * 0.5 + 3.5, "%s is off the avenue from %s" % [s.id, g[0]])
		for o in plan.squares:
			if o != s:
				assert_false(r.grow(1.0).intersects(o.rect), "%s and %s do not touch" % [s.id, o.id])
	assert_eq(sides.size(), 4, "on every side of the wall")
	assert_gte(deep, 2, "some out in the lanes, not only on the wall street")
	for kind in ["speeder_seller", "speeder_tuner"]:
		var on := {}
		for s in kinds[kind]:
			on[s.side] = true
			assert_eq(int(s.ring), 0, "%s is on the wall street: a speeder can be ridden to it" % s.id)
		assert_gte(on.size(), 2, "%ss on more than one side" % kind)
	assert_gt(homes.size(), 900, "still a dense quarter (%d homes)" % homes.size())


## The streets are where the homes are not: every metre of every stretch.
func test_the_streets_run_between_the_rows() -> void:
	var by := {}
	var metres := 0.0
	for st in plan.stretches:
		by[st.kind] = int(by.get(st.kind, 0)) + 1
		var a: Vector2 = st.a
		var b: Vector2 = st.b
		var n := int(a.distance_to(b) / 2.0)
		metres += a.distance_to(b)
		assert_gte(a.distance_to(b), Streets.MIN_STRETCH_M)
		for i in n + 1:
			var p := a.lerp(b, float(i) / float(maxi(n, 1)))
			if _in_a_home(p):
				fail_test("%s runs through a home at %s" % [st.id, p])
				return
			if not Streets.free_at(q, p, keep, 0.5, 0.5):
				fail_test("%s leaves the top or crosses what is kept clear at %s" % [st.id, p])
				return
	assert_gte(int(by.get("wall", 0)), 4, "the wall street, every side")
	assert_gt(int(by.get("lane", 0)), 20, "the lanes between the pairs of rows")
	# (The main gate's is its apron and the road down: no stretch of its own.)
	assert_gte(int(by.get("avenue", 0)), (q.gates as Array).size() - 1, "an avenue from every gate in the wall")
	assert_gt(metres, 6000.0, "kilometres of street (%d m)" % int(metres))
	var rg: Dictionary = plan.rings
	assert_almost_eq(float(rg.lanes[0][1]), float(City.data().quarter.wall_street_m), 0.001)
	for i in (rg.bands as Array).size():
		assert_almost_eq(float(rg.bands[i][1]) - float(rg.bands[i][0]), 2.0 * float(City.data().quarter.depth[1]) + float(City.data().quarter.back_m), 0.001)
		assert_between(float(rg.lanes[i + 1][1]), float(City.data().quarter.lane_m[0]), float(City.data().quarter.lane_m[1]), "a lane's width")


## People on the streets: a slot every so often along every street, each a
## stroll there and back that stays on the street.
func test_walkers_have_slots_along_every_street() -> void:
	var wc: Dictionary = life.walkers
	assert_gt((plan.walkers as Array).size(), 120, "enough slots to fill the top (%d)" % (plan.walkers as Array).size())
	assert_lt(float(wc.pop_m), float(wc.in_m), "built out of your face, inside reach")
	assert_gt(float(wc.out_m), float(wc.in_m) + 20.0, "and not let go the moment they are built")
	assert_between(int(wc.max), 8, 30, "a street's worth at once, not the whole city")
	var ids := {}
	var turns := 0
	var who := {}
	for wk in plan.walkers:
		assert_false(ids.has(wk.id), "one walker a slot (%s)" % wk.id)
		ids[wk.id] = true
		who[wk.soldier] = true
		var pts: Array = wk.pts
		assert_gte(pts.size(), 2)
		assert_gte((pts[0] as Vector2).distance_to(pts[1]), 10.0, "%s goes somewhere" % wk.id)
		turns += 1 if pts.size() > 2 else 0
		for i in pts.size():
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % pts.size()]
			var n := int(a.distance_to(b) / 1.5)
			for k in n + 1:
				var p := a.lerp(b, float(k) / float(maxi(n, 1)))
				if _in_a_home(p) or not Streets.on_top(q, p, 0.5):
					fail_test("%s walks off the street at %s" % [wk.id, p])
					return
	assert_gt(turns, 3, "some turn along an avenue")
	for s in who:
		var prof: Dictionary = cc.get_soldier(str(s))
		assert_false(prof.is_empty(), "%s is a soldier profile" % s)
		assert_eq(str(prof.get("archetype", "")), "red_local", "%s is one of the red locals" % s)
		assert_eq(str(prof.get("faction", "")), "locals")
	assert_gt(who.size(), 1, "more than one kind of local")


## Different speeders on the streets: the three models in their paints, stock,
## left by the homes' doors on the wall street and up the avenues.
func test_parked_speeders_of_every_kind_stand_clear_on_the_streets() -> void:
	var pc: Dictionary = life.parked
	var list: Array = plan.parked
	assert_gt(list.size(), 25, "speeders all round the wall (%d)" % list.size())
	var models := {}
	var looks := {}
	var ids := {}
	for pk in list:
		assert_false(ids.has(pk.id))
		ids[pk.id] = true
		models[pk.model] = true
		looks["%s/%s" % [pk.model, pk.paint]] = true
		var cfg := HoverModel.load_config(str(pk.model))
		assert_false(cfg.is_empty(), "%s is a vehicle" % pk.model)
		assert_true((cfg.look.paints as Dictionary).has(str(pk.paint)), "%s comes in %s" % [pk.model, pk.paint])
		assert_ne(str(pk.paint), "remnant", "not the Remnant's own")
		var at: Vector2 = pk.at
		var half := Vector2(float(cfg.look.get("length", 5.0)) * 0.5, float(pc.half_width_m))
		assert_false(_in_a_home(at, half, pk.dir, 0.05), "%s is not parked in a home" % pk.id)
		assert_true(Streets.free_at(q, at, keep, 2.0, 2.0), "%s is on the top, off the apron" % pk.id)
		for s in plan.squares:
			assert_false((s.rect as Rect2).grow(2.0).has_point(at), "%s is not across %s" % [pk.id, s.id])
		for g in q.gates:
			var v: Vector2 = at - (g[0] as Vector2)
			if absf(v.dot(g[1])) < 6.0:
				assert_gt(absf(v.dot((g[1] as Vector2).orthogonal())), 6.0, "%s is not across a gate" % pk.id)
	assert_eq(models.size(), 3, "the Sand-boxer, the racer and the hauler")
	assert_gte(looks.size(), 7, "in their paints (%s)" % ", ".join(looks.keys()))
	for m in pc.models:
		assert_false((m.paints as Array).has("remnant"))
	assert_between(int(pc.max), 4, 20, "a street's worth at once")
	assert_gt(float(pc.out_m), float(pc.in_m) + 20.0)


func test_every_market_stall_has_wares_and_its_vendors_exist() -> void:
	var market = Market.new(Kit.new(LookMaterials.new(), null))
	var trading := 0
	for s in _kinds().market:
		var stalls: Array = s.cfg.get("stalls", [])
		assert_between(stalls.size(), 2, 4, "%s: a little market" % s.id)
		assert_gte(float(s.width), 8.0 + 2.0 * float(life.market.stall_size[2]) * 0.5, "%s is wide enough for a way through" % s.id)
		var has_trade := false
		for st in stalls:
			assert_true(market.has_method("_wares_" + str(st.get("wares", ""))), "%s: wares %s" % [s.id, st.get("wares", "")])
			if st.has("vendor"):
				has_trade = true
				trading += 1
				assert_false((cc.get_vendor(str(st.vendor)) as Dictionary).is_empty(), "%s: vendor %s" % [s.id, st.vendor])
		assert_true(has_trade, "%s trades" % s.id)
	assert_gte(trading, 8)
	for k in ["keeper", "patron"]:
		assert_false((cc.get_soldier(str(life.market[k])) as Dictionary).is_empty(), "the market's %s" % k)


func test_speeder_sellers_and_tuners_have_their_own_shops() -> void:
	var names := {}
	var kinds := _kinds()
	for kind in ["speeder_seller", "speeder_tuner"]:
		for s in kinds[kind]:
			var shop: Dictionary = SpeederUpgrades.shop(str(s.cfg.shop))
			assert_false(shop.is_empty(), "%s: shop %s" % [s.id, s.cfg.shop])
			assert_false(names.has(shop.name), "%s is one person" % shop.name)
			names[shop.name] = true
			assert_eq(bool(shop.get("sells_speeders", false)), kind == "speeder_seller", "%s: a seller sells speeders, a tuner fits parts" % shop.name)
			for k in ["hello", "no_speeder", "bought", "too_poor", "scrapped"]:
				assert_ne(str(shop.lines.get(k, "")), "", "%s: %s" % [shop.name, k])
			assert_ne(str(shop.lines.hello), str(SpeederUpgrades.mechanic().lines.hello), "%s has their own words" % shop.name)
			# The stall fits: its lift pad (the location's bay) is on the square.
			assert_gte(float(s.width), 22.0, "%s: room for the stall and its pad" % s.id)
			for d in s.cfg.get("display", []):
				var cfg := HoverModel.load_config(str(d[0]))
				assert_true((cfg.look.paints as Dictionary).has(str(d[1])), "%s shows a %s in %s" % [s.id, d[0], d[1]])
		assert_gte((kinds[kind] as Array).size(), 2)
	for s in kinds.speeder_seller:
		assert_gte((s.cfg.get("display", []) as Array).size(), 2, "%s has speeders out for show" % s.id)
	assert_eq(names.size(), 5)
