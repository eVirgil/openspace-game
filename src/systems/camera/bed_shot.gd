class_name BedShot
extends Node
## Going to sleep in the ranch's bed: one shot of you getting into bed (your own
## body, so whatever you wear: BedPose's moves) while the camera backs slowly out
## of the bedroom through the partition's doorway; the screen goes black and the
## time moves to morning (`on_black`); then a short shot of you getting up, the
## black lifting, and the camera glides back to you. `done` fires as it hands
## back. It runs where [E] was pressed, so each player sees their own.
##
## While it runs you are locked and your body is the shot's: the player node stops
## processing (as on a speeder's seat), the avatar is set apart from it
## (top_level) and posed here every frame, the weapon in hand is out of sight and
## the HUD layers are hidden. All of it is put back at the end, you standing in
## the aisle beside the bed. Numbers: content/core/flow/bed_shot.json.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const BedPose := preload("res://src/systems/anim/bed_pose.gd")
const PATH := "res://content/core/flow/bed_shot.json"
const STAND_OUT := 1.26          ## where you are left standing (out from the bed's middle): the capsule clear of its frame

signal done

var cfg: Dictionary = {}
var player: Node3D
var rig: Node                    ## CameraRigNode
var avatar: Node3D               ## PlayerAvatar
var bed := Transform3D.IDENTITY  ## the bed's frame in the world (RanchHouse.bed_xf)
var side := -1.0                 ## the aisle's side of the bed (BedPose)
var on_black := Callable()       ## called once, in the black: the morning
var t := 0.0                     ## seconds into the part on screen
var part := "sleep"              ## "sleep", "black", "wake", "back"
var finished := false
var _layer: CanvasLayer
var _black: ColorRect
var _hidden_layers: Array = []
var _hidden_weapons: Array = []
var _was_first := false
var _cut := false


## Starts the shot under `parent` (the town). Everything it needs must be there:
## the caller falls back to a plain fade without a rig or a body.
static func start(parent: Node, who: Node3D, camera_rig: Node, body: Node3D, bed_xf: Transform3D,
		aisle: float, morning: Callable) -> BedShot:
	var s := BedShot.new()
	s.name = "BedShot"
	s.player = who
	s.rig = camera_rig
	s.avatar = body
	s.bed = bed_xf
	s.side = aisle
	s.on_black = morning
	s.cfg = CoreContent.read_json(PATH)
	parent.add_child(s)
	return s


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 20
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_black)
	add_child(_layer)
	_hide_hud(get_tree().root)
	player.set("locked", true)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	_was_first = bool(avatar.get("first_person"))
	avatar.call("set_first_person", false)
	for w in (avatar.get("weapons") as Dictionary).values():
		if (w as Node3D).visible:
			(w as Node3D).visible = false
			_hidden_weapons.append(w)
	avatar.top_level = true
	_pose(BedPose.at(0.0, side, cfg.get("in", {})))
	_camera(cfg.get("sleep", {}), 0.0, true)


## Every HUD layer under the shot's own goes while it runs (put back at the end).
func _hide_hud(n: Node) -> void:
	for c in n.get_children():
		if c is CanvasLayer and c != _layer and (c as CanvasLayer).visible and (c as CanvasLayer).layer < _layer.layer:
			(c as CanvasLayer).visible = false
			_hidden_layers.append(c)
		_hide_hud(c)


func _process(dt: float) -> void:
	step(dt)


## Advance by `dt` seconds (the frame does this; a probe can call it directly).
func step(dt: float) -> void:
	if finished:
		return
	t += dt
	var sl: Dictionary = cfg.get("sleep", {})
	var wk: Dictionary = cfg.get("wake", {})
	match part:
		"sleep":
			_pose(BedPose.at(t, side, cfg.get("in", {})), t - BedPose.total(cfg.get("in", {})))
			_camera(sl, t, false)
			var from := float(sl.get("black_from", 4.5))
			_black.color.a = clampf((t - from) / maxf(float(sl.get("black_s", 1.3)), 0.01), 0.0, 1.0)
			if _black.color.a >= 1.0:
				_go("black")
				if on_black.is_valid():
					on_black.call()
		"black":
			if t >= float(sl.get("hold_s", 0.7)):
				_go("wake")
				_wake_pose(0.0)
				_camera(wk, 0.0, true)
		"wake":
			_wake_pose(t)
			_camera(wk, t, false)
			_black.color.a = 1.0 - clampf(t / maxf(float(wk.get("fade_s", 1.0)), 0.01), 0.0, 1.0)
			if t >= _wake_total() + float(wk.get("tail_s", 0.25)):
				_hand_back()


func _go(p: String) -> void:
	part = p
	t = 0.0


func _wake_total() -> float:
	var wk: Dictionary = cfg.get("wake", {})
	return float(wk.get("lie_s", 0.6)) + BedPose.total(cfg.get("out", {}))


## Lying still for lie_s (breathing), then getting up.
func _wake_pose(tt: float) -> void:
	var lie := float((cfg.get("wake", {}) as Dictionary).get("lie_s", 0.6))
	_pose(BedPose.out_at(maxf(tt - lie, 0.0), side, cfg.get("out", {})), tt + 1.0 if tt < lie else 0.0)


## The body where the pose puts it, in the bed's frame; `asleep` seconds lying
## still (the chest rising and falling, slowly), 0 awake.
func _pose(p: Dictionary, asleep := 0.0) -> void:
	if avatar == null or not is_instance_valid(avatar):
		return
	var b: Basis = p.basis
	avatar.global_transform = bed * Transform3D(b, p.origin)
	var joints: Dictionary = avatar.get("joints")
	for jn in p.joints:
		if joints.has(jn):
			(joints[jn] as Node3D).rotation_degrees = p.joints[jn]
	if joints.has("pelvis"):
		(joints.pelvis as Node3D).position = p.pelvis
	if asleep > 0.0 and joints.has("chest"):
		var k := clampf(asleep / 0.6, 0.0, 1.0)
		(joints.chest as Node3D).rotation_degrees.x -= 2.0 * k * (0.5 - 0.5 * cos(asleep * TAU / 4.2))
	avatar.call("_sync_skin")


## The camera on its eased path through `c` at `tt` seconds (`snap`: a cut).
func _camera(c: Dictionary, tt: float, snap: bool) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	var dur := float(c.get("s", 0.0))
	if dur <= 0.0:
		dur = _wake_total()
	var u := clampf(tt / dur, 0.0, 1.0)
	var k := u * u * (3.0 - 2.0 * u)
	var pos := _v(c.get("from", [-2, 2, 0])).lerp(_v(c.get("to", [-6, 2.4, 0])), k)
	var look := _v(c.get("look_from", [0, 0.8, 0])).lerp(_v(c.get("look_to", [0, 0.7, 0])), k)
	var at := bed * pos
	var xf := Transform3D(Basis.looking_at(bed * look - at, bed.basis.y.normalized()), at)
	var fov := float(c.get("fov", 55.0))
	if snap:
		rig.call("snap_override", xf, fov)
		_cut = true
	else:
		rig.call("set_override", xf, fov)


## A bed-frame place from the file, its z turned to the aisle's side.
func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]) * side)


## You stand in the aisle, facing out of it, your own again; the camera glides back
## to you from the shot's (looking the way the shot did).
func _hand_back() -> void:
	finished = true
	var look_dir: Vector3 = -(rig.call("camera") as Camera3D).global_basis.z if rig != null and is_instance_valid(rig) else Vector3.ZERO
	_restore()
	if rig != null and is_instance_valid(rig):
		var tilt = player.get("tilt")
		var tb: Basis = tilt if tilt is Basis else Basis.IDENTITY
		var d := tb.inverse() * look_dir
		var r = rig.get("rig")
		if r != null and Vector2(d.x, d.z).length() > 0.01:
			r.yaw = atan2(d.x, d.z)
			r.pitch = clampf(asin(clampf(d.y, -1.0, 1.0)), -0.4, 0.2)
	done.emit()
	queue_free()


## Everything as it was, you standing beside the bed.
func _restore() -> void:
	for l in _hidden_layers:
		if is_instance_valid(l):
			(l as CanvasLayer).visible = true
	_hidden_layers.clear()
	if rig != null and is_instance_valid(rig) and _cut:
		rig.call("clear_override")
		_cut = false
	var ok := player != null and is_instance_valid(player)
	if avatar != null and is_instance_valid(avatar):
		avatar.top_level = false
		var tilt = player.get("tilt") if ok else null
		var tb: Basis = tilt if tilt is Basis else Basis.IDENTITY
		var face := tb.inverse() * (bed.basis * Vector3(0, 0, side))
		avatar.set("facing_yaw", atan2(face.x, face.z))
		avatar.call("set_first_person", _was_first)
	if ok:
		player.global_position = bed * Vector3(0.0, 0.05, STAND_OUT * side)
		player.process_mode = Node.PROCESS_MODE_INHERIT
		player.set("locked", false)
		if player.has_method("align_to_ground"):
			player.call("align_to_ground", true)       # also sits the avatar back on it, facing out
	for w in _hidden_weapons:
		if is_instance_valid(w):
			(w as Node3D).visible = true
	_hidden_weapons.clear()


func _exit_tree() -> void:
	if not finished:
		finished = true
		_restore()
