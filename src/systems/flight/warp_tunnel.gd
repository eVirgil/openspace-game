class_name WarpTunnel
extends Node3D
## Issue #943: the warp's tunnel of colour. Streaks of light on a tube round your
## line of flight rush past and turn, and blooms of colour drift by and fade,
## over the stretched stars (AltitudeSky.warp_stretch). It rides on the camera
## (its -z is where you are going), builds up with the warp's spin-up and clears
## on the drop-out (set_level), and is hidden the rest of the time.
##
## Cheap by the render rules: one MultiMesh of streaks and one of clouds for each
## colour of content/look/space.json warp_tunnel.palette, built once when the
## drive first warps, each with an engine flame's material (EngineFlame._plume:
## unshaded, additive), a shader that is already compiled for the boosters, so
## the first warp does not hitch. The colours drift into each other by changing
## those few materials, not per streak.

const LOOK := "res://content/look/space.json"
const SHELLS := [1.0, 0.8, 0.62, 0.45, 0.3]   ## a cloud's nested shells, by size: a soft edge

var level := 0.0                     ## 0..1, how strong the tunnel is
var _cfg: Dictionary = {}
var _pal: Array[Color] = []
var _streak_mm: Array[MultiMesh] = []
var _cloud_mm: Array[MultiMesh] = []
var _streak_mat: Array[StandardMaterial3D] = []
var _cloud_mat: Array[StandardMaterial3D] = []
var _streaks: Array = []             ## [group, index, angle, radius, z, length, width] each
var _clouds: Array = []              ## [group, index, angle, off, z, size] each
var _time := 0.0
var _span := 1.0                     ## the depth the streaks loop over
static var _look_cache: Dictionary = {}


static func cfg() -> Dictionary:
	if _look_cache.is_empty():
		var f := FileAccess.open(LOOK, FileAccess.READ)
		var d = JSON.parse_string(f.get_as_text()) if f != null else null
		_look_cache = (d as Dictionary).get("warp_tunnel", {}) if d is Dictionary else {}
		if _look_cache.is_empty():
			_look_cache = { "palette": ["#ffffff"], "streaks": 0, "clouds": 0 }
	return _look_cache


func _init() -> void:
	name = "WarpTunnel"
	visible = false
	_build()


func _range(key: String, fallback: Vector2) -> Vector2:
	var a: Variant = _cfg.get(key, null)
	if a is Array and (a as Array).size() == 2:
		return Vector2(float(a[0]), float(a[1]))
	return fallback


func _build() -> void:
	_cfg = cfg()
	for c in _cfg.get("palette", ["#ffffff"]):
		_pal.append(Color(str(c)))
	var groups := _pal.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_cfg.get("seed", 943))
	var radius := _range("radius", Vector2(26, 110))
	var length := _range("length", Vector2(18, 70))
	var width := _range("width", Vector2(0.35, 1.4))
	var depth := _range("depth", Vector2(-900, 80))
	_span = maxf(depth.y - depth.x, 1.0)
	var n := int(_cfg.get("streaks", 320))
	var per: Array[int] = []
	per.resize(groups)
	per.fill(0)
	for i in n:
		var g := i % groups
		_streaks.append([g, per[g], rng.randf() * TAU, rng.randf_range(radius.x, radius.y),
			rng.randf_range(depth.x, depth.y), rng.randf_range(length.x, length.y), rng.randf_range(width.x, width.y)])
		per[g] += 1
	var nc := int(_cfg.get("clouds", 9))
	var cper: Array[int] = []
	cper.resize(groups)
	cper.fill(0)
	var off := _range("cloud_off", Vector2(90, 260))
	var size := _range("cloud_r", Vector2(50, 150))
	for i in nc:
		var g := i % groups
		_clouds.append([g, cper[g], rng.randf() * TAU, rng.randf_range(off.x, off.y),
			rng.randf_range(depth.x, depth.y), rng.randf_range(size.x, size.y)])
		cper[g] += 1
	var streak := QuadMesh.new()          # 1 x 1 in its XY plane, sized per streak
	var shell := SphereMesh.new()         # a cloud is three of these, nested
	shell.radius = 0.5
	shell.height = 1.0
	shell.radial_segments = 12
	shell.rings = 6
	for g in groups:
		var sm := EngineFlame._plume(_pal[g], float(_cfg.get("energy", 2.4)), float(_cfg.get("alpha", 0.55)))
		var cm := EngineFlame._plume(_pal[g], float(_cfg.get("energy", 2.4)), float(_cfg.get("cloud_alpha", 0.04)))
		_streak_mat.append(sm)
		_cloud_mat.append(cm)
		_streak_mm.append(_group("Streaks%d" % g, streak, sm, per[g]))
		_cloud_mm.append(_group("Clouds%d" % g, shell, cm, cper[g] * SHELLS.size()))


func _group(n: String, mesh: Mesh, mat: Material, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var mi := MultiMeshInstance3D.new()
	mi.name = n
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2000.0      # it rides on the camera: never culled by its bounds
	add_child(mi)
	return mm


## How strong the tunnel is, 0 (hidden) to 1 (full warp).
func set_level(e: float) -> void:
	level = clampf(e, 0.0, 1.0)
	var was := visible
	visible = level > 0.002
	if not visible:
		return
	if not was:
		step(0.0)                    # everything in place on the first frame shown
	var a := float(_cfg.get("alpha", 0.55))
	var ca := float(_cfg.get("cloud_alpha", 0.04))
	var hue_s := maxf(float(_cfg.get("hue_s", 3.0)), 0.1)
	var groups := _pal.size()
	for g in groups:
		# Each colour drifts into the next one round the palette.
		var t := fposmod(_time / hue_s + float(g), float(groups))
		var col := _pal[int(t) % groups].lerp(_pal[(int(t) + 1) % groups], t - floorf(t))
		_streak_mat[g].albedo_color = Color(col, a * level)
		_streak_mat[g].emission = col
		_cloud_mat[g].albedo_color = Color(col, ca * level)
		_cloud_mat[g].emission = col


## Move everything on by dt: the streaks rush past and the tube turns, the
## clouds drift by, blooming as they near and fading as they pass.
func step(dt: float) -> void:
	_time += dt
	if not visible:
		return
	var depth := _range("depth", Vector2(-900, 80))
	var speed := float(_cfg.get("speed", 1400.0)) * level
	var turn := float(_cfg.get("swirl", 0.7)) * _time
	var stretch := 0.3 + 0.7 * level
	for s in _streaks:
		s[4] = float(s[4]) + speed * dt
		if float(s[4]) > depth.y:
			s[4] = float(s[4]) - _span
		var ang := float(s[2]) + turn
		var radial := Vector3(cos(ang), sin(ang), 0.0)
		var tangent := Vector3(-sin(ang), cos(ang), 0.0)
		# The quad's X across the streak, its Y along your line of flight, its face to you.
		var b := Basis(tangent * float(s[6]), Vector3.BACK * float(s[5]) * stretch, -radial)
		_streak_mm[s[0]].set_instance_transform(s[1], Transform3D(b, radial * float(s[3]) + Vector3(0, 0, float(s[4]))))
	for c in _clouds:
		c[4] = float(c[4]) + speed * 0.35 * dt
		if float(c[4]) > depth.y:
			c[4] = float(c[4]) - _span
		var along := clampf((float(c[4]) - depth.x) / _span, 0.0, 1.0)
		var bloom := maxf(float(c[5]) * sin(PI * along), 0.05)     # never a zero scale (its normals would be NaN)
		var ang := float(c[2]) - turn * 0.4
		var at := Vector3(cos(ang), sin(ang), 0.0) * float(c[3]) + Vector3(0, 0, float(c[4]))
		for k in SHELLS.size():
			var r: float = bloom * SHELLS[k]
			_cloud_mm[c[0]].set_instance_transform(int(c[1]) * SHELLS.size() + k, Transform3D(Basis.from_scale(Vector3(r, r, r * 1.8)), at))


## Where streak `i` is along your line of flight (m, -z ahead): tests.
func streak_z(i: int) -> float:
	return float(_streaks[i][4]) if i < _streaks.size() else 0.0
