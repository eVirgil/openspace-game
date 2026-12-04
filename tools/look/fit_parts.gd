extends SceneTree
## Puts separately generated parts on a split character's skeleton (issue #48). Each
## part was made by Hyper3D from renders of one split part (tools/look/shoot_sheet.gd,
## crops), so it has the right shape but no rig and the generator's own scale.
##
##   godot --headless --path . -s res://tools/look/fit_parts.gd -- id=smuggler
##
## Reads "fit" from content/look/character_models.json:
##   out:   res:// path of the fitted model
##   parts: { part name: { source: raw .glb, decimate: triangles,
##            from: reference part (default: the same name; a new name adds a piece),
##            uniform: true to keep the piece's proportions (smallest axis ratio, centred
##              on the box, standing on its floor); axis: "y" scales by height alone, so a
##              hat brim or a pauldron sticking out past the body is not squeezed in;
##              scale: a correction on top, chosen by eye,
##            box: { min, max } to fit into instead of the reference part's bounds,
##            trim_top: share of the piece's height cut off the top first,
##            yaw: degrees to turn the piece about the vertical axis first,
##            straighten: share of the height that is hips; the legs below are
##              stood up straight (a piece generated mid-stride),
##            align_top: share of the height whose middle is matched to the
##              reference's (a waistband onto the hips) instead of the bounds',
##            socket: "neck" puts a head on the kit's neck socket (fit.socket, see
##              _head_on_socket): its chin where every head's is, its neck the
##              socket's cylinder, so it meets any body cut to the socket,
##            smooth: [{ ellipsoid, passes }] smooths the surface inside (see _smooth_zone),
##            paint: [zones] tones the piece's own texture (see _paint_piece; a zone's
##              flat_normal: true irons the normal map flat there too),
##            recolor: as a dress's, bakes a new base colour into the piece (the
##              nomad heads came back grey and brass and are baked to sand and bone),
##            fill: { liner, discs, thin } fills a piece the generator left torn or
##              hollow with plain shapes instead of a new render, and thins what the
##              mesh optimiser can not (tools/look/fill_piece.gd: the goggle head's
##              hood came back in shreds, see-through from every side),
##            texture_size: largest side of the piece's textures in pixels (keeps
##              parts.glb under GitHub's 100 MB file limit),
##            after_dress: true fits the piece after the outfits, so a new piece's
##              textures go on the end and the extracted files keep their names } }
##   dress: { outfit name: { source: raw .glb of a whole dressed character, decimate,
##            uniform, axis, scale, texture_size (as a part's), retarget: true (or
##            { shoulder_lift }) reshapes a rigged outfit onto the base skeleton's joints,
##            so it bends where the skeleton does (see _retarget), sleeves: true keeps
##            its arm weights to the sleeves (see _sleeves), neck: { cut, r, collar }
##            takes the outfit's own head off at the kit's neck socket (see _cut_neck),
##            paint (as a part's, on a whole body), whole: true keeps the
##            pieces not skipped as one mesh, <outfit>_body (a body worn whole, under
##            any head), own_weights: true keeps a rigged source's own
##            weights (bones matched by name) instead of the copied ones, recolor: { swaps: { "#from": "#to" }, tol, min_l } bakes
##            a new base colour into the outfit's texture (level: true makes the swapped
##            colour's middle brightness the new colour's, so pieces levelled to one skin
##            are as light as each other; contrast: how much of its own light and shade
##            it keeps; rough: one roughness for what was swapped), move: [{ from, to, hue, min_sv,
##            above }] hands triangles of one colour to another piece, trim_top: { part: share of its height cut off the
##            top, e.g. stray scarf bits above the collar }, trim_below: { part: [y, radius] }
##            drops the part's triangles under y and within radius of the vertical axis
##            (hanging armour between the hands; the hands, further out, stay) }, skip: [parts left out, e.g. a head replaced by a
##            separately made piece in `parts`], rigged: true when the source has a human-template
##            skeleton (Hyper3D rigging): its limbs are first turned to the reference
##            body's rest pose, so a costume made in any A-pose lines up } } (optional)
## The reference is the character's split model (its "out", from prep_character.gd).
## For every part:
## - fit: scale and move the new mesh, per axis, onto the reference part's bounds;
## - skin: each vertex copies the bones and weights of the nearest reference vertex
##   of the same part (a grid lookup), so the part bends like the original.
## The reference part's mesh is swapped for the new one: same node, skin and skeleton.
## A piece with its own name (a helmet `from` the head) is added beside it instead.
## A dressed outfit is fitted by height onto the whole reference body, and each vertex
## copies its weights and its part from the nearest reference vertex, so every outfit
## is cut at the same seams: it becomes <outfit>_<part> for each reference part, and
## any outfit's head goes with any other's torso and legs.

const CFG_PATH := "res://content/look/character_models.json"
const CELL := 0.03
const Prep := preload("res://tools/look/prep_character.gd")
const Recolor := preload("res://tools/look/recolor_fitted.gd")
const Fill := preload("res://tools/look/fill_piece.gd")

var _sockets := {}                 ## fit.socket: the joints heads and bodies are made to (see _head_on_socket)


func _init() -> void:
	var id := "smuggler"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("id="):
			id = a.substr(3)
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CFG_PATH))
	var cfg: Dictionary = all.get(id, {})
	if not cfg.has("fit"):
		push_error("fit: no fit config for '%s'" % id)
		quit(1)
		return
	var scene := _load(str(cfg.out))
	if scene == null:
		quit(1)
		return
	_sockets = cfg.fit.get("socket", {})
	var parts: Dictionary = cfg.fit.get("parts", {})
	var refs := {}                     ## reference meshes, before any swap
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		refs[String(mi.name)] = mi.mesh
	## Pieces marked after_dress are fitted after the outfits, so their nodes and
	## textures come last in the file: the textures already there keep their numbers
	## (parts_model_normal11.png and the rest, which the data names).
	for late in [false, true]:
		if late:
			var bases: Array = []
			for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
				if refs.has(String(mi.name)) and mi.skin != null:
					bases.append(mi)
			for outfit in cfg.fit.get("dress", {}):
				_dress(outfit, cfg.fit.dress[outfit], bases, refs)
		for part in parts:
			if bool(parts[part].get("after_dress", false)) != late:
				continue
			if not _fit_part(scene, refs, part, parts[part], str(cfg.out)):
				quit(1)
				return
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_scene(scene, state)
	var out := ProjectSettings.globalize_path(str(cfg.fit.out))
	if doc.write_to_filesystem(state, out) != OK:
		push_error("fit: cannot write " + out)
		quit(1)
		return
	print("fit: wrote ", out)
	scene.free()
	quit()


func _fit_part(scene: Node, refs: Dictionary, part: String, pc: Dictionary, out: String) -> bool:
	var from := str(pc.get("from", part))
	var ref := scene.find_child(from, true, false) as MeshInstance3D
	if ref == null or ref.skin == null or not refs.has(from):
		push_error("fit: no skinned part '%s' in %s" % [from, out])
		return false
	var target := ref
	if from != part:
		target = MeshInstance3D.new()
		target.name = part
		target.skin = ref.skin
		target.transform = ref.transform
		ref.get_parent().add_child(target)
		target.owner = scene
		target.skeleton = target.get_path_to(ref.get_node(ref.skeleton))
	_fit(target, refs[from], pc)
	return true


static func _load(path: String) -> Node:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path), state) != OK:
		push_error("fit: cannot read " + path)
		return null
	return doc.generate_scene(state)


func _fit(target: MeshInstance3D, ref_mesh: Mesh, pc: Dictionary) -> void:
	var src := _source(pc)
	if src.is_empty():
		return
	var arr: Array = src[0]
	if pc.has("texture_size"):
		src[1] = _shrunk(src[1], int(pc.texture_size))
	if pc.has("recolor"):
		src[1] = _recolored(src[1], pc.recolor)
	var to := ref_mesh.get_aabb()
	if pc.has("box"):
		var lo := Vector3(pc.box.min[0], pc.box.min[1], pc.box.min[2])
		to = AABB(lo, Vector3(pc.box.max[0], pc.box.max[1], pc.box.max[2]) - lo)
	if pc.has("yaw"):
		_turn(arr, deg_to_rad(float(pc.yaw)))
	if float(pc.get("trim_top", 0.0)) > 0.0:
		arr = _trim_top(arr, float(pc.trim_top))
	var k := _place(arr, to, pc)
	var ref_arr := ref_mesh.surface_get_arrays(0)
	var zones: Array = (pc.get("paint", []) as Array).duplicate()
	if pc.has("socket"):
		var sk: Dictionary = _sockets[str(pc.socket)]
		var on := _head_on_socket(arr, sk)
		# the neck's skin, toned to the socket's so it matches every body's
		zones.push_front({"box": [[-1, -1, -1], [1, float(on.top) + 0.03, 1]], "color": str(sk.skin), "feather": 0.02,
			"detail": float(sk.get("detail", 0.4)), "min_s": 0.15})
	for sz: Dictionary in pc.get("smooth", []):
		_smooth_zone(arr, sz)
	if float(pc.get("align_top", 0.0)) > 0.0:
		_align_top(arr, ref_arr[Mesh.ARRAY_VERTEX], float(pc.align_top))
	if float(pc.get("straighten", 0.0)) > 0.0:
		_straighten(arr, float(pc.straighten), ref_arr[Mesh.ARRAY_VERTEX])
	if pc.has("fill"):
		var filled: Array = Fill.apply(arr, src[1], pc.fill)
		arr = filled[0]
		src[1] = filled[1]
	var per := (ref_arr[Mesh.ARRAY_BONES] as PackedInt32Array).size() / (ref_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	_skin_from(arr, ref_arr, per)
	target.mesh = _mesh(arr, src[1], per)
	_paint_piece(target.owner if target.owner != null else target.get_parent(), String(target.name), zones)
	print("fit: %s  %d triangles, scale %s" % [target.name, (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, k])


## The neck socket (fit.socket.neck): one joint every head and every body is made
## to, so any head meets any body on the same clean ring.
##   axis [x, z], radius [rx, rz]: an upright elliptical cylinder, the neck where
##     head and body meet;
##   chin [y, z]: where a head's chin sits (its lowest point, and how far forward);
##   top: a head's neck is the cylinder exactly below this height (just under the
##     jaw); a body's cut is at or under it;
##   bottom: how far down a head's neck reaches (under every body's cut), drawn
##     in by `tuck` metres under the ring so it stays clear of a collar's inside;
##   proud: how far a body's ring stands outside the head's neck (metres);
##   skin: the colour both are toned to beside the joint, so they match across it.
## A head (part "socket": "neck") is moved so its chin is on `chin`, and its neck,
## ragged and its own width as generated, is made the cylinder exactly and drawn
## down to `bottom`. A body (dress "neck": { cut, r, collar }) loses its own head
## above `cut`, and its neck there is made the cylinder plus `proud`: the head's
## neck goes down inside it like a neck in a collar. Both follow the base body's
## weights beside the joint, so it stays shut when the head turns.
const SOCKET_BINS := 24


## The cylinder's radius toward angle `a` (atan2(z, x) about the axis).
static func _socket_r(sk: Dictionary, a: float) -> float:
	var rx := float(sk.radius[0])
	var rz := float(sk.radius[1])
	return rx * rz / sqrt(pow(rz * cos(a), 2.0) + pow(rx * sin(a), 2.0))


## How far the neck's own surface is from the axis, per angle bin: the middle
## value of the points between `y0` and `y1` nearer than `reach`, empty bins
## taken from their neighbours, smoothed round.
static func _neck_profile(v: PackedVector3Array, axis: Vector2, y0: float, y1: float, reach: float) -> PackedFloat32Array:
	var lists: Array = []
	for b in SOCKET_BINS:
		lists.append([])
	for p in v:
		if p.y < y0 or p.y > y1:
			continue
		var d := Vector2(p.x, p.z) - axis
		if d.length() < reach:
			(lists[int((d.angle() + PI) / TAU * SOCKET_BINS) % SOCKET_BINS] as Array).append(d.length())
	var out := PackedFloat32Array()
	out.resize(SOCKET_BINS)
	var any := false
	for b in SOCKET_BINS:
		var l: Array = lists[b]
		l.sort()
		out[b] = float(l[l.size() / 2]) if l.size() > 0 else -1.0
		any = any or l.size() > 0
	if not any:
		out.fill(reach * 0.5)
		return out
	var filled := out.duplicate()
	for b in SOCKET_BINS:
		if out[b] < 0.0:
			for step in range(1, SOCKET_BINS):
				var l := out[posmod(b - step, SOCKET_BINS)]
				var r := out[posmod(b + step, SOCKET_BINS)]
				if l > 0.0 or r > 0.0:
					filled[b] = l if r <= 0.0 else (r if l <= 0.0 else (l + r) * 0.5)
					break
	var sm := filled.duplicate()
	for b in SOCKET_BINS:
		sm[b] = (filled[posmod(b - 1, SOCKET_BINS)] + filled[b] * 2.0 + filled[posmod(b + 1, SOCKET_BINS)]) * 0.25
	return sm


static func _profile_at(prof: PackedFloat32Array, a: float) -> float:
	var f := (a + PI) / TAU * SOCKET_BINS - 0.5
	var b := int(floor(f))
	return lerpf(prof[posmod(b, SOCKET_BINS)], prof[posmod(b + 1, SOCKET_BINS)], f - floor(f))


## A head onto the socket. Returns { top: the height its neck is the exact
## cylinder below (the socket's) }.
static func _head_on_socket(arr: Array, sk: Dictionary) -> Dictionary:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var axis := Vector2(sk.axis[0], sk.axis[1])
	var lo := INF
	var hi := -INF
	for p in v:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	# The chin: the lowest point of the face's front (the lower part of the piece,
	# so a crest reaching forward higher up is not taken for the face).
	var half := lo + (hi - lo) * 0.45
	var front := -INF
	for p in v:
		if p.y < half:
			front = maxf(front, p.z)
	var chin_y := INF
	for p in v:
		if p.y < half and p.z > front - 0.045:
			chin_y = minf(chin_y, p.y)
	var chin_z := -INF
	var x0 := INF
	var x1 := -INF
	for p in v:
		if p.y >= chin_y and p.y < chin_y + 0.025:
			chin_z = maxf(chin_z, p.z)
		if p.y >= chin_y and p.y < chin_y + 0.06:
			x0 = minf(x0, p.x)
			x1 = maxf(x1, p.x)
	var shift := Vector3(axis.x - (x0 + x1) * 0.5, float(sk.chin[0]) - chin_y, float(sk.chin[1]) - chin_z)
	for i in v.size():
		v[i] += shift
	lo += shift.y
	# The neck: its own outline under the jaw, then the cylinder below `top`.
	var ragged := lo + 0.012
	var top := float(sk.top)
	var bottom := float(sk.bottom)
	var tuck := float(sk.get("tuck", 0.008))
	if ragged > top - 0.008:
		push_warning("fit: this head's neck ends %.3f, too short for the socket's top %.3f" % [lo, top])
	var own := _neck_profile(v, axis, maxf(ragged, top - 0.03), top + 0.005, 0.11)
	var wide := 0.0
	for r in own:
		wide += r / SOCKET_BINS
	for i in v.size():
		var p := v[i]
		if p.y > top + 0.03:
			continue
		var d := Vector2(p.x, p.z) - axis
		var a := d.angle()
		var ro := _profile_at(own, a)
		var rs := _socket_r(sk, a)
		# The jaw, further out, keeps its shape; under the ring everything is neck
		# (a neck's end flares out toward the shoulders it was cut from).
		var wr := lerpf(1.0, 1.0 - smoothstep(1.25, 1.6, d.length() / ro), smoothstep(top - 0.002, top + 0.006, p.y))
		if wr <= 0.0:
			continue
		var dir := d.normalized() if d.length() > 0.0001 else Vector2.RIGHT
		var scaled := d.length() * lerpf(1.0, rs / ro, (1.0 - smoothstep(top, top + 0.03, p.y)) * wr)
		var exact := (1.0 - smoothstep(top, top + 0.01, p.y)) * wr   # 1 = on the cylinder itself
		var r := lerpf(scaled, rs, exact)
		if p.y < ragged:
			p.y = bottom                # the ragged end, drawn down into every body's collar
		# Under the ring the neck draws in, a plug: tight at the body's ring, clear of
		# the collar's inside below it (a collar's flat triangles cut inside its curve).
		r -= tuck * smoothstep(top - 0.004, top - 0.012, p.y) * wr
		p.x = axis.x + dir.x * r
		p.z = axis.y + dir.y * r
		v[i] = p
		var out := Vector3(dir.x / float(sk.radius[0]), 0.0, dir.y / float(sk.radius[1])).normalized()
		nr[i] = nr[i].lerp(out, exact).normalized()
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	print("fit: head on the socket, moved %s, neck %.3f across to %.3f, its end %.3f drawn down to %.3f" % [shift, wide * 2.0, float(sk.radius[0]) * 2.0, lo, bottom])
	return {"top": top}


## Reshapes a rigged outfit onto the base skeleton (dress "retarget": true).
## A generated body has its own proportions (a slim dancer's arms are a fifth
## shorter than the base body's, her shoulders narrower, her knees higher), but
## in game it is bent by the base skeleton: an elbow that folds 4 cm from the
## mesh's own elbow kinks the forearm, and a hand that hangs where the base
## body's thigh is gets the thigh's weights and stays at the hip when the arm
## lifts. So each of the outfit's own joints (its rig's, the same human template
## as the base skeleton's) is moved onto the base skeleton's, and the limb
## between two joints is stretched evenly along its length.
##   Hips, spine, arms and legs: joint onto joint, stretched along the bone.
##   Neck and head: moved with the chest (the head is cut at the socket, and a
##     rig's neck joint sits anywhere from 4 to 9 cm under a collar).
##   Shoulders: lifted no more than `shoulder_lift` (default 0.025) above the
##     chest's own move: a jacket's dropped sleeve seam puts the rig's shoulder
##     centimetres low, and lifting it all the way would shrug the jacket up
##     round the ears.
##   Hands and feet: moved whole with the wrist and ankle; a foot keeps its own
##     height off the floor (a platform sole is not pushed into the ground).
## Left and right joints are evened out first (a rig's two sides differ by a
## centimetre on a symmetric body). The moves are blended by the outfit's own
## weights, and it keeps them (own_weights): with its joints on the skeleton's
## they bend it where it was made to bend, and they know a jacket rides up with
## the arms. (The base body's weights, copied from the nearest point, were tried:
## cloth beside an arm took the arm's weights point by point and tore.) The legs
## are not taken off the arms (_off_the_arms): the hands now hang where the base
## body's do, clear of the thighs. Returns { bone: how far it moved }.
const RETARGET_NEXT := {
	"Hips": "Spine", "Spine": "Spine1", "Spine1": "Spine2",
	"LeftShoulder": "LeftArm", "LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand",
	"RightShoulder": "RightArm", "RightArm": "RightForeArm", "RightForeArm": "RightHand",
	"LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot", "RightUpLeg": "RightLeg", "RightLeg": "RightFoot",
}
const RETARGET_BONES := ["Hips", "Spine", "Spine1", "Spine2",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]


static func _retarget(arr: Array, names: PackedStringArray, joints: Dictionary, skel: Skeleton3D, floor_y: float, opt: Dictionary) -> Dictionary:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / v.size()
	var from := {}
	var to := {}
	for b in RETARGET_BONES:
		var bi := skel.find_bone(b)
		if joints.has(b) and bi >= 0:
			from[b] = joints[b]
			to[b] = skel.get_bone_global_rest(bi).origin
	if not from.has("Hips") or not from.has("Spine2"):
		push_error("fit: retarget needs the outfit's own Hips and Spine2 joints")
		return {}
	# Even the two sides out about the body's middle.
	var mid: float = ((from["Hips"] as Vector3).x + (from["Spine2"] as Vector3).x) * 0.5
	for b in RETARGET_BONES:
		if b.begins_with("Left") and from.has(b) and from.has("Right" + b.substr(4)):
			var l: Vector3 = from[b]
			var r: Vector3 = from["Right" + b.substr(4)]
			var half := ((l.x - mid) - (r.x - mid)) * 0.5
			var y := (l.y + r.y) * 0.5
			from[b] = Vector3(mid + half, y, l.z)
			from["Right" + b.substr(4)] = Vector3(mid - half, y, r.z)
	var chest: Vector3 = (to["Spine2"] as Vector3) - (from["Spine2"] as Vector3)
	var most := chest.y + float(opt.get("shoulder_lift", 0.025))
	for b in ["LeftShoulder", "RightShoulder", "LeftArm", "RightArm"]:
		if from.has(b) and (to[b] as Vector3).y - (from[b] as Vector3).y > most:
			var t: Vector3 = to[b]
			t.y = (from[b] as Vector3).y + most
			to[b] = t
	# A foot keeps its own height off the floor: its sole is the lowest point that is mostly the foot's.
	var foot_of := PackedInt32Array()      ## per bind: 1 left foot's branch, 2 right foot's, 0 neither
	for i in names.size():
		var bi := skel.find_bone(names[i])
		var side := 0
		while bi >= 0:
			if skel.get_bone_name(bi) == "LeftFoot":
				side = 1
			elif skel.get_bone_name(bi) == "RightFoot":
				side = 2
			bi = skel.get_bone_parent(bi)
		foot_of.append(side)
	var sole := [INF, INF, INF]
	for i in v.size():
		for side in [1, 2]:
			var share := 0.0
			for k in per:
				if weights[i * per + k] > 0.0 and bones[i * per + k] < foot_of.size() and foot_of[bones[i * per + k]] == side:
					share += weights[i * per + k]
			if share > 0.5:
				sole[side] = minf(sole[side], v[i].y)
	for pair in [["LeftFoot", 1], ["RightFoot", 2]]:
		if from.has(pair[0]) and sole[pair[1]] < INF:
			var t: Vector3 = to[pair[0]]
			t.y = floor_y + ((from[pair[0]] as Vector3).y - float(sole[pair[1]]))
			to[pair[0]] = t
	var lin := {}
	for b in from:
		var c := str(RETARGET_NEXT.get(b, ""))
		lin[b] = Basis()
		if c != "" and from.has(c):
			var dj: Vector3 = (from[c] as Vector3) - (from[b] as Vector3)
			var db: Vector3 = (to[c] as Vector3) - (to[b] as Vector3)
			if dj.length() > 0.001 and db.length() > 0.001:
				var u := dj.normalized()
				var k := db.length() / dj.length() - 1.0
				var stretch := Basis(Vector3.RIGHT + u * (k * u.x), Vector3.UP + u * (k * u.y), Vector3.BACK + u * (k * u.z))
				var axis := u.cross(db.normalized())
				var turn := Basis(axis.normalized(), u.angle_to(db.normalized())) if axis.length() > 0.00001 else Basis()
				lin[b] = turn * stretch
	# Per bind of the outfit: [from, to, stretch], through the nearest bone above that has one.
	var moves: Array = []
	for i in names.size():
		var bi := skel.find_bone(names[i])
		var mv: Array = [Vector3.ZERO, chest, Basis()]
		while bi >= 0:
			var bn := skel.get_bone_name(bi)
			if bn == "Neck" or bn == "Head":
				break
			if from.has(bn):
				mv = [from[bn], to[bn], lin[bn]]
				break
			bi = skel.get_bone_parent(bi)
		moves.append(mv)
	for i in v.size():
		var p := Vector3.ZERO
		var q := Vector3.ZERO
		var sum := 0.0
		for k in per:
			var w := weights[i * per + k]
			if w <= 0.0:
				continue
			var mv: Array = moves[bones[i * per + k]]
			p += ((mv[1] as Vector3) + (mv[2] as Basis) * (v[i] - (mv[0] as Vector3))) * w
			q += ((mv[2] as Basis) * nr[i]) * w
			sum += w
		if sum > 0.0:
			v[i] = p / sum
			nr[i] = q.normalized()
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	var out := {"Neck": chest}
	for b in RETARGET_BONES:
		if not from.has(b):
			continue
		out[b] = (to[b] as Vector3) - (from[b] as Vector3)
		var c := str(RETARGET_NEXT.get(b, ""))
		var note := ""
		if c != "" and from.has(c):
			note = ", %.3f long to %.3f" % [((from[c] as Vector3) - (from[b] as Vector3)).length(), ((to[c] as Vector3) - (to[b] as Vector3)).length()]
		print("fit: retarget %-13s moved %s%s" % [b, (out[b] as Vector3).snapped(Vector3.ONE * 0.001), note])
	return out


## Only the sleeves follow the arms (dress "sleeves": true, or { r: [near, far] }).
## A rigged source's own weights hang whatever is beside an arm on that arm: a
## jacket's open front, the side of a top under the armpit, the hip beside the
## hand. Lift the arm and the jacket's whole front swings up with it. So a point
## keeps its arm weight only as far as it is the arm's own surface: near the
## arm's line (shoulder, elbow, wrist, fingertips; all of it within `near`
## metres, none past `far`) and facing away from that line, as a sleeve does (the
## ribs beside the arm face it). What it loses goes to its other bones, or, when
## it had no others, to the base body's weights there. Eased over neighbouring
## points so the armpit's crease does not tear.
static func _sleeves(arr: Array, copied: Array, skin: Skin, skel: Skeleton3D, per: int, opt: Dictionary) -> void:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var cb: PackedInt32Array = copied[0]
	var cw: PackedFloat32Array = copied[1]
	var reach: Array = opt.get("r", [0.09, 0.15])
	var names := _bind_names(skin, skel)
	var arm_of := PackedByteArray()        ## per bind: 1 the left arm's, 2 the right arm's, 0 neither
	var hand_of := PackedByteArray()       ## per bind: 1 = a hand or a finger
	for nm in names:
		var side := 0
		for k in 2:
			var pre: String = ["Left", "Right"][k]
			if nm.begins_with(pre + "Arm") or nm.begins_with(pre + "ForeArm") or nm.begins_with(pre + "Hand"):
				side = k + 1
		arm_of.append(side)
		hand_of.append(1 if nm.begins_with("LeftHand") or nm.begins_with("RightHand") else 0)
	var lines: Array = [[], []]            ## each arm's line: shoulder, elbow, wrist, fingertips
	for k in 2:
		var pre: String = ["Left", "Right"][k]
		for b in ["Arm", "ForeArm", "Hand"]:
			var bi := skel.find_bone(pre + b)
			if bi >= 0:
				(lines[k] as Array).append(skel.get_bone_global_rest(bi).origin)
		if (lines[k] as Array).size() == 3:
			(lines[k] as Array).append((lines[k][2] as Vector3) + ((lines[k][2] as Vector3) - (lines[k][1] as Vector3)).normalized() * 0.2)
	var keep := PackedFloat32Array()       ## per point: how much of its arm weight stays
	keep.resize(v.size())
	keep.fill(1.0)
	var has := PackedByteArray()
	has.resize(v.size())
	for i in v.size():
		var side := 0
		var arm_w := 0.0
		var hand_w := 0.0
		for k in per:
			if weights[i * per + k] > 0.0 and arm_of[bones[i * per + k]] > 0:
				side = arm_of[bones[i * per + k]]
				arm_w += weights[i * per + k]
				if hand_of[bones[i * per + k]] == 1:
					hand_w += weights[i * per + k]
		if side == 0 or (lines[side - 1] as Array).size() < 4:
			continue
		has[i] = side
		if hand_w > arm_w * 0.5:
			# A hand is not a sleeve round the arm's line: it keeps its weight wherever
			# it faces, and loses it only well away from the hand (the hip beside it).
			var w0: Vector3 = lines[side - 1][2]
			var w1: Vector3 = lines[side - 1][3]
			var th := clampf((v[i] - w0).dot(w1 - w0) / (w1 - w0).length_squared(), 0.0, 1.0)
			keep[i] = 1.0 - smoothstep(0.14, 0.22, (v[i] - (w0 + (w1 - w0) * th)).length())
			continue
		var best := INF
		var away := Vector3.ZERO
		var line: Array = lines[side - 1]
		for sgm in 3:
			var a: Vector3 = line[sgm]
			var b: Vector3 = line[sgm + 1]
			var t := clampf((v[i] - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
			var d := v[i] - (a + (b - a) * t)
			if d.length() < best:
				best = d.length()
				away = d.normalized()
		keep[i] = (1.0 - smoothstep(float(reach[0]), float(reach[1]), best)) * smoothstep(-0.5, 0.5, nr[i].dot(away))
	# ease over neighbours (points at one place are one point)
	var weld := PackedInt32Array()
	weld.resize(v.size())
	var seen := {}
	for i in v.size():
		var key := Vector3i((v[i] * 2000.0).round())
		if not seen.has(key):
			seen[key] = i
		weld[i] = seen[key]
	for pass_n in int(opt.get("ease", 12)):
		var sum := PackedFloat32Array()
		var cnt := PackedInt32Array()
		sum.resize(v.size())
		cnt.resize(v.size())
		for t in range(0, idx.size(), 3):
			for e in 3:
				var a := weld[idx[t + e]]
				var b := weld[idx[t + (e + 1) % 3]]
				if has[idx[t + e]] > 0 and has[idx[t + (e + 1) % 3]] > 0:
					sum[a] += keep[b]
					cnt[a] += 1
					sum[b] += keep[a]
					cnt[b] += 1
		for i in v.size():
			var w := weld[i]
			if w == i and cnt[i] > 0:
				keep[i] = (keep[i] + sum[i] / cnt[i]) * 0.5
		for i in v.size():
			keep[i] = keep[weld[i]] if has[weld[i]] > 0 else keep[i]
	var spine := names.find("Spine2")
	var changed := 0
	for i in v.size():
		if has[i] == 0 or keep[i] > 0.995:
			continue
		var mix := {}
		var lost := 0.0
		var rest := 0.0
		for k in per:
			var w := weights[i * per + k]
			if w <= 0.0:
				continue
			if arm_of[bones[i * per + k]] > 0:
				mix[bones[i * per + k]] = float(mix.get(bones[i * per + k], 0.0)) + w * keep[i]
				lost += w * (1.0 - keep[i])
			else:
				mix[bones[i * per + k]] = float(mix.get(bones[i * per + k], 0.0)) + w
				rest += w
		if rest > 0.02:
			for b in mix.keys():
				if arm_of[b] == 0:
					mix[b] = float(mix[b]) * (rest + lost) / rest
		else:
			var base_rest := 0.0
			for k in per:
				if cw[i * per + k] > 0.0 and arm_of[cb[i * per + k]] == 0:
					base_rest += cw[i * per + k]
			if base_rest > 0.02:
				for k in per:
					if cw[i * per + k] > 0.0 and arm_of[cb[i * per + k]] == 0:
						mix[cb[i * per + k]] = float(mix.get(cb[i * per + k], 0.0)) + cw[i * per + k] * lost / base_rest
			elif spine >= 0:
				mix[spine] = float(mix.get(spine, 0.0)) + lost
		var pairs: Array = []
		for b in mix:
			pairs.append([b, mix[b]])
		pairs.sort_custom(func(a, c): return a[1] > c[1])
		pairs = pairs.slice(0, per)
		var total := 0.0
		for q in pairs:
			total += q[1]
		for k in per:
			bones[i * per + k] = pairs[k][0] if k < pairs.size() else 0
			weights[i * per + k] = pairs[k][1] / total if k < pairs.size() and total > 0.0 else 0.0
		changed += 1
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	print("fit: sleeves only on the arms, %d points beside them given back to the body" % changed)


## A body's own head off at the socket (dress "neck"):
##   cut: the height of this body's collar top; it is drawn up or down to the
##     socket's top, so every body's ring is at one height;
##   r: how far from the axis the neck is cut through (default 1.45 x the socket:
##     a jacket collar standing further out is left whole);
##   collar: true when the ring is cloth (a high neck, a choker): it keeps its own
##     width where that is more than the socket's, so the neck comes up out of it.
## The cut is a level ring, not along triangle edges: the triangles through it are
## kept and their upper corners brought down onto the ring. What hangs together
## with the top of the head above the cut goes, and loose pieces wholly above it
## (goggles made as their own shell). Returns the triangles kept.
static func _cut_neck(arr: Array, idx: PackedInt32Array, sk: Dictionary, nk: Dictionary, copied: Array, per: int) -> PackedInt32Array:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var axis := Vector2(sk.axis[0], sk.axis[1])
	var reach := float(nk.get("r", maxf(float(sk.radius[0]), float(sk.radius[1])) * 1.45))
	# The collar's top (nk.cut, where it is on this body) is drawn up or down to the
	# socket's top, where every head's neck is its full width: the neck column goes
	# with it, easing out toward the shoulders and down to the base of the neck.
	var cut := float(sk.top)
	var lift := cut - float(nk.cut)
	for i in v.size():
		var d := Vector2(v[i].x, v[i].z) - axis
		# the collar itself (its top 3 cm) goes whole; the stretch is in the skin under it
		var w := (1.0 - smoothstep(reach, reach + 0.08, d.length())) * smoothstep(float(nk.cut) - 0.11, float(nk.cut) - 0.03, v[i].y)
		v[i].y += lift * w
	var proud := float(sk.get("proud", 0.001))
	var collar := bool(nk.get("collar", false))
	# Points at the same place are one point (the mesh is split along its UV seams).
	var weld := PackedInt32Array()
	weld.resize(v.size())
	var seen := {}
	for i in v.size():
		var key := Vector3i(roundi(v[i].x * 20000.0), roundi(v[i].y * 20000.0), roundi(v[i].z * 20000.0))
		if not seen.has(key):
			seen[key] = i
		weld[i] = seen[key]
	var parent := PackedInt32Array()
	parent.resize(v.size())
	for i in v.size():
		parent[i] = i
	var through := PackedByteArray()       ## per triangle: 1 = cut through by the ring
	through.resize(idx.size() / 3)
	for t in range(0, idx.size(), 3):
		var a := v[idx[t]]
		var b := v[idx[t + 1]]
		var c := v[idx[t + 2]]
		var above := int(a.y > cut) + int(b.y > cut) + int(c.y > cut)
		var mid := (a + b + c) / 3.0
		if above > 0 and above < 3 and (Vector2(mid.x, mid.z) - axis).length() < reach:
			through[t / 3] = 1
			continue
		var ra := _root(parent, weld[idx[t]])
		for k in [1, 2]:
			var rb := _root(parent, weld[idx[t + k]])
			if rb != ra:
				parent[rb] = ra
	var crown := 0
	for i in v.size():
		if v[i].y > v[crown].y:
			crown = i
	var head := _root(parent, weld[crown])
	var lowest := {}                       ## component -> its lowest point's height
	for i in v.size():
		var r := _root(parent, weld[i])
		lowest[r] = minf(float(lowest.get(r, INF)), v[i].y)
	var highest := {}                      ## component -> its highest point's height
	var size := {}                         ## component -> its triangles
	for t in range(0, idx.size(), 3):
		if through[t / 3] == 0:
			var r := _root(parent, weld[idx[t]])
			size[r] = int(size.get(r, 0)) + 1
			highest[r] = maxf(float(highest.get(r, -INF)), maxf(v[idx[t]].y, maxf(v[idx[t + 1]].y, v[idx[t + 2]].y)))
	var body := head
	for r in size:
		if r != head and (body == head or int(size[r]) > int(size[body])):
			body = r
	var kept := PackedInt32Array()
	var ring := {}                         ## points brought down onto the ring
	var gone := 0
	for t in range(0, idx.size(), 3):
		if through[t / 3] == 1:
			for k in 3:
				if v[idx[t + k]].y > cut:
					ring[idx[t + k]] = true
			kept.append_array([idx[t], idx[t + 1], idx[t + 2]])
			continue
		var r := _root(parent, weld[idx[t]])
		var mid := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
		# The head, and loose pieces of it: not the body, reaching above the cut near
		# the neck and not far under it (an ear ring, goggles made as their own shell).
		if r == head or (r != body and float(highest.get(r, -INF)) > cut and float(lowest[r]) > cut - 0.05 \
				and (Vector2(mid.x, mid.z) - axis).length() < 0.25):
			gone += 1
			continue
		kept.append_array([idx[t], idx[t + 1], idx[t + 2]])
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var cb: PackedInt32Array = copied[0]
	var cw: PackedFloat32Array = copied[1]
	var bottom := float(sk.bottom)
	var blend := float(nk.get("blend", 0.03))
	for i in v.size():
		var p := v[i]
		var d := Vector2(p.x, p.z) - axis
		if d.length() > reach or p.y < bottom - 0.06 or (p.y > cut and not ring.has(i)):
			continue
		var dir := d.normalized() if d.length() > 0.0001 else Vector2.RIGHT
		var want := _socket_r(sk, d.angle()) + proud
		var r := d.length()
		var on := 1.0 if ring.has(i) else smoothstep(cut - blend, cut, p.y)   # 1 = at the ring
		if ring.has(i):
			r = want                    # the rim closes onto the neck
		elif collar:
			r = maxf(r, want + 0.0015)  # cloth keeps its own width: the neck comes up out of it
		elif p.y >= bottom - 0.01:
			r = lerpf(maxf(r, want), want, on)
		if ring.has(i):
			p.y = cut
		p.x = axis.x + dir.x * r
		p.z = axis.y + dir.y * r
		v[i] = p
		if not collar:
			var out := Vector3(dir.x / float(sk.radius[0]), 0.0, dir.y / float(sk.radius[1])).normalized()
			nr[i] = nr[i].lerp(out, on).normalized()
		# Beside the joint the body follows the base body's weights, as the head does.
		var follow := smoothstep(cut - 0.07, cut - 0.03, p.y)
		if follow > 0.0:
			var mix := {}
			for k in per:
				if weights[i * per + k] > 0.0:
					mix[bones[i * per + k]] = float(mix.get(bones[i * per + k], 0.0)) + weights[i * per + k] * (1.0 - follow)
				if cw[i * per + k] > 0.0:
					mix[cb[i * per + k]] = float(mix.get(cb[i * per + k], 0.0)) + cw[i * per + k] * follow
			var pairs: Array = []
			for b in mix:
				pairs.append([b, mix[b]])
			pairs.sort_custom(func(a, c): return a[1] > c[1])
			pairs = pairs.slice(0, per)
			var sum := 0.0
			for q in pairs:
				sum += q[1]
			for k in per:
				bones[i * per + k] = pairs[k][0] if k < pairs.size() else 0
				weights[i * per + k] = pairs[k][1] / sum if k < pairs.size() and sum > 0.0 else 0.0
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	for r in size:
		if r != head and r != body and float(highest[r]) > cut - 0.08 and int(size[r]) > 3:
			print("fit: a loose piece near the neck: %d triangles, %.3f to %.3f" % [size[r], lowest[r], highest[r]])
	print("fit: neck cut at %.3f, %d triangles of its own head gone, %d points on the ring" % [cut, gone, ring.size()])
	return kept


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


## Smooths a part of a piece's surface (part "smooth": [{ ellipsoid [[centre],
## [radii]], passes or reach }]): each pass moves every point inside toward the middle of
## its neighbours, less toward the zone's edge, so lips and nostrils melt into a
## blank mask and the shape round them stays. Normals are smoothed the same way.
static func _smooth_zone(arr: Array, z: Dictionary) -> void:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var c := Vector3(z.ellipsoid[0][0], z.ellipsoid[0][1], z.ellipsoid[0][2])
	var r := Vector3(z.ellipsoid[1][0], z.ellipsoid[1][1], z.ellipsoid[1][2])
	var weld := PackedInt32Array()
	weld.resize(v.size())
	var seen := {}
	var pull := PackedFloat32Array()       ## per point: how much it is smoothed (0 outside)
	pull.resize(v.size())
	for i in v.size():
		var key := Vector3i((v[i] * 10000.0).round())
		if not seen.has(key):
			seen[key] = i
		weld[i] = seen[key]
		pull[i] = 1.0 - smoothstep(0.65, 1.0, ((v[i] - c) / r).length())
	var nbr := {}
	for t in range(0, idx.size(), 3):
		for e in 3:
			var a := weld[idx[t + e]]
			var b := weld[idx[t + (e + 1) % 3]]
			if pull[a] <= 0.0 and pull[b] <= 0.0:
				continue
			if not nbr.has(a):
				nbr[a] = {}
			if not nbr.has(b):
				nbr[b] = {}
			nbr[a][b] = true
			nbr[b][a] = true
	# `reach` (metres) asks for the same smoothing whatever the mesh: a finer mesh
	# needs more passes to melt a feature of the same size.
	var passes := int(z.get("passes", 10))
	if z.has("reach"):
		var total := 0.0
		var count := 0
		for a in nbr:
			for b in nbr[a]:
				total += v[a].distance_to(v[b])
				count += 1
		var edge := total / maxf(count, 1)
		passes = clampi(roundi(4.0 * pow(float(z.reach) / maxf(edge, 0.0005), 2.0)), 2, 600)
		print("fit: smoothing %d passes (edges %.4f m, reach %.3f m)" % [passes, edge, float(z.reach)])
	for pass_n in passes:
		var np := {}
		var nn := {}
		for a in nbr:
			if pull[a] <= 0.0:
				continue
			var mid := Vector3.ZERO
			var mn := Vector3.ZERO
			for b in nbr[a]:
				mid += v[b]
				mn += nr[b]
			mid /= (nbr[a] as Dictionary).size()
			np[a] = v[a].lerp(mid, 0.5 * pull[a])
			nn[a] = nr[a].lerp(mn.normalized(), 0.5 * pull[a]).normalized()
		for a in np:
			v[a] = np[a]
			nr[a] = nn[a]
	var moved := 0
	for i in v.size():
		if pull[weld[i]] > 0.0:
			v[i] = v[weld[i]]
			nr[i] = nr[weld[i]]
			moved += 1
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	print("fit: smoothed %d points" % moved)


## Tones a piece's texture inside `zones` (tools/look/recolor_fitted.gd paint
## zones: placed on the mesh, colour, feather, detail, min_s / max_s / min_l /
## max_l), in the fit, so the piece's own texture carries it: the skin either side
## of the neck joint, a head's goggles.
static func _paint_piece(scene: Node, mesh_name: String, zones: Array) -> void:
	var mi := scene.find_child(mesh_name, true, false) as MeshInstance3D
	if mi == null or zones.is_empty():
		return
	var mat := (mi.mesh.surface_get_material(0) as BaseMaterial3D).duplicate() as BaseMaterial3D
	var img := mat.albedo_texture.get_image()
	img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var painter: Dictionary = Recolor._paint_prep(scene, {"mesh": mesh_name, "zones": zones}, img)
	if painter.is_empty():
		return
	var tex := ImageTexture.create_from_image(Recolor._paint(img, img, painter, ""))
	tex.resource_name = mat.albedo_texture.resource_name
	mat.albedo_texture = tex
	# A zone with "flat_normal" also irons the normal map flat there (lips and
	# nostrils are drawn in it as much as they are modelled).
	if mat.normal_texture != null:
		var nimg := mat.normal_texture.get_image()
		nimg.decompress()
		nimg.convert(Image.FORMAT_RGBA8)
		var any := false
		for zone: Dictionary in painter.zones:
			if not bool((zone.cfg as Dictionary).get("flat_normal", false)) or nimg.get_size() != img.get_size():
				continue
			any = true
			var zi: PackedInt32Array = zone.idx
			var zw: PackedFloat32Array = zone.w
			for k in zi.size():
				var x := zi[k] % img.get_width()
				var y := zi[k] / img.get_width()
				nimg.set_pixel(x, y, nimg.get_pixel(x, y).lerp(Color(0.5, 0.5, 1.0, 1.0), zw[k]))
		if any:
			var ntex := ImageTexture.create_from_image(nimg)
			ntex.resource_name = mat.normal_texture.resource_name
			mat.normal_texture = ntex
	mi.mesh.surface_set_material(0, mat)


## Turns the arrays about the vertical axis (a piece the generator stood at an angle).
static func _turn(arr: Array, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in v.size():
		v[i] = b * v[i]
	for i in n.size():
		n[i] = b * n[i]
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	if arr[Mesh.ARRAY_TANGENT] != null:
		var tg: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
		for i in range(0, tg.size(), 4):
			var d := b * Vector3(tg[i], tg[i + 1], tg[i + 2])
			tg[i] = d.x
			tg[i + 1] = d.y
			tg[i + 2] = d.z
		arr[Mesh.ARRAY_TANGENT] = tg


## Stands a legs piece made mid-stride up straight on the reference's legs: below
## the crotch (the top `share` of the height is the hips), each leg (split left and
## right of the middle) is slid front to back, height band by height band, so its
## middle sits where the reference's leg is at that height. The slide eases in over
## the first third below the crotch, so the hips keep their shape.
static func _straighten(arr: Array, share: float, ref: PackedVector3Array) -> void:
	const BAND := 0.03
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var lo := INF
	var hi := -INF
	var mid := 0.0
	for p in v:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
		mid += p.x
	mid /= v.size()
	var crotch := hi - (hi - lo) * share
	var ease := (crotch - lo) / 3.0
	var ref_mid := 0.0
	for p in ref:
		ref_mid += p.x
	ref_mid /= ref.size()
	for side in [-1.0, 1.0]:
		var want := _band_z(ref, ref_mid, side, lo, BAND)
		var have := _band_z(v, mid, side, lo, BAND)
		var most := 0.0
		for i in v.size():
			if v[i].y >= crotch or signf(v[i].x - mid) != side:
				continue
			var k := int(floor((v[i].y - lo) / BAND))
			if not want.has(k):
				continue
			var shift: float = (want[k] - have[k]) * clampf((crotch - v[i].y) / ease, 0.0, 1.0)
			v[i].z += shift
			most = maxf(most, absf(shift))
		print("fit: straightened the %s leg, up to %.3f m" % ["right" if side < 0.0 else "left", most])
	arr[Mesh.ARRAY_VERTEX] = v


## band -> middle z of one leg's points (x on `side` of `mid`) in bands of `band` up from `lo`.
static func _band_z(v: PackedVector3Array, mid: float, side: float, lo: float, band: float) -> Dictionary:
	var sums := {}
	for p in v:
		if signf(p.x - mid) == side:
			var k := int(floor((p.y - lo) / band))
			var e: Array = sums.get(k, [INF, -INF])
			sums[k] = [minf(e[0], p.z), maxf(e[1], p.z)]
	var out := {}
	for k in sums:
		out[k] = (sums[k][0] + sums[k][1]) * 0.5
	return out


## Slides the piece across the ground so the middle of its top `share` (a waistband)
## sits on the middle of the reference's: the bounding box is thrown off by whatever
## sticks out lower down (boot toes), which left a legs piece behind the hips.
static func _align_top(arr: Array, ref: PackedVector3Array, share: float) -> void:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var shift := _top_middle(ref, share) - _top_middle(v, share)
	shift.y = 0.0
	for i in v.size():
		v[i] += shift
	arr[Mesh.ARRAY_VERTEX] = v
	print("fit: aligned by the top, moved %s" % shift)


## The middle (bounds centre) of the points in the top `share` of the height.
static func _top_middle(v: PackedVector3Array, share: float) -> Vector3:
	var hi := -INF
	var lo := INF
	for p in v:
		hi = maxf(hi, p.y)
		lo = minf(lo, p.y)
	var cut := hi - (hi - lo) * share
	var box := AABB()
	var first := true
	for p in v:
		if p.y < cut:
			continue
		if first:
			box = AABB(p, Vector3.ZERO)
			first = false
		else:
			box = box.expand(p)
	return box.get_center()


## The arrays without the triangles that reach into the top `share` of the height
## (bare skin the generator left above a waistband).
static func _trim_top(arr: Array, share: float) -> Array:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var lo := INF
	var hi := -INF
	for p in v:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var cut := hi - (hi - lo) * share
	var kept := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if maxf(v[idx[t]].y, maxf(v[idx[t + 1]].y, v[idx[t + 2]].y)) <= cut:
			kept.append_array([idx[t], idx[t + 1], idx[t + 2]])
	return _subset(arr, kept)


## Fits a whole dressed character onto all the reference parts and cuts it where they
## are cut: a new skinned mesh <outfit>_<part> beside each reference part.
func _dress(outfit: String, pc: Dictionary, bases: Array, refs: Dictionary) -> void:
	var base_skel := (bases[0] as MeshInstance3D).get_node((bases[0] as MeshInstance3D).skeleton) as Skeleton3D
	var src := _source(pc, base_skel if pc.get("rigged", false) else null)
	if src.is_empty():
		return
	if pc.has("texture_size"):
		src[1] = _shrunk(src[1], int(pc.texture_size))
	if pc.has("recolor"):
		src[1] = _recolored(src[1], pc.recolor)
	var arr: Array = src[0]
	var ref_arr: Array = []                ## all reference parts as one vertex list
	var label := PackedInt32Array()        ## which part each reference vertex is in
	var to := AABB()
	for i in bases.size():
		var a: Array = (refs[String(bases[i].name)] as Mesh).surface_get_arrays(0)
		if i == 0:
			to = AABB((a[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0], Vector3.ZERO)
		for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
			to = to.expand(p)
		if ref_arr.is_empty():
			ref_arr = [PackedVector3Array(), PackedInt32Array(), PackedFloat32Array()]
		ref_arr[0].append_array(a[Mesh.ARRAY_VERTEX])
		ref_arr[1].append_array(a[Mesh.ARRAY_BONES])
		ref_arr[2].append_array(a[Mesh.ARRAY_WEIGHTS])
		var n := label.size()
		label.resize(n + (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		for j in range(n, label.size()):
			label[j] = i
	var whole := []
	whole.resize(Mesh.ARRAY_MAX)
	whole[Mesh.ARRAY_VERTEX] = ref_arr[0]
	whole[Mesh.ARRAY_BONES] = ref_arr[1]
	whole[Mesh.ARRAY_WEIGHTS] = ref_arr[2]
	var per := (ref_arr[1] as PackedInt32Array).size() / (ref_arr[0] as PackedVector3Array).size()
	var v0: Vector3 = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0]
	var k := _place(arr, to, pc)
	var v1: Vector3 = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0]
	var own_b = arr[Mesh.ARRAY_BONES]
	var own_w = arr[Mesh.ARRAY_WEIGHTS]
	var retarget = pc.get("retarget", false)
	if retarget and own_b != null:
		var placed := {}                    ## the outfit's own joints, where the place put them
		for b in src[3]:
			placed[b] = v1 + ((src[3][b] as Vector3) - v0) * k
		_retarget(arr, src[2], placed, base_skel, to.position.y, retarget if retarget is Dictionary else {})
	var near := _skin_from(arr, whole, per)
	var copied := [arr[Mesh.ARRAY_BONES], arr[Mesh.ARRAY_WEIGHTS]]   ## the base body's, kept for the legs
	if pc.get("own_weights", false) and own_b != null:
		_own_weights(arr, own_b, own_w, src[2], (bases[0] as MeshInstance3D).skin, base_skel, per)
	if pc.get("sleeves", false):
		var so = pc.sleeves
		_sleeves(arr, copied, (bases[0] as MeshInstance3D).skin, base_skel, per, so if so is Dictionary else {})
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var zones: Array = (pc.get("paint", []) as Array).duplicate()
	if pc.has("neck"):
		var sk: Dictionary = _sockets.neck
		idx = _cut_neck(arr, idx, sk, pc.neck, copied, per)
		# the body's skin beside the ring, toned like the head's neck (a collar is not
		# skin-coloured and is left alone)
		var c := float(sk.top)
		var reach := float(pc.neck.get("r", maxf(float(sk.radius[0]), float(sk.radius[1])) * 1.45))
		zones.push_front({"box": [[float(sk.axis[0]) - reach, c - 0.05, float(sk.axis[1]) - reach], [float(sk.axis[0]) + reach, c + 0.01, float(sk.axis[1]) + reach]],
			"color": str(sk.skin), "feather": 0.02, "detail": float(sk.get("detail", 0.4)), "min_s": 0.2, "max_s": 0.5, "min_l": 0.4})
	var lab := PackedInt32Array()
	lab.resize(near.size())
	for i in near.size():
		lab[i] = label[maxi(near[i], 0)]
	lab = _smooth_labels(arr, lab, bases.size(), int(pc.get("smooth", 8)))
	var tris: Array = []
	for i in bases.size():
		tris.append(PackedInt32Array())
	for t in range(0, idx.size(), 3):
		var a := lab[idx[t]]
		var b := lab[idx[t + 1]]
		var c := lab[idx[t + 2]]
		tris[b if b == c else a].append_array([idx[t], idx[t + 1], idx[t + 2]])
	for mv: Dictionary in pc.get("move", []):
		_move_by_colour(arr, src[1], tris, bases, mv)
	var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var whole_tris := PackedInt32Array()     ## "whole": the pieces kept, as one mesh
	for i in bases.size():
		var ref: MeshInstance3D = bases[i]
		if (pc.get("skip", []) as Array).has(String(ref.name)):
			continue
		var trim := float((pc.get("trim_top", {}) as Dictionary).get(String(ref.name), 0.0))
		if trim > 0.0 and tris[i].size() > 0:
			var lo := INF
			var hi := -INF
			for j in tris[i]:
				lo = minf(lo, vv[j].y)
				hi = maxf(hi, vv[j].y)
			var cut := hi - (hi - lo) * trim
			var kept := PackedInt32Array()
			for t in range(0, tris[i].size(), 3):
				if maxf(vv[tris[i][t]].y, maxf(vv[tris[i][t + 1]].y, vv[tris[i][t + 2]].y)) <= cut:
					kept.append_array([tris[i][t], tris[i][t + 1], tris[i][t + 2]])
			tris[i] = kept
		if (pc.get("trim_below", {}) as Dictionary).has(String(ref.name)):
			var tb: Array = pc.trim_below[String(ref.name)]
			tris[i] = _trim_below(arr, tris[i], float(tb[0]), float(tb[1]))
		var part_arr := arr
		if String(ref.name) == "legs" and not retarget:
			part_arr = _off_the_arms(arr, copied, tris[i], ref.skin, base_skel, per, outfit)
		if pc.get("whole", false):
			if String(ref.name) == "legs":
				arr = part_arr        ## the legs' weights, kept off the arms, go in the one mesh
			whole_tris.append_array(tris[i])
			continue
		_add_piece(ref, "%s_%s" % [outfit, ref.name], _subset(part_arr, tris[i]), src[1], per)
		print("fit: %s_%s  %d triangles, scale %s" % [outfit, ref.name, tris[i].size() / 3, k])
	if pc.get("whole", false):
		_add_piece(bases[0], "%s_body" % outfit, _subset(arr, whole_tris), src[1], per)
		_paint_piece(bases[0].owner, "%s_body" % outfit, zones)
		print("fit: %s_body  %d triangles, scale %s" % [outfit, whole_tris.size() / 3, k])


## A new mesh beside `ref`, on its skin and skeleton.
static func _add_piece(ref: MeshInstance3D, name: String, arr: Array, mat: Material, per: int) -> void:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.skin = ref.skin
	mi.transform = ref.transform
	ref.get_parent().add_child(mi)
	mi.owner = ref.owner
	mi.skeleton = mi.get_path_to(ref.get_node(ref.skeleton))
	mi.mesh = _mesh(arr, mat, per)


## The legs piece never follows the arms. A rigged source's own weights tie loose
## trouser cloth beside the hanging hands (the A-pose) to the hand and forearm, so
## the thigh grew a fin of cloth that swung with the arm. Each legs vertex drops its
## arm-chain weight and makes it up from the base body's copied weights (the nearest
## base leg vertex), as much as it lost, so the cloth eases from one to the other.
## Returns a copy of `arr` with new bones and weights; the other pieces keep theirs.
static func _off_the_arms(arr: Array, copied: Array, tris: PackedInt32Array, skin: Skin, skel: Skeleton3D, per: int, outfit: String) -> Array:
	var names := _bind_names(skin, skel)
	var arm := {}
	for b in names.size():
		var nm := names[b]
		for side in ["Left", "Right"]:
			if nm.begins_with(side + "Shoulder") or nm.begins_with(side + "Arm") \
					or nm.begins_with(side + "ForeArm") or nm.begins_with(side + "Hand"):
				arm[b] = true
	var bones: PackedInt32Array = (arr[Mesh.ARRAY_BONES] as PackedInt32Array).duplicate()
	var weights: PackedFloat32Array = (arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).duplicate()
	var cb: PackedInt32Array = copied[0]
	var cw: PackedFloat32Array = copied[1]
	var seen := {}
	var moved := 0
	for t in tris:
		if seen.has(t):
			continue
		seen[t] = true
		var lost := 0.0
		for k in per:
			if weights[t * per + k] > 0.0 and arm.has(bones[t * per + k]):
				lost += weights[t * per + k]
		if lost <= 0.0:
			continue
		moved += 1
		var mix := {}
		for k in per:
			var b := bones[t * per + k]
			if weights[t * per + k] > 0.0 and not arm.has(b):
				mix[b] = float(mix.get(b, 0.0)) + weights[t * per + k]
		for k in per:
			var b := cb[t * per + k]
			if cw[t * per + k] > 0.0 and not arm.has(b):
				mix[b] = float(mix.get(b, 0.0)) + cw[t * per + k] * lost
		var pairs: Array = []
		for b in mix:
			pairs.append([b, mix[b]])
		if pairs.is_empty():
			pairs.append([names.find("Hips"), 1.0])
		pairs.sort_custom(func(a, c): return a[1] > c[1])
		pairs = pairs.slice(0, per)
		var sum := 0.0
		for p in pairs:
			sum += p[1]
		for k in per:
			bones[t * per + k] = pairs[k][0] if k < pairs.size() else 0
			weights[t * per + k] = pairs[k][1] / sum if k < pairs.size() else 0.0
	var out := arr.duplicate()
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights
	print("fit: %s_legs  %d vertices taken off the arms" % [outfit, moved])
	return out


## A copy of the material with its albedo recoloured (recolor_fitted.gd's swap):
## rc = { swaps: { "#from": "#to" }, tol, min_l, metallic }. Bakes a new base colour
## into the outfit (the guard's white armour made gunmetal grey); metallic replaces
## the metallic map with one flat value (brass recoloured to bone should not shine).
## Swaps all read the original texture and a texel takes its nearest `from`, so one
## swap's result is never caught by the next (a grey hood made sand, then an olive
## mask made bone).
static func _recolored(mat: Material, rc: Dictionary) -> Material:
	var m := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
	var img := m.albedo_texture.get_image()
	img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var tol := float(rc.get("tol", 0.35))
	var min_l := float(rc.get("min_l", 0.02))
	var swaps: Array = []
	for from in rc.swaps:
		var fc := Color(str(from))
		swaps.append([Recolor._chroma(fc), maxf(fc.get_luminance(), 0.001), Color(str(rc.swaps[from]))])
	var wd := img.get_width()
	var mask := PackedFloat32Array()       ## how much each texel was swapped
	mask.resize(wd * img.get_height())
	var which := PackedByteArray()         ## and by which swap
	which.resize(mask.size())
	for y in img.get_height():
		for x in wd:
			var c := img.get_pixel(x, y)
			if c.get_luminance() < min_l:
				continue
			var ch := Recolor._chroma(c)
			var best := 0
			for i in swaps.size():
				if ch.distance_to(swaps[i][0]) < ch.distance_to(swaps[best][0]):
					best = i
			mask[y * wd + x] = 1.0 - smoothstep(tol * 0.6, tol, ch.distance_to(swaps[best][0]))
			which[y * wd + x] = best
	if rc.get("level", false):
		# The swapped colour's middle brightness becomes the new colour's own: two
		# pieces levelled to one skin colour are as light as each other.
		for i in swaps.size():
			var ls: Array = []
			for t in range(0, mask.size(), 3):
				if which[t] == i and mask[t] > 0.5:
					ls.append(img.get_pixel(t % wd, t / wd).get_luminance())
			if ls.size() > 10:
				ls.sort()
				swaps[i][1] = maxf(float(ls[ls.size() / 2]), 0.001)
				print("fit: levelled, middle brightness %.3f" % swaps[i][1])
	var contrast := float(rc.get("contrast", 1.0))    ## how much of its own light and shade stays
	for y in img.get_height():
		for x in wd:
			var w := mask[y * wd + x]
			if w <= 0.0:
				continue
			var c := img.get_pixel(x, y)
			var sw: Array = swaps[which[y * wd + x]]
			var to: Color = sw[2]
			var k := lerpf(1.0, c.get_luminance() / float(sw[1]), contrast)
			img.set_pixel(x, y, c.lerp(Color(to.r * k, to.g * k, to.b * k, c.a).clamp(), w))
	# Left unnamed, as it always was: the file numbers its recoloured textures
	# apart from the rest (model_albedoN), and the data names some of the rest.
	m.albedo_texture = ImageTexture.create_from_image(img)
	if rc.has("rough") and m.roughness_texture != null:
		# One finish for what was swapped (skin as matte on one piece as the next).
		var same_metal := m.metallic_texture == m.roughness_texture
		var same_ao := m.ao_texture == m.roughness_texture
		var orm := m.roughness_texture.get_image()
		orm.decompress()
		orm.convert(Image.FORMAT_RGBA8)
		var rough := float(rc.rough)
		var ow := orm.get_width()
		var oh := orm.get_height()
		for y in oh:
			for x in ow:
				var w := mask[(y * img.get_height() / oh) * wd + x * wd / ow]
				if w <= 0.0:
					continue
				var c := orm.get_pixel(x, y)
				c.g = lerpf(c.g, rough, w)
				c.b = lerpf(c.b, 0.0, w)
				orm.set_pixel(x, y, c)
		var oname := m.roughness_texture.resource_name
		var otex := ImageTexture.create_from_image(orm)
		otex.resource_name = oname
		m.roughness_texture = otex
		if same_metal:
			m.metallic_texture = otex
		if same_ao:
			m.ao_texture = otex
	if rc.has("metallic"):
		m.metallic = float(rc.metallic)
		m.metallic_texture = null
	return m


## A copy of the material with every texture at most `size` pixels on a side. A
## texture used twice (the metallic-roughness map) stays one texture.
static func _shrunk(mat: Material, size: int) -> Material:
	var m := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
	var done := {}
	for prop in ["albedo_texture", "normal_texture", "metallic_texture", "roughness_texture", "ao_texture", "emission_texture"]:
		var tex := m.get(prop) as Texture2D
		if tex == null:
			continue
		if not done.has(tex):
			var img := tex.get_image()
			img.decompress()
			var k := float(size) / maxf(img.get_width(), img.get_height())
			if k < 1.0:
				img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
			done[tex] = ImageTexture.create_from_image(img)
			## keeps its name, so the exported image keeps its number in the file
			(done[tex] as Texture2D).resource_name = tex.resource_name
		m.set(prop, done[tex])
	return m


## Moves triangles of one colour from one piece to another: the texture under each
## triangle's centre is sampled, and a triangle whose hue is within mv.hue (degrees,
## [low, high]; any hue when left out), whose saturation and value reach mv.min_sv and
## stay under mv.max_sv (grey hoses beside a yellow hood), with its centre above
## mv.above (so the boots, further down, stay) and under mv.below (a stand-up collar
## the cut gave the head) and inside mv.box ({ min, max }, the triangle's centre), goes from mv.from to
## mv.to (a tunic hem that hangs past the waist stays with the tunic), pushed out along
## its normals by mv.push (so a separately made legs piece stays under it). With
## mv.drop_back, the matching triangles behind the body (z < 0) are dropped instead,
## so a tunic hem hangs only in front, like an apron. With mv.copy the triangles stay
## in mv.from as well (a collar both the head and the jacket should have); no push.
static func _move_by_colour(arr: Array, mat: Material, tris: Array, bases: Array, mv: Dictionary) -> void:
	var from := -1
	var to := -1
	for i in bases.size():
		if String(bases[i].name) == str(mv.from):
			from = i
		if String(bases[i].name) == str(mv.to):
			to = i
	if from < 0 or to < 0 or not (mat is BaseMaterial3D) or (mat as BaseMaterial3D).albedo_texture == null:
		push_error("fit: cannot move '%s' to '%s'" % [mv.from, mv.to])
		return
	var img := (mat as BaseMaterial3D).albedo_texture.get_image()
	img.decompress()
	var w := img.get_width()
	var h := img.get_height()
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var hue: Array = mv.get("hue", [0.0, 360.0])
	var lo := float(hue[0]) / 360.0
	var hi := float(hue[1]) / 360.0
	var sv: Array = mv.get("min_sv", [0.4, 0.3] if mv.has("hue") else [0.0, 0.0])
	var sv_max: Array = mv.get("max_sv", [1.0, 1.0])
	var above := float(mv.get("above", -INF))
	var below := float(mv.get("below", INF))
	var drop_back := bool(mv.get("drop_back", false))
	var copy := bool(mv.get("copy", false))
	var box := AABB(-Vector3.INF, Vector3.INF)
	if mv.has("box"):
		var b_lo := Vector3(mv.box.min[0], mv.box.min[1], mv.box.min[2])
		box = AABB(b_lo, Vector3(mv.box.max[0], mv.box.max[1], mv.box.max[2]) - b_lo)
	var kept := PackedInt32Array()
	var moved := 0
	var t_from: PackedInt32Array = tris[from]
	for t in range(0, t_from.size(), 3):
		var c := (uv[t_from[t]] + uv[t_from[t + 1]] + uv[t_from[t + 2]]) / 3.0
		var px := img.get_pixel(clampi(int(fposmod(c.x, 1.0) * w), 0, w - 1), clampi(int(fposmod(c.y, 1.0) * h), 0, h - 1))
		var cc := (vv[t_from[t]] + vv[t_from[t + 1]] + vv[t_from[t + 2]]) / 3.0
		var cy := cc.y
		if cy >= above and cy < below and (not mv.has("box") or box.has_point(cc)) and px.h >= lo and px.h <= hi and px.s >= float(sv[0]) and px.v >= float(sv[1]) \
				and px.s <= float(sv_max[0]) and px.v <= float(sv_max[1]):
			if drop_back and (vv[t_from[t]].z + vv[t_from[t + 1]].z + vv[t_from[t + 2]].z) / 3.0 < 0.0:
				continue
			tris[to].append_array([t_from[t], t_from[t + 1], t_from[t + 2]])
			moved += 1
			if copy:
				kept.append_array([t_from[t], t_from[t + 1], t_from[t + 2]])
		else:
			kept.append_array([t_from[t], t_from[t + 1], t_from[t + 2]])
	tris[from] = kept
	var push := float(mv.get("push", 0.0))
	if push != 0.0 and moved > 0 and not copy:
		var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var done := {}
		var t_to: PackedInt32Array = tris[to]
		for i in range(t_to.size() - moved * 3, t_to.size()):
			if not done.has(t_to[i]):
				done[t_to[i]] = true
				vv[t_to[i]] += nn[t_to[i]] * push
		arr[Mesh.ARRAY_VERTEX] = vv
	print("fit: %s %d triangles %s -> %s" % ["copied" if copy else "moved", moved, mv.from, mv.to])


## The triangles that stay when those whose centre is under `y` and within `radius`
## of the vertical axis are dropped.
static func _trim_below(arr: Array, tri: PackedInt32Array, y: float, radius: float) -> PackedInt32Array:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var kept := PackedInt32Array()
	for t in range(0, tri.size(), 3):
		var c := (v[tri[t]] + v[tri[t + 1]] + v[tri[t + 2]]) / 3.0
		if c.y >= y or Vector2(c.x, c.z).length() >= radius:
			kept.append_array([tri[t], tri[t + 1], tri[t + 2]])
	return kept


## Evens out per-vertex part labels: each pass gives every vertex the most common
## label among itself and its edge neighbours (vertices at one position count as one),
## so loose clothing far from the body (a hat brim over the shoulder, a coat hem)
## follows the piece it is attached to and the cut runs clean.
static func _smooth_labels(arr: Array, lab: PackedInt32Array, count: int, passes: int) -> PackedInt32Array:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var weld := PackedInt32Array()          ## vertex -> first vertex at its position
	weld.resize(v.size())
	var seen := {}
	for i in v.size():
		var key := Vector3i((v[i] * 2000.0).round())
		if not seen.has(key):
			seen[key] = i
		weld[i] = seen[key]
	var nbr := {}                           ## welded vertex -> PackedInt32Array
	for t in range(0, idx.size(), 3):
		for e in 3:
			var a := weld[idx[t + e]]
			var b := weld[idx[t + (e + 1) % 3]]
			if not nbr.has(a):
				nbr[a] = PackedInt32Array()
			if not nbr.has(b):
				nbr[b] = PackedInt32Array()
			nbr[a].append(b)
			nbr[b].append(a)
	var cur := PackedInt32Array()
	cur.resize(v.size())
	for i in v.size():
		cur[i] = lab[i]
	var votes := PackedInt32Array()
	votes.resize(count)
	for p in passes:
		var nxt := cur.duplicate()
		for w in nbr:
			votes.fill(0)
			votes[cur[w]] += 1
			for o in nbr[w]:
				votes[cur[o]] += 1
			var best := cur[w]
			for c in count:
				if votes[c] > votes[best]:
					best = c
			nxt[w] = best
		cur = nxt
	var out := PackedInt32Array()
	out.resize(v.size())
	for i in v.size():
		out[i] = cur[weld[i]]
	return out


## The source's first surface (decimated when asked), its material and (when posed)
## its bind bone names, or [] when it cannot be read. With `pose_to`, the source is
## skinned and is baked in the pose that matches pose_to's rest (_repose); its own
## bones and weights stay in the arrays.
static func _source(pc: Dictionary, pose_to: Skeleton3D = null) -> Array:
	var raw := _load(str(pc.source))
	if raw == null:
		return []
	var smi := raw.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var src := smi.mesh
	var arr := src.surface_get_arrays(0)
	var mat := src.surface_get_material(0)
	var names := PackedStringArray()     ## the source's bone per bind, for own_weights
	var joints := {}                     ## the source's own joints, reposed (bone name -> point)
	if pose_to != null:
		joints = _repose(arr, smi, raw, pose_to)
		names = _bind_names(smi.skin, smi.get_node(smi.skeleton) as Skeleton3D)
	raw.free()
	if pc.has("decimate"):
		arr = Prep._decimate(arr, int(pc.decimate))
	return [arr, mat, names, joints]


## The bone name behind each of a skin's binds.
static func _bind_names(skin: Skin, skel: Skeleton3D) -> PackedStringArray:
	var out := PackedStringArray()
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		out.append(String(skin.get_bind_name(i)) if bone < 0 else skel.get_bone_name(bone))
	return out


## Limb bones turned to the reference rest direction: bone -> the child it points at.
const LIMB_AIM := {
	"LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand",
	"RightArm": "RightForeArm", "RightForeArm": "RightHand",
	"LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot",
	"RightUpLeg": "RightLeg", "RightLeg": "RightFoot",
}


## Bakes a skinned mesh into the pose where each LIMB_AIM bone points the way the
## same bone points in `to` at rest; other bones keep their rest. Vertices end in the
## source scene's space, without bones (the fit copies new weights). Returns where
## the source's own joints end up (bone name -> point, the same space).
static func _repose(arr: Array, mi: MeshInstance3D, scene: Node, to: Skeleton3D) -> Dictionary:
	var skel := mi.get_node(mi.skeleton) as Skeleton3D
	var skin := mi.skin
	var n := skel.get_bone_count()
	var pose: Array = []               ## bone -> posed global transform (skeleton space)
	pose.resize(n)
	var order: Array = range(n)
	order.sort_custom(func(a, b): return _depth(skel, a) < _depth(skel, b))
	for b in order:
		var parent := skel.get_bone_parent(b)
		var g: Transform3D = (pose[parent] if parent >= 0 else Transform3D()) * skel.get_bone_rest(b)
		var nm := skel.get_bone_name(b)
		var tb := to.find_bone(nm)
		var kid := skel.find_bone(str(LIMB_AIM.get(nm, "")))
		var tk := to.find_bone(str(LIMB_AIM.get(nm, "")))
		if tb >= 0 and kid >= 0 and tk >= 0:
			var now := g.basis * skel.get_bone_rest(kid).origin
			var want := to.get_bone_global_rest(tk).origin - to.get_bone_global_rest(tb).origin
			if now.length() > 0.0001 and want.length() > 0.0001:
				var axis := now.normalized().cross(want.normalized())
				var ang := now.angle_to(want)
				if axis.length() > 0.00001:
					g.basis = Basis(axis.normalized(), ang) * g.basis
		pose[b] = g
	var xf: Array = []                 ## bind -> skinning transform
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		if bone < 0:
			bone = skel.find_bone(String(skin.get_bind_name(i)))
		xf.append((pose[bone] as Transform3D) * skin.get_bind_pose(i) if bone >= 0 else Transform3D())
	var to_scene := _rel(scene, skel)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / v.size()
	for i in v.size():
		var p := Vector3.ZERO
		var q := Vector3.ZERO
		for k in per:
			var w := weights[i * per + k]
			if w <= 0.0:
				continue
			var t: Transform3D = xf[bones[i * per + k]]
			p += (t * v[i]) * w
			q += (t.basis * nr[i]) * w
		v[i] = to_scene * p
		nr[i] = (to_scene.basis * q).normalized()
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_TANGENT] = null
	var joints := {}
	for b in n:
		joints[skel.get_bone_name(b)] = to_scene * (pose[b] as Transform3D).origin
	return joints


static func _depth(skel: Skeleton3D, b: int) -> int:
	var d := 0
	while skel.get_bone_parent(b) >= 0:
		b = skel.get_bone_parent(b)
		d += 1
	return d


static func _rel(root: Node, node: Node) -> Transform3D:
	var t := Transform3D()
	var at := node
	while at != null and at != root:
		if at is Node3D:
			t = (at as Node3D).transform * t
		at = at.get_parent()
	return t


## Scales and moves the arrays into `to` (per axis, or uniform: see the header).
## Returns the scale.
static func _place(arr: Array, to: AABB, pc: Dictionary) -> Vector3:
	var from := AABB()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	from.position = v[0]
	for p in v:
		from = from.expand(p)
	var k := to.size / from.size
	var at := to.position
	if pc.get("uniform", false):
		match str(pc.get("axis", "")):
			"y":
				k = Vector3.ONE * k.y
			_:
				k = Vector3.ONE * minf(k.y, minf(k.x, k.z))
		k *= float(pc.get("scale", 1.0))
		at = to.get_center() - from.size * k * 0.5
		at.y = to.position.y
	for i in v.size():
		v[i] = at + (v[i] - from.position) * k
	arr[Mesh.ARRAY_VERTEX] = v
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in n.size():
		n[i] = (n[i] / k).normalized()
	arr[Mesh.ARRAY_NORMAL] = n
	if arr[Mesh.ARRAY_TANGENT] != null:
		var t: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
		for i in range(0, t.size(), 4):
			var d := (Vector3(t[i], t[i + 1], t[i + 2]) * k).normalized()
			t[i] = d.x
			t[i + 1] = d.y
			t[i + 2] = d.z
		arr[Mesh.ARRAY_TANGENT] = t
	return k


static func _mesh(arr: Array, mat: Material, per: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
	mesh.surface_set_material(0, mat)
	return mesh


## The arrays cut down to the given triangles, keeping only the vertices they use.
static func _subset(arr: Array, idx: PackedInt32Array) -> Array:
	var count := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var remap := {}
	var keep := PackedInt32Array()
	var out_idx := PackedInt32Array()
	out_idx.resize(idx.size())
	for i in idx.size():
		if not remap.has(idx[i]):
			remap[idx[i]] = keep.size()
			keep.append(idx[i])
		out_idx[i] = remap[idx[i]]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for a in Mesh.ARRAY_MAX:
		if a == Mesh.ARRAY_INDEX or arr[a] == null:
			continue
		var src = arr[a]
		var stride: int = src.size() / count
		var dst = src.duplicate()
		dst.resize(keep.size() * stride)
		for i in keep.size():
			for s in stride:
				dst[i * stride + s] = src[keep[i] * stride + s]
		out[a] = dst
	out[Mesh.ARRAY_INDEX] = out_idx
	return out


## Puts the source's own weights (its Hyper3D rig, the same human template as the
## base body) back in place of the copied ones, each bone found by name among the
## base body's binds. The copied weights only lend the cut; the source's rig knows a
## belt pouch or an apron hangs from the hips even where the hands hang beside it.
## A vertex keeps the copied weights when one of its bones has no match.
static func _own_weights(arr: Array, own_b: PackedInt32Array, own_w: PackedFloat32Array, names: PackedStringArray, skin: Skin, skel: Skeleton3D, per: int) -> void:
	var to := {}
	var base_names := _bind_names(skin, skel)
	for i in base_names.size():
		to[base_names[i]] = i
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var src_per := own_b.size() / v.size()
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var kept := 0
	for i in v.size():
		var pairs: Array = []
		var ok := true
		for k in src_per:
			var w := own_w[i * src_per + k]
			if w <= 0.0:
				continue
			var nm := names[own_b[i * src_per + k]] if own_b[i * src_per + k] < names.size() else ""
			if not to.has(nm):
				ok = false
				break
			pairs.append([to[nm], w])
		if not ok or pairs.is_empty():
			kept += 1
			continue
		pairs.sort_custom(func(a, b): return a[1] > b[1])
		pairs = pairs.slice(0, per)
		var sum := 0.0
		for p in pairs:
			sum += p[1]
		for k in per:
			bones[i * per + k] = pairs[k][0] if k < pairs.size() else 0
			weights[i * per + k] = pairs[k][1] / sum if k < pairs.size() else 0.0
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	print("fit: own weights on %d of %d vertices" % [v.size() - kept, v.size()])


## Bones and weights of the nearest reference vertex, found in a grid of CELL cubes
## that widens ring by ring until it has a candidate. Returns each vertex's nearest
## reference vertex (-1 when none is in reach).
static func _skin_from(arr: Array, ref_arr: Array, per: int) -> PackedInt32Array:
	var rv: PackedVector3Array = ref_arr[Mesh.ARRAY_VERTEX]
	var rb: PackedInt32Array = ref_arr[Mesh.ARRAY_BONES]
	var rw: PackedFloat32Array = ref_arr[Mesh.ARRAY_WEIGHTS]
	var grid := {}
	for i in rv.size():
		var c := Vector3i((rv[i] / CELL).floor())
		if not grid.has(c):
			grid[c] = PackedInt32Array()
		grid[c].append(i)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var near := PackedInt32Array()
	near.resize(v.size())
	near.fill(-1)
	bones.resize(v.size() * per)
	weights.resize(v.size() * per)
	for i in v.size():
		var c := Vector3i((v[i] / CELL).floor())
		var best := -1
		var best_d := INF
		for r in 12:
			for x in range(-r, r + 1):
				for y in range(-r, r + 1):
					for z in range(-r, r + 1):
						if maxi(absi(x), maxi(absi(y), absi(z))) != r:
							continue
						for j in grid.get(c + Vector3i(x, y, z), PackedInt32Array()):
							var d := v[i].distance_squared_to(rv[j])
							if d < best_d:
								best_d = d
								best = j
			if best >= 0:
				break
		if best < 0:
			continue
		near[i] = best
		for b in per:
			bones[i * per + b] = rb[best * per + b]
			weights[i * per + b] = rw[best * per + b]
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	return near
