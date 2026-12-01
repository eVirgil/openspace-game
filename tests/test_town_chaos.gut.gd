extends GutTest
## Issue #945: the red port city grew, it was not planned. Its houses' lots are
## loosened off the grid (the town kit's `chaos`, set on port_red); the town still
## passes every layout rule (V1 to V9); a town at chaos 0 is the grid it always was.
##
## A lot is read back from its resident's stroll: TownGen walks each resident round
## its lot grown by half a lane, so the stroll's corners give the lot.

const TownLayout := preload("res://src/systems/world/town_layout.gd")


func after_each() -> void:
	PlanetGen.clear_cache()


func _kit() -> Dictionary:
	return TownGen.new().kit


## The lots the town's residents stroll round (Rect2, x/z).
func _lots(town: Dictionary) -> Array:
	var lane := float(_kit().get("lane", 4.0))
	var out: Array = []
	for r in town.get("routes", []):
		if not str(r.id).begins_with("stroll_resident_"):
			continue
		var p: Array = r.points
		var a := Vector2(float(p[0][0]), float(p[0][1]))
		var b := Vector2(float(p[2][0]), float(p[2][1]))
		out.append(Rect2(a, b - a).grow(-lane * 0.5))
	return out


## How many lots are off the grid: a size other than lot x lot, or a corner off
## the lattice (lot + lane apart) the grid lays every lot on, by more than 1 m.
func _off_grid(lots: Array) -> int:
	var lot := float(_kit().get("lot", 11.0))
	var pitch := lot + float(_kit().get("lane", 4.0))
	var x0 := INF
	var z0 := INF
	for r in lots:
		x0 = minf(x0, (r as Rect2).position.x)
		z0 = minf(z0, (r as Rect2).position.y)
	var n := 0
	for r in lots:
		var q := r as Rect2
		var fx := fposmod(q.position.x - x0, pitch)
		var fz := fposmod(q.position.y - z0, pitch)
		var off_x := minf(fx, pitch - fx)
		var off_z := minf(fz, pitch - fz)
		if absf(q.size.x - lot) > 1.0 or absf(q.size.y - lot) > 1.0 or off_x > 1.0 or off_z > 1.0:
			n += 1
	return n


func test_the_red_port_is_loosened_off_the_grid() -> void:
	var town: Dictionary = PlanetGen.build("port_red").town
	var lots := _lots(town)
	assert_gt(lots.size(), 9, "the port city has streets of houses (%d lots walked)" % lots.size())
	var off := _off_grid(lots)
	assert_gt(float(off), lots.size() / 3.0, "at least a third of its lots are off the grid (%d of %d)" % [off, lots.size()])


func test_the_loosened_red_port_is_still_a_valid_town() -> void:
	var t := TownLayout.new()
	t.load_from_dict(PlanetGen.build("port_red").town)
	assert_eq(t.validate(), [], "every layout rule holds: doors, bays, gates, market, cantina, routes")


func test_lanes_stay_a_lane_wide() -> void:
	# No two houses closer than a lane: the lots are never crowded together.
	var lane := float(_kit().get("lane", 4.0))
	var lots := _lots(PlanetGen.build("port_red").town)
	for i in lots.size():
		for j in range(i + 1, lots.size()):
			assert_false((lots[i] as Rect2).grow(lane * 0.5 - 0.01).intersects((lots[j] as Rect2).grow(lane * 0.5 - 0.01)),
				"lots %d and %d keep a lane between them" % [i, j])


func test_chaos_on_any_size_and_seed_is_a_valid_town() -> void:
	var kit := _kit().duplicate(true)
	kit["chaos"] = 1.0
	var bad := PackedStringArray()
	for s in [1, 10, 25, 50, 75, 100]:
		for seed in [1, 45, 77]:
			var t := TownLayout.new()
			t.load_from_dict(TownGen.generate("c%d_%d" % [s, seed], s, seed, {}, kit))
			var errs := t.validate()
			if not errs.is_empty():
				bad.append("size %d seed %d: %s" % [s, seed, errs[0]])
	assert_eq(bad.size(), 0, str(bad.slice(0, 5)))


func test_at_chaos_0_a_town_is_the_grid_it_always_was() -> void:
	assert_eq(float(_kit().get("chaos", -1.0)), 0.0, "the shared kit is the grid")
	var kit := _kit().duplicate(true)
	kit.erase("chaos")
	assert_eq(JSON.stringify(TownGen.generate("g", 50, 9, {}, kit)), JSON.stringify(TownGen.generate("g", 50, 9)),
		"no chaos key and chaos 0 lay the same town")
	var lots := _lots(TownGen.generate("g", 50, 9))
	assert_gt(lots.size(), 0)
	assert_eq(_off_grid(lots), 0, "every lot on the grid")
