extends GutTest
## Issue #1111, the Red Heights' city plan: no place has a wall round it, the
## Crown's port is the middle of a city (a barracks compound, towers at the
## gate and the palace, the palace in view from the gate), people walk in
## every village, a rail leaves a way's mouth open and a shack stands on its
## ground. Pure: layouts and the city kit's plans, nothing built in a world.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const City := preload("res://src/systems/world/heights_city.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Layout := preload("res://src/systems/world/town_layout.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const Streets := preload("res://src/systems/world/quarter_streets.gd")

var planet: Dictionary
var st: Dictionary
var lays := {}


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	planet = PlanetGen.build("port_red", cc)
	st = planet.cfg.settlements
	for p in st.places:
		lays[str(p.id)] = SettlementGen.layout(p, st)


func _valid(lay: Dictionary) -> Array:
	var tl = Layout.new()
	tl.load_from_dict(lay)
	return tl.validate()


func _box(lay: Dictionary, id: String) -> Dictionary:
	for b in lay.boxes:
		if str(b.id) == id:
			return b
	return {}


func _marker(lay: Dictionary, id: String) -> Dictionary:
	for m in lay.markers:
		if str(m.id) == id:
			return m
	return {}


## No wall anywhere on the red world: not the port's, not the two towns' three
## walls, not Highfold's ring. Every layout is still a valid one.
func test_no_place_has_a_wall() -> void:
	var all := lays.duplicate()
	all["port"] = planet.town
	assert_eq(all.size(), 8, "the port and seven places")
	for id in all:
		var lay: Dictionary = all[id]
		var walls: Array = []
		for b in lay.boxes:
			if str(b.get("zone", "")) == "perimeter" or str(b.get("look", "")) == "ring_wall" or str(b.kind) == "ring" \
					or str(b.id).begins_with("wall_") or (str(b.id).begins_with("gate_") and str(b.id).ends_with("_lintel")):
				walls.append(str(b.id))
		assert_eq(walls, [], "%s has no wall" % id)
		assert_eq(_valid(lay), [], "%s is a valid layout" % id)
		assert_false(_marker(lay, "gate").is_empty(), "%s keeps its gate's way point" % id)
	# The switch is one line: a town that does not ask keeps its wall.
	var walled := TownGen.generate("walled", 24, 3, { "bay": "none" }, TownGen._read(SettlementGen.KIT_PATH))
	var kept := 0
	for b in walled.boxes:
		if str(b.id).begins_with("wall_"):
			kept += 1
	assert_gt(kept, 2, "another town's wall still stands")
	assert_false(SettlementGen.is_open({}, {}))
	assert_true(SettlementGen.is_open({}, st), "the red world's places are open by its settlements block")


## The Crown's port: what the garrison, the quarter and the speeder post lean
## on is where it was, the barracks is a compound with a tower a corner, and
## the gate and the palace have towers of their own.
func test_the_crown_s_port_is_a_city_centre() -> void:
	var town: Dictionary = planet.town
	assert_false(_box(town, "gate_apron").is_empty(), "the apron by the gate")
	assert_false(_marker(town, "desert_exit").is_empty())
	var posts := {}
	for m in town.markers:
		if str(m.get("role", "")) == "trooper_post":
			posts[str(m.id)] = m
	for id in ["trooper_gate_n", "trooper_gate_s", "trooper_tower", "trooper_tower_s", "trooper_tower_2", "trooper_tower_3", "trooper_tower_4"]:
		assert_true(posts.has(id), "a trooper on %s" % id)
	var drill := posts.keys().filter(func(k): return str(k).begins_with("trooper_drill_"))
	assert_gte(drill.size(), 4, "a squad in the drill yard (%d)" % drill.size())
	assert_gte(posts.size(), 16, "a garrison, not a guard post (%d)" % posts.size())
	# The compound: the hall, a second block, four towers, all inside its zone.
	var zone := {}
	for z in town.zones:
		if str(z.id) == "barracks":
			zone = z
	var hall := _box(town, "barracks_hall")
	var annex := _box(town, "barracks_annex")
	assert_false(annex.is_empty(), "a second block across the yard")
	var hall_area := (float(hall.max[0]) - float(hall.min[0])) * (float(hall.max[2]) - float(hall.min[2]))
	var zone_area := (float(zone.max[0]) - float(zone.min[0])) * (float(zone.max[1]) - float(zone.min[1]))
	assert_gt(zone_area, hall_area * 3.0, "the compound is three halls' ground (%.0f m2 round a %.0f m2 hall)" % [zone_area, hall_area])
	var towers := 0
	for b in town.boxes:
		if str(b.get("look", "")) == "watchtower":
			towers += 1
			assert_gt(float(b.max[1]), float(hall.max[1]), "%s stands over the hall" % b.id)
	assert_gte(towers, 5, "a tower a corner of the compound and a twin at the gate (%d)" % towers)
	var gate := _marker(town, "gate")
	var twin := _box(town, "watchtower_s")
	var first := _box(town, "watchtower")
	assert_lt(float(twin.max[2]), float(gate.pos[2]), "the twin is across the street from the first")
	assert_gt(float(first.min[2]), float(gate.pos[2]))
	for id in ["palace_tower_n", "palace_tower_s"]:
		assert_false(_box(town, id).is_empty(), "%s" % id)


## From the main gate you look down the street at the palace's face: nothing
## taller than a lamp stands in that line.
func test_the_palace_is_in_view_from_the_gate() -> void:
	var town: Dictionary = planet.town
	var gate := _marker(town, "gate")
	var face := 0.0
	for z in town.zones:
		if str(z.id) == "palace":
			face = float(z.max[0])
			assert_lt(float(z.min[1]), float(gate.pos[2]), "the palace is on the gate's line")
			assert_gt(float(z.max[1]), float(gate.pos[2]))
	assert_lt(face, float(gate.pos[0]) - 150.0, "the length of the town away (%.0f m)" % (float(gate.pos[0]) - face))
	var half := 5.0
	for b in town.boxes:
		if str(b.kind) in ["floor", "overhead"] or float(b.max[1]) <= 5.0:
			continue
		var in_line := float(b.max[0]) > face + 1.0 and float(b.min[0]) < float(gate.pos[0]) \
			and float(b.min[2]) < float(gate.pos[2]) + half and float(b.max[2]) > float(gate.pos[2]) - half
		assert_false(in_line, "%s stands %.1f m high between the gate and the palace" % [b.id, float(b.max[1])])


## People walk in every place: at least two routes, and every resident on one.
func test_people_walk_in_every_place() -> void:
	for id in lays:
		var lay: Dictionary = lays[id]
		var walked := {}
		var residents := 0
		var walking := 0
		for m in lay.markers:
			if m.has("patrol"):
				walked[str(m.patrol)] = true
			if str(m.id).begins_with("resident_"):
				residents += 1
				if m.has("patrol"):
					walking += 1
		assert_gte(walked.size(), 2, "%s has people on %d routes" % [id, walked.size()])
		assert_gt(residents, 0)
		assert_eq(walking, residents, "%s: every resident walks (%d of %d)" % [id, walking, residents])
		var ids := {}
		for r in lay.routes:
			ids[str(r.id)] = (r.points as Array).size()
		for rid in walked:
			assert_true(ids.has(rid), "%s's route %s is in its layout" % [id, rid])
			assert_gte(int(ids.get(rid, 0)), 3, "there and back")


## A shelf's rail leaves a gap where a way crosses it: a road whose deck is at
## the shelf's level, and the strip by a place's lift.
func test_a_rail_is_open_at_a_way_s_mouth() -> void:
	var road := [[Vector2(100.0, 0.0), 10.0, 40.0]]
	var bins = City.keep_bins(road)
	assert_true(City.rail_open(bins, Vector2(100.0, -2.0), Vector2(100.0, 2.0), 42.0, 1.1), "a road at the shelf's level")
	assert_false(City.rail_open(bins, Vector2(100.0, 20.0), Vector2(100.0, 24.0), 42.0, 1.1), "beside it the rail stands")
	assert_false(City.rail_open(bins, Vector2(100.0, -2.0), Vector2(100.0, 2.0), 80.0, 1.1), "a road far under the shelf does not open it")
	assert_false(City.rail_open(bins, Vector2(100.0, -2.0), Vector2(100.0, 2.0), 20.0, 1.1), "nor one over it")
	assert_true(City.rail_open([], Vector2(60.0, -2.0), Vector2(60.0, 2.0), 42.0, 1.1, 4.0), "the gate's strip")
	assert_false(City.rail_open([], Vector2(-60.0, -2.0), Vector2(-60.0, 2.0), 42.0, 1.1, 4.0), "not the far side")
	assert_false(City.rail_open([], Vector2(60.0, 10.0), Vector2(60.0, 14.0), 42.0, 1.1, 4.0))
	assert_gt(float(City.data().rail.gate_half_m), 2.0, "wide enough to walk through, in data")


## A shack stands on the ground under it: on ground that falls away from the
## rock's foot, every shack's base is at its lowest corner's ground or under
## it, and where the ground is too steep to seat one there is none.
func test_a_shack_stands_on_its_ground() -> void:
	var mats := LookMaterials.new()
	mats.style = TownStyle.parse("red_rock")
	var data := Landforms.load_data()
	var plan := {}
	for v in data.mountain_sets.heights.variants:
		if v.id == "terrace_city":
			plan = RockMountain.plan(v, data.mountain)
	var n := int(City.data().far.sectors)
	# The ball falling away from the rock's flat frame, as it does in the world,
	# and a ditch too steep to build on.
	var ground := func(p: Vector2) -> float:
		return -p.length_squared() / 8000.0 - (30.0 if absf(p.y - 60.0) < 3.0 else 0.0)
	var kits: Array = []
	for i in n:
		kits.append(Kit.new(mats, null))
	var flat: Dictionary = City.shanty(kits, mats, plan, Transform3D.IDENTITY, "noir", 2, true, -1, true, [])
	var kits2: Array = []
	for i in n:
		kits2.append(Kit.new(mats, null))
	var sh: Dictionary = City.shanty(kits2, mats, plan, Transform3D.IDENTITY, "noir", 2, true, -1, true, [], ground)
	assert_gt(int(sh.shacks), 400, "still a crowd (%d)" % int(sh.shacks))
	assert_gt(int(sh.get("unseated", 0)), 0, "none over the ditch (%d left out)" % int(sh.get("unseated", 0)))
	assert_lt(int(sh.shacks), int(flat.shacks))
	var floating := 0
	var worst := 0.0
	for b in sh.boxes:
		var xf: Transform3D = b[0]
		var size: Vector3 = b[1]
		var foot := xf.origin.y - size.y * 0.5
		var lo := INF
		for sx in [-0.5, 0.0, 0.5]:
			for sz in [-0.5, 0.0, 0.5]:
				var c := xf * Vector3(size.x * sx, 0.0, size.z * sz)
				lo = minf(lo, float(ground.call(Vector2(c.x, c.z))))
		worst = maxf(worst, foot - lo)
		if foot - lo > 0.5:
			floating += 1
	assert_eq(floating, 0, "no shack's foot is over its ground (the worst is %.2f m)" % worst)


## The two mountain towns' tops are neighbourhoods: rows of homes and streets
## round the town out to the rim, the way from the gate to the lift left open,
## people on the streets in the town's own folk, and a landing field with a
## few pads and one ship parked.
func test_the_towns_tops_are_neighbourhoods() -> void:
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var data: Dictionary = Landforms.heights_of(planet.cfg)
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	var mats := LookMaterials.new()
	mats.style = TownStyle.parse("red_rock")
	var cc = CoreScript.new()
	cc.load_from()
	var seen := 0
	for c in data.centres:
		if not str(c.rock).begins_with("butte_"):
			continue
		var id := str(c.rock).trim_prefix("butte_")
		seen += 1
		assert_true(c.has("quarter"), "%s has a quarter in the heights file" % id)
		var e: Dictionary = Heights.site(c, sp, spots[str(c.rock)], 1)
		var life := Heights.life_of(planet, str(c.id))
		var q := Heights.quarter_on_top(c, e, Heights.place_layout(planet, id), life)
		assert_false(q.is_empty(), "%s: a quarter on its top" % id)
		if q.is_empty():
			continue
		var lay: Dictionary = lays[id]
		assert_almost_eq(float(q.y), float(e.plan.height) + 0.02, 0.001, "%s: the paving is level with the town's own" % id)
		var kits: Array = []
		for i in int(City.data().far.sectors):
			kits.append(Kit.new(mats, null))
		var keep = City.keep_bins([])
		var homes: Array = City.quarter(kits, mats, e.rock, q, int(e.seed), true, -1, keep).boxes
		assert_gt(homes.size(), 150, "%s: rows of homes round the town (%d)" % [id, homes.size()])
		var hole: Rect2 = q.hole
		var tier: Dictionary = q.tier
		var in_town := 0
		var in_clear := 0
		var off := 0
		for h in homes:
			var o: Vector3 = (h[0] as Transform3D).origin
			var p := Vector2(o.x, o.z)
			if hole.grow(-0.5).has_point(p):
				in_town += 1
			for cr in q.clear:
				if (cr as Rect2).grow(-0.5).has_point(p):
					in_clear += 1
			if p.length() > RockMountain.wall(tier, p.angle(), float(tier.top)):
				off += 1
		assert_eq(in_town, 0, "%s: no home stands in the town" % id)
		assert_eq(in_clear, 0, "%s: none on the way to the lift or on a square" % id)
		assert_eq(off, 0, "%s: none past the rim" % id)
		# The way in: from the gate's side of the town to past the rim, on the lift's line.
		var way: Rect2 = q.clear[0]
		assert_true(way.has_point(Vector2(hole.end.x + 1.0, 0.0)), "%s: the way starts at the town" % id)
		assert_true(way.has_point(Vector2(RockMountain.wall(tier, 0.0, float(tier.top)) + 1.0, 0.0)), "%s: and runs to the rim" % id)
		# Its lift's bridge starts at the rim (the place's paved_top).
		var place := {}
		for p in st.places:
			if str(p.id) == id:
				place = p
		assert_true(bool(place.get("paved_top", false)), "%s is a paved top" % id)
		# People in the town's own folk, on streets planned from the same rows.
		var plan := Streets.plan(q, int(e.seed), life, keep)
		assert_gt((plan.walkers as Array).size(), 20, "%s: places to walk (%d)" % [id, (plan.walkers as Array).size()])
		for sid in life.walkers.soldiers:
			assert_false(cc.get_soldier(str(sid)).is_empty(), "%s walks there" % sid)
			assert_true(str(sid).begins_with(str(place.folk)), "%s is one of %s's folk" % [sid, id])
		# The landing field.
		var fields := 0
		for sq in q.squares:
			if str(sq.kind) != "landing":
				continue
			fields += 1
			var pads := Streets.pads(sq)
			var r := float(life.landing.pad_radius_m) + float(life.landing.rim_m)
			assert_gte(pads.size(), 3, "%s: a few pads (%d)" % [id, pads.size()])
			for i in pads.size():
				var pp: Vector2 = pads[i]
				assert_true((sq.rect as Rect2).grow(-r).has_point(pp), "%s: pad %d is on its square" % [id, i])
				assert_true(Streets.on_top(q, pp, r), "%s: pad %d is on the top" % [id, i])
				for j in i:
					assert_gt(pp.distance_to(pads[j]), 2.0 * r + 1.0, "%s: pads %d and %d stand apart" % [id, i, j])
			var ship := str(sq.cfg.get("ship", ""))
			assert_false(cc.get_ship(ship).is_empty(), "%s: the parked ship %s is a ship we have" % [id, ship])
			var k := int(sq.cfg.get("ship_pad", 0))
			assert_true(k >= 0 and k < pads.size(), "it stands on one of the pads")
			assert_gte(pads.size() - 1, 2, "%s: the others are open" % id)
		assert_eq(fields, 1, "%s has one landing field" % id)
	assert_eq(seen, 2, "Sootwell and the Pilgrims' Rest")
	# The pads' two surfaces are in the look file.
	for k in ["pad", "pad_rim"]:
		assert_true((City.data().floors as Dictionary).has(k), "floors.%s" % k)


## Two of the Remnant's outposts stand in two villages, on their rocks' tops:
## the home world's building and a refinery beside the houses, on a yard of
## sand level with the top; one pin on the map for the outpost and its village,
## "Outpost" and the village's name.
## The ground out front of the port's gate is paved (a forecourt over the
## apron's sand), so the gate's street runs on into the quarter's streets.
func test_the_crown_s_gate_opens_onto_a_paved_forecourt() -> void:
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var data: Dictionary = Landforms.heights_of(planet.cfg)
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	var c: Dictionary = data.centres[0]
	var e: Dictionary = Heights.site(c, sp, spots[str(c.rock)], 1)
	var q := Heights.quarter_of(c, sp, e, planet.town, data.get("crown", {}), Heights.life_of(planet, "crown"))
	assert_eq((q.forecourts as Array).size(), 1, "one apron, one forecourt")
	var fc: Rect2 = q.forecourts[0]
	var rect: Rect2 = q.rect
	assert_almost_eq(fc.position.x, rect.end.x, 0.5, "it starts at the town's gate side")
	assert_gt(fc.size.x, 20.0, "and is a square's depth")
	assert_true((q.hole as Rect2).grow(0.01).encloses(fc), "the top's paving butts it")
	assert_true(City.FLOORS.has("forecourt") and City.data().floors.has("forecourt"), "it has its own surface")
	var mats := LookMaterials.new()
	mats.style = TownStyle.parse("red_rock")
	var kit = Kit.new(mats, null)
	var made := City.street_paint(kit, mats, e.rock, q, { "stretches": [], "squares": [] })
	assert_gt(made, 3, "laid in pieces (%d)" % made)
	assert_almost_eq(float(made) * 24.0, maxf(fc.size.x, fc.size.y), 24.0, "of 24 m or so along it")
	assert_gt(float(City.STREET_LIFT.forecourt), float(City.STREET_LIFT.square), "over the streets and squares that reach it, never level with one")


## Issue #1111: a village's rock wears the city as a centre's does (blocks on its
## shelves, the shanty at its foot), and the two with room have rows of homes on
## their tops round the village, off the outpost's yard, with people walking.
func test_the_villages_are_neighbourhoods() -> void:
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var data: Dictionary = Landforms.heights_of(planet.cfg)
	var cc = CoreScript.new()
	cc.load_from()
	var villages: Array = data.get("villages", [])
	var places := {}
	for p in st.places:
		places[str(p.id)] = p
	var dressed := {}
	for c in villages:
		var id := str(c.rock).trim_prefix("butte_")
		assert_true(str(c.rock).begins_with("butte_") and places.has(id), "%s is a place's rock" % c.rock)
		assert_false((data.centres as Array).any(func(k): return str(k.rock) == str(c.rock)), "%s is not a centre too" % c.rock)
		assert_true(City.data().has(str(c.look)), "%s wears a look the city has" % c.id)
		assert_true(not c.has("district") or City.data().districts.has(str(c.district)), "%s: and a district it has" % c.id)
		dressed[id] = c
	for p in st.places:
		if str(p.kind) != "town":
			assert_true(dressed.has(str(p.id)), "%s is dressed" % p.id)
	PlanetSphere.current = sp
	var g := WorldGround.new()
	g.setup({ "terrain": { "sphere_radius": sp.radius } })
	var h = Heights.new()
	add_child_autofree(h)
	h.setup(null, g, planet)
	h.build()
	var tops := 0
	for c in villages:
		var id := str(c.rock).trim_prefix("butte_")
		var e: Dictionary = h.centre(str(c.id))
		assert_false(e.is_empty(), "%s is built" % c.id)
		if e.is_empty():
			continue
		assert_gt(int(e.blocks), 10, "%s: blocks on its shelves (%d)" % [c.id, int(e.blocks)])
		assert_gt(int(e.shacks), 250, "%s: a shanty at its foot (%d)" % [c.id, int(e.shacks)])
		assert_eq(int(e.unseated), 0, "%s: no shack off its ground" % c.id)
		assert_eq((e.towers as Array).size(), 0, "%s: a village has no towers" % c.id)
		if not c.has("quarter"):
			assert_false(e.has("quarter"))
			continue
		tops += 1
		var q: Dictionary = e.quarter
		var hole: Rect2 = q.hole
		var tier: Dictionary = q.tier
		assert_gt(int(e.homes), 8, "%s: homes round the village (%d)" % [c.id, int(e.homes)])
		assert_true(bool(places[id].get("paved_top", false)) or not places[id].has("lift"), "%s: its lift's bridge starts at the rim" % id)
		# An outpost on this top: its yard is cleared, so no home or street is on it.
		var yards: Array = c.get("yards", [])
		for lm in planet.get("world", {}).get("landmarks", []):
			if str(lm.get("top_of", "")) != id:
				continue
			assert_eq(yards.size(), 1, "%s names the outpost's yard" % c.id)
			var loc: Dictionary = cc.get_location(str(lm.location))
			var reach := float(loc.pad_half) + float(loc.pad_blend)
			var inv: Transform3D = (e.rock as Transform3D).affine_inverse()
			var at: Vector3 = inv * sp.surface_at(float(lm.at[0]), float(lm.at[2]))
			for yd in yards:
				assert_lt(Vector2(at.x - float(yd[0]), at.z - float(yd[1])).length(), 1.0, "%s: the yard is where the outpost is" % c.id)
				assert_gte(float(yd[2]), reach, "%s: and as wide as its pad" % c.id)
				var yard := Rect2(float(yd[0]) - reach, float(yd[1]) - reach, reach * 2.0, reach * 2.0)
				assert_true((q.clear as Array).any(func(cr): return (cr as Rect2).grow(0.01).encloses(yard)), "%s: the yard is cleared" % c.id)
				assert_almost_eq(PlanetTerrain.TOP_YARD_LIFT - (float(q.y) - float(e.plan.height)), 0.04, 0.021, "%s: its sand lies over the paving, not level with it" % c.id)
		var mats := LookMaterials.new()
		mats.style = TownStyle.parse("red_rock")
		var kits: Array = []
		for i in int(City.data().far.sectors):
			kits.append(Kit.new(mats, null))
		var in_hole := 0
		var off := 0
		for b in City.quarter(kits, mats, e.rock, q, int(e.seed), true, -1, e.get("bins", [])).boxes:
			var o: Vector3 = (b[0] as Transform3D).origin
			var p2 := Vector2(o.x, o.z)
			in_hole += 1 if hole.grow(-0.5).has_point(p2) else 0
			for cr in q.clear:
				in_hole += 1 if (cr as Rect2).grow(-0.5).has_point(p2) else 0
			off += 1 if p2.length() > RockMountain.wall(tier, p2.angle(), float(tier.top)) else 0
		assert_eq(in_hole, 0, "%s: no home in the village, on the yard or on the way in" % c.id)
		assert_eq(off, 0, "%s: none past the rim" % c.id)
		# The paving that is drawn stops at the hole and never runs past the rim.
		var paved_in := 0
		var past := 0
		var arr: Array = City.terrace_mesh(q).surface_get_arrays(0)
		for v in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			var pv := Vector2(v.x, v.z)
			paved_in += 1 if hole.grow(-0.5).has_point(pv) else 0
			past += 1 if (pv - (q.centre as Vector2)).length() > City.terrace_edge(q, (pv - (q.centre as Vector2)).angle()) + 0.05 else 0
		assert_eq(paved_in, 0, "%s: no paving in the village" % c.id)
		assert_eq(past, 0, "%s: none past the rim" % c.id)
		# People of the village's folk walk its streets.
		var life := Heights.life_of(planet, str(c.id))
		assert_false(life.is_empty(), "%s has street life" % c.id)
		assert_gt((e.streets.walkers as Array).size(), 3, "%s: places to walk (%d)" % [c.id, (e.streets.walkers as Array).size()])
		for sid in life.walkers.soldiers:
			assert_false(cc.get_soldier(str(sid)).is_empty(), "%s walks there" % sid)
			assert_true(str(sid).begins_with(str(places[id].folk)), "%s is one of %s's folk" % [sid, id])
	assert_eq(tops, 2, "Highfold's and Scree Ledge's tops have room for homes")


func test_two_outposts_stand_in_two_villages() -> void:
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	var cc = CoreScript.new()
	cc.load_from()
	var names := {}
	for p in st.places:
		names[str(p.id)] = str(p.name)
	var front: Array = Territory.outposts("red")
	var village_pins := {}
	for p in GlobeMap.settlement_pins(planet):
		village_pins[str(p.id)] = p
	var all_pins := {}
	for p in GlobeMap.pins(planet.world, planet):
		all_pins[str(p.id)] = p
	var seen := 0
	for lm in planet.world.landmarks:
		if not lm.has("top_of"):
			continue
		seen += 1
		var id := str(lm.id)
		var place := str(lm.top_of)
		assert_true(names.has(place), "%s stands in a place of the red world (%s)" % [id, place])
		assert_true(front.has(id), "%s is still one of the red front's outposts" % id)
		assert_false(lm.has("clear"), "%s: no clear circle (it would keep the village's own rock off)" % id)
		var loc: Dictionary = cc.get_location(id)
		assert_eq(str(loc.label), "Outpost " + str(names[place]), "one name for the two")
		assert_true(all_pins.has(id), "%s has its pin" % id)
		assert_eq(str(all_pins[id].label), "Outpost " + str(names[place]))
		assert_false(village_pins.has("settlement_" + place), "%s has no second pin" % place)
		# Where it stands: on the top, clear of the village's houses and inside the rim.
		var m: Dictionary = spots["butte_" + place]
		var pl := RockMountain.placement(sp, m.map, m.plan)
		var g: Transform3D = pl.frame
		var rock := Transform3D(g.basis * Basis(Vector3.UP, float(pl.yaw)), g.origin - g.basis.y * float(pl.sink))
		var inv := rock.affine_inverse()
		var h := float(m.plan.height)
		var at := Vector2(float(lm.at[0]), float(lm.at[2]))
		var o := inv * sp.surface_at(at.x, at.y)
		assert_almost_eq(o.y, h + 0.06, 0.02, "%s: its yard is level with the top (%.2f over a %.2f m top)" % [id, o.y, h])
		var half := float(loc.pad_half)
		var lay: Dictionary = lays[place]
		var c := SettlementGen.centre(lay)
		var town := Rect2(float(lay.bounds.min[0]) - c.x, float(lay.bounds.min[1]) - c.y,
			float(lay.bounds.max[0]) - float(lay.bounds.min[0]), float(lay.bounds.max[1]) - float(lay.bounds.min[1]))
		var q := Vector2(o.x, o.z)
		assert_gt(City._rect_dist(town, q), half, "%s: the yard is clear of the village's floor" % id)
		var top: Dictionary = (m.plan.tiers as Array)[-1]
		for i in 24:
			var e := q + Vector2.from_angle(TAU * float(i) / 24.0) * (half + float(loc.pad_blend) + 1.0)
			assert_lt(e.length(), RockMountain.wall(top, e.angle(), h), "%s: the yard and its edge are inside the rim" % id)
		# Everything in its file stands on the yard, at the top's level.
		var xf := Transform3D(PlanetSphere.tilt_to(sp.up_at(sp.surface_at(at.x, at.y))) * Basis(Vector3.UP, deg_to_rad(float(lm.yaw_deg))), sp.surface_at(at.x, at.y))
		var pts: Array = []
		for k in loc.points:
			var v = loc.points[k]
			if v is Array and not (v as Array).is_empty() and v[0] is Array:
				pts.append_array(v)
			else:
				pts.append(v)
		for b in loc.buildings:
			pts.append([float(b.position[0]) + float(b.size[0]) * 0.5, 0, float(b.position[2]) + float(b.size[2]) * 0.5])
			pts.append([float(b.position[0]) - float(b.size[0]) * 0.5, 0, float(b.position[2]) - float(b.size[2]) * 0.5])
		for pr in loc.props:
			pts.append(pr.at)
		assert_gt(pts.size(), 12)
		for v in pts:
			var w := xf * Vector3(float(v[0]), 0.0, float(v[2]))
			var mm := sp.world_to_map(w)
			var on := inv * sp.surface_at(mm.x, mm.y)
			assert_almost_eq(on.y, h + 0.06, 0.25, "%s: %s stands on the yard" % [id, v])
		# Its door (+x) is turned to the village.
		var door := inv * (xf * Vector3(10.0, 0.0, 0.0))
		assert_lt(Vector2(door.x, door.z).length(), q.length() - 8.0, "%s: the door faces the village" % id)
		# One refinery, no parked ship, and not a job's outpost (those come in over open ground).
		assert_eq(loc.get("refineries"), ["globe"])
		assert_true((loc.points as Dictionary).has("refinery_globe"))
		assert_false(loc.has("ship"))
		# A coarse mesh does not have the yard (it would spread out through the rock).
		var dir := sp.map_dir(at.x, at.y)
		assert_lt(sp.elevation(dir, 2.0, 0.2), sp.elevation(dir) - 50.0, "%s: the far ground under it is the valley's" % id)
		# The rock is where it was: its own seat does not feel the yard.
		assert_almost_eq((inv * sp.surface_at(m.map.x, m.map.y)).y, 0.0, 0.5 + float(pl.sink), "%s: the rock's middle is on the valley floor" % place)
	assert_eq(seen, 2, "Outpost Scree Ledge and Outpost Highfold")
	var board = CoreScript.read_json("res://content/core/board/bar_board.json")
	assert_true(board is Dictionary and not (board.jobs as Array).is_empty())
	for j in board.jobs:
		for k in ["targets", "outposts"]:
			for t in j.get(k, []):
				assert_false(str(t) in ["remnant_outpost_red_spur", "remnant_outpost_red_gorge"], "%s does not send you to a village's outpost" % j.id)
