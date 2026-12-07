extends GutTest
## Traffic on the Red Heights' skyway (the red world's `skyway_traffic` block):
## the lines it drives (SkywayRoutes: two rings and two shuttles that go up and
## down the merge ramps), and the driving (TrafficSim: following, giving way at
## the ramps, passing). The traffic in the world (speeders carried on the deck)
## is the red world trace's (tests/test_red_world_trace.gut.gd).

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const Routes := preload("res://src/systems/world/skyway_routes.gd")
const Sim := preload("res://src/systems/world/traffic_sim.gd")
const Traffic := preload("res://src/systems/world/skyway_traffic.gd")
const RampCheckpoint := preload("res://src/systems/world/ramp_checkpoint.gd")
const SkywayRace := preload("res://src/systems/world/skyway_race.gd")

var planet: Dictionary
var sp: PlanetSphere
var sky: Dictionary
var cfg: Dictionary
var tracks: Array = []
var deck: Dictionary


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	planet = PlanetGen.build("port_red", cc)
	sp = PlanetTerrain.for_planet(planet).sphere
	var data: Dictionary = Landforms.heights_of(planet.cfg)
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	var c: Dictionary = data.centres[0]
	var way: Dictionary = Heights.way_of(c, sp, spots[str(c.rock)])
	sky = Heights.skyway_of(data, sp, spots.values(), RoadNetwork.plan(planet, sp), [way])
	cfg = Heights.traffic_of(planet)
	tracks = Routes.plan(sky, sp, cfg)
	deck = Routes.line(Routes.smooth(sky.path, true), true)


func _by_id(id: String) -> Dictionary:
	for t in tracks:
		if str(t.id) == id:
			return t
	return {}


func test_the_red_world_has_traffic_and_stock_speeders_to_drive() -> void:
	assert_false(cfg.is_empty(), "the red world has a skyway_traffic block")
	assert_eq(tracks.size(), (cfg.circuits as Array).size(), "every circuit is a track")
	var cars := 0
	for c in cfg.circuits:
		cars += int(c.count)
	assert_gt(cars, 20, "enough cars to see some wherever you stand")
	var looks := 0
	for m in cfg.models:
		var mc := HoverModel.load_config(str(m.id))
		assert_false(mc.is_empty(), "%s is a speeder" % m.id)
		for p in m.paints:
			assert_true(((mc.get("look", {}) as Dictionary).get("paints", {}) as Dictionary).has(str(p)), "%s comes in %s" % [m.id, p])
			looks += 1
	assert_gt(looks, 6, "different speeders in different paints")
	assert_true(Heights.traffic_of({}).is_empty(), "no block, no traffic")
	assert_true(Routes.plan({}, sp, cfg).is_empty(), "no skyway, no tracks")


func test_a_ring_goes_once_round_the_deck_each_way_on_its_own_half() -> void:
	var half := float(sky.width) * 0.5
	for id in ["ring_with", "ring_against"]:
		var t := _by_id(id)
		assert_false(t.is_empty(), id)
		assert_almost_eq(float(t.len), float(deck.len), 80.0, "%s is one lap of the deck" % id)
		var way := 1.0 if id == "ring_with" else -1.0
		var worst_step := 0.0
		var off_side := 0
		var not_deck := 0
		var uphill := 0.0
		for i in int(t.n):
			var j := (i + 1) % int(t.n)
			worst_step = maxf(worst_step, absf((t.pts[i] as Vector3).distance_to(t.pts[j]) - float(t.step)))
			not_deck += 0 if int(t.kind[i]) == Routes.DECK else 1
			# Keeping right: the way the deck's points run is on the right half.
			if absf(float(t.dl[i]) + way * float(cfg.lane_m)) > 0.01 or float(t.dd[i]) != way:
				off_side += 1
			uphill = maxf(uphill, absf((t.tans[i] as Vector3).dot(sp.up_at(t.pts[i]))))
		assert_lt(worst_step, 0.2, "%s: a point every %.1f m" % [id, t.step])
		assert_eq(not_deck, 0, "%s never leaves the deck" % id)
		assert_eq(off_side, 0, "%s keeps to its lane" % id)
		assert_lt(float(cfg.lane_m) + float(cfg.car_wide_m) * 0.5, half - 0.4, "a car in the cruise lane is inside the kerb")
		assert_lt(uphill, 0.02, "%s is level" % id)
		assert_true((t.zones as Array).is_empty(), "%s gives way to nobody" % id)
	# The passing lane: plain deck only, and never beside a ramp.
	var t0 := _by_id("ring_with")
	var open := 0
	for i in int(t0.n):
		if int(t0.pass[i]) == 1:
			open += 1
			for r in sky.ramps:
				assert_gt((t0.pts[i] as Vector3).distance_to((r.path as PackedVector3Array)[2]), 100.0, "no passing beside the %s ramp" % r.id)
	assert_gt(float(open) * float(t0.step), 1200.0, "over a kilometre of deck to pass on")


func test_a_shuttle_goes_up_and_down_both_its_ramps_and_turns_at_their_feet() -> void:
	var half := float(sky.width) * 0.5
	for c in cfg.circuits:
		if str(c.kind) != "shuttle":
			continue
		var t := _by_id(str(c.id))
		assert_false(t.is_empty(), str(c.id))
		var n := int(t.n)
		var kinds := [0, 0, 0, 0]
		var worst_step := 0.0
		var tightest := INF
		var outside := 0
		for i in n:
			kinds[int(t.kind[i])] += 1
			worst_step = maxf(worst_step, absf((t.pts[i] as Vector3).distance_to(t.pts[(i + 1) % n]) - float(t.step)))
			tightest = minf(tightest, 1.0 / maxf(absf(float(t.turn[i])), 0.0001))
			# On the deck's own stretch it is between the kerbs, or over a ramp's lane.
			if not is_nan(float(t.du[i])) and absf(float(t.dl[i])) > half - float(cfg.car_wide_m) * 0.5 and absf(float(t.dl[i])) < half + 1.3:
				var beside := false
				for r in sky.ramps:
					for p: Vector3 in (r.path as PackedVector3Array).slice(0, 8):
						beside = beside or p.distance_to(t.pts[i]) < 14.0
				outside += 0 if beside else 1
			assert_gt(float(t.lim[i]), 2.0, "it never has to stop for the road alone")
		assert_lt(worst_step, 0.45, "%s: an even line" % c.id)
		assert_gt(kinds[Routes.RAMP] * float(t.step), 2000.0, "%s is on a ramp for over two kilometres a lap: up and down both" % c.id)
		assert_gt(kinds[Routes.DECK] * float(t.step), 1500.0, "and on the deck between them")
		assert_gt(kinds[Routes.TURN], 8, "and turns round at their feet")
		assert_gt(tightest, 3.0, "%s turns no tighter than a speeder can" % c.id)
		assert_eq(outside, 0, "%s crosses the deck's edge only at a ramp's lane" % c.id)
		# Each ramp is reached at its top and at its foot.
		for rid in c.ramps:
			var r: Dictionary = {}
			for e in sky.ramps:
				if str(e.id) == str(rid):
					r = e
			var path: PackedVector3Array = r.path
			var top := INF
			var foot := INF
			for i in range(0, n, 2):
				top = minf(top, (t.pts[i] as Vector3).distance_to(path[6]))
				foot = minf(foot, (t.pts[i] as Vector3).distance_to(path[path.size() - 4]))
			assert_lt(top, 4.0, "%s is on the %s ramp at its top" % [c.id, rid])
			assert_lt(foot, 7.0, "and at its foot")
		# It gives way coming on at both ramps, and going off where it has to cross.
		var groups := {}
		for z in t.zones:
			groups[str(z.group)] = int(groups.get(str(z.group), 0)) + 1
			assert_gt(float(z.leave), float(z.enter), "a zone has a way in and a way out")
			assert_false((z.bands as Array).is_empty())
		for rid in c.ramps:
			assert_true(groups.has(str(rid)), "%s gives way at the %s ramp" % [c.id, rid])


func test_what_goes_up_a_ramp_keeps_to_the_deck_s_side() -> void:
	# So nothing coming off the deck crosses what is coming on, inside the ramp's own lane.
	var t := _by_id("west_east")
	var n := int(t.n)
	for r in sky.ramps:
		if not ["west", "east"].has(str(r.id)):
			continue
		var path: PackedVector3Array = r.path
		# Just past its lane beside the deck: both ways are on the ramp there.
		var ro: Dictionary = Routes.ramp_of(deck, sp, sky, r)
		var mid: Vector3 = Routes.at(ro.ln, float(ro.lane) + 8.0)[0]
		var near_deck: Vector3 = Routes.at(deck, Routes.nearest(deck, mid))[0]
		var up_d := INF
		var down_d := INF
		for i in n:
			var p: Vector3 = t.pts[i]
			if p.distance_to(mid) > 6.0:
				continue
			# Going down it runs the way the ramp's points do.
			var down := (t.tans[i] as Vector3).dot(Routes.at(ro.ln, float(ro.lane) + 8.0)[1]) > 0.0
			var d := p.distance_to(near_deck)
			if down:
				down_d = minf(down_d, d)
			else:
				up_d = minf(up_d, d)
		assert_lt(up_d, down_d - 2.0, "on the %s ramp the way up is the nearer the deck" % r.id)


## Two cars in one place: within a car's length nose to tail and less than a
## car's width apart (side by side in two lanes their middles are 3.4 m apart; a
## speeder is about 2 m wide).
func _touching(a, b) -> bool:
	var d: Vector3 = b.pos - a.pos
	if d.length_squared() > 49.0:
		return false
	var along := absf(d.dot(a.fwd))
	var side := (d - (a.fwd as Vector3) * d.dot(a.fwd)).length()
	return along < 6.0 and side < 2.3


func _run(sim, minutes: float, others: Array = []) -> Dictionary:
	var dt := 1.0 / 60.0
	var closest := INF
	var touches := 0
	var longest := 0.0
	var near_other := INF
	for k in int(minutes * 60.0 / dt):
		sim.step(dt, Vector3.INF, others)
		if k % 6 != 0 or float(k) * dt < 30.0:
			continue                           # (they start wherever they were dealt out)
		var cars: Array = sim.cars
		for a in cars.size():
			longest = maxf(longest, cars[a].held_s)
			for e in others:
				near_other = minf(near_other, (cars[a].pos as Vector3).distance_to(e[0]))
			for b in range(a + 1, cars.size()):
				closest = minf(closest, (cars[a].pos as Vector3).distance_to(cars[b].pos))
				touches += 1 if _touching(cars[a], cars[b]) else 0
	return { "closest": closest, "longest": longest, "near_other": near_other, "touches": touches }


func test_they_drive_for_a_quarter_of_an_hour_and_never_touch() -> void:
	var sim = Sim.new(tracks, cfg)
	sim.awake_all = true
	var r := _run(sim, 15.0)
	assert_eq(int(r.touches), 0, "no two cars are ever in one place")
	# (Side by side in two lanes is 3.4 m; one coming on beside a slow one squeezes a little closer.)
	assert_gt(float(r.closest), 2.5, "the closest any two get (%.2f m)" % r.closest)
	assert_eq(sim.forced, 0, "nobody stands so long it is waved through")
	assert_lt(float(r.longest), 55.0, "the longest wait for a gap (%.0f s)" % r.longest)
	assert_gt(sim.passes, 40, "they pass each other (%d times)" % sim.passes)
	var laps := {}
	var passers := 0
	for c in sim.cars:
		laps[c.track] = int(laps.get(c.track, 0)) + c.laps
		passers += 1 if c.passes > 0 else 0
	for ti in tracks.size():
		assert_gt(int(laps.get(ti, 0)), int(tracks[ti].count), "%s: every car is round at least once on average (%d laps)" % [tracks[ti].id, laps.get(ti, 0)])
	assert_gt(passers, 8, "and not just one of them")
	# The same seed is the same traffic.
	var again = Sim.new(tracks, cfg)
	var twice = Sim.new(tracks, cfg)
	for k in 600:
		again.step(1.0 / 60.0, Vector3.INF, [])
		twice.step(1.0 / 60.0, Vector3.INF, [])
	assert_eq(again.cars[7].pos, twice.cars[7].pos)
	assert_eq(str(again.cars[7].model) + again.cars[7].paint, str(twice.cars[7].model) + twice.cars[7].paint)


func test_far_from_you_they_only_move_and_wake_clear_of_each_other() -> void:
	var sim = Sim.new(tracks, cfg)
	var t: Dictionary = _by_id("ring_with")
	var eye: Vector3 = (t.pts[600] as Vector3) + (t.ups[600] as Vector3) * 3.0
	for k in 3600:
		sim.step(1.0 / 60.0, Vector3.INF, [])
	assert_eq(sim.cars.filter(func(c): return c.awake).size(), 0, "nobody to see them: none thinks")
	assert_gt(sim.cars.filter(func(c): return c.s > 300.0 or c.laps > 0).size(), 20, "but they have all gone on")
	var touches := 0
	var seen := float(cfg.in_m)
	for k in 3600:
		sim.step(1.0 / 60.0, eye, [])
		if k % 6 == 0 and k > 600:
			# (Those near enough to have a speeder: what you can see.)
			var awake: Array = sim.cars.filter(func(c): return c.awake and (c.pos as Vector3).distance_to(eye) < seen)
			for a in awake.size():
				for b in range(a + 1, awake.size()):
					touches += 1 if _touching(awake[a], awake[b]) else 0
	var awake_n: int = sim.cars.filter(func(c): return c.awake).size()
	assert_gt(awake_n, 3, "near you they think (%d)" % awake_n)
	assert_lt(awake_n, sim.cars.size(), "and only near you")
	for c in sim.cars:
		if c.awake:
			assert_lt((c.pos as Vector3).distance_to(eye), float(cfg.awake_m) * 1.2 + 30.0)
	assert_eq(touches, 0, "those that woke were set down clear of the others")
	# One shot to bits is off the road, and comes back.
	sim.wreck(3, 5.0)
	sim.step(1.0 / 60.0, Vector3.INF, [])
	assert_gt(sim.cars[3].out_s, 0.0)
	for k in 400:
		sim.step(1.0 / 60.0, Vector3.INF, [])
	assert_lte(sim.cars[3].out_s, 0.0, "it is back")


func test_they_stop_for_you_and_go_round_a_speeder_left_in_the_lane() -> void:
	var t: Dictionary = _by_id("ring_with")
	# Somewhere they may pass.
	var at := 0
	for i in int(t.n):
		var ok := true
		for k in range(-120, 160, 20):
			ok = ok and int(t.pass[posmod(i + k, int(t.n))]) == 1
		if ok:
			at = i
			break
	var sim = Sim.new(tracks, cfg)
	sim.awake_all = true
	var thing: Vector3 = t.pts[at]
	var r := _run(sim, 6.0, [[thing, Vector3.ZERO]])
	assert_gt(float(r.near_other), 2.3, "nothing drives through it (nearest %.2f m)" % r.near_other)
	var laps := 0
	for c in sim.cars:
		if c.track == tracks.find(t):
			laps += c.laps
	assert_gt(laps, 10, "and the lane keeps moving: they pull out round it (%d laps in six minutes)" % laps)
	assert_eq(sim.forced, 0)
	# On the kerb you are out of the way.
	var kerb: Vector3 = (t.pts[at] as Vector3) + (t.rights[at] as Vector3) * (float(sky.width) * 0.5 - 0.2 - float(cfg.lane_m))
	var calm = Sim.new(tracks, cfg)
	calm.awake_all = true
	var before := 0
	_run(calm, 2.0, [[kerb + (t.ups[at] as Vector3) * 0.4, Vector3.ZERO, Sim.PERSON]])
	for c in calm.cars:
		before += c.passes if c.track == tracks.find(t) else 0
	var open = Sim.new(tracks, cfg)
	open.awake_all = true
	_run(open, 2.0, [])
	var plain := 0
	for c in open.cars:
		plain += c.passes if c.track == tracks.find(t) else 0
	assert_eq(before, plain, "standing on the kerb changes nothing")


## Issue #1100: a stretch of ring_with where they may pass, `before` m behind
## and `after` m ahead of it all passing lane.
func _open_deck(t: Dictionary, before := 120, after := 160) -> int:
	for i in int(t.n):
		var ok := true
		for k in range(-before, after, 10):
			ok = ok and int(t.pass[posmod(i + k, int(t.n))]) == 1
		if ok:
			return i
	return -1


## Someone in its passing lane beside it or coming up it (so it has to wait).
func _lane_taken(sim, c) -> bool:
	for o in sim.cars:
		if o == c or o.track != c.track or o.lat > -1.5:
			continue
		var back := fposmod(c.s - o.s, float(tracks[c.track].len))
		if back < 40.0 or fposmod(o.s - c.s, float(tracks[c.track].len)) < 18.0:
			return true
	return false


func _slowest_by(t: Dictionary, at: int, others: Array) -> Dictionary:
	var ti := tracks.find(t)
	var thing: Vector3 = t.pts[at]
	var sim = Sim.new(tracks, cfg)
	sim.awake_all = true
	var dt := 1.0 / 60.0
	var slowest := INF
	var passed := 0
	var near := INF
	for k in int(4.0 * 60.0 / dt):
		sim.step(dt, Vector3.INF, others)
		if float(k) * dt < 30.0:
			continue
		for c in sim.cars:
			if c.track != ti:
				continue
			near = minf(near, (c.pos as Vector3).distance_to(thing))
			# Coming up to it and going by: from 80 m before it to it.
			var ahead := fposmod(float(at) * float(t.step) - c.s, float(t.len))
			if ahead < 80.0 and ahead > 0.0 and not _lane_taken(sim, c):
				slowest = minf(slowest, c.v / c.cruise)
			if ahead < 1.0 and ahead > 0.0:
				passed += 1
	return { "slowest": slowest, "passed": passed, "near": near, "forced": sim.forced }


func test_a_speeder_parked_in_the_lane_is_gone_round_at_speed() -> void:
	var t: Dictionary = _by_id("ring_with")
	var at := _open_deck(t, 200, 200)
	assert_gt(at, -1)
	var thing: Vector3 = t.pts[at]
	var plain := _slowest_by(t, at, [])
	var r := _slowest_by(t, at, [[thing, Vector3.ZERO, 0]])
	assert_gt(float(r.near), 2.4, "nothing comes within a car's width of it (nearest %.2f m)" % r.near)
	# (Behind a slow hauler a racer is held up anyway: what counts is what the speeder adds.)
	assert_gt(float(r.slowest), minf(0.5, float(plain.slowest)) - 0.05,
		"going round it, nobody whose passing lane is clear drops under half their pace (slowest %.0f%%, %.0f%% with nothing there)" % [float(r.slowest) * 100.0, float(plain.slowest) * 100.0])
	assert_gt(int(r.passed), 20, "and they go by (%d)" % r.passed)
	assert_eq(int(r.forced), 0)


func _person_run(sim, at: Vector3, seconds: float, ti: int) -> Dictionary:
	var dt := 1.0 / 60.0
	var first = null
	var stood_at := INF
	var still_at_2s := false
	var past_s := INF
	var near := INF
	var stop_t := -1.0
	for k in int(seconds / dt):
		var tt := float(k) * dt
		sim.step(dt, Vector3.INF, [[at, Vector3.ZERO, Sim.PERSON]])
		if tt > 3.0:                       # (one dealt out on top of you has no time to stop)
			for c in sim.cars:
				near = minf(near, (c.pos as Vector3).distance_to(at))
		if first == null:
			for c in sim.cars:
				if c.track == ti and c.v < 0.3 and c.you_s > 0.0:
					first = c
					stop_t = tt
					stood_at = (c.pos as Vector3).distance_to(at)
		elif tt - stop_t > 2.0 and tt - stop_t < 2.1:
			still_at_2s = (first.pos as Vector3).distance_to(at) > float(cfg.stop_for_you_m) - 1.0 and first.v < 1.0
		elif past_s == INF and stop_t >= 0.0:
			var rel: Vector3 = at - first.pos
			if rel.dot(first.fwd) < -2.0:
				past_s = tt - stop_t
	return { "first": first, "stood_at": stood_at, "still": still_at_2s, "past_s": past_s, "near": near }


func test_a_car_stops_dead_for_you_on_foot_waits_then_edges_round() -> void:
	var t: Dictionary = _by_id("ring_with")
	var ti := tracks.find(t)
	var at := _open_deck(t)
	var you: Vector3 = (t.pts[at] as Vector3) + (t.ups[at] as Vector3) * 0.3
	var sim = Sim.new(tracks, cfg)
	sim.awake_all = true
	var r := _person_run(sim, you, 70.0, ti)
	assert_not_null(r.first, "a car stops for you")
	assert_gt(float(r.stood_at), float(cfg.stop_for_you_m) - 1.0, "short of you (%.1f m)" % r.stood_at)
	assert_true(r.still, "and is still there after two seconds")
	assert_lt(float(r.past_s), 10.0 + float(cfg.walk_wait_s), "then edges round and is past you (%.1f s)" % r.past_s)
	assert_gt(float(r.near), 2.0, "never coming closer than 2 m (%.2f m)" % r.near)
	assert_gt(sim.rounds, 1, "and the next ones do the same, one at a time (%d)" % sim.rounds)
	assert_eq(sim.forced, 0, "nobody is waved through you")


func test_step_out_of_the_way_and_it_goes_at_once() -> void:
	var t: Dictionary = _by_id("ring_with")
	var ti := tracks.find(t)
	var at := _open_deck(t)
	var you: Vector3 = (t.pts[at] as Vector3) + (t.ups[at] as Vector3) * 0.3
	var sim = Sim.new(tracks, cfg)
	sim.awake_all = true
	var dt := 1.0 / 60.0
	var first = null
	for k in int(40.0 / dt):
		sim.step(dt, Vector3.INF, [[you, Vector3.ZERO, Sim.PERSON]])
		for c in sim.cars:
			if c.track == ti and c.v < 0.3 and c.you_s > 0.0:
				first = c
		if first != null:
			break
	assert_not_null(first)
	# Off to the kerb, well clear of its lane.
	var kerb: Vector3 = you + (t.rights[at] as Vector3) * 2.6
	for k in int(1.5 / dt):
		sim.step(dt, Vector3.INF, [[kerb, Vector3.ZERO, Sim.PERSON]])
	assert_gt(first.v, 2.0, "it is moving again before its wait is up (%.1f m/s)" % first.v)


func test_on_a_ramp_nobody_ever_drives_through_you() -> void:
	var t: Dictionary = _by_id("west_east")
	var ti := tracks.find(t)
	# The middle of its longest run of ramp.
	var best_i := 0
	var best_len := 0
	var run := 0
	for i in int(t.n) * 2:
		var j := i % int(t.n)
		run = run + 1 if int(t.kind[j]) == Routes.RAMP else 0
		if run > best_len:
			best_len = run
			best_i = j - run / 2
	var at := posmod(best_i, int(t.n))
	for lat in [0.0, 1.4]:
		var you: Vector3 = (t.pts[at] as Vector3) + (t.rights[at] as Vector3) * lat + (t.ups[at] as Vector3) * 0.3
		var sim = Sim.new(tracks, cfg)
		sim.awake_all = true
		var near := INF
		var stopped := false
		for k in int(90.0 * 60.0):
			sim.step(1.0 / 60.0, Vector3.INF, [[you, Vector3.ZERO, Sim.PERSON]])
			if k % 6 == 0 and k > 3 * 60:
				for c in sim.cars:
					near = minf(near, (c.pos as Vector3).distance_to(you))
					stopped = stopped or c.you_s > 0.0
		assert_true(stopped, "%.1f m off its line: they stop for you" % lat)
		assert_gt(near, 2.0, "%.1f m off its line: in a minute nobody comes closer than 2 m (%.2f m)" % [lat, near])


## Issue #1106: what the wrecked car's crates fall into (GearController.drop_item).
class FakeGear:
	extends Node
	var pickups: Array = []
	func drop_item(entry: Dictionary, at: Vector3) -> Node3D:
		var n := Node3D.new()
		n.set_meta("entry", entry)
		add_child(n)
		n.position = at
		pickups.append(n)
		return n


class FakeDemo:
	extends Node
	var gear


func test_a_robbed_hauler_drops_its_load_on_the_deck_and_comes_back_empty() -> void:
	var demo := FakeDemo.new()
	demo.gear = FakeGear.new()
	demo.add_child(demo.gear)
	add_child_autofree(demo)
	var traffic = Traffic.new()
	traffic.demo = demo
	traffic.cfg = cfg
	traffic.tracks = tracks
	traffic.sim = Sim.new(tracks, cfg)
	add_child_autofree(traffic)
	var ring := tracks.find(_by_id("ring_with"))
	var hauler = null
	var speeder = null
	var loaded := 0
	for c in traffic.sim.cars:
		if c.model == "hauler":
			assert_gte(int(c.cargo), 0, "every hauler carries something")
			assert_between(int(c.crates), 2, 4)
			loaded += 1
			if hauler == null and c.track == ring:
				hauler = c
		else:
			assert_eq(int(c.cargo), -1, "%s carries nothing" % c.model)
			if speeder == null:
				speeder = c
	assert_gt(loaded, 5, "about three cars in ten are haulers (%d)" % loaded)
	assert_not_null(hauler)
	# A speeder shot to bits drops nothing and nobody minds.
	var locals := int(WorldState.standing.get("locals", 0))
	traffic._on_wreck(Vector3.ZERO, speeder.id)
	assert_eq(traffic.crates.size(), 0, "a speeder carries nothing")
	assert_eq(int(WorldState.standing.get("locals", 0)), locals)
	# A hauler drops two to four crates round where it was, on the deck.
	var at: Vector3 = hauler.pos
	var n := int(hauler.crates)
	traffic._on_wreck(at, hauler.id)
	assert_eq(traffic.crates.size(), n, "its %d crates" % n)
	assert_between(demo.gear.pickups.size(), 2, 4)
	var half := float(sky.width) * 0.5
	for p in demo.gear.pickups:
		var e: Dictionary = p.get_meta("entry")
		assert_true(e.has("credits") or e.has("item"), "a crate holds goods or credits")
		assert_true(bool(e.get("loose", false)), "and is not saved")
		assert_lt((p.position as Vector3).distance_to(at), 6.0, "within 6 m of the wreck")
		var mid: Vector3 = Routes.at(deck, Routes.nearest(deck, p.position))[0]
		var flat: Vector3 = (p.position as Vector3) - mid
		flat -= sp.up_at(mid) * flat.dot(sp.up_at(mid))
		assert_lt(flat.length(), half - 0.3, "on the deck, not off its edge")
	assert_eq(int(WorldState.standing.get("locals", 0)), locals + int(cfg.cargo_standing.locals), "standing moves down once")
	WorldState.standing["locals"] = locals
	# The crates are in the road: traffic near them sees them, as it sees you.
	var others: Array = traffic._others(at)
	assert_eq(others.size(), n, "each crate is something to go round")
	# The car that takes its place in traffic carries nothing until cargo_respawn_s.
	var sim = traffic.sim
	var t := 0.0
	while t < float(cfg.respawn_s) + 5.0:
		sim.step(0.5, Vector3.INF, [])
		t += 0.5
	assert_lte(float(hauler.out_s), 0.0, "it is back on the road")
	assert_eq(int(hauler.cargo), -1, "and empty")
	assert_true(sim.rob(hauler.id).is_empty(), "nothing to rob")
	while t < float(cfg.respawn_s) + 5.0 + float(cfg.cargo_respawn_s):
		sim.step(0.5, Vector3.INF, [])
		t += 0.5
	assert_gte(int(hauler.cargo), 0, "after cargo_respawn_s it is loaded again")
	# They lie there for cargo_keep_s, then are gone.
	traffic._keep_crates(float(cfg.cargo_keep_s) + 1.0)
	assert_eq(traffic.crates.size(), 0, "gone after cargo_keep_s")
## Issue #1107: a Remnant checkpoint at a ramp's foot, some visits.
func test_a_checkpoint_stands_at_one_ramp_foot_holds_traffic_and_searches_you() -> void:
	var kc: Dictionary = Heights.checkpoint_of(planet)
	assert_false(kc.is_empty(), "the red world has a skyway_checkpoint block")
	# The roll: off is none, forced is there, and about one visit in three otherwise.
	RampCheckpoint.force = "off"
	assert_eq(RampCheckpoint.roll(kc, 0.0, 0.0), "", "forced off: none")
	RampCheckpoint.force = ""
	assert_eq(RampCheckpoint.roll(kc, 0.9, 0.0), "", "a roll over chance: none")
	assert_true((kc.ramps as Array).has(RampCheckpoint.roll(kc, 0.1, 0.5)), "under it: at one of the ramps")
	RampCheckpoint.force = "east"
	var traffic = Traffic.new()
	traffic.cfg = cfg
	traffic.tracks = tracks
	traffic.sim = Sim.new(tracks, cfg)
	var cp = RampCheckpoint.new()
	cp.setup(null, null, sky, kc, traffic)
	RampCheckpoint.force = ""
	assert_eq(cp.ramp_id, "east", "forced: it stands at the east ramp")
	var feet := {}
	for r in sky.ramps:
		feet[str(r.id)] = (r.path as PackedVector3Array)[int(r.foot)]
	assert_lt(cp.xf.origin.distance_to(feet.east), 12.0, "at its foot")
	for id in feet:
		if id != "east":
			assert_gt(cp.xf.origin.distance_to(feet[id]), 150.0, "and nowhere near the %s ramp" % id)
	assert_gt(cp.tracks_stopped, 0, "the traffic coming down the east ramp stops at it")
	for ti in traffic.sim.stop_s:
		var tr: Dictionary = tracks[ti]
		var at: Vector3 = (tr.pts as PackedVector3Array)[int(float(traffic.sim.stop_s[ti]) / float(tr.step))]
		assert_lt(at.distance_to(cp.xf.origin), float(kc.stop_r_m), "%s stops at the barrier" % tr.id)
	# Traffic: each car reaching it stops and goes on within its hold time.
	var sim = traffic.sim
	sim.awake_all = true
	var held := {}            # car id -> seconds stood at the barrier this time
	var longest := 0.0
	var dt := 1.0 / 30.0
	for k in int(240.0 / dt):
		sim.step(dt, Vector3.INF, [])
		for c in sim.cars:
			if not sim.stop_s.has(c.track):
				continue
			var d: float = (c.pos as Vector3).distance_to(cp.lane)
			if d < 4.0 and c.v < 0.5:
				held[c.id] = float(held.get(c.id, 0.0)) + dt
				longest = maxf(longest, held[c.id])
			elif d > 12.0:
				held.erase(c.id)
	assert_gt(sim.holds, 3, "cars were held at the barrier and waved on (%d)" % sim.holds)
	assert_lt(longest, float(kc.hold_s[1]) + 1.5, "none stands at it longer than its hold (%.1f s)" % longest)
	assert_eq(sim.forced, 0, "and nobody queues so long they are let through")
	# You: halted coming down, stopping gets the talk, a search takes contraband.
	var down: Vector3 = -cp.xf.basis.z
	cp.step_player(0.1, cp.lane - down * 30.0, down * 12.0)
	assert_eq(cp.state, RampCheckpoint.State.HALTED, "halted on the way down")
	cp.step_player(0.1, cp.lane - down * 6.0, Vector3.ZERO)
	assert_eq(cp.state, RampCheckpoint.State.TALK, "stopping at the barrier gets the talk")
	WorldState.inventory.add("holocrystals", 1)
	var before := int(WorldState.standing.get("imperial_remnant", 0))
	assert_true(cp.decide("search"))
	assert_false(WorldState.inventory.has("holocrystals"), "search with contraband takes it")
	assert_eq(int(WorldState.standing.get("imperial_remnant", 0)), before + int(kc.standing.search_found))
	WorldState.standing["imperial_remnant"] = before
	cp.step_player(0.1, cp.lane + down * 3.0, down * 8.0)
	assert_eq(cp.runs, 0, "waved on, you drive through")
	# A stranger again, riding straight through: one chase.
	cp.step_player(0.1, cp.lane + down * 400.0, Vector3.ZERO)
	assert_eq(cp.state, RampCheckpoint.State.IDLE)
	cp.step_player(0.1, cp.lane - down * 60.0, down * 25.0)
	cp.step_player(0.1, cp.lane - down * 5.0, down * 25.0)
	cp.step_player(0.1, cp.lane + down * 2.0, down * 25.0)
	assert_eq(cp.runs, 1, "riding through without stopping starts one chase")
	cp.step_player(0.1, cp.lane + down * 8.0, down * 25.0)
	assert_eq(cp.runs, 1, "only one")
	cp.free()
	traffic.free()
	# Forced off: none.
	RampCheckpoint.force = "off"
	var none = RampCheckpoint.new()
	none.setup(null, null, sky, kc, null)
	RampCheckpoint.force = ""
	assert_eq(none.ramp_id, "")
	none.free()


## Issue #1108: you on the ring, `lat` m right of its line, going `v` m/s; one
## step of the traffic and the race.
func _ride(race, sim, t: Dictionary, s: float, lat: float, v: float, dt: float, lift := 0.0) -> void:
	var n := int(t.n)
	var f := fposmod(s, float(t.len)) / float(t.step)
	var i := int(f) % n
	var at: Vector3 = (t.pts[i] as Vector3).lerp(t.pts[(i + 1) % n], f - floorf(f)) + (t.rights[i] as Vector3) * lat + (t.ups[i] as Vector3) * (1.0 + lift)
	var vel: Vector3 = (t.tans[i] as Vector3) * v
	sim.step(dt, at, [[at, vel]])
	race.step(dt, at, vel, true)


func test_a_racer_pulls_alongside_races_one_lap_of_the_ring_and_pays_out() -> void:
	var traffic = Traffic.new()
	traffic.cfg = cfg
	traffic.tracks = tracks
	traffic.sim = Sim.new(tracks, cfg)
	var race = SkywayRace.new()
	race.setup(null, traffic)
	assert_eq(race.rings.size(), 2, "raced on the two rings")
	var t := _by_id("ring_with")
	var sim = traffic.sim
	var lane := 0.0          # the cruise lane: it comes up the passing lane beside you
	var dt := 1.0 / 30.0
	SkywayRace.force = true
	# Riding the deck where the passing lane is open a good way: a racer comes
	# alongside within 15 s and calls you.
	var s := 0.0
	var n := int(t.n)
	for i in n:
		var open := true
		for m in range(-80, 420, 10):
			open = open and int(t.pass[posmod(i + int(m / float(t.step)), n)]) == 1
		if open:
			s = float(i) * float(t.step)
			break
	var waited := 0.0
	while waited < 15.0 and race.state != SkywayRace.State.OFFER:
		s += 20.0 * dt
		waited += dt
		_ride(race, sim, t, s, lane, 20.0, dt)
	assert_eq(race.state, SkywayRace.State.OFFER, "a racer alongside, calling you (%.1f s)" % waited)
	assert_eq(sim.cars[race.rival].model, "racer")
	assert_ne(race.said, "", "on the comms")
	# Accepting takes the buy-in and starts the count, then the lap.
	var buy := int(race.crew.rules.buy_in)
	WorldState.credits = 1000
	assert_true(race.accept())
	assert_eq(WorldState.credits, 1000 - buy, "the buy-in is taken")
	var k := 0
	while race.state == SkywayRace.State.COUNT and k < 300:
		s += 20.0 * dt
		_ride(race, sim, t, s, lane, 20.0, dt)
		k += 1
	assert_eq(race.state, SkywayRace.State.RACE, "after the count, the lap")
	# A clean lap on a stock speeder (36 m/s) beats it back to the start.
	var lap_t := 0.0
	while race.state == SkywayRace.State.RACE and lap_t < 200.0:
		s += 36.0 * dt
		lap_t += dt
		_ride(race, sim, t, s, lane, 36.0, dt)
	assert_eq(race.result, "win", "a clean lap wins (%.0f s; it had come %.0f of %.0f m)" % [lap_t, race.rival_m, race.lap_len])
	assert_eq(WorldState.credits, 1000 - buy + buy * int(race.crew.rules.multiple), "paid the crew's multiple")
	assert_gt(race.best_lap(), 0.0, "your best ring lap is kept")
	# Again, and down a ramp: a forfeit.
	for j in int(race._c("pull_away_s", 8.0) / dt) + 2:
		s += 20.0 * dt
		_ride(race, sim, t, s, lane, 20.0, dt)
	assert_eq(race.state, SkywayRace.State.IDLE, "it goes back to the traffic")
	race._last_t = -INF
	waited = 0.0
	while waited < 20.0 and race.state != SkywayRace.State.OFFER:
		s += 20.0 * dt
		waited += dt
		_ride(race, sim, t, s, lane, 20.0, dt)
	assert_true(race.accept())
	k = 0
	while race.state != SkywayRace.State.RACE and k < 300:
		s += 20.0 * dt
		_ride(race, sim, t, s, lane, 20.0, dt)
		k += 1
	var credits := WorldState.credits
	for j in 90:
		s += 20.0 * dt
		_ride(race, sim, t, s, lane, 20.0, dt, -6.0)    # below the deck: down a ramp
	assert_eq(race.result, "forfeit", "taking a ramp forfeits")
	assert_eq(WorldState.credits, credits, "and the stake is gone")
	SkywayRace.force = false
	race.free()
	traffic.free()
	WorldState.counters.erase("race_best_skyway_ring")


func test_the_racer_laps_the_ring_through_traffic_without_touching_a_car() -> void:
	var sim = Sim.new(tracks, cfg)
	sim.awake_all = true
	var ring := tracks.find(_by_id("ring_with"))
	var rid := -1
	for c in sim.cars:
		if c.track == ring and c.model == "racer":
			rid = c.id
			break
	assert_gt(rid, -1, "a racer on the ring")
	var course: Dictionary = SkywayRace.read("res://content/core/racing/road_courses/skyway_ring.json")
	sim.keen(rid, true, float(course.race.pace_ms), float(course.race.limit_x))
	var me = sim.cars[rid]
	var laps0: int = me.laps
	var touches := 0
	var t := 0.0
	var dt := 1.0 / 60.0
	var k := 0
	while me.laps == laps0 and t < 240.0:
		sim.step(dt, Vector3.INF, [])
		t += dt
		k += 1
		if k % 6 == 0:
			for c in sim.cars:
				if c != me and c.out_s <= 0.0 and _touching(me, c):
					touches += 1
	assert_gt(me.laps, laps0, "it gets round (%.0f s)" % t)
	assert_lt(t, 2.9 * 1000.0 / 20.0, "faster than the traffic")
	assert_gt(me.passes, 0, "passing on the way")
	assert_eq(touches, 0, "and never in a car")
