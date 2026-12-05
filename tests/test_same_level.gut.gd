extends GutTest
## No two faces on one plane (docs/RENDER_RULES.md rule 7b): two surfaces at
## exactly the same level that overlap flash as the camera moves. The check
## (tests/same_level.gd) finds every such pair among a thing's boxes; the red
## world's ways up, the port's road down and the skyway have none.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const SameLevel := preload("res://tests/same_level.gd")

var planet: Dictionary
var sp: PlanetSphere
var spots := {}


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	planet = PlanetGen.build("port_red", cc)
	sp = PlanetTerrain.for_planet(planet).sphere
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m


func _box(at: Vector3, size: Vector3, name: String, turn := 0.0) -> Array:
	return [Transform3D(Basis(Vector3.UP, turn), at), size, name]


func _say(hits: Array) -> String:
	if hits.is_empty():
		return ""
	return "%d, first %s on %s at %s" % [hits.size(), hits[0].a, hits[0].b, hits[0].at]


func test_the_check_finds_two_slabs_that_lap_at_one_level() -> void:
	var a := _box(Vector3.ZERO, Vector3(10, 0.5, 4), "a")
	# Lapping a metre, tops and undersides on one plane, and both sides too.
	var hits: Array = SameLevel.find([a, _box(Vector3(9, 0, 0), Vector3(10, 0.5, 4), "b")])
	assert_eq(hits.size(), 4, "top, underside and both sides")
	# Turned on it, as road pieces round a bend: the top and the underside.
	assert_eq(SameLevel.find([a, _box(Vector3(8, 0, 1), Vector3(10, 0.5, 4), "b", 0.3)]).size(), 2)


func test_the_check_passes_what_the_rule_allows() -> void:
	var a := _box(Vector3.ZERO, Vector3(10, 0.5, 4), "a")
	assert_eq(SameLevel.find([a, _box(Vector3(10, 0, 0), Vector3(10, 0.5, 4), "b")]).size(), 0, "end to end: an edge, not a face")
	assert_eq(SameLevel.find([a, _box(Vector3(8, -0.02, 1), Vector3(10, 0.5, 3.96), "b", 0.3)]).size(), 0, "lapping, but 2 cm down and narrower")
	assert_eq(SameLevel.find([a, _box(Vector3(0, 0.65, 1.8), Vector3(10, 0.8, 0.4), "kerb")]).size(), 0, "a kerb standing on its slab, back to back")
	assert_eq(SameLevel.find([a, _box(Vector3(30, 0, 0), Vector3(10, 0.5, 4), "far")]).size(), 0, "one plane, nowhere near")


func test_the_check_knows_what_shows() -> void:
	var a := [Transform3D(Basis.IDENTITY, Vector3.ZERO), Vector3(10, 0.5, 4), "a", "red"]
	var b := [Transform3D(Basis.IDENTITY, Vector3(9, 0, 0)), Vector3(10, 0.5, 4), "b", "blue"]
	var twin := [Transform3D(Basis.IDENTITY, Vector3(9, 0, 0)), Vector3(10, 0.5, 4), "b", "red"]
	assert_eq(SameLevel.seen(SameLevel.find([a, b])).size(), 3, "two finishes: the top and both sides (an underside lies on something)")
	assert_eq(SameLevel.seen(SameLevel.find([a, twin])).size(), 0, "one finish looks the same on one plane")
	# A sheet lying on the lap, as a shack's roof lies on its top: the tops are
	# not seen, the sides still are.
	var sheet := [Transform3D(Basis.IDENTITY, Vector3(4.5, 0.35, 0)), Vector3(4, 0.2, 6), "sheet", "tin"]
	var hits: Array = SameLevel.find([a, b, sheet])
	assert_eq(hits.size(), 4, "the sheet adds none: it meets them back to back")
	assert_eq(SameLevel.seen(hits).size(), 2, "the top is covered")
	# A sheet over only part of the lap covers nothing.
	var part := [Transform3D(Basis.IDENTITY, Vector3(4.5, 0.35, 0)), Vector3(0.5, 0.2, 6), "part", "tin"]
	assert_eq(SameLevel.seen(SameLevel.find([a, b, part])).size(), 3)


## Every village's way up: the lift's bridge, the front ramp's pieces, kerbs,
## landings and bridge, and the frame it stands on.
func test_no_way_up_has_two_faces_on_one_plane() -> void:
	var st: Dictionary = planet.cfg.settlements
	var roads := 0
	for p in st.places:
		var m: Dictionary = spots.get("butte_" + str(p.id), {})
		if m.is_empty():
			continue
		var s := Settlements.site(p, st, sp, m)
		var boxes := Settlements.way_boxes(s)
		for b in s.get("piers", []):
			boxes.append([b[0], b[1], "pier_" + str(b[2])])
		assert_eq(_say(SameLevel.find(boxes)), "", "%s (%d boxes)" % [p.id, boxes.size()])
		if s.has("ramp"):
			roads += 1
			# A deck lying on the top is over the rock, not level with it.
			assert_gt(float(s.ramp.bridge.y), float(s.height) + 0.02, "%s: its bridge is proud of the rock's top" % p.id)
	assert_eq(roads, 5, "the five front ramps were checked")


## The port's road down and the skyway: its deck (pieces that lap at every
## bend), the ramps' lanes and spirals, the kerbs and the piers.
func test_the_port_s_road_and_the_skyway_have_none() -> void:
	var hd: Dictionary = Landforms.heights_of(planet.cfg)
	var roads := RoadNetwork.plan(planet, sp)
	var c: Dictionary = hd.centres[0]
	var way: Dictionary = Heights.way_of(c, sp, spots[str(c.rock)])
	Heights.way_piers(way, sp, roads)
	var wb := Settlements.way_boxes(way)
	for b in way.piers:
		wb.append([b[0], b[1], "pier"])
	assert_gt(wb.size(), 200)
	assert_eq(_say(SameLevel.find(wb)), "", "the port's road down")
	var sky: Dictionary = Heights.skyway_of(hd, sp, spots.values(), roads, [way])
	var sb := Settlements.way_boxes(sky)
	for b in sky.piers:
		sb.append([b[0], b[1], "pier"])
	assert_gt(sb.size(), 1000)
	assert_eq(_say(SameLevel.find(sb)), "", "the skyway")
	# Neighbours on the deck take turns lying low, so a lap is never level.
	var low := 0
	var deck := 0
	for p in sky.pieces:
		if str(p.kind) == "floor" and str(p.id).begins_with("road_s"):
			deck += 1
			if float(p.max.y) < -0.01:
				low += 1
	assert_almost_eq(float(low), float(deck) * 0.5, 1.0, "every other piece of the deck")


## Drawn pieces butt; what is solid and the ship's ground lap each joint
## instead, so nothing falls through a seam ("Only what is drawn" in the rule).
func test_the_ground_laps_the_joints_the_drawn_pieces_leave() -> void:
	var st: Dictionary = planet.cfg.settlements
	var floors := 0
	var wrong := 0
	for p in st.places:
		var m: Dictionary = spots.get("butte_" + str(p.id), {})
		if m.is_empty() or not p.has("front"):
			continue
		var s := Settlements.site(p, st, sp, m)
		for piece in Settlements.way_up(s):
			var span := Settlements.ground_span(piece)
			var mn: Vector3 = piece.min
			var mx: Vector3 = piece.max
			if str(piece.kind) != "floor":
				if span[0] != mn or span[1] != mx:
					wrong += 1
				continue
			floors += 1
			var a: Vector3 = span[0]
			var b: Vector3 = span[1]
			if absf((b.x - a.x) - (mx.x - mn.x) - Settlements.SEAM * 2.0) > 0.001:
				wrong += 1
			# On its own slope: the lap does not lift or drop the road.
			var g0 := (mx.y - mn.y) / (mx.x - mn.x)
			var g1 := (b.y - a.y) / (b.x - a.x)
			if str(piece.get("rise", "")) == "+x" and absf(g0 - g1) > 0.0001:
				wrong += 1
	assert_gt(floors, 300, "every piece of road on the five ramps")
	assert_eq(wrong, 0, "a floor laps SEAM over each end on its own slope; kerbs are as drawn")
