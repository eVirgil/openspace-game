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
