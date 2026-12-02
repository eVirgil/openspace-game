extends GutTest
## A sealed station's glass domes are solid to ships as the glass is shaped: the
## wall's height at the rim, rising to the crown in the middle. They were flat
## cylinders at the crown's height, so round the rim an invisible wall stood tens
## of metres over the curving glass: flying out of the asteroid field's landing pit
## and turning over a dome, the ship hit nothing you could see and was lost.

const BODY_R := 2.0                    ## the interceptor's body_radius


func _station_ground(pid: String) -> Array:
	var planet := PlanetGen.build(pid)
	var aw := AsteroidWorld.new()
	aw._read_station(planet.town.get("station", {}))
	var g := WorldGround.new()
	g.setup({}, null, null, func(_x: float, _z: float) -> float: return -50.0, 4000.0)
	aw.add_to_ground(g)
	return [aw, g]


func _check_domes(pid: String) -> void:
	var pair := _station_ground(pid)
	var aw: AsteroidWorld = pair[0]
	var g: WorldGround = pair[1]
	assert_gt(aw.domes.size(), 0, "%s has domes" % pid)
	for dm in aw.domes:
		var c: Vector3 = dm.c
		var r := float(dm.r)
		for dir: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]:
			for inset: float in [3.0, 8.0, 15.0, r * 0.5]:
				var off := r - inset
				var glass := aw.dome_top(dm, off)
				# Over the highest glass under any part of her (the glass is steep near the rim).
				var under_her := aw.dome_top(dm, maxf(off - BODY_R, 0.0))
				var over := c + dir * off + Vector3.UP * (under_her + BODY_R)
				assert_eq(g.hit(over, BODY_R), "", "%s %s: clear just over the glass %.0f m in" % [pid, dm.id, inset])
				var under := c + dir * off + Vector3.UP * maxf(1.0, glass - 3.0)
				assert_ne(g.hit(under, BODY_R), "", "%s %s: under the glass %.0f m in is solid" % [pid, dm.id, inset])
				var h := g.height_above(c + dir * off + Vector3.UP * (glass + 5.0))
				assert_almost_eq(h, 5.0, 0.6, "%s %s: set down %.0f m in, she sits on the glass" % [pid, dm.id, inset])
	aw.free()


func test_the_field_ports_domes_are_shaped_like_their_glass() -> void:
	_check_domes("scatter_field")


func test_the_moons_domes_are_shaped_like_their_glass() -> void:
	_check_domes("grit_station")


## The way out of the field's pit: straight up out of it and away at 30 m over
## the pit's rim toward each dome, until over its glass. Nothing in the way that is
## not drawn: every hit is under the glass.
func test_flying_out_of_the_field_pit_hits_only_glass_you_can_see() -> void:
	var pair := _station_ground("scatter_field")
	var aw: AsteroidWorld = pair[0]
	var g: WorldGround = pair[1]
	for dm in aw.domes:
		var c: Vector3 = dm.c
		var d := Vector3(c.x - aw.pit_c.x, 0.0, c.z - aw.pit_c.z).normalized()
		var p := aw.pit_c
		var y := 30.0
		while Vector2(p.x - c.x, p.z - c.z).length() > float(dm.r) * 0.6:
			p += d * 1.0
			var at := Vector3(p.x, y, p.z)
			var id := g.hit(at, BODY_R)
			if id != "":
				var off := Vector2(at.x - c.x, at.z - c.z).length()
				assert_lt(y - BODY_R, aw.dome_top(dm, maxf(off - BODY_R, 0.0)) + 0.01,
					"toward %s, hit %s at %.0f m out where the glass is %.0f m high" % [dm.id, id, off, aw.dome_top(dm, off)])
				break
	aw.free()
