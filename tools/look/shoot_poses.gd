extends SceneTree
## A pose sheet of kit pieces: one body in four test poses (rest, arms up, knee up
## with the head turned, hands in with a twist), front over back, posed straight on
## the model's own skeleton. The quick check that an outfit bends where it should
## (a hand left at the hip, a jacket that swings up with the arm, an elbow that
## folds in the forearm all show at once), before any dance is run in game.
##
##   godot --path . -s res://tools/look/shoot_poses.gd -- glb=res://assets/characters/kit/parts.glb \
##       out=res://test_results/parts/poses_whites.png show=rave_frond_head,rave_whites_body
##
## glb: the model (res:// or a full path); show: the meshes to show; out: the PNG.
## Opens a window (a real GPU), like shoot_sheet.gd.
var _out := ""
var _glb := ""
var _show: PackedStringArray
var _todo: Array = []
const W := 330
const H := 600
const POSES := [
	[],
	[["LeftArm", "z", 115.0], ["RightArm", "z", -115.0], ["LeftForeArm", "z", 50.0], ["RightForeArm", "z", -50.0]],
	[["LeftUpLeg", "x", -80.0], ["LeftLeg", "x", 95.0], ["Head", "y", 45.0], ["RightArm", "x", -70.0], ["RightForeArm", "x", -60.0]],
	[["Spine1", "y", 30.0], ["Hips", "z", 8.0], ["LeftArm", "x", -45.0], ["LeftForeArm", "y", 100.0], ["RightArm", "z", -70.0], ["RightForeArm", "y", -120.0], ["Neck", "x", 20.0], ["RightUpLeg", "z", -25.0]],
]

func _init():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): _out = ProjectSettings.globalize_path(a.substr(4))
		if a.begins_with("glb="): _glb = ProjectSettings.globalize_path(a.substr(4))
		if a.begins_with("show="): _show = a.substr(5).split(",")
	var size := Vector2i(W * POSES.size(), H * 2)
	DisplayServer.window_set_size(size)
	root.size = size
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#cfcfd4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c8c8c8")
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var key := DirectionalLight3D.new(); key.rotation_degrees = Vector3(-35, 30, 0); key.light_energy = 1.1; root.add_child(key)
	var fill := DirectionalLight3D.new(); fill.rotation_degrees = Vector3(-20, 200, 0); fill.light_energy = 0.6; root.add_child(fill)
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	doc.append_from_file(_glb, st)
	for row in 2:
		for i in POSES.size():
			var model: Node3D = doc.generate_scene(st)
			root.add_child(model)
			model.position = Vector3((i - (POSES.size() - 1) * 0.5) * 1.5, -row * 2.6, 0)
			if row == 1:
				model.rotation.y = PI
			for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				mi.visible = _show.has(String(mi.name))
			var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
			_todo.append([skel, POSES[i]])
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 5.2
	root.add_child(cam)
	cam.position = Vector3(0, -1.3, 10)
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_shoot.call_deferred()

## Turns each named bone about a body axis (x right, y up, z forward), parents first.
func _pose(skel: Skeleton3D, turns: Array) -> void:
	var by := {}
	for t in turns:
		by[t[0]] = t
	var glob := {}
	for b in skel.get_bone_count():
		var parent := skel.get_bone_parent(b)
		var pg: Transform3D = glob[parent] if parent >= 0 else Transform3D()
		var g := pg * skel.get_bone_rest(b)
		var nm := skel.get_bone_name(b).split("_")[0]     # a second instance's bones come back as Name_2
		if by.has(nm):
			var axis := Vector3.RIGHT if by[nm][1] == "x" else (Vector3.UP if by[nm][1] == "y" else Vector3.BACK)
			g.basis = Basis(axis, deg_to_rad(by[nm][2])) * g.basis
			var local := pg.affine_inverse() * g
			skel.set_bone_pose_rotation(b, local.basis.get_rotation_quaternion())
		glob[b] = g

func _shoot():
	for k in 3: await process_frame
	for t in _todo:
		_pose(t[0], t[1])
	for k in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out)
	print("pose: wrote ", _out)
	quit()
