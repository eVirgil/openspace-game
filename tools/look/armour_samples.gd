extends SceneTree
## Renders the helmet samples the fences show on their quantonium armour cards, one
## per colour: the player in the guard's armour ("guard:<colour>" on every part),
## framed on the helmet from a three-quarter front view, on a transparent square.
## Each armour item points at its own ("sample", content/core/items/quantonium_armour*.json)
## and the trade menu shows it as the card's picture (GearController._art), so you
## see the colour before you buy it.
## Needs a window (not --headless) to render. The first load prints autoload compile
## errors when run with -s; the renders still go through.
##   godot --path . -s res://tools/look/armour_samples.gd -- [colours=desert,white,...] [px=160]

const OUT := "res://assets/ui/armour_samples/%s.png"
const COLOURS := ["desert", "white", "black", "navy", "oxblood", "blood"]

var _frame := 0
var _vp: SubViewport
var _cam: Camera3D
var _body: Node3D
var _kit: CharacterKit
var _todo: Array = []
var _colour := ""

func _initialize() -> void:
	var px := 160
	_todo = COLOURS.duplicate()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("colours="):
			_todo = Array(a.substr(8).split(","))
		elif a.begins_with("px="):
			px = int(a.substr(3))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	_vp = SubViewport.new()
	_vp.size = Vector2i(px * 4, px * 4)    # drawn big and shrunk, so the edges are smooth
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_8X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8a8e96")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()    # warm key from the front left, above
	key.light_color = Color("#fff4e6")
	key.light_energy = 1.5
	key.rotation_degrees = Vector3(-35, -30, 0)
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()    # cool rim from behind right, so a dark helmet keeps its shape
	rim.light_color = Color("#b8c8e0")
	rim.light_energy = 0.9
	rim.rotation_degrees = Vector3(-15, 150, 0)
	_vp.add_child(rim)
	_cam = Camera3D.new()
	_cam.fov = 22.0
	_vp.add_child(_cam)
	_cam.make_current()
	_kit = CharacterKit.new(LookMaterials.new(), 0.0)
	set_meta("px", px)
	_next()

func _next() -> void:
	if _body != null:
		_body.queue_free()
		_body = null
	if _todo.is_empty():
		quit()
		return
	_colour = str(_todo.pop_front())
	var piece := "guard:" + _colour
	_body = _kit.build("player_smuggler", "idle", { "head": piece, "torso": piece, "legs": piece })
	_vp.add_child(_body)
	_frame = 0

func _process(_d: float) -> bool:
	if _body == null:
		return false
	_frame += 1
	if _frame == 5:
		# The skeleton has posed by now; frame on its head bone. He faces +Z.
		var hp := Vector3.ZERO
		for sk in _body.find_children("*", "Skeleton3D", true, false):
			var i: int = sk.find_bone("Head")
			if i >= 0:
				hp = sk.global_transform * sk.get_bone_global_pose(i).origin
		var aim := hp + Vector3(0, 0.09, 0.05)
		_cam.position = aim + Vector3(0.55, 0.12, 0.95)
		_cam.look_at(aim)
	if _frame == 30:
		var img := _vp.get_texture().get_image()
		var px := int(get_meta("px"))
		img.resize(px, px, Image.INTERPOLATE_LANCZOS)
		var out := ProjectSettings.globalize_path(OUT % _colour)
		img.save_png(out)
		print("armour_samples: wrote ", out)
		_next()
	return false
