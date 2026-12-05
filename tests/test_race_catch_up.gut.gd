extends GutTest
## Issue #1072: Hard rivals catch up. A lap is measured gate to gate and a racer's
## place on it is how far round it is; a hover model told to surge drives at that
## speed without touching its boost tank; a brain surging plans with it and never
## boosts; a Hard crew's leader a quarter lap behind you surges at a share of your
## speeder's best speed, says so on the comms, and stops once it is level with you;
## an Easy crew's leader in the same spot never surges; Hard racers carry Nitro III
## and the race gear's Nitro II is left off (parts in one slot would stack).

const DT := 1.0 / 60.0
const SIDE := 400.0                    ## the test loop: a square SIDE m a side, a gate at each corner

var ground: WorldGround


func before_each() -> void:
	ground = WorldGround.new()
	ground.setup({ "terrain": { "extent": 6000.0 } })


func _laps() -> RaceLaps:
	var gates: Array = []
	for c: Vector3 in [Vector3(0, 0, 0), Vector3(0, 0, -SIDE), Vector3(SIDE, 0, -SIDE), Vector3(SIDE, 0, 0)]:
		gates.append({ "id": "g", "pos": c, "fwd": Vector3.FORWARD, "right": Vector3.RIGHT, "up": Vector3.UP, "half": 13.0 })
	return RaceLaps.new(gates, 2)


func _on_lap(laps: RaceLaps, key: String, lap: int, nxt: int) -> void:
	laps.racers[key] = { "next": nxt, "lap": lap, "started": true, "finished": false }


func _speeder(model: String) -> SpeederNode:
	var sp := SpeederNode.new()
	sp.setup(null, ground, HoverModel.load_config(model))
	autofree(sp)
	return sp


## A crew from its file, mid-race: you on `you_model` at `you_at`, the leader on a
## racer at `lead_at`, on lap 0: you with gate 2 next (the second leg), the
## leader with `lead_next`.
func _crew(crew_id: String, you_model: String, you_at: Vector3, lead_at: Vector3, lead_next := 1) -> RaceCrew:
	var crew := RaceCrew.new()
	autofree(crew)
	crew.crew = RaceCrew.load_crew(crew_id)
	crew.id = crew_id
	crew.phase = RaceCrew.Phase.RACING
	crew.laps = _laps()
	_on_lap(crew.laps, RaceCrew.YOU, 0, 2)
	crew._player_speeder = _speeder(you_model)
	var sp := _speeder("racer")
	var rc := { "key": "0", "cfg": { "leader": true }, "body": null, "speeder": sp, "brain": SpeederBrain.new(sp.model, "pro", 3),
		"finished": false, "out": false, "surge_t": -1.0, "surge_cool": 0.0 }
	crew.racers = [rc]
	_on_lap(crew.laps, "0", 0, lead_next)
	crew._last[RaceCrew.YOU] = you_at
	crew._last["0"] = lead_at
	return crew


func test_a_lap_is_measured_gate_to_gate_and_the_gap_is_the_difference() -> void:
	var laps := _laps()
	assert_almost_eq(laps.lap_length(), SIDE * 4.0, 0.01, "four legs")
	assert_eq(laps.along("x", Vector3.ZERO), 0.0, "not a racer yet: nowhere")
	_on_lap(laps, "a", 0, 2)
	assert_almost_eq(laps.along("a", Vector3(100, 0, -SIDE)), SIDE + 100.0, 0.01, "a quarter lap and 100 m down the second leg")
	_on_lap(laps, "b", 1, 0)
	assert_almost_eq(laps.along("b", Vector3(0, 0, -100)), SIDE * 4.0 + SIDE * 3.0 + 300.0, 0.01, "lap 2, on the last leg home")
	laps.racers["b"].finished = true
	assert_almost_eq(laps.along("b", Vector3.ZERO), SIDE * 8.0, 0.01, "finished: the whole race")


func test_a_surge_drives_at_its_speed_and_leaves_the_tank_alone() -> void:
	var m := HoverModel.new(HoverModel.load_config("racer"), ground)
	m.place(Vector3.ZERO, 0.0)
	var tank := m.boost_left
	for i in 900:
		m.set_command(1.0, 0.0, false, 80.0)
		m.step(DT)
	assert_almost_eq(m.speed, 80.0, 0.5, "past its own boost speed, at the surge's")
	assert_true(m.surging(), "surging")
	assert_false(m.boosting(), "not its own boost")
	assert_eq(m.boost_left, tank, "the tank untouched")
	m.set_command(1.0, 0.0)
	assert_false(m.surging(), "a command without it: off")


func test_a_surging_brain_plans_with_the_surge_and_never_boosts() -> void:
	var m := HoverModel.new(HoverModel.load_config("racer"), ground)
	m.place(Vector3.ZERO, 0.0)
	var b := SpeederBrain.new(m, "pro", 5)
	b.follow([Vector3(0, 0, -3000.0)], false)
	b.surge_speed = 75.0
	var boosted := false
	for i in 900:
		var c := b.update(DT)
		boosted = boosted or bool(c.boost)
		m.set_command(float(c.throttle), float(c.steer), bool(c.boost), float(c.get("surge", 0.0)))
		m.step(DT)
	assert_false(boosted, "no boost while surging")
	assert_almost_eq(m.speed, 75.0, 1.0, "a long straight: up to the surge speed")
	b.surge_speed = 0.0
	assert_false(b.update(DT).has("surge"), "off: no surge in the command")


func test_a_hard_leader_a_quarter_lap_behind_surges_until_level() -> void:
	# You 100 m down the second leg; the leader 30 m out from the line: 470 m (0.29 lap) behind.
	var crew := _crew("crag", "racer", Vector3(100, 0, -SIDE), Vector3(0, 0, -30))
	var rc: Dictionary = crew.racers[0]
	assert_almost_eq(crew.gap_laps("0"), 470.0 / (SIDE * 4.0), 0.001)
	crew._tick_catch_up(rc, DT, crew._last[RaceCrew.YOU])
	assert_eq(crew.surges, 1, "it surges")
	var you_best := RaceCrew.best_speed(crew._player_speeder.model)
	assert_almost_eq(rc.brain.surge_speed, you_best * float(crew.catch_up_rules().surge), 0.01, "at a share of your best speed")
	assert_gt(rc.brain.surge_speed, RaceCrew.best_speed(rc.speeder.model), "faster than its own boost")
	assert_eq(rc.brain.surge_brake_use, float(crew.catch_up_rules().brake_use), "turns planned on more brake")
	assert_has(RaceCrew.rules().lines.catch_up, crew.said, "a line on the comms")
	for i in 60:
		crew._tick_catch_up(rc, DT, crew._last[RaceCrew.YOU])
	assert_eq(crew.surges, 1, "one surge, held")
	assert_gt(rc.brain.surge_speed, 0.0, "still behind: still surging")
	_on_lap(crew.laps, "0", 0, 2)
	crew._last["0"] = Vector3(110, 0, -SIDE)            # level with you (just past)
	crew._tick_catch_up(rc, DT, crew._last[RaceCrew.YOU])
	assert_eq(rc.brain.surge_speed, 0.0, "level: back to normal")
	assert_eq(float(rc.surge_cool), float(crew.catch_up_rules().cooldown_s), "and it waits before another")
	_on_lap(crew.laps, "0", 0, 1)
	crew._last["0"] = Vector3(0, 0, -30)                # dropped back again at once
	crew._tick_catch_up(rc, DT, crew._last[RaceCrew.YOU])
	assert_eq(crew.surges, 1, "not again inside the cool-down")


func test_a_surge_runs_out_at_max_s() -> void:
	var crew := _crew("dust", "racer", Vector3(100, 0, -SIDE), Vector3(0, 0, -30))
	var rc: Dictionary = crew.racers[0]
	crew._tick_catch_up(rc, DT, crew._last[RaceCrew.YOU])
	assert_gt(rc.brain.surge_speed, 0.0)
	crew._tick_catch_up(rc, float(crew.catch_up_rules().max_s), crew._last[RaceCrew.YOU])
	assert_eq(rc.brain.surge_speed, 0.0, "max_s: over, even still behind")


func test_the_surge_keys_off_your_speeder() -> void:
	var truck := _crew("crag", "hauler", Vector3(100, 0, -SIDE), Vector3(0, 0, -30))
	truck._tick_catch_up(truck.racers[0], DT, truck._last[RaceCrew.YOU])
	var m: HoverModel = truck._player_speeder.model
	assert_eq(RaceCrew.best_speed(m), m.p("max_speed", 0.0), "a box truck can not boost: its top speed")
	var slow := RaceCrew.best_speed(truck.racers[0].speeder.model)
	assert_almost_eq(truck.racers[0].brain.surge_speed, maxf(m.p("max_speed", 0.0) * float(truck.catch_up_rules().surge), slow), 0.01, "never below its own best")


func test_an_easy_leader_never_surges_and_a_close_one_does_not_either() -> void:
	var easy := _crew("yard", "racer", Vector3(100, 0, -SIDE), Vector3(0, 0, -30))
	assert_true(easy.catch_up_rules().is_empty(), "no catch_up block")
	easy._tick_catch_up(easy.racers[0], DT, easy._last[RaceCrew.YOU])
	assert_eq(easy.surges, 0, "Easy: never")
	var close := _crew("crag", "racer", Vector3(100, 0, -SIDE), Vector3(0, 0, -SIDE + 100))
	close._tick_catch_up(close.racers[0], DT, close._last[RaceCrew.YOU])
	assert_eq(close.surges, 0, "Hard, under a quarter lap behind: not yet")


func test_hard_racers_run_nitro_three_without_the_gear_nitro_stacking() -> void:
	for crew_id: String in ["crag", "dust"]:
		var crew := RaceCrew.new()
		autofree(crew)
		crew.crew = RaceCrew.load_crew(crew_id)
		assert_has(crew.gear_parts(), "nitro_2", "%s: the race gear still offers Nitro II" % crew_id)
		for cfg: Dictionary in crew.crew.racers:
			if bool(cfg.get("leader", false)):
				assert_has(cfg.parts, "turbo_boosters", "%s: the leader's flames show its surge" % crew_id)
				continue
			var fit := crew._fit_of({ "cfg": cfg })
			assert_has(fit.parts, "nitro_3", "%s: Nitro III" % crew_id)
			assert_does_not_have(fit.parts, "nitro_2", "%s: no second nitro on top" % crew_id)
			assert_has(fit.parts, "seekers", "%s: the rest of the gear still goes on" % crew_id)
