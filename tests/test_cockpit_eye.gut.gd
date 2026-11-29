extends GutTest
## The cockpit view's camera sits where the pilot can see out: for every ship the
## player can fly, nothing of her own hull is straight above the eye or ahead of
## it (ChaseCamera.cockpit_eye, a look's "cockpit_eye" times its "scale"). The
## frigate, the freighter's model at twice the size, once put the eye inside the
## hull, so the cockpit view showed only the inside of the model.

const ChaseCamera := preload("res://src/systems/camera/chase_camera.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const SHIPS := ["interceptor", "freighter", "frigate", "courier", "gunship"]
const CLEAR := 30.0     ## m: no hull this close above or ahead of the eye


## Every visible triangle of the built look, in the ship's own frame.
func _faces(v: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var inv := v.global_transform.affine_inverse()
	for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var xf := inv * mi.global_transform
		for p in mi.mesh.get_faces():
			out.append(xf * p)
	return out


func _hit(faces: PackedVector3Array, from: Vector3, dir: Vector3) -> float:
	var best := INF
	for t in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, faces[t], faces[t + 1], faces[t + 2])
		if hit != null:
			best = minf(best, from.distance_to(hit))
	return best


func test_every_flyable_ship_sees_out() -> void:
	var content = CoreContent.new()
	content.load_from()
	var kit := ShipKit.new()
	for id in SHIPS:
		var look_id := str(content.get_ship(id).get("look", ""))
		assert_true(kit.has_look(look_id), "%s has a look" % id)
		var v: Node3D = kit.build(look_id)
		add_child_autofree(v)
		var faces := _faces(v)
		assert_gt(faces.size(), 0, "%s has a hull" % id)
		var eye := ChaseCamera.cockpit_eye(kit.looks.get(look_id, {}))
		for dir in [Vector3.UP, Vector3.FORWARD, Vector3(0, 0.3, -1).normalized()]:
			assert_gt(_hit(faces, eye, dir), CLEAR, "%s: hull %s of the cockpit eye %s" % [id, dir, eye])


func test_eye_scales_with_the_look() -> void:
	var small := ChaseCamera.cockpit_eye({ "cockpit_eye": [0.0, 1.3, -1.5] })
	var big := ChaseCamera.cockpit_eye({ "cockpit_eye": [0.0, 1.3, -1.5], "scale": 2.0 })
	assert_eq(big, small * 2.0)
	assert_eq(ChaseCamera.cockpit_eye({}), ChaseCamera.COCKPIT_EYE, "no cockpit_eye: the old eye")


func test_fit_look_sets_the_cockpit_offset() -> void:
	var cam := ChaseCamera.new()
	cam.fit_look({ "length": 18.0, "scale": 2.0, "cockpit_eye": [0.0, 1.3, -1.5] })
	assert_eq(cam.cockpit_offset, Vector3(0.0, 2.6, -3.0))
	cam.mode = ChaseCamera.Mode.COCKPIT
	assert_eq(cam.desired(Transform3D.IDENTITY).origin, Vector3(0.0, 2.6, -3.0))
