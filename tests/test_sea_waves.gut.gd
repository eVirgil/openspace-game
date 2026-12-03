extends GutTest
## Issue #936: the tide world's sea rolls in swells near you that a speeder can ramp
## off. One function (OceanSphere.waves) lifts the hover model's ground and, in
## sea.gdshader, the drawn sea; it reaches radius_m round the focus and is flat
## right round the port and the outposts.

const TIDE := "port_tide"

var sp: OceanSphere
var _was: PlanetSphere


func before_each() -> void:
	_was = PlanetSphere.current
	var pt := PlanetTerrain.for_planet(PlanetGen.build(TIDE))
	sp = pt.sphere as OceanSphere
	pt.free()
	PlanetSphere.current = sp
	sp.swell_t = 0.0


func after_each() -> void:
	PlanetSphere.current = _was


## A spot on open sea, well clear of every pad.
func _open_sea() -> Vector3:
	for d in [1500.0, 1800.0, 2100.0, 2400.0]:
		for a in 12:
			var m: Vector2 = Vector2(cos(a * TAU / 12.0), sin(a * TAU / 12.0)) * d
			var p := sp.surface_at(m.x, m.y)
			if sp.calm_at(p) >= 1.0 and sp.calm_at(sp.surface_at(m.x * 1.3, m.y * 1.3)) >= 1.0:
				return p
	return Vector3.INF


func _model(at: Vector3, heading: float) -> HoverModel:
	var g := WorldGround.new()
	g.setup({ "terrain": { "sphere_radius": sp.radius } })
	var m := HoverModel.new(HoverModel.load_config(), g)
	m.place(at, heading)
	return m


## The heading that points a speeder at `at` into the oncoming crests (against
## the way they roll), as straight as 5 degree steps allow.
func _into_the_waves(at: Vector3) -> float:
	var up := sp.up_at(at)
	var roll := Vector3(sp.wave_dir.x, 0.0, sp.wave_dir.y)
	var into := -(roll - up * up.dot(roll)).normalized()
	var m := _model(at, 0.0)
	var best := 0.0
	var bd := -2.0
	for a in 72:
		m.place(at, a * TAU / 72.0)
		if m.forward().dot(into) > bd:
			bd = m.forward().dot(into)
			best = a * TAU / 72.0
	return best


var tops: Array = []     ## each jump's top height over the sea (the last _ride's)

## Full throttle for `seconds`, the waves following it (as PlanetTerrain moves
## them) when `waves` is on. The launches it made.
func _ride(m: HoverModel, seconds: float, waves: bool) -> int:
	var launches := 0
	tops = []
	for i in int(seconds * 60.0):
		sp.swell_t = i / 60.0
		if waves:
			sp.set_wave_focus(m.position)
		else:
			sp.clear_wave_focus()
		m.set_command(1.0, 0.0, false)
		for e in m.step(1.0 / 60.0):
			if str(e.type) == "launch":
				launches += 1
			elif str(e.type) == "landed":
				tops.append(float(e.top))
	return launches


func test_the_waves_come_from_the_water_type() -> void:
	var w: Dictionary = PlanetGen.types().types.water_ball.surface.waves
	assert_eq(sp.wave_m, float(w.height_m), "height from types.json")
	assert_eq(sp.wave_radius, float(w.radius_m), "radius from types.json")
	assert_gt(sp.wave_m, 0.45 + 1.0, "crests well over a speeder's launch gap")


func test_full_speed_over_open_sea_leaves_the_water() -> void:
	var at := _open_sea()
	assert_true(is_finite(at.x), "found open sea clear of the pads")
	var m := _model(at, _into_the_waves(at))
	var n := _ride(m, 10.0, true)
	assert_gt(n, 0, "at full speed into the swells it leaves the water at least once in 10 s")
	assert_gte(n, 2, "and keeps on jumping, crest after crest (%d launches)" % n)
	assert_false(tops.is_empty(), "and lands again")
	for top in tops:
		assert_between(float(top), 0.45, 6.0, "jumps, not flights (top %.2f m)" % top)


func test_without_the_waves_the_same_run_stays_down() -> void:
	var at := _open_sea()
	var m := _model(at, _into_the_waves(at))
	assert_eq(_ride(m, 10.0, false), 0, "the old gentle swell alone never throws it (the waves do)")


func test_the_waves_follow_the_focus_only() -> void:
	var at := _open_sea()
	sp.set_wave_focus(at)
	var up := (at - sp.center).normalized()
	var peak := 0.0
	for i in 60:
		sp.swell_t = i * 0.1
		peak = maxf(peak, sp.waves(up))
	assert_gt(peak, 1.0, "under the focus a crest rolls past, metres high")
	var off := sp.wave_radius + 50.0
	var far_dir := (sp.surface_at(sp.world_to_map(at).x + off, sp.world_to_map(at).y) - sp.center).normalized()
	for i in 60:
		sp.swell_t = i * 0.1
		assert_eq(sp.waves(far_dir), 0.0, "past radius_m off the focus the sea is flat")


func test_by_the_port_the_same_run_stays_down() -> void:
	# Pulling away from the port just off its deck, the waves following: they are
	# stilled there, so it does not leave the water.
	var port: Dictionary = sp.flat_sites[0]
	var r: Rect2 = port.get("rect", Rect2())
	var at := sp.surface_at(r.end.x + 25.0, r.position.y)
	var m := _model(at, _into_the_waves(at))
	assert_eq(_ride(m, 1.0, true), 0, "by the port the swell is calm: no launches")


func test_by_the_port_and_the_pads_the_sea_is_calm() -> void:
	assert_false(sp.flat_sites.is_empty(), "the port and outposts are pads on the sea")
	for site in sp.flat_sites:
		var r: Rect2 = site.get("rect", Rect2())
		var c := r.get_center()
		# The focus just off the pad's edge: no waves there.
		var edge := c + Vector2(r.size.x * 0.5 + 20.0, 0.0)
		var f := sp.surface_at(edge.x, edge.y)
		sp.set_wave_focus(f)
		assert_eq(sp.calm_at(f), 0.0, "20 m off pad %s the waves are stilled" % str(site.get("id", c)))
		for i in 20:
			sp.swell_t = i * 0.3
			assert_eq(sp.waves((f - sp.center).normalized()), 0.0)


func test_no_crest_comes_up_through_the_town_deck() -> void:
	# Flying or riding over the town, the waves follow you; the deck sits only
	# `depth` over the still sea and the crests rise past that, so they must be
	# stilled under every part of it (they came up through the floor).
	var deck := sp.site_rect
	assert_true(deck.has_area(), "the town's deck is seated on the sea")
	for fx in [0.1, 0.5, 0.9]:
		for fz in [0.1, 0.5, 0.9]:
			var fm := deck.position + deck.size * Vector2(fx, fz)
			sp.set_wave_focus(sp.surface_at(fm.x, fm.y) + sp.up_at(sp.surface_at(fm.x, fm.y)) * 30.0)
			for px in 9:
				for pz in 9:
					var m := deck.position + deck.size * Vector2(px / 8.0, pz / 8.0)
					var dir := sp.map_dir(m.x, m.y)
					for i in 6:
						sp.swell_t = i * 1.3
						assert_eq(sp.waves(dir), 0.0, "no wave under the deck at %s" % str(m))
	# And just off its edge, where the deck's side shows over the water.
	var off := Vector2(deck.end.x + 5.0, deck.get_center().y)
	sp.set_wave_focus(sp.surface_at(off.x, off.y))
	for i in 10:
		sp.swell_t = i * 0.8
		assert_lt(sp.waves(sp.map_dir(off.x, off.y)), sp.depth, "a crest by the deck stays under its floor")
