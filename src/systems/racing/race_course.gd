class_name RaceCourse
extends Node3D
## Issue #610: a race course from a file (content/core/racing/courses/<id>.json):
## a start/finish line and checkpoint gates round a loop, the grid behind the
## line and the racing line NPC racers follow (#609). One node builds any course;
## nothing about a course is in code.
##
## The course is the gates and nothing else: a straight leg from each gate to the
## next, round the loop. The racing line is not in the file; load_course builds it
## from the gates (gate_line: straight along the ground, so on the far side of the
## ball, where the map is stretched, a leg is still straight where you drive it).
## NPC racers drive at the gates themselves (race_route), the boulders keep off
## those legs, each gate faces the way the legs run through it, and a course's
## tunnels are cut along them (DesertLandforms, RaceCourse.tunnel_path). So the
## way the racers go and the checkpoints you must pass are one thing; move a gate
## and all of it moves with it.
##
## Every gate is two relay antennas (RelayAntenna, the droid relays' array) with a
## knee-high glowing strip between them that flashes when a racer goes through
## (green for you). The antennas' masts are solid (WorldGround columns) so you
## bump them like any pole; the strip you drive through.
##
## Render rules: gates and markers are built only while the player is within the
## course's draw_m of its middle and dropped once they are well past it, like the
## ranches. Gates share one material per colour and step; no real lights. The
## lap counting (RaceLaps) and the gates' places work with nothing drawn.
##
## The race (#611) gives each racer a key and calls step_racer() with where they
## were and are; the gates flash for it and RaceLaps says what they crossed.
##
## Optional `ramps`: jumps on the line, each Skrugs's sand ramp itself (the
## location `ramp_location`, skrugs_ramp: its box and slope, and SpeederPost's
## look for it), so a change to that ramp changes every course's. Each entry is
## { at: [x, z] on the line, across: [m either side of the line, one ramp each] };
## a ramp rises the way the line runs. Its box is ground for speeders from the
## start (WorldGround); its look and walking collider are drawn with the gates.
## The planet levels a pad under each row of them like a gate's.
##
## Far round the ball (the far side of the home planet) the map stretches across
## several times over, so a gate's or ramp's pad there is a box measured on the
## ground (PlanetSphere.framed_site), not on the map.

const DIR := "res://content/core/racing/courses/"
const LOOK_PATH := "res://content/look/race_gates.json"
const CHECK_S := 0.5                  ## how often the draw distance is looked at
const RAMP_LOCATION := "skrugs_ramp"  ## the ramp every course's `ramps` are (unless the course names another)
const FAR_STRETCH := 1.2              ## the map stretched more than this: pads measured on the ground
const LINE_STEP := 25.0               ## m of ground between racing-line points
const START_LEAD := 15.0              ## m past the start line racers first aim at (they cross it square)
const WORLDS := "res://content/core/worlds/"
const PLANETS := "res://content/core/planets/"

var demo                              ## town_demo.gd (the player), may be null (tests)
var ground: WorldGround
var course: Dictionary = {}
var id := ""
var gates: Array = []                 ## RaceLaps gates: { id, pos, fwd, right, up, half }
var line: Array = []                  ## the racing line, world points on the ground
var center := Vector3.ZERO
var radius := 0.0
var built := false                    ## gates and markers drawn
var flashes := 0                      ## gate flashes started (tests, traces)

var _gate_roots: Array = []           ## one Node3D per gate (while built)
var _gate_parts: Array = []           ## per gate: { lamps: Array, strip: MeshInstance3D }
var _flash: Dictionary = {}           ## gate index -> { t, you }
var record_label: Label3D             ## issue #618: your best lap here, on the start line's antenna
var ramps: Array = []                 ## WorldGround boxes of the course's ramps (Skrugs's ramp, placed on the line)
var _ramp_root: Node3D                ## their look and walking colliders (while built)
var _check := 0.0
var _tracks: Array = []               ## issue #853: race_tracks(), worked out once
var _suggested: Array = []            ## suggested_line(), worked out once
var _rooms: Array = []                ## per track, per point: m its centre may move sideways and keep clear (track_room)
static var _look: Dictionary = {}
static var _mats: Dictionary = {}
static var _radius: Dictionary = {}   ## world id -> its ball's radius (0: a flat world)


# ------------------------------------------------------------------ data

## Every course file's id.
static func ids() -> Array:
	var out: Array = []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for f in d.get_files():
		var name := f.trim_suffix(".remap")
		if name.ends_with(".json"):
			out.append(name.trim_suffix(".json"))
	out.sort()
	return out


## A course file, with its racing line built from its gates (gate_line).
static func load_course(course_id: String) -> Dictionary:
	var f := FileAccess.open(DIR + course_id + ".json", FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f != null else null
	if not d is Dictionary:
		return {}
	# Issue #882: a gate may be placed by [latitude, longitude] (`ll`) on a
	# generated ball, like its mountains; its `at` is worked out here.
	var r := sphere_radius(str(d.get("world", "")))
	for g in d.get("gates", []):
		if g.has("ll") and not g.has("at") and r > 0.0:
			var q: Vector2 = _ball_map(ll_dir(float(g.ll[0]), float(g.ll[1])), r)
			g["at"] = [q.x, q.y]
	d["line"] = gate_line(d)
	return d


## PlanetSphere.map_from_lat_lon's direction for latitude and longitude (degrees).
static func ll_dir(lat: float, lon: float) -> Vector3:
	var la := deg_to_rad(lat)
	var lo := deg_to_rad(lon)
	return Vector3(cos(la) * sin(lo), sin(la), -cos(la) * cos(lo))


## The racing line of course `c`: straight legs from gate to gate round the loop
## (the last back to the start line), a point every LINE_STEP m of ground and
## every gate one of them, plateau x,z ([[x, z], ...]). Straight along the ground
## of the course's world (a great circle on the ball), straight on the map on a
## flat world.
static func gate_line(c: Dictionary) -> Array:
	var pts: Array = []
	for g in c.get("gates", []):
		pts.append(Vector2(float(g.at[0]), float(g.at[1])))
	var r := sphere_radius(str(c.get("world", "")))
	var out: Array = []
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		var n := maxi(1, int(ceil(ground_dist(a, b, r) / LINE_STEP)))
		for k in n:
			var q := ground_lerp(a, b, float(k) / float(n), r)
			out.append([q.x, q.y])
	return out


## A course tunnel's centre line (DesertLandforms course_mountains): the course's
## straight legs through the gates `ids` in that order, carried straight on run_m
## [before, after] metres of ground past the first and the last, a point every
## 20 m of ground ([[x, z], ...] plateau x,z).
static func tunnel_path(course_id: String, ids: Array, run_m: Array) -> Array:
	var c := load_course(course_id)
	var r := sphere_radius(str(c.get("world", "")))
	var pts: Array = []
	for want in ids:
		for g in c.get("gates", []):
			if str(g.get("id", "")) == str(want):
				pts.append(Vector2(float(g.at[0]), float(g.at[1])))
	if pts.size() < 2:
		return []
	var ends := [ground_lerp(pts[0], pts[1], -float(run_m[0]) / maxf(ground_dist(pts[0], pts[1], r), 0.01), r),
		ground_lerp(pts[-2], pts[-1], 1.0 + float(run_m[1]) / maxf(ground_dist(pts[-2], pts[-1], r), 0.01), r)]
	var chain: Array = [ends[0]] + pts + [ends[1]]
	var out: Array = []
	for i in chain.size() - 1:
		var a: Vector2 = chain[i]
		var b: Vector2 = chain[i + 1]
		var n := maxi(1, int(ceil(ground_dist(a, b, r) / 20.0)))
		for k in n:
			var q := ground_lerp(a, b, float(k) / float(n), r)
			out.append([q.x, q.y])
	var last: Vector2 = chain[-1]
	out.append([last.x, last.y])
	return out


## The radius of world `world_id`'s ball (its terrain's sphere_radius), 0 for a
## flat world or none.
static func sphere_radius(world_id: String) -> float:
	if not _radius.has(world_id):
		var r := 0.0
		var f := FileAccess.open(WORLDS + world_id + ".json", FileAccess.READ) if world_id != "" else null
		var d = JSON.parse_string(f.get_as_text()) if f != null else null
		if d is Dictionary:
			r = float(d.get("terrain", {}).get("sphere_radius", 0.0))
		elif world_id != "":
			# Issue #882: a generated planet's world has no world file; its id is
			# the planet's, and the planet file has the ball's radius.
			var pf := FileAccess.open(PLANETS + world_id + ".json", FileAccess.READ)
			var pd = JSON.parse_string(pf.get_as_text()) if pf != null else null
			if pd is Dictionary:
				r = float(pd.get("sphere_radius", 0.0))
		_radius[world_id] = r
	return float(_radius[world_id])


## Metres of ground between plateau points a and b on a ball of radius r (the
## map distance when r is 0).
static func ground_dist(a: Vector2, b: Vector2, r: float) -> float:
	if r <= 0.0:
		return a.distance_to(b)
	return _ball_dir(a, r).angle_to(_ball_dir(b, r)) * r


## The point `t` of the way from a to b straight along the ground (a great circle
## on a ball of radius r, the map's straight line when r is 0); t may run past
## either end.
static func ground_lerp(a: Vector2, b: Vector2, t: float, r: float) -> Vector2:
	if r <= 0.0:
		return a.lerp(b, t)
	var da := _ball_dir(a, r)
	var db := _ball_dir(b, r)
	var ang := da.angle_to(db)
	if ang < 1.0e-9:
		return a
	return _ball_map(da.rotated(da.cross(db).normalized(), ang * t), r)


## PlanetSphere.map_dir and dir_map for a ball of radius r (no sphere needed:
## the course files are read before any planet is built).
static func _ball_dir(m: Vector2, r: float) -> Vector3:
	var d := m.length()
	if d < 0.0001:
		return Vector3.UP
	var th := d / r
	var s := sin(th) / d
	return Vector3(m.x * s, cos(th), m.y * s)


static func _ball_map(dir: Vector3, r: float) -> Vector2:
	var h := Vector2(dir.x, dir.z)
	var hl := h.length()
	if hl < 0.0000001:
		return Vector2.ZERO if dir.y > 0.0 else Vector2(PI * r, 0.0)
	return h / hl * atan2(hl, dir.y) * r


## The courses on a world (its "world" id: port_desert).
static func courses_for(world_id: String) -> Array:
	var out: Array = []
	for cid in ids():
		var c := load_course(cid)
		if str(c.get("world", "")) == world_id:
			out.append(c)
	return out


## Where the desert's boulders must keep off: along every racing line and round
## every gate of the world's courses ([Vector2 centre, radius], plateau x,z: the
## DesertLandforms clear circles).
static func clear_circles(world_id: String) -> Array:
	var out: Array = []
	for c in courses_for(world_id):
		var r := float(c.get("clear_m", 14.0))
		for p in c.get("line", []):
			out.append([Vector2(float(p[0]), float(p[1])), r])
		for g in c.get("gates", []):
			out.append([Vector2(float(g.at[0]), float(g.at[1])), float(c.get("gate_width", 26.0)) * 0.5 + r])
	return out


## Level ground under every gate of the world's courses (PlanetSphere flat
## sites, like an outpost's pad), and under the start line's grid behind it, so
## the masts stand at one height and the beam runs flat between them. The pad is
## the plane square to "up" there through the mean height of the sand across the
## gate before levelling. The gates themselves go on the flattest stretch of
## their line (the course files; test_race_course checks the sand there is
## nearly level already), so a pad only takes out the last ripples and never
## cuts a notch through a dune. `pad`: { margin_m round the antennas, blend_m
## out to the open sand }. Call before the sphere has flat sites of its own.
static func flat_sites(world_id: String, sp: PlanetSphere) -> Array:
	var sites: Array = floor_sites(world_id, sp)
	if sp == null:
		return sites
	for c in courses_for(world_id):
		var pad: Dictionary = c.get("pad", {})
		var margin := float(pad.get("margin_m", 3.0))
		var blend := float(pad.get("blend_m", 18.0))
		var half := float(c.get("gate_width", 26.0)) * 0.5 + margin
		var line2: Array = []
		for p in c.get("line", []):
			line2.append(Vector2(float(p[0]), float(p[1])))
		var gcfg: Dictionary = c.get("grid", {})
		var rows := int(ceil(float(gcfg.get("slots", 4)) / 2.0))
		var grid_back := float(gcfg.get("back_m", 10.0)) + float(rows - 1) * float(gcfg.get("row_m", 9.0)) + 4.0
		var gi := 0
		for g in c.get("gates", []):
			var at := Vector2(float(g.at[0]), float(g.at[1]))
			if sp.map_stretch(at) > FAR_STRETCH:
				var back_f := margin + (grid_back if gi == 0 else 6.0)
				sites.append(_framed_pad(sp, line2, at, half, back_f, margin + 6.0, blend))
				gi += 1
				continue
			var fwd := _line_dir2(line2, at)
			var right := Vector2(-fwd.y, fwd.x)
			var back := margin + (grid_back if gi == 0 else 6.0)   # the start pad reaches back over the grid
			var ahead := margin + 6.0
			# The footprint (across x along), its box on the map, and the mean sand under it.
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			var sum := 0.0
			var n := 0
			for i in 5:
				for j in 5:
					var q := at + right * lerpf(-half, half, i / 4.0) + fwd * lerpf(-back, ahead, j / 4.0)
					lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
					hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
					sum += sp.elevation(sp.map_dir(q.x, q.y))
					n += 1
			var y := sum / float(n)
			var mid := sp.center + sp.map_dir(at.x, at.y) * (sp.radius + y)
			sites.append({ "rect": Rect2(lo, hi - lo), "y": y, "plane_c": mid, "plane_u": sp.up_at(mid), "blend": blend })
			gi += 1
		# A row of ramps: level sand under it and its run-up, like a gate's.
		var rs := ramp_size(c)
		for rp in c.get("ramps", []):
			var at := Vector2(float(rp.at[0]), float(rp.at[1]))
			var wide := 0.0
			for a in rp.get("across", [0.0]):
				wide = maxf(wide, absf(float(a)))
			var ahead := rs.z * 0.5 + margin + 4.0
			sites.append(_framed_pad(sp, line2, at, wide + rs.x * 0.5 + margin, ahead + 12.0, ahead, blend))
	return sites


## Optional `floors`: wide level ground a course is laid out on (a dry wash, a
## start straight), each { at: [x, z] map, toward: [x, z] map (its long side
## points that way), half: [across, along] m, blend_m }, measured on the ground,
## at the mean height of the sand across it. Out on the ball "up" is the ball's
## own, so a floor keeps one height above the ball (a plane hundreds of metres
## across would tilt against the curve at its ends). Its gates and ramps stand on it.
static func floor_sites(world_id: String, sp: PlanetSphere) -> Array:
	var sites: Array = []
	if sp == null:
		return sites
	for c in courses_for(world_id):
		for fl in c.get("floors", []):
			var at := sp.center + sp.map_dir(float(fl.at[0]), float(fl.at[1])) * sp.radius
			var to := sp.center + sp.map_dir(float(fl.toward[0]), float(fl.toward[1])) * sp.radius
			var up := (at - sp.center).normalized()
			var along := to - at
			along = (along - up * along.dot(up)).normalized()
			var across := along.cross(up).normalized()
			var half := Vector2(float(fl.half[0]), float(fl.half[1]))
			var sum := 0.0
			for i in 7:
				for j in 7:
					var q := at + across * lerpf(-half.x, half.x, i / 6.0) + along * lerpf(-half.y, half.y, j / 6.0)
					sum += sp.elevation((q - sp.center).normalized())
			sites.append(sp.framed_site(at, across, half, float(fl.get("blend_m", 40.0)), { "y": sum / 49.0 }))
	return sites


## The way the line runs past map `at`, on the ground (world, unit), and its world point.
static func _ground_dir(sp: PlanetSphere, line2: Array, at: Vector2) -> Array:
	var best := 0
	for i in line2.size():
		if (line2[i] as Vector2).distance_squared_to(at) < (line2[best] as Vector2).distance_squared_to(at):
			best = i
	var a: Vector2 = line2[(best - 1 + line2.size()) % line2.size()]
	var b: Vector2 = line2[(best + 1) % line2.size()]
	var c := sp.map_dir(at.x, at.y)
	var f := sp.map_dir(b.x, b.y) - sp.map_dir(a.x, a.y)
	return [(f - c * f.dot(c)).normalized(), sp.center + c * sp.radius]


## A pad measured on the ground across the line at map `at`: `half` either side,
## `back` behind and `ahead` past, the plane through the mean sand across it.
static func _framed_pad(sp: PlanetSphere, line2: Array, at: Vector2, half: float, back: float, ahead: float, blend: float) -> Dictionary:
	var gd := _ground_dir(sp, line2, at)
	var fwd: Vector3 = gd[0]
	var base: Vector3 = gd[1]
	var up := (base - sp.center).normalized()
	var right := fwd.cross(up).normalized()
	var mid_off := (ahead - back) * 0.5
	var sum := 0.0
	for i in 5:
		for j in 5:
			var q := base + right * lerpf(-half, half, i / 4.0) + fwd * lerpf(-back, ahead, j / 4.0)
			sum += sp.elevation((q - sp.center).normalized())
	var y := sum / 25.0
	var centre := base + fwd * mid_off
	var mid := sp.center + (centre - sp.center).normalized() * (sp.radius + y)
	return sp.framed_site(centre, right, Vector2(half, (ahead + back) * 0.5), blend,
		{ "y": y, "plane_c": mid, "plane_u": sp.up_at(mid) })


## The ramp's box (the location's "ramp" building): its size, x across, z along.
static func ramp_size(c: Dictionary) -> Vector3:
	var loc := _ramp_loc(c)
	for b in loc.get("buildings", []):
		if str(b.get("rise", "")) != "":
			return WorldGround._v3(b.get("size", [6, 2.4, 10]))
	return Vector3(6, 2.4, 10)


static func _ramp_loc(c: Dictionary) -> Dictionary:
	var lid := str(c.get("ramp_location", RAMP_LOCATION))
	var f := FileAccess.open("res://content/core/locations/%s.json" % lid, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f != null else null
	return d if d is Dictionary else {}


## The way a plateau racing line runs past `at` (unit; see _line_dir).
static func _line_dir2(line2: Array, at: Vector2) -> Vector2:
	if line2.size() < 2:
		return Vector2(0, -1)
	var best := 0
	for i in line2.size():
		if (line2[i] as Vector2).distance_squared_to(at) < (line2[best] as Vector2).distance_squared_to(at):
			best = i
	var a: Vector2 = line2[(best - 1 + line2.size()) % line2.size()]
	var b: Vector2 = line2[(best + 1) % line2.size()]
	return (b - a).normalized()


static func look() -> Dictionary:
	if _look.is_empty():
		var f := FileAccess.open(LOOK_PATH, FileAccess.READ)
		var d = JSON.parse_string(f.get_as_text()) if f != null else null
		_look = d if d is Dictionary else {}
	return _look


# ------------------------------------------------------------------ setup

func setup(town_demo, world_ground: WorldGround, course_data: Dictionary) -> void:
	demo = town_demo
	ground = world_ground
	course = course_data.duplicate()
	course["line"] = gate_line(course)          # the legs between the gates, whatever the data said
	id = str(course.get("id", "course"))
	name = "RaceCourse_" + id
	_place()


## World points, gates and the masts' colliders (no drawing yet).
func _place() -> void:
	line.clear()
	for p in course.get("line", []):
		line.append(to_world(float(p[0]), float(p[1])))
	center = Vector3.ZERO
	for p in line:
		center += p
	if not line.is_empty():
		center /= float(line.size())
	radius = 0.0
	for p in line:
		radius = maxf(radius, p.distance_to(center))
	gates.clear()
	var half := float(course.get("gate_width", 26.0)) * 0.5
	for g in course.get("gates", []):
		var pos := to_world(float(g.at[0]), float(g.at[1]))
		var up := _up(pos)
		var fwd := _flat(_line_dir(pos), up).normalized()
		var right := fwd.cross(up).normalized()
		gates.append({ "id": str(g.get("id", "")), "pos": pos, "fwd": fwd, "right": right, "up": up, "half": half })
	_add_masts()
	_add_ramps()


## Each of the course's ramps: Skrugs's ramp location's sloped box, in a frame on
## the sand at its spot, rising the way the line runs (ground to WorldGround, like
## any ramp landmark's: speeders ride up it and fly off the top).
func _add_ramps() -> void:
	ramps.clear()
	if ground == null or course.get("ramps", []).is_empty():
		return
	var loc := _ramp_loc(course)
	var k := 0
	for rp in course.get("ramps", []):
		var at := to_world(float(rp.at[0]), float(rp.at[1]))
		var up := _up(at)
		var fwd := _flat(_line_dir(at), up).normalized()
		var right := fwd.cross(up).normalized()
		for a in rp.get("across", [0.0]):
			var base := to_world_near(at + right * float(a))
			# The location's -z is the way up: the line's way here.
			var xf := Transform3D(Basis(right, up, -fwd), base)
			for b in WorldGround.pieces(loc):
				var s := WorldGround._v3(b.get("size", [4, 4, 4]))
				var c := WorldGround._v3(b.get("position", [0, 0, 0]))
				var box_id := "race_%s_ramp_%d/%s" % [id, k, str(b.get("id", ""))]
				ground.add_box(box_id, "solid", Vector3(c.x - s.x * 0.5, c.y, c.z - s.z * 0.5),
					Vector3(c.x + s.x * 0.5, c.y + s.y, c.z + s.z * 0.5), str(b.get("rise", "")), false, xf)
				ramps.append(ground.boxes[-1])
			k += 1
	if ground.has_method("invalidate_index"):
		ground.invalidate_index()


## A plateau x,z on the ground (on the ball, the sphere's surface there).
func to_world(x: float, z: float) -> Vector3:
	if ground != null:
		var sp := ground.sphere()
		if sp != null:
			return sp.surface_at(x, z)
		if ground.terrain != null:
			return Vector3(x, ground.terrain.height_at(x, z), z)
	return Vector3(x, 0.0, z)


func _up(at: Vector3) -> Vector3:
	return ground.up_at(at) if ground != null and ground.sphere() != null else Vector3.UP


func _flat(v: Vector3, up: Vector3) -> Vector3:
	return v - up * v.dot(up)


## The way the racing line runs past `at`: from the line point before the nearest
## one to the point after it.
func _line_dir(at: Vector3) -> Vector3:
	if line.size() < 2:
		return Vector3.FORWARD
	var best := 0
	var best_d := INF
	for i in line.size():
		var d: float = (line[i] as Vector3).distance_squared_to(at)
		if d < best_d:
			best_d = d
			best = i
	var a: Vector3 = line[(best - 1 + line.size()) % line.size()]
	var b: Vector3 = line[(best + 1) % line.size()]
	return b - a


## Each antenna's mast is a column speeders and ships bump (WorldGround.hit).
func _add_masts() -> void:
	if ground == null:
		return
	var h := float(course.get("antenna_height", 7.0)) + 0.7
	for gi in gates.size():
		var g: Dictionary = gates[gi]
		for side: float in [-1.0, 1.0]:
			var at: Vector3 = (g.pos as Vector3) + (g.right as Vector3) * side * float(g.half)
			at = to_world_near(at)
			var col := { "id": "race_%s_%s_%s" % [id, g.id, "l" if side < 0.0 else "r"], "kind": "race_mast",
				"center": at, "radius": 0.8, "top": at.y + h }
			if ground.sphere() != null:
				col["up"] = _up(at)
				col["h"] = h
			ground.columns.append(col)


## `p` set down on the sand right under it (the terrain itself, not the tops of
## columns or boxes: a mast's own column must not lift it).
func to_world_near(p: Vector3) -> Vector3:
	if ground != null:
		var sp := ground.sphere()
		if sp != null:
			var dir := (p - sp.center).normalized()
			return sp.center + dir * (sp.radius + sp.elevation(dir))
		if ground.terrain != null:
			return Vector3(p.x, ground.terrain.height_at(p.x, p.z), p.z)
	return Vector3(p.x, 0.0, p.z)


# ------------------------------------------------------------------ the race's questions

## How an NPC racer drives a lap (world points): straight at each gate in turn,
## first a point just past the start line (so off the grid it crosses the line
## square), last the start line itself. The same legs as the racing line.
func race_route() -> Array:
	var out: Array = []
	if gates.is_empty():
		return out
	var g0: Dictionary = gates[0]
	out.append(to_world_near((g0.pos as Vector3) + (g0.fwd as Vector3) * START_LEAD))
	for i in range(1, gates.size()):
		out.append(gates[i].pos)
	out.append(g0.pos)
	return out


## The suggested line (the rival's card and the minimap draw it): a smooth loop
## through every gate, round turns instead of the straight legs. Each gate's
## point may slide across the gate (up to suggest_slide of its half width) toward
## its neighbours, so it straightens through the gate like a driver would and
## still goes through it; then a centripetal Catmull-Rom curve through those
## points, a point every SUGGEST_STEP m, set down on the sand. Worked out once.
## Only a picture: the racers still drive race_tracks.
const SUGGEST_STEP := 10.0
const SUGGEST_SLIDE := 0.6
func suggested_line() -> Array:
	if not _suggested.is_empty() or gates.size() < 3:
		return _suggested
	var n := gates.size()
	var pts: Array = []
	for g in gates:
		pts.append(g.pos)
	for _it in 24:
		for i in n:
			var g: Dictionary = gates[i]
			var mid: Vector3 = ((pts[(i - 1 + n) % n] as Vector3) + (pts[(i + 1) % n] as Vector3)) * 0.5
			var lim := float(g.half) * SUGGEST_SLIDE
			var off := clampf((mid - (g.pos as Vector3)).dot(g.right), -lim, lim)
			pts[i] = (g.pos as Vector3) + (g.right as Vector3) * off
	for i in n:
		var p0: Vector3 = pts[(i - 1 + n) % n]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[(i + 1) % n]
		var p3: Vector3 = pts[(i + 2) % n]
		var steps := maxi(2, int(ceil(p1.distance_to(p2) / SUGGEST_STEP)))
		for k in steps:
			_suggested.append(to_world_near(catmull(p0, p1, p2, p3, float(k) / float(steps))))
	return _suggested


## Centripetal Catmull-Rom between p1 and p2 (t 0..1): no loops or overshoot where
## a short leg meets a long one.
static func catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t1 := maxf(pow(p0.distance_to(p1), 0.5), 0.01)
	var t2 := t1 + maxf(pow(p1.distance_to(p2), 0.5), 0.01)
	var t3 := t2 + maxf(pow(p2.distance_to(p3), 0.5), 0.01)
	var u := lerpf(t1, t2, t)
	var a1 := p0 * ((t1 - u) / t1) + p1 * (u / t1)
	var a2 := p1 * ((t2 - u) / (t2 - t1)) + p2 * ((u - t1) / (t2 - t1))
	var a3 := p2 * ((t3 - u) / (t3 - t2)) + p3 * ((u - t2) / (t3 - t2))
	var b1 := a1 * ((t2 - u) / t2) + a2 * (u / t2)
	var b2 := a2 * ((t3 - u) / (t3 - t1)) + a3 * ((u - t1) / (t3 - t1))
	return b1 * ((t2 - u) / (t2 - t1)) + b2 * ((u - t1) / (t2 - t1))


## What stands round the course for its map (the rival's card): boulders and
## rock columns (mesas, spires) within `margin` m of the course's edge, and the
## ramps on the line. Each { pos, r } (r in m); ramps { pos, fwd }.
func features(margin: float) -> Dictionary:
	var out := { "boulders": [], "columns": [], "ramps": [] }
	if ground == null:
		return out
	var reach := radius + margin
	for b in ground.boulders:
		var at: Vector3 = b.center
		if at.distance_to(center) <= reach:
			out.boulders.append({ "pos": at, "r": float(b.radius) * WorldGround.RAMP_SPREAD })
	for c in ground.columns:
		if str(c.get("kind", "")) == "race_mast" or str(c.get("id", "")).begins_with("race_"):
			continue
		var at: Vector3 = c.center
		if at.distance_to(center) <= reach + float(c.radius):
			out.columns.append({ "pos": at, "r": float(c.radius) })
	for rp in course.get("ramps", []):
		var at := to_world(float(rp.at[0]), float(rp.at[1]))
		var fwd := _flat(_line_dir(at), _up(at)).normalized()
		for a in rp.get("across", [0.0]):
			out.ramps.append({ "pos": at + fwd.cross(_up(at)).normalized() * float(a), "fwd": fwd })
	return out


## Issue #853: the tracks NPC racers drive (world points, one list per lane):
## each runs every leg and through every gate, weaving round whatever
## WorldGround.hit finds on the course (boulders, spires, masts, tunnel walls), as
## near its lane as the rocks allow. Worked out once from the ground as it is and
## kept. Settings: rules.json `tracks`, a course file's `tracks` over them. A
## racer picks one at random (RaceCrew.go); SpeederBrain.follow_track drives it.
##
## How: the line is cut into samples step_m apart; at each, every offset from
## -reach_m to +reach_m (every offset_step_m) is tested clear at body_m + clear_m,
## else at body_m (tight), else blocked. Each lane is then the cheapest path
## through that grid (Viterbi): blocked costs most, tight some, then distance from
## the lane; the offset may move at most shift_m per step, so the track stays
## drivable. Where nothing is clear it holds to the lane and takes the least rock.
func race_tracks() -> Array:
	if not _tracks.is_empty() or line.size() < 3:
		return _tracks
	var cfg := tracks_cfg()
	var step := maxf(float(cfg.get("step_m", 5.0)), 1.0)
	var reach := float(cfg.get("reach_m", 9.0))
	var ostep := maxf(float(cfg.get("offset_step_m", 1.0)), 0.25)
	var body := float(cfg.get("body_m", 1.6))
	var r_full := body + float(cfg.get("clear_m", 1.0))
	var hover := float(cfg.get("hover_m", 1.05))
	var max_jump := maxi(1, int(round(float(cfg.get("shift_m", 1.0)) / ostep)))
	var n_off := int(round(reach / ostep)) * 2 + 1
	var offs: Array[float] = []
	for k in n_off:
		offs.append(-reach + k * ostep)
	# Samples: [pos on the sand, right, up], step_m apart along each leg, every
	# line point (so every gate) one of them.
	var samples: Array = []
	for i in line.size():
		var a: Vector3 = line[i]
		var b: Vector3 = line[(i + 1) % line.size()]
		var up := _up(a)
		var right := _flat(b - a, up).normalized().cross(up).normalized()
		var n := maxi(1, int(ceil(a.distance_to(b) / step)))
		for k in n:
			var p := a if k == 0 else to_world_near(a.lerp(b, float(k) / float(n)))
			samples.append([p, right, _up(p)])
	# Cost of each offset at each sample: 0 clear, TIGHT clear only at body_m,
	# BLOCKED neither. One wide test first: most of a course is open sand.
	var cost: Array = []
	for s in samples:
		var row := PackedFloat32Array()
		row.resize(n_off)
		var p: Vector3 = (s[0] as Vector3) + (s[2] as Vector3) * hover
		if ground != null and ground.hit(p, reach + r_full) != "":
			for k in n_off:
				var q := p + (s[1] as Vector3) * offs[k]
				if ground.hit(q, r_full) == "":
					row[k] = 0.0
				elif ground.hit(q, body) == "":
					row[k] = TRACK_TIGHT
				else:
					row[k] = TRACK_BLOCKED
		cost.append(row)
	# Room (m free to either side) at every offset, and a cost for running short of
	# want_room_m: a lane drifts to the middle of a gap when it can.
	var want_room := float(cfg.get("want_room_m", 4.0))
	var room_cost := float(cfg.get("room_cost", 3.0))
	var rooms: Array = []
	for i in samples.size():
		var row: PackedFloat32Array = cost[i]
		var rr := _rooms_of(row, ostep, reach + r_full)
		rooms.append(rr)
		for k in n_off:
			if row[k] < TRACK_TIGHT:
				row[k] += maxf(0.0, want_room - rr[k]) * room_cost
		cost[i] = row
	for lane in cfg.get("lanes_m", [-3.0, 0.0, 3.0]):
		var picks := _track_path(samples, cost, offs, float(lane), max_jump)
		var pts: Array = []
		var room := PackedFloat32Array()
		for i in samples.size():
			var smp: Array = samples[i]
			pts.append(to_world_near((smp[0] as Vector3) + (smp[1] as Vector3) * offs[picks[i]]))
			room.append((rooms[i] as PackedFloat32Array)[picks[i]])
		_tracks.append(pts)
		_rooms.append(room)
	return _tracks


## Track `t`'s room (race_tracks): per point, how far its centre may move to either
## side and keep clear_m round the widest racer (open sand: reach_m and more). The
## racers cut corners and straighten weaves only as far as this lets them.
func track_room(t: int) -> PackedFloat32Array:
	race_tracks()
	return _rooms[t] if t >= 0 and t < _rooms.size() else PackedFloat32Array()


## Per offset in a cost row: m to the nearest offset that is not clear, to either
## side, whichever is nearer (`open` where there is none on a side).
static func _rooms_of(row: PackedFloat32Array, step: float, open: float) -> PackedFloat32Array:
	var n := row.size()
	var left := PackedFloat32Array()
	left.resize(n)
	var out := PackedFloat32Array()
	out.resize(n)
	var last := -1
	for k in n:
		if row[k] >= TRACK_TIGHT:
			last = k
		left[k] = open if last < 0 else (k - last - 1) * step
	last = -1
	for k in range(n - 1, -1, -1):
		if row[k] >= TRACK_TIGHT:
			last = k
		out[k] = minf(left[k], open if last < 0 else (last - k - 1) * step)
	return out


const TRACK_TIGHT := 40.0
const TRACK_BLOCKED := 10000.0
const TRACK_WEAVE := 0.5             ## cost per offset step moved (no needless weaving)


## The cheapest path through the offsets for one lane (see race_tracks): the
## offset index picked at each sample.
func _track_path(samples: Array, cost: Array, offs: Array[float], lane: float, max_jump: int) -> PackedInt32Array:
	var n_off := offs.size()
	var ns := samples.size()
	var back: Array = []                       # per sample: the best previous offset index
	var acc := PackedFloat32Array()
	acc.resize(n_off)
	for k in n_off:
		acc[k] = (cost[0] as PackedFloat32Array)[k] + absf(offs[k] - lane)
	back.append(PackedInt32Array())
	for i in range(1, ns):
		var row: PackedFloat32Array = cost[i]
		var nxt := PackedFloat32Array()
		nxt.resize(n_off)
		var from := PackedInt32Array()
		from.resize(n_off)
		for k in n_off:
			var best := INF
			var best_j := k
			for j in range(maxi(0, k - max_jump), mini(n_off, k + max_jump + 1)):
				var c := acc[j] + absi(k - j) * TRACK_WEAVE
				if c < best:
					best = c
					best_j = j
			nxt[k] = best + row[k] + absf(offs[k] - lane)
			from[k] = best_j
		acc = nxt
		back.append(from)
	var k_end := 0
	for k in n_off:
		if acc[k] < acc[k_end]:
			k_end = k
	var picks := PackedInt32Array()
	picks.resize(ns)
	picks[ns - 1] = k_end
	for i in range(ns - 1, 0, -1):
		picks[i - 1] = (back[i] as PackedInt32Array)[picks[i]]
	return picks


## rules.json `tracks`, with the course file's `tracks` over it.
func tracks_cfg() -> Dictionary:
	var out: Dictionary = (RaceCrew.rules().get("tracks", {}) as Dictionary).duplicate()
	out.merge(course.get("tracks", {}), true)
	return out


## A fresh lap counter for a race on this course.
func new_laps() -> RaceLaps:
	return RaceLaps.new(gates, int(course.get("laps", 2)))


func laps_total() -> int:
	return int(course.get("laps", 2))


func label() -> String:
	return str(course.get("label", id))


func gate_pos(i: int) -> Vector3:
	return gates[i].pos if i >= 0 and i < gates.size() else Vector3.INF


## Grid slot `i` (0 is the front left): { pos, yaw } (HoverModel yaw, facing the
## way through the line).
func grid_slot(i: int) -> Dictionary:
	if gates.is_empty():
		return {}
	var gcfg: Dictionary = course.get("grid", {})
	var g: Dictionary = gates[0]
	var row := i / 2
	var side := -1.0 if i % 2 == 0 else 1.0
	var p: Vector3 = (g.pos as Vector3) - (g.fwd as Vector3) * (float(gcfg.get("back_m", 10.0)) + row * float(gcfg.get("row_m", 9.0))) \
		+ (g.right as Vector3) * side * float(gcfg.get("side_m", 4.5))
	return { "pos": to_world_near(p), "yaw": yaw_of(g.fwd, g.up) }


func grid_slots() -> int:
	return int(course.get("grid", {}).get("slots", 4))


## HoverModel's yaw for heading `f` on ground whose up is `up`.
static func yaw_of(f: Vector3, up: Vector3) -> float:
	var local := PlanetSphere.tilt_to(up).inverse() * f
	return atan2(-local.x, -local.z)


## A racer moved from `from` to `to`: what they crossed (RaceLaps events), and
## the gates they went through flash (green for the player).
func step_racer(laps: RaceLaps, key, from: Vector3, to: Vector3, is_player: bool = false) -> Array:
	var ev := laps.step(key, from, to)
	for e in ev:
		if str(e.type) == "pass":
			flash(int(e.gate), is_player)
	return ev


# ------------------------------------------------------------------ flashing

## Gate `i` lights up: `you` green, anyone else bright, then fades back to rest.
func flash(i: int, you: bool = false) -> void:
	if i < 0 or i >= gates.size():
		return
	flashes += 1
	_flash[i] = { "t": 0.0, "you": you }
	_paint(i, "you" if you else "pass", "flash_energy")


## What gate `i` shows now: "rest", "pass", "you" (tests).
func gate_state(i: int) -> String:
	if not _flash.has(i):
		return "rest"
	return "you" if bool(_flash[i].you) else "pass"


func _process(dt: float) -> void:
	_check -= dt
	if _check <= 0.0:
		_check = CHECK_S
		_check_draw()
	if _flash.is_empty():
		return
	var lk := look()
	for i in _flash.keys():
		var f: Dictionary = _flash[i]
		var was := float(f.t)
		f.t = was + dt
		var mid := float(lk.get("mid_s", 0.3))
		if was < mid and float(f.t) >= mid:
			_paint(i, "you" if bool(f.you) else "pass", "mid_energy")
		if float(f.t) >= float(lk.get("flash_s", 1.0)):
			_flash.erase(i)
			_paint(i, "start" if i == 0 else "checkpoint", "rest_energy")


func _paint(i: int, colour: String, energy: String) -> void:
	if not built or i >= _gate_parts.size():
		return
	var parts: Dictionary = _gate_parts[i]
	var lamp := _mat(colour, energy, false)
	for l: MeshInstance3D in parts.lamps:
		l.material_override = lamp
	var strip := _mat(colour, energy, true)
	for st: MeshInstance3D in parts.strips:
		st.material_override = strip


## One material per colour, step and kind for every gate in the world.
static func _mat(colour: String, energy: String, strip: bool) -> StandardMaterial3D:
	var key := "%s/%s/%s" % [colour, energy, strip]
	if _mats.has(key):
		return _mats[key]
	var lk := look()
	var c := Color(str(lk.get(colour, "#ffffff")))
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = float(lk.get(energy, 2.0))
	if strip:
		# Solid glow: a see-through strip vanished into the red sand at dusk. You
		# still drive straight through it (it has no collider).
		m.albedo_color = c.lightened(0.15)
		m.emission_energy_multiplier = float(lk.get(energy, 2.0)) * float(lk.get("strip_glow", 1.4))
	_mats[key] = m
	return m


static func _plain(colour: String) -> StandardMaterial3D:
	var key := "plain/" + colour
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(str(look().get(colour, "#555555")))
		m.roughness = 0.6
		m.metallic = 0.4 if colour == "steel" else 0.0
		_mats[key] = m
	return _mats[key]


# ------------------------------------------------------------------ drawing

## Built while the player is near the course, dropped once well past it.
func _check_draw() -> void:
	var p := _viewer()
	if p == Vector3.INF:
		return
	var d := p.distance_to(center) - radius
	var draw := float(course.get("draw_m", 1500.0))
	if not built and d < draw:
		build_gates()
	elif built and d > draw + 200.0:
		drop_gates()


func _viewer() -> Vector3:
	if demo != null and "_player" in demo and demo._player != null and is_instance_valid(demo._player):
		return (demo._player as Node3D).global_position
	return Vector3.INF


func build_gates() -> void:
	if built:
		return
	built = true
	var lk := look()
	var h := float(course.get("antenna_height", 7.0))
	for gi in gates.size():
		var g: Dictionary = gates[gi]
		var root := Node3D.new()
		root.name = "Gate_" + str(g.id)
		add_child(root)
		var up: Vector3 = g.up
		var right: Vector3 = g.right
		var fwd := up.cross(right).normalized()
		root.global_transform = Transform3D(Basis(right, up, -fwd), g.pos)
		var rest := "start" if gi == 0 else "checkpoint"
		var mats := { "steel": _plain("steel"), "dark": _plain("dark"), "trim": _plain("trim"),
			"glow": _mat(rest, "rest_energy", false), "beacon": _mat(rest, "rest_energy", false) }
		var lamps: Array = []
		for side: float in [-1.0, 1.0]:
			var x := side * float(g.half)
			lamps.append_array(RelayAntenna.build(root, h, "narrow", mats, Vector3(x, _sand_y(g, x), 0.0), false))
		var strips: Array = _strip(root, g, _mat(rest, "rest_energy", true))
		_gate_roots.append(root)
		_gate_parts.append({ "lamps": lamps, "strips": strips })
	for i in _flash:
		_paint(i, "you" if bool(_flash[i].you) else "pass", "flash_energy")
	_build_record()
	_build_ramps()


## The ramps' look and walking colliders: SpeederPost's, for the very boxes.
func _build_ramps() -> void:
	if ramps.is_empty():
		return
	_ramp_root = Node3D.new()
	_ramp_root.name = "Ramps"
	add_child(_ramp_root)
	var with_look: bool = demo != null and "use_look" in demo and bool(demo.use_look) and demo.has_method("_flat_mats")
	var mat: Material = SpeederPost.ramp_material(demo._flat_mats(), ground.sphere() if ground != null else null) if with_look else null
	for b in ramps:
		SpeederPost.add_ramp(_ramp_root, b, mat)


## Issue #618: a small panel on the start line's left antenna: your best lap.
func _build_record() -> void:
	if _gate_roots.is_empty():
		return
	record_label = Label3D.new()
	record_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	record_label.font_size = 64
	record_label.pixel_size = 0.01
	record_label.outline_size = 12
	record_label.modulate = Color(str(look().get("start", "#ff3b30"))).lightened(0.5)
	var g: Dictionary = gates[0]
	# On its antenna: from the sand at that mast, not the middle of the line.
	record_label.position = Vector3(-float(g.half), _sand_y(g, -float(g.half)) + float(course.get("antenna_height", 7.0)) * 0.55, 0.6)
	(_gate_roots[0] as Node3D).add_child(record_label)
	refresh_record()


## The panel shows your best lap now (after a record).
func refresh_record() -> void:
	if record_label == null or not is_instance_valid(record_label):
		return
	var best := float(WorldState.counters.get("race_best_" + id, 0)) / 1000.0
	record_label.text = "%s\nBEST LAP %s" % [label().to_upper(), RaceCrew.clock(best)]


## The beam across a gate: one straight bar between two emitters clamped to the
## masts, tilted with the slope between them. Where the sand between rises over
## that line, the whole bar (and its emitters) lifts just enough to clear it.
## Returns the parts that light up with the gate: the beam and both emitters' lenses.
func _strip(root: Node3D, g: Dictionary, mat: Material) -> Array:
	var lk := look()
	var sh := float(lk.get("strip_height", 0.45))
	var em: Dictionary = lk.get("emitter", {})
	var reach := float(em.get("reach", 0.85))        # mast to the lens face
	var xl := -float(g.half) + reach
	var xr := float(g.half) - reach
	var yl := _sand_y(g, xl)
	var yr := _sand_y(g, xr)
	var bulge := 0.0
	var samples := int(lk.get("strip_samples", 12))
	for k in range(1, samples):
		var t := float(k) / float(samples)
		bulge = maxf(bulge, _sand_y(g, lerpf(xl, xr, t)) - lerpf(yl, yr, t))
	var lift := float(lk.get("strip_lift", 0.35)) + bulge
	var dx := xr - xl
	var dy := yr - yl
	var st := RelayAntenna.part(root, RelayAntenna.box(Vector3(sqrt(dx * dx + dy * dy), sh, 0.12)), mat,
		Vector3((xl + xr) * 0.5, (yl + yr) * 0.5 + sh * 0.5 + lift, 0.0), Basis(Vector3(0, 0, 1), atan2(dy, dx)))
	st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lit: Array = [st]
	lit.append(_emitter(root, g, -1.0, yl + sh * 0.5 + lift, mat, em))
	lit.append(_emitter(root, g, 1.0, yr + sh * 0.5 + lift, mat, em))
	return lit


## One end of the beam: a bracket off the mast, a steel housing pointing across
## the gate, and a lens that glows with the beam. `side` -1 left mast, 1 right;
## `y` the beam's centre height at that end. Returns the lens.
func _emitter(root: Node3D, g: Dictionary, side: float, y: float, beam: Material, em: Dictionary) -> MeshInstance3D:
	var mast := side * float(g.half)
	var reach := float(em.get("reach", 0.85))
	var r := float(em.get("radius", 0.3))
	var body := float(em.get("length", 0.5))
	var arm := reach - body                         # mast to the housing's back
	RelayAntenna.part(root, RelayAntenna.box(Vector3(arm + 0.1, 0.14, 0.16)), _plain("dark"),
		Vector3(mast - side * arm * 0.5, y, 0.0))
	RelayAntenna.part(root, RelayAntenna.box(Vector3(0.12, r * 2.3, 0.2)), _plain("dark"),
		Vector3(mast - side * 0.02, y, 0.0))          # the clamp round the mast
	RelayAntenna.rod(root, r, body, _plain("steel"), Vector3(mast - side * (arm + body * 0.5), y, 0.0), Vector3.RIGHT)
	RelayAntenna.rod(root, r * 1.12, 0.08, _plain("trim"), Vector3(mast - side * (reach - 0.06), y, 0.0), Vector3.RIGHT)
	var lens := RelayAntenna.rod(root, r * 0.82, 0.05, beam, Vector3(mast - side * (reach + 0.01), y, 0.0), Vector3.RIGHT)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return lens


## The sand's height `x` metres across gate `g`, in the gate's frame.
func _sand_y(g: Dictionary, x: float) -> float:
	var at: Vector3 = (g.pos as Vector3) + (g.right as Vector3) * x
	return (to_world_near(at) - (g.pos as Vector3)).dot(g.up)


func drop_gates() -> void:
	for r in _gate_roots:
		if is_instance_valid(r):
			r.queue_free()
	_gate_roots.clear()
	_gate_parts.clear()
	record_label = null
	if _ramp_root != null and is_instance_valid(_ramp_root):
		_ramp_root.queue_free()
	_ramp_root = null
	built = false
