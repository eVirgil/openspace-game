extends RefCounted
## Traffic on tracks (skyway_routes.gd): where every car is, how fast, and what
## it does about the others. Pure: numbers only, the same every run with the same
## seed. Its owner (skyway_traffic.gd) steps it and carries a speeder for each
## car that is near enough to see.
##
## A car keeps to its track, as fast as the track and its own cruise allow.
## Awake (near the eye) it also:
##   follows    slows for whatever is on its line ahead: another car, a
##              speeder left in the road
##   stops      for a person on its line (issue #1100): short of them, waits a
##              few seconds, then edges round at walking pace where the road has
##              room, and never through them
##   gives way  at a track's zones (coming onto the deck, or crossing its other
##              half to a ramp) it waits until that stretch of deck is empty
##   passes     held up by something slower on plain deck, with the passing lane
##              empty, it pulls out, goes by and pulls back in; a vehicle that is
##              not traffic (yours, a wreck) it pulls out round early, at speed
##   stops      at a stop (add_stop: issue #1107's checkpoint barrier) it brakes
##              to a stand, is held a few seconds and is waved on; those behind queue
## Asleep it only moves, so far-off traffic costs nothing; waking, it is set
## down clear of the others.
##
## Issue #1106: a car whose model is in `cargo_carriers` (the haulers) carries a
## load rolled from the `cargo` table (its own seed, so the driving is the same
## with or without it). Robbed (shot to bits), it is empty for `cargo_respawn_s`,
## whatever car takes its place in traffic, and then loads again.
## Issue #1108: a car can be made keen (keen()): it thinks wherever the eye is,
## drives at its own cruise with the track's limits scaled by `lim_x`, and,
## while `chase_v` is set, no faster than that (pacing you). A skyway race's
## rival is one of these, at race pace, getting through the traffic by the same
## rules as everyone else.

const Routes := preload("res://src/systems/world/skyway_routes.gd")

const EVERY := 6                 ## a car thinks every so many steps, each on its own step
const PERSON := 1                ## an `others` entry's kind: someone on foot (else a vehicle)


class Car:
	extends RefCounted
	var id := 0
	var track := 0
	var s := 0.0                 ## m along its track
	var v := 0.0                 ## m/s
	var cruise := 18.0           ## what it does on plain deck
	var lat := 0.0               ## m right of its track's line (the passing lane is to the left: negative)
	var lat_to := 0.0
	var lat_v := 0.0
	var model := ""
	var paint := ""
	var awake := false
	var out_s := 0.0             ## wrecked: seconds until it is back
	var pos := Vector3.ZERO      ## the ground under it
	var fwd := Vector3.FORWARD
	var up := Vector3.UP
	var turn := 0.0
	var goal := 0.0              ## the speed it is making for
	var hard := false            ## braking as hard as it can
	var zone := -1               ## the zone it is going through (-1: none)
	var waiting := false         ## stopped at a zone, giving way
	var held_s := 0.0            ## how long it has stood still
	var free_s := 0.0            ## stood too long: for this long it gives way to nothing
	var slow_s := 0.0            ## how long it has been held up by something slower
	var you_s := 0.0             ## how long it has stood for a person on its line
	var rounding := false        ## edging round a person at walking pace
	var passes := 0
	var laps := 0
	var cargo := -1              ## the row of the cargo table it carries (-1: nothing)
	var crates := 0              ## how many crates that load is
	var cargo_s := 0.0           ## robbed: seconds until it carries anything again
	var stop_t := 0.0            ## how long it has been held at a stop
	var stop_done := false       ## waved through the stop on its track this time round
	var stop_hold := 0.0         ## how long it will be held there
	var base_cruise := 18.0      ## its own cruise, to go back to after a race
	var keen := false            ## thinks wherever the eye is (a race's rival)
	var lim_x := 1.0             ## the track's limits, scaled (a racer takes bends faster)
	var chase_v := -1.0          ## not -1: no faster than this (pacing someone)


var tracks: Array = []
var cars: Array = []
var cfg: Dictionary = {}
var awake_all := false           ## tests: every car thinks, wherever the eye is
var passes := 0                  ## times a car pulled out to pass
var forced := 0                  ## times a car stood so long it was let through
var stops := 0                   ## times a car stopped for a person
var rounds := 0                  ## times a car edged round a person
var steps := 0
var holds := 0                   ## cars held at a stop and waved on
var stop_s: Dictionary = {}      ## track index -> m along it where its stop is
var _stop_hold := [3.0, 5.0]
var _stop_rng := RandomNumberGenerator.new()

var _accel := 3.5
var _brake := 5.0
var _hard := 14.0
var _gap_m := 7.0
var _gap_s := 1.1
var _wide := 2.7
var _long := 5.0
var _awake2 := 450.0 * 450.0
var _pass_m := 3.4
var _lat_rate := 2.2
var _weave := 11.0
var _stop_m := 7.0
var _walk_wait := 3.0
var _edge_ms := 2.5
var _clear_you := 1.2
var _cargo: Array = []           ## the cargo table's rows
var _carriers: Array = []        ## the models that carry cargo
var _cargo_rng := RandomNumberGenerator.new()


func _init(track_list: Array, traffic_cfg: Dictionary) -> void:
	tracks = track_list
	cfg = traffic_cfg
	_accel = float(cfg.get("accel", 3.5))
	_brake = float(cfg.get("brake", 5.0))
	_hard = float(cfg.get("hard_brake", 14.0))
	_gap_m = float(cfg.get("gap_m", 7.0))
	_gap_s = float(cfg.get("gap_s", 1.1))
	_wide = float(cfg.get("car_wide_m", 2.7))
	_long = float(cfg.get("car_long_m", 5.0))
	_awake2 = pow(float(cfg.get("awake_m", 450.0)), 2.0)
	_pass_m = float(cfg.get("lane_m", 5.4)) - float(cfg.get("pass_m", 2.0))
	_lat_rate = float(cfg.get("lane_change_ms", 2.2))
	_weave = maxf(2.0, float((cfg.get("speed", {}) as Dictionary).get("weave", 11.0)))
	_stop_m = float(cfg.get("stop_for_you_m", 7.0))
	_walk_wait = float(cfg.get("walk_wait_s", 3.0))
	_edge_ms = float(cfg.get("edge_ms", 2.5))
	_clear_you = float(cfg.get("clear_of_you_m", 1.2))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 1))
	_cargo = cfg.get("cargo", [])
	_carriers = cfg.get("cargo_carriers", ["hauler"])
	_cargo_rng.seed = int(cfg.get("seed", 1)) * 31 + 1106
	var models: Array = cfg.get("models", [])
	var weight := 0.0
	for m in models:
		weight += float(m.get("weight", 1.0))
	var deck: Array = (cfg.get("speed", {}) as Dictionary).get("deck", [15.0, 23.0])
	for ti in tracks.size():
		var tr: Dictionary = tracks[ti]
		var count := int(tr.get("count", 0))
		for i in count:
			var c := Car.new()
			c.id = cars.size()
			c.track = ti
			c.s = fposmod((float(i) + rng.randf_range(0.15, 0.85)) / float(count) * float(tr.len), float(tr.len))
			var pick := rng.randf() * weight
			var mc: Dictionary = models[0] if not models.is_empty() else {}
			for m in models:
				pick -= float(m.get("weight", 1.0))
				if pick <= 0.0:
					mc = m
					break
			c.model = str(mc.get("id", "speeder"))
			var paints: Array = mc.get("paints", [])
			c.paint = str(paints[rng.randi() % paints.size()]) if not paints.is_empty() else ""
			c.cruise = rng.randf_range(float(deck[0]), float(deck[1])) * float(mc.get("pace", 1.0))
			c.base_cruise = c.cruise
			_place(c)
			_settle(c, cars)
			_load(c)
			cars.append(c)


static func _at(tr: Dictionary, s: float) -> int:
	return int(s / float(tr.step)) % int(tr.n)


## One step: `eye` is where the player looks from (INF: nobody); `others` is
## what else is on the road, [where, velocity, kind] each (you, speeders): kind
## PERSON for someone on foot, anything else (or none) a vehicle.
func step(dt: float, eye: Vector3, others: Array = []) -> void:
	steps += 1
	var awake: Array = []
	var seen := eye != Vector3.INF
	for c: Car in cars:
		if c.cargo_s > 0.0:
			c.cargo_s -= dt
			if c.cargo_s <= 0.0:
				_load(c)
		if c.out_s > 0.0:
			c.out_s -= dt
			if c.out_s <= 0.0 and seen and c.pos.distance_squared_to(eye) < _awake2:
				c.out_s = 2.0              # it comes back where nobody is looking
			c.awake = false
			continue
		var was := c.awake
		c.awake = awake_all or c.keen or (seen and c.pos.distance_squared_to(eye) < _awake2 * (1.2 if was else 1.0))
		if c.awake:
			if not was:
				_settle(c, awake)
			awake.append(c)
	for c: Car in cars:
		if c.out_s > 0.0:
			continue
		if not c.awake:
			var tr: Dictionary = tracks[c.track]
			c.goal = minf(c.cruise, float((tr.lim as PackedFloat32Array)[_at(tr, c.s)]))
			c.hard = false
			c.lat_to = 0.0
			c.zone = -1
			c.waiting = false
			c.held_s = 0.0
			c.you_s = 0.0
			c.rounding = false
		elif (steps + c.id) % EVERY == 0:
			_think(c, awake, others, dt * float(EVERY))
		_move(c, dt)


## A stop (issue #1107: a checkpoint's barrier): every track that passes within
## `r` m of `at` going `toward` (the way traffic is made to stop) gets one there.
## A car there brakes to a stand, waits `hold` ([least, most] s) and goes on.
## Returns how many tracks it is on.
func add_stop(at: Vector3, r: float, toward: Vector3, hold: Array = [3.0, 5.0]) -> int:
	_stop_hold = hold
	_stop_rng.seed = int(cfg.get("seed", 1)) * 17 + 1107
	for ti in tracks.size():
		var tr: Dictionary = tracks[ti]
		var pts: PackedVector3Array = tr.pts
		var tans: PackedVector3Array = tr.tans
		var best := -1
		var bd := r
		for i in int(tr.n):
			var d := pts[i].distance_to(at)
			if d < bd and tans[i].dot(toward) > 0.5:
				bd = d
				best = i
		if best >= 0:
			stop_s[ti] = float(best) * float(tr.step)
	return stop_s.size()


func clear_stops() -> void:
	stop_s.clear()
	for c: Car in cars:
		c.stop_done = false
		c.stop_t = 0.0
## Issue #1108: make car `id` keen at `cruise` m/s with the limits times `lim_x`
## (a race's rival), or with `on` false back to its own ways.
func keen(id: int, on: bool, cruise := 0.0, limit_x := 1.0) -> void:
	if id < 0 or id >= cars.size():
		return
	var c: Car = cars[id]
	c.keen = on
	c.cruise = cruise if on else c.base_cruise
	c.lim_x = limit_x if on else 1.0
	c.chase_v = -1.0


## The speed limit for car `c` at point `i` of its track.
func _limit(c: Car, tr: Dictionary, i: int) -> float:
	var v := minf(c.cruise, float((tr.lim as PackedFloat32Array)[i]) * c.lim_x)
	return minf(v, c.chase_v) if c.chase_v >= 0.0 else v


## Take a car off the road for `seconds` (its speeder was shot to bits).
func wreck(id: int, seconds: float) -> void:
	if id >= 0 and id < cars.size():
		var c: Car = cars[id]
		c.out_s = maxf(seconds, 0.1)
		c.awake = false
		c.zone = -1
		c.waiting = false
		c.lat = 0.0
		c.lat_to = 0.0


## A hauler's load: a row of the cargo table, by weight, and how many crates it
## comes to (`cargo_crates`, two to four). Nothing for anything else.
func _load(c: Car) -> void:
	c.cargo = -1
	c.crates = 0
	if _cargo.is_empty() or not _carriers.has(c.model):
		return
	var weight := 0.0
	for row in _cargo:
		weight += float(row.get("weight", 1.0))
	var pick := _cargo_rng.randf() * weight
	c.cargo = _cargo.size() - 1
	for k in _cargo.size():
		pick -= float(_cargo[k].get("weight", 1.0))
		if pick <= 0.0:
			c.cargo = k
			break
	var n: Array = cfg.get("cargo_crates", [2, 4])
	c.crates = _cargo_rng.randi_range(int(n[0]), int(n[1]))


## Rob a car (its speeder was shot to bits): what was in it, one entry a crate,
## { item, count } or { credits } ([] when it carried nothing). It carries nothing
## more for `cargo_respawn_s`.
func rob(id: int) -> Array:
	var out: Array = []
	if id < 0 or id >= cars.size():
		return out
	var c: Car = cars[id]
	if c.cargo >= 0:
		var row: Dictionary = _cargo[c.cargo]
		for k in c.crates:
			if row.has("credits"):
				var cr: Array = row.credits
				out.append({ "credits": int(snappedi(_cargo_rng.randi_range(int(cr[0]), int(cr[1])), 5)) })
			else:
				var items: Array = row.get("items", [row.get("item", "")])
				var cn: Array = row.get("count", [1, 1])
				out.append({ "item": str(items[_cargo_rng.randi() % items.size()]), "count": _cargo_rng.randi_range(int(cn[0]), int(cn[1])) })
	if _carriers.has(c.model):
		c.cargo = -1
		c.crates = 0
		c.cargo_s = maxf(float(cfg.get("cargo_respawn_s", 600.0)), 0.1)
	return out


func _move(c: Car, dt: float) -> void:
	var tr: Dictionary = tracks[c.track]
	if c.goal > c.v:
		c.v = minf(c.goal, c.v + _accel * dt)
	else:
		c.v = maxf(c.goal, c.v - (_hard if c.hard else _brake) * dt)
	c.s += c.v * dt
	if c.s >= float(tr.len):
		c.s -= float(tr.len)
		c.laps += 1
	var was := c.lat
	c.lat = move_toward(c.lat, c.lat_to, _side_rate(c.v) * dt)
	c.lat_v = (c.lat - was) / maxf(dt, 0.0001)
	_place(c)


## How fast it moves sideways: with its speed, and a little even standing (it
## hovers, so stopped behind something it can still edge out round it).
func _side_rate(v: float) -> float:
	return minf(_lat_rate, 0.5 + v * 0.2)


func _place(c: Car) -> void:
	var tr: Dictionary = tracks[c.track]
	var n := int(tr.n)
	var f := c.s / float(tr.step)
	var i := int(f) % n
	var j := (i + 1) % n
	var w := f - floorf(f)
	var pts: PackedVector3Array = tr.pts
	var rights: PackedVector3Array = tr.rights
	var tans: PackedVector3Array = tr.tans
	c.pos = pts[i].lerp(pts[j], w) + rights[i].lerp(rights[j], w) * c.lat
	c.fwd = tans[i].lerp(tans[j], w)
	c.up = (tr.ups as PackedVector3Array)[i]
	c.turn = (tr.turn as PackedFloat32Array)[i]


## Waking where another car already is: back along its track until it is clear.
func _settle(c: Car, awake: Array) -> void:
	var tr: Dictionary = tracks[c.track]
	c.lat = 0.0
	c.lat_to = 0.0
	c.zone = -1
	for _k in 12:
		# Clear of everything, and with room to stop for whatever goes its way
		# (it may be standing in a queue).
		c.v = _limit(c, tr, _at(tr, c.s))
		var need := 15.0 + c.v * c.v / (2.0 * _brake)
		var clear := true
		for o: Car in awake:
			if o == c:
				continue
			var d2 := o.pos.distance_squared_to(c.pos)
			if d2 < 15.0 * 15.0 or (d2 < need * need and o.fwd.dot(c.fwd) > 0.5):
				clear = false
				break
		if clear:
			break
		c.s = fposmod(c.s - 17.0, float(tr.len))
		_place(c)
	c.v = _limit(c, tr, _at(tr, c.s))
	c.goal = c.v


func _think(c: Car, awake: Array, others: Array, dt: float) -> void:
	var tr: Dictionary = tracks[c.track]
	var n := int(tr.n)
	var step := float(tr.step)
	var i := _at(tr, c.s)
	var limit := _limit(c, tr, i)
	var goal := limit
	var hard := false
	c.free_s = maxf(0.0, c.free_s - dt)
	var free := c.free_s > 0.0
	# Let through, it still never goes through a person.
	var people: Array = others.filter(func(e): return _is_person(e))
	var seen: Array = people if free else others
	var pass_ok: PackedByteArray = tr.pass
	# What is on its line ahead.
	var look := clampf(14.0 + c.v * 2.2 + c.v * c.v / (2.0 * _brake), 22.0, 95.0)
	var lead := _ahead(c, tr, i, look, awake, seen)
	# A vehicle in the road that is not traffic: round it early, at speed, when
	# the passing lane is clear beside it (it slows only when it is not; one
	# further on in that lane going its way it follows out).
	if c.lat_to == 0.0 and float(lead[0]) < INF and bool(lead[2]) and not bool(lead[3]) and pass_ok[i] == 1 and c.zone < 0 \
			and _may_pass(tr, i, float(cfg.get("pass_room_m", 160.0))) \
			and _lane_clear(c, tr, i, -_pass_m, -16.0, 14.0, awake, others, 80.0):
		c.lat_to = -_pass_m
		c.slow_s = 0.0
		c.passes += 1
		passes += 1
		lead = _ahead(c, tr, i, look, awake, seen)
	var gap := float(lead[0])
	var lead_v := float(lead[1])
	var person := gap < INF and bool(lead[3])
	if gap < INF and not (free and bool(lead[2]) and not person):
		var room := gap - _gap_m
		if room <= 0.0:
			goal = minf(goal, maxf(0.0, lead_v - 1.5))
			hard = gap < _gap_m * 0.6
		else:
			var safe := minf(sqrt(lead_v * lead_v + 2.0 * _brake * room), lead_v + room / _gap_s)
			goal = minf(goal, safe)
			hard = c.v > sqrt(lead_v * lead_v + 2.0 * _hard * 0.6 * room) + 0.5
	# Someone on foot on its line: it has stopped short of them. After a few
	# seconds it edges round, where the road has room and nothing is coming.
	if person:
		if c.v < 0.6 and gap - _gap_m < 2.5:
			if c.you_s == 0.0:
				stops += 1
			c.you_s += dt
		if c.you_s >= _walk_wait:
			var lat := _round_lat(c, tr, i, int(lead[4]), lead[5], awake, others)
			if lat != INF and lat != c.lat_to:
				if not c.rounding:
					rounds += 1
				c.rounding = true
				c.lat_to = lat
	else:
		c.you_s = 0.0
	if c.rounding:
		var near := false
		for e in people:
			near = near or (e[0] as Vector3).distance_squared_to(c.pos) < 16.0 * 16.0
		if near:
			goal = minf(goal, _edge_ms)
		else:
			c.rounding = false
	# A stop on its track: to a stand at it, held there, then waved on.
	if stop_s.has(c.track):
		var d := fposmod(float(stop_s[c.track]) - c.s + 6.0, float(tr.len)) - 6.0
		if c.stop_done:
			if d > 60.0 and d < float(tr.len) - 60.0:
				c.stop_done = false        # well away from it: next time round it stops again
		elif d < -3.0:
			c.stop_done = true             # (it slipped past)
		elif d < 130.0:
			goal = minf(goal, sqrt(2.0 * _brake * maxf(0.0, d - 0.6)))
			if d < 2.5 and c.v < 0.8:
				if c.stop_t == 0.0:
					c.stop_hold = _stop_rng.randf_range(float(_stop_hold[0]), float(_stop_hold[1]))
				c.stop_t += dt
				goal = 0.0
				if c.stop_t >= c.stop_hold:
					c.stop_done = true
					c.stop_t = 0.0
					holds += 1
	# Giving way.
	var zones: Array = tr.zones
	if c.zone >= 0:
		var z: Dictionary = zones[c.zone]
		if fposmod(c.s - float(z.enter), float(tr.len)) > float(z.leave) - float(z.enter):
			c.zone = -1
	c.waiting = false
	if c.zone < 0 and not zones.is_empty():
		var zi := -1
		var d_in := INF
		for k in zones.size():
			var z: Dictionary = zones[k]
			if fposmod(c.s - float(z.enter), float(tr.len)) <= float(z.leave) - float(z.enter):
				zi = k                     # in it already (it woke there): through
				d_in = 0.0
				break
			var d := fposmod(float(z.enter) - c.s, float(tr.len))
			if d < d_in:
				d_in = d
				zi = k
		if zi >= 0 and d_in <= 0.0:
			c.zone = zi
		elif zi >= 0 and d_in < 170.0:
			if free or _zone_clear(c, zones[zi], d_in, awake, others):
				if d_in < c.v * c.v / (2.0 * _brake) + 6.0:
					c.zone = zi            # past where it could still stop: it goes
			else:
				goal = minf(goal, sqrt(2.0 * _brake * maxf(0.0, d_in - 2.0)))
				c.waiting = c.v < 0.6 and d_in < 10.0
	# Passing (a person is not passed: it stops for them, above).
	if c.lat_to == 0.0:
		if not person and gap < float(cfg.get("pass_gap_m", 32.0)) and lead_v < limit - float(cfg.get("pass_dv", 2.0)) and pass_ok[i] == 1 and c.zone < 0:
			c.slow_s += dt
			if c.slow_s >= float(cfg.get("pass_after_s", 1.2)) and _may_pass(tr, i, float(cfg.get("pass_room_m", 160.0))) \
					and _lane_clear(c, tr, i, -_pass_m, -16.0, 75.0, awake, others, 80.0):
				c.lat_to = -_pass_m
				c.slow_s = 0.0
				c.passes += 1
				passes += 1
		else:
			c.slow_s = 0.0
	elif not (c.rounding and person):
		var must := pass_ok[(i + int(70.0 / step)) % n] == 0
		# (Pacing someone, it stays out beside them until the passing lane ends.)
		if (c.chase_v < 0.0 or must) and _lane_clear(c, tr, i, 0.0, -10.0, 26.0, awake, others, 60.0):
			c.lat_to = 0.0
		elif must and not c.rounding:
			goal = minf(goal, maxf(3.0, c.v - 4.0))    # no room to pull in and a ramp coming: it drops back
	# Standing too long (it should not): let it through, and count it.
	if c.v < 0.3 and not person:
		c.held_s += dt
		# Giving way, or in a queue of cars, it waits its turn; behind a vehicle
		# that is not traffic (a speeder left in the road) it does not wait long.
		var most := float(cfg.get("hold_max_s", 18.0)) if gap < INF and bool(lead[2]) else float(cfg.get("wait_max_s", 60.0))
		if c.held_s > most:
			c.held_s = 0.0
			c.free_s = 6.0
			forced += 1
	else:
		c.held_s = 0.0
	c.goal = goal
	c.hard = hard


static func _is_person(e: Array) -> bool:
	return e.size() > 2 and int(e[2]) == PERSON


## Where to edge to, off its line, to go round the person at its point `j`
## (`at`): their side or the other, whichever is nearer its line, inside the
## road and with nothing coming. INF: no room, it waits.
func _round_lat(c: Car, tr: Dictionary, i: int, j: int, at: Vector3, awake: Array, others: Array) -> float:
	if not tr.has("rlo"):
		return INF
	var n := int(tr.n)
	var step := float(tr.step)
	var rlo: PackedFloat32Array = tr.rlo
	var rhi: PackedFloat32Array = tr.rhi
	var p_lat := (at - (tr.pts as PackedVector3Array)[j]).dot((tr.rights as PackedVector3Array)[j])
	var ahead := posmod(j - i, n)
	var past := ahead + int((_long + 6.0) / step)
	var lo := -INF
	var hi := INF
	for k in range(0, past + 1):
		var q := (i + k) % n
		lo = maxf(lo, rlo[q])
		hi = minf(hi, rhi[q])
	var need := _wide * 0.5 + _clear_you
	var best := INF
	for lat in [p_lat - need, p_lat + need]:
		if lat >= lo and lat <= hi and absf(lat) < absf(best):
			best = lat
	if best == INF:
		return INF
	var cars: Array = others.filter(func(e): return not _is_person(e))
	if not _lane_clear(c, tr, i, best, -12.0, float(ahead) * step + 14.0, awake, cars, 40.0):
		return INF
	return best


## The nearest thing on its line within `look` m: [the room to it (INF: nothing),
## how fast that is going the same way, true when it is not a car, true when it
## is a person, the track point it is at, where it is].
func _ahead(c: Car, tr: Dictionary, i: int, look: float, awake: Array, others: Array) -> Array:
	var n := int(tr.n)
	var step := float(tr.step)
	var pts: PackedVector3Array = tr.pts
	var rights: PackedVector3Array = tr.rights
	var tans: PackedVector3Array = tr.tans
	var reach2 := (look + 8.0) * (look + 8.0)
	var k_max := int(look / step)
	var best := INF
	var best_v := 0.0
	var best_other := false
	var best_person := false
	var best_j := i
	var best_at := Vector3.ZERO
	var w2 := _wide * _wide
	var o2 := (_wide - 0.5) * (_wide - 0.5)    # you on the kerb do not stop the lane beside it
	for o: Car in awake:
		if o == c or o.pos.distance_squared_to(c.pos) > reach2:
			continue
		# One that is coming on or crossing is seen from further to the side.
		var wo := w2 if o.zone < 0 else 4.4 * 4.4
		for k in range(2, k_max, 2):
			var j := (i + k) % n
			if (pts[j] + rights[j] * c.lat).distance_squared_to(o.pos) < wo:
				var g := float(k) * step - _long
				if g < best:
					best = g
					best_v = maxf(0.0, o.v * o.fwd.dot(tans[j]))
					best_other = false
					best_person = false
				break
	# Pulling out or in, its line is where it will be by then, so something it
	# is going round stops being in its way.
	var per_m := _side_rate(c.v) / maxf(c.v, 1.0)
	for e in others:
		var at: Vector3 = e[0]
		if at.distance_squared_to(c.pos) > reach2:
			continue
		var is_p := _is_person(e)
		for k in range(2, k_max, 2):
			var j := (i + k) % n
			var q := pts[j] + rights[j] * move_toward(c.lat, c.lat_to, float(k) * step * per_m)
			var rel := at - q
			rel -= (tr.ups as PackedVector3Array)[j] * rel.dot((tr.ups as PackedVector3Array)[j])   # you stand on the deck, it hovers over it
			# (A vehicle is given a car's width; you on foot less, so the kerb is yours.)
			if rel.length_squared() < (o2 if is_p else w2) and absf((at - q).dot((tr.ups as PackedVector3Array)[j])) < 4.0:
				# A person: it stops with its middle stop_for_you_m short of them
				# (measured along its way, not by the point that first touched them).
				var g := (at - c.pos).dot(tans[i]) - _stop_m + _gap_m if is_p else float(k) * step - _long * 0.7
				if g < best:
					best = g
					best_v = maxf(0.0, (e[1] as Vector3).dot(tans[j]))
					best_other = true
					best_person = is_p
					best_j = j
					best_at = at
				break
	return [best, best_v, best_other, best_person, best_j, best_at]


## Is the passing lane open for `room` m ahead?
func _may_pass(tr: Dictionary, i: int, room: float) -> bool:
	var n := int(tr.n)
	var pass_ok: PackedByteArray = tr.pass
	var k := int(room / float(tr.step))
	return pass_ok[(i + k / 3) % n] == 1 and pass_ok[(i + 2 * k / 3) % n] == 1 and pass_ok[(i + k) % n] == 1


## Is its track's lane `lat` m to the right empty from `back` to `ahead` m of
## it, with nothing faster coming up it from further behind (`behind` m)?
func _lane_clear(c: Car, tr: Dictionary, i: int, lat: float, back: float, ahead: float, awake: Array, others: Array, behind := 0.0) -> bool:
	var n := int(tr.n)
	var step := float(tr.step)
	var pts: PackedVector3Array = tr.pts
	var rights: PackedVector3Array = tr.rights
	var k0 := int(minf(back, -behind) / step)
	var k1 := int(ahead / step)
	var reach2 := pow(maxf(maxf(absf(back), behind), absf(ahead)) + 10.0, 2.0)
	var near: Array = []               # [where, how fast]
	for o: Car in awake:
		if o != c and o.pos.distance_squared_to(c.pos) < reach2:
			near.append([o.pos, o.v])
	for e in others:
		if (e[0] as Vector3).distance_squared_to(c.pos) < reach2:
			near.append([e[0], (e[1] as Vector3).length()])
	if near.is_empty():
		return true
	for k in range(k0, k1, 2):
		var j := posmod(i + k, n)
		var q := pts[j] + rights[j] * lat
		var m := float(k) * step
		for e in near:
			if q.distance_squared_to(e[0]) < 3.1 * 3.1:
				if m >= back:
					return false
				# Further back: only what would be on it before it is out of the way.
				var dv := float(e[1]) - c.v
				if dv > 1.0 and -m < 10.0 + dv * 1.5 + dv * dv / (2.0 * _brake):
					return false
	return true


## How long until it is `dist` m on, never faster than `top`.
func _eta(v: float, dist: float, top: float) -> float:
	var v0 := minf(v, top)
	var t_acc := (top - v0) / _accel
	var d_acc := (v0 + top) * 0.5 * t_acc
	if dist <= d_acc:
		return (-v0 + sqrt(v0 * v0 + 2.0 * _accel * maxf(dist, 0.0))) / _accel
	return t_acc + (dist - d_acc) / top


## Are the stretches of deck zone `z` needs empty for as long as it will be in
## them, `d_in` m from now?
func _zone_clear(c: Car, z: Dictionary, d_in: float, awake: Array, others: Array) -> bool:
	var tr_c: Dictionary = tracks[c.track]
	var bands: Array = z.bands
	var deck_len := float(z.get("deck_len", 0.0))
	var t0: Array = []
	var t1: Array = []
	for b in bands:
		t0.append(_eta(c.v, d_in + float(b.x0), _weave))
		t1.append(_eta(c.v, d_in + float(b.x1), _weave) + 0.8)
	for o: Car in awake:
		if o == c:
			continue
		var tr: Dictionary = tracks[o.track]
		if o.zone >= 0:
			# Another giving way at this ramp is already going: one at a time,
			# unless it is the one just ahead on the same line.
			if str(z.group) == "" or str((tr.zones as Array)[o.zone].group) != str(z.group):
				continue
			if o.track == c.track and fposmod(o.s - c.s, float(tr_c.len)) < 45.0:
				continue
			return false
		var j := _at(tr, o.s)
		var du := float((tr.du as PackedFloat32Array)[j])
		if is_nan(du):
			continue                       # on a ramp: not on the deck
		var dd := float((tr.dd as PackedFloat32Array)[j])
		var lat := float((tr.dl as PackedFloat32Array)[j]) - dd * o.lat
		for k in bands.size():
			var b: Dictionary = bands[k]
			if absf(lat - float(b.lat)) > float(b.half_w) + 1.2:
				continue                   # on the deck's other half
			var off := du - float(b.u)
			if deck_len > 0.0:
				off = fposmod(off + deck_len * 0.5, deck_len) - deck_len * 0.5
			var half_u := float(b.half_u)
			if absf(off) < half_u:
				if o.waiting and o.id > c.id:
					continue
				return false               # in it
			var room := absf(off) - half_u
			if off * dd >= 0.0:
				# Past it. Going its way and slower, it would be run into.
				if bool(b.same) and room < 14.0 + maxf(0.0, _weave - o.v) * float(t1[k]):
					return false
				continue
			if bool(b.same):
				if room < maxf(0.0, o.v - _weave) * float(t1[k]) + 10.0:
					return false           # coming up behind, and on it before it is up to speed
			else:
				var ov := maxf(o.v, 2.0)
				if room / ov < float(t1[k]) and (absf(off) + half_u) / ov > float(t0[k]) - 0.8:
					return false           # oncoming, and there while it is across
	for e in others:
		if (e[0] as Vector3).distance_to(z.at) < float(z.r):
			return false
	return true
