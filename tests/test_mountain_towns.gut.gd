extends GutTest
## Issue #877: the mountain towns' data, checked without a scene. Every place's
## layout validates rule for rule, its people are its own folk (no Remnant, no
## home port local), each town has its cantina, barkeep and stall, every town
## fits on its peak's top, the lift's shaft stands clear of the rock with its
## bridge reaching the town's apron, every village has its front ramp of
## switchbacks (the Red Heights, phase 6: to one side of its gate, clear of its
## lift, the rock, the peaks and the valley roads, on piers out of its own
## lanes), and every place has its pin on the map.

const TownLayout := preload("res://src/systems/world/town_layout.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const CoreScript := preload("res://src/systems/dataload/core_content.gd")

var cc
var planet: Dictionary
var st: Dictionary
var sp: PlanetSphere
var sites: Dictionary = {}


func before_all() -> void:
	cc = CoreScript.new()
	cc.load_from()
	planet = PlanetGen.build("port_red", cc)
	st = planet.cfg.settlements
	sp = PlanetTerrain.for_planet(planet).sphere
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	for p in st.places:
		var m: Dictionary = spots.get("butte_" + str(p.id), {})
		if not m.is_empty():
			sites[str(p.id)] = Settlements.site(p, st, sp, m)


func test_seven_places_three_kinds() -> void:
	assert_eq((st.places as Array).size(), 7)
	assert_eq(sites.size(), 7, "every place has its peak")
	var kinds := {}
	for p in st.places:
		kinds[str(p.kind)] = int(kinds.get(str(p.kind), 0)) + 1
	assert_eq(kinds, { "town": 2, "ring": 1, "ledge": 4 })


func test_every_layout_validates() -> void:
	for id in sites:
		var t := TownLayout.new()
		t.load_from_dict(sites[id].lay)
		var errs: Array = t.validate()
		assert_eq(errs.size(), 0, "%s: %s" % [id, str(errs.slice(0, 3))])


func test_the_people_are_each_place_s_own_folk() -> void:
	for id in sites:
		var folk := str(sites[id].place.folk)
		for sid in SettlementGen.soldiers(sites[id].lay):
			if str(sid).ends_with("_dancer"):
				continue                     # the stage's dancer is the town kit's own
			assert_true(str(sid).begins_with(folk + "_"), "%s: %s is %s folk" % [id, sid, folk])
			assert_true(FileAccess.file_exists("res://content/core/soldiers/%s.json" % sid), sid + " has a profile")
		for m in sites[id].lay.markers:
			assert_ne(str(m.get("role", "")), "trooper_post", "%s: no Remnant post up here" % id)


func test_each_town_has_its_cantina_barkeep_and_stall() -> void:
	for id in sites:
		var lay: Dictionary = sites[id].lay
		var ids: Array = lay.boxes.map(func(b): return str(b.id))
		assert_true(lay.boxes.any(func(b): return str(b.get("look", "")) == "stall"), id + " has a stall")
		if str(sites[id].place.kind) == "ledge":
			assert_true(ids.has("shrine") and ids.has("watch"), id + ": a shrine and a watch tower")
			continue
		assert_true(ids.has("cantina_roof") and ids.has("bar_counter"), id + " has a cantina")
		var keep: Array = lay.markers.filter(func(m): return str(m.get("soldier", "")).ends_with("_barkeep"))
		assert_eq(keep.size(), 1, id + " has its barkeep")
		assert_gte(lay.boxes.filter(func(b): return str(b.get("look", "")).begins_with("hut_") or str(b.get("look", "")).begins_with("tower_")).size(), 4, id + ": homes")


func test_sootwell_has_a_dancer_on_its_stage() -> void:
	var lay: Dictionary = sites.sootwell.lay
	assert_true(lay.markers.any(func(m): return str(m.id).contains("dancer")), "the mining town's stage has its dancer")


func test_every_town_fits_on_its_top() -> void:
	for id in sites:
		var s: Dictionary = sites[id]
		var top: Dictionary = (s.plan.tiers as Array)[-1]
		var least := INF
		for i in 72:
			least = minf(least, RockMountain.wall(top, TAU * float(i) / 72.0, float(s.height)))
		assert_lt(SettlementGen.fit(s.lay), least - 2.0, "%s fits on its top (%.1f m in a %.1f m top)" % [id, SettlementGen.fit(s.lay), least])


func test_the_lift_stands_clear_and_its_bridge_reaches_the_town() -> void:
	var lifts := 0
	for id in sites:
		var s: Dictionary = sites[id]
		if not s.has("lift"):
			continue
		lifts += 1
		var l: Dictionary = s.lift
		var foot: Dictionary = (s.plan.tiers as Array)[0]
		var most := 0.0
		for i in 9:
			most = maxf(most, RockMountain._lobed(foot, deg_to_rad(-8.0 + 2.0 * i)))
		assert_gt(float(l.x) - float(st.lift.car_radius) - 0.35, most + 2.0, id + ": the tube stands off the rock")
		assert_gt(float(l.top) - float(l.bottom), 20.0, id + ": a real ride")
		var apron := float(s.lay.bounds.max[0]) - float(s.centre.x)
		if bool(s.place.get("paved_top", false)):
			# Issue #1111: the city paves this top to its rim, so the bridge starts there.
			var edge := RockMountain.wall((s.plan.tiers as Array)[-1], 0.0, float(s.height))
			assert_lte(float(l.deck[0]), edge, id + ": the bridge reaches the paved top")
			assert_gt(float(l.deck[0]), apron, id + ": and does not run on across its street")
		else:
			assert_lte(float(l.deck[0]), apron, id + ": the bridge reaches the apron")
	assert_eq(lifts, 6, "the two centres and the four ledge hamlets ride up; Highfold has only its road")


## The five villages with a front ramp (the Red Heights, phase 6): the ring
## town and the four ledge hamlets.
func _fronts() -> Array:
	return sites.values().filter(func(s): return s.has("ramp") and s.ramp.has("foot"))


func test_every_village_has_a_front_ramp_of_switchbacks() -> void:
	var fc: Dictionary = st.front
	assert_eq(_fronts().size(), 5, "Highfold and the four ledge hamlets")
	for s in _fronts():
		var id := str(s.id)
		var rp: Dictionary = s.ramp
		assert_eq(int(rp.legs) % 2, 0, id + ": the foot in the outer lane, the top in the inner one")
		assert_between(float(rp.leg), float(fc.leg_min_m), float(fc.leg_max_m), id + ": its legs are a leg long")
		assert_almost_eq(float(rp.grade), float(fc.grade), 0.001, id + ": the legs climb at the grade")
		var segs: Array = rp.segments
		var turns := 0
		for i in segs.size():
			var sg: Dictionary = segs[i]
			var grade := (float(sg.y1) - float(sg.y0)) / float(sg.len)
			assert_lt(grade, float(fc.grade) + 0.001, id + ": a speeder's climb")
			assert_gte(grade, -0.001, id + ": never back down")
			if i > 0:
				assert_almost_eq(float(sg.y0), float(segs[i - 1].y1), 0.01, id + ": no step between pieces")
			if bool(sg.get("landing", false)):
				# A hairpin is one level slab, as wide as both lanes and the gap, as
				# deep as the bend is wide: nothing laps on it (RENDER_RULES 7b).
				turns += 1
				assert_eq(float(sg.y0), float(sg.y1), id + ": a hairpin's landing is level")
				assert_almost_eq(float(sg.len), 2.0 * float(fc.turn_m) + float(fc.width_m) + 0.4, 0.01, id + ": across both lanes")
				assert_almost_eq(float(sg.z1) - float(sg.z0), float(fc.turn_m) + float(fc.width_m) * 0.5, 0.01, id + ": deep enough to turn on")
				assert_ne(bool(sg.mouth), bool(sg.get("open", false)), id + ": a kerb on its outer edge, none where the lanes come on")
		assert_eq(turns, int(rp.legs) - 1, id + ": a landing between each two legs")
		assert_almost_eq(float(segs[-1].y1), float(s.height) + Settlements.PROUD, 0.01, id + ": it ends at the top, proud of the rock")
		assert_almost_eq(float(segs[0].y0), float(rp.y0), 0.01, id + ": it starts on its landing")
		assert_almost_eq(float(segs[0].y1), float(rp.y0), 0.01, id + ": which is level")
		assert_true(bool(segs[0].mouth) and bool(segs[0].get("open", false)), id + ": no kerb on the landing")
		assert_true(bool(segs[-1].mouth) or bool(segs[-1].get("open", false)), id + ": the bridge turns in where it ends")
		# The landing is on the ground, out past the rock's foot.
		var foot: Vector3 = rp.foot
		var w: Vector3 = (s.rock as Transform3D) * Vector3(foot.x, 0.0, foot.z)
		var mm := sp.world_to_map(w)
		var sand := ((s.rock as Transform3D).affine_inverse() * sp.surface_at(mm.x, mm.y)).y
		assert_almost_eq(float(rp.y0), sand, 0.3, id + ": the landing lies on the sand")
		var box: Array = rp.box
		for a in 73:
			var q := Vector2.from_angle(deg_to_rad(-90.0 + 2.5 * a)) * RockMountain._lobed((s.plan.tiers as Array)[0], deg_to_rad(-90.0 + 2.5 * a))
			if q.y > float(box[2]) and q.y < float(box[3]):
				assert_lt(q.x, float(box[0]) - 3.0, id + ": the lanes stand off the rock's foot")
		# The bridge reaches the town's floor.
		var apron := float(s.lay.bounds.max[0]) - float(s.centre.x)
		assert_lte(float(rp.bridge.x0), apron, id + ": the bridge reaches the apron")
		assert_almost_eq(float(rp.bridge.x1), float(rp.radius) - float(rp.width) * 0.5, 0.01, id + ": from the inner lane's edge (the lane's last piece is the ground from there)")
		assert_almost_eq(float(segs[-1].len), float(rp.width), 0.01, id + ": that last piece is as long as the bridge is wide")


func test_a_front_ramp_stands_to_its_side_clear_of_the_lift() -> void:
	for s in _fronts():
		var id := str(s.id)
		var rp: Dictionary = s.ramp
		var side := 1.0 if str(s.place.front) == "left" else -1.0
		assert_true(str(s.place.front) in ["left", "right"], id + ": to one side of its gate")
		assert_eq(float(rp.bridge.from), -side, id + ": the road comes onto the bridge from its side")
		if not s.has("lift"):
			assert_eq(float(rp.bridge.z), 0.0, id + ": no lift: the bridge is on the gate's line")
			continue
		# Everything of it is off the lift's bridge and its tube.
		var keep := Settlements.DECK_W * 0.5 + 1.0
		assert_almost_eq(float(rp.bridge.z), side * float(st.front.side_m), 0.01, id + ": its bridge lands beside the lift's")
		assert_gt(absf(float(rp.bridge.z)) - float(rp.bridge.half), keep, id + ": clear of the lift's bridge")
		for p in Settlements.way_up(s):
			if not str(p.id).begins_with("road_"):
				continue
			var xf: Transform3D = p.xf
			for cx in [(p.min as Vector3).x, (p.max as Vector3).x]:
				for cz in [(p.min as Vector3).z, (p.max as Vector3).z]:
					var q := xf * Vector3(cx, 0.0, cz)
					assert_gt(q.z * side, keep, "%s: %s keeps to its side" % [id, p.id])
		for b in s.piers:
			var q: Vector3 = (b[0] as Transform3D).origin
			var bs: Basis = (b[0] as Transform3D).basis
			var reach_z := (absf(bs.x.z) * (b[1] as Vector3).x + absf(bs.z.z) * (b[1] as Vector3).z) * 0.5
			assert_gt(q.z * side - reach_z, keep, "%s: so do its piers (%s)" % [id, b[2]])
		# The valley road still ends at the lift's door.
		var e: Dictionary = RoadNetwork.road_ends(planet, sp)[id]
		var door := (s.rock as Transform3D) * Vector3(float(s.lift.x) + float(st.lift.car_radius) + 4.0, 0.0, 0.0)
		assert_lt(sp.ground_dist(e.at, sp.world_to_map(door)), 1.0, id + ": the road ends at the lift's door")


func test_the_valley_road_runs_onto_highfold_s_landing() -> void:
	var s: Dictionary = sites.highfold
	var rp: Dictionary = s.ramp
	var e: Dictionary = RoadNetwork.road_ends(planet, sp).highfold
	var rock: Transform3D = s.rock
	var at := rock.affine_inverse() * sp.surface_at(e.at.x, e.at.y)
	var foot: Vector3 = rp.foot
	assert_almost_eq(at.x, foot.x, 0.5, "in the outer lane's line")
	assert_lt(absf(at.z - foot.z), float(rp.width) * 0.5 + 1.5, "at the landing's near edge")
	var from := rock.affine_inverse() * sp.surface_at(e.approach.x, e.approach.y)
	assert_almost_eq(from.x, foot.x, 3.0, "and it comes straight on")
	assert_lt(from.z * signf(foot.z), 0.0, "from the other side of the gate's line")
	# The road the game lays ends there.
	var road: Dictionary = RoadNetwork.plan(planet, sp).filter(func(r): return str(r.id) == "highfold_road")[0]
	var last := rock.affine_inverse() * sp.surface_at((road.pts[-1] as Vector2).x, (road.pts[-1] as Vector2).y)
	var first := rock.affine_inverse() * sp.surface_at((road.pts[0] as Vector2).x, (road.pts[0] as Vector2).y)
	var end: Vector3 = last if Vector2(last.x, last.z).length() < Vector2(first.x, first.z).length() else first
	assert_lt(Vector2(end.x - foot.x, end.z - foot.z).length(), float(rp.width), "highfold_road ends on the landing")


func test_no_peak_and_no_road_stands_in_a_front_ramp() -> void:
	var all: Array = Landforms.mountain_spots(Landforms.load_for(planet), sp)
	var roads: Array = RoadNetwork.plan(planet, sp)
	for s in _fronts():
		var id := str(s.id)
		var inv := (s.rock as Transform3D).affine_inverse()
		var box: Array = s.ramp.box
		for m in all:
			if str(m.id) == "butte_" + id:
				continue
			var l := inv * sp.surface_at((m.map as Vector2).x, (m.map as Vector2).y)
			var d := Vector2(maxf(maxf(float(box[0]) - l.x, l.x - float(box[1])), 0.0), maxf(maxf(float(box[2]) - l.z, l.z - float(box[3])), 0.0)).length()
			assert_gt(d, float(m.plan.radius), "%s: %s's foot is out of its lanes" % [id, m.id])
		# No road under a low piece, in a kerb or through a pier.
		var low: Array = []
		for p in Settlements.way_up(s):
			if str(p.id).begins_with("road_") and (p.min as Vector3).y < float(s.ramp.y0) + 4.5 and (p.max as Vector3).y > float(s.ramp.y0) + 0.3:
				low.append(p)
		var hits := 0
		for r in roads:
			for q: Vector2 in r.pts:
				var l := inv * sp.surface_at(q.x, q.y)
				if l.x < float(box[0]) - 6.0 or l.x > float(box[1]) + 6.0 or l.z < float(box[2]) - 6.0 or l.z > float(box[3]) + 6.0:
					continue
				for p in low:
					var pl := (p.xf as Transform3D).affine_inverse() * l
					if pl.x > (p.min as Vector3).x - 1.0 and pl.x < (p.max as Vector3).x + 1.0 and pl.z > (p.min as Vector3).z - 1.0 and pl.z < (p.max as Vector3).z + 1.0:
						hits += 1
				for b in s.piers:
					var bl := (b[0] as Transform3D).affine_inverse() * l
					if absf(bl.x) < (b[1] as Vector3).x * 0.5 + 2.0 and absf(bl.z) < (b[1] as Vector3).z * 0.5 + 2.0 and (b[0] as Transform3D).origin.y - (b[1] as Vector3).y * 0.5 < float(s.ramp.y0) + 4.5:
						hits += 1
		assert_eq(hits, 0, id + ": every valley road runs clear of its switchbacks")


func test_a_front_ramp_s_piers_carry_it_and_stand_out_of_its_lanes() -> void:
	for s in _fronts():
		var id := str(s.id)
		var rp: Dictionary = s.ramp
		var kinds := {}
		for b in s.piers:
			kinds[str(b[2])] = int(kinds.get(str(b[2]), 0)) + 1
		assert_gt(int(kinds.get("column", 0)), 2, id + ": columns in the gap between the lanes")
		assert_gt(int(kinds.get("beam", 0)), int(rp.legs), id + ": a beam under every leg")
		assert_eq(int(kinds.get("arm", 0)), (int(rp.legs) - 1) * 2, id + ": an arm and a cross beam under each landing")
		assert_eq(int(kinds.get("kerb", 0)), (int(rp.legs) - 1) * 3 + 1, id + ": a kerb each side of a landing and across the gap, and one across the lane's end")
		assert_gt(int(kinds.get("post", 0)), 0, id + ": posts under the bridge")
		# Nothing of them in a speeder's way: along the road's middle and 3 m to
		# each side, from the deck to 3.5 m over it.
		var path: Array = (rp.path as Array).slice(int(rp.on))
		var hits := 0
		for i in range(1, path.size()):
			var a: Vector3 = path[i - 1]
			var b: Vector3 = path[i]
			var across := Vector3(b.z - a.z, 0.0, a.x - b.x).normalized()
			for k in maxi(1, int(a.distance_to(b) / 3.0)):
				var q := a.lerp(b, float(k) / float(maxi(1, int(a.distance_to(b) / 3.0))))
				for pier in s.piers:
					var inv := (pier[0] as Transform3D).affine_inverse()
					var half: Vector3 = (pier[1] as Vector3) * 0.5
					for off in [-3.0, 0.0, 3.0]:
						for up in [0.4, 2.0, 3.5]:
							var l: Vector3 = inv * (q + across * off + Vector3.UP * up)
							if absf(l.x) < half.x and absf(l.y) < half.y and absf(l.z) < half.z:
								hits += 1
		assert_eq(hits, 0, id + ": no pier in its own road")


func test_the_curl_is_still_a_road_once_round_a_peak() -> void:
	# The lit road round a peak (HillRamp.plan): no place on the red planet takes
	# it now, the Crown's road down and other planets' towns do.
	var rc: Dictionary = st.ramp
	var rp := HillRamp.plan(rc, 116.6, 98.8, 30.0, func(_a: float) -> float: return 0.0)
	assert_lt(-float(rp.start_angle), TAU - 0.3, "once round: it never runs over itself")
	assert_gt(float(rp.radius) - float(rp.width) * 0.5, 116.6 + 5.0, "its inner kerb clear of the foot")
	var segs: Array = rp.segments
	for i in range(1, segs.size()):
		assert_almost_eq(float(segs[i].y0), float(segs[i - 1].y1), 0.01, "no step between pieces")
	assert_almost_eq(float(segs[-1].y1), 98.8, 0.01, "it ends at the top")
	assert_true(segs[-1].mouth, "the bridge turns in where it ends")
	assert_false(segs[0].mouth)
	for sg in segs:
		assert_lt((float(sg.y1) - float(sg.y0)) / float(sg.len), 0.13, "a speeder's climb")


func test_a_centred_front_ramp_meets_its_road_square() -> void:
	# "front": true: the stack centred on the gate's line, the road onto its
	# landing in a T (no place takes it yet; the plan is the same builder).
	var fc: Dictionary = st.front
	var rp := HillRamp.front(fc, 100.0, 90.0, 30.0, func(_x: float, _z: float) -> float: return 0.0)
	assert_eq(int(rp.legs) % 2, 0)
	assert_almost_eq(float(rp.span[0]), -float(rp.span[1]), 0.01, "as far to one side of the gate's line as the other")
	assert_eq(float(rp.bridge.z), 0.0, "its bridge on the line")
	assert_eq(rp.road_dir, Vector3.RIGHT, "the road comes straight at the gate")
	assert_almost_eq((rp.foot as Vector3).z, 0.0, 0.01, "onto a landing on the line")
	assert_almost_eq(float(rp.segments[-1].y1), 90.0, 0.1, "and it ends at the top")
	assert_almost_eq(float(rp.grade), float(fc.grade), 0.001)


func test_every_place_has_its_pin() -> void:
	var pins := GlobeMap.settlement_pins(planet)
	# Issue #1111: two of the seven are outposts now, and an outpost's pin is the
	# one for it and its village (tests/test_city_plan.gut.gd).
	assert_eq(pins.size(), 5)
	for p in pins:
		assert_eq(str(p.kind), "village")
		var id := str(p.id).trim_prefix("settlement_")
		assert_lt(sp.ground_dist(p.map, sites[id].map), 1.0, id + ": its pin is on its peak")
