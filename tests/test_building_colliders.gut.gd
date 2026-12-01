extends GutTest
## Issue #938: every building piece you can stand on or fly into has a collider.
## For every building look in the tide town's kit, a ray cast down onto its roof
## hits a collider within 0.3 m of the drawn top. The drawn top is the same ray
## against the drawn pieces themselves (trimeshes made here, test only), leaving
## out the wisps nobody stands on (an antenna's mast and bars).

const KIT := preload("res://src/systems/world/town_buildings.gd")
const Greybox := preload("res://src/systems/world/greybox.gd")
const DRAWN_LAYER := 1 << 9           ## the test's own layer for the drawn pieces
const SOLID_LAYER := 1                ## the colliders the game makes (a house's box, the look's solids)
const TOLERANCE := 0.3
const INSET := 0.8                    ## roof points stay this far in from the walls (door visors, window frames)
const STEP := 0.9

var _root: Node3D


func before_each() -> void:
	_root = Node3D.new()
	add_child_autofree(_root)


## One of each building look in the tide town (its solid boxes: houses, towers,
## the cantina hall, a stall's back), as the town data has it.
func _tide_looks(pid: String = "port_tide") -> Dictionary:
	var out := {}
	var town = PlanetGen.build(pid).get("town")
	if not (town is Dictionary) or not town.has("boxes"):
		return out
	for b in town.boxes:
		var lk := str(b.get("look", ""))
		if str(b.kind) == "solid" and lk != "" and not out.has(lk) and KIT.new(LookMaterials.new(), null).has_method("_look_" + lk):
			out[lk] = b
	return out


## Builds box `b` as the town does: its Greybox box, and the look with its solids.
## Adds a trimesh body per big drawn piece on DRAWN_LAYER.
func _build(b: Dictionary) -> void:
	var cs := Greybox.center_size(b)
	var tb := Greybox.turned(b)
	_root.add_child(Greybox.make_box(str(b.id), cs[0], tb.get("size", cs[1]), Color.GRAY, tb.get("basis", Basis.IDENTITY), str(b.get("shape", "")) == "round"))
	var kit = KIT.new(LookMaterials.new(), null)
	kit.clutter = false
	assert_true(kit.build(b), "%s builds" % b.look)
	for key in kit._groups:
		var g: Array = kit._groups[key]
		var mesh: Mesh = g[0]
		var a := mesh.get_aabb()
		for w: Transform3D in g[2]:
			var size := a.size * w.basis.get_scale()
			if size.x * size.z < 0.1 or size.x * size.y * size.z < 0.03:
				continue                      # a mast, a bar, a beacon: visual only
			var body := StaticBody3D.new()
			body.collision_layer = DRAWN_LAYER
			body.collision_mask = 0
			body.transform = w
			var shape := CollisionShape3D.new()
			shape.shape = mesh.create_trimesh_shape()
			body.add_child(shape)
			_root.add_child(body)
	kit.flush(_root)                          # the look's own colliders (Props bodies)


func _down(space: PhysicsDirectSpaceState3D, p: Vector3, mask: int) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60.0, p - Vector3.UP * 5.0, mask)
	q.hit_back_faces = false
	var hit := space.intersect_ray(q)
	return float(hit.position.y) if not hit.is_empty() else -INF


func test_a_ray_onto_every_roof_in_the_tide_town_hits_a_collider_at_the_drawn_top() -> void:
	var looks := _tide_looks()
	assert_gt(looks.size(), 3, "the tide town has its kit's looks")
	await _check(looks)


## The fix is in the shared kit, so every town's buildings get it.
func test_every_towns_buildings_too() -> void:
	var looks := {}
	for pid in PlanetGen.ids():
		var own := _tide_looks(pid)
		for lk in own:
			if not looks.has(lk):
				looks[lk] = own[lk]
	assert_gt(looks.size(), 7, "the looks of every planet's town")
	await _check(looks)


func _check(looks: Dictionary) -> void:
	var spaced := 0.0
	for lk in looks:                          # far apart, so one house's ray never lands on the next
		var b: Dictionary = looks[lk].duplicate(true)
		var c := (Vector3(float(b.min[0]), 0, float(b.min[2])) + Vector3(float(b.max[0]), 0, float(b.max[2]))) * 0.5
		for i in [0, 2]:
			b.min[i] = float(b.min[i]) - c[i] + (spaced if i == 0 else 0.0)
			b.max[i] = float(b.max[i]) - c[i] + (spaced if i == 0 else 0.0)
		looks[lk] = b
		_build(b)
		spaced += 60.0
	await wait_physics_frames(3)
	var space := _root.get_world_3d().direct_space_state
	for lk in looks:
		var b: Dictionary = looks[lk]
		var cs := Greybox.center_size(b)
		var tb := Greybox.turned(b)
		var size: Vector3 = tb.get("size", cs[1])
		var basis: Basis = tb.get("basis", Basis.IDENTITY)
		var worst := 0.0
		var where := Vector3.ZERO
		var x := -size.x * 0.5 + INSET
		while x <= size.x * 0.5 - INSET:
			var z := -size.z * 0.5 + INSET
			while z <= size.z * 0.5 - INSET:
				var p: Vector3 = cs[0] + basis * Vector3(x, 0, z)
				var drawn := _down(space, p, DRAWN_LAYER)
				var solid := _down(space, p, SOLID_LAYER)
				if drawn > -INF and drawn - solid > worst:
					worst = drawn - solid
					where = p
				z += STEP
			x += STEP
		assert_lt(worst, TOLERANCE, "%s: the roof's collider is within %.1f m of its drawn top (worst %.2f m at %s)" % [lk, TOLERANCE, worst, where])
