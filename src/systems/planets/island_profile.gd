class_name IslandProfile
extends RefCounted
## Issue #1028: a round island standing up out of a round sea (OceanSphere), from a
## planet's `islands` block (content/core/planets/port_tide.json, the far outpost's
## volcano). The island is part of the ball's ground: a flat site whose height
## comes from its own profile instead of one level, so the collider, the speeders'
## hover, a ship setting down, an outpost standing on it, its nav and the waves'
## calm all follow it, as they follow a pontoon.
##
## Its profile, by ground distance g from its middle (metres over the still sea):
##
##   g <= top_r            the summit, level at summit_m (the outpost stands here)
##   top_r .. foot_r       the cone: a smoothstep down to the beach, never steeper
##                         than 1.5 x (summit - beach) / (foot_r - top_r), with
##                         `ridges` (count, height_m) running down it, strongest
##                         half way down, none at the top or the foot
##   foot_r .. beach_r     the beach, beach_m at its back, a little lower at the sea
##   beach_r .. shore_r    the shore, down under the water
##   shore_r + skirt_m     how far out its look (VolcanicIsland) draws the sea itself,
##                         so the ball's coarse far mesh never shows over it
##
## and a `crater` on the summit (its middle `offset` in the anchor's frame): a
## floor depth_m under the summit out to floor_r, a wall up to a rim rim_m over the
## summit at rim_r, easing back to the summit over rim_out_m. The lava fills it to
## lava_m over the floor; anyone on foot in it is in the sea (OceanSphere.in_sea:
## you go under and wake by the landing bay). Its `shape` makes it natural: its
## outline strays up to `wobble` (a share of its radii) in a few lumps round it,
## and its rim stands higher on one side than the other (`rim_vary`), by `seed`.
##
## The island stands in the frame of a landmark (`landmark`, a location id): its
## middle at `offset` [x, z] in that landmark's frame (+x its yaw's x, as
## RemnantOutposts builds an outpost), so the outpost and its summit always agree.
## Pure: the workers' ground samples call ground() off the main thread.

const NONE := -1.0e9


## The island flat sites of `planet` (PlanetGen's dictionary) on ball `sp`: one per
## entry of its `islands` block whose landmark is on its world. Before the ball's
## other flat sites (the first a point is inside wins).
static func flat_sites(planet: Dictionary, sp: PlanetSphere) -> Array:
	var out: Array = []
	for isl in islands_of(planet, sp):
		out.append(isl.site)
	return out


## Every island of `planet` on `sp`, worked out: { id, cfg, frame (Transform3D in
## the ball's own frame, centred on the ball's centre at the origin: its middle on
## the still sea), island (the profile ground() reads), site (its flat site) }.
static func islands_of(planet: Dictionary, sp: PlanetSphere) -> Array:
	var out: Array = []
	var cfg: Dictionary = planet.get("cfg", planet)
	var list = cfg.get("islands", [])
	if not (list is Array) or list.is_empty() or sp == null:
		return out
	var sea: float = (sp as OceanSphere).sea_level() if sp is OceanSphere else 0.0
	for e in list:
		var lm := _landmark(planet, str(e.get("landmark", "")))
		if lm.is_empty():
			continue
		var at := WorldGround._v3(lm.get("at", [0, 0, 0]))
		var ad := sp.map_dir(at.x, at.z)
		var basis := PlanetSphere.tilt_to(ad) * Basis(Vector3.UP, deg_to_rad(float(lm.get("yaw_deg", 0.0))))
		var c := _offset_dir(sp.radius, ad, basis, e.get("offset", [0, 0]))
		var isl := profile(e, sp.radius, sea, c, basis)
		var cr: Dictionary = e.get("crater", {})
		if not cr.is_empty():
			var shape: Dictionary = cr.get("shape", {})
			var srng := RandomNumberGenerator.new()
			srng.seed = int(shape.get("seed", 1))
			isl["crater"] = {
				"c": _offset_dir(sp.radius, ad, basis, cr.get("offset", [0, 0])),
				"floor_r": float(cr.get("floor_r", 6.0)), "rim_r": float(cr.get("rim_r", 10.0)),
				"rim_m": float(cr.get("rim_m", 1.2)), "rim_out": float(cr.get("rim_out_m", 3.5)),
				"depth": float(cr.get("depth_m", 5.0)), "lava": float(cr.get("lava_m", 1.5)),
				"wobble": clampf(float(shape.get("wobble", 0.0)), 0.0, 0.45),
				"rim_vary": clampf(float(shape.get("rim_vary", 0.0)), 0.0, 0.9),
				"p2": srng.randf() * TAU, "p3": srng.randf() * TAU, "p5": srng.randf() * TAU,
				"p7": srng.randf() * TAU, "pr": srng.randf() * TAU,
			}
		var cb := PlanetSphere.tilt_to(c) * Basis(Vector3.UP, deg_to_rad(float(lm.get("yaw_deg", 0.0))))
		out.append({ "id": str(e.get("id", "island")), "cfg": e, "island": isl,
			"frame": Transform3D(cb, c * (sp.radius + sea)), "site": _site(sp, isl, sea) })
	return out


## The profile ground() reads, from an island's block: its middle `c` (a unit
## direction from the ball's centre), the ball's radius, the sea's level (metres
## over the bare ball) and a tangent frame there for the ridges' angle.
static func profile(e: Dictionary, radius: float, sea: float, c: Vector3, basis: Basis) -> Dictionary:
	var rg: Dictionary = e.get("ridges", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = int(rg.get("seed", 1))
	var top := float(e.get("top_r", 30.0))
	var foot := maxf(top + 1.0, float(e.get("foot_r", 120.0)))
	var beach := maxf(foot + 1.0, float(e.get("beach_r", 145.0)))
	return {
		"c": c, "radius": radius, "sea": sea,
		"tx": (basis.x - c * basis.x.dot(c)).normalized(), "tz": (basis.z - c * basis.z.dot(c)).normalized(),
		"summit": float(e.get("summit_m", 40.0)), "top_r": top, "foot_r": foot,
		"beach_m": float(e.get("beach_m", 1.2)), "beach_r": beach,
		"shore_r": maxf(beach + 1.0, float(e.get("shore_r", 165.0))), "under_m": float(e.get("under_m", 2.5)),
		"skirt_m": float(e.get("skirt_m", 40.0)),
		"ridges": int(rg.get("count", 0)), "ridge_m": float(rg.get("height_m", 0.0)),
		"ph1": rng.randf() * TAU, "ph2": rng.randf() * TAU,
	}


## The ground's height (metres over the bare ball, as PlanetSphere.elevation) at
## unit direction `dir`, or NONE past the shore.
static func ground(isl: Dictionary, dir: Vector3) -> float:
	var h := height(isl, dir)
	return NONE if h <= NONE else float(isl.sea) + h


## The island's height over the still sea at `dir` (NONE past the shore).
static func height(isl: Dictionary, dir: Vector3) -> float:
	var r := float(isl.radius)
	var g := (dir - (isl.c as Vector3)).length() * r       # the chord: the ground distance to a hair, this close
	var shore := float(isl.shore_r)
	if g >= shore:
		return NONE
	var summit := float(isl.summit)
	var top := float(isl.top_r)
	var foot := float(isl.foot_r)
	var beach := float(isl.beach_m)
	var beach_r := float(isl.beach_r)
	var h: float
	if g <= top:
		h = summit
	elif g <= foot:
		var t := (g - top) / (foot - top)
		h = beach + (summit - beach) * (1.0 - smoothstep(0.0, 1.0, t))
		var n := int(isl.ridges)
		if n > 0:
			var a := atan2(dir.dot(isl.tz), dir.dot(isl.tx))
			h += float(isl.ridge_m) * sin(PI * t) * (0.65 * sin(float(n) * a + float(isl.ph1))
				+ 0.35 * sin(float(2 * n + 3) * a + float(isl.ph2)))
	elif g <= beach_r:
		h = lerpf(beach, beach * 0.55, (g - foot) / (beach_r - foot))
	else:
		h = lerpf(beach * 0.55, -float(isl.under_m), smoothstep(beach_r, shore, g))
	var cr = isl.get("crater")
	if cr != null:
		var gc := (dir - (cr.c as Vector3)).length() * r
		var rim := float(cr.rim_r)
		var out := float(cr.rim_out)
		if gc < (rim + out) * (1.0 + float(cr.wobble)):
			var a := _crater_angle(isl, cr, dir)
			gc /= _crater_k(cr, a)                 # its outline: a lumpy round, not a circle
			if gc >= rim + out:
				return h
			var floor_y := summit - float(cr.depth)
			var top_y := summit + float(cr.rim_m) * _rim_k(cr, a)
			if gc <= float(cr.floor_r):
				h = floor_y
			elif gc <= rim:
				h = lerpf(floor_y, top_y, smoothstep(float(cr.floor_r), rim, gc))
			else:
				h = maxf(h, lerpf(top_y, summit, smoothstep(rim, rim + out, gc)))
	return h


## The lava's level in the crater (metres over the still sea), or NONE without one.
static func lava_height(isl: Dictionary) -> float:
	var cr = isl.get("crater")
	if cr == null:
		return NONE
	return float(isl.summit) - float(cr.depth) + float(cr.lava)


## Is a point at unit direction `dir`, `alt` metres over the bare ball, in the
## crater's lava (inside its rim, under the lava's top plus `margin`)?
static func in_lava(isl: Dictionary, dir: Vector3, alt: float, margin: float = 0.6) -> bool:
	var cr = isl.get("crater")
	if cr == null:
		return false
	if crater_dist(isl, dir) >= float(cr.rim_r):
		return false
	var lava := float(isl.sea) + lava_height(isl)
	return alt <= lava + margin and height(isl, dir) < lava_height(isl)


## How far `dir` is from the crater's middle, measured against its outline: its
## rim is at rim_r all the way round in these metres, wherever the lumps put it
## (INF without a crater).
static func crater_dist(isl: Dictionary, dir: Vector3) -> float:
	var cr = isl.get("crater")
	if cr == null:
		return INF
	var gc := (dir - (cr.c as Vector3)).length() * float(isl.radius)
	return gc / _crater_k(cr, _crater_angle(isl, cr, dir))


## The crater's outline: how much wider (or narrower) than its round it is at angle
## a, a few lumps of different sizes (shape.wobble: the most it strays, a share).
static func _crater_k(cr: Dictionary, a: float) -> float:
	var w := float(cr.wobble)
	if w <= 0.0:
		return 1.0
	return 1.0 + w * (0.45 * sin(2.0 * a + float(cr.p2)) + 0.3 * sin(3.0 * a + float(cr.p3))
		+ 0.15 * sin(5.0 * a + float(cr.p5)) + 0.1 * sin(7.0 * a + float(cr.p7)))


## How high its rim stands at angle a, a share of rim_m: higher on one side, a low
## lip on the other (shape.rim_vary), never gone.
static func _rim_k(cr: Dictionary, a: float) -> float:
	var v := float(cr.rim_vary)
	return maxf(0.15, 1.0 + v * (0.65 * sin(a + float(cr.pr)) + 0.35 * sin(4.0 * a + float(cr.pr) * 1.7)))


static func _crater_angle(isl: Dictionary, cr: Dictionary, dir: Vector3) -> float:
	var d := dir - (cr.c as Vector3)
	return atan2(d.dot(isl.tz), d.dot(isl.tx))


static func _landmark(planet: Dictionary, location: String) -> Dictionary:
	for lm in planet.get("world", {}).get("landmarks", []):
		if str(lm.get("location", "")) == location or str(lm.get("id", "")) == location:
			return lm
	return {}


## A unit direction `off` [x, z] metres from `ad` in `basis` (a tangent frame there).
static func _offset_dir(radius: float, ad: Vector3, basis: Basis, off) -> Vector3:
	var o: Vector2 = Vector2(float(off[0]), float(off[1])) if off is Array and off.size() >= 2 else Vector2.ZERO
	return (ad * radius + basis.x * o.x + basis.z * o.y).normalized()


## Its flat site: the map box round its shore (for the binning and the waves' calm),
## a hair of blend, and the profile.
static func _site(sp: PlanetSphere, isl: Dictionary, sea: float) -> Dictionary:
	var c: Vector3 = isl.c
	var reach := float(isl.shore_r) + 2.0
	var lo := Vector2(INF, INF)
	var hi := -lo
	for i in 24:
		var a := TAU * float(i) / 24.0
		var q := sp.dir_map((c * sp.radius + ((isl.tx as Vector3) * cos(a) + (isl.tz as Vector3) * sin(a)) * reach).normalized())
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	var mid := sp.dir_map(c)
	lo = Vector2(minf(lo.x, mid.x), minf(lo.y, mid.y))
	hi = Vector2(maxf(hi.x, mid.x), maxf(hi.y, mid.y))
	return { "rect": Rect2(lo, hi - lo).grow(2.0), "y": sea, "blend": 0.1, "island": isl }
