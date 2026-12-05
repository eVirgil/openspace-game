extends GutTest
## Issue #1073: each speeder has a job. Fully upgraded and driven like a good
## player (a pro driver held at its best speed all lap: a boost that never runs
## out), the Sand-boxer laps a run of switchbacks faster than the racer, and the
## racer laps an open loop faster than the Sand-boxer. The racer turns slower at
## speed but keeps its slow turning; the Sand-boxer and the box truck each take an
## engine III of their own that the racer can not fit; an engine III counts as
## having the tiers below it. (tools/racing/race_pace.gut.gd prints the full tables.)

const DT := 1.0 / 60.0
const FULL := ["thrusters_2", "nitro_3"]

var ground: WorldGround


func before_each() -> void:
	ground = WorldGround.new()
	ground.setup({ "terrain": { "extent": 6000.0 } })


func _course(id: String, pts: Array) -> RaceCourse:
	var c := { "id": id, "label": id, "world": "port_desert", "laps": 1, "gate_width": 26.0,
		"antenna_height": 7.0, "grid": { "slots": 4, "back_m": 10.0, "row_m": 9.0, "side_m": 4.5 }, "gates": [] }
	for k in pts.size():
		c.gates.append({ "id": "g%d" % k, "at": [pts[k].x, pts[k].y] })
	var rc := RaceCourse.new()
	rc.setup(null, ground, c)
	add_child_autofree(rc)
	return rc


## 150 m legs doubling back at about 120 degrees, out and back (the probe's "switchbacks").
func _switchbacks() -> RaceCourse:
	var pts: Array = []
	for i in 9:
		pts.append(Vector2(i * 70.0, -130.0 if i % 2 == 1 else 0.0))
	for i in range(8, -1, -1):
		pts.append(Vector2(i * 70.0 + 35.0, 190.0 if i % 2 == 0 else 60.0))
	return _course("switchbacks", pts)


func _open() -> RaceCourse:
	return _course("open", [Vector2(0, 0), Vector2(0, -700), Vector2(500, -1000), Vector2(1000, -700), Vector2(1000, 0), Vector2(500, 300)])


## Its best engine (an engine III of its own, else engine II) with FULL.
func _maxed(model: String) -> HoverModel:
	var engine := "engine_2"
	for p in SpeederUpgrades.in_group_for("performance", model):
		if str(p.get("slot", "")) == "engine" and str(p.get("requires", "")) == engine:
			engine = str(p.id)
	var cfg := SpeederUpgrades.apply(HoverModel.load_config(model), { "model": model, "parts": [engine] + FULL })
	return HoverModel.new(cfg, ground)


## Seconds for a lap from the grid, held at its best speed (INF: never finished).
func _player_lap(rc: RaceCourse, model: String) -> float:
	var m := _maxed(model)
	var slot := rc.grid_slot(1)
	m.place(slot.pos, float(slot.yaw))
	var b := SpeederBrain.new(m, "pro", 11)
	b.follow_track(rc.race_tracks()[1], rc.track_room(1))
	b.surge_speed = RaceCrew.best_speed(m)
	b.surge_brake_use = b.s("track_brake_use", 0.5)
	var laps := rc.new_laps()
	laps.add_racer("r")
	var last := m.position
	var t := 0.0
	var t0 := -1.0
	while t < 300.0:
		var c := b.update(DT)
		m.set_command(float(c.throttle), float(c.steer), bool(c.boost), float(c.get("surge", 0.0)))
		m.step(DT)
		t += DT
		for e in rc.step_racer(laps, "r", last, m.position):
			if str(e.type) == "start":
				t0 = t
			elif str(e.type) == "finish":
				return t - t0
		last = m.position
	return INF


func test_the_sand_boxer_wins_the_switchbacks() -> void:
	var rc := _switchbacks()
	var boxer := _player_lap(rc, "speeder")
	var racer := _player_lap(rc, "racer")
	assert_lt(boxer, INF, "the Sand-boxer finishes")
	assert_lt(boxer, racer * 0.98, "maxed, the Sand-boxer is clearly faster through switchbacks (%.1f s against %.1f s)" % [boxer, racer])


func test_the_racer_wins_the_open_loop() -> void:
	var rc := _open()
	var boxer := _player_lap(rc, "speeder")
	var racer := _player_lap(rc, "racer")
	assert_lt(racer, INF, "the racer finishes")
	assert_lt(racer, boxer * 0.98, "maxed, the racer is clearly faster on the open loop (%.1f s against %.1f s)" % [racer, boxer])


func test_the_racer_turns_slower_at_speed_but_not_slow() -> void:
	var racer := HoverModel.load_config("racer")
	var boxer := HoverModel.load_config("speeder")
	assert_lt(float(racer.turn_rate_fast_deg), float(boxer.turn_rate_fast_deg) * 0.7, "at speed it swings wide")
	assert_gte(float(racer.turn_rate_deg), 120.0, "slow turning as before")
	var rb := _maxed("racer")
	var bb := _maxed("speeder")
	assert_gt(RaceCrew.best_speed(rb), RaceCrew.best_speed(bb), "still the fastest in a straight line, fully upgraded")


func test_own_engine_threes_fit_only_their_speeder() -> void:
	var boxer_e3 := SpeederUpgrades.part("engine_3_boxer")
	var truck_e3 := SpeederUpgrades.part("engine_3_truck")
	assert_true(SpeederUpgrades.fits_model(boxer_e3, "speeder"))
	assert_false(SpeederUpgrades.fits_model(boxer_e3, "racer"), "the racer gets no engine III")
	assert_false(SpeederUpgrades.fits_model(boxer_e3, "hauler"))
	assert_true(SpeederUpgrades.fits_model(truck_e3, "hauler"))
	assert_false(SpeederUpgrades.fits_model(truck_e3, "racer"))
	var truck := _maxed("hauler")
	assert_almost_eq(truck.p("max_speed", 0.0), float(HoverModel.load_config("hauler").max_speed) * 1.36, 0.01, "the truck's top speed, its own engine")
	assert_gt(truck.p("max_speed", 0.0), _maxed("racer").p("max_speed", 0.0), "the best top speed on open sand")


func test_an_engine_three_counts_as_the_tiers_below() -> void:
	var fit := SpeederUpgrades.new_fit("", "speeder")
	fit.parts = ["engine_3_boxer"]
	assert_true(SpeederUpgrades.has_part(fit, "engine_2"))
	assert_true(SpeederUpgrades.has_part(fit, "engine_1"), "two tiers down counts too")
	assert_eq(SpeederUpgrades.why_not(fit, "engine_1"), "owned", "never sold back over it")
	var lower := { "paint": "", "parts": ["engine_2"], "spent": 0, "model": "speeder" }
	assert_eq(SpeederUpgrades.why_not(lower, "engine_3_boxer"), "", "engine II: engine III is on sale")
	assert_true(SpeederUpgrades.fit_part(lower, "engine_3_boxer"))
	assert_eq(lower.parts, ["engine_3_boxer"], "it replaces engine II")
