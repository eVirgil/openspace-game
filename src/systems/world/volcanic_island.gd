class_name VolcanicIsland
extends Node3D
## Issue #1028: what you see of the islands in a round sea (a planet's `islands`
## block: the tide world's far outpost on its volcano). The island itself is the
## ball's ground (IslandProfile, a flat site of the ball), so its collider, the
## speeders, the ships and the outpost on its summit need nothing from here; this
## only draws it, and stands palms on it.
##
##   ground   one mesh over the island's profile (the very heights the collider
##            has), cut by height into three surfaces: the beach in the home
##            world's sand (sand.gdshader), the lower cone green (the lava moon's
##            basalt shader, lava_rock.gdshader, in jungle colours, no lava), the
##            upper cone and summit in its basalt, and the crater in the same shader
##            with its lava level at the pit's, so its floor is molten and its wall
##            glows over it. The bands' edges are smooth wavy rings. Round the
##            shore it draws the sea itself, in the sea's own material, out to the
##            profile's skirt_m: the sea leaves everything above the water there to
##            it (PlanetTerrain.set_sea_islands), so the ball's coarse far mesh never
##            pokes through.
##   palms    the reusable palm (PalmTree) at the block's `palms` spots, one
##            MultiMesh, a thin collider up each trunk.
##
## Render rules: one mesh per material per island and one MultiMesh of palms, all
## drawn only within `draw_m` (content/look/islands.json); built on a worker (the
## heights and the palm's textures) and finished in one frame; nothing ticks after.

const LOOK_PATH := "res://content/look/islands.json"
const SAND_SHADER := preload("res://src/systems/look/shaders/sand.gdshader")
const LAVA_SHADER := preload("res://src/systems/look/shaders/lava_rock.gdshader")
const SEGMENTS := 256
const WARP := 5                        ## rings either side of a band's edge pulled along with it
const KINDS := ["rock", "green", "sand", "lava", "sea"]

var look: Dictionary = {}
var islands: Array = []                ## IslandProfile.islands_of
var sphere: PlanetSphere
var sea_material: Material             ## the sea's own (PlanetTerrain's), drawn round the shore
var materials: Array[ShaderMaterial] = []   ## every island material (the scene sends them the sun)
var mesh_count := 0                    ## ground surfaces drawn (tests)
var palm_count := 0
var built := false
signal finished

var _task := -1
var _out: Array = [null]


static func load_look() -> Dictionary:
	var f := FileAccess.open(LOOK_PATH, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


## Does `planet` (PlanetGen's dictionary) have any islands?
static func has_islands(planet: Dictionary) -> bool:
	var list = planet.get("cfg", planet).get("islands", [])
	return list is Array and not list.is_empty()


## `sea`: the ball's own ground material (the sea), for the water round the shore.
func setup(planet: Dictionary, sp: PlanetSphere, sea: Material = null) -> void:
	name = "Islands"
	sphere = sp
	sea_material = sea
	look = load_look()
	islands = IslandProfile.islands_of(planet, sp)


## Build them: on a worker (now = false, finished on a later frame) or at once.
func build(now := false) -> void:
	if islands.is_empty():
		built = true
		finished.emit()
		return
	var sp := sphere
	var isl := islands
	var lk := look
	var out := _out
	var job := func(): out[0] = prepare(sp, isl, lk)
	if now:
		job.call()
		_finish(_out[0])
		return
	_task = WorkerThreadPool.add_task(job, false, "islands")
	set_process(true)


func _process(_dt: float) -> void:
	if _task < 0:
		set_process(false)
		return
	if WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		set_process(false)
		_finish(_out[0])


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Everything slow, safe on a worker: each island's ground surfaces and palm spots,
## and the palm's arrays and textures.
static func prepare(sp: PlanetSphere, list: Array, lk: Dictionary) -> Dictionary:
	var out := { "islands": [], "palm": PalmTree.prepare(lk.get("palm", {})) }
	for isl in list:
		out.islands.append(_island_arrays(sp, isl, lk))
	return out


## The island's rings out from its middle: close together over the summit and
## crater, wider down the cone, widest over the beach and the sea round it. Two of
## them are the bands' edges (the look's green_at and sand_at, shares of the way
## from the summit's edge to the cone's foot): { radii, k_green, k_sand }.
static func _radii(p: Dictionary, lk: Dictionary) -> Dictionary:
	var out := PackedFloat32Array([0.0])
	var r := 0.0
	var top := float(p.top_r)
	var foot := float(p.foot_r)
	var shore := float(p.shore_r)
	var fine := top + 6.0
	var cr = p.get("crater")
	if cr != null:
		fine = maxf(fine, ((cr.c as Vector3) - (p.c as Vector3)).length() * float(p.radius)
			+ (float(cr.rim_r) + float(cr.rim_out)) * (1.0 + float(cr.wobble)) + 2.0)
	var reach := shore + float(p.skirt_m)
	while r < reach:
		r += 1.0 if r < fine else (2.5 if r < foot else (3.0 if r < shore else 6.0))
		out.append(minf(r, reach))
	var green_r := top + float(lk.get("green_at", 0.45)) * (foot - top)
	var sand_r := top + float(lk.get("sand_at", 0.93)) * (foot - top)
	var kg := _nearest_ring(out, green_r)
	out[kg] = green_r
	var ks := _nearest_ring(out, sand_r)
	out[ks] = sand_r
	return { "radii": out, "k_green": kg, "k_sand": ks }


## The index of the ring nearest radius r (not the middle or the last).
static func _nearest_ring(radii: PackedFloat32Array, r: float) -> int:
	var best := 1
	for i in range(1, radii.size() - 1):
		if absf(radii[i] - r) < absf(radii[best] - r):
			best = i
	return best


## How far a band's edge wavers out (+) or in at angle a, metres.
static func _wobble(a: float, amp: float, seed_phase: float) -> float:
	return amp * (0.55 * sin(3.0 * a + seed_phase) + 0.3 * sin(7.0 * a + seed_phase * 2.3) + 0.15 * sin(13.0 * a + 0.7))


static func _island_arrays(sp: PlanetSphere, isl: Dictionary, lk: Dictionary) -> Dictionary:
	var p: Dictionary = isl.island
	var fr: Transform3D = isl.frame
	var inv := fr.affine_inverse()
	var sea := float(p.sea)
	var rr := _radii(p, lk)
	var radii: PackedFloat32Array = rr.radii
	var k_green := int(rr.k_green)
	var k_sand := int(rr.k_sand)
	var rings := radii.size()
	var run := float(p.foot_r) - float(p.top_r)
	var amp_g := float(lk.get("green_wobble", 0.12)) * run
	var amp_s := float(lk.get("sand_wobble", 0.05)) * run
	var verts := PackedVector3Array()
	var flat := PackedVector3Array()          # each point lowered (or raised) onto the still sea
	var hs := PackedFloat32Array()
	var dirs := PackedVector3Array()
	verts.resize(rings * SEGMENTS)
	flat.resize(rings * SEGMENTS)
	hs.resize(rings * SEGMENTS)
	dirs.resize(rings * SEGMENTS)
	for j in SEGMENTS:
		var a := TAU * float(j) / float(SEGMENTS)
		# The bands' edges waver round the island: the rings near each edge are
		# pulled with it (a tent over WARP rings either side), so an edge is one
		# smooth wavy ring, never a saw of triangles.
		var dg := _wobble(a, amp_g, 1.3)
		var ds := _wobble(a, amp_s, 4.1)
		for i in rings:
			var r := radii[i]
			for e in [[k_green, dg], [k_sand, ds]]:
				var k: int = e[0]
				var w := 1.0 - absf(float(i - k)) / float(WARP)
				if w > 0.0:
					var room := minf(radii[k] - radii[maxi(k - WARP, 0)], radii[mini(k + WARP, rings - 1)] - radii[k]) * 0.8
					r += clampf(float(e[1]), -room, room) * w
			var dir := (fr * Vector3(cos(a) * r, 0.0, sin(a) * r)).normalized()
			var el := sp.elevation(dir)
			var idx := i * SEGMENTS + j
			verts[idx] = inv * (dir * (sp.radius + el))
			flat[idx] = inv * (dir * (sp.radius + sea))
			hs[idx] = el - sea
			dirs[idx] = dir
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for i in rings:
		for j in SEGMENTS:
			var k := i * SEGMENTS + j
			if i == 0:
				normals[k] = Vector3.UP
				continue
			var tr := verts[mini(i + 1, rings - 1) * SEGMENTS + j] - verts[(i - 1) * SEGMENTS + j]
			var ta := verts[i * SEGMENTS + (j + 1) % SEGMENTS] - verts[i * SEGMENTS + (j - 1 + SEGMENTS) % SEGMENTS]
			var n := ta.cross(tr).normalized()
			normals[k] = n if n.y >= 0.0 else -n
	# Each quad's surface: by its ring (rock above the green's edge, green down to
	# the sand's, sand below), the sea once a whole quad is under it, and the
	# crater's triangles lava.
	var cr = p.get("crater")
	var parts := {}
	for kind in KINDS:
		parts[kind] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array(), {}]
	var add_tri := func(ia: int, ib: int, ic: int, kind: String) -> void:
		if cr != null and kind != "sea":
			var dm := (dirs[ia] + dirs[ib] + dirs[ic]).normalized()
			# Inside the rim's crest: the crater's own material (the same rock, so the
			# line it is cut along never shows; only its lava and glow differ).
			if IslandProfile.crater_dist(p, dm) < float(cr.rim_r):
				kind = "lava"
		var part: Array = parts[kind]
		for g in [ia, ib, ic]:
			var local = part[3].get(g)
			if local == null:
				local = part[0].size()
				part[3][g] = local
				if kind == "sea":
					part[0].append(flat[g])
					part[1].append((inv.basis * dirs[g]).normalized())
				else:
					part[0].append(verts[g])
					part[1].append(normals[g])
			part[2].append(int(local))
	var beach_r := float(p.beach_r)
	for i in rings - 1:
		for j in SEGMENTS:
			var j2 := (j + 1) % SEGMENTS
			var a := i * SEGMENTS + j
			var b := i * SEGMENTS + j2
			var c := (i + 1) * SEGMENTS + j2
			var d := (i + 1) * SEGMENTS + j
			var kind := "rock"
			if i >= k_sand:
				kind = "sand"
				if radii[i] >= beach_r and maxf(maxf(hs[a], hs[b]), maxf(hs[c], hs[d])) <= 0.02:
					kind = "sea"
			elif i >= k_green:
				kind = "green"
			# Godot's front faces wind clockwise seen from above: (a, c, b), not (a, b, c),
			# with the rings counted outward and the segments round toward +z.
			if i > 0:
				add_tri.call(a, c, b, kind)
			add_tri.call(a, d, c, kind)
	var surfaces := {}
	for kind in parts:
		var part: Array = parts[kind]
		if (part[2] as PackedInt32Array).is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = part[0]
		arr[Mesh.ARRAY_NORMAL] = part[1]
		arr[Mesh.ARRAY_INDEX] = part[2]
		surfaces[kind] = arr
	# The palms: [x, z, scale, lean_deg, yaw_deg] in the island's frame, standing on its ground.
	var palms: Array = []
	for s in isl.cfg.get("palms", []):
		var dir := (fr * Vector3(float(s[0]), 0.0, float(s[1]))).normalized()
		var at := inv * (dir * (sp.radius + sp.elevation(dir)))
		var up := (inv.basis * dir).normalized()
		var sc: float = float(s[2]) if s.size() > 2 else 1.0
		var bs := PlanetSphere.tilt_to(up) * Basis(Vector3.UP, deg_to_rad(float(s[4]) if s.size() > 4 else 0.0)) \
			* Basis(Vector3.BACK, -deg_to_rad(float(s[3]) if s.size() > 3 else 0.0))
		palms.append(Transform3D(bs.scaled(Vector3.ONE * sc), at))
	return { "id": isl.id, "frame": fr, "surfaces": surfaces, "palms": palms,
		"lava_level": sea + IslandProfile.lava_height(p) }


## On the main thread: the meshes, materials, palms and their colliders.
func _finish(prep: Dictionary) -> void:
	var palm_look: Dictionary = look.get("palm", {})
	var palm_mesh := PalmTree.mesh_from(prep.palm, palm_look)
	var draw_m := float(look.get("draw_m", 3000.0))
	for d in prep.islands:
		var root := Node3D.new()
		root.name = str(d.id)
		var fr: Transform3D = d.frame
		root.transform = Transform3D(fr.basis, sphere.center + fr.origin)
		add_child(root)
		for kind in d.surfaces:
			if kind == "sea" and sea_material == null:
				continue
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, d.surfaces[kind])
			var mi := MeshInstance3D.new()
			mi.name = "Ground_" + str(kind)
			mi.mesh = am
			mi.material_override = sea_material if kind == "sea" else _material(str(kind), float(d.lava_level))
			mi.visibility_range_end = draw_m
			mi.visibility_range_end_margin = 60.0
			root.add_child(mi)
			mesh_count += 1
		var palms: Array = d.palms
		if palms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = palm_mesh
		mm.instance_count = palms.size()
		for i in palms.size():
			mm.set_instance_transform(i, palms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Palms"
		mmi.multimesh = mm
		mmi.visibility_range_end = float(palm_look.get("draw_m", 1400.0))
		mmi.visibility_range_end_margin = 40.0
		root.add_child(mmi)
		var body := StaticBody3D.new()
		body.name = "PalmTrunks"
		root.add_child(body)
		for xf in palms:
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			var sc: float = (xf as Transform3D).basis.get_scale().x
			cyl.radius = 0.3 * sc
			cyl.height = 3.0 * sc
			cs.shape = cyl
			cs.transform = Transform3D((xf as Transform3D).basis.orthonormalized(), (xf as Transform3D).origin) \
				* Transform3D(Basis.IDENTITY, Vector3(0, 1.5 * sc, 0))
			body.add_child(cs)
		palm_count += palms.size()
	built = true
	finished.emit()


func _material(kind: String, lava_level: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var block: Dictionary = look.get(kind, {})
	if kind == "sand":
		m.shader = SAND_SHADER
		m.set_shader_parameter("noise_tex", LookEnvironment.make_noise_texture(512, 3, 0.01))
	else:
		m.shader = LAVA_SHADER
		m.set_shader_parameter("noise_tex", LookEnvironment.make_noise_texture(512, 3, 0.01))
		m.set_shader_parameter("lava_level", lava_level if kind == "lava" else -1.0e5)   # rock and green: no lava
		m.set_shader_parameter("safe_radius", 0.0)
	for k in block:
		var v = block[k]
		m.set_shader_parameter(k, Color(str(v)) if v is String else v)
	m.set_shader_parameter("planet_center", sphere.center)
	m.set_shader_parameter("planet_radius", sphere.radius)
	materials.append(m)
	return m
