extends GutTest
## Issue #1072: the race pace probe. Not a suite (it lives outside tests/ and
## asserts nothing): it prints the numbers a balance change is tuned by.
##
##   godot --headless --path . -s res://addons/gut/gut_cmdln.gd \
##     -gtest=res://tools/racing/race_pace.gut.gd -gexit=true
##
## On two made-up courses on flat sand (no rocks, so it measures driving, not
## luck): "open", a big loop of long legs and easy bends like Basin Run;
## "hairpins", 270 m legs doubling back; "switchbacks", 150 m legs doubling back
## with no long leg anywhere, like the Crooked Mile's rock-choked switchbacks. Pro
## drivers on the middle track. Tables:
##   1. one lap per speeder, stock and fully upgraded (its best engine, thrusters
##      II, Nitro III), with the share of the lap spent boosting, and its "player
##      lap": the same driver held at the speeder's best speed all lap (a boost
##      that never runs out, what Nitro III and clean gates give a player; the box
##      truck can not boost, so its top speed). Class balance (issue #1073) reads
##      the player laps;
##   2. "you": a maxed racer that never runs out of boost (what Nitro III and clean
##      gates give a player), driven round by the same pro driver held at its boost
##      speed: its lap and average speed;
##   3. a maxed racer leader a quarter lap behind a ghost doing your average speed,
##      racing as before and with the catch-up surge (crag's rules, at a share of
##      your boost speed): seconds to draw level, if it does.

const DT := 1.0 / 60.0
const MAXED := ["engine_2", "thrusters_2", "nitro_3"]   ## the racer's full fit; others take their own top engine (maxed())
const SWEEP := [1.25, 1.4, 1.75]   ## other surge strengths to try (table 3)

var ground: WorldGround


func before_all() -> void:
	ground = WorldGround.new()
	ground.setup({ "terrain": { "extent": 9000.0 } })


func _course(id: String, pts: Array) -> RaceCourse:
	var c := { "id": id, "label": id, "world": "port_desert", "laps": 1, "gate_width": 26.0,
		"antenna_height": 7.0, "grid": { "slots": 4, "back_m": 10.0, "row_m": 9.0, "side_m": 4.5 }, "gates": [] }
	for k in pts.size():
		c.gates.append({ "id": "g%d" % k, "at": [pts[k].x, pts[k].y] })
	var rc := RaceCourse.new()
	rc.setup(null, ground, c)
	add_child_autofree(rc)
	return rc


func _courses() -> Dictionary:
	return {
		"open": _course("open", [Vector2(0, 0), Vector2(0, -700), Vector2(500, -1000), Vector2(1000, -700), Vector2(1000, 0), Vector2(500, 300)]),
		"hairpins": _course("hairpins", [Vector2(0, 0), Vector2(0, -320), Vector2(140, -60), Vector2(280, -320), Vector2(420, -60),
			Vector2(560, -320), Vector2(700, -60), Vector2(700, 200), Vector2(350, 260)]),
		"switchbacks": _course("switchbacks", _zigzag()),
	}


## Short legs (about 150 m) doubling back at about 120 degrees, out and back:
## the Crooked Mile's rock-choked switchbacks, with no long leg anywhere.
static func _zigzag() -> Array:
	var pts: Array = []
	for i in 9:
		pts.append(Vector2(i * 70.0, -130.0 if i % 2 == 1 else 0.0))
	for i in range(8, -1, -1):
		pts.append(Vector2(i * 70.0 + 35.0, 190.0 if i % 2 == 0 else 60.0))
	return pts


## Fully upgraded: MAXED with the engine swapped for the best engine this model
## fits (issue #1073: the Sand-boxer's and box truck's own engine III).
static func maxed(model: String) -> Array:
	var engine := "engine_2"
	for p in SpeederUpgrades.in_group_for("performance", model):
		if str(p.get("slot", "")) == "engine" and str(p.get("requires", "")) == engine:
			engine = str(p.id)
	var out: Array = MAXED.duplicate()
	out[0] = engine
	return out


func _model(model: String, parts: Array) -> HoverModel:
	var cfg := SpeederUpgrades.apply(HoverModel.load_config(model), { "model": model, "parts": parts })
	return HoverModel.new(cfg, ground)


static func _track_len(track: Array) -> float:
	var total := 0.0
	for i in track.size():
		total += (track[i] as Vector3).distance_to(track[(i + 1) % track.size()])
	return total


## One lap from the grid: { s, boost_share, stuck } (s = INF if it never finished).
## `hold` > 0: held at that speed the whole lap (a boost that never runs out).
func _lap(rc: RaceCourse, m: HoverModel, hold := 0.0) -> Dictionary:
	var slot := rc.grid_slot(1)
	m.place(slot.pos, float(slot.yaw))
	var b := SpeederBrain.new(m, "pro", 11)
	b.follow_track(rc.race_tracks()[1], rc.track_room(1))
	b.surge_speed = hold
	b.surge_brake_use = b.s("track_brake_use", 0.5)
	var laps := rc.new_laps()
	laps.add_racer("r")
	var last := m.position
	var t := 0.0
	var t0 := -1.0
	var boost_t := 0.0
	while t < 400.0:
		var c := b.update(DT)
		m.set_command(float(c.throttle), float(c.steer), bool(c.boost), float(c.get("surge", 0.0)))
		m.step(DT)
		t += DT
		if t0 >= 0.0 and (m.boosting() or m.surging()):
			boost_t += DT
		for e in rc.step_racer(laps, "r", last, m.position):
			if str(e.type) == "start":
				t0 = t
			elif str(e.type) == "finish":
				return { "s": t - t0, "boost_share": boost_t / maxf(t - t0, 0.01), "stuck": b.stuck_events }
		last = m.position
	return { "s": INF, "boost_share": 0.0, "stuck": b.stuck_events }


## A maxed racer leader a quarter lap behind a ghost doing `ghost_v` m/s along the
## track (you, whose best speed is `you_best`): seconds to draw level (INF: not in
## `limit` s), stuck events.
func _chase(rc: RaceCourse, ghost_v: float, you_best: float, surge: Dictionary, limit: float) -> Dictionary:
	var m := _model("racer", maxed("racer"))
	var slot := rc.grid_slot(1)
	m.place(slot.pos, float(slot.yaw))
	var b := SpeederBrain.new(m, "pro", 11)
	b.follow_track(rc.race_tracks()[1], rc.track_room(1))
	var laps := RaceLaps.new(rc.gates, 50)
	laps.add_racer("r")
	var gate_m := laps.lap_length()
	var scale := gate_m / _track_len(rc.race_tracks()[1])    # track metres to gate metres
	var last := m.position
	var ghost := -1.0
	var t := 0.0
	while t < limit + 60.0:
		var c := b.update(DT)
		m.set_command(float(c.throttle), float(c.steer), bool(c.boost), float(c.get("surge", 0.0)))
		m.step(DT)
		rc.step_racer(laps, "r", last, m.position)
		last = m.position
		var at := laps.along("r", m.position)
		if ghost < 0.0:
			if laps.racers.r.started:
				ghost = at + 0.25 * gate_m                       # GO: the ghost a quarter lap up the road
				t = 0.0
			continue
		ghost += ghost_v * scale * DT
		b.surge_speed = 0.0
		if not surge.is_empty() and (ghost - at) > 0.0:
			b.surge_speed = maxf(you_best * float(surge.surge), RaceCrew.best_speed(m))
			b.surge_brake_use = float(surge.brake_use)
		t += DT
		if at >= ghost:
			return { "s": t, "stuck": b.stuck_events }
		if t >= limit:
			break
	return { "s": INF, "stuck": b.stuck_events, "gap": (ghost - laps.along("r", last)) / gate_m }


func test_print_the_race_pace_tables() -> void:
	var courses := _courses()
	var lines: Array = ["", "RACE PACE (issue #1072): pro drivers, middle track, flat sand"]
	for cid: String in courses:
		var rc: RaceCourse = courses[cid]
		var track_m := _track_len(rc.race_tracks()[1])
		lines.append("")
		lines.append("%s: track %.0f m a lap (gate to gate %.0f m)" % [cid, track_m, rc.new_laps().lap_length()])
		lines.append("  %-8s %-7s %8s %8s %8s %6s %12s" % ["speeder", "fit", "lap s", "avg m/s", "boost %", "stuck", "player lap s"])
		for model: String in ["speeder", "racer", "hauler"]:
			for fit: String in ["stock", "maxed"]:
				var parts: Array = [] if fit == "stock" else maxed(model)
				var r := _lap(rc, _model(model, parts))
				var pm := _model(model, parts)
				var pl := _lap(rc, pm, RaceCrew.best_speed(pm))
				lines.append("  %-8s %-7s %8.1f %8.1f %8.0f %6d %12.1f" % [model, fit, r.s, track_m / r.s if r.s < INF else 0.0, 100.0 * r.boost_share, r.stuck, pl.s])
		var you := _model("racer", maxed("racer"))
		var best := RaceCrew.best_speed(you)
		var yl := _lap(rc, you, best)
		var ghost_v: float = track_m / yl.s
		lines.append("  you (maxed racer, boost never runs out, %.1f m/s): %.1f s a lap, %.1f m/s average" % [best, yl.s, ghost_v])
		var crag: Dictionary = RaceCrew.load_crew("crag").rules.catch_up
		var plain := _chase(rc, ghost_v, best, {}, 120.0)
		var surged := _chase(rc, ghost_v, best, crag, 120.0)
		lines.append("  maxed racer leader a quarter lap behind you:")
		lines.append("    racing as before: %s" % ("level in %.1f s" % plain.s if plain.s < INF else "never level in 120 s (%.2f lap behind by then)" % plain.gap))
		lines.append("    with the surge (%.2fx your best, %.0f m/s): %s, stuck %d" % [float(crag.surge), best * float(crag.surge),
			("level in %.1f s" % surged.s if surged.s < INF else "never level in 120 s (%.2f lap behind)" % surged.gap), surged.stuck])
		for k: float in SWEEP:
			var try := crag.duplicate()
			try.surge = k
			var sw := _chase(rc, ghost_v, best, try, 120.0)
			lines.append("      sweep %.2fx (%.0f m/s): %s, stuck %d" % [k, best * k, ("level in %.1f s" % sw.s if sw.s < INF else "never"), sw.stuck])
	for l in lines:
		print(l)
	pass_test("printed")
