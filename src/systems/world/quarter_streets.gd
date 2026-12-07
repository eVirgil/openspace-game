extends RefCounted
## The streets of a quarter round a walled town (HeightsCity.quarter), as a plan
## for what lives on them: nothing here draws or builds. The quarter is rows of
## homes at set distances from the town's wall, so its streets are known from
## the same numbers (content/look/heights_city.json `quarter`):
##
##   - the wall street, between the wall and the first row;
##   - a lane after every pair of rows (the pair stands back to back);
##   - an avenue from each of the wall's gates straight out to the rim.
##
## `squares`: the small squares cleared out of the rows (a centre's quarter
## `life.squares` in the heights file), each where a pair of rows would stand,
## open to the street inside it and the lane outside it. Heights.quarter_of
## adds them to the quarter's `clear`, so no home is built on one.
##
## `plan`: the straight stretches of every street that are on the top (inside
## the rim's walk, off the apron and what the roads in the air keep), and the
## slots on them: where a walker strolls and where a speeder is parked. Every
## pick is a hash of the slot, so the same quarter has the same people on the
## same streets every visit. QuarterLife (quarter_life.gd) puts them there.
##
## All in the rock's frame, as the quarter is: Vector2(x, z) on the top.

const City := preload("res://src/systems/world/heights_city.gd")

const SIDES := ["north", "east", "south", "west"]
const STEP_M := 2.0            ## how fine a street is checked against the rim and what is kept clear
const MIN_STRETCH_M := 18.0


## The wall's four sides going round, as HeightsCity.quarter walks them:
## { id, from, along, len, out }.
static func sides(rect: Rect2) -> Array:
	var x0 := rect.position.x
	var x1 := rect.end.x
	var z0 := rect.position.y
	var z1 := rect.end.y
	return [
		{ "id": "north", "from": Vector2(x0, z0), "along": Vector2.RIGHT, "len": x1 - x0, "out": Vector2.UP },
		{ "id": "east", "from": Vector2(x1, z0), "along": Vector2.DOWN, "len": z1 - z0, "out": Vector2.RIGHT },
		{ "id": "south", "from": Vector2(x1, z1), "along": Vector2.LEFT, "len": x1 - x0, "out": Vector2.DOWN },
		{ "id": "west", "from": Vector2(x0, z1), "along": Vector2.UP, "len": z1 - z0, "out": Vector2.LEFT }]


## The rows out from the wall: { bands: [[from, to]] (a pair of rows, back to
## back), lanes: [[middle, width]] (lanes[0] is the wall street, lanes[i] the
## lane inside bands[i]) }, out to `reach` metres from the wall.
static func rings(seed: int, reach: float) -> Dictionary:
	var qd: Dictionary = City.data().quarter
	var dmax := float(qd.depth[1])
	var street := float(qd.wall_street_m)
	var out := { "bands": [], "lanes": [[street * 0.5, street]] }
	var off := street
	var row := 0
	while off + dmax * 2.0 + float(qd.back_m) < reach:
		var to := off + dmax * 2.0 + float(qd.back_m)
		(out.bands as Array).append([off, to])
		var lane := lerpf(float(qd.lane_m[0]), float(qd.lane_m[1]), City._h(seed, row + 1, 73))
		(out.lanes as Array).append([to + lane * 0.5, lane])
		off = to + lane
		row += 2
	return out


## How far the rim reaches from the wall at its farthest (HeightsCity.quarter's).
static func reach_of(q: Dictionary) -> float:
	var tier: Dictionary = q.tier
	var c: Vector2 = q.centre
	var far := 0.0
	for i in 96:
		var a := TAU * float(i) / 96.0
		far = maxf(far, City._rect_dist(q.rect, c + Vector2.from_angle(a) * RockMountain.wall(tier, a, float(tier.top))))
	return far


## Whether `p` is on the top, `margin` inside the rim's walk.
static func on_top(q: Dictionary, p: Vector2, margin := 0.0) -> bool:
	var qd: Dictionary = City.data().quarter
	var tier: Dictionary = q.tier
	var pc: Vector2 = p - (q.centre as Vector2)
	return pc.length() + float(qd.edge_m) + float(qd.terrace.inset_m) + margin < RockMountain.wall(tier, pc.angle(), float(tier.top))


## The squares of a quarter's `life` block: { id, kind, side, ring, rect (what
## no home stands in), at (the middle of its inner edge), out, along, depth,
## width, cfg (its entry) }. `at_m` is where its middle is along its side of
## the wall (the top's x on the north and south sides, its z on the east and
## west), `ring` which pair of rows it takes the place of (0: on the wall
## street), `rings` how many pairs deep it is (1).
static func squares(life: Dictionary, rect: Rect2, seed: int) -> Array:
	var out: Array = []
	var list: Array = life.get("squares", [])
	if list.is_empty():
		return out
	var rg := rings(seed, 400.0)
	var by_id := {}
	for sd in sides(rect):
		by_id[str(sd.id)] = sd
	for s in list:
		var sd: Dictionary = by_id.get(str(s.get("side", "")), {})
		var ring := int(s.get("ring", 0))
		if sd.is_empty() or ring >= (rg.bands as Array).size():
			continue
		var band: Array = rg.bands[ring]
		var outw: Vector2 = sd.out
		var along: Vector2 = sd.along
		var width := float(s.get("width_m", 20.0))
		# The side's own coordinate: x on the north and south, z on the east and west.
		var axis := along.abs()
		var from: Vector2 = sd.from
		var mid := from + along * (float(s.get("at_m", 0.0)) - from.dot(axis)) * along.dot(axis)
		var at := mid + outw * float(band[0])
		# `rings`: how many pairs of rows deep (a landing field takes two, and the
		# lane between them).
		var last := mini(ring + maxi(int(s.get("rings", 1)), 1) - 1, (rg.bands as Array).size() - 1)
		var depth := float(rg.bands[last][1]) - float(band[0])
		var a := at - along * width * 0.5
		var b := at + along * width * 0.5 + outw * depth
		out.append({ "id": str(s.id), "kind": str(s.get("kind", "market")), "side": str(sd.id), "ring": ring,
			"rect": Rect2(minf(a.x, b.x), minf(a.y, b.y), absf(b.x - a.x), absf(b.y - a.y)),
			"at": at, "out": outw, "along": along, "depth": depth, "width": width, "cfg": s })
	return out


## A landing field's pads' middles (a square of kind `landing`, its `pads`), in
## the top's frame: along its width, half its depth out.
static func pads(sq: Dictionary) -> Array:
	var n := maxi(1, int((sq.cfg as Dictionary).get("pads", 3)))
	var step := float(sq.width) / float(n)
	var out: Array = []
	for i in n:
		out.append((sq.at as Vector2) + (sq.out as Vector2) * float(sq.depth) * 0.5
			+ (sq.along as Vector2) * (step * (float(i) + 0.5) - float(sq.width) * 0.5))
	return out


## Whether `p` is somewhere a street can run or a thing can stand: on the top,
## off the cleared rects (grown by `grow`) and off what `keep` keeps (the piers
## and decks of the roads in the air, the road down).
static func free_at(q: Dictionary, p: Vector2, keep, grow := 1.0, margin := 1.0) -> bool:
	if not on_top(q, p, margin):
		return false
	for cr in q.clear:
		if (cr as Rect2).grow(grow).has_point(p):
			return false
	return not City.in_keep(keep, p, 0.0, Vector2.ONE * maxf(grow, 0.6), float(q.y) + 2.0)


## The runs of the line a -> b that are free (free_at), each at least
## MIN_STRETCH_M: [[from, to]] in metres along it.
static func _runs(q: Dictionary, a: Vector2, b: Vector2, keep, grow: float) -> Array:
	var out: Array = []
	var length := a.distance_to(b)
	if length < 0.01:
		return out
	var dir := (b - a) / length
	var start := -1.0
	var s := 0.0
	while s <= length + 0.001:
		var ok := free_at(q, a + dir * s, keep, grow)
		if ok and start < 0.0:
			start = s
		if (not ok or s + STEP_M > length) and start >= 0.0:
			var end := s if ok else s - STEP_M
			if end - start >= MIN_STRETCH_M:
				out.append([start, end])
			start = -1.0
		s += STEP_M
	return out


## The plan: { rings, squares, stretches: [{ id, kind ("wall", "lane",
## "avenue"), ring, side, a, b, w }], walkers: [{ id, soldier, pts: [Vector2] }],
## parked: [{ id, at, dir, model, paint }] }; a walker and a parked speeder also
## carry the street they are on (a, b, w: QuarterLife builds what you can see
## down the street you stand in before what the homes hide). `life`: the quarter's `life`
## block (`walkers`, `parked`); `keep`: the centre's keep (Heights.keep_out, or
## its bins).
static func plan(q: Dictionary, seed: int, life: Dictionary, keep = []) -> Dictionary:
	var qd: Dictionary = City.data().quarter
	var rect: Rect2 = q.rect
	var rg := rings(seed, reach_of(q))
	var sq: Array = q.get("squares", squares(life, rect, seed))
	var out := { "rings": rg, "squares": sq, "stretches": [], "walkers": [], "parked": [] }
	var sds := sides(rect)
	# The gates of each side, as metres along it.
	var gates_of := {}
	for sd in sds:
		gates_of[str(sd.id)] = []
	for g in q.gates:
		for sd in sds:
			if (g[1] as Vector2).is_equal_approx(sd.out):
				(gates_of[str(sd.id)] as Array).append(((g[0] as Vector2) - (sd.from as Vector2)).dot(sd.along))
	# The straight of every ring along every side.
	var lanes: Array = rg.lanes
	for i in lanes.size():
		for sd in sds:
			var a: Vector2 = (sd.from as Vector2) + (sd.out as Vector2) * float(lanes[i][0])
			var b: Vector2 = a + (sd.along as Vector2) * float(sd.len)
			for r in _runs(q, a, b, keep, 1.0):
				(out.stretches as Array).append({ "id": "%s_%d_%d" % [sd.id, i, int(r[0])], "kind": "wall" if i == 0 else "lane",
					"ring": i, "side": str(sd.id), "a": a + (sd.along as Vector2) * float(r[0]), "b": a + (sd.along as Vector2) * float(r[1]),
					"w": float(lanes[i][1]) })
	# The avenues, from just outside each gate to the rim.
	var gi := 0
	for g in q.gates:
		var gd: Vector2 = g[1]
		# From 1 m outside the wall's face (a gate's marker stands in the gateway).
		var face := maxf(rect.position.dot(gd), rect.end.dot(gd))
		var from: Vector2 = (g[0] as Vector2) + gd * (face - (g[0] as Vector2).dot(gd) + 1.0)
		var far: Vector2 = from + gd * 400.0
		# Its first run only: past a break it is something else's (the road down's bridge).
		for r in _runs(q, from, far, keep, 1.0).slice(0, 1):
			(out.stretches as Array).append({ "id": "avenue_%d" % gi, "kind": "avenue", "ring": -1, "gate": gi,
				"side": "", "a": from + gd * float(r[0]), "b": from + gd * float(r[1]), "w": float(qd.avenue_m) })
		gi += 1
	_walkers(out, life.get("walkers", {}), seed)
	_parked(out, q, life.get("parked", {}), seed, keep, sds, gates_of)
	return out


## A walker a slot along every stretch: there and back along a piece of it, a
## little off its middle line so two do not meet nose to nose; some turn up or
## down an avenue the stretch crosses.
static func _walkers(out: Dictionary, wc: Dictionary, seed: int) -> void:
	if wc.is_empty():
		return
	var every_of = wc.get("every_m", 45.0)          # one number, or one a kind of street
	var stroll: Array = wc.get("stroll_m", [35.0, 80.0])
	var who: Array = wc.get("soldiers", [])
	var turn := float(wc.get("turn_share", 0.3))
	var avenues: Array = (out.stretches as Array).filter(func(s): return str(s.kind) == "avenue")
	var k := 0
	for st in out.stretches:
		var a: Vector2 = st.a
		var b: Vector2 = st.b
		var length := a.distance_to(b)
		var dir := (b - a) / length
		var side := dir.orthogonal()
		var every := maxf(float(every_of.get(str(st.kind), 45.0)) if every_of is Dictionary else float(every_of), 8.0)
		var s := City._h(seed, k, 81) * every
		k += 1
		var n := 0
		while s < length - 12.0:
			var id := "%s_w%d" % [st.id, n]
			var hk := absi(hash(id))
			var go := lerpf(float(stroll[0]), float(stroll[1]), City._h(hk, 0, 82))
			var e := minf(s + go, length)
			var off := side * (City._h(hk, 1, 82) - 0.5) * maxf(float(st.w) - 2.0, 0.0) * 0.8
			var pts: Array = [a + dir * s + off, a + dir * e + off]
			# The far end by an avenue: on to it, a turn along it and back.
			if City._h(hk, 2, 82) < turn and str(st.kind) != "avenue":
				for av in avenues:
					var ad: Vector2 = ((av.b as Vector2) - (av.a as Vector2)).normalized()
					if absf(ad.dot(dir)) > 0.01:
						continue
					# Where the avenue's middle crosses the stretch, a little to one side of it.
					var sc := ((av.a as Vector2) - a).dot(dir) + (City._h(hk, 6, 82) - 0.5) * 4.0
					var p1: Vector2 = a + dir * sc + off
					var t := (p1 - (av.a as Vector2)).dot(ad)
					var al := (av.a as Vector2).distance_to(av.b)
					if absf(sc - e) > 22.0 or sc < 2.0 or sc > length - 2.0 or sc - s < 10.0 or t < 2.0 or t > al - 2.0:
						continue
					var sgn := 1.0 if City._h(hk, 3, 82) < 0.5 else -1.0
					var t2 := clampf(t + sgn * lerpf(18.0, 40.0, City._h(hk, 4, 82)), 1.0, al - 1.0)
					if absf(t2 - t) < 10.0:
						continue
					pts = [pts[0], p1, p1 + ad * (t2 - t), p1]
					break
			if (pts[0] as Vector2).distance_to(pts[1]) >= 10.0:
				(out.walkers as Array).append({ "id": id, "soldier": str(who[hk % who.size()]) if not who.is_empty() else "", "pts": pts,
					"a": a, "b": b, "w": float(st.w) })
			s += every * lerpf(0.7, 1.3, City._h(hk, 5, 82))
			n += 1


## A parked speeder a slot along the wall street (by the homes' doors, off the
## gates and the squares' fronts) and up the avenues (by a pair of rows' end
## walls, not across a lane's mouth); `share` of the slots have one.
static func _parked(out: Dictionary, q: Dictionary, pc: Dictionary, seed: int, keep, sds: Array, gates_of: Dictionary) -> void:
	if pc.is_empty():
		return
	var qd: Dictionary = City.data().quarter
	var every := maxf(float(pc.get("every_m", 30.0)), 8.0)
	var share := float(pc.get("share", 0.5))
	var half_w := float(pc.get("half_width_m", 1.3))
	var models: Array = pc.get("models", [])
	if models.is_empty():
		return
	var sum := 0.0
	for m in models:
		sum += float(m.get("weight", 1.0))
	var add := func(id: String, at: Vector2, dir: Vector2, a: Vector2, b: Vector2, w: float) -> void:
		var hk := absi(hash(id))
		if City._h(hk, 0, 91) >= share or not free_at(q, at, keep, 4.0, 3.0):
			return
		for s in out.squares:
			if (s.rect as Rect2).grow(3.0).has_point(at):
				return
		var pick := City._h(hk, 1, 91) * sum
		var model: Dictionary = models[0]
		for m in models:
			pick -= float(m.get("weight", 1.0))
			if pick < 0.0:
				model = m
				break
		var paints: Array = model.get("paints", [""])
		(out.parked as Array).append({ "id": id, "at": at, "dir": dir if City._h(hk, 2, 91) < 0.5 else -dir,
			"model": str(model.id), "paint": str(paints[hk % paints.size()]), "a": a, "b": b, "w": w })
	var street := float(qd.wall_street_m)
	var gate_keep := float(qd.avenue_m) * 0.5 + 5.0
	for sd in sds:
		var s := City._h(seed, SIDES.find(str(sd.id)), 92) * every
		var n := 0
		while s < float(sd.len):
			var by_gate := false
			for gs in gates_of[str(sd.id)]:
				by_gate = by_gate or absf(s - float(gs)) < gate_keep
			if not by_gate:
				var mid: Vector2 = (sd.from as Vector2) + (sd.out as Vector2) * street * 0.5
				add.call("park_%s_%d" % [sd.id, n], (sd.from as Vector2) + (sd.along as Vector2) * s + (sd.out as Vector2) * (street - half_w - 0.3), sd.along,
					mid, mid + (sd.along as Vector2) * float(sd.len), street)
			s += every
			n += 1
	var ave := float(qd.avenue_m) * 0.5
	for av in out.stretches:
		if str(av.kind) != "avenue":
			continue
		var ad: Vector2 = ((av.b as Vector2) - (av.a as Vector2)).normalized()
		var al := (av.a as Vector2).distance_to(av.b)
		var bi := 0
		for band in out.rings.bands:
			# av.a is 1 m outside the wall: a band's middle, as metres along the avenue.
			var t := (float(band[0]) + float(band[1])) * 0.5 - City._rect_dist(q.rect, av.a)
			bi += 1
			if t < 3.0 or t > al - 3.0:
				continue
			var id := "park_%s_%d" % [av.id, bi]
			var sgn := 1.0 if City._h(absi(hash(id)), 3, 91) < 0.5 else -1.0
			add.call(id, (av.a as Vector2) + ad * t + ad.orthogonal() * sgn * (ave - half_w - 0.3), ad, av.a, av.b, ave * 2.0)
