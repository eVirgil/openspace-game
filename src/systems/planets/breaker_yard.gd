extends RefCounted
## Issue #1015: the breaker yard on AZ-406's dock (town_kit.json domes
## salvage_hall). A big piece of a wrecked cruiser's hull lies face down in the
## salvage dome, torn open on the side toward the gate: an arch of plates over
## decks at several heights, ribs showing where the plates are gone, one end a
## bulkhead and the other cut open. A tall scaffold stands at its open side, one
## long ladder straight up its front to the top and short ones up through it level
## by level, with bridges across onto the decks. Plates hang off the decks' edges
## on chains, rust streaks the plating, and cut plates, scrap bins and carts stand
## about the floor.
##
## Everything is measured from the fill's "hull" block, in the dome's own frame:
## a toward the gate, b across it, y up (TownGen._dl). `layout` is the part both
## sides agree on: the floors you walk (decks, bridges, scaffold levels), the
## walls you can't walk through and the ladders, which TownGen turns into town
## boxes and AsteroidWorld registers with Ladders. The rest is look only, drawn
## here in the field wrecks' own metal (wreck_metal.gdshader through WorldScenery's
## plate merge, so the scorch, rust and chipped paint match the wrecks out on the
## rocks) and a few flat materials, one mesh per material (render rules 1 to 3).
##
##     var y := BreakerYard.new(hull_cfg, center, gate)
##     y.build()
##     y.add_scrap(mn, mx, "bin")
##     y.commit(parent, mats)
##     for s in y.ladder_specs(): Ladders.add(anchor, s)

const Ladders := preload("res://src/systems/world/ladders.gd")
const Layout := preload("res://src/systems/planets/breaker_yard_layout.gd")
const WRECK_SHADER := preload("res://src/systems/look/shaders/wreck_metal.gdshader")

## wreck_metal's finishes (WorldScenery: hull, rib, scorch, deck).
const HULL := 0
const RIB := 1
const SCORCH := 2
const DECK := 5
## The wreck shader's weather is laid out for a 600 m cruiser; this hull is
## measured that much bigger in it so its scorch and rust come up at this size,
## and its open side (+a) wears the breach's burn.
const WEATHER_SCALE := 2.5

## The colours (render rule 2: a short list, never random per piece).
const CUT := Color("#1c1e1f")
const HAZARD := Color("#c9a227")
const RUST := Color("#7a3d1a")
const SOOT := Color("#141414")
const STEEL := Color("#8a8f91")
const WOOD := Color("#6b5235")
const PAINT := Color("#46503e")
const LAMP := Color("#ffd9a0")

const RUNG := 0.3

var cfg: Dictionary
var lay: Dictionary                 ## Layout.layout(cfg)
var frame: Transform3D              ## dome-local (a, y, b) to the town's frame
var plates := 0                     ## hull plates laid (tests, review)
var ribs := 0
var hanging := 0
var props := 0

var _plates := { HULL: [], RIB: [], SCORCH: [], DECK: [] }   ## finish -> [[arrays, xf]]
var _cut := PrimBatch.new()
var _hazard := PrimBatch.new()
var _rust := PrimBatch.new()
var _soot := PrimBatch.new()
var _steel := PrimBatch.new()
var _wood := PrimBatch.new()
var _paint := PrimBatch.new()
var _lamp := PrimBatch.new()
var _shell: Array = []              ## [xf, size] of each plate laid on the arch (for the streaks)
var _lamps: Array = []              ## lamp positions in the town's frame
var _rng := RandomNumberGenerator.new()

static var _cyl: CylinderMesh       ## a unit cylinder along y (wheels)


func _init(hull: Dictionary, center: Vector3, gate: Vector2) -> void:
	cfg = hull
	lay = Layout.layout(hull)
	var ga := Vector3(gate.x, 0, gate.y).normalized()
	frame = Transform3D(Basis(ga, Vector3.UP, ga.cross(Vector3.UP)), center)
	_rng.seed = int(hull.get("seed", 1015))
	if _cyl == null:
		_cyl = CylinderMesh.new()
		_cyl.top_radius = 0.5
		_cyl.bottom_radius = 0.5
		_cyl.height = 1.0
		_cyl.radial_segments = 8


## The ladders as Ladders specs in the town's frame (AsteroidWorld adds them).
func ladder_specs() -> Array:
	var out: Array = []
	for l in lay.ladders:
		out.append(Ladders.spec(frame * (l.foot as Vector3), frame.basis * (l.fwd as Vector3), float(l.h)))
	return out


# ------------------------------------------------------------------ drawing

## Draws the hull, its decks and bridges, the scaffold and its ladders, the hanging
## plates, the streaks and the work lamps.
func build() -> void:
	_shell_plates()
	_ribs()
	_bulkhead()
	for f in lay.floors:
		match str(f.draw):
			"deck":
				_deck(f)
			"bridge":
				_bridge(f)
	_scaffold()
	for l in lay.ladders:
		_ladder(l)
	_hanging()
	_streaks()
	for lp in cfg.get("lamps", []):
		var at := Vector3(float(lp[0]), float(lp[2]), float(lp[1]))
		_box(_lamp, Vector3(0.9, 0.25, 0.5), at)
		_box(_steel, Vector3(0.05, 1.6, 0.05), at + Vector3(0, 0.9, 0))
		_lamps.append(frame * at)


## A point on the arch's centre line at angle `t` (0: the open side's foot, PI:
## the back's foot), as (a, y).
func _on_arch(t: float) -> Vector2:
	var r := Layout.arch(cfg)
	return Vector2(float(r.ac) + float(r.ha) * cos(t), float(r.h) * sin(t))


## The arch's outward normal at angle t, as (a, y).
func _out_at(t: float) -> Vector2:
	var r := Layout.arch(cfg)
	return Vector2(cos(t) / float(r.ha), sin(t) / float(r.h)).normalized()


## A box from (a, y) p0 to p1 along the arch, `thick` deep (inward of the line by
## `inset`) and `width` along b, centred at b.
func _arch_xf(p0: Vector2, p1: Vector2, n: Vector2, inset: float, b: float) -> Transform3D:
	var d := (p1 - p0).normalized()
	var x := Vector3(d.x, d.y, 0)
	var y := Vector3(n.x, n.y, 0)
	var mid := (p0 + p1) * 0.5 - n * inset
	return Transform3D(Basis(x, y, x.cross(y)), Vector3(mid.x, mid.y, b))


## The plating: rows round the arch, each cut along b into segments. The open
## side is torn away up to a ragged line (each segment its own height), a few
## plates are missing elsewhere so the ribs show, and the open end's plates stop
## short, ragged. The torn line wears a dark cut edge, hazard paint on alternate
## segments; the open end a cut edge and hazard paint on every row.
func _shell_plates() -> void:
	var r := Layout.arch(cfg)
	var rows := int(cfg.get("rows", 16))
	var seg := float(cfg.get("segment_m", 5.0))
	var torn := deg_to_rad(float(cfg.get("torn_deg", 66.0)))
	var jitter := deg_to_rad(float(cfg.get("torn_jitter_deg", 14.0)))
	var holes := float(cfg.get("holes", 0.07))
	var th := float(r.plate)
	var b0 := float(r.b0)
	var b1 := float(r.b1)
	var open_b1 := str(cfg.get("open_end", "b1")) == "b1"
	var nseg := int(ceil((b1 - b0) / seg))
	for j in nseg:
		var sb0 := b0 + j * seg
		var sb1 := minf(sb0 + seg, b1)
		var tear := torn + _rng.randf() * jitter
		var lowest := -1
		for k in rows:
			var t0 := PI * k / rows
			var t1 := PI * (k + 1) / rows
			if t0 < tear:
				continue
			if lowest >= 0 and k < rows - 1 and _rng.randf() < holes:
				continue
			var e0 := sb0
			var e1 := sb1
			var at_end := (j == nseg - 1 and open_b1) or (j == 0 and not open_b1)
			if at_end:
				var short := _rng.randf_range(0.0, seg * 0.7)
				if open_b1:
					e1 -= short
				else:
					e0 += short
			var p0 := _on_arch(t0)
			var p1 := _on_arch(t1)
			var n := _out_at((t0 + t1) * 0.5)
			var xf := _arch_xf(p0, p1, n, th * 0.5, (e0 + e1) * 0.5)
			var size := Vector3(p0.distance_to(p1) + 0.15, th, e1 - e0 + 0.04)
			_plate(SCORCH if _rng.randf() < float(cfg.get("scorched", 0.3)) else HULL, size, xf)
			_shell.append([xf, size])
			plates += 1
			if lowest < 0:
				lowest = k
				# The torn edge: a dark cut along the plate's lower side, paint on every other.
				var edge := _arch_xf(p0, p0 + (p1 - p0).normalized() * 0.3, n, th * 0.5, (e0 + e1) * 0.5)
				edge.origin += edge.basis.x * 0.15
				_box_xf(_cut, Vector3(0.3, th + 0.08, e1 - e0), edge)
				if j % 2 == 0:
					var paint := edge
					paint.origin += paint.basis.x * 0.45 + paint.basis.y * (th * 0.5 + 0.02)
					_box_xf(_hazard, Vector3(0.35, 0.03, e1 - e0 - 0.4), paint)
			if at_end:
				var cut := xf
				var e := e1 if open_b1 else e0
				cut.origin.z = e
				_box_xf(_cut, Vector3(size.x, th + 0.06, 0.12), cut)
				cut.origin += cut.basis.y * (th * 0.5 + 0.02) - Vector3(0, 0, 0.35 if open_b1 else -0.35)
				_box_xf(_hazard, Vector3(size.x - 0.2, 0.03, 0.3), cut)


## The frames: an arch every rib_m along b on the plating's inside, each from
## somewhere over the open side (broken off there) down to the back's foot.
func _ribs() -> void:
	var r := Layout.arch(cfg)
	var step := float(cfg.get("rib_m", 5.0))
	var rib: Array = cfg.get("rib", [0.5, 0.9])
	var torn := float(cfg.get("torn_deg", 66.0))
	var b := float(r.b0) + step * 0.5
	var pieces := 24
	while b < float(r.b1):
		var start := deg_to_rad(_rng.randf_range(25.0, torn + 4.0))
		var finish := SCORCH if _rng.randf() < 0.65 else HULL
		for k in pieces:
			var t0 := PI * k / pieces
			var t1 := PI * (k + 1) / pieces
			if t1 <= start:
				continue
			t0 = maxf(t0, start)
			var p0 := _on_arch(t0)
			var p1 := _on_arch(t1)
			var n := _out_at((t0 + t1) * 0.5)
			_plate(finish, Vector3(p0.distance_to(p1) + 0.12, float(rib[1]), float(rib[0])),
				_arch_xf(p0, p1, n, float(r.plate) + float(rib[1]) * 0.5, b))
		ribs += 1
		b += step


## The closed end: a bulkhead of slabs across the arch, part scorched, a few gone.
func _bulkhead() -> void:
	var r := Layout.arch(cfg)
	var at := float(r.b0) if str(cfg.get("open_end", "b1")) == "b1" else float(r.b1)
	var step := 1.25
	var y := 0.0
	while y < float(r.h) - 0.5:
		var t := clampf((y + step * 0.5) / float(r.h), 0.0, 1.0)
		var w := float(r.ha) * sqrt(1.0 - t * t) + 0.2
		var lo := float(r.ac) - w
		var piece := (w * 2.0) / 4.0
		for k in 4:
			if y > 4.0 and _rng.randf() < 0.06:
				continue
			_plate(SCORCH if _rng.randf() < 0.35 else HULL, Vector3(piece + 0.05, step + 0.05, 0.6), Transform3D(Basis.IDENTITY,
				Vector3(lo + piece * (k + 0.5), y + step * 0.5, at)))
		y += step
	# The end frame: a heavy rib round the whole arch, over the slabs' stepped edge.
	var pieces := 32
	for k in pieces:
		var t0 := PI * k / pieces
		var t1 := PI * (k + 1) / pieces
		var p0 := _on_arch(t0)
		var p1 := _on_arch(t1)
		_plate(SCORCH, Vector3(p0.distance_to(p1) + 0.15, 1.8, 1.0), _arch_xf(p0, p1, _out_at((t0 + t1) * 0.5), 0.5, at))


## A deck: a walkway plate slab, beams under it across the hull, and hazard paint
## in stripes along its open front edge.
func _deck(f: Dictionary) -> void:
	var a0 := float(f.a0)
	var a1 := float(f.a1)
	var b0 := float(f.b0)
	var b1 := float(f.b1)
	var y := float(f.y)
	var t := float(Layout.THICK.deck)
	_plate(DECK, Vector3(a1 - a0, t, b1 - b0), Transform3D(Basis.IDENTITY, Vector3((a0 + a1) * 0.5, y - t * 0.5, (b0 + b1) * 0.5)))
	var b := b0 + 1.0
	while b < b1 - 0.5:
		_plate(RIB, Vector3(a1 - a0, 0.5, 0.3), Transform3D(Basis.IDENTITY, Vector3((a0 + a1) * 0.5, y - t - 0.25, b)))
		b += 4.0
	_box(_cut, Vector3(0.14, t + 0.04, b1 - b0), Vector3(a1, y - t * 0.5, (b0 + b1) * 0.5))
	var s := b0 + 0.5
	while s < b1 - 1.0:
		_box(_hazard, Vector3(0.16, t * 0.7, 1.0), Vector3(a1 + 0.02, y - t * 0.5, s + 0.5))
		s += 2.0


## A bridge: a walkway plate on beams, a railing each side.
func _bridge(f: Dictionary) -> void:
	var a0 := float(f.a0)
	var a1 := float(f.a1)
	var b0 := float(f.b0)
	var b1 := float(f.b1)
	var y := float(f.y)
	var t := float(Layout.THICK.bridge)
	var along_a := a1 - a0 >= b1 - b0
	_plate(DECK, Vector3(a1 - a0, t, b1 - b0), Transform3D(Basis.IDENTITY, Vector3((a0 + a1) * 0.5, y - t * 0.5, (b0 + b1) * 0.5)))
	var len := (a1 - a0) if along_a else (b1 - b0)
	for side in [0, 1]:
		var at := Vector3((a0 + a1) * 0.5, y, (b0 if side == 0 else b1)) if along_a else Vector3((a0 if side == 0 else a1), y, (b0 + b1) * 0.5)
		var rail := Vector3(len, 0.06, 0.06) if along_a else Vector3(0.06, 0.06, len)
		_box(_hazard, rail, at + Vector3(0, 1.05, 0))
		_box(_steel, rail, at + Vector3(0, 0.55, 0))
		var n := int(len / 1.5) + 1
		for k in n + 1:
			var u := -len * 0.5 + len * k / n
			_box(_steel, Vector3(0.06, 1.05, 0.06), at + (Vector3(u, 0.52, 0) if along_a else Vector3(0, 0.52, u)))


## The scaffold: poles on a grid of bays, ledgers round each level, boards (the
## levels as laid out, holes and all), toe boards and two rails round the outside
## (open where the long ladder comes up and where the bridges leave), and braces
## crossing each bay of its sides and front.
func _scaffold() -> void:
	var s: Dictionary = cfg.get("scaffold", {})
	if s.is_empty():
		return
	var at: Array = s.at
	var a0 := float(at[0])
	var a1 := float(at[1])
	var b0 := float(at[2])
	var b1 := float(at[3])
	var bay := float(s.get("bay_m", 2.0))
	var levels: Array = s.get("levels", [])
	var top := float(levels[-1]) if not levels.is_empty() else 0.0
	var lb := float(s.get("ladder_b", 1.0))
	var na := int(round((a1 - a0) / bay))
	var nb := int(round((b1 - b0) / bay))
	for i in na + 1:
		for j in nb + 1:
			var p := Vector3(a0 + (a1 - a0) * i / na, 0, b0 + (b1 - b0) * j / nb)
			_box(_steel, Vector3(0.09, top + 1.1, 0.09), p + Vector3(0, (top + 1.1) * 0.5, 0))
			_box(_steel, Vector3(0.3, 0.04, 0.3), p + Vector3(0, 0.02, 0))
	var bridged := {}
	for f in lay.floors:
		if str(f.draw) == "bridge" and float(f.a1) >= a0 - 0.1 and float(f.a1) <= a0 + 0.1:
			bridged[snappedf(float(f.y), 0.1)] = [float(f.b0), float(f.b1)]
	var ys: Array = [0.0]
	ys.append_array(levels)
	for li in levels.size():
		var y := float(levels[li])
		# Ledgers along every grid line at the level, under the boards.
		for i in na + 1:
			var a := a0 + (a1 - a0) * i / na
			_box(_steel, Vector3(0.07, 0.07, b1 - b0), Vector3(a, y - 0.27, (b0 + b1) * 0.5))
		for j in nb + 1:
			var b := b0 + (b1 - b0) * j / nb
			_box(_steel, Vector3(a1 - a0, 0.07, 0.07), Vector3((a0 + a1) * 0.5, y - 0.27, b))
		# Rails and toe boards round the outside, with their gaps.
		var gaps := { "a1": [lb - 0.6, lb + 0.6] }
		if bridged.has(snappedf(y, 0.1)):
			gaps["a0"] = bridged[snappedf(y, 0.1)]
		for side in ["a0", "a1", "b0", "b1"]:
			var along_b: bool = side == "a0" or side == "a1"
			var fixed: float = { "a0": a0, "a1": a1, "b0": b0, "b1": b1 }[side]
			var lo := b0 if along_b else a0
			var hi := b1 if along_b else a1
			var spans: Array = [[lo, hi]]
			if gaps.has(side):
				var g: Array = gaps[side]
				spans = [[lo, float(g[0])], [float(g[1]), hi]]
			for sp in spans:
				var l := float(sp[1]) - float(sp[0])
				if l < 0.1:
					continue
				var m := (float(sp[0]) + float(sp[1])) * 0.5
				var c := Vector3(fixed, 0, m) if along_b else Vector3(m, 0, fixed)
				var sz := Vector3(0.05, 0.05, l) if along_b else Vector3(l, 0.05, 0.05)
				_box(_steel, sz, c + Vector3(0, y + 1.0, 0))
				_box(_steel, sz, c + Vector3(0, y + 0.5, 0))
				_box(_hazard, Vector3(0.03, 0.15, l) if along_b else Vector3(l, 0.15, 0.03), c + Vector3(0, y + 0.075, 0))
		# Braces across the bays of the two ends and the front, the way alternating.
		var y0 := float(ys[li])
		for j in nb:
			_brace(Vector3(a1, y0, b0 + (b1 - b0) * j / nb), Vector3(a1, y, b0 + (b1 - b0) * (j + 1) / nb), (j + li) % 2 == 0)
		for i in na:
			for b in [b0, b1]:
				_brace(Vector3(a0 + (a1 - a0) * i / na, y0, b), Vector3(a0 + (a1 - a0) * (i + 1) / na, y, b), (i + li) % 2 == 0)
	for f in lay.floors:
		if str(f.draw) == "scaffold":
			var y := float(f.y)
			_box(_wood, Vector3(float(f.a1) - float(f.a0), 0.06, float(f.b1) - float(f.b0)),
				Vector3((float(f.a0) + float(f.a1)) * 0.5, y - 0.03, (float(f.b0) + float(f.b1)) * 0.5))


## A diagonal tube across one bay, corner to corner (`flip`: the other diagonal).
func _brace(lo: Vector3, hi: Vector3, flip: bool) -> void:
	var p := lo
	var q := hi
	if flip:
		p = Vector3(hi.x, lo.y, hi.z)
		q = Vector3(lo.x, hi.y, lo.z)
	var d := q - p
	var y := d.normalized()
	var x := y.cross(Vector3.UP).normalized() if absf(y.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	_box_xf(_steel, Vector3(0.05, d.length(), 0.05), Transform3D(Basis(x, y, x.cross(y)), (p + q) * 0.5))


## A ladder's rails and rungs, the rails standing a metre past the floor it climbs to.
func _ladder(l: Dictionary) -> void:
	var foot: Vector3 = l.foot
	var fwd: Vector3 = l.fwd
	var side := fwd.cross(Vector3.UP).normalized()
	var h := float(l.h)
	for s in [-0.3, 0.3]:
		_box(_steel, Vector3(0.07, h + 1.0, 0.07), foot + side * s + Vector3(0, (h + 1.0) * 0.5, 0))
	var k := 0
	while RUNG * (k + 1) < h + 0.9:
		_box(_hazard if bool(l.get("long", false)) and k % 10 == 9 else _steel,
			Vector3(0.05, 0.05, 0.6) if absf(side.z) > 0.5 else Vector3(0.6, 0.05, 0.05), foot + Vector3(0, RUNG * (k + 1), 0))
		k += 1


## Plates hung off the decks' front edges on chains, at an angle, some low.
func _hanging() -> void:
	var decks: Array = lay.floors.filter(func(f): return str(f.draw) == "deck")
	if decks.is_empty():
		return
	for i in int(cfg.get("hanging", 8)):
		var f: Dictionary = decks[_rng.randi() % decks.size()]
		var b := _rng.randf_range(float(f.b0) + 1.5, float(f.b1) - 1.5)
		if absf(b) < 2.0:
			continue
		var w := _rng.randf_range(1.4, 3.0)
		var tall := _rng.randf_range(2.0, 4.5)
		var chain := _rng.randf_range(0.6, 2.6)
		var top := float(f.y) - float(Layout.THICK.deck) - chain
		var a := float(f.a1) - 0.4
		var turn := Basis(Vector3.UP, _rng.randf_range(-0.45, 0.45)) * Basis(Vector3(0, 0, 1), _rng.randf_range(-0.2, 0.2))
		var c := Vector3(a, top - tall * 0.5, b)
		_plate(HULL if i % 3 else SCORCH, Vector3(0.12, tall, w), Transform3D(turn, c))
		for s in [-w * 0.35, w * 0.35]:
			var hook := c + turn * Vector3(0, tall * 0.5, s)
			var anchor := Vector3(a, float(f.y) - float(Layout.THICK.deck), b + s)
			var d := anchor - hook
			var y := d.normalized()
			var x := y.cross(Vector3.FORWARD).normalized() if absf(y.dot(Vector3.FORWARD)) < 0.99 else Vector3.RIGHT
			_box_xf(_steel, Vector3(0.05, d.length(), 0.05), Transform3D(Basis(x, y, x.cross(y)), (hook + anchor) * 0.5))
		hanging += 1


## Rust run down the plating from its seams, on the outside and some on the inside.
func _streaks() -> void:
	if _shell.is_empty():
		return
	for i in int(cfg.get("streaks", 60)):
		var pick: Array = _shell[_rng.randi() % _shell.size()]
		var xf: Transform3D = pick[0]
		var size: Vector3 = pick[1]
		var len := minf(_rng.randf_range(1.5, 6.0), size.x)
		var out := 1.0 if i % 4 else -1.0
		var pb := _soot if i % 3 == 0 else _rust
		var u := _rng.randf_range(-size.x * 0.5 + len * 0.5, size.x * 0.5 - len * 0.5)
		var v := _rng.randf_range(-size.z * 0.45, size.z * 0.45)
		var at := xf.origin + xf.basis.x * u + xf.basis.y * (size.y * 0.5 + 0.02) * out + xf.basis.z * v
		_box_xf(pb, Vector3(len, 0.03, _rng.randf_range(0.2, 0.6)), Transform3D(xf.basis, at))


# ------------------------------------------------------------------ the yard's props

## A prop on the floor, from its town box (world corners): "plates" (cut hull
## plates stacked on a pallet), "bin" (an open scrap bin heaped with offcuts) or
## "cart" (a flatbed with plates on it).
func add_scrap(mn: Vector3, mx: Vector3, style: String) -> void:
	var inv := frame.affine_inverse()
	var p := inv * mn
	var q := inv * mx
	var lo := Vector3(minf(p.x, q.x), mn.y, minf(p.z, q.z))
	var hi := Vector3(maxf(p.x, q.x), mx.y, maxf(p.z, q.z))
	var c := (lo + hi) * 0.5
	var la := hi.x - lo.x
	var lb := hi.z - lo.z
	var y0 := lo.y
	match style:
		"plates":
			for k in 3:
				_box(_wood, Vector3(la - 0.1, 0.1, 0.12), Vector3(c.x, y0 + 0.05, lo.z + 0.1 + (lb - 0.2) * k / 2.0))
			_box(_wood, Vector3(la - 0.1, 0.04, lb - 0.1), Vector3(c.x, y0 + 0.13, c.z))
			var y := y0 + 0.15
			for k in _rng.randi_range(6, 10):
				var turn := Basis(Vector3.UP, _rng.randf_range(-0.08, 0.08))
				_plate(HULL if k % 4 else SCORCH, Vector3(la - 0.3, 0.07, lb - 0.25),
					Transform3D(turn, Vector3(c.x + _rng.randf_range(-0.08, 0.08), y + 0.035, c.z + _rng.randf_range(-0.08, 0.08))))
				y += 0.075
		"bin":
			var h := hi.y - y0
			_box(_paint, Vector3(la, 0.1, lb), Vector3(c.x, y0 + 0.15, c.z))
			for s in [-1.0, 1.0]:
				_box(_paint, Vector3(0.08, h - 0.1, lb), Vector3(c.x + s * (la * 0.5 - 0.04), y0 + 0.1 + (h - 0.1) * 0.5, c.z))
				_box(_paint, Vector3(la, h - 0.1, 0.08), Vector3(c.x, y0 + 0.1 + (h - 0.1) * 0.5, c.z + s * (lb * 0.5 - 0.04)))
			for s in [-1.0, 1.0]:
				_box(_steel, Vector3(0.12, 0.1, lb + 0.1), Vector3(c.x + s * la * 0.3, y0 + 0.05, c.z))
				_box(_hazard, Vector3(0.1, 0.12, lb + 0.02), Vector3(c.x + s * (la * 0.5 + 0.0), y0 + h - 0.15, c.z))
			for k in 7:
				var turn := Basis(Vector3(_rng.randf(), _rng.randf(), _rng.randf()).normalized(), _rng.randf() * TAU)
				var sz := Vector3(_rng.randf_range(0.5, 1.3), _rng.randf_range(0.3, 0.8), _rng.randf_range(0.4, 1.0))
				_plate(RIB if k % 2 else HULL, sz, Transform3D(turn, Vector3(c.x + _rng.randf_range(-la * 0.3, la * 0.3),
					y0 + h * _rng.randf_range(0.55, 0.95), c.z + _rng.randf_range(-lb * 0.3, lb * 0.3))), true)
		"cart":
			var bed := y0 + 0.55
			_box(_paint, Vector3(la, 0.12, lb), Vector3(c.x, bed, c.z))
			for sa in [-1.0, 1.0]:
				for sb in [-1.0, 1.0]:
					_steel.add(_cyl, frame * Transform3D(Basis(Vector3(1, 0, 0), PI * 0.5).scaled(Vector3(0.5, 0.5, 0.12)),
						Vector3(c.x + sa * (la * 0.5 - 0.35), y0 + 0.25, c.z + sb * (lb * 0.5 + 0.02))))
			_box(_steel, Vector3(0.06, 0.9, lb * 0.8), Vector3(lo.x - 0.05, bed + 0.45, c.z))
			_box(_hazard, Vector3(0.06, 0.06, lb * 0.8), Vector3(lo.x - 0.05, bed + 0.9, c.z))
			for k in 3:
				var turn := Basis(Vector3(0, 0, 1), _rng.randf_range(-0.12, 0.12))
				_plate(HULL, Vector3(la - 0.3, 0.07, lb - 0.2), Transform3D(turn, Vector3(c.x, bed + 0.1 + 0.08 * k, c.z)))
	props += 1


# ------------------------------------------------------------------ batching

func _plate(finish: int, size: Vector3, local: Transform3D, shard := false) -> void:
	var s := size.snapped(Vector3(0.05, 0.01, 0.05))
	(_plates[finish] as Array).append([WorldScenery._plate_arrays(shard, s), frame * local])


func _box(pb: PrimBatch, size: Vector3, local_at: Vector3) -> void:
	pb.add_box(size, frame * Transform3D(Basis.IDENTITY, local_at))


func _box_xf(pb: PrimBatch, size: Vector3, local: Transform3D) -> void:
	pb.add_box(size, frame * local)


## One mesh per material under `parent`: the four wreck finishes (merged with
## each vertex's own plate position, as the field's wrecks are), then the flat
## ones; the work lamps' light, `lamp_scale` bright. Returns the meshes made.
func commit(parent: Node3D, mats: LookMaterials, lamp_scale := 1.0) -> int:
	var made := 0
	var weather := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * WEATHER_SCALE), Vector3.ZERO) * frame.affine_inverse()
	for finish in [HULL, RIB, SCORCH, DECK]:
		var list: Array = _plates[finish]
		if list.is_empty():
			continue
		var origin: Vector3 = (list[0][1] as Transform3D).origin
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, WorldScenery._merge_arrays({ "plates": list }), [], {}, WorldScenery.MERGE_FORMAT)
		var m := ShaderMaterial.new()
		m.shader = WRECK_SHADER
		m.set_shader_parameter("noise_tex", mats.noise)
		m.set_shader_parameter("wreck_from_world", weather)
		m.set_shader_parameter("level_from_world", frame.affine_inverse())
		m.set_shader_parameter("finish", finish)
		var mi := MeshInstance3D.new()
		mi.name = "Hull%d" % finish
		mi.mesh = mesh
		mi.material_override = m
		mi.position = origin
		parent.add_child(mi)
		made += 1
	var lamp := mats.glow(LAMP)
	lamp.emission_energy_multiplier = 2.5
	for pair in [[_cut, mats.flat(CUT, 0.95, 0.2)], [_hazard, mats.flat(HAZARD, 0.7, 0.1)], [_rust, mats.flat(RUST, 0.95, 0.0)], [_soot, mats.flat(SOOT, 1.0, 0.0)],
			[_steel, mats.flat(STEEL, 0.5, 0.6)], [_wood, mats.flat(WOOD, 0.9)], [_paint, mats.flat(PAINT, 0.7, 0.3)], [_lamp, lamp]]:
		var pb: PrimBatch = pair[0]
		if pb.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Yard%d" % made
		mi.mesh = pb.commit()
		mi.material_override = pair[1]
		parent.add_child(mi)
		made += 1
	for at in _lamps:
		var l := OmniLight3D.new()
		l.light_color = LAMP
		l.light_energy = 3.0 * lamp_scale
		l.omni_range = 18.0
		l.omni_attenuation = 0.9
		l.shadow_enabled = false
		l.position = at - Vector3(0, 0.4, 0)
		parent.add_child(l)
	return made


## Vertices in every batch (review: what the yard costs).
func vertex_count() -> int:
	var n := 0
	for finish in _plates:
		for p in _plates[finish]:
			n += ((p[0] as Array)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for pb in [_cut, _hazard, _rust, _soot, _steel, _wood, _paint, _lamp]:
		n += (pb as PrimBatch).vertex_count()
	return n


# ------------------------------------------------------------------ sparks

## Cutters' sparks at `spots` (the town's frame): a welder's shower each, running
## only while the camera is within `near_m` (render rules: drawn and ticked by
## distance; the check itself is a few times a second).
static func add_sparks(parent: Node3D, spots: Array, near_m := Layout.SPARK_M) -> Node3D:
	var g := SparkGate.new()
	g.name = "CutterSparks"
	g.near_m = near_m
	for s in spots:
		var fx := WelderFx.make(Color("#ffb46a"), 1.8)
		fx.position = Vector3(float(s[0]), float(s[1]), float(s[2]))
		g.add_child(fx)
	parent.add_child(g)
	return g


class SparkGate extends Node3D:
	var near_m := Layout.SPARK_M
	var on := 0                       ## spots running now (tests, traces)
	var _t := 0.0

	func _process(dt: float) -> void:
		_t -= dt
		if _t > 0.0:
			return
		_t = 0.4
		var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
		var eye := cam.global_position if cam != null else Vector3.INF
		check(eye)

	## Starts the sparks within near_m of `eye` and stops the rest.
	func check(eye: Vector3) -> void:
		on = 0
		for fx in get_children():
			var near := (fx as Node3D).global_position.distance_to(eye) < near_m
			if (fx as WelderFx).on != near:
				(fx as WelderFx).set_on(near)
			on += 1 if near else 0
