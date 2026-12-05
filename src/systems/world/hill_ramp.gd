class_name HillRamp
extends RefCounted
## Issue #877: the lit road up a mountain town's peak. Pure geometry: a road
## `width_m` wide curling up round the peak at `grade` (rise over run), out past
## the rock's widest foot, from the sand to the top, where it comes round to the
## gate's side (+x) and runs straight in over the shelves to the town's apron as a
## level bridge. All in the peak's own frame (RockMountain's: y up from its
## mesh's origin, the top at y = `top`).
##
## Each piece is a box the way the town's ramps are: a chord of the curve, its own
## frame turned to run along +x, rising +x from `y0` to `y1` (WorldGround's rise
## boxes, so a speeder rides up it), with a kerb each side. Settlements turns them
## into ground, colliders and a look.

## The road: { segments: [{ xf (Transform3D, peak frame: +x along the road, +z in
## toward the rock), len, y0, y1, a0, a1, mouth (where the bridge turns in),
## z0 and z1 (a piece wider to one side than the road: a front ramp's hairpin) }],
## bridge:
## { x0, x1, y }, radius, start_angle, lamps: [Vector3 peak frame], path:
## [Vector3, ...] (the middle of the road from the sand to the gate, for a driver) }.
## `sand`: Callable(angle) -> the sand's height under the road at that angle.
## `top_edge`: how far out the top reaches toward +x (where the bridge starts).
static func plan(cfg: Dictionary, foot: float, top: float, top_edge: float, sand: Callable) -> Dictionary:
	var w := float(cfg.get("width_m", 10.0))
	var r := foot + float(cfg.get("out_m", 16.0)) + w * 0.5
	var grade := maxf(float(cfg.get("grade", 0.1)), 0.02)
	var seg := float(cfg.get("segment_m", 9.0))
	# Where it starts: as far back round the peak as its climb needs (the sand's
	# height there decides the climb, so twice over).
	var y0 := float(sand.call(-PI))
	var sweep := 0.0
	for _i in 2:
		sweep = (top - y0) / grade / r
		y0 = float(sand.call(-sweep))
	sweep = maxf((top - y0) / grade / r, 0.2)
	var n := maxi(2, ceili(sweep * r / seg))
	var segs: Array = []
	var path: Array = []
	var lamps: Array = []
	var lamp_m := float(cfg.get("lamp_m", 18.0))
	var next_lamp := 0.0
	var along := 0.0
	for i in n:
		var a0 := -sweep + sweep * float(i) / float(n)
		var a1 := -sweep + sweep * float(i + 1) / float(n)
		var p0 := Vector3(cos(a0) * r, lerpf(y0, top, float(i) / float(n)), sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, lerpf(y0, top, float(i + 1) / float(n)), sin(a1) * r)
		var d := Vector2(p1.x - p0.x, p1.z - p0.z)
		var mid := (p0 + p1) * 0.5
		var yaw := atan2(-d.y, d.x)
		# The last pieces, where the bridge turns in, have no kerb on their inner side.
		segs.append({ "xf": Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, 0.0, mid.z)), "len": d.length() + 0.6,
			"y0": p0.y, "y1": p1.y, "a0": a0, "a1": a1, "mouth": a1 > -PI * 0.5 and sin(a1) * r > -w * 0.5 - 0.5 })
		path.append(p0)
		while next_lamp <= along + d.length():
			var t := (next_lamp - along) / maxf(d.length(), 0.001)
			var q := p0.lerp(p1, t)
			lamps.append(q + Vector3(cos(lerpf(a0, a1, t)), 0.0, sin(lerpf(a0, a1, t))) * (w * 0.5 - 0.3))
			next_lamp += lamp_m
		along += d.length()
	var gate := Vector3(r, top, 0.0)
	path.append(gate)
	# The bridge in: level, from the road's end to just over the top's edge.
	var x0 := top_edge - 3.0
	var bx := x0 + 1.0
	while bx < r - w * 0.5:
		lamps.append(Vector3(bx, top, w * 0.5 - 0.3))
		lamps.append(Vector3(bx, top, -w * 0.5 + 0.3))
		bx += lamp_m
	path.append(Vector3(x0, top, 0.0))
	return { "segments": segs, "bridge": { "x0": x0, "x1": r + w * 0.5, "y": top, "half": w * 0.5 },
		"radius": r, "start_angle": -sweep, "width": w, "lamps": lamps, "path": path, "y0": y0 }


const DECK := 0.5                  ## a road piece's thickness (Settlements.SLAB)


## The Red Heights' front ramp (docs/planets/red_heights/PLAN.md, phase 6): a
## village's road up its peak's front face. Switchbacks: two lanes side by side
## out past the rock's foot on the gate's side (+x), legs along z climbing at
## `grade`, and at each end a hairpin: a level half-round landing, the road's
## middle `turn_m` round it and the deck filled in to its middle (no kerb on the
## inside of the bend, room to swing wide or cut in), up to a level bridge
## square into the gate.
## At the bottom of the outer lane is a level landing on the ground, where the
## valley road comes on.
## `side` 0: the stack is centred on the gate's line, and the road meets the
## landing square, in a T. `side` +1 (toward +z, the left as you come up to the
## gate) or -1: the stack stands to that side, `clear_m` off the gate's line, its
## landing next to the line; the road runs straight onto the landing from the
## other side of the line, or, with a `lift` (its tube on the line, the road at
## its door), passes the landing, and the bridge lands `side_m` off the line.
##
## Returns what plan() returns (Settlements builds both the same way), with
## bridge.z and bridge.from (the side the road comes onto the bridge from: +1 is
## from -z, as the curl does), and: foot (Vector3, the landing's middle, on the
## ground), on (the first point of `path` that is on the road: the ones before
## it are the valley road's) and enter (the first that is up the bottom leg: the
## ones before it are the turn in off the valley road), road_end and road_dir (where the valley road ends, and which way it
## leaves), legs (how many), leg (m), grade (what the legs climb at), span ([z0,
## z1]), box ([x0, x1, z0, z1], everything it stands on), piers ([[Transform3D,
## Vector3 size, kind]]: a column in the gap between the lanes every `pier_m`, a
## beam from it under every leg, arms under the hairpins from their middle, a
## kerb across the gap on each landing's straight edge, posts under the bridge).
## `reach`: how far the rock's foot comes toward +x where the stack stands.
## `floor`: Callable(x, z) -> the height of what is under that spot (the sand,
## or a shelf of the rock).
static func front(cfg: Dictionary, reach: float, top: float, top_edge: float, floor: Callable, side_of := 0, lift := false) -> Dictionary:
	var w := float(cfg.get("width_m", 10.0))
	var tr := float(cfg.get("turn_m", 10.0))
	var g := maxf(float(cfg.get("grade", 0.15)), 0.02)
	var seg := float(cfg.get("segment_m", 12.0))
	var n_turn := maxi(3, int(cfg.get("turn_pieces", 6)))
	var xa := reach + float(cfg.get("out_m", 6.0)) + w * 0.5      # the inner lane
	var xb := xa + tr * 2.0                                       # the outer lane
	var xm := xa + tr
	# Laid out as if the road came onto the bridge from -z (as the curl does), the
	# stack toward -z: z in the peak's frame is `m` * z here.
	var beside := side_of != 0
	var m := -1.0 if side_of > 0 else 1.0
	var tee := lift or not beside
	var near := float(cfg.get("clear_m", 6.0)) + tr + w * 0.5
	var side := float(cfg.get("side_m", 10.0)) if beside and lift else 0.0
	# The landing: a level square on the ground where the valley road comes on
	# (on the gate's line; beside a lift, next to the road as it passes).
	var zs := -w * 0.5 if beside else w * 0.5
	var zl := zs - w                                              # where the climb starts
	# A hand's breadth over the highest ground under it and the leg's first metres.
	var y0 := -INF
	for i in 10:
		for dx in [-w * 0.4, 0.0, w * 0.4]:
			y0 = maxf(y0, float(floor.call(xb + dx, m * (zs - float(i) * 3.0))))
	y0 += 0.12
	var climb := maxf(top - y0, 1.0)
	# How many legs (an even count: the foot in the outer lane, the top in the
	# inner one): the count whose legs come nearest `leg_m`.
	var fixed := (2.0 * near - w * 2.0 - side) if beside else -w
	var want := float(cfg.get("leg_m", 55.0))
	var legs := 2
	var leg := maxf((climb / g - fixed) / (2.0 if beside else 1.0), float(cfg.get("leg_min_m", 30.0)))
	var best := INF
	for k in range(2, 24, 2):
		var l := (climb / g - fixed) / float(k if beside else k - 1)
		if l < float(cfg.get("leg_min_m", 30.0)):
			break
		if absf(l - want) < best:
			best = absf(l - want)
			legs = k
			leg = l
	var zn := -near if beside else leg * 0.5                      # the near hairpins' middle
	var zf := zn - leg                                            # the far hairpins'
	var zb := -side                                               # the bridge
	# The middle of the road, bottom to top: runs of points, each with its grade.
	var low := minf(float(cfg.get("kerb_off_m", 0.9)) / g, (zl - zf) * 0.5)
	var runs: Array = [{ "pts": [Vector2(xb, zs), Vector2(xb, zl)], "grade": 0.0, "x": xb, "land": true },
		{ "pts": [Vector2(xb, zl)] + _line(Vector2(xb, zl - low), Vector2(xb, zf), seg), "grade": g, "x": xb }]
	for i in legs - 1:
		var far := i % 2 == 0
		var arc: Array = []
		for j in n_turn + 1:
			var t := PI * float(j) / float(n_turn)
			arc.append(Vector2(xm + tr * cos(t), zf - tr * sin(t)) if far else Vector2(xm - tr * cos(t), zn + tr * sin(t)))
		runs.append({ "pts": arc, "grade": 0.0, "turn": Vector2(xm, zf if far else zn), "far": far })
		if not far:
			runs.append({ "pts": _line(Vector2(xb, zn), Vector2(xb, zf), seg), "grade": g, "x": xb })
		elif i == legs - 2:
			# The top leg is up by the bridge's edge; its last piece, where the bridge
			# turns in, is level with it.
			runs.append({ "pts": _line(Vector2(xa, zf), Vector2(xa, zb - w * 0.5), seg), "grade": g, "x": xa })
			runs.append({ "pts": [Vector2(xa, zb - w * 0.5), Vector2(xa, zb + w * 0.5)], "grade": 0.0, "x": xa, "top": true })
		else:
			runs.append({ "pts": _line(Vector2(xa, zf), Vector2(xa, zn), seg), "grade": g, "x": xa })
	var total := 0.0
	for run in runs:
		var pts: Array = run.pts
		for j in pts.size() - 1:
			total += (pts[j] as Vector2).distance_to(pts[j + 1]) * float(run.grade)
	var scale := climb / maxf(total, 0.01)
	var segs: Array = []
	var path: Array = []
	var lamps: Array = []
	var piers: Array = []
	var lamp_m := float(cfg.get("lamp_m", 18.0))
	var arm: Array = cfg.get("arm", [1.0, 1.2])                   # a beam or an arm: deep, wide
	var decks: Array = []                                         # each leg: { x, z0, z1, y0, y1 }
	var tops := {}                                                # a hairpin's middle -> the highest arm there
	var y := y0
	# Onto the landing from the valley road: a quarter turn in off the gate's
	# line, or straight on.
	var q := w + 2.0
	if tee:
		for at in [Vector2(xb + q + 14.0, 0.0), Vector2(xb + q, 0.0), Vector2(xb + q * 0.5, -q * 0.134), Vector2(xb + q * 0.134, -q * 0.5), Vector2(xb, -q)]:
			path.append(Vector3(at.x, y0 + maxf(zl - at.y, 0.0) * g * scale if at.x <= xb + w * 0.5 else float(floor.call(at.x, at.y * m)) + 0.12, at.y * m))
	else:
		path.append(Vector3(xb, float(floor.call(xb, (zs + 14.0) * m)) + 0.12, (zs + 14.0) * m))
	for run in runs:
		var pts: Array = run.pts
		var is_turn: bool = run.has("turn")
		var y_from := y
		for j in pts.size() - 1:
			var a: Vector2 = pts[j]
			var b: Vector2 = pts[j + 1]
			var y1 := y + a.distance_to(b) * float(run.grade) * scale
			var p0 := Vector3(a.x, y, a.y * m)
			var p1 := Vector3(b.x, y1, b.y * m)
			var d := Vector2(p1.x - p0.x, p1.z - p0.z)
			var mid := (p0 + p1) * 0.5
			# Pieces butt end to end: none lies over another (RENDER_RULES 7b).
			var sg := { "xf": Transform3D(Basis(Vector3.UP, atan2(-d.y, d.x)), Vector3(mid.x, 0.0, mid.z)), "len": d.length(),
				"y0": y, "y1": y1, "mouth": false }
			# No kerbs where the valley road comes on, low over the ground; none on
			# the rock's side where the bridge turns in at the top.
			if y < y0 + float(cfg.get("kerb_off_m", 0.9)) - 0.05:
				sg["mouth"] = true
				sg["open"] = true
			elif run.has("top"):
				sg["mouth" if d.y > 0.0 else "open"] = true
			if (not tee) or (not run.has("land") and (run != runs[1] or a.y < -q - 0.5)):
				path.append(p0)
			if is_turn:
				# A hairpin is one level landing, square, as deep as the bend is wide:
				# the driver's line bends round on it (the points above), with room to
				# swing wide or cut in. A kerb on its three outer sides and one across
				# the gap between the lanes; none where the lanes come on.
				if j == 0:
					var c: Vector2 = run.turn
					var s := -1.0 if bool(run.far) else 1.0           # which way it lies from its straight edge
					var deep := tr + w * 0.5
					var kh := float(cfg.get("kerb_h", 0.8))
					var out_z := s * deep * m                         # the outer edge, from the straight one
					# (0.2 m wider each side than the lanes, so its sides and its kerbs
					# share no plane with theirs.)
					var land := { "xf": Transform3D(Basis.IDENTITY, Vector3(xm, 0.0, c.y * m)), "len": 2.0 * tr + w + 0.4,
						"y0": y, "y1": y, "z0": minf(out_z, 0.0), "z1": maxf(out_z, 0.0), "landing": true,
						"mouth": out_z < 0.0, "open": out_z > 0.0 }
					segs.append(land)
					for kx in [xa - w * 0.5, xb + w * 0.5]:
						# (Run 0.3 m back along the lane, over the end of its kerb.)
						piers.append([Transform3D(Basis.IDENTITY, Vector3(kx, y + kh * 0.5, (c.y + s * (deep - 0.7) * 0.5) * m)),
							Vector3(0.4, kh, deep - 0.1), "kerb"])
					piers.append([Transform3D(Basis.IDENTITY, Vector3(xm, y + kh * 0.5, (c.y + s * 0.2) * m)),
						Vector3(2.0 * tr - w + 0.4, kh, 0.4), "kerb"])
					# Under it: a cross beam, on an arm out from the column in the gap.
					var off := float((cfg.get("column", [2.2, 2.2]) as Array)[1]) * 0.5 + 0.3
					piers.append([Transform3D(Basis.IDENTITY, Vector3(xm, y - DECK - float(arm[0]) * 0.5, (c.y + s * deep * 0.55) * m)),
						Vector3(2.0 * tr + w - 2.0, float(arm[0]), float(arm[1])), "arm"])
					piers.append([Transform3D(Basis.IDENTITY, Vector3(xm, y - DECK - float(arm[0]) * 1.5, (c.y + s * (deep - 1.0 - off) * 0.5) * m)),
						Vector3(float(arm[1]), float(arm[0]), deep - 1.0 + off), "arm"])
					tops[c] = y - DECK - float(arm[0])
			else:
				segs.append(sg)
				if not bool(sg.get("open", false)) or not bool(sg.mouth):
					var k := ceili(d.length() / lamp_m)
					for i in k:
						lamps.append(p0.lerp(p1, (float(i) + 0.5) / float(k)) + Vector3(w * 0.5 - 0.3, 0.0, 0.0))
			y = y1
		if not is_turn:
			decks.append({ "x": float(run.x), "z0": (pts[0] as Vector2).y, "z1": (pts[-1] as Vector2).y, "y0": y_from, "y1": y })
	var gate := Vector3(xa, top, zb * m)
	path.append(gate)
	# The bridge in: level, from the inner lane to just over the top's edge.
	var x0 := top_edge - 3.0
	var bx := x0 + 1.0
	while bx < xa - w * 0.5:
		lamps.append(Vector3(bx, top, zb * m + w * 0.5 - 0.3))
		lamps.append(Vector3(bx, top, zb * m - w * 0.5 + 0.3))
		bx += lamp_m
	path.append(Vector3(x0, top, zb * m))
	# The piers. A column in the gap between the lanes at each station, as tall as
	# the highest deck it carries, and a beam from it under every leg there.
	var col: Array = cfg.get("column", [2.2, 2.2])
	var stations := maxi(1, ceili(leg / maxf(float(cfg.get("pier_m", 20.0)), 4.0)))
	var reach_b := tr + w * 0.5 - 1.0
	var off_m := float(col[1]) * 0.5 + 0.3
	for i in stations + 1:
		# (The columns by the hairpins stand in the gap, just off the landings.)
		var z := zf + off_m if i == 0 else (zn - off_m if i == stations else zf + leg * float(i) / float(stations))
		var c := Vector2(xm, zf if i == 0 else (zn if i == stations else z))
		var high: float = tops.get(c, -INF)
		for dk in decks:
			if z < minf(dk.z0, dk.z1) - 0.1 or z > maxf(dk.z0, dk.z1) + 0.1:
				continue
			var t := (z - float(dk.z0)) / (float(dk.z1) - float(dk.z0))
			var by := lerpf(dk.y0, dk.y1, t) - DECK - float(arm[0]) * 0.5
			if by - float(arm[0]) * 0.5 < float(floor.call(float(dk.x), z * m)) + 0.5:
				continue                   # on the ground there
			var sgn := -1.0 if float(dk.x) < xm else 1.0
			piers.append([Transform3D(Basis.IDENTITY, Vector3(xm + sgn * reach_b * 0.5, by, z * m)), Vector3(reach_b, float(arm[0]), float(arm[1])), "beam"])
			high = maxf(high, by + float(arm[0]) * 0.5)
		var base := float(floor.call(xm, z * m)) - 1.0
		if high > base + 1.0:
			# (Its head stands over its highest beam: their tops are not one plane.)
			high += 0.12
			piers.append([Transform3D(Basis.IDENTITY, Vector3(xm, (high + base) * 0.5, z * m)), Vector3(float(col[0]), high - base, float(col[1])), "column"])
	# Posts under the bridge: on the sand at the rock's foot, then on its shelves.
	var post: Array = cfg.get("post", [1.4, 2.2])
	var px := xa - w * 0.5 - 1.0
	while px > x0 + 2.0:
		var base := float(floor.call(px, zb * m)) - 1.0
		if top - DECK - base > 2.0:
			piers.append([Transform3D(Basis.IDENTITY, Vector3(px, (top - DECK + base) * 0.5, zb * m)), Vector3(float(post[0]), top - DECK - base, float(post[1])), "post"])
		px -= float(cfg.get("pier_m", 20.0))
	var z_far := (zf - tr - w * 0.5) * m
	var z_near := (maxf(zb + w * 0.5, zs) if beside else zn + tr + w * 0.5) * m
	var z_lo := minf(z_far, z_near)
	var z_hi := maxf(z_far, z_near)
	# A kerb across the lane's end, past the bridge.
	var kh_top := float(cfg.get("kerb_h", 0.8))
	piers.append([Transform3D(Basis.IDENTITY, Vector3(xa - 0.2, top + kh_top * 0.5, (zb + w * 0.5 - 0.2) * m)), Vector3(w - 0.4, kh_top, 0.4), "kerb"])
	# (The bridge stops at the lane's edge: the lane's last piece is the ground
	# from there, and no kerb crosses the bridge's end, `open_end`.)
	return { "segments": segs, "bridge": { "x0": x0, "x1": xa - w * 0.5, "y": top, "half": w * 0.5, "z": zb * m, "from": m, "open_end": true },
		"radius": xa, "start_angle": 0.0, "width": w, "lamps": lamps, "path": path, "y0": y0,
		"foot": Vector3(xb, y0, (zs - w * 0.5) * m), "legs": legs, "leg": leg, "grade": g * scale, "span": [z_lo, z_hi],
		"on": 3 if tee else 1, "enter": 5 if tee else 1, "road_end": Vector3(xb + w * 0.5 + 1.0, 0.0, 0.0) if tee else Vector3(xb, 0.0, (zs + 1.0) * m),
		"road_dir": Vector3.RIGHT if tee else Vector3(0.0, 0.0, m),
		"box": [xa - w * 0.5, xb + w * 0.5 + (w * 0.5 + 5.0 if tee else 0.0), z_lo, z_hi], "piers": piers }


## Points along a straight line from `a` to `b`, no two more than `step` apart.
static func _line(a: Vector2, b: Vector2, step: float) -> Array:
	var n := maxi(1, ceili(a.distance_to(b) / maxf(step, 1.0)))
	var out: Array = []
	for i in n + 1:
		out.append(a.lerp(b, float(i) / float(n)))
	return out


## A piece's slab collider: its centre and basis in the piece's own frame (rising
## +x from y0 to y1), `thick` deep under its top face.
static func slab(len: float, y0: float, y1: float, thick := 0.5) -> Transform3D:
	var angle := atan2(y1 - y0, len)
	var basis := Basis(Vector3(0, 0, 1), angle)
	return Transform3D(basis, Vector3(0.0, (y0 + y1) * 0.5, 0.0) - basis.y * (thick * 0.5))
