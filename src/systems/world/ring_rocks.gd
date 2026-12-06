class_name RingRocks
extends Node3D
## Issue #1075 (split out of #311 and #312): real rocks in a ringed planet's ring.
## The ring itself is the painted band (SpaceTravel.make_ring) from afar and, in
## the planet's own scene, a thick band of fog (make_ring_fog, body.ring.fog) the
## rocks sit inside, fading into it with distance; a planet whose
## body.ring has a "rocks" block also gets solid rocks in it, from boulders to
## rocks bigger than a ship, that you weave round, bump into slowly and crash into
## fast (boxes of kind "roof", as the asteroid field's, FieldRocks), and that AI
## ships pull up over (AtmoFighter._keep_clear). They are not in the ship's
## ground's own boxes, whose index is rebuilt whole on every change (~15 ms in the
## giant's scene): the ground asks them as an extra source (WorldGround.extra,
## boxes_near), a cell lookup.
##
## The ring is huge, so it is never built whole. Its plane is cut into square
## cells (cell_m); every cell's rocks come from its own seed, so a cell is the
## same every time. Only the cells within build_m of the camera are built, and
## let go once they are release_m past that (render rules: build by sight, draw
## by distance). Each rock's flat top faces away from the planet, so a ship sets
## down on it; the rocks within feet_m of the camera also get a body (feet) so
## you can step out onto one, or jetpack into one. Rocks are thicker in the middle of the band and thin out to its
## edges; none lie in a clear sector of the ring facing each neighbour planet
## (lane_half_deg), so a straight flight in from any of them meets no rock.
##
## Shapes: FieldRocks' VARIANTS shared rock meshes, one MultiMesh a variant for
## everything built, in the block's look colours. No look layer: colliders only.
##
## Numbers: content/core/planets/<planet>.json body.ring.rocks (DEFAULTS below).

const DEFAULTS := {
	"seed": 1075,
	"cell_m": 200.0,           ## the ring plane's cells, a square this wide
	"per_cell": 7.0,           ## rocks in a cell in the band's middle (fewer toward its edges)
	"edge_share": 0.3,         ## how many at the band's inner and outer edge, x per_cell
	"size_m": [6.0, 46.0],     ## a rock's radius, small ones far more often
	"thick_m": 240.0,          ## half the band's thickness (most rocks are well inside it)
	"build_m": 1000.0,         ## cells built within this of the camera
	"release_m": 400.0,        ## kept this much further out once built
	"cells_per_tick": 6,       ## new cells added a tick at most (build over ticks)
	"tick_s": 0.25,            ## how often the camera's cells are checked
	"lane_half_deg": 25.0,     ## the clear sector each side of a neighbour's direction
	"tilt_deg": 25.0,          ## a rock's flat top faces away from the planet, leaning up to this
	"feet_m": 220.0,           ## rocks this close to the camera get a body you can stand on
	"feet_per_tick": 16,       ## bodies added a tick at most
	"look": { "rock": "#8f7f72", "rock_dark": "#3a302c", "dust": "#c9b29c" },
}

const ID := "ring/"

var cfg: Dictionary = {}
var ring: Dictionary = {}
var radius := 0.0                ## the planet's radius (the ring's radii are in these)
var frame := Transform3D()       ## the ring's plane: local y its normal, origin the planet's centre
var lanes: Array = []            ## unit Vector2 in the ring's local xz: clear sectors
var ground: WorldGround
var cells: Dictionary = {}       ## Vector2i -> Array of rocks (local), built now
var _boxes: Dictionary = {}      ## Vector2i -> Array of the ground's box dicts for that cell's rocks
var _inv := Transform3D()        ## frame's inverse
var _mat: Material = null
var _mm: Array = []              ## per variant: MultiMeshInstance3D
var _left := 0.0
var _dirty := false
var eye_override := Vector3.INF  ## tests: the camera's place (INF = the viewport's camera)
var feet: Dictionary = {}        ## rock id -> StaticBody3D: the rocks near you, solid to your body


## The ring's rocks block of a planet (PlanetGen.build), merged over DEFAULTS, or
## {} when its ring has none.
static func cfg_of(planet: Dictionary) -> Dictionary:
	var rk = planet.get("cfg", {}).get("body", {}).get("ring", {}).get("rocks", null)
	if not rk is Dictionary:
		return {}
	var out := DEFAULTS.duplicate(true)
	for k in rk:
		out[k] = rk[k]
	return out


## The ring's frame: centred on the planet, local y along ring.normal, its local
## x and z in the band's plane, as SpaceTravel.make_ring turns its band.
static func ring_frame(center: Vector3, ring_cfg: Dictionary) -> Transform3D:
	var rn := GameFlow.vec(ring_cfg.get("normal", [0.25, 0.95, 0.2])).normalized()
	var side := rn.cross(Vector3.FORWARD if absf(rn.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(side, rn, side.cross(rn)).orthonormalized(), center)


## The clear sectors: each point in `toward` (this scene's frame: the neighbours'
## centres, the sun) as a unit direction in the ring's plane. Points straight
## along its normal give none.
static func lanes_toward(fr: Transform3D, toward: Array) -> Array:
	var out: Array = []
	for p in toward:
		var l: Vector3 = fr.affine_inverse() * (p as Vector3)
		var d := Vector2(l.x, l.z)
		if d.length() > 1.0:
			out.append(d.normalized())
	return out


## Every point a ship comes in from: the other planets of this planet's system
## and the sun (open space's middle), in this planet's scene frame.
static func lane_points(planet_id: String) -> Array:
	var out: Array = []
	for n in PlanetGen.neighbours(planet_id):
		out.append(n.at)
	var here := PlanetGen.system_port(planet_id)
	var sun := PlanetGen.system_port(PlanetGen.open_space_id())
	if here != Vector3.INF and sun != Vector3.INF:
		out.append(sun - here)
	return out


## True when the ring-local point (x, z) lies in a clear sector.
static func in_lane(c: Dictionary, lane_dirs: Array, x: float, z: float) -> bool:
	var d := Vector2(x, z)
	if d.length() < 1.0:
		return false
	var lim := cos(deg_to_rad(float(c.get("lane_half_deg", 25.0))))
	var u := d.normalized()
	for l in lane_dirs:
		if u.dot(l) >= lim:
			return true
	return false


## The rocks of cell `cell` (ring-local, the cell's square in x and z): each
## { id, c (local), r, basis (local), v }. The same every time for the same block.
static func cell_rocks(c: Dictionary, ring_cfg: Dictionary, planet_r: float, cell: Vector2i, lane_dirs: Array) -> Array:
	var out: Array = []
	var size := float(c.cell_m)
	var inner := float(ring_cfg.get("inner", 1.35)) * planet_r
	var outer := float(ring_cfg.get("outer", 2.5)) * planet_r
	var x0 := cell.x * size
	var z0 := cell.y * size
	# Skip a cell wholly inside the hole or outside the band.
	var near := Vector2(clampf(0.0, x0, x0 + size), clampf(0.0, z0, z0 + size)).length()
	var far := maxf(Vector2(x0, z0).length(), maxf(Vector2(x0 + size, z0).length(),
		maxf(Vector2(x0, z0 + size).length(), Vector2(x0 + size, z0 + size).length())))
	if far < inner or near > outer:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(c.seed), cell.x, cell.y])
	var mid := (inner + outer) * 0.5
	var half := maxf((outer - inner) * 0.5, 1.0)
	var mx := Vector2(x0 + size * 0.5, z0 + size * 0.5).length()
	var near_mid := 1.0 - clampf(absf(mx - mid) / half, 0.0, 1.0)
	var mean := float(c.per_cell) * lerpf(float(c.edge_share), 1.0, near_mid)
	var n := int(floor(mean)) + (1 if rng.randf() < mean - floor(mean) else 0)
	var sz: Array = c.size_m
	var thick := float(c.thick_m)
	for i in n:
		var x := x0 + rng.randf() * size
		var z := z0 + rng.randf() * size
		var d := Vector2(x, z).length()
		var r := lerpf(float(sz[0]), float(sz[1]), pow(rng.randf(), 2.6))
		if d < inner or d > outer or in_lane(c, lane_dirs, x, z):
			continue
		var y := rng.randfn(0.0, thick * 0.45)
		var at := Vector3(x, clampf(y, -thick, thick), z)
		var clear := true
		for o in out:
			if (o.c as Vector3).distance_to(at) < float(o.r) + r + 4.0:
				clear = false
				break
		if not clear:
			continue
		# Its flat top faces away from the planet (the way the ball's up points
		# there), leaning a little: a ship sets down on it, you stand on it.
		var out_up := at.normalized()
		var basis := Basis(Quaternion(Vector3.UP, out_up)) * FieldRocks._tilt(rng, float(c.get("tilt_deg", 25.0)))
		out.append({ "id": "%d_%d_%d" % [cell.x, cell.y, i], "c": at, "r": r, "basis": basis,
			"v": rng.randi_range(0, FieldRocks.VARIANTS - 1) })
	return out


## The cells whose square comes within `reach` of the ring-local point `eye`, and
## only while the eye is within reach of the band's plane.
static func cells_near(c: Dictionary, eye: Vector3, reach: float) -> Array:
	var out: Array = []
	if absf(eye.y) > reach + float(c.thick_m):
		return out
	var flat := sqrt(maxf(reach * reach - maxf(absf(eye.y) - float(c.thick_m), 0.0) ** 2, 0.0))
	var size := float(c.cell_m)
	var lo := Vector2i(floori((eye.x - flat) / size), floori((eye.z - flat) / size))
	var hi := Vector2i(floori((eye.x + flat) / size), floori((eye.z + flat) / size))
	for cz in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			var nx := clampf(eye.x, cx * size, (cx + 1) * size)
			var nz := clampf(eye.z, cz * size, (cz + 1) * size)
			if Vector2(eye.x - nx, eye.z - nz).length() <= flat:
				out.append(Vector2i(cx, cz))
	return out


## A rock's frame in this scene (its centre, turned; not scaled).
func world_xf(rock: Dictionary) -> Transform3D:
	return frame * Transform3D(rock.basis, rock.c)


## Set up for this scene's planet: `center` the ball's middle, `planet_r` its
## radius, `ring_cfg` its body.ring, `rocks_cfg` cfg_of(...), `lane_dirs` the clear
## sectors (lanes_toward), `world_ground` the ship's ground, `mats` the look's
## materials (null: colliders only).
func setup(center: Vector3, planet_r: float, ring_cfg: Dictionary, rocks_cfg: Dictionary, lane_dirs: Array,
		world_ground: WorldGround, mats: LookMaterials = null) -> void:
	name = "RingRocks"
	cfg = rocks_cfg
	ring = ring_cfg
	radius = planet_r
	frame = ring_frame(center, ring_cfg)
	_inv = frame.affine_inverse()
	lanes = lane_dirs
	ground = world_ground
	if ground != null and not ground.extra.has(self):
		ground.extra.append(self)
	if mats != null:
		_mat = FieldRocks.rock_material({ "cfg": { "look": cfg.get("look", {}) } }, mats)
		for v in FieldRocks.VARIANTS:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = FieldRocks.unit_mesh(v)
			var mi := MultiMeshInstance3D.new()
			mi.name = "Rocks%d" % v
			mi.multimesh = mm
			mi.material_override = _mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_mm.append(mi)


func _exit_tree() -> void:
	if ground != null:
		ground.extra.erase(self)


## The rocks within feet_m of `eye` get a body (their hull, as a field rock's in
## WorldScenery) so you can stand on one you landed on, or jetpack into one; the
## ones left behind lose it. A body a rock (Jolt builds a body once, when it goes
## in), a few a tick. Ships don't need them: they fly on the boxes.
func _update_feet(eye: Vector3) -> void:
	var near := float(cfg.get("feet_m", 220.0))
	var want := {}
	for rk in built():
		var reach := near + float(rk.r)
		if (rk.xf as Transform3D).origin.distance_squared_to(eye) <= reach * reach:
			want[rk.id] = rk
	for id in feet.keys():
		if not want.has(id):
			var gone: Node = feet[id]
			feet.erase(id)
			if is_instance_valid(gone):
				gone.queue_free()
	var added := 0
	for id in want:
		if feet.has(id):
			continue
		if added >= int(cfg.get("feet_per_tick", 16)):
			break
		var rk: Dictionary = want[id]
		var hull := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for q in (FieldRocks.unit(int(rk.v)).points as PackedVector3Array):
			pts.append(q * float(rk.r))
		hull.points = pts
		var cs := CollisionShape3D.new()
		cs.shape = hull
		var body := StaticBody3D.new()
		body.name = "Feet_" + str(id).replace("/", "_")
		body.add_child(cs)
		body.transform = rk.xf
		add_child(body)
		feet[id] = body
		added += 1


## WorldGround's extra source: the boxes of the rocks in the cells within `reach`
## of p (this scene's frame), or none when p is far off the band's plane.
func boxes_near(p: Vector3, reach: float) -> Array:
	if _boxes.is_empty():
		return []
	var l := _inv * p
	var pad := reach + float(cfg.size_m[1]) * 1.5
	if absf(l.y) > pad + float(cfg.thick_m):
		return []
	var size := float(cfg.cell_m)
	var lo := Vector2i(floori((l.x - pad) / size), floori((l.z - pad) / size))
	var hi := Vector2i(floori((l.x + pad) / size), floori((l.z + pad) / size))
	if lo == hi:
		return _boxes.get(lo, [])
	var out: Array = []
	for cz in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			var k := Vector2i(cx, cz)
			if _boxes.has(k):
				out.append_array(_boxes[k])
	return out


func _process(dt: float) -> void:
	_left -= dt
	if _left > 0.0:
		return
	_left = float(cfg.get("tick_s", 0.25))
	update(_eye())


func _eye() -> Vector3:
	if eye_override != Vector3.INF:
		return eye_override
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else Vector3.INF


## Bring the cells round `eye` (this scene's frame) in, a few a call, and let the
## far ones go. Returns true when nothing is left to add for this eye.
func update(eye: Vector3) -> bool:
	if cfg.is_empty() or eye == Vector3.INF:
		return true
	var local := frame.affine_inverse() * eye
	var build := float(cfg.build_m)
	var keep := build + float(cfg.release_m)
	for k in cells.keys():
		var size := float(cfg.cell_m)
		var nx := clampf(local.x, k.x * size, (k.x + 1) * size)
		var nz := clampf(local.z, k.y * size, (k.y + 1) * size)
		if Vector3(local.x - nx, maxf(absf(local.y) - float(cfg.thick_m), 0.0), local.z - nz).length() > keep:
			cells.erase(k)
			_boxes.erase(k)
			_dirty = true
	var added := 0
	var done := true
	for k in cells_near(cfg, local, build):
		if cells.has(k):
			continue
		if added >= int(cfg.cells_per_tick):
			done = false
			break
		cells[k] = cell_rocks(cfg, ring, radius, k, lanes)
		_boxes[k] = _cell_boxes(cells[k])
		added += 1
		_dirty = true
	if _dirty:
		_commit()
	if is_inside_tree():
		_update_feet(eye)
	return done


## Every rock built now, in this scene's frame: [{ id, xf (unscaled), r, v }].
func built() -> Array:
	var out: Array = []
	for k in cells:
		for rk in cells[k]:
			out.append({ "id": ID + str(rk.id), "xf": world_xf(rk), "r": float(rk.r), "v": int(rk.v) })
	return out


## A cell's rocks as the ground's boxes: each a "roof" box in its own frame (a
## field rock's: bump it slowly, crash into it fast, set down on its top).
func _cell_boxes(rocks: Array) -> Array:
	var out: Array = []
	for rk in rocks:
		var box: AABB = FieldRocks.unit(int(rk.v)).box
		var r := float(rk.r)
		var xf := world_xf(rk)
		var mn := box.position * r
		var mx := box.end * r
		out.append({ "id": ID + str(rk.id), "kind": "roof", "min": mn, "max": mx, "rise": "", "visual": false,
			"xf": xf, "ring_rock": true,
			# Kept as _hit_box keeps them, so neither query inverts a frame per call.
			"hit_c": xf * ((mn + mx) * 0.5), "hit_r": ((mx - mn) * 0.5).length(), "hit_inv": xf.affine_inverse() })
	return out


## Every built rock's box (what the ground is asked about).
func boxes() -> Array:
	var out: Array = []
	for k in _boxes:
		out.append_array(_boxes[k])
	return out


## The built rocks into the MultiMeshes (the ground asks boxes_near itself).
func _commit() -> void:
	_dirty = false
	if _mm.is_empty():
		return
	var per: Array = []
	for v in FieldRocks.VARIANTS:
		per.append([])
	for rk in built():
		var xf: Transform3D = rk.xf
		per[int(rk.v)].append(Transform3D(xf.basis * Basis.from_scale(Vector3.ONE * float(rk.r)), xf.origin))
	for v in FieldRocks.VARIANTS:
		var mm: MultiMesh = (_mm[v] as MultiMeshInstance3D).multimesh
		var xs: Array = per[v]
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		(_mm[v] as MultiMeshInstance3D).set_meta("xforms", xs)
