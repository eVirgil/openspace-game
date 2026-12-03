class_name OceanSphere
extends GasSphere
## Issue #879: a round sea, the water type made a real ball (the water_ball type in
## content/core/planets/types.json, the tide world: content/core/planets/port_tide.json).
## The gas ball's shape (GasSphere): its radius is the deck's level and the sea lies
## `depth` metres below it all the way round, a smooth ball. Unlike the cloud tops
## it holds things up: a speeder's hover model rides it (WorldGround.height_above),
## a ship can set down on it, and anything level the planet asks for (its outposts'
## pads, the speeder pad out front: PlanetTerrain's flat sites) stands up out of it.
## A person who ends up in it drowns (PlatformWorld.sea_ball).
##
## The swell: the water heaves `swell_m` metres every `swell_s` seconds in long
## crossing rollers. Only what floats on it feels that (height_above_ground, what
## the hover model asks); the collider, the mesh and anything standing on a pad keep
## the still sea of elevation(), so nothing built on it moves.
##
## Issue #936, the waves: round whoever the scene follows (you on foot or the speeder you ride; wave_focus, set by
## PlanetTerrain each tick) the sea rolls in big swells you ride up and over and
## ramp a speeder off: `waves.height_m` high, `length_m` crest to crest, a crest
## passing every `period_s`, with a smaller `cross` set rolling across them so the
## sea is never a plain washboard. They reach `radius_m` round the focus (as far as
## the 4 m mid mesh draws them) and are flat past it. After v1.7.8 (a 90 m patch
## of 1.6 m waves, stilled 170 m from any pad, felt like no waves at all) they
## cover the sea round you and calm only right round a pad: flat within
## `calm_near_m` of its edge and ramp, full height `calm_m` further out, so the
## port and the outposts stay level while the water a short ride off them rolls. Only up from the still sea, never down,
## so nothing sinks. sea.gdshader lifts its mesh by the same function (waves()),
## so the crest you see is the crest that throws you.
##
## Settings: the water_ball type's "surface" (and its "waves" block).

var swell_m := 0.35
var swell_s := 7.0
var drown_m := 0.6
## A fixed clock for the swell (tests set it; the game leaves it -1: real time).
var swell_t := -1.0
## A wave's shape over one wavelength: flat troughs and a rounded crest, its two
## faces uneven. Riding into the waves you climb the long face (WAVE_BACK of the
## way down from the crest is the short one) and the ground drops away off the
## steep back faster than the hover can follow: you leave the crest still
## carrying the climb (HoverModel._climb), a jump. tri rises 0 to 1 over the long
## face and back to 0 over the short one; the height is smoothstep(tri).
const WAVE_BACK := 0.25
## The most pads the waves calm round at once (the nearest to the focus): the
## shader's wave_pads array is this long.
const WAVE_PADS := 16
var wave_m := 0.0
var wave_len := 42.0
var wave_s := 5.5
var wave_radius := 90.0
var wave_calm_near := 20.0
var wave_calm := 80.0
var wave_dir := Vector2(0.9, 0.44).normalized()   ## where the crests roll to, on the world's x/z
## The cross set: a share of height_m, its own length, period and heading.
var cross_k := 0.0
var cross_len := 26.0
var cross_s := 4.0
var cross_dir := Vector2(0.3, -0.95).normalized()
## Where the waves are (this sphere's frame), and whether they are on (1) or off (0).
var wave_focus := Vector3(INF, INF, INF)
var wave_k := 0.0
## The pads near the focus the waves calm round (set_wave_focus): each one's middle
## on the ball (direction times radius, from the centre) and its reach (half its
## diagonal plus its ramp), the nearest WAVE_PADS. sea.gdshader gets the same.
var wave_pads := PackedVector3Array()
var wave_pad_reach := PackedFloat32Array()
var _pad_points := PackedVector3Array()   ## every pad, as wave_pads (built when flat_sites changes)
var _pad_reach := PackedFloat32Array()
var _pads_for := -1


func _init(r: float = 4500.0, surface: Dictionary = {}) -> void:
	super._init(r, surface)
	swell_m = float(surface.get("swell_m", swell_m))
	swell_s = maxf(0.5, float(surface.get("swell_s", swell_s)))
	drown_m = float(surface.get("drown_m", drown_m))
	var w: Dictionary = surface.get("waves", {})
	wave_m = float(w.get("height_m", wave_m))
	wave_len = maxf(1.0, float(w.get("length_m", wave_len)))
	wave_s = maxf(0.5, float(w.get("period_s", wave_s)))
	wave_radius = maxf(1.0, float(w.get("radius_m", wave_radius)))
	wave_calm_near = maxf(0.0, float(w.get("calm_near_m", wave_calm_near)))
	wave_calm = maxf(1.0, float(w.get("calm_m", wave_calm)))
	if w.has("dir"):
		wave_dir = Vector2(float(w.dir[0]), float(w.dir[1])).normalized()
	var c: Dictionary = w.get("cross", {})
	cross_k = float(c.get("share", cross_k))
	cross_len = maxf(1.0, float(c.get("length_m", cross_len)))
	cross_s = maxf(0.5, float(c.get("period_s", cross_s)))
	if c.has("dir"):
		cross_dir = Vector2(float(c.dir[0]), float(c.dir[1])).normalized()
	carries_crests = wave_m > 0.0


## The still sea, and every pad standing up out of it.
func elevation(dir: Vector3, _grow: float = 2.0, _soft: float = 0.0) -> float:
	if flat_sites.is_empty():
		return -depth
	var m := dir_map(dir)
	return _apply_flat_sites(m.x, m.y, -depth)


## The sea's own level here (no pads): metres above the bare ball.
func sea_level() -> float:
	return -depth


## The sea's clock (seconds): the swell, the waves and sea.gdshader's wave_t.
func sea_time() -> float:
	return swell_t if swell_t >= 0.0 else Time.get_ticks_msec() / 1000.0


## The swell's lift at direction `dir` now: two long rollers crossing, metres
## (0 on a pad and on still water), and the waves near the focus on top.
func swell(dir: Vector3) -> float:
	var t := sea_time()
	var lift := waves(dir, t)
	if swell_m <= 0.0:
		return lift
	var p := dir * radius
	var w := TAU / swell_s
	var a := sin(p.x * 0.045 + p.z * 0.02 - t * w)
	var b := sin(p.z * 0.05 - p.x * 0.015 - t * w * 0.73 + 1.3)
	return lift + swell_m * (a * 0.6 + b * 0.4)


## Issue #936: move the waves to world point `p` (this sphere's frame): they roll
## within wave_radius of it, calmed round the pads nearest it.
func set_wave_focus(p: Vector3) -> void:
	wave_focus = p
	wave_k = 1.0 if wave_m > 0.0 else 0.0
	_near_pads(p)


## Waves off: nothing followed (seated in a ship, a cutscene).
func clear_wave_focus() -> void:
	wave_focus = Vector3(INF, INF, INF)
	wave_k = 0.0


## The town's deck counts as a pad (below): re-index when it is seated.
func configure_site(floor_rect: Rect2, walls_rect: Rect2, sunken: Array, floor_y: float = 0.0) -> void:
	super.configure_site(floor_rect, walls_rect, sunken, floor_y)
	_pads_for = -1


## Every pad as a circle on the ball: its middle and its reach (half the diagonal
## of its box, plus its ramp). The town's deck is one too (site_rect, its floors):
## it sits only `depth` over the still sea, so crests rolling under it (up to
## height_m x (1 + cross share), over 5 m) came up through the floor.
func _index_pads() -> void:
	_pad_points = PackedVector3Array()
	_pad_reach = PackedFloat32Array()
	if site_rect.has_area():
		var c := site_rect.get_center()
		_pad_points.append(map_dir(c.x, c.y) * radius)
		_pad_reach.append(site_rect.size.length() * 0.5)
	for site in flat_sites:
		var b := maxf(0.1, float(site.get("blend", 8.0)))
		var fr = site.get("frame")
		if fr != null:
			_pad_points.append((fr.c as Vector3).normalized() * radius)
			_pad_reach.append((fr.half as Vector2).length() + b)
		else:
			var r: Rect2 = site.get("rect", Rect2())
			var c := r.get_center()
			_pad_points.append(map_dir(c.x, c.y) * radius)
			_pad_reach.append(r.size.length() * 0.5 + b)
	_pads_for = flat_sites.size()


## The WAVE_PADS pads nearest focus p that can reach its waves, into wave_pads.
func _near_pads(p: Vector3) -> void:
	if _pads_for != flat_sites.size():
		_index_pads()
	var f := (p - center).normalized() * radius
	var reach := wave_radius + wave_calm_near + wave_calm
	var found: Array = []
	for i in _pad_points.size():
		var d := f.distance_to(_pad_points[i]) - _pad_reach[i]
		if d < reach:
			found.append(Vector2(d, i))
	found.sort()
	wave_pads = PackedVector3Array()
	wave_pad_reach = PackedFloat32Array()
	for j in mini(found.size(), WAVE_PADS):
		var i := int(found[j].y)
		wave_pads.append(_pad_points[i])
		wave_pad_reach.append(_pad_reach[i])


## How strong the waves may be at world point p: 0 within calm_near_m of a pad's
## edge, 1 calm_m further out. (Counts only the pads near the focus.)
func calm_at(p: Vector3) -> float:
	return _calm((p - center).normalized() * radius)


func _calm(q: Vector3) -> float:
	var near := INF
	for i in wave_pads.size():
		near = minf(near, q.distance_to(wave_pads[i]) - wave_pad_reach[i])
	return smoothstep(wave_calm_near, wave_calm_near + wave_calm, near)


## One set of crests at ball point q, 0 to 1: flat troughs and a rounded top, the
## long face toward where they roll from (smoothstep of tri, so neither the top
## nor the trough has a crease).
static func _crest(q: Vector3, d: Vector2, length: float, period: float, t: float) -> float:
	var ph := (q.x * d.x + q.z * d.y) / length - t / period
	var u := ph - floorf(ph)
	var tri := u / WAVE_BACK if u < WAVE_BACK else (1.0 - u) / (1.0 - WAVE_BACK)
	return tri * tri * (3.0 - 2.0 * tri)


## The waves' lift at direction `dir` at time t (metres, 0 past wave_radius of the
## focus and by a pad). sea.gdshader's wave_at() is this, line for line.
func waves(dir: Vector3, t: float = -1.0) -> float:
	if wave_m <= 0.0 or wave_k <= 0.0:
		return 0.0
	var q := dir * radius
	var f := (wave_focus - center).normalized() * radius
	var e := 1.0 - smoothstep(wave_radius * 0.6, wave_radius, q.distance_to(f))
	if e <= 0.0:
		return 0.0
	e *= _calm(q)
	if e <= 0.0:
		return 0.0
	var tt := t if t >= 0.0 else sea_time()
	var h := _crest(q, wave_dir, wave_len, wave_s, tt)
	if cross_k > 0.0:
		h += cross_k * _crest(q, cross_dir, cross_len, cross_s, tt)
	return wave_m * wave_k * e * h


## How far over the water (or the pad) p is, with the swell under it on open water.
func height_above_ground(p: Vector3) -> float:
	var dir := (p - center).normalized()
	var e := elevation(dir)
	var lift := swell(dir) if e <= -depth + 0.01 else 0.0
	return (p - center).length() - radius - e - lift


## Is world point p in the sea: over open water (no pad under it) and within
## drown_m of the surface or below it?
func in_sea(p: Vector3) -> bool:
	var dir := (p - center).normalized()
	if in_lava(p):
		return true                    # issue #1028: an island's crater counts as the sea
	if elevation(dir) > -depth + 0.25:
		return false                   # a pad (or its ramp) is under it
	return (p - center).length() - radius + depth <= drown_m


## Issue #1028: is world point p in an island's lava pit (IslandProfile.in_lava)?
## A handful of pads on the sea, so a plain walk over them.
func in_lava(p: Vector3) -> bool:
	var dir := (p - center).normalized()
	var alt := (p - center).length() - radius
	for site in flat_sites:
		var isl = site.get("island")
		if isl != null and IslandProfile.in_lava(isl, dir, alt, drown_m):
			return true
	return false
