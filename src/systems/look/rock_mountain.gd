class_name RockMountain
extends RefCounted
## The big rocks on the home ball: climbable mountains of stacked rock shelves,
## a few versions reused round the planet (content/look/desert_landforms.json,
## `mountain_variants`). Each is a pile of extruded rock blocks:
##
##   tiers      jagged slabs, each smaller than the one below, so their tops are
##              shelves you can stand on (a rise of rise[0]..rise[1] m between)
##   ramps      a walkable rock ramp (no steeper than the floor limit) up the
##              wall to every shelf, the ramps spiralling round the mountain
##   scrambles  a stair of rock columns 0.45 m apart (one jump each) up to
##              every shelf on the far side from its ramp
##   blocks     loose columns on the shelves (columnar rock, and things to hop on)
##   crags      tall pinnacles on the top shelf (a jetpack climb)
##   caves      a slot cut into the foot that runs under the shelves above into
##              a round room
##   tunnel     (a version with `tunnel`) a wide arched way right through the
##              foot, a portal in the sheer cliff on one side and a cut through
##              the terraces on the other: big enough to race a speeder through
##
## The plan is only numbers, so WorldGround's ship columns and the drawn rock
## come from the same place; the collider is a trimesh of the very triangles
## drawn. Every block stands from `bury` m under the sand, so nothing floats.

static var _plans := {}
const SAMPLES := 144          ## a tier's radius table: one value every 2.5 degrees


## The plan of one version: { pieces, tiers, radius (the foot's), height, caves
## (angles) }. A piece is a prism: `poly` (x, z), its bottom `y0`, the top's
## height at each corner `tops` (one value for a flat top, a ramp's slope
## otherwise) and an optional `lean` { c, k, bury }: the outline shrinks toward c
## by k per metre up (from the buried foot), so cliffs lean in a little. A tier
## is { centre, radius (mean), top, table (foot radius by angle), shrink, bury, smooth, poly }; its wall's distance from
## its centre at an angle and height is wall(). A piece may also have `bots`, its
## bottom's height at each corner (a tunnel's arched ceiling). A version with
## `tunnel` { width, spring, crown } adds `tunnel` { a (the angle its cliff portal
## faces), half, spring, crown, path (its centre line, from the portal), gates
## (see _tunnel_gates), roofs (the roofed tiers' outlines) }. `opts` (a range's
## peak, range_plan): path (the tunnel's centre line instead of a straight one
## through the middle), cliff_toward (the angle the sheer side's portal faces),
## avoid (outlines the ways up and caves keep off: the neighbours' feet). Made
## once a session. Issue #714: `cache` false (a worker thread) neither reads nor
## writes the session's plans.
static func plan(v: Dictionary, cfg: Dictionary, opts: Dictionary = {}, cache := true) -> Dictionary:
	var key := "%s/%s/%s" % [hash(v), hash(cfg), hash(opts)]
	if cache and _plans.has(key):
		return _plans[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(v.get("seed", 1))
	var bury := float(cfg.get("bury", 3.0))
	var r := float(v.get("radius", 90.0))
	var rise: Array = v.get("rise", [4.5, 7.0])
	var shelf: Array = v.get("shelf", [10.0, 15.0])
	var asym := float(v.get("asym", 0.9))
	var jag := float(v.get("jag", 2.0))
	var points := int(v.get("points", 36))
	var min_top := float(v.get("top_radius", 12.0))
	var lean: Array = v.get("lean", [0.03, 0.07])
	var lobe_amp: Array = v.get("lobes", [0.12, 0.14, 0.07])
	var y := float(v.get("first_rise", 3.5))
	# All tiers share one centre; each is a table of its foot's radius by angle.
	# The foot: broad lobes (1, 2 and 3 a turn). Each tier above is the top edge
	# of the one below less a shelf whose width goes round the mountain, widest on
	# one side and almost nothing on the other (the cliff), so it always stands
	# inside the tier below and the ways up never meet a cliff from the sand.
	var cliff := rng.randf() * TAU
	if opts.has("cliff_toward"):
		cliff = float(opts.cliff_toward) - PI
	var table := PackedFloat32Array()
	table.resize(SAMPLES)
	var phases: Array = []
	for f in lobe_amp.size():
		phases.append(rng.randf() * TAU)
	for i in SAMPLES:
		var a := TAU * float(i) / float(SAMPLES)
		var rr := r
		for f in lobe_amp.size():
			rr += r * float(lobe_amp[f]) * cos(float(f + 1) * a + float(phases[f]))
		table[i] = rr
	var tiers: Array = []
	var pieces: Array = []
	# Cliff bands (a version with `cliff_tiers`): on those tiers the shelf is a
	# `bench` [least, most m] and the wall over it rises `cliff_rise`, so a tall
	# version is benches under cliffs, not even steps all the way up.
	var cliff_tiers := {}
	for ck in v.get("cliff_tiers", []):
		cliff_tiers[int(ck)] = true
	var cliff_rise: Array = v.get("cliff_rise", rise)
	var bench: Array = v.get("bench", shelf)
	for k in int(v.get("tiers", 8)):
		var band := cliff_tiers.has(k)
		var t := { "centre": Vector2.ZERO, "radius": _mean(table), "top": y, "table": table,
			"shrink": rng.randf_range(float(lean[0]), float(lean[1])), "bury": bury, "smooth": [] }
		tiers.append(t)
		var s_k := rng.randf_range(float(bench[0]), float(bench[1])) if band \
			else rng.randf_range(float(shelf[0]), float(shelf[1]))
		var wob := rng.randf_range(-0.5, 0.5)
		var b2 := rng.randf_range(0.1, 0.35)
		var ph2 := rng.randf() * TAU
		var next := PackedFloat32Array()
		next.resize(SAMPLES)
		var least := INF
		for i in SAMPLES:
			var a := TAU * float(i) / float(SAMPLES)
			var f := maxf(0.05, 1.0 + asym * cos(a - cliff - wob) + b2 * cos(2.0 * a + ph2))
			next[i] = table[i] * (1.0 - float(t.shrink)) - s_k * f - jag * 0.6 - 0.3
			least = minf(least, next[i])
		if least < min_top:
			break
		table = next
		y += rng.randf_range(float(cliff_rise[0]), float(cliff_rise[1])) if band \
			else rng.randf_range(float(rise[0]), float(rise[1]))

	# Ways up: a ramp to every shelf and a jump stair round the other side, each
	# where there is shelf below to stand on, the ramps turning round the mountain.
	var ramp: Dictionary = cfg.get("ramp", {})
	var step: Dictionary = cfg.get("step", {})
	var need := float(ramp.get("width", 6.0)) + 2.0
	var clear := float(cfg.get("clear", 1.5))
	# The tunnel: a slot along its centre line, straight through the middle with
	# its portal in the sheer side (where the shelves are narrowest, so the cliff
	# above it is tall), or a range's path. Nothing else may stand in it (a
	# keep-clear zone, and arcs like a way's where it passes the walls).
	var tun: Dictionary = v.get("tunnel", {})
	var t_path := PackedVector2Array()
	var t_slot := PackedVector2Array()
	var t_a := cliff + PI
	var t_half := float(tun.get("width", 36.0)) * 0.5
	var t_zone := {}
	if not tun.is_empty():
		if opts.has("path"):
			t_path = opts.path
		else:
			var reach: float = Array(tiers[0].table).max() + 20.0
			t_path = PackedVector2Array([Vector2.from_angle(t_a) * reach, -Vector2.from_angle(t_a) * reach])
		t_slot = _path_band(t_path, -t_half, t_half)
		t_zone = _zone(Geometry2D.offset_polygon(t_slot, clear)[0])
	# `ways`: the arcs they take, [centre angle, half width], kept clear of columns,
	# blocks and caves; each tier's wall is smooth (no jag) along its own, a little
	# past each end. `zones`: where nothing else may stand, every ramp and stair
	# column grown by `clear` m (a ramp's foot reaching on along the shelf, the way
	# onto it). A way that would cross one already placed tries further round.
	var ways: Array = []
	var zones: Array = []
	if not t_zone.is_empty():
		zones.append(t_zone)
		var r_lo := float(tiers[-1].radius) * 0.5
		var r_hi: float = Array(tiers[0].table).max() * 1.2
		for q in _resample(t_path, 4.0):
			var dq := (q as Vector2).length()
			if dq > r_lo and dq < r_hi:
				ways.append([(q as Vector2).angle(), atan2(t_half + clear * 2.0, dq)])
	for poly in opts.get("avoid", []):
		zones.append(_zone(poly))
	# The caves go first, clear of the tunnel and of each other, so the ways up,
	# the columns and the loose rock all keep out of them, mouth and all (a ramp
	# stands from the sand: over a cave it would fill it). From a random angle,
	# round in 2 degree steps to the first clean place.
	var cave: Dictionary = cfg.get("cave", {})
	var caves: Array = []
	var slots: Array = []
	for i in int(v.get("caves", 1)):
		var from := rng.randf() * TAU
		var cav := from
		var slot := _cave_slot(tiers[0], cav, cave)
		var tries := 0
		while (_in_arcs(ways, cav, 0.4) or _near(caves, cav, 1.2) or _blocks_way(zones, slot)) and tries < 180:
			tries += 1
			cav = from + TAU * float(tries) / 180.0
			slot = _cave_slot(tiers[0], cav, cave)
		if tries >= 180 and not caves.is_empty():
			break                  # no clean place for another: one fewer cave
		caves.append(cav)
		slots.append(slot)
		zones.append(_zone(Geometry2D.offset_polygon(slot, clear)[0]))
	var a := rng.randf() * TAU
	var ways_to := int(v.get("ways_to", 9999))
	for k in tiers.size():
		var t: Dictionary = tiers[k]
		var below = tiers[k - 1] if k > 0 else null
		var h0 := 0.0 if below == null else float(below.top)
		# Every tier stands at least `margin` inside the one below at its shelf,
		# rounded stretches and all: the lobes are deep, and without this a tier
		# could swell out over the shelf under it (a fin of cliff where the shelf
		# should be, across a lower tier's ramp).
		var margin := jag
		if below != null:
			var tb: PackedFloat32Array = t.table
			for i in SAMPLES:
				tb[i] = minf(tb[i], _room(t, below, TAU * float(i) / float(SAMPLES), margin))
			t.table = tb
			t.radius = _mean(tb)
		# Twelve tries round the mountain toward its widest shelves, then a finer
		# sweep all the way round; with nowhere clean (the tunnel, a cave or a
		# neighbour's foot everywhere), this shelf has no ramp rather than one
		# standing in the way.
		var rp := {}
		var placed := false
		var slope := tan(deg_to_rad(float(ramp.get("slope_deg", 28.0))))
		var landing := float(ramp.get("landing", 3.0))
		# A version with `ways_to` has ramps and jump stairs to its first ways_to
		# shelves only: above that it is a jetpack climb (a tall spire's upper half).
		if k >= ways_to:
			continue
		for tries in 48:
			var ra := _widest(t, below, a + float(tries) * 0.5, 0.6, need) if tries < 12 \
				else _widest(t, below, a + TAU * float(tries - 12) / 36.0, 0.15, need)
			# The arc it will take round the wall, made round before it is built.
			# Sized by the round wall's own radius (it may sit inside the lobe there),
			# so the ramp never runs past the round stretch onto the lobes.
			var w := _lobed(t, ra)
			var arc := []
			for it in 3:
				var top_a := ra + landing / w
				var low_a := top_a - ((float(t.top) - h0) / slope + landing) / (w + 1.0)
				arc = [(top_a + low_a) * 0.5, (top_a - low_a) * 0.5 + 8.0 / w, 0.0]
				arc[2] = _most_inside(t, below, float(arc[0]), float(arc[1]) + 0.2, margin)
				w = float(arc[2])
			t.smooth.append(arc)
			rp = _ramp(t, ra, h0, ramp)
			rp["arc"] = arc
			if not _crosses(zones, _way_zones([rp], clear)):
				placed = true
				break
			t.smooth.pop_back()
		if placed:
			rp["way"] = "ramp"
			rp["tier"] = k
			pieces.append(rp)
			ways.append(rp.arc)
			zones.append_array(_way_zones([rp], clear))
		if below != null:
			var sc := {}
			var stair := false
			var size := float(step.get("size", 2.6))
			var n := int(ceil((float(t.top) - h0) / float(step.get("rise", 0.45)))) - 1
			for tries in 48:
				var sa := _widest(t, below, float(rp.arc[0]) + PI + float(tries) * 0.45, 0.6, 4.0) if tries < 12 \
					else _widest(t, below, float(rp.arc[0]) + PI + TAU * float(tries - 12) / 36.0, 0.15, 4.0)
				var w := _lobed(t, sa)
				var arc := []
				for it in 3:
					var span := float(n) * size * 0.8 / w
					arc = [sa + span * 0.5, span * 0.5 + 5.0 / w, 0.0]
					arc[2] = _most_inside(t, below, float(arc[0]), float(arc[1]) + 0.2, margin)
					w = float(arc[2])
				t.smooth.append(arc)
				sc = _scramble(t, sa, h0, step, rng)
				sc["arc"] = arc
				if not _crosses(zones, _way_zones(sc.blocks, clear)):
					stair = true
					break
				t.smooth.pop_back()
			if stair:
				for sp in sc.blocks:
					sp["way"] = "step"
					sp["tier"] = k
					pieces.append(sp)
				ways.append(sc.arc)
				zones.append_array(_way_zones(sc.blocks, clear))
		a = float(rp.arc[0]) + deg_to_rad(rng.randf_range(80.0, 130.0))
	for t in tiers:
		t["poly"] = _outline(t, points, jag, rng)

	# Rock columns against every wall: some stand proud of the shelf edge (the
	# skyline's teeth), some stop short (buttresses and footholds).
	# `column_r` [least, most radius] and `column_up` [least, most m its top stands
	# over its shelf]: a big version's own (buttresses to its scale).
	var col_r: Array = v.get("column_r", [1.8, 4.2])
	var col_up: Array = v.get("column_up", [-5.0, 3.5])
	for k in tiers.size():
		var t: Dictionary = tiers[k]
		var h0c := float(tiers[k - 1].top) if k > 0 else 0.0
		for i in int(v.get("columns", 8)):
			var ca := rng.randf() * TAU
			if _in_arcs(ways, ca, 0.25):
				continue
			var cr := rng.randf_range(float(col_r[0]), float(col_r[1]))
			var h := float(t.top) + rng.randf_range(float(col_up[0]), float(col_up[1]))
			var at: Vector2 = (t.centre as Vector2) + Vector2.from_angle(ca) * (wall(t, ca, h) + cr * 0.25)
			var poly := _jagged(at, cr, 6, cr * 0.25, rng)
			if not _blocks_way(zones, poly):
				pieces.append({ "poly": poly, "y0": -bury, "tops": [h], "rug": { "c": at, "vis": h0c - 1.0 if k > 0 else -bury, "size": cr } })

	# Loose blocks on each shelf, between the wall above and the shelf's edge.
	for k in range(0, tiers.size() - 1):
		var below: Dictionary = tiers[k]
		var above: Dictionary = tiers[k + 1]
		for i in int(v.get("blocks", 4)):
			var ba := rng.randf() * TAU
			if _in_arcs(ways, ba, 0.25):
				continue
			var wall_at: Vector2 = (above.centre as Vector2) + Vector2.from_angle(ba) * wall(above, ba, float(below.top))
			var rel: Vector2 = wall_at - (below.centre as Vector2)
			var room := wall(below, rel.angle(), float(below.top)) - rel.length()
			if room < 5.0:
				continue
			var at: Vector2 = wall_at + Vector2.from_angle(ba) * room * 0.5
			var h: float = float(below.top) + [0.45, 0.9, 1.35, 2.6, 4.0][rng.randi() % 5]
			var br := rng.randf_range(1.4, 2.6)
			var poly := _jagged(at, br, 6, 0.4, rng)
			if not _blocks_way(zones, poly):
				pieces.append({ "poly": poly, "y0": -bury, "tops": [h], "rug": { "c": at, "vis": float(below.top) - 0.5, "size": br } })

	# Pinnacles on the top shelf.
	# `crag_h` [least, most m over the top shelf] and `crag_r`: a tall version's own.
	var crag_h: Array = v.get("crag_h", [6.0, 16.0])
	var crag_r: Array = v.get("crag_r", [2.5, 4.5])
	var top: Dictionary = tiers[-1]
	for i in int(v.get("crags", 3)):
		var ca := rng.randf() * TAU
		var at: Vector2 = (top.centre as Vector2) + Vector2.from_angle(ca) * float(top.radius) * rng.randf_range(0.1, 0.5)
		var h := float(top.top) + rng.randf_range(float(crag_h[0]), float(crag_h[1]))
		var gr := rng.randf_range(float(crag_r[0]), float(crag_r[1]))
		var poly := _jagged(at, gr, 7, 0.8, rng)
		if not _blocks_way(zones, poly):
			pieces.append({ "poly": poly, "y0": -bury, "tops": [h], "rug": { "c": at, "vis": float(top.top) - 1.0, "size": gr } })

	# Rock arches (a version with `arches`): a pier out on a shelf and a lintel
	# from it to the wall above, a gateway over the shelf you walk, hop or fly
	# under; on the top shelf, two piers and the lintel between them. Never on a
	# way up. { span [least, most m], clear [least, most m under the lintel],
	# thick [least, most] } in `arch`.
	var arch: Dictionary = v.get("arch", {})
	var a_span: Array = arch.get("span", [9.0, 16.0])
	var a_clear: Array = arch.get("clear", [7.0, 12.0])
	var a_thick: Array = arch.get("thick", [2.5, 4.5])
	var arches := 0
	var arch_tries := 0
	var arch_at: Array = []
	var arch_spots: Array = []
	while arches < int(v.get("arches", 0)) and arch_tries < 240:
		arch_tries += 1
		var aa := rng.randf() * TAU
		var k := rng.randi_range(0, tiers.size() - 1)
		var clear_h := rng.randf_range(float(a_clear[0]), float(a_clear[1]))
		var thick := rng.randf_range(float(a_thick[0]), float(a_thick[1]))
		var pr := rng.randf_range(2.2, 3.4)
		var t: Dictionary = tiers[k]
		var floor_y := float(t.top)
		var p0: Vector2
		var p1: Vector2
		if k == tiers.size() - 1:
			# The top shelf: across its middle, as wide as the shelf lets it be.
			var span := minf(rng.randf_range(float(a_span[0]), float(a_span[1])), wall(t, aa, floor_y) * 1.3)
			if span < 7.0:
				continue
			var mid: Vector2 = (t.centre as Vector2) + Vector2.from_angle(rng.randf() * TAU) * float(t.radius) * 0.15
			p0 = mid + Vector2.from_angle(aa) * span * 0.5
			p1 = mid - Vector2.from_angle(aa) * span * 0.5
		else:
			# A side shelf: from the wall above out to a pier near the shelf's edge.
			if _in_arcs(ways, aa, 0.3) or arch_at.any(func(e): return int(e[0]) == k and absf(angle_difference(float(e[1]), aa)) < 0.5):
				continue
			var above: Dictionary = tiers[k + 1]
			var r_in := wall(above, aa, floor_y + clear_h)
			var r_out := wall(t, aa, floor_y) - pr - 1.0
			if r_out - r_in < 7.0:
				continue
			p0 = (t.centre as Vector2) + Vector2.from_angle(aa) * r_out
			p1 = (t.centre as Vector2) + Vector2.from_angle(aa) * (r_in - 1.5)      # into the wall
		var piers: Array = [_jagged(p0, pr, 6, pr * 0.2, rng)]
		if k == tiers.size() - 1:
			piers.append(_jagged(p1, pr, 6, pr * 0.2, rng))
		if piers.any(func(q): return _blocks_way(zones, q)):
			continue
		var top_y := floor_y + clear_h + thick
		for i in piers.size():
			pieces.append({ "poly": piers[i], "y0": -bury, "tops": [top_y + rng.randf_range(0.5, 2.5)],
				"rug": { "c": p0 if i == 0 else p1, "vis": floor_y - 1.0, "size": pr } })
		# The lintel: a slab a little wider than the piers, its top uneven.
		var along := (p1 - p0).normalized()
		var side := along.orthogonal() * (pr * 0.85)
		var lp := PackedVector2Array([p0 - along * pr * 0.6 + side, p1 + along * pr * 0.6 + side * 0.8,
			p1 + along * pr * 0.6 - side * 0.8, p0 - along * pr * 0.6 - side])
		pieces.append({ "poly": lp, "y0": floor_y + clear_h,
			"tops": [top_y, top_y + rng.randf_range(-0.8, 0.8), top_y + rng.randf_range(-0.8, 0.8), top_y] })
		arch_at.append([k, aa])
		arch_spots.append({ "at": (p0 + p1) * 0.5, "y": floor_y, "clear": clear_h, "along": along.angle() })
		arches += 1

	# The tiers themselves, with the caves cut in.
	var cave_h := float(cave.get("height", 6.0))
	var spring := float(tun.get("spring", 11.0))
	var crown := float(tun.get("crown", 24.0))
	var roofed: Array = []
	for ti in tiers.size():
		var t: Dictionary = tiers[ti]
		var tl := { "c": t.centre, "k": float(t.shrink) / (float(t.top) + bury), "bury": bury }
		var parts: Array = [t.poly]
		if not t_slot.is_empty():
			# The tunnel cuts every tier; under shelves above its crown, an arched
			# ceiling: strips along it, narrower toward the walls, each one's
			# underside on the arch (a half ellipse from the spring line to the crown).
			var cut: Array = []
			for p in parts:
				cut.append_array(Geometry2D.clip_polygons(p, t_slot))
			parts = cut
			if float(t.top) > crown + 1.5:
				roofed.append(t)
				pieces.append_array(_arch(t, t_path, t_half, spring, crown, tl))
		for slot in slots:
			var cut: Array = []
			# The slot starts outside the foot, so a cut never leaves a hole.
			for p in parts:
				cut.append_array(Geometry2D.clip_polygons(p, slot))
			parts = cut
			# Under shelves higher than the cave, a roof over it from cave_h up.
			if float(t.top) > cave_h + 1.5:
				for q in Geometry2D.intersect_polygons(t.poly, slot):
					pieces.append({ "poly": q, "y0": cave_h, "tops": [float(t.top)], "lean": tl })
		# Issue #952: where its wall shows (from just under the shelf below), for
		# the rugged look; `tier` gives its round wall and its ways up.
		var rug := { "c": t.centre, "vis": float(tiers[ti - 1].top) - 1.5 if ti > 0 else -bury, "tier": t }
		for p in parts:
			var piece := { "poly": p, "y0": -bury, "tops": [float(t.top)], "lean": tl, "rug": rug }
			# A seat with an open top (the Crown: the port's pits go down into
			# it): the top tier's top is a rim only, open inside open_top_m.
			if ti == tiers.size() - 1 and float(v.get("seat", {}).get("open_top_m", 0.0)) > 0.0:
				piece["open"] = { "c": t.centre, "r": float(v.seat.open_top_m) }
			pieces.append(piece)

	var out := { "pieces": pieces, "tiers": tiers, "radius": Array(tiers[0].table).max(),
		"height": float(top.top), "caves": caves, "rugged": _rugged_cfg(v, cfg) }
	if float(v.get("seat", {}).get("open_top_m", 0.0)) > 0.0:
		# { tier, c, r }: the top tier is a rim; inside r of c the rock's top is the tier below's.
		out["open"] = { "tier": tiers.size() - 1, "c": top.centre, "r": float(v.seat.open_top_m) }
	if not arch_spots.is_empty():
		# Where each arch stands (the middle of its span, the shelf under it, the
		# room under its lintel, the way it runs): for whatever hangs in a gateway.
		out["arches"] = arch_spots
	if v.has("face"):
		out["face"] = v.face              # placement: its +X side toward this [lat, lon]
	if v.has("seat"):
		out["seat"] = v.seat              # placement: the port's own rock (the Crown)
	if not t_slot.is_empty() and not roofed.is_empty():
		var roofs: Array = roofed.map(func(t): return t.poly)
		out["tunnel"] = { "a": t_a, "half": t_half, "spring": spring, "crown": crown,
			"path": t_path, "roofs": roofs, "gates": _tunnel_gates(t_path, roofs) }
	if cache:
		_plans[key] = out
	return out


## A range: several peaks in one frame (the middle's level ground), one tunnel
## along `path` through them all. `peaks`: [{ v (the version, its own seed), at
## (its centre), cliff_toward? }] in the range's frame. Each peak is a plan of its
## own cut by the whole path, its ways up and caves kept off its neighbours'
## feet; the rock overlaps where the peaks meet, so the tunnel runs on under it.
## The same as plan() (pieces, tiers with their own centres, radius from the
## range's centre, height, caves, tunnel with the range's path and gates) plus
## `peaks` [{ at, radius }] and `subplans` [{ at, plan }]. Made once a session.
static func range_plan(peaks: Array, path: PackedVector2Array, cfg: Dictionary, cache := true) -> Dictionary:
	var key := "range/%s/%s/%s" % [hash(peaks), hash(path), hash(cfg)]
	if cache and _plans.has(key):
		return _plans[key]
	var out := { "pieces": [], "tiers": [], "radius": 0.0, "height": 0.0, "caves": [], "range": true,
		"peaks": [], "subplans": [] }
	var feet: Array = []
	for pk in peaks:
		var v: Dictionary = pk.v
		var lob := 0.0
		for l in v.get("lobes", []):
			lob += float(l)
		feet.append(float(v.get("radius", 90.0)) * (1.0 + lob))
	var roofs: Array = []
	var tn := {}
	for i in peaks.size():
		var pk: Dictionary = peaks[i]
		var at: Vector2 = pk.at
		var local := PackedVector2Array()
		for q in path:
			local.append(q - at)
		var avoid: Array = []
		for j in peaks.size():
			if j != i:
				var ring := PackedVector2Array()
				for s in 24:
					ring.append((peaks[j].at as Vector2) - at + Vector2.from_angle(TAU * float(s) / 24.0) * float(feet[j]) * 0.9)
				avoid.append(ring)
		var opts := { "path": local, "avoid": avoid }
		if pk.has("cliff_toward"):
			opts["cliff_toward"] = float(pk.cliff_toward)
		var p := plan(pk.v, cfg, opts, cache)
		out["rugged"] = p.rugged
		out.subplans.append({ "at": at, "plan": p })
		out.peaks.append({ "at": at, "radius": float(p.radius) })
		for piece in p.pieces:
			out.pieces.append(_shifted(piece, at))
		for t in p.tiers:
			var tt: Dictionary = t.duplicate()
			tt["centre"] = at
			out.tiers.append(tt)
		out.caves.append_array(p.caves)
		out.radius = maxf(float(out.radius), at.length() + float(p.radius))
		out.height = maxf(float(out.height), float(p.height))
		if p.has("tunnel"):
			tn = p.tunnel
			for poly in p.tunnel.roofs:
				var moved := PackedVector2Array()
				for q in poly:
					moved.append(q + at)
				roofs.append(moved)
	if not tn.is_empty():
		out["tunnel"] = { "a": 0.0, "half": tn.half, "spring": tn.spring, "crown": tn.crown,
			"path": path, "roofs": roofs, "gates": _tunnel_gates(path, roofs) }
	if cache:
		_plans[key] = out
	return out


## A piece moved by `at` (a range's peak into the range's frame).
static func _shifted(piece: Dictionary, at: Vector2) -> Dictionary:
	var out: Dictionary = piece.duplicate()
	var poly := PackedVector2Array()
	for q in piece.poly:
		poly.append(q + at)
	out["poly"] = poly
	if piece.has("lean"):
		var ln: Dictionary = (piece.lean as Dictionary).duplicate()
		ln["c"] = (ln.c as Vector2) + at
		out["lean"] = ln
	if piece.has("rug"):
		var rg: Dictionary = (piece.rug as Dictionary).duplicate()
		rg["c"] = (rg.c as Vector2) + at
		out["rug"] = rg
	if piece.has("strip"):
		var lift := Vector3(at.x, 0.0, at.y)
		var inner := PackedVector3Array()
		var outer := PackedVector3Array()
		for q in piece.strip.inner:
			inner.append(q + lift)
		for q in piece.strip.outer:
			outer.append(q + lift)
		out["strip"] = { "inner": inner, "outer": outer }
	return out

## How high the rock stands at `p` (its own frame, m from its middle): the top
## of the highest tier `p` is inside, 0 past its foot.
static func height_at(plan: Dictionary, p: Vector2) -> float:
	var tiers: Array = plan.tiers
	var open: Dictionary = plan.get("open", {})
	for k in range(tiers.size() - 1, -1, -1):
		var t: Dictionary = tiers[k]
		var rel: Vector2 = p - (t.centre as Vector2)
		if not open.is_empty() and k == int(open.tier) and p.distance_to(open.c) < float(open.r):
			continue                   # an open top: the tier below is the rock here
		if rel.length() <= wall(t, rel.angle(), float(t.top)):
			return float(t.top)
	return 0.0



## A tier's wall: its distance from the tier's centre at angle a and height h
## (the lobes, less the lean in by h; the outline's jag is left out).
## Along a way up (a `smooth` arc [centre, half width, radius]) the wall is
## round, easing back into the lobes over 0.2 rad past each end, so a ramp is a
## clean spiral and a stair a clean arc (a lobed wall would fold them).
static func wall(t: Dictionary, a: float, h: float) -> float:
	var r := _lobed(t, a)
	for arc in t.get("smooth", []):
		var d := absf(wrapf(a - float(arc[0]), -PI, PI))
		var half := float(arc[1])
		if d < half + 0.2:
			r = lerpf(r, float(arc[2]), 1.0 - smoothstep(half, half + 0.2, d))
	var b := float(t.bury)
	return r * (1.0 - float(t.shrink) * (h + b) / (float(t.top) + b))


## A tier's foot radius at angle a, from its table.
static func _lobed(t: Dictionary, a: float) -> float:
	var tb: PackedFloat32Array = t.table
	var x := wrapf(a, 0.0, TAU) / TAU * float(SAMPLES)
	var i := int(x) % SAMPLES
	return lerpf(tb[i], tb[(i + 1) % SAMPLES], x - floorf(x))


## The most a tier's foot reaches across an arc (so a round stretch of wall only
## ever stands out, never in toward the tier above).
static func _most(t: Dictionary, centre: float, half: float) -> float:
	var m := 0.0
	for i in 25:
		m = maxf(m, _lobed(t, centre - half + half * 2.0 * float(i) / 24.0))
	return m


static func _mean(tb: PackedFloat32Array) -> float:
	var m := 0.0
	for v in tb:
		m += v
	return m / float(tb.size())




## How far tier t's foot may reach at angle a and still stand `margin` inside
## the wall of `below` at its shelf (t leans in by then). Where a ramp or a jump
## stair up `below` arrives on that shelf, 2.5 m more: room to step off it, past
## the jag of t's outline.
static func _room(t: Dictionary, below: Dictionary, a: float, margin: float) -> float:
	var b := float(t.bury)
	var f := 1.0 - float(t.shrink) * (float(below.top) + b) / (float(t.top) + b)
	var m := margin + (2.5 if _in_arcs(below.get("smooth", []), a, 0.15) else 0.0)
	return (wall(below, a, float(below.top)) - m) / f


## A rounded stretch's radius: as far out as the lobes reach across it, but never
## past _room() anywhere along it (no tier below: the lobes alone).
static func _most_inside(t: Dictionary, below, centre: float, half: float, margin: float) -> float:
	var m := _most(t, centre, half)
	if below == null:
		return m
	for i in 25:
		m = minf(m, _room(t, below, centre - half + half * 2.0 * float(i) / 24.0, margin))
	return m


## The angle near `a` (within `spread` radians) where the shelf of `below` under
## tier t's wall is widest.
static func _widest(t: Dictionary, below, a: float, spread: float, need: float) -> float:
	if below == null:
		return a
	var best := a
	var best_w := -INF
	for i in 25:
		var ca := a + spread * (float(i) / 12.0 - 1.0)
		var at: Vector2 = (t.centre as Vector2) + Vector2.from_angle(ca) * wall(t, ca, float(below.top))
		var rel: Vector2 = at - (below.centre as Vector2)
		var w := wall(below, rel.angle(), float(below.top)) - rel.length()
		# Prefer the target angle once the shelf is wide enough.
		var score := minf(w, need) - absf(ca - a) * 0.01
		if score > best_w:
			best_w = score
			best = ca
	return best


## A tunnel's arched ceiling under tier t: bands along its centre line, narrower
## toward the walls, each corner's underside on the arch (a half ellipse from the
## spring line at the walls to the crown) by its distance off the line. Band
## edges against another band or the wall are hidden (no faces inside rock).
static func _arch(t: Dictionary, path: PackedVector2Array, half: float, spring: float,
		crown: float, tl: Dictionary) -> Array:
	var out: Array = []
	var n := 12
	for j in n:
		var l0 := -half * cos(PI * float(j) / float(n))
		var l1 := -half * cos(PI * float(j + 1) / float(n))
		for q in Geometry2D.intersect_polygons(t.poly, _path_band(path, l0, l1)):
			var bots: Array = []
			var on: Array = []          # which band edge a corner lies on (0 none, 1 l0, 2 l1)
			for c in q:
				var l := _path_lat(path, c)
				on.append(1 if absf(l - l0) < 0.05 else (2 if absf(l - l1) < 0.05 else 0))
				var u := clampf(l / half, -1.0, 1.0)
				bots.append(spring + (crown - spring) * sqrt(maxf(0.0, 1.0 - u * u)))
			var hide: Array = []
			for i in q.size():
				var a: int = on[i]
				hide.append(a != 0 and a == int(on[(i + 1) % q.size()]))
			out.append({ "poly": q, "y0": spring, "bots": bots, "tops": [float(t.top)], "lean": tl, "hide": hide })
	return out


## The band between l0 and l1 m off a centre line (left positive), mitred at its
## corners so every corner is exactly that far off both segments it joins.
static func _path_band(path: PackedVector2Array, l0: float, l1: float) -> PackedVector2Array:
	var n := path.size()
	var miters: Array = []
	for j in n:
		var na := Vector2.ZERO
		var nb := Vector2.ZERO
		if j > 0:
			var d := (path[j] - path[j - 1]).normalized()
			na = Vector2(-d.y, d.x)
		if j < n - 1:
			var d := (path[j + 1] - path[j]).normalized()
			nb = Vector2(-d.y, d.x)
		if j == 0:
			miters.append(nb)
		elif j == n - 1:
			miters.append(na)
		else:
			miters.append((na + nb) / (1.0 + na.dot(nb)))
	var out := PackedVector2Array()
	for j in n:
		out.append(path[j] + (miters[j] as Vector2) * l0)
	for j in range(n - 1, -1, -1):
		out.append(path[j] + (miters[j] as Vector2) * l1)
	return out


## How far q is off a centre line (left positive), to its nearest segment.
static func _path_lat(path: PackedVector2Array, q: Vector2) -> float:
	var best := INF
	var lat := 0.0
	for i in path.size() - 1:
		var a := path[i]
		var ab := path[i + 1] - a
		var tt := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var d := (q - a - ab * tt).length()
		if d < best:
			best = d
			lat = signf(ab.cross(q - a)) * d
	return lat


## A centre line's points every `step` m along it.
static func _resample(path: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array([path[0]])
	var carry := 0.0
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var len := a.distance_to(b)
		var s := step - carry
		while s <= len:
			out.append(a.lerp(b, s / len))
			s += step
		carry = len - (s - step)
	if out[-1] != path[-1]:
		out.append(path[-1])
	return out


## Where a tunnel along `path` is roofed (under any of `roofs`, the roofed tiers'
## outlines): { entry, middle, exit } (points where the arch begins, halfway
## along it, where it ends) and { s_entry, s_exit } (m along the path).
static func _tunnel_gates(path: PackedVector2Array, roofs: Array) -> Dictionary:
	var pts := _resample(path, 1.0)
	var first := -1
	var last := -1
	for i in pts.size():
		for poly in roofs:
			if Geometry2D.is_point_in_polygon(pts[i], poly):
				if first < 0:
					first = i
				last = i
				break
	if first < 0:
		return {}
	return { "entry": pts[first], "exit": pts[last], "middle": pts[(first + last) / 2],
		"s_entry": float(first), "s_exit": float(last) }


## Where one goes on the ball: turned so its first cave faces downhill (or, with
## `face` in its version, so its +X side faces that [lat, lon]), and sunk to
## the lowest sand round its foot (at most `max_sink` m), so the cave is not full of
## sand and the foot never floats. { yaw (radians), sink (m) }. Pure maths on the
## sphere, so the ship's columns and the drawn rock agree.
static func placement(sp: PlanetSphere, map: Vector2, p: Dictionary, max_sink: float = 14.0) -> Dictionary:
	if p.has("seat"):
		# The port's own rock (the Red Heights' Crown): the town stands on its top,
		# so it is level in the port's frame with its top `top_y` under the town's
		# floor, whatever the ground round it does. `yaw_deg` turns its +X side.
		var seat: Dictionary = p.seat
		return { "yaw": deg_to_rad(float(seat.get("yaw_deg", 0.0))), "sink": 0.0,
			"frame": Transform3D(Basis.IDENTITY, Vector3(map.x, float(seat.get("top_y", 0.0)) - float(p.height), map.y)) }
	var base := sp.surface_at(map.x, map.y)
	var g := Transform3D(PlanetSphere.tilt_to(sp.up_at(base)), base)
	if p.has("range"):
		return { "yaw": 0.0, "sink": 0.0, "frame": g }     # its frame is the map's, on its own level sand
	var r := float(p.radius)
	var low_a := 0.0
	var low := INF
	for i in 16:
		var a := TAU * float(i) / 16.0
		var w := g * Vector3(cos(a) * r, 0.0, sin(a) * r)
		var m := sp.world_to_map(w)
		var h := (sp.surface_at(m.x, m.y) - base).dot(g.basis.y)
		if h < low:
			low = h
			low_a = a
	# Basis(UP, yaw) turns angle atan2(z, x) down by yaw.
	var caves: Array = p.caves
	var yaw := (float(caves[0]) - low_a) if not caves.is_empty() else 0.0
	if p.has("face"):
		# A place's rock: its +X side (the gate, the lift) toward the road in.
		var f: Array = p.face
		var fm := sp.map_from_lat_lon(float(f[0]), float(f[1]))
		var rel := g.affine_inverse() * sp.surface_at(fm.x, fm.y)
		yaw = -atan2(rel.z, rel.x)
	return { "yaw": yaw, "sink": clampf(-low, 0.0, max_sink), "frame": g }


## The ship's columns for one placed mountain: one per tier (its centre, its
## mean radius, its top), along the ball's up, highest first; then one
## (`<id>_top`, kind "mountain") carrying the rock's shape (top_surface), which
## is the ground under a ship and what it hits once it is made (the tiers stand
## in until then). A tunnel version's
## columns carry `tunnel` { path (its centre line, world), half, spring, crown,
## roofed } so WorldGround leaves its way through open (WorldGround.in_tunnel).
static func columns(sp: PlanetSphere, map: Vector2, p: Dictionary, id: String) -> Array:
	var pl := placement(sp, map, p, 14.0)
	var g: Transform3D = pl.frame
	var turn := Basis(Vector3.UP, float(pl.yaw))
	var out: Array = []
	var tiers: Array = p.tiers
	var job := top_job(p)
	for k in range(tiers.size() - 1, -1, -1):
		var t: Dictionary = tiers[k]
		if p.has("open") and k == int(p.open.tier):
			continue                   # an open top is no table: a pit goes down into it
		var c2: Vector2 = t.centre
		var at := g * (turn * Vector3(c2.x, -float(pl.sink), c2.y))
		var h := float(t.top)
		var col := { "id": "%s_%d" % [id, k], "kind": "mesa", "center": at,
			"radius": float(t.radius) * 0.95, "up": g.basis.y, "h": h, "top": at.y + h }
		if p.has("tunnel"):
			var tn: Dictionary = p.tunnel
			var wp := PackedVector3Array()
			for q in _resample(tn.path, 10.0):
				wp.append(g * (turn * Vector3(q.x, -float(pl.sink), q.y)))
			col["tunnel"] = { "path": wp, "half": float(tn.half) - 1.0, "spring": float(tn.spring),
				"crown": float(tn.crown), "roofed": h > float(tn.crown) + 1.5 }
		col["top_job"] = job         # once it is done the rock's own shape takes over
		out.append(col)
	# A tier's column is round and its rock is lobed and jagged, with ramps,
	# stairs and blocks round it, so a ship set down on its column's top sank into
	# the rock or hung over a shelf, and flew into lobes or bumped on air. The
	# ground under a ship and what it hits are the rock's own shape (the trimesh
	# the player stands on); the columns above stand in until it is made. Sized
	# from the plan (the tops are still being made): the ramp up from the sand
	# stands out past the foot, the crags up past the top.
	var xf := Transform3D(g.basis * turn, g.origin - g.basis.y * float(pl.sink))
	var reach := float(p.radius) + 30.0
	var height := float(p.height) + 20.0
	out.append({ "id": "%s_top" % id, "kind": "mountain", "center": xf.origin, "up": g.basis.y,
		"radius": reach, "h": height, "top": xf.origin.y + height,
		"top_job": job, "inv": xf.affine_inverse() })
	return out


## The mesh and the collider's faces for a plan: { mesh, faces }. Faceted (hard
## edges), as the mesas and boulders: broken rock, not wind-polished.
static func build(p: Dictionary) -> Dictionary:
	var d := build_data(p)
	var out := { "mesh": LookMeshKit.mesh_of(d.arrays), "faces": d.faces }
	if d.has("far"):
		out["far"] = LookMeshKit.mesh_of(d.far)
	return out


## Issue #714: build() without the mesh: { arrays (the surface), faces }. Safe on
## a worker thread (DesertLandforms.prepare) as long as nothing writes to `p`.
## Issue #952: with a `rugged` look, `arrays` is the rugged rock (_rugged_arrays) and
## `far` the plain one, drawn past rugged.far_m; `faces` (the collider) is the
## plain rock either way, so climbing, the ship's ground and the walls are the same.
static func build_data(p: Dictionary) -> Dictionary:
	var plain := _plain_data(p)
	var rg: Dictionary = p.get("rugged", {})
	if rg.is_empty():
		return plain
	return { "arrays": _rugged_arrays(p, rg), "far": plain.arrays, "faces": plain.faces }


## The plain rock: every piece a prism of flat walls and a flat top, and the very
## same triangles as the collider's faces.
static func _plain_data(p: Dictionary) -> Dictionary:
	var faces: Array = []
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tri := _tri_fn(st, faces)
	for piece in p.pieces:
		if piece.has("strip"):
			_build_strip(piece, tri)
		else:
			_build_prism(piece, tri)
	st.generate_normals()
	return { "arrays": st.commit_to_arrays(), "faces": PackedVector3Array(faces) }


## A triangle adder facing `out`, onto st (and its corners onto `faces`, if given).
static func _tri_fn(st: SurfaceTool, faces = null) -> Callable:
	return func(p0: Vector3, p1: Vector3, p2: Vector3, out: Vector3) -> void:
		if (p1 - p0).cross(p2 - p0).dot(out) > 0.0:
			var tmp := p1
			p1 = p2
			p2 = tmp
		for q in [p0, p1, p2]:
			st.add_vertex(q)
			if faces != null:
				faces.append(q)


## A piece's prism: its walls from its bottom to its tops (leaning in, if it
## leans), its top, and under a roof its ceiling.
static func _build_prism(piece: Dictionary, tri: Callable) -> void:
	var poly: PackedVector2Array = piece.poly
	var n := poly.size()
	if n < 3:
		return
	var y0 := float(piece.y0)
	var tops: Array = piece.tops
	var top_at := func(i: int) -> float: return float(tops[i] if tops.size() == n else tops[0])
	var bots: Array = piece.get("bots", [])
	var hide: Array = piece.get("hide", [])
	var bot_at := func(i: int) -> float: return float(bots[i]) if bots.size() == n else y0
	# The outline at height y: shrunk toward the lean's centre (leaning cliffs).
	var ln: Dictionary = piece.get("lean", {})
	var at_y := func(q: Vector2, yy: float) -> Vector2:
		if ln.is_empty():
			return q
		var lc: Vector2 = ln.c
		return lc + (q - lc) * (1.0 - float(ln.k) * (yy + float(ln.bury)))
	for i in n:
		if hide.size() == n and bool(hide[i]):
			continue           # against another band of a tunnel's ceiling, or the wall
		var j := (i + 1) % n
		var a := poly[i]
		var b := poly[j]
		var out := _edge_out(poly, a, b)
		var ya: float = bot_at.call(i)
		var yb: float = bot_at.call(j)
		var ab: Vector2 = at_y.call(a, ya)
		var bb: Vector2 = at_y.call(b, yb)
		var at_: Vector2 = at_y.call(a, top_at.call(i))
		var bt: Vector2 = at_y.call(b, top_at.call(j))
		var a0 := Vector3(ab.x, ya, ab.y)
		var b0 := Vector3(bb.x, yb, bb.y)
		var a1 := Vector3(at_.x, top_at.call(i), at_.y)
		var b1 := Vector3(bt.x, top_at.call(j), bt.y)
		tri.call(a0, b0, b1, out)
		tri.call(a0, b1, a1, out)
	var cap := _cap(piece, poly)
	var cp: PackedVector2Array = cap.pts
	var idx: PackedInt32Array = cap.idx
	for k in range(0, idx.size(), 3):
		var t3: Array = []
		for m in 3:
			var yy: float = top_at.call(idx[k + m] % n)
			var q: Vector2 = at_y.call(cp[idx[k + m]], yy)
			t3.append(Vector3(q.x, yy, q.y))
		tri.call(t3[0], t3[1], t3[2], Vector3.UP)
		if y0 > -0.5:      # a roof over a cave or a tunnel: its underside is the ceiling
			var b3: Array = []
			for m in 3:
				var yb: float = bot_at.call(idx[k + m] % n)
				var q: Vector2 = at_y.call(cp[idx[k + m]], yb)
				b3.append(Vector3(q.x, yb, q.y))
			tri.call(b3[0], b3[1], b3[2], Vector3.DOWN)


## A piece's top over its outline `ring`: { pts, idx } (triangles, three
## indices each, into pts). `pts` is the ring; on an open top (piece.open: a
## rim round a hole of radius r about c) the hole's points follow it, one under
## each of the ring's, and the top is the band between the two.
static func _cap(piece: Dictionary, ring: PackedVector2Array) -> Dictionary:
	if not piece.has("open"):
		return { "pts": ring, "idx": Geometry2D.triangulate_polygon(ring) }
	var c: Vector2 = piece.open.c
	var r := float(piece.open.r)
	var n := ring.size()
	var pts := PackedVector2Array(ring)
	for q in ring:
		pts.append(c + (q - c).limit_length(r))
	var idx := PackedInt32Array()
	for i in n:
		var j := (i + 1) % n
		idx.append_array([i, j, n + j, i, n + j, n + i])
	return { "pts": pts, "idx": idx }


## The outward normal (flat, in 3D) of poly's edge a -> b.
static func _edge_out(poly: PackedVector2Array, a: Vector2, b: Vector2) -> Vector3:
	var e := b - a
	var nrm := Vector2(e.y, -e.x).normalized()
	if Geometry2D.is_point_in_polygon((a + b) * 0.5 + nrm * 0.05, poly):
		nrm = -nrm
	return Vector3(nrm.x, 0.0, nrm.y)


# ---------------------------------------------------------- rugged (issue #952)

## A version's rugged look: the shared `mountain.rugged` block with the version's
## own `rugged` keys over it; {} (plain rock) when either is false or missing. The
## mountain towns' peaks set it false (content/look/settlements.json).
static func _rugged_cfg(v: Dictionary, cfg: Dictionary) -> Dictionary:
	var base = cfg.get("rugged", null)
	var own = v.get("rugged", {})
	if not base is Dictionary or (base as Dictionary).is_empty() or own is bool and not own:
		return {}
	var out: Dictionary = (base as Dictionary).duplicate()
	out.erase("note")
	if own is Dictionary:
		for k in own:
			out[k] = own[k]
	return out


## The rugged rock: the plain rock with every piece that has a `rug` (the tiers,
## the columns, the loose blocks, the crags) drawn by _rugged_prism instead. Ramps,
## jump stairs, cave roofs and the tunnel's ceiling stay plain. Visual only.
static func _rugged_arrays(p: Dictionary, rg: Dictionary) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tri := _tri_fn(st)
	var noise := FastNoiseLite.new()
	noise.seed = int(rg.get("seed", 7))
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.fractal_octaves = 3
	noise.frequency = float(rg.get("gully_freq", 0.09))
	for piece in p.pieces:
		if piece.has("strip"):
			_build_strip(piece, tri)
		elif piece.has("rug"):
			_rugged_prism(piece, tri, noise, rg)
		else:
			_build_prism(piece, tri)
	st.generate_normals()
	return st.commit_to_arrays()


## A piece drawn as rugged rock. Its outline is cut every `cell_w` m round and
## its wall every `cell_h` m up from where it shows (rug.vis: just under the shelf
## below, or the buried foot), and every point is pulled in toward the piece's
## middle where a gully runs (noise stretched up the wall): foot_in at the foot,
## wall_in mid-wall, and at the rim lip_in plus `notch`. The rim is chamfered: it
## drops by lip_drop (most where a gully cuts it), and the flat top starts
## lip_pull further in. Rock only ever moves
## in from the plain surface, never out, so nothing new stands over a shelf, a
## ramp or a road. On a tier the pull fades to nothing along its ways up (their
## `smooth` arcs) and on cuts well inside its foot (the tunnel, the caves), so the
## ramps, stairs and cut walls meet the rock as before. A piece whose pulled top
## will not triangulate is drawn plain.
static func _rugged_prism(piece: Dictionary, tri: Callable, noise: FastNoiseLite, rg: Dictionary) -> void:
	var poly: PackedVector2Array = piece.poly
	var n := poly.size()
	var tops: Array = piece.tops
	if n < 3 or tops.size() != 1:
		_build_prism(piece, tri)
		return
	var rug: Dictionary = piece.rug
	var y0 := float(piece.y0)
	var top := float(tops[0])
	var vis := clampf(float(rug.vis), y0, top - 0.3)
	var c: Vector2 = rug.c
	var t = rug.get("tier", null)
	var ln: Dictionary = piece.get("lean", {})
	var cell_w := float(rg.get("cell_w", 4.0))
	var cell_h := float(rg.get("cell_h", 3.5))
	# How far rock may come in here: all of it on a tier, less on a small piece.
	var scale := 1.0 if t != null else clampf(float(rug.get("size", 3.0)) / 4.0, 0.25, 1.0)
	var wall_in := float(rg.get("wall_in", 3.0)) * scale
	var foot_in := float(rg.get("foot_in", 0.3)) * scale
	var notch := float(rg.get("notch", 1.2)) * scale
	var lip_in := float(rg.get("lip_in", 0.5)) * scale
	var pull := minf(float(rg.get("lip_pull", 1.2)), float(rug.get("size", 99.0)) * 0.3)
	var drop_rg: Array = rg.get("lip_drop", [0.2, 1.8])
	var shown := top - vis
	var lip_h := minf(float(rg.get("lip_h", 2.0)), shown * 0.6)
	var drop_hi := minf(float(drop_rg[1]), lip_h * 0.75)
	var drop_lo := minf(float(drop_rg[0]), drop_hi)
	var stretch := float(rg.get("stretch", 0.3))
	# The ring: the outline cut every cell_w m, each point's parent edge's normal
	# (for the faces' way out) and its weight (how much of the pull it takes).
	var ring := PackedVector2Array()
	var outs: Array = []
	var w := PackedFloat32Array()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var m := maxi(1, ceili(a.distance_to(b) / cell_w))
		var o := _edge_out(poly, a, b)
		for s in m:
			var q := a.lerp(b, float(s) / float(m))
			ring.append(q)
			outs.append(o)
			w.append(_rug_weight(q, c, t))
	var rn := ring.size()
	var lean_at := func(q: Vector2, yy: float) -> Vector2:
		if ln.is_empty():
			return q
		var lc: Vector2 = ln.c
		return lc + (q - lc) * (1.0 - float(ln.k) * (yy + float(ln.bury)))
	# A point of the wall at height yy pulled in by `d` toward the middle.
	var at := func(i: int, yy: float, d: float) -> Vector3:
		var q: Vector2 = lean_at.call(ring[i], yy)
		var dir := q - c
		var len := dir.length()
		if len > 0.01:
			q -= dir / len * minf(d, len * 0.5)
		return Vector3(q.x, yy, q.y)
	# The wall's levels: cell_h bands from where it shows to the lip (nothing
	# under `vis`: that is inside the tier below, and the collider is the plain rock).
	var levels: Array = []
	var lip_y := top - lip_h
	var rows := maxi(1, ceili((lip_y - vis) / cell_h))
	for r in rows + 1:
		levels.append(lerpf(vis, lip_y, float(r) / float(rows)))
	# A gully's depth here (0..1): the noise runs slower up the wall than round it,
	# so gullies run down the cliff, and they cut down through the rim too.
	var gully := func(i: int, yy: float) -> float:
		return smoothstep(0.3, 0.85, 0.5 + 0.9 * noise.get_noise_3d(ring[i].x, yy * stretch, ring[i].y))
	# Each level's points: a little in at the foot, a gully's full bite mid-wall,
	# and toward the rim as far in as the rim is.
	var grid: Array = []
	for yy in levels:
		var pts := PackedVector3Array()
		pts.resize(rn)
		var u := clampf((float(yy) - vis) / shown, 0.0, 1.0)
		for i in rn:
			var g: float = gully.call(i, float(yy))
			var d := foot_in * g + wall_in * g * sin(PI * u) + (lip_in + notch * g) * u * u
			pts[i] = at.call(i, float(yy), w[i] * d)
		grid.append(pts)
	# The rim (dropped and in, most where a gully cuts it) and the top's edge (at
	# the top, lip_pull further in).
	var rim := PackedVector3Array()
	var inner := PackedVector3Array()
	var inner2 := PackedVector2Array()
	rim.resize(rn)
	inner.resize(rn)
	for i in rn:
		var g: float = gully.call(i, top)
		var drop := w[i] * lerpf(drop_lo, drop_hi, g)
		var d_rim := w[i] * (lip_in + notch * g)
		rim[i] = at.call(i, top - drop, d_rim)
		inner[i] = at.call(i, top, d_rim + w[i] * pull)
		inner2.append(Vector2(inner[i].x, inner[i].z))
	var top_d := _cap(piece, inner2)
	var idx: PackedInt32Array = top_d.idx
	if idx.is_empty():
		_build_prism(piece, tri)
		return
	var top_p: PackedVector2Array = top_d.pts
	var cap3 := PackedVector3Array(inner)
	for k in range(rn, top_p.size()):
		cap3.append(Vector3(top_p[k].x, top, top_p[k].y))
	grid.append(rim)
	grid.append(inner)
	for L in grid.size() - 1:
		var lo: PackedVector3Array = grid[L]
		var hi: PackedVector3Array = grid[L + 1]
		var cap := L == grid.size() - 2
		for i in rn:
			var j := (i + 1) % rn
			var out: Vector3 = outs[i]
			if cap:
				out = out + Vector3.UP
			tri.call(lo[i], lo[j], hi[j], out)
			tri.call(lo[i], hi[j], hi[i], out)
	for k in range(0, idx.size(), 3):
		tri.call(cap3[idx[k]], cap3[idx[k + 1]], cap3[idx[k + 2]], Vector3.UP)


## How much of the rugged pull a point of a piece's outline takes (0..1). On a
## tier: none along its ways up (fading back in over 0.1 rad) and none on a cut
## more than 5 to 8 m inside its round foot (the tunnel's walls, a cave's slot).
static func _rug_weight(q: Vector2, c: Vector2, t) -> float:
	if t == null:
		return 1.0
	var rel := q - c
	var a := rel.angle()
	var w := 1.0
	for arc in t.get("smooth", []):
		var d := absf(wrapf(a - float(arc[0]), -PI, PI))
		w = minf(w, smoothstep(float(arc[1]) + 0.02, float(arc[1]) + 0.12, d))
	var inside := wall(t, a, -float(t.bury)) - rel.length()
	return w * (1.0 - smoothstep(5.0, 8.0, inside))


const TOP_CELL := 4.0         ## top_surface()'s grid, metres a cell

## The rock's tops (the triangles build() makes facing up: every shelf, ramp,
## stair and block, so exactly what the trimesh has to stand on, without its walls)
## binned on a TOP_CELL grid across the plan's frame, for the ship's ground and
## what a ship hits: { verts (three a triangle), bots (the piece's bottom under each
## corner), lean (four a triangle: the lean's centre x, z, its k and bury), origin,
## w, h (the grid's corner and size in cells), start, items (cell c's triangles
## are items[start[c]] .. items[start[c + 1] - 1]), cell_top (each cell's highest
## top), reach (how far from the frame's centre any top goes),
## height (the highest) }. A triangle is binned where its piece's foot is (a
## leaning wall stands out further low down than its top).
## Made once a plan on a worker thread (top_job), this waits for it.
static func top_surface(p: Dictionary) -> Dictionary:
	var job := top_job(p)
	job.done(true)
	return job.surface


## A plan's top_surface() being made on a worker thread: columns() starts one, so
## setting the ground up never waits on it (it costs about as much as the mesh).
## done() is true once `surface` is there; until then the tiers' columns stand in.
class TopJob extends RefCounted:
	var surface: Dictionary = {}
	var task := -1

	func done(wait: bool = false) -> bool:
		if task >= 0 and (wait or WorkerThreadPool.is_task_completed(task)):
			WorkerThreadPool.wait_for_task_completion(task)
			task = -1
		return task < 0


## The plan's TopJob, started the first time it is asked for (kept on the plan;
## plans are made once a session).
static func top_job(p: Dictionary) -> TopJob:
	if p.has("_top_job"):
		return p._top_job
	var job := TopJob.new()
	p["_top_job"] = job
	job.task = WorkerThreadPool.add_task(func() -> void: job.surface = _make_top_surface(p), false, "mountain tops")
	return job


static func _make_top_surface(p: Dictionary) -> Dictionary:
	var tt := _top_tris(p)
	var verts: PackedVector3Array = tt.verts
	var lean: PackedFloat32Array = tt.lean
	var nt := verts.size() / 3
	# Where each corner's piece stands at its foot (its outline before the lean
	# draws it in), for the bins.
	var feet := PackedVector2Array()
	feet.resize(verts.size())
	for t in nt:
		var lk := lean[t * 4 + 2]
		var lc := Vector2(lean[t * 4], lean[t * 4 + 1])
		var grow := 1.0
		if lk > 0.0:
			grow = 1.0 / maxf(0.05, 1.0 - lk * (verts[t * 3].y + lean[t * 4 + 3]))
		for m in 3:
			var q := verts[t * 3 + m]
			feet[t * 3 + m] = lc + (Vector2(q.x, q.z) - lc) * grow
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var reach := 0.0
	var height := 0.0
	for q in verts:
		reach = maxf(reach, q.x * q.x + q.z * q.z)
		height = maxf(height, q.y)
	for q in feet:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	if nt == 0:
		lo = Vector2.ZERO
		hi = Vector2.ZERO
	var w := floori((hi.x - lo.x) / TOP_CELL) + 1
	var h := floori((hi.y - lo.y) / TOP_CELL) + 1
	# The cells each triangle crosses, row by row (its span across each row's band,
	# not its bounding box: a shelf's top is long thin triangles corner to corner),
	# counted per cell, then the lists packed end to end.
	var spans := PackedInt32Array()           # per row crossed: triangle, row, first cell, last cell
	var start := PackedInt32Array()
	start.resize(w * h + 1)
	for t in nt:
		# Corners by z (v0 lowest), in cells from the grid's corner.
		var v0 := (feet[t * 3] - lo) / TOP_CELL
		var v1 := (feet[t * 3 + 1] - lo) / TOP_CELL
		var v2 := (feet[t * 3 + 2] - lo) / TOP_CELL
		if v1.y < v0.y:
			var sw := v0
			v0 = v1
			v1 = sw
		if v2.y < v1.y:
			var sw := v1
			v1 = v2
			v2 = sw
		if v1.y < v0.y:
			var sw := v0
			v0 = v1
			v1 = sw
		for cz in range(floori(v0.y), floori(v2.y) + 1):
			# The triangle's x across this row: the long edge v0-v2 and the short
			# ones (v0-v1 below v1, v1-v2 above) at the row's two edges, and v1.
			var za := maxf(float(cz), v0.y)
			var zb := minf(float(cz + 1), v2.y)
			var xa := _edge_x(v0, v2, za)
			var xb := _edge_x(v0, v2, zb)
			var sa := _edge_x(v0, v1, za) if za <= v1.y else _edge_x(v1, v2, za)
			var sb := _edge_x(v0, v1, zb) if zb <= v1.y else _edge_x(v1, v2, zb)
			var x_lo := minf(minf(xa, xb), minf(sa, sb))
			var x_hi := maxf(maxf(xa, xb), maxf(sa, sb))
			if v1.y >= za and v1.y <= zb:
				x_lo = minf(x_lo, v1.x)
				x_hi = maxf(x_hi, v1.x)
			var x0 := clampi(floori(x_lo - 0.001), 0, w - 1)
			var x1 := clampi(floori(x_hi + 0.001), 0, w - 1)
			spans.append_array([t, clampi(cz, 0, h - 1), x0, x1])
			for cx in range(x0, x1 + 1):
				start[clampi(cz, 0, h - 1) * w + cx + 1] += 1
	for i in w * h:
		start[i + 1] += start[i]
	var fill := start.duplicate()
	var items := PackedInt32Array()
	items.resize(start[w * h])
	var cell_top := PackedFloat32Array()      # the highest top binned in each cell
	cell_top.resize(w * h)
	cell_top.fill(-INF)
	for k in range(0, spans.size(), 4):
		var row := spans[k + 1] * w
		var t := spans[k]
		var ty := maxf(verts[t * 3].y, maxf(verts[t * 3 + 1].y, verts[t * 3 + 2].y))
		for cx in range(spans[k + 2], spans[k + 3] + 1):
			items[fill[row + cx]] = t
			fill[row + cx] += 1
			cell_top[row + cx] = maxf(cell_top[row + cx], ty)
	return { "verts": verts, "bots": tt.bots, "lean": lean, "origin": lo, "w": w, "h": h,
		"start": start, "items": items, "cell_top": cell_top, "reach": sqrt(reach), "height": height }


## x where the edge p0-p1 (x, z) is at z (clamped onto it).
static func _edge_x(p0: Vector2, p1: Vector2, z: float) -> float:
	var dz := p1.y - p0.y
	if dz < 1e-9:
		return p0.x
	return p0.x + (p1.x - p0.x) * clampf((z - p0.y) / dz, 0.0, 1.0)


## build()'s up-facing triangles alone: each piece's top (its outline drawn in by
## the lean at its top's height) and each ramp strip's top, with the piece's bottom
## under each corner and its lean (see top_surface). { verts, bots, lean }.
static func _top_tris(p: Dictionary) -> Dictionary:
	var out := PackedVector3Array()
	var bots := PackedFloat32Array()
	var lean := PackedFloat32Array()
	for piece in p.pieces:
		var y0 := float(piece.y0)
		if piece.has("strip"):
			var inner: PackedVector3Array = piece.strip.inner
			var outer: PackedVector3Array = piece.strip.outer
			for i in inner.size() - 1:
				out.append_array([outer[i], outer[i + 1], inner[i + 1], outer[i], inner[i + 1], inner[i]])
				for k in 2:
					bots.append_array([y0, y0, y0])
					lean.append_array([0.0, 0.0, 0.0, 0.0])
			continue
		var poly: PackedVector2Array = piece.poly
		var n := poly.size()
		if n < 3:
			continue
		var tops: Array = piece.tops
		var pb: Array = piece.get("bots", [])
		var ln: Dictionary = piece.get("lean", {})
		var lc := Vector2.ZERO
		var lk := 0.0
		var lb := 0.0
		if not ln.is_empty():
			lc = ln.c
			lk = float(ln.k)
			lb = float(ln.bury)
		var cap := _cap(piece, poly)
		var cp: PackedVector2Array = cap.pts
		var idx: PackedInt32Array = cap.idx
		for i in idx:
			var yy := float(tops[i % n] if tops.size() == n else tops[0])
			var q := lc + (cp[i] - lc) * (1.0 - lk * (yy + lb))
			out.append(Vector3(q.x, yy, q.y))
			bots.append(float(pb[i % n]) if pb.size() == n else y0)
		for k in idx.size() / 3:
			lean.append_array([lc.x, lc.y, lk, lb])
	return { "verts": out, "bots": bots, "lean": lean }


## The highest rock top straight under (x, z) in the plan's frame no higher than
## `below` (a roof over a cave or the tunnel is not the floor), or -INF.
static func top_at(s: Dictionary, x: float, z: float, below: float) -> float:
	var o: Vector2 = s.origin
	var cx := floori((x - o.x) / TOP_CELL)
	var cz := floori((z - o.y) / TOP_CELL)
	var w: int = s.w
	if cx < 0 or cz < 0 or cx >= w or cz >= int(s.h):
		return -INF
	var start: PackedInt32Array = s.start
	var items: PackedInt32Array = s.items
	var verts: PackedVector3Array = s.verts
	var ci := cz * w + cx
	var best := -INF
	for k in range(start[ci], start[ci + 1]):
		var t := items[k]
		var a := verts[t * 3]
		var b := verts[t * 3 + 1]
		var c := verts[t * 3 + 2]
		var e0x := b.x - a.x
		var e0z := b.z - a.z
		var e1x := c.x - a.x
		var e1z := c.z - a.z
		var den := e0x * e1z - e1x * e0z
		if absf(den) < 1e-9:
			continue
		var px := x - a.x
		var pz := z - a.z
		var u := (px * e1z - e1x * pz) / den
		var v := (e0x * pz - px * e0z) / den
		if u < -1e-5 or v < -1e-5 or u + v > 1.00001:
			continue
		var y := a.y + u * (b.y - a.y) + v * (c.y - a.y)
		if y <= below and y > best:
			best = y
	return best


## A sphere of radius r at (x, y, z) in the plan's frame against the rock: true
## when its centre is inside a piece (under its top, its bottom less than r over
## the centre), or a point of a ring round it at r is in rock standing over both
## `wall_y` and the sphere's lower half (y - r / 2) with its bottom under y + r.
## A piece is its prism from bottom to top, its outline drawn in by its lean at
## the lowest height the two share (a leaning wall is wider down low). The
## triangles near it are gathered once and tested against every point.
static func sphere_hits(s: Dictionary, x: float, y: float, z: float, r: float, wall_y: float) -> bool:
	var o: Vector2 = s.origin
	var w: int = s.w
	var gh: int = s.h
	var x0 := maxi(floori((x - r - o.x) / TOP_CELL), 0)
	var x1 := mini(floori((x + r - o.x) / TOP_CELL), w - 1)
	var z0 := maxi(floori((z - r - o.y) / TOP_CELL), 0)
	var z1 := mini(floori((z + r - o.y) / TOP_CELL), gh - 1)
	if x0 > x1 or z0 > z1:
		return false
	var start: PackedInt32Array = s.start
	var items: PackedInt32Array = s.items
	var cell_top: PackedFloat32Array = s.cell_top
	var verts: PackedVector3Array = s.verts
	var bots: PackedFloat32Array = s.bots
	var lean: PackedFloat32Array = s.lean
	var ring_lo := maxf(y - r * 0.5, wall_y)
	var need := minf(y, ring_lo)          # no top at or under this can be hit
	var hi := y + r
	# The centre, then HIT_RING points round it.
	var px := PackedFloat32Array([x])
	var pz := PackedFloat32Array([z])
	for k in HIT_RING:
		var a := TAU * float(k) / float(HIT_RING)
		px.append(x + cos(a) * r)
		pz.append(z + sin(a) * r)
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			var ci := cz * w + cx
			if cell_top[ci] <= need:
				continue
			for k in range(start[ci], start[ci + 1]):
				var t := items[k]
				var a := verts[t * 3]
				var b := verts[t * 3 + 1]
				var c := verts[t * 3 + 2]
				if maxf(a.y, maxf(b.y, c.y)) <= need:
					continue
				var b_lo := minf(bots[t * 3], minf(bots[t * 3 + 1], bots[t * 3 + 2]))
				if b_lo >= hi:
					continue
				var e0x := b.x - a.x
				var e0z := b.z - a.z
				var e1x := c.x - a.x
				var e1z := c.z - a.z
				var den := e0x * e1z - e1x * e0z
				if absf(den) < 1e-9:
					continue
				var lk := lean[t * 4 + 2]
				var lcx := lean[t * 4]
				var lcz := lean[t * 4 + 1]
				var f_c := 1.0                  # the lean's pull at the centre's height and the ring's
				var f_r := 1.0
				if lk > 0.0:
					var lb := lean[t * 4 + 3]
					var top_s := 1.0 - lk * (a.y + lb)
					f_c = top_s / maxf(0.05, 1.0 - lk * (clampf(y, b_lo, a.y) + lb))
					f_r = top_s / maxf(0.05, 1.0 - lk * (clampf(y - r * 0.5, b_lo, a.y) + lb))
				for i in px.size():
					var f := f_c if i == 0 else f_r
					var qx := lcx + (px[i] - lcx) * f - a.x
					var qz := lcz + (pz[i] - lcz) * f - a.z
					var u := (qx * e1z - e1x * qz) / den
					var v := (e0x * qz - qx * e0z) / den
					if u < -1e-5 or v < -1e-5 or u + v > 1.00001:
						continue
					var top := a.y + u * (b.y - a.y) + v * (c.y - a.y)
					var bot := bots[t * 3] + u * (bots[t * 3 + 1] - bots[t * 3]) + v * (bots[t * 3 + 2] - bots[t * 3])
					if bot < hi and top > (y if i == 0 else ring_lo):
						return true
	return false


const HIT_RING := 8      ## points round a sphere's middle tested against the rock's walls


## A ramp's faces: its top in quads along the strip, its outer and inner sides
## down to y0, and both ends.
static func _build_strip(piece: Dictionary, tri: Callable) -> void:
	var inner: PackedVector3Array = piece.strip.inner
	var outer: PackedVector3Array = piece.strip.outer
	var y0 := float(piece.y0)
	var down := func(q: Vector3) -> Vector3: return Vector3(q.x, y0, q.z)
	var n := inner.size()
	for i in n - 1:
		var i0 := inner[i]
		var i1 := inner[i + 1]
		var o0 := outer[i]
		var o1 := outer[i + 1]
		tri.call(o0, o1, i1, Vector3.UP)
		tri.call(o0, i1, i0, Vector3.UP)
		var out := Vector3(o0.x - i0.x, 0.0, o0.z - i0.z).normalized()
		tri.call(down.call(o0), down.call(o1), o1, out)
		tri.call(down.call(o0), o1, o0, out)
		tri.call(down.call(i0), down.call(i1), i1, -out)
		tri.call(down.call(i0), i1, i0, -out)
	for e in [[0, 1], [n - 1, n - 2]]:
		var i0 := inner[e[0]]
		var o0 := outer[e[0]]
		var back := (inner[e[0]] - inner[e[1]])
		back.y = 0.0
		back = back.normalized()
		tri.call(down.call(i0), down.call(o0), o0, back)
		tri.call(down.call(i0), o0, i0, back)


## A jagged outline round c: `points` corners at radius r +- jag, a little uneven
## in angle, so the walls read as broken columns.
static func _jagged(c: Vector2, r: float, points: int, jag: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points:
		var a := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(points)
		out.append(c + Vector2.from_angle(a) * (r + rng.randf_range(-jag, jag)))
	return out


## A tier's outline at its foot: its lobed wall, broken by jag, with every third
## corner set in further so the cliff reads as columns (the flutes between them).
## Along the tier's ways up (`smooth` arcs) the wall is exact and closely sampled,
## so a ramp or a jump stair meets it with no gap and is never swallowed by it.
static func _outline(t: Dictionary, points: int, jag: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var c: Vector2 = t.centre
	var b := float(t.bury)
	var corners: Array = []       # [angle, radius]
	for i in points:
		var a := TAU * (float(i) + rng.randf_range(-0.25, 0.25)) / float(points)
		var r := wall(t, a, -b) + rng.randf_range(-jag, jag) * 0.6
		if i % 3 == 0:
			r -= jag * rng.randf_range(0.6, 1.4)
		if not _in_arcs(t.smooth, a, 0.06):
			corners.append([wrapf(a, 0.0, TAU), r])
	for arc in t.smooth:
		var half := float(arc[1]) + 0.06
		var n := int(ceil(half * 2.0 / 0.04))
		for i in n + 1:
			var a := float(arc[0]) - half + half * 2.0 * float(i) / float(n)
			corners.append([wrapf(a, 0.0, TAU), wall(t, a, -b)])
	corners.sort_custom(func(p, q): return float(p[0]) < float(q[0]))
	var out := PackedVector2Array()
	for cr in corners:
		out.append(c + Vector2.from_angle(float(cr[0])) * float(cr[1]))
	return out


## A ramp against tier t's wall ending at angle a, from h0 at its foot up to the
## shelf. It follows the wall round (the lobes bulge in and out, so a straight
## ramp would run into the cliff): sampled every metre and a half, its inner edge
## 4 m into the wall at that height and its outer edge `width` out, rising at
## `slope_deg` with a flat `landing` at the top. A buttress from the sand up, so
## it never floats over a lower shelf's edge. { strip: { inner, outer } (low end
## first), poly (its outline, for keep-clear zones), y0, arc }.
static func _ramp(t: Dictionary, a: float, h0: float, cfg: Dictionary) -> Dictionary:
	var h1 := float(t.top)
	var width := float(cfg.get("width", 6.0))
	var slope := tan(deg_to_rad(float(cfg.get("slope_deg", 28.0))))
	var landing := float(cfg.get("landing", 3.0))
	var c: Vector2 = t.centre
	var hi := h1 - 0.04          # 4 cm under the shelf where they meet, so faces never fight
	var ds := 1.5
	var inner := PackedVector3Array()
	var outer := PackedVector3Array()
	var phi := a + landing / wall(t, a, h1)
	var s := 0.0
	var h := hi
	var phi_top := phi
	while true:
		var w := wall(t, phi, h)
		var dir := Vector2.from_angle(phi)
		var pi_ := c + dir * (w - 4.0)
		var po := c + dir * (w + width)
		inner.append(Vector3(pi_.x, h, pi_.y))
		outer.append(Vector3(po.x, h, po.y))
		if h <= h0:
			break
		s += ds
		h = maxf(h0, hi - maxf(0.0, s - landing) * slope)
		phi -= ds / (w + (width - 4.0) * 0.5)
	inner.reverse()
	outer.reverse()
	var poly := PackedVector2Array()
	for q in inner:
		poly.append(Vector2(q.x, q.z))
	for i in range(outer.size() - 1, -1, -1):
		poly.append(Vector2(outer[i].x, outer[i].z))
	# The wall stays smooth past both ends (the way onto its foot, off its top).
	var wr := wall(t, a, h1)
	var arc := [(phi + phi_top) * 0.5, (phi_top - phi) * 0.5 + 7.0 / wr]
	return { "strip": { "inner": inner, "outer": outer }, "poly": poly, "y0": -float(t.bury), "tops": [h0], "arc": arc }


## A stair of rock columns up tier t's wall from angle a, one jump (0.45 m)
## apart, round the wall from one jump under its shelf (at a) down to h0. Spaced
## along the wall itself (its lobes too), each column standing into the wall at
## its own height (the wall leans in): no gap to jump. { blocks, arc }.
static func _scramble(t: Dictionary, a: float, h0: float, cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var h1 := float(t.top)
	var rise := float(cfg.get("rise", 0.45))
	var size := float(cfg.get("size", 2.6))
	var blocks: Array = []
	var n := int(ceil((h1 - h0) / rise)) - 1
	if n <= 0:
		return { "blocks": blocks, "arc": [a, 0.0] }
	var c: Vector2 = t.centre
	var ca := a
	for j in range(n - 1, -1, -1):          # the highest first, nearest a
		var h := h0 + rise * float(j + 1)
		var w := wall(t, ca, h)
		var at := c + Vector2.from_angle(ca) * (w + size * 0.3)
		var poly := PackedVector2Array()
		var spin := rng.randf_range(-0.3, 0.3)
		for k in 4:
			var pa := ca + spin + TAU * (float(k) + 0.5) / 4.0
			poly.append(at + Vector2.from_angle(pa) * size * 0.62 * rng.randf_range(0.95, 1.05))
		blocks.append({ "poly": poly, "y0": -float(t.bury), "tops": [h] })
		ca += size * 0.8 / w
	return { "blocks": blocks, "arc": [(a + ca) * 0.5, (ca - a) * 0.5 + 5.0 / float(t.radius)] }


## The keep-clear zones of a way's pieces: each grown by `clear`, a ramp's foot
## reaching 5 m further along (the way onto it).
static func _way_zones(way_pieces: Array, clear: float) -> Array:
	var out: Array = []
	for piece in way_pieces:
		var poly: PackedVector2Array = piece.poly
		var grown := Geometry2D.offset_polygon(poly, clear)
		if piece.has("strip"):
			# The way onto its foot: a pad 5 m on along the wall from the low end.
			var inner: PackedVector3Array = piece.strip.inner
			var outer: PackedVector3Array = piece.strip.outer
			var i0 := Vector2(inner[0].x, inner[0].z)
			var o0 := Vector2(outer[0].x, outer[0].z)
			var back := (i0 - Vector2(inner[1].x, inner[1].z)).normalized() * 5.0
			var pad := Geometry2D.offset_polygon(PackedVector2Array([i0, o0, o0 + back, i0 + back]), clear)
			if not pad.is_empty():
				out.append(_zone(pad[0]))
		if not grown.is_empty():
			out.append(_zone(grown[0]))
	return out


static func _crosses(zones: Array, new_zones: Array) -> bool:
	for z in new_zones:
		if _blocks_way(zones, z.poly):
			return true
	return false


## A way's keep-clear zone: its outline, centre and reach (for a quick test first).
static func _zone(poly: PackedVector2Array) -> Dictionary:
	var c := Vector2.ZERO
	for q in poly:
		c += q
	c /= float(poly.size())
	var r := 0.0
	for q in poly:
		r = maxf(r, c.distance_to(q))
	return { "poly": poly, "c": c, "r": r }


## True when `poly` would stand on a ramp, a stair or the way onto one.
static func _blocks_way(zones: Array, poly: PackedVector2Array) -> bool:
	var z := _zone(poly)
	for zone in zones:
		if (zone.c as Vector2).distance_to(z.c) > float(zone.r) + float(z.r):
			continue
		if not Geometry2D.intersect_polygons(poly, zone.poly).is_empty():
			return true
	return false


static func _in_arcs(arcs: Array, a: float, margin: float) -> bool:
	for arc in arcs:
		if absf(wrapf(a - float(arc[0]), -PI, PI)) < float(arc[1]) + margin:
			return true
	return false


## The cave's floor plan: a slot from outside the foot inward, ending in a round
## room, at angle a of the first tier.
static func _cave_slot(t: Dictionary, a: float, cfg: Dictionary) -> PackedVector2Array:
	var mouth := float(cfg.get("mouth", 6.0))
	var depth := float(cfg.get("depth", 28.0))
	var room := float(cfg.get("room", 7.0))
	var c: Vector2 = t.centre
	var far: float = Array(t.table).max()
	var radial := Vector2.from_angle(a)
	var side := Vector2.from_angle(a + PI * 0.5) * mouth * 0.5
	var outer: Vector2 = c + radial * (far + 8.0)    # past the furthest lobe
	var inner := c + radial * (_lobed(t, a) - depth)
	var slot := PackedVector2Array([outer - side, outer + side, inner + side, inner - side])
	var ring := PackedVector2Array()
	for i in 10:
		ring.append(inner + Vector2.from_angle(TAU * float(i) / 10.0) * room)
	var merged := Geometry2D.merge_polygons(slot, ring)
	return merged[0] if merged.size() == 1 else slot


static func _near(angles: Array, a: float, within: float) -> bool:
	for b in angles:
		if absf(wrapf(a - float(b), -PI, PI)) < within:
			return true
	return false
