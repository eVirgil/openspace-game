extends RefCounted
## Issue #1014: the prison farm's dressing on AZ-406's dock (town_kit.json domes
## hydro_terraces). Crops on every hydro bed (leafy rows, or vines on stakes and
## wires), a drip hose along each row, an irrigation header along each terrace's
## edge toward the gate, water tanks and harvest carts and crates, all simple
## shapes (render rule 3) gathered into one PrimBatch per material and drawn as
## one mesh each by `commit` (rules 1 and 2). The numbers are the fill's "farm"
## block (crop spacing, heights, pipe and tank sizes); a bed's "crop" says which
## kind grows on it. AsteroidWorld feeds it the town's boxes.
##
##     var f := FarmDressing.new(farm_cfg)
##     f.add_bed(mn, mx, "trellis", "garden_bed_2")
##     f.commit(parent, mats)

## The colours (render rule 2: a short list, never random per piece).
const LEAF_DARK := Color("#3d6e2a")
const LEAF_LIGHT := Color("#78a843")
const FRUIT := Color("#d0582c")
const WOOD := Color("#6e553a")
const CRATE := Color("#8c6c46")
const PIPE := Color("#2e3336")
const TANK := Color("#7a8286")
const BAND := Color("#b8962a")

var cfg: Dictionary
var plants := 0                     ## plants laid (tests, review)
var planted := {}                   ## bed id -> plants on it (tests)
var tanks := 0
var carts := 0
var crates := 0
var pipe_m := 0.0                   ## metres of irrigation header (tests)

var _leaf_dark := PrimBatch.new()
var _leaf_light := PrimBatch.new()
var _fruit := PrimBatch.new()
var _wood := PrimBatch.new()
var _crate := PrimBatch.new()
var _pipe := PrimBatch.new()
var _tank := PrimBatch.new()
var _band := PrimBatch.new()
var _rng := RandomNumberGenerator.new()

static var _leaf: SphereMesh        ## a unit leafy blob, scaled per plant (one flat set of arrays)
static var _cyl: CylinderMesh       ## a unit cylinder along y, scaled per part
static var _tank_body: CylinderMesh


func _init(farm: Dictionary = {}) -> void:
	cfg = farm
	if _leaf == null:
		_leaf = SphereMesh.new()
		_leaf.radius = 0.5
		_leaf.height = 1.0
		_leaf.radial_segments = 5
		_leaf.rings = 3
		_cyl = CylinderMesh.new()
		_cyl.top_radius = 0.5
		_cyl.bottom_radius = 0.5
		_cyl.height = 1.0
		_cyl.radial_segments = 6
		_tank_body = CylinderMesh.new()
		_tank_body.top_radius = 0.5
		_tank_body.bottom_radius = 0.5
		_tank_body.height = 1.0
		_tank_body.radial_segments = 14


func _n(key: String, fallback: float) -> float:
	return float(cfg.get(key, fallback))


func _range(d: Dictionary, key: String, lo: float, hi: float) -> float:
	var r: Array = d.get(key, [lo, hi])
	return _rng.randf_range(float(r[0]), float(r[1]))


## Crops on the bed filling box mn..mx (its top is the soil): rows along its long
## side `row_m` apart, a plant every `plant_m` along each, a drip hose down each
## row. "low": a leafy plant; "trellis": stakes and wires with a vine on each.
## Returns how many plants it laid.
func add_bed(mn: Vector3, mx: Vector3, crop: String, id: String) -> int:
	_rng.seed = hash(id)
	var along_x := mx.x - mn.x >= mx.z - mn.z
	var edge := _n("edge_m", 0.6)
	var length := ((mx.x - mn.x) if along_x else (mx.z - mn.z)) - edge * 2.0
	var across := ((mx.z - mn.z) if along_x else (mx.x - mn.x)) - edge * 2.0
	if length <= 0.0 or across <= 0.0:
		return 0
	var axis := Vector3.RIGHT if along_x else Vector3.BACK
	var side := Vector3.BACK if along_x else Vector3.RIGHT
	var c := Vector3((mn.x + mx.x) * 0.5, mx.y, (mn.z + mx.z) * 0.5)
	var rows := maxi(1, int(across / maxf(_n("row_m", 1.0), 0.2)) + 1)
	var per := maxi(1, int(length / maxf(_n("plant_m", 0.75), 0.2)) + 1)
	var drip := _n("drip", 0.025)
	var trellis := crop == "trellis"
	var tc: Dictionary = cfg.get("trellis", {})
	var lc: Dictionary = cfg.get("low", {})
	var th := float(tc.get("height", 1.7))
	var fruit_share := _n("fruit_share", 0.35)
	var n := 0
	for r in rows:
		var off := -across * 0.5 + (across * r / float(rows - 1) if rows > 1 else across * 0.5)
		var row_mid := c + side * off
		if drip > 0.0:
			_pipe.add_box(_along(axis, length, drip * 2.0, drip * 2.0), Transform3D(Basis.IDENTITY, row_mid + Vector3.UP * drip))
		if trellis:
			_trellis_row(row_mid, axis, length, th, tc)
		for i in per:
			var t := -length * 0.5 + (length * i / float(per - 1) if per > 1 else length * 0.5)
			t += _rng.randf_range(-0.15, 0.15) * _n("plant_m", 0.75)
			var at := row_mid + axis * clampf(t, -length * 0.5, length * 0.5) + side * _rng.randf_range(-0.08, 0.08)
			var leaf := _leaf_dark if _rng.randf() < 0.5 else _leaf_light
			if trellis:
				var w := _range(tc, "width", 0.25, 0.4)
				var h := th * float(tc.get("vine_top", 0.9)) * _rng.randf_range(0.75, 1.0)
				# A vine up its wires: two leafy clumps, the wider one below.
				for k in 2:
					var cw := w * (1.15 - 0.3 * k)
					var turn := Basis(Vector3.UP, _rng.randf() * TAU)
					leaf.add(_leaf, Transform3D(turn * Basis.from_scale(Vector3(cw, h * 0.6, cw * 0.8)), at + Vector3.UP * (h * (0.3 + 0.42 * k))))
				if _rng.randf() < fruit_share:
					for k in 3:
						_fruit_at(at + Vector3(_rng.randf_range(-w, w) * 0.45, h * _rng.randf_range(0.3, 0.85), _rng.randf_range(-w, w) * 0.45), 0.09)
			else:
				var w := _range(lc, "width", 0.32, 0.5)
				var h := _range(lc, "height", 0.28, 0.55)
				var yaw := Basis(Vector3.UP, _rng.randf() * TAU)
				leaf.add(_leaf, Transform3D(yaw * Basis.from_scale(Vector3(w, h, w * 0.85)), at + Vector3.UP * (h * 0.4)))
				if _rng.randf() < fruit_share:
					for k in 2:
						_fruit_at(at + Vector3(_rng.randf_range(-w, w) * 0.35, h * 0.55, _rng.randf_range(-w, w) * 0.35), 0.1)
			n += 1
	plants += n
	planted[id] = int(planted.get(id, 0)) + n
	return n


## A row's stakes (one every stake_m, one at each end) and its wires along it.
func _trellis_row(mid: Vector3, axis: Vector3, length: float, h: float, tc: Dictionary) -> void:
	var stakes := maxi(2, int(length / maxf(float(tc.get("stake_m", 2.2)), 0.5)) + 1)
	for i in stakes:
		var t := -length * 0.5 + length * i / float(stakes - 1)
		_wood.add_box(Vector3(0.06, h, 0.06), Transform3D(Basis.IDENTITY, mid + axis * t + Vector3.UP * (h * 0.5)))
	var wires := maxi(1, int(tc.get("wire_rows", 3)))
	for k in wires:
		var y := h * (float(k) + 1.0) / float(wires) - 0.05
		_pipe.add_box(_along(axis, length, 0.02, 0.02), Transform3D(Basis.IDENTITY, mid + Vector3.UP * y))


func _fruit_at(at: Vector3, s: float) -> void:
	_fruit.add_box(Vector3(s, s, s), Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at))


static func _along(axis: Vector3, length: float, thick: float, tall: float) -> Vector3:
	return Vector3(length, tall, thick) if axis.x != 0.0 else Vector3(thick, tall, length)


## The irrigation header along a terrace's edge toward the gate (`face`, the box's
## side "+x"/"-x"/"+z"/"-z"), on brackets every few metres, broken where a ramp
## (in `ramps`, [mn, mx] boxes) crosses it, with a valve at each break.
func add_terrace(mn: Vector3, mx: Vector3, face: String, ramps: Array) -> void:
	var pc: Dictionary = cfg.get("pipe", {})
	var r := float(pc.get("radius", 0.09))
	var y := mx.y + float(pc.get("y", 0.22))
	var along_x := face.ends_with("z")
	var inset := 0.35
	var fixed := 0.0
	match face:
		"+z": fixed = mx.z - inset
		"-z": fixed = mn.z + inset
		"+x": fixed = mx.x - inset
		"-x": fixed = mn.x + inset
		_: return
	var lo := (mn.x if along_x else mn.z) + 1.0
	var hi := (mx.x if along_x else mx.z) - 1.0
	# The spans of the line clear of every ramp.
	var cuts: Array = []
	for rp in ramps:
		var a: Vector3 = rp[0]
		var b: Vector3 = rp[1]
		var across_lo := a.z if along_x else a.x
		var across_hi := b.z if along_x else b.x
		if fixed < across_lo - 0.5 or fixed > across_hi + 0.5:
			continue
		cuts.append([(a.x if along_x else a.z) - 0.6, (b.x if along_x else b.z) + 0.6])
	cuts.sort_custom(func(p, q): return p[0] < q[0])
	var spans: Array = []
	var at := lo
	for ct in cuts:
		if float(ct[0]) > at:
			spans.append([at, minf(float(ct[0]), hi)])
		at = maxf(at, float(ct[1]))
	if at < hi:
		spans.append([at, hi])
	var lie := Basis(Vector3.BACK, PI * 0.5) if along_x else Basis(Vector3.RIGHT, PI * 0.5)
	for sp in spans:
		var s0 := float(sp[0])
		var s1 := float(sp[1])
		if s1 - s0 < 0.5:
			continue
		var mid := (s0 + s1) * 0.5
		var p := Vector3(mid, y, fixed) if along_x else Vector3(fixed, y, mid)
		_pipe.add(_cyl, Transform3D(lie * Basis.from_scale(Vector3(r * 2.0, s1 - s0, r * 2.0)), p))
		pipe_m += s1 - s0
		var brackets := maxi(2, int((s1 - s0) / 4.0) + 1)
		for i in brackets:
			var t := s0 + (s1 - s0) * i / float(brackets - 1)
			var q := Vector3(t, mx.y + (y - mx.y) * 0.5, fixed) if along_x else Vector3(fixed, mx.y + (y - mx.y) * 0.5, t)
			_band.add_box(Vector3(0.08, y - mx.y + r, 0.08), Transform3D(Basis.IDENTITY, q))
		for e in [s0, s1]:
			var v := Vector3(e, y, fixed) if along_x else Vector3(fixed, y, e)
			_tank.add_box(Vector3(r * 3.2, r * 3.2, r * 3.2), Transform3D(Basis.IDENTITY, v))
			_band.add_box(Vector3(0.05, 0.18, 0.05), Transform3D(Basis.IDENTITY, v + Vector3.UP * (r * 1.6 + 0.09)))


## A water tank filling box mn..mx: a round metal body, two painted bands, a lid
## and a pipe down into the floor.
func add_tank(mn: Vector3, mx: Vector3) -> void:
	var r := minf(mx.x - mn.x, mx.z - mn.z) * 0.5
	var h := mx.y - mn.y
	var c := Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5)
	_tank.add(_tank_body, Transform3D(Basis.from_scale(Vector3(r * 2.0, h - 0.2, r * 2.0)), c + Vector3.UP * ((h - 0.2) * 0.5 + 0.2)))
	_band.add(_tank_body, Transform3D(Basis.from_scale(Vector3(r * 2.0 + 0.06, 0.2, r * 2.0 + 0.06)), c + Vector3.UP * (h * 0.3)))
	_band.add(_tank_body, Transform3D(Basis.from_scale(Vector3(r * 2.0 + 0.06, 0.2, r * 2.0 + 0.06)), c + Vector3.UP * (h * 0.78)))
	_pipe.add(_tank_body, Transform3D(Basis.from_scale(Vector3(r * 2.0 - 0.1, 0.2, r * 2.0 - 0.1)), c + Vector3.UP * 0.1))
	_pipe.add(_cyl, Transform3D(Basis.from_scale(Vector3(r * 0.9, 0.12, r * 0.9)), c + Vector3.UP * (h + 0.06)))
	_pipe.add(_cyl, Transform3D(Basis.from_scale(Vector3(0.18, 0.6, 0.18)), c + Vector3(r + 0.12, 0.3, 0.0)))
	tanks += 1


## Harvest filling box mn..mx: a hand cart heaped with crop ("cart"), or a stack
## of plank crates with crop showing at the top ("crates").
func add_harvest(mn: Vector3, mx: Vector3, style: String, id: String) -> void:
	_rng.seed = hash(id)
	var c := Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5)
	var along_x := mx.x - mn.x >= mx.z - mn.z
	var ln := maxf(mx.x - mn.x, mx.z - mn.z)
	var wd := minf(mx.x - mn.x, mx.z - mn.z)
	var axis := Vector3.RIGHT if along_x else Vector3.BACK
	var side := Vector3.BACK if along_x else Vector3.RIGHT
	if style == "cart":
		var deck_y := 0.55
		_wood.add_box(_along(axis, ln * 0.8, wd * 0.9, 0.08), Transform3D(Basis.IDENTITY, c + Vector3.UP * deck_y))
		for s in [-1.0, 1.0]:
			_wood.add_box(_along(axis, ln * 0.8, 0.06, 0.4), Transform3D(Basis.IDENTITY, c + side * (wd * 0.45 * s) + Vector3.UP * (deck_y + 0.2)))
			var wheel := Basis(axis, PI * 0.5) * Basis.from_scale(Vector3(0.9, 0.1, 0.9))
			_pipe.add(_cyl, Transform3D(wheel, c + side * ((wd * 0.5) * s) + axis * (-ln * 0.15) + Vector3.UP * 0.45))
		for s in [-1.0, 1.0]:
			_wood.add_box(_along(axis, 0.06, 0.06, 0.55), Transform3D(Basis.IDENTITY, c + axis * (ln * 0.35) + side * (wd * 0.3 * s) + Vector3.UP * 0.28))
		_pipe.add_box(_along(axis, 0.7, 0.05, 0.05), Transform3D(Basis.IDENTITY, c + axis * (ln * 0.55) + Vector3.UP * (deck_y + 0.25)))
		_heap(c + Vector3.UP * (deck_y + 0.05), axis, side, ln * 0.7, wd * 0.75)
		carts += 1
	else:
		var s := 0.62
		var spots := [Vector2(-0.33, -0.36), Vector2(0.33, -0.36), Vector2(-0.33, 0.36), Vector2(0.33, 0.36)]
		for i in spots.size():
			var o: Vector2 = spots[i]
			var tall := 2 if i == 0 else 1
			for k in tall:
				var p := c + axis * (o.x * ln * 0.75) + side * (o.y * wd * 0.6) + Vector3.UP * (s * 0.5 + s * k)
				_crate.add_box(Vector3(s, s, s), Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.12, 0.12)), p))
				_wood.add_box(Vector3(s + 0.02, 0.06, s + 0.02), Transform3D(Basis.IDENTITY, p + Vector3.UP * (s * 0.3)))
			var top := c + axis * (o.x * ln * 0.75) + side * (o.y * wd * 0.6) + Vector3.UP * (s * tall)
			_heap(top, axis, side, s * 0.8, s * 0.8)
		crates += 1


## Crop heaped on a flat at `base`, `ln` along by `wd` across.
func _heap(base: Vector3, axis: Vector3, side: Vector3, ln: float, wd: float) -> void:
	for i in 7:
		var p := base + axis * _rng.randf_range(-ln, ln) * 0.4 + side * _rng.randf_range(-wd, wd) * 0.4
		if _rng.randf() < 0.55:
			_fruit_at(p + Vector3.UP * 0.06, 0.14)
		else:
			var w := _rng.randf_range(0.22, 0.32)
			(_leaf_dark if i % 2 == 0 else _leaf_light).add(_leaf, Transform3D(Basis.from_scale(Vector3(w, w * 0.8, w)), p + Vector3.UP * (w * 0.3)))


## Draws what was added: one mesh per material under `parent`. Returns the meshes made.
func commit(parent: Node3D, mats: LookMaterials) -> int:
	var made := 0
	for pair in [[_leaf_dark, mats.flat(LEAF_DARK, 0.85)], [_leaf_light, mats.flat(LEAF_LIGHT, 0.8)],
			[_fruit, mats.flat(FRUIT, 0.6)], [_wood, mats.flat(WOOD, 0.9)], [_crate, mats.flat(CRATE, 0.9)],
			[_pipe, mats.flat(PIPE, 0.5, 0.5)], [_tank, mats.flat(TANK, 0.45, 0.6)], [_band, mats.flat(BAND, 0.6, 0.3)]]:
		var pb: PrimBatch = pair[0]
		if pb.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Farm%d" % made
		mi.mesh = pb.commit()
		mi.material_override = pair[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if pb == _pipe else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(mi)
		made += 1
	return made


## Vertices in every batch (review: what the farm costs).
func vertex_count() -> int:
	var n := 0
	for pb in [_leaf_dark, _leaf_light, _fruit, _wood, _crate, _pipe, _tank, _band]:
		n += (pb as PrimBatch).vertex_count()
	return n
