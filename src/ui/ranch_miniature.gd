class_name RanchMiniature
extends SubViewportContainer
## Issue #993: a live 3D miniature of the ranch beside T-52's flat plan
## (RanchPlanView). The walls, the gate and every piece of the layout as the real
## building, stall, refinery and person (RanchYardLook: the same code the yard in
## the world is built by), in a SubViewport of its own world.
##   - every piece has a node of its own, built at the piece's own frame and placed
##     by its transform: a move or a turn is a new transform, nothing rebuilt; a
##     new kind or style rebuilds that piece only,
##   - pieces are built over frames (STEP_MS a frame) as the plan opens,
##   - once the plan has been still for "settle_s", the yard's buildings are merged
##     into one batch (one mesh a material), built over frames too, and their own
##     nodes hidden; the next change to one of them shows the own nodes again,
##   - the picked piece is marked with a light box, pieces breaking a rule red,
##   - right-drag spins the camera round the yard, the wheel zooms (the start
##     angle and the limits: content/look/map.json "ranch_plan.miniature").
## It draws only while the plan is open and is freed when it closes.
##
## Issue #994: you lay the yard out in it too. A click picks the piece under the
## mouse (a ray against the pieces' boxes), a drag carries it across the yard
## floor, snapped, see-through green where it fits and red where it does not; a
## post on each wall corner drags the walls bigger or smaller. Every edit goes
## through the plan's own calls (RanchPlanView.drag_piece / drop_piece /
## drag_size / drop_size), so the rules are HomeRanch.check, as on the flat map.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const STEP_MS := 3.0                   ## a frame's building budget
const BATCHED := ["refinery"]          ## kinds never batched (nodes of their own); people neither

var mats: LookMaterials
var env: LookEnvironment
var lived := true
var cfg: Dictionary = {}               ## map.json ranch_plan.miniature
var colours: Dictionary = {}           ## map.json ranch_plan (pick, bad)
var outside: Dictionary = {}           ## the ranch file's market row (the stalls' colours)
var vp: SubViewport
var cam: Camera3D
var yard: Node3D                       ## everything, in the ranch's frame (+x the gate)
var walls_node: Node3D
var batch_node: Node3D                 ## the settled buildings, merged
var nodes: Dictionary = {}             ## piece id -> its own node
var shown: Dictionary = {}             ## piece id -> the look its node is (or will be) built as
var batch_sigs: Dictionary = {}        ## piece id -> where it stands in the batch
var lay: Dictionary = {}
var walls_size := -1.0
var walls_style := ""
var picked := ""
var bad: Array = []
var built := 0                         ## pieces built (tests, probes)
var batches := 0                       ## batches built
var build_ms: Dictionary = {}          ## piece id -> ms its node took (probes)
var yaw := 0.0
var pitch := 0.0
var dist := 0.0
var _todo: Array = []                  ## piece ids still to build
var _look: RanchYardLook               ## builds the own nodes
var _ck: CharacterKit
var _batch: RanchYardLook              ## a batch being built
var _batch_todo: Array = []
var _batch_next: Dictionary = {}
var _idle := 0.0
var _marks: Node3D
var _mark_mats: Dictionary = {}
var _orbit := false
var _row: Dictionary = {}              ## stall box id -> its place in the row
var view                               ## RanchPlanView: the 3D edits go through its calls (#994)
var handles: Node3D                    ## the wall corners' posts
var _drag := ""                        ## "piece", "corner" or ""
var _drag_id := ""
var _drag_from: Array = []
var _drag_off := Vector2.ZERO
var _ghost_id := ""


func _init() -> void:
	name = "RanchMiniature"
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


## `p_mats`: the yard's own LookMaterials (its materials are already made).
func setup(p_mats: LookMaterials, p_env: LookEnvironment, p_lived := true) -> void:
	mats = p_mats
	env = p_env
	lived = p_lived
	var look := CoreContent.read_json("res://content/look/map.json").get("ranch_plan", {}) as Dictionary
	colours = look
	cfg = look.get("miniature", {})
	outside = HomeRanch.cfg().get("outside", {})
	size_flags_stretch_ratio = float(cfg.get("width_ratio", 1.0))
	custom_minimum_size = Vector2(float(cfg.get("min_w", 260.0)), 0.0)
	yaw = deg_to_rad(float(cfg.get("yaw_deg", 35.0)))
	pitch = deg_to_rad(float(cfg.get("pitch_deg", 38.0)))
	dist = float(cfg.get("dist", 100.0))
	_look = RanchYardLook.new(mats, env, _yard_look(), lived)
	_ck = CharacterKit.new(mats, -1000.0)
	_build_viewport()


static func _yard_look() -> Dictionary:
	return HomeRanch.cfg().get("look", {})


func _build_viewport() -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.mesh_lod_threshold = float(cfg.get("lod_threshold", 1.0))   # the figures are a few px tall: their low LODs
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(vp)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(str(cfg.get("sky", "#2a241d")))
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(str(cfg.get("ambient", "#a89a88")))
	e.ambient_light_energy = float(cfg.get("ambient_energy", 0.7))
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = e
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = float(cfg.get("sun_energy", 1.3))
	sun.light_color = Color(str(cfg.get("sun", "#fff0d8")))
	sun.shadow_enabled = false
	vp.add_child(sun)
	cam = Camera3D.new()
	cam.fov = float(cfg.get("fov", 40.0))
	cam.far = 1000.0
	vp.add_child(cam)
	yard = Node3D.new()
	yard.name = "Yard"
	vp.add_child(yard)
	var ground := MeshInstance3D.new()
	ground.name = "Sand"
	var pm := PlaneMesh.new()
	var g := HomeRanch.size_max() + float(cfg.get("sand_margin", 40.0))
	pm.size = Vector2(g, g)
	ground.mesh = pm
	ground.material_override = mats.flat(Color(str(cfg.get("sand", "#a58660"))), 0.95)
	ground.position.y = -0.02
	yard.add_child(ground)
	_marks = Node3D.new()
	_marks.name = "Marks"
	yard.add_child(_marks)
	_place_camera()


# ------------------------------------------------------------------ the layout

## The layout as it is now (the plan's work): what changed is shown at once (a
## move or turn) or queued (a new piece, a new kind or style); what went is gone.
func show_layout(l: Dictionary) -> void:
	var was := lay
	lay = l.duplicate(true)
	_row = RanchYardLook.stall_row(lay, outside)
	_look.stall_order = _row
	var size := float(lay.get("size", 64))
	if size != walls_size or HomeRanch.wall_style(lay) != walls_style:
		_build_walls(size)
	var stale := false
	var here := {}
	for p in lay.get("pieces", []):
		var id := str(p.get("id", ""))
		here[id] = true
		var look_sig := _look_sig(p)
		if str(shown.get(id, "")) != look_sig:
			if nodes.has(id):
				_drop(nodes[id])
				nodes.erase(id)
			shown[id] = look_sig
			if not _todo.has(id):
				_todo.append(id)
		elif nodes.has(id):
			(nodes[id] as Node3D).transform = _node_xf(p)
		if batch_sigs.has(id) and str(batch_sigs[id]) != _place_sig(p):
			stale = true
	for id in shown.keys():
		if not here.has(id):
			if nodes.has(id):
				_drop(nodes[id])
			nodes.erase(id)
			shown.erase(id)
			_todo.erase(id)
			if batch_sigs.has(id):
				stale = true
	if stale:
		_unbatch()
	if was != lay:
		_idle = 0.0
		_batch = null                   # a batch being built is out of date
	_place_marks()


## What a piece's own node is built from: its kind and the home's style (where it
## stands is its transform).
static func _look_sig(p: Dictionary) -> String:
	return "%s|%s" % [str(p.get("kind", "")), RanchHouse.style_of(p) if str(p.get("kind", "")) == "home" else ""]


static func _place_sig(p: Dictionary) -> String:
	return "%s|%s|%s" % [_look_sig(p), str(p.get("at", [])), str(p.get("turn", 0))]


## A piece's own node's transform: the piece's frame (a figure is turned inside it).
static func _node_xf(p: Dictionary) -> Transform3D:
	return HomeRanch.piece_xf(p)


static func batchable(kind: String) -> bool:
	return not HomeRanch.is_npc(kind) and not kind in BATCHED


## The picked piece and the ones breaking a rule (the flat plan's).
func set_marks(p_picked: String, p_bad: Array) -> void:
	if p_picked == picked and p_bad == bad:
		return
	picked = p_picked
	bad = p_bad.duplicate()
	_place_marks()


func _drop(n: Node) -> void:
	if n != null and is_instance_valid(n):
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		n.queue_free()


# ------------------------------------------------------------------ building

func _process(dt: float) -> void:
	_idle += dt
	var t0 := Time.get_ticks_usec()
	while not _todo.is_empty():
		_build_piece(str(_todo.pop_front()))
		if (Time.get_ticks_usec() - t0) / 1000.0 > STEP_MS:
			return
	_step_batch(t0)


## Everything queued built now, the batch too (a headless test, a probe).
func build_now(with_batch := true) -> void:
	while not _todo.is_empty():
		_build_piece(str(_todo.pop_front()))
	if with_batch:
		_idle = INF
		while _step_batch(-1):
			pass


func _build_walls(size: float) -> void:
	if walls_node != null:
		_drop(walls_node)
	walls_node = Node3D.new()
	walls_node.name = "Walls"
	yard.add_child(walls_node)
	walls_style = HomeRanch.wall_style(lay)
	_look.walls(size, walls_style)
	_look.flush(walls_node)
	walls_size = size
	_place_handles(size)


## Piece `id`'s own node, at the piece's own frame (its "at" and "turn" left out),
## placed by its transform. Hidden while the batch has it.
func _build_piece(id: String) -> void:
	var p := HomeRanch.piece(lay, id)
	if p.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var kind := str(p.get("kind", ""))
	var q := p.duplicate(true)
	q["at"] = [0.0, 0.0]
	q["turn"] = 0
	var n := Node3D.new()
	n.name = "Piece_%s" % id
	yard.add_child(n)
	if HomeRanch.is_npc(kind):
		n.add_child(RanchYardLook.figure(_ck, kind))
	elif str(HomeRanch.kind_cfg(kind).get("look", "")) == "refinery":
		var r := RanchYardLook.refinery(q, "", null)
		n.add_child(r)
		RanchYardLook.build_refinery(r, mats, lived)
	else:
		_look.piece(q)
		_look.homes.clear()             # the house's inside is not shown (the roof is on)
		_look.flush(n)
	n.transform = _node_xf(p)
	n.visible = not batch_sigs.has(id) or str(batch_sigs[id]) != _place_sig(p)
	n.set_meta("kind", kind)
	nodes[id] = n
	built += 1
	build_ms[id] = (Time.get_ticks_usec() - t0) / 1000.0


## One step of the batch: started once the plan has been still for "settle_s" and
## a building stands outside the batch, its pieces dressed within the frame's
## budget, then merged and swapped in. False when there is nothing to do.
func _step_batch(t0: int) -> bool:
	if not _todo.is_empty():
		return false
	if _batch == null:
		if _idle < float(cfg.get("settle_s", 0.8)) or not _loose():
			return false
		_batch = RanchYardLook.new(mats, env, _yard_look(), lived)
		_batch.stall_order = _row
		_batch_todo = []
		_batch_next = {}
		for p in lay.get("pieces", []):
			if batchable(str(p.get("kind", ""))):
				_batch_todo.append(p)
				_batch_next[str(p.id)] = _place_sig(p)
	while not _batch_todo.is_empty():
		_batch.piece(_batch_todo.pop_front())
		if t0 >= 0 and (Time.get_ticks_usec() - t0) / 1000.0 > STEP_MS:
			return true
	var n := Node3D.new()
	n.name = "Batch"
	_batch.homes.clear()
	_batch.flush(n)
	yard.add_child(n)
	if batch_node != null:
		_drop(batch_node)
	batch_node = n
	batch_sigs = _batch_next
	for id in batch_sigs:
		if nodes.has(id):
			(nodes[id] as Node3D).visible = false
	_batch = null
	batches += 1
	return false


## A building is drawn by its own node (not in the batch, or moved since).
func _loose() -> bool:
	for p in lay.get("pieces", []):
		var id := str(p.get("id", ""))
		if batchable(str(p.get("kind", ""))) and str(batch_sigs.get(id, "")) != _place_sig(p):
			return true
	return false


## A building in the batch changed: the batch goes, every own node shows.
func _unbatch() -> void:
	if batch_node != null:
		_drop(batch_node)
	batch_node = null
	batch_sigs = {}
	for id in nodes:
		(nodes[id] as Node3D).visible = true


## The node drawing piece `id` now: its own node, or the batch (tests).
func drawn_by(id: String) -> Node3D:
	if nodes.has(id) and (nodes[id] as Node3D).visible:
		return nodes[id]
	return batch_node if batch_sigs.has(id) else null


# ------------------------------------------------------------------ marks

func _mark_mat(key: String, fallback: String, alpha := -1.0) -> Material:
	var mk := "%s/%s" % [key, alpha]
	if not _mark_mats.has(mk):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
		var c := Color(str(colours.get(key, fallback)))
		c.a = float(cfg.get("mark_alpha", 0.35)) if alpha < 0.0 else alpha
		m.albedo_color = c
		if c.a >= 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		_mark_mats[mk] = m
	return _mark_mats[mk]


## A see-through box over the picked piece's ground and each piece breaking a rule.
func _place_marks() -> void:
	if _marks == null:
		return
	for c in _marks.get_children():
		_marks.remove_child(c)
		c.queue_free()
	if walls_node != null:
		_overlay(walls_node, _mark_mat("pick", "#fff2c0") if picked == RanchPlanView.WALLS else null)
	var ids: Array = bad.duplicate()
	if picked != "" and not ids.has(picked):
		ids.append(picked)
	for id in ids:
		var p := HomeRanch.piece(lay, str(id))
		if p.is_empty():
			continue
		var f := HomeRanch.foot_of(p)
		var h := HomeRanch.size_of(str(p.get("kind", ""))).y + 0.3
		var mi := MeshInstance3D.new()
		mi.name = "Mark_%s" % id
		mi.mesh = LookMeshKit.box(Vector3(f.size.x + 0.2, h, f.size.y + 0.2))
		mi.material_override = _mark_mat("bad", "#ff4a3a") if bad.has(id) else _mark_mat("pick", "#fff2c0")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(f.get_center().x, h * 0.5, f.get_center().y)
		_marks.add_child(mi)


# ------------------------------------------------------------------ editing in 3D (#994)

## The corners' posts: a bright block on each wall corner you drag.
func _place_handles(size: float) -> void:
	if handles == null:
		handles = Node3D.new()
		handles.name = "Handles"
		yard.add_child(handles)
		for i in 4:
			var mi := MeshInstance3D.new()
			mi.name = "Corner%d" % i
			var hs := float(cfg.get("handle_m", 1.4))
			mi.mesh = LookMeshKit.box(Vector3(hs, hs, hs))
			mi.material_override = _mark_mat("handle", "#ffcf6a", 1.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			handles.add_child(mi)
	var i := 0
	for c in corners(size):
		(handles.get_child(i) as Node3D).position = c
		i += 1


## Where the corners' posts stand for walls `size` a side.
func corners(size: float) -> Array:
	var h := HomeRanch.half(size)
	var y := float(HomeRanch.yard().get("wall_h", 3.2)) + float(cfg.get("handle_m", 1.4))
	return [Vector3(h, y, h), Vector3(-h, y, h), Vector3(h, y, -h), Vector3(-h, y, -h)]


## The viewport's pixel `at` on the yard's floor (y = 0), or INF.
func ray_floor(at: Vector2) -> Vector3:
	var o := cam.project_ray_origin(at)
	var d := cam.project_ray_normal(at)
	if absf(d.y) < 1.0e-4:
		return Vector3.INF
	var t := -o.y / d.y
	return o + d * t if t > 0.0 else Vector3.INF


## Where yard point `p` is on the viewport (tests).
func screen_of(p: Vector3) -> Vector2:
	return cam.unproject_position(p)


## The piece under pixel `at`: the nearest box the ray meets, the walls
## (RanchPlanView.WALLS) included ("" for none).
func hit_piece(at: Vector2) -> String:
	var o := cam.project_ray_origin(at)
	var d := cam.project_ray_normal(at)
	var best := ""
	var best_d := INF
	for p in lay.get("pieces", []):
		var f := HomeRanch.foot_of(p)
		var h := HomeRanch.size_of(str(p.get("kind", ""))).y
		var box := AABB(Vector3(f.position.x, 0.0, f.position.y), Vector3(f.size.x, h, f.size.y))
		var hit = box.intersects_ray(o, d)
		if hit != null and o.distance_to(hit) < best_d:
			best_d = o.distance_to(hit)
			best = str(p.get("id", ""))
	for b in HomeRanch.wall_boxes(walls_size, false):      # the walls: picked for their style
		var bs := WorldGround._v3(b.size)
		var bc := WorldGround._v3(b.position)
		var hit = AABB(bc - Vector3(bs.x * 0.5, 0.0, bs.z * 0.5), bs).intersects_ray(o, d)
		if hit != null and o.distance_to(hit) < best_d:
			best_d = o.distance_to(hit)
			best = RanchPlanView.WALLS
	return best


## A corner's post under pixel `at` (a little bigger than it looks).
func hit_corner(at: Vector2) -> bool:
	var o := cam.project_ray_origin(at)
	var d := cam.project_ray_normal(at)
	var r := float(cfg.get("handle_grab_m", 2.6))
	for c in corners(walls_size):
		if AABB(c - Vector3.ONE * r * 0.5, Vector3.ONE * r).intersects_ray(o, d) != null:
			return true
	return false


## Left button down at pixel `at`: a corner's post, else the piece under it is
## picked and picked up (nothing under it: nothing picked).
func press(at: Vector2) -> void:
	if view == null:
		return
	if hit_corner(at):
		_drag = "corner"
		_drag_from = [float(view.work.size)]
		return
	var id := hit_piece(at)
	view.picked = id
	if id != "" and id != RanchPlanView.WALLS:
		var p := HomeRanch.piece(view.work, id)
		var f := ray_floor(at)
		_drag = "piece"
		_drag_id = id
		_drag_from = (p.at as Array).duplicate()
		_drag_off = Vector2(float(p.at[0]), float(p.at[1])) - (Vector2(f.x, f.z) if f != Vector3.INF else Vector2(float(p.at[0]), float(p.at[1])))
		ghost(id, true)
	view.refresh()


## The mouse moved to pixel `at` with the button down: the held piece follows the
## floor, snapped (green where it fits, red where not), or the corner drags the walls.
func drag(at: Vector2) -> void:
	if view == null or _drag == "":
		return
	var f := ray_floor(at)
	if f == Vector3.INF:
		return
	match _drag:
		"piece":
			var y := Vector2(f.x, f.z) + _drag_off
			ghost(_drag_id, view.drag_piece(_drag_id, y.x, y.y))
		"corner":
			view.drag_size(maxf(absf(f.x), absf(f.z)) * 2.0)
	view.sync_mini()


## Let go: the piece stays where it fits, else goes back; the walls keep their
## new size unless it would leave a piece outside (those shown red).
func release(_at: Vector2) -> void:
	if view == null or _drag == "":
		return
	match _drag:
		"piece":
			view.drop_piece(_drag_id, _drag_from)
		"corner":
			view.drop_size(float(_drag_from[0]))
	_drag = ""
	ghost("", true)
	view.sync_mini()


## Piece `id` drawn see-through green (`ok`) or red over its look; "" clears it.
## Only the held piece: one shared material each.
func ghost(id: String, ok: bool) -> void:
	if _ghost_id != "" and nodes.has(_ghost_id):
		_overlay(nodes[_ghost_id], null)
	_ghost_id = id
	if id != "" and nodes.has(id):
		_overlay(nodes[id], _mark_mat("ghost_ok", "#58e67a", float(cfg.get("ghost_alpha", 0.45))) if ok \
			else _mark_mat("bad", "#ff4a3a", float(cfg.get("ghost_alpha", 0.45))))


static func _overlay(n: Node, m: Material) -> void:
	for c in n.find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).material_overlay = m


# ------------------------------------------------------------------ camera

func _place_camera() -> void:
	if cam == null:
		return
	var at := Vector3(0, float(cfg.get("look_y", 2.0)), 0)
	var off := Vector3(cos(pitch) * cos(yaw), sin(pitch), cos(pitch) * sin(yaw)) * dist
	cam.position = at + off
	cam.look_at_from_position(at + off, at, Vector3.UP)


## Right-drag spins round the yard, the wheel zooms.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					press(mb.position)
				else:
					release(mb.position)
				accept_event()
			MOUSE_BUTTON_RIGHT:
				_orbit = mb.pressed
				accept_event()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					zoom(-1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0)
				accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbit:
			orbit(mm.relative.x, mm.relative.y)
		elif _drag != "":
			drag(mm.position)
		accept_event()


## Spin by a mouse move of (dx, dy) pixels.
func orbit(dx: float, dy: float) -> void:
	var k := float(cfg.get("orbit_rad_px", 0.008))
	yaw = wrapf(yaw + dx * k, -PI, PI)
	pitch = clampf(pitch + dy * k, deg_to_rad(float(cfg.get("pitch_min_deg", 12.0))), deg_to_rad(float(cfg.get("pitch_max_deg", 85.0))))
	_place_camera()


## One wheel step in (-1) or out (+1).
func zoom(dir: float) -> void:
	var step := float(cfg.get("zoom_step", 0.12))
	dist = clampf(dist * (1.0 + step * dir), float(cfg.get("dist_min", 30.0)), float(cfg.get("dist_max", 180.0)))
	_place_camera()
