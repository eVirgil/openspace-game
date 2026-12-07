extends RefCounted
## The lines traffic drives on a planet's skyway (Heights.skyway_of's `sky`),
## from the deck's middle line, its merge ramps' lines and the planet's
## `skyway_traffic` numbers. Pure: no nodes, the same lines every time.
##
## Traffic keeps right on the deck: two halves, a direction each, with a cruise
## lane `lane_m` from its middle and a passing lane `pass_m` nearer it. A ramp is
## one lane both ways, `ramp_lane_m` each side of its middle, and on a ramp what
## goes up keeps to the deck's side: what comes off the deck then never has to
## cross what is coming on inside the ramp's own lane. A ramp's lane runs beside
## the deck one way only, so it is an exit for the traffic going that way and an
## entry for the traffic going the other; whichever of the two is on the deck's
## far half has to cross the near one. It waits for its gap in its own passing
## lane (going off) or in the ramp's lane (coming on), and coming on it lands in
## its passing lane and pulls over to cruise when that is clear.
##
## A circuit is a closed line, so what drives it drives for ever:
##   ring     once round the deck, `dir` 1 the way its points run, -1 against
##   shuttle  up one ramp, along the deck, down the other, round at its foot and
##            back (`ramps`: two ids; one must be an exit for the way the other
##            is an entry)
##
## plan() gives a track a circuit: { id, count, n, step, len, pts (the ground
## under its line, a point every `step` m), tans, ups, rights (the right of the
## way it goes), turn (how it bends, radians a metre, + to the left), lim (the
## most it may do there, m/s, already eased down toward what is ahead), kind
## (DECK, RAMP, TURN or WEAVE a point), pass (1 where the passing lane may be
## used), du, dl, dd (on the deck: how far round the deck's own line, how far
## left of its middle, which way it goes; du NAN off it), zones: [{ enter,
## leave (m along it), group (the ramp), bands: [{ u, half_u, lat, half_w (a
## stretch of one half of the deck, in du and dl), x0, x1 (it is in that stretch
## from x0 to x1 m past enter), same (that half goes its way: a merge; else it
## is crossing oncoming) }], deck_len, at, r }] }.

const STEP_M := 1.5
const DECK := 0
const RAMP := 1
const TURN := 2
const WEAVE := 3


## A line through `pts` (Catmull-Rom), a point every `step` m or so.
static func smooth(pts: PackedVector3Array, closed: bool, step := 3.0) -> PackedVector3Array:
	var n := pts.size()
	var out := PackedVector3Array()
	if n < 2:
		return pts
	for i in (n if closed else n - 1):
		var p0 := pts[posmod(i - 1, n)] if closed else pts[maxi(i - 1, 0)]
		var p1 := pts[i]
		var p2 := pts[(i + 1) % n]
		var p3 := pts[(i + 2) % n] if closed else pts[mini(i + 2, n - 1)]
		var k := maxi(1, roundi(p1.distance_to(p2) / step))
		for j in k:
			out.append(p1.cubic_interpolate(p2, p0, p3, float(j) / float(k)))
	if not closed:
		out.append(pts[n - 1])
	return out


## `pts` as a line to measure along: { p, u (how far along each point is), len, closed }.
static func line(pts: PackedVector3Array, closed: bool) -> Dictionary:
	var u := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		u.append(u[i - 1] + pts[i - 1].distance_to(pts[i]))
	var total := u[u.size() - 1] + (pts[pts.size() - 1].distance_to(pts[0]) if closed else 0.0)
	return { "p": pts, "u": u, "len": total, "closed": closed }


## Where `ln` is `u` m along, and which way it runs there: [point, tangent].
static func at(ln: Dictionary, u: float) -> Array:
	var p: PackedVector3Array = ln.p
	var us: PackedFloat32Array = ln.u
	var n := p.size()
	var total := float(ln.len)
	u = fposmod(u, total) if bool(ln.closed) else clampf(u, 0.0, total)
	var i := clampi(us.bsearch(u, false) - 1, 0, n - 1 if bool(ln.closed) else n - 2)
	var a := p[i]
	var b := p[(i + 1) % n]
	var seg := (total if i == n - 1 else us[i + 1]) - us[i]
	return [a.lerp(b, clampf((u - us[i]) / maxf(seg, 0.001), 0.0, 1.0)), (b - a).normalized()]


## How far along `ln` its point nearest `q` is.
static func nearest(ln: Dictionary, q: Vector3) -> float:
	var p: PackedVector3Array = ln.p
	var best := 0
	var d := INF
	for i in p.size():
		var e := p[i].distance_squared_to(q)
		if e < d:
			d = e
			best = i
	return float((ln.u as PackedFloat32Array)[best])


## The deck `u` m round: [point, tangent, up, left of the way its points run].
static func _frame(deck: Dictionary, sp: PlanetSphere, u: float) -> Array:
	var f := at(deck, u)
	var up := sp.up_at(f[0])
	return [f[0], f[1], up, up.cross(f[1]).normalized()]


## A lateral place `x` m into a run: `from`, then each of `moves` ([x0, x1, to])
## eased in turn.
static func _lat(x: float, from: float, moves: Array) -> float:
	var v := from
	for m in moves:
		if x <= float(m[0]):
			break
		v = lerpf(v, float(m[2]), smoothstep(float(m[0]), float(m[1]), x))
	return v


## What a ramp is to the deck: { id, ln (its own line, from beside the deck down
## to the end of its run out), u0 (the deck beside its first point), d (the way
## along the deck its lane runs: the traffic it is an exit for), lane (how long
## it runs beside the deck), side (1 left of the deck's points, -1 right), rho
## (its middle from the deck's), mid (the middle of that lane, on the deck) }.
static func ramp_of(deck: Dictionary, sp: PlanetSphere, sky: Dictionary, r: Dictionary) -> Dictionary:
	var path: PackedVector3Array = r.path
	var reach := float(sky.width) * 0.5 + float(sky.ramp_width) * 0.5 + 1.5
	var beside := 0
	for p in path:
		if (at(deck, nearest(deck, p))[0] as Vector3).distance_to(p) > reach:
			break
		beside += 1
	beside = maxi(beside, 2)
	var ln := line(smooth(path, false), false)
	var u0 := nearest(deck, path[0])
	var u4 := nearest(deck, path[beside - 1])
	var total := float(deck.len)
	var run := fposmod(u4 - u0 + total * 0.5, total) - total * 0.5
	var f := _frame(deck, sp, u0)
	var off := (path[0] - (f[0] as Vector3)).dot(f[3])
	return { "id": str(r.id), "ln": ln, "u0": u0, "d": 1 if run >= 0.0 else -1, "lane": absf(run), "side": 1 if off >= 0.0 else -1,
		"rho": absf(off), "mid": _frame(deck, sp, u0 + run * 0.5)[0], "half": float(sky.get("ramp_width", 9.0)) * 0.5 }


## The tracks of `cfg.circuits` on `sky` ([] with no skyway or no numbers).
static func plan(sky: Dictionary, sp: PlanetSphere, cfg: Dictionary) -> Array:
	if sky.is_empty() or cfg.is_empty() or sp == null or (sky.get("path", PackedVector3Array()) as PackedVector3Array).size() < 3:
		return []
	var deck := line(smooth(sky.path, true), true)
	deck["half"] = float(sky.get("width", 16.0)) * 0.5
	var ramps := {}
	for r in sky.get("ramps", []):
		ramps[str(r.id)] = ramp_of(deck, sp, sky, r)
	var out: Array = []
	for c in cfg.get("circuits", []):
		var raw: Array = []                # [point, kind, du, dl, dd, m (right of its road's middle), half its road's width]
		var zones: Array = []              # enter and leave as places in raw
		match str(c.get("kind", "ring")):
			"ring":
				var d := 1 if int(c.get("dir", 1)) >= 0 else -1
				_deck_run(raw, deck, sp, 0.0, float(deck.len), d, -float(d) * float(cfg.get("lane_m", 5.4)), [], [])
			"shuttle":
				var ids: Array = c.get("ramps", [])
				if ids.size() != 2 or not ramps.has(str(ids[0])) or not ramps.has(str(ids[1])):
					continue
				var a: Dictionary = ramps[str(ids[0])]
				var b: Dictionary = ramps[str(ids[1])]
				if int(a.d) == int(b.d):
					continue               # both exits for the same way: nothing comes back
				_trip(raw, zones, deck, sp, cfg, a, b)
				_trip(raw, zones, deck, sp, cfg, b, a)
		if raw.size() < 8:
			continue
		var t := _track(raw, zones, sp, cfg, ramps.values())
		t["id"] = str(c.get("id", "circuit_%d" % out.size()))
		t["count"] = int(c.get("count", 0))
		out.append(t)
	return out


## `dist` m of deck from `u_from`, going `d`, into raw: `lat` m left of its
## middle, then `moves`; `kinds`: [x0, x1, kind] where it is not plain deck.
## Gives [where in raw it starts, how many points].
static func _deck_run(raw: Array, deck: Dictionary, sp: PlanetSphere, u_from: float, dist: float, d: int, lat: float,
		moves: Array, kinds: Array) -> Array:
	var k := maxi(1, ceili(dist / STEP_M))
	var first := raw.size()
	var total := float(deck.len)
	for i in k:
		var x := dist * float(i) / float(k)
		var u := fposmod(u_from + float(d) * x, total)
		var f := _frame(deck, sp, u)
		var l := _lat(x, lat, moves)
		var kind := DECK
		for kd in kinds:
			if x >= float(kd[0]) and x < float(kd[1]):
				kind = int(kd[2])
		raw.append([(f[0] as Vector3) + (f[3] as Vector3) * l, kind, u, l, d, -float(d) * l, float(deck.get("half", 8.0))])
	return [first, k]


## A ramp's own line from `v_from` to `v_to` m along it into raw: `lat` m to the
## right of the way down, then `moves`.
static func _ramp_run(raw: Array, sp: PlanetSphere, r: Dictionary, v_from: float, v_to: float, lat: float, moves: Array) -> void:
	var dist := absf(v_to - v_from)
	var k := maxi(1, ceili(dist / STEP_M))
	for i in k:
		var x := dist * float(i) / float(k)
		var f := at(r.ln, lerpf(v_from, v_to, float(i) / float(k)))
		var right := (f[1] as Vector3).cross(sp.up_at(f[0])).normalized()
		var l := _lat(x, lat, moves)
		raw.append([(f[0] as Vector3) + right * l, RAMP, NAN, 0.0, 0, l if v_to >= v_from else -l, float(r.get("half", 4.5))])


## Up ramp `x` from its foot, onto the deck, along it to ramp `y`, down that and
## round at its foot: half a shuttle.
static func _trip(raw: Array, zones: Array, deck: Dictionary, sp: PlanetSphere, cfg: Dictionary, x: Dictionary, y: Dictionary) -> void:
	var c := float(cfg.get("lane_m", 5.4))
	var q := float(cfg.get("ramp_lane_m", 2.2))
	var p := float(cfg.get("pass_m", 2.0))
	var rt := float(cfg.get("turn_radius_m", 4.2))
	var total := float(deck.len)
	var d := -int(x.d)                     # the way it goes on the deck
	# Up x: from where its turn ended to just short of the deck's own frame.
	var xs := float(x.lane) - 3.0          # where the two frames change over, m from the lane's first point
	var x_turn := float((x.ln as Dictionary).len) - rt - 1.5
	var hx := -float(int(x.side) * int(x.d))   # 1: on this ramp the way down keeps right; -1: left
	_ramp_run(raw, sp, x, x_turn, xs, -hx * rt, [[0.0, 10.0, -hx * q]])
	# Onto the deck. Its own half is the near one (a merge) or the far one (a crossing).
	var u_start := float(x.u0) + float(x.d) * xs
	var from_lat := float(x.side) * (float(x.rho) - q)
	var near_x := -d == int(x.side)
	var in_end := minf(33.0 if near_x else 30.0, xs - 4.0)
	# Off it at y, changing over 34 m into y's lane.
	var ys := minf(34.0, float(y.lane) - 6.0)
	var dist := fposmod(float(d) * ((float(y.u0) + float(y.d) * ys) - u_start), total)
	var yw := dist - ys                    # x of y's lane's first point
	var to_lat := float(y.side) * (float(y.rho) + q)
	var near_y := -d == int(y.side)
	var own := -float(d) * c               # its cruise lane
	var inner := -float(d) * p             # its passing lane: where it waits to cross, and where it lands having crossed
	var moves: Array = []
	var kinds: Array = []
	if near_x:
		moves.append([3.0, in_end, own])
		kinds.append([0.0, in_end + 5.0, WEAVE])
	else:
		moves.append([3.0, in_end, inner])
		moves.append([in_end + 45.0, in_end + 85.0, own])
		kinds.append([0.0, in_end + 90.0, WEAVE])
	if near_y:
		moves.append([yw + 2.0, yw + ys - 3.0, to_lat])
		kinds.append([yw - 30.0, dist, WEAVE])
	else:
		moves.append([yw - 95.0, yw - 60.0, inner])
		moves.append([yw - 4.0, yw + 30.0, to_lat])
		kinds.append([yw - 100.0, dist, WEAVE])
	var run := _deck_run(raw, deck, sp, u_start, dist, d, from_lat, moves, kinds)
	var place := func(at_x: float) -> int:
		return int(run[0]) + clampi(roundi(at_x / dist * float(run[1])), 0, int(run[1]) - 1)
	# A stretch of the deck `half_w` each side of `lat` that it is in from x0 to
	# x1 m into this run (`from_x`: where its zone starts).
	var band := func(x0: float, x1: float, from_x: float, lat: float, half_w: float, same: bool) -> Dictionary:
		return { "u": fposmod(u_start + float(d) * (x0 + x1) * 0.5, total), "half_u": (x1 - x0) * 0.5 + 4.0, "lat": lat, "half_w": half_w,
			"x0": x0 - from_x, "x1": x1 - from_x, "same": same }
	var zone := func(x0: float, x1: float, group: String, bands: Array) -> void:
		zones.append({ "enter": place.call(x0), "leave": place.call(x1), "group": group, "bands": bands,
			"at": _frame(deck, sp, u_start + float(d) * (x0 + x1) * 0.5)[0], "r": (x1 - x0) * 0.5 + 6.0, "deck_len": total })
	var in_len := in_end - 3.0
	if near_x:
		# Coming on to its own half: it gives way to what comes up behind there.
		zone.call(1.0, in_end, str(x.id), [band.call(3.0, in_end, 1.0, -float(d) * 4.0, 4.0, true)])
	else:
		# Coming on across the other half: it gives way to that half's oncoming,
		# lands in its own passing lane, and pulls over to cruise when that is clear.
		zone.call(1.0, in_end, str(x.id), [band.call(3.0 + in_len * 0.1, 3.0 + in_len * 0.8, 1.0, float(x.side) * 4.0, 4.0, false),
			band.call(3.0 + in_len * 0.6, in_end, 1.0, inner, 1.5, true)])
		zone.call(in_end + 43.0, in_end + 85.0, "", [band.call(in_end + 45.0, in_end + 85.0, in_end + 43.0, own, 1.6, true)])
	if not near_y:
		# Going off across the other half: over to its passing lane first, where
		# it waits for a gap in the oncoming without holding up its own lane.
		zone.call(yw - 97.0, yw - 60.0, "", [band.call(yw - 95.0, yw - 60.0, yw - 97.0, inner, 1.5, true)])
		zone.call(yw - 6.0, yw + 26.0, str(y.id), [band.call(yw - 0.6, yw + 17.8, yw - 6.0, float(y.side) * 4.0, 4.0, false)])
	# Down y, widening for the turn, and round.
	var y_turn := float((y.ln as Dictionary).len) - rt - 1.5
	var hy := -float(int(y.side) * int(y.d))
	_ramp_run(raw, sp, y, ys, y_turn, hy * q, [[y_turn - ys - 10.0, y_turn - ys, hy * rt]])
	var f := at(y.ln, y_turn)
	var up := sp.up_at(f[0])
	var right := (f[1] as Vector3).cross(up).normalized()
	var steps := maxi(6, ceili(PI * rt / (STEP_M * 0.5)))
	for i in steps:
		var a := PI * float(i) / float(steps)
		raw.append([(f[0] as Vector3) + right * (hy * rt * cos(a)) + (f[1] as Vector3) * (rt * sin(a)), TURN, NAN, 0.0, 0, NAN, 0.0])


## raw as a track: a point every STEP_M, which way it runs and bends, what it
## may do where, where it may pass.
static func _track(raw: Array, zones: Array, sp: PlanetSphere, cfg: Dictionary, ramps: Array) -> Dictionary:
	var m := raw.size()
	var cum := PackedFloat32Array([0.0])
	for i in range(1, m):
		cum.append(cum[i - 1] + (raw[i - 1][0] as Vector3).distance_to(raw[i][0]))
	var total := cum[m - 1] + (raw[m - 1][0] as Vector3).distance_to(raw[0][0])
	var n := maxi(8, roundi(total / STEP_M))
	var step := total / float(n)
	var pts := PackedVector3Array()
	var kind := PackedByteArray()
	var du := PackedFloat32Array()
	var dl := PackedFloat32Array()
	var dd := PackedFloat32Array()
	# How far it may move off its line to go round someone (issue #1100): - left,
	# + right. On plain deck inside its own half, on a ramp up to the middle line;
	# where it weaves or turns, nowhere.
	var rlo := PackedFloat32Array()
	var rhi := PackedFloat32Array()
	var wm := float(cfg.get("car_wide_m", 2.7)) * 0.5 + 0.3
	var j := 0
	for i in n:
		var s := step * float(i)
		while j < m - 1 and cum[j + 1] <= s:
			j += 1
		var a: Array = raw[j]
		var b: Array = raw[(j + 1) % m]
		var seg := (total if j == m - 1 else cum[j + 1]) - cum[j]
		pts.append((a[0] as Vector3).lerp(b[0], clampf((s - cum[j]) / maxf(seg, 0.001), 0.0, 1.0)))
		kind.append(int(a[1]))
		du.append(float(a[2]))
		dl.append(float(a[3]))
		dd.append(float(a[4]))
		var mm := float(a[5]) if a.size() > 5 else NAN
		var lo := 0.0
		var hi := 0.0
		if not is_nan(mm) and (int(a[1]) == DECK or int(a[1]) == RAMP):
			var near := wm if int(a[1]) == DECK else 0.0
			var far := float(a[6]) - wm
			var r0 := near if mm >= 0.0 else -far
			var r1 := far if mm >= 0.0 else -near
			lo = minf(0.0, r0 - mm)
			hi = maxf(0.0, r1 - mm)
		rlo.append(lo)
		rhi.append(hi)
	# The parts meet a hand's width out: one pass of a soft filter takes the kink out.
	var soft := PackedVector3Array()
	for i in n:
		soft.append((pts[posmod(i - 1, n)] + pts[i] * 2.0 + pts[(i + 1) % n]) * 0.25)
	pts = soft
	var tans := PackedVector3Array()
	var ups := PackedVector3Array()
	var rights := PackedVector3Array()
	for i in n:
		var t := (pts[(i + 1) % n] - pts[posmod(i - 1, n)]).normalized()
		var right := t.cross(sp.up_at(pts[i])).normalized()
		tans.append(t)
		rights.append(right)
		ups.append(right.cross(t).normalized())
	var sp_cfg: Dictionary = cfg.get("speed", {})
	var of_kind := [float((sp_cfg.get("deck", [15.0, 23.0]) as Array)[1]) * 1.3, float(sp_cfg.get("ramp", 10.0)),
		float(sp_cfg.get("turn", 4.0)), float(sp_cfg.get("weave", 9.0))]
	var side_g := float(cfg.get("side_accel", 6.0))
	var turn := PackedFloat32Array()
	var lim := PackedFloat32Array()
	for i in n:
		var a := tans[posmod(i - 1, n)]
		var b := tans[(i + 1) % n]
		var k := a.angle_to(b) / (2.0 * step) * signf(a.cross(b).dot(ups[i]))
		turn.append(k)
		lim.append(minf(float(of_kind[kind[i]]), sqrt(side_g / maxf(absf(k), 0.0005))))
	# It slows in time for what is ahead: twice round, so the end sees the start.
	var brake := float(cfg.get("brake", 5.0))
	for _lap in 2:
		for i in range(n - 1, -1, -1):
			lim[i] = minf(lim[i], sqrt(lim[(i + 1) % n] * lim[(i + 1) % n] + 2.0 * brake * step))
	# The passing lane: plain deck, well clear of every ramp's lane.
	var clear := float(cfg.get("pass_clear_m", 150.0))
	var pass_ok := PackedByteArray()
	for i in n:
		var ok := kind[i] == DECK
		if ok:
			for r in ramps:
				if pts[i].distance_to(r.mid) < clear + float(r.lane) * 0.5:
					ok = false
					break
		pass_ok.append(1 if ok else 0)
	var zs: Array = []
	for z in zones:
		var e: Dictionary = (z as Dictionary).duplicate()
		e.enter = cum[int(z.enter)]
		e.leave = cum[int(z.leave)]
		zs.append(e)
	zs.sort_custom(func(a, b): return float(a.enter) < float(b.enter))
	return { "n": n, "step": step, "len": total, "pts": pts, "tans": tans, "ups": ups, "rights": rights, "turn": turn, "lim": lim,
		"kind": kind, "pass": pass_ok, "du": du, "dl": dl, "dd": dd, "zones": zs, "rlo": rlo, "rhi": rhi }
