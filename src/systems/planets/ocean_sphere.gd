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
## Issue #936, the waves: near whoever the scene follows (wave_focus, set by
## PlanetTerrain each tick) the sea rises in rolling swells you can ramp a speeder
## off: `waves.height_m` high, `length_m` crest to crest, a crest passing every
## `period_s`, out to `radius_m` round the focus and flat past it. They die away
## within radius_m + calm_m of any pad (the port, the outposts), so docking and
## walking stay flat. Only up from the still sea, never down, so nothing sinks.
## sea.gdshader lifts its mesh by the same function (waves()), so the crest you
## see is the crest that throws you.
##
## Settings: the water_ball type's "surface" (and its "waves" block).

var swell_m := 0.35
var swell_s := 7.0
var drown_m := 0.6
## A fixed clock for the swell (tests set it; the game leaves it -1: real time).
var swell_t := -1.0
## A wave's shape over one wavelength: flat troughs and a peaked crest, its two
## faces uneven. Riding into the waves you climb the long face (WAVE_BACK of the
## way down from the crest is the short one) and the ground drops away off the
## steep back faster than the hover can follow: you leave the crest still
## carrying the climb (HoverModel._climb), a short jump. tri^WAVE_PEAK, tri
## rising 0 to 1 over the long face and back to 0 over the short one.
const WAVE_PEAK := 2.0
const WAVE_BACK := 0.25
var wave_m := 0.0
var wave_len := 42.0
var wave_s := 5.5
var wave_radius := 90.0
var wave_calm := 80.0
var wave_dir := Vector2(0.9, 0.44).normalized()   ## where the crests roll to, on the world's x/z
## Where the waves are (this sphere's frame), and how strong there (0 by a pad).
var wave_focus := Vector3(INF, INF, INF)
var wave_k := 0.0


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
	wave_calm = maxf(1.0, float(w.get("calm_m", wave_calm)))
	if w.has("dir"):
		wave_dir = Vector2(float(w.dir[0]), float(w.dir[1])).normalized()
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
## within wave_radius of it, as strong as its distance from the nearest pad allows.
func set_wave_focus(p: Vector3) -> void:
	wave_focus = p
	wave_k = calm_at(p) if wave_m > 0.0 else 0.0


## Waves off: nothing followed (on foot, a cutscene).
func clear_wave_focus() -> void:
	wave_focus = Vector3(INF, INF, INF)
	wave_k = 0.0


## How strong the waves may be at p: 0 within wave_radius of a pad (so the patch
## round p never reaches one), 1 past wave_radius + wave_calm.
func calm_at(p: Vector3) -> float:
	var m := world_to_map(p)
	var near := INF
	for site in flat_sites:
		var d := _rect_dist(site.get("rect", Rect2()), m) if site.get("frame") == null else _frame_dist(site.frame, m.x, m.y)
		near = minf(near, d)
	return smoothstep(wave_radius, wave_radius + wave_calm, near)


## The waves' lift at direction `dir` at time t (metres, 0 past wave_radius of the
## focus). sea.gdshader's vertex() is this, line for line.
func waves(dir: Vector3, t: float = -1.0) -> float:
	if wave_m <= 0.0 or wave_k <= 0.0:
		return 0.0
	var q := dir * radius
	var f := (wave_focus - center).normalized() * radius
	var e := 1.0 - smoothstep(wave_radius * 0.55, wave_radius, q.distance_to(f))
	if e <= 0.0:
		return 0.0
	var tt := t if t >= 0.0 else sea_time()
	var ph := (q.x * wave_dir.x + q.z * wave_dir.y) * TAU / wave_len - tt * TAU / wave_s
	var u := fposmod(ph / TAU, 1.0)
	var tri := u / WAVE_BACK if u < WAVE_BACK else (1.0 - u) / (1.0 - WAVE_BACK)
	return wave_m * wave_k * e * pow(tri, WAVE_PEAK)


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
	if elevation(dir) > -depth + 0.25:
		return false                   # a pad (or its ramp) is under it
	return (p - center).length() - radius + depth <= drown_m
