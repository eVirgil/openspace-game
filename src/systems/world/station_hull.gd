class_name StationHull
extends RefCounted
## A space station you fly to, land in and walk round (the plan on issue #311:
## docs/station/nitrogen_belt_plan.svg). Two towers of tall round floors, the top
## floor the biggest, open space between floors, an elevator up the middle of
## each tower in a glass tube (and round the gap, a shield you can pass between
## floors), glass-walled tunnels between the towers and a
## covered landing bay at the end of its own tunnel.
##
## A component, not part of any planet: everything is one config file
## (content/core/stations/<id>.json), and where it hangs is a "kind": "station"
## landmark naming that file, in whichever world or planet config has it. Take the
## landmark out and the station is gone; put it in another planet's landmarks and it
## is there. Today it is in the ringed giant's (content/core/planets/ringed_giant.json),
## over the top of the ball where its town was; it started over the moon's far side.
##
## Pure: every part is a box in the station's own frame, and every place the
## elevator, the pads and the docking autopilot use is a point in it. The same
## boxes are what you walk on (WorldScenery's landmark colliders), what a ship lands
## on and flies into (WorldGround) and what you see (SpaceStation merges them by
## finish). Like the cruiser (CruiserHull), the station holds its own attitude: its
## floors are level with world up and its gravity is square to them
## (PlanetSphere.gravity_zones), so aboard, up is world up, as in town.
##
## The parts are { id, size, xf (its frame in the station's), kind: "floor" (stood
## on), "solid" or "decor" (drawn only), finish }. The frame: y up, the main tower's
## middle at x = z = 0, y = 0 the market floor and the bay's deck.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const Ladders := preload("res://src/systems/world/ladders.gd")

const DATA_DIR := "res://content/core/stations/"
const LANDMARK_KIND := "station"
const UP := Vector3.UP
const WALL := 0.6                  ## outer walls
const INNER_WALL := 0.4            ## room walls and dividers
const GLASS := 0.3                 ## the shaft and the tube
const RAIL_H := 1.1
const MARGIN := 40.0               ## the gravity box past the outermost part
## The top floor's cantina bar (StationFill._cantina), in the frame of the room's
## side -1 wall: it starts BAR_IN metres in from the door and is BAR_LEN long; the
## back bar stands BAR_BACK off the wall, the counter's middle BAR_COUNTER (0.7
## deep), the stools BAR_STOOLS. cantina_bar() stands the owner between the back
## bar and the counter, and the bar front just past the stools.
const BAR_IN := 5.0
const BAR_LEN := 16.0
const BAR_BACK := 0.3
const BAR_COUNTER := 2.2
const BAR_STOOLS := 3.0

static var _cache: Dictionary = {}     ## id -> StationHull

var id := ""
var cfg: Dictionary = {}
var seg := 48
var floor_h := 14.0
var plate := 1.0
var gap_r := 12.0
var walk := 7.0
var shaft_r := 5.5
var tunnel_w := 6.0
var tunnel_h := 5.0
var towers: Array = []             ## { id, c: Vector2 (x, z), floors: [{ id, y, r, rooms }] (bottom up) }
var tunnels: Array = []            ## { id, from, to, y, xf (x along it), length }
var bay: Dictionary = {}           ## { xf (x out to the mouth), c, dir, r, mouth (half angle), height, apron }
var parts: Array = []
var doors: Array = []              ## { tower, floor (index), xf, size }: the shaft's doors, opened by SpaceStation
var hatches: Array = []            ## { tunnel, xf, size }: the shield in each tunnel's roof (you pass, the air does not)
var drop_shield: Dictionary = {}   ## issue #317: { xf, size }: the shield over the belt's drop hatch, as those
## The shields in every floor's ceiling over the walkway (the config's "floor_hatch"),
## the tunnels' hatches in the floors' roofs: { tower, floor (index), a, xf, size }
## (xf: x out from the tower's middle, y up; SpaceStation draws them, no collider).
var floor_hatches: Array = []
var rooms: Dictionary = {}         ## "<tower>/<floor>" -> [{ a (its door's angle), half (half its angle), open, cut }]
## "<tower>/<floor>" -> [{ a (the tunnel's angle), half (the corridor's open half
## width), r0 (where it leaves the walkway), r1 (the glass) }]: the corridors from
## the walkway out to each tunnel, a walkway: StationFill keeps them clear.
var corridors: Dictionary = {}
var tubes: Array = []              ## { tower, floor (index), c, r, y0, y1 }: the shield round the gap between two floors (SpaceStation draws it)
## Issue #603: { tower, floor (index), c, r0, r1, y }: the shield across the gap round the
## shaft on every floor (and over the top floor's gap), a flat ring you fall or jetpack
## through: no collider, only the look (SpaceStation draws it).
var gap_shields: Array = []
## The ladders you climb (Ladders.spec, in the station's frame): the roof's and the
## gantry's. SpaceStation notes them in the Ladders registry.
var ladders: Array = []
var _built := false


## The station of config `id` (content/core/stations/<id>.json), read and built once
## a session. Null when there is no such file.
static func for_id(station_id: String) -> StationHull:
	if _cache.has(station_id):
		return _cache[station_id]
	var f := FileAccess.open(DATA_DIR + station_id + ".json", FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f != null else null
	if not (d is Dictionary):
		push_warning("StationHull: no station config %s" % station_id)
		return null
	var h := StationHull.new()
	h.setup(d)
	_cache[station_id] = h
	return h


func setup(d: Dictionary) -> void:
	cfg = d
	id = str(d.get("id", "station"))
	seg = int(d.get("segments", 48))
	floor_h = float(d.get("floor_height", 14.0))
	plate = float(d.get("plate", 1.0))
	gap_r = float(d.get("gap_radius", 12.0))
	walk = float(d.get("walkway", 7.0))
	shaft_r = float(d.get("shaft_radius", 5.5))
	tunnel_w = float(d.get("tunnel", {}).get("width", 6.0))
	tunnel_h = float(d.get("tunnel", {}).get("height", 5.0))
	towers = []
	for t in d.get("towers", []):
		var at: Array = t.get("at", [0, 0])
		var fl: Array = []
		for f in t.get("floors", []):
			# "rooms": true (the config's rooms.count), false (open: markets) or a count.
			var rv = f.get("rooms", true)
			var count := int(rv) if (rv is float or rv is int) else (int(d.get("rooms", {}).get("count", 8)) if bool(rv) else 0)
			fl.append({ "id": str(f.get("id", "")), "y": float(f.get("y", 0.0)), "r": float(f.get("radius", 40.0)),
				"rooms": count > 0, "room_count": count, "open_rooms": int(f.get("open_rooms", -1)),
				"hatches": int(f.get("hatches", -1)),
				"roof_ladder": bool(f.get("roof_ladder", false)), "gantry_hatch": f.get("gantry_hatch", {}) })
		fl.sort_custom(func(a, b): return float(a.y) < float(b.y))
		towers.append({ "id": str(t.get("id", "")), "c": Vector2(float(at[0]), float(at[1])), "floors": fl,
			"antennas": t.get("antennas", []), "skimmer": t.get("skimmer", {}) })
	_read_bay(d.get("bay", {}))
	_read_tunnels(d.get("tunnels", []))
	_build()


func tower(tower_id: String) -> Dictionary:
	for t in towers:
		if str(t.id) == tower_id:
			return t
	return {}


## The floor of tower `t` whose plate is at `y` (within a metre), or {}.
static func floor_at(t: Dictionary, y: float) -> Dictionary:
	for f in t.get("floors", []):
		if absf(float(f.y) - y) < 1.0:
			return f
	return {}


## Ceiling top (the floor's height plus its plate) and the lowest plate bottom.
func top_y() -> float:
	var y := -INF
	for t in towers:
		for f in t.floors:
			y = maxf(y, float(f.y) + floor_h + plate)
	return maxf(y, float(bay.get("height", 0.0)) + plate) if not bay.is_empty() else y


func bottom_y() -> float:
	var y := INF
	for t in towers:
		for f in t.floors:
			y = minf(y, float(f.y) - plate)
	return y


## Where the station's own gravity holds (its frame): every part and a margin.
func gravity_box() -> AABB:
	var box := AABB()
	var first := true
	for p in parts:
		var xf: Transform3D = p.xf
		var h: Vector3 = (p.size as Vector3) * 0.5
		var b := xf * AABB(-h, h * 2.0)
		box = b if first else box.merge(b)
		first = false
	return box.grow(MARGIN)


# ------------------------------------------------------------------ the frame

## Where the station hangs and how it is turned. "side": "far": over the far side of
## this planet's ball from the body it is near (the moon's far side from the home
## planet), `altitude` metres up. Otherwise like the cruiser: over map point `at`
## ([east, south] metres along the ground from the port), `altitude` up. Level with
## the port (its y is world up), its bay's mouth turned toward the port across the
## sky, then `yaw_deg` about its up.
func frame_for(sp: PlanetSphere, lm: Dictionary, world: Dictionary = {}) -> Transform3D:
	var dir := Vector3.ZERO
	if str(lm.get("side", "")) == "far":
		var parent = _parent_center(str(world.get("planet", "")))
		if parent != null:
			dir = (sp.center - (parent as Vector3)).normalized()
	if dir == Vector3.ZERO:
		var at := WorldGround._v3(lm.get("at", [0, 0, 0]))
		dir = sp.map_dir(at.x, at.z)
	var pos := sp.center + dir * (sp.radius + float(lm.get("altitude", 1400.0)))
	var mouth := bay_out()
	if str(lm.get("level", "")) == "ball":
		return Transform3D(ball_basis(sp, dir, mouth, float(lm.get("yaw_deg", 0.0))), pos)
	var to_port := Vector3(-pos.x, 0.0, -pos.z)
	if to_port.length() < 0.01:
		to_port = Vector3.LEFT
	var turn := atan2(to_port.x, to_port.z) - atan2(mouth.x, mouth.z) + deg_to_rad(float(lm.get("yaw_deg", 0.0)))
	return Transform3D(Basis(UP, turn), pos)


## Issue #838: a station stood level with the ball where it hangs ("level": "ball":
## the skimmer outposts, far enough round that the port's up would tip them over):
## its y the ball's up there (`dir`, from the centre), its bay's mouth (`mouth`, level
## in its own frame) turned toward the port along the ball, then `yaw_deg` about its up.
static func ball_basis(sp: PlanetSphere, dir: Vector3, mouth: Vector3, yaw_deg := 0.0) -> Basis:
	var up := dir.normalized()
	var port := sp.center + Vector3.UP * sp.radius
	var to := port - (sp.center + up * sp.radius)
	to -= up * to.dot(up)
	if to.length() < 0.01:
		to = Vector3.LEFT - up * Vector3.LEFT.dot(up)
	to = to.normalized()
	var onto := Basis(to, up, to.cross(up))                       # its +x toward the port
	var m := Vector3(mouth.x, 0.0, mouth.z).normalized()
	var mouth_to_x := Basis(UP, -atan2(-m.z, m.x))                # the mouth onto +x
	return (onto * Basis(UP, deg_to_rad(yaw_deg)) * mouth_to_x).orthonormalized()


## A planet whose town is this station (its config's "station_town": the landmark
## id): the town is only the station's bay, in the planet's own coordinates. The
## ship's pad box ("ship") on the dock pad, where you arrive, and "player_spawn"
## beside it on the bay's deck (where a save loaded here puts you), standing on
## a painted plate (kind "pad": the town validator wants a marker to stand on a
## town box; the station's own deck is what you walk on). Issue #316: a "ship"
## box on every other pad that names a ship (the frigate; TownDecor parks it,
## ShipPilot makes it a berth, "free" if the pad says), the spare pad a bought
## ship lands on, and the salesman's marker on its own plate, the cantina owner
## behind the top floor's bar and the rooms smuggling drops lie in (markers on
## hidden plates). No wall, no deck: everything else is the station.
static func town_for(town_id: String, lm: Dictionary, sp: PlanetSphere, world: Dictionary = {}) -> Dictionary:
	var h := for_id(str(lm.get("station", "")))
	if h == null:
		return {}
	var xf := h.frame_for(sp, lm, world)
	var pad := h.dock_pad()
	if pad.is_empty():
		return {}
	var c: Vector3 = xf * (pad.at as Vector3)
	var dims := [8.82, 2.36, 7.8]                 # the pad ship's box (town_kit.json ship_boxes.pad)
	var hx := float(dims[0]) * 0.5
	var hz := float(dims[2]) * 0.5
	var sp_at: Vector3 = xf * h.spawn_point()
	var deck_y := c.y
	sp_at.y = deck_y + 0.02
	var yaw := rad_to_deg(float(pad.yaw) + xf.basis.get_euler().y)
	var boxes := [
		{ "id": "ship", "zone": "landing_bay", "kind": "ship", "min": [c.x - hx, deck_y, c.z - hz], "max": [c.x + hx, deck_y + float(dims[1]), c.z + hz],
			"parked_yaw_deg": yaw },
		{ "id": "spawn_plate", "zone": "landing_bay", "kind": "pad", "standable": true, "hidden": true,
			"min": [sp_at.x - 1.0, deck_y, sp_at.z - 1.0], "max": [sp_at.x + 1.0, sp_at.y, sp_at.z + 1.0] },
	]
	var markers := [{ "id": "player_spawn", "pos": [sp_at.x, sp_at.y, sp_at.z], "role": "spawn" }]
	# The other pads: a parked ship's box (its look's footprint, turned with it; a
	# berth like the port's bay ships), and the salesman's spare pad, a flat plate.
	var sizes: Dictionary = CoreContent.read_json(ShipKit.LOOKS_PATH).get("looks", {})
	var ships: Dictionary = {}
	for p in h.pads():
		if str(p.ship) == "" or p.id == pad.id:
			continue
		var sd = JSON.parse_string(FileAccess.get_file_as_string("res://content/core/ships/%s.json" % str(p.ship)))
		var lk: Dictionary = sizes.get(str(sd.get("look", "")) if sd is Dictionary else "", {})
		ships[p.id] = [float(lk.get("span", 8.0)), float(lk.get("height", 2.4)), float(lk.get("length", 9.0))]
	var sale: Dictionary = h.cfg.get("salesman", {})
	var bx: Transform3D = xf * (h.bay.xf as Transform3D)
	for p in h.pads():
		var pc: Vector3 = xf * (p.at as Vector3)
		var pyaw := rad_to_deg(float(p.yaw) + xf.basis.get_euler().y)
		if ships.has(p.id):
			var d: Array = ships[p.id]
			var t := deg_to_rad(pyaw)
			var ex := absf(cos(t)) * float(d[0]) * 0.5 + absf(sin(t)) * float(d[2]) * 0.5
			var ez := absf(sin(t)) * float(d[0]) * 0.5 + absf(cos(t)) * float(d[2]) * 0.5
			boxes.append({ "id": "ship_" + str(p.id), "zone": "landing_bay", "kind": "ship", "ship": str(p.ship),
				"min": [pc.x - ex, deck_y, pc.z - ez], "max": [pc.x + ex, deck_y + float(d[1]), pc.z + ez], "parked_yaw_deg": pyaw,
				"free": bool(p.free) })
		elif not sale.is_empty() and p.id == "spare":
			var pr := float(p.radius) * 0.6
			boxes.append({ "id": "spare_pad", "zone": "landing_bay", "kind": "pad", "standable": true, "hidden": true, "shape": "round",
				"min": [pc.x - pr, deck_y, pc.z - pr], "max": [pc.x + pr, deck_y + 0.03, pc.z + pr], "parked_yaw_deg": pyaw })
	if not sale.is_empty():
		var sa: Array = sale.get("at", [0, 0])
		var fa: Array = sale.get("face", [0, 0])
		var at: Vector3 = bx * Vector3(float(sa[0]), 0.0, float(sa[1]))
		var face: Vector3 = bx * Vector3(float(fa[0]), 0.0, float(fa[1]))
		var top := deck_y + 0.02          # on a plate, like the spawn (the validator's V7)
		boxes.append({ "id": "salesman_plate", "zone": "landing_bay", "kind": "pad", "standable": true, "hidden": true,
			"min": [at.x - 1.0, deck_y, at.z - 1.0], "max": [at.x + 1.0, top, at.z + 1.0] })
		markers.append({ "id": str(sale.get("npc", "t99")), "pos": [at.x, top, at.z], "role": "interact",
			"face": [face.x, top, face.z] })
	# Issue #643: the vendors' markers at their booths in the favela, each on a
	# hidden plate (the validator's V7), as the salesman's.
	for v in h.favela_vendors():
		var va: Vector3 = xf * (v.at as Vector3)
		var vtop := va.y + 0.02
		boxes.append({ "id": "plate_" + str(v.marker), "zone": "landing_bay", "kind": "pad", "standable": true, "hidden": true,
			"min": [va.x - 0.5, va.y, va.z - 0.5], "max": [va.x + 0.5, vtop, va.z + 0.5] })
		markers.append({ "id": str(v.marker), "pos": [va.x, vtop, va.z], "role": "interact" })
	# The cantina owner behind the top floor's bar (cantina_bar), her bar front
	# before it (ConversationHost's TalkSpot), and the rooms a smuggling drop can
	# lie in (drop_rooms; content/core/pickups/<town>.json names them), each on a
	# hidden plate (the validator's V7).
	var bar := h.cantina_bar()
	if not bar.is_empty():
		var oa: Vector3 = xf * (bar.owner as Vector3)
		var fa: Vector3 = xf * (bar.front as Vector3)
		var cc: Dictionary = h.cfg.get("cantina", {})
		for pair in [["cantina_owner", oa], ["bar_front", fa]]:
			var q: Vector3 = pair[1]
			boxes.append({ "id": "plate_" + str(pair[0]), "zone": "landing_bay", "kind": "pad", "standable": true, "hidden": true,
				"min": [q.x - 0.5, q.y, q.z - 0.5], "max": [q.x + 0.5, q.y + 0.02, q.z + 0.5] })
		var owner := { "id": "cantina_owner", "pos": [oa.x, oa.y + 0.02, oa.z], "role": "npc", "npc": "cantina_owner",
			"face": [fa.x, oa.y + 0.02, fa.z] }
		if cc.has("look"):
			owner["look"] = str(cc.look)
		if str(world.get("planet", "")) != "":
			owner["planet"] = str(world.planet)       # issue #75: her own Oda (PlanetOwner)
		markers.append(owner)
		markers.append({ "id": "bar_front", "pos": [fa.x, fa.y + 0.02, fa.z], "role": "interact" })
	for r in h.drop_rooms():
		var ra: Vector3 = xf * (r.at as Vector3)
		boxes.append({ "id": "plate_" + str(r.marker), "zone": "landing_bay", "kind": "pad", "standable": true, "hidden": true,
			"min": [ra.x - 0.5, ra.y, ra.z - 0.5], "max": [ra.x + 0.5, ra.y + 0.02, ra.z + 0.5] })
		markers.append({ "id": str(r.marker), "pos": [ra.x, ra.y + 0.02, ra.z], "role": "interact" })
	var x0 := minf(c.x - hx, sp_at.x - 1.0) - 2.0
	var x1 := maxf(c.x + hx, sp_at.x + 1.0) + 2.0
	var z0 := minf(c.z - hz, sp_at.z - 1.0) - 2.0
	var z1 := maxf(c.z + hz, sp_at.z + 1.0) + 2.0
	for b in boxes:
		x0 = minf(x0, float(b.min[0]) - 2.0)
		x1 = maxf(x1, float(b.max[0]) + 2.0)
		z0 = minf(z0, float(b.min[2]) - 2.0)
		z1 = maxf(z1, float(b.max[2]) + 2.0)
	for m in markers:
		x0 = minf(x0, float(m.pos[0]) - 2.0)
		x1 = maxf(x1, float(m.pos[0]) + 2.0)
		z0 = minf(z0, float(m.pos[2]) - 2.0)
		z1 = maxf(z1, float(m.pos[2]) + 2.0)
	return {
		"id": town_id,
		"kind": "station",
		"units": "meters",
		"note": "Made by StationHull.town_for: this planet's town is the space station's bay.",
		"bounds": { "min": [x0, z0], "max": [x1, z1] },
		"player_clearance": 0.6,
		"walk_speed_hint": 4.5,
		"blocking_kinds": ["wall", "solid", "cover", "counter", "ship"],
		"zones": [{ "id": "landing_bay", "min": [x0, z0], "max": [x1, z1] }],
		"boxes": boxes,
		"markers": markers,
		"routes": [],
		"garrison": {},
		"locals": {},
		"counts": { "guards": 0, "residents": 0, "roamers": 0, "stalls": 0, "merchants": 0, "bays": h.pads().size() },
		"club": {},
		"station_town": str(lm.get("id", "")),
		"salesman": str(sale.get("npc", "")),
	}


## The centre of the ball planet `planet_id` is near, in its own scene's
## coordinates (PlanetGen.neighbours: the one marked parent), or null.
static func _parent_center(planet_id: String):
	if planet_id == "":
		return null
	for n in PlanetGen.neighbours(planet_id):
		if bool(n.get("parent", false)):
			return n.at
	return null


## The bay's way out to space, in the station's frame (level).
func bay_out() -> Vector3:
	if bay.is_empty():
		return Vector3.LEFT
	return (bay.xf as Transform3D).basis.x


## Register the station with the world's ground (WorldGround, for a landmark of kind
## "station"): every part as a box in its own frame (drawn by SpaceStation, not the
## landmark look), its frame on each so the scene finds it again (frame()), and its
## gravity. Nothing on a world with no ball.
static func add_to_ground(ground: WorldGround, lm: Dictionary) -> void:
	var sp := ground.sphere()
	var h := for_id(str(lm.get("station", "")))
	if sp == null or h == null:
		return
	var xf := h.frame_for(sp, lm, ground.world)
	var prefix := str(lm.get("id", h.id)) + "/"
	for p in h.parts:
		if str(p.kind) == "decor":
			continue
		ground.add_box(prefix + str(p.id), str(p.kind), -(p.size as Vector3) * 0.5, (p.size as Vector3) * 0.5,
			"", false, xf * (p.xf as Transform3D))
		ground.boxes[-1]["station_frame"] = xf
	sp.add_gravity_zone(xf, h.gravity_box())
	# Issue #317: the wrecks adrift in the belt under it (its "belt" block), each with
	# the station's own up round it (out past the giant's flat top the ball's up leans
	# a long way). Left for later like the ground's own wrecks on a no-fade handoff.
	for w in BeltWrecks.layout(h):
		sp.add_gravity_zone(xf * BeltWrecks.zone_frame(w), BeltWrecks.zone_box(w))
	for wl in BeltWrecks.landmarks(h, xf):
		if ground.defer_kinds.has("wreck"):
			ground.deferred.append(wl)
		else:
			StarcruiserWreck.add_to_ground(ground, wl)


## A landmark's station frame from the ground's boxes, or identity when it is not there.
static func frame(ground: WorldGround, landmark_id: String) -> Transform3D:
	if ground == null:
		return Transform3D.IDENTITY
	for b in ground.boxes:
		if b.has("station_frame") and str(b.id).begins_with(landmark_id + "/"):
			return b.station_frame
	return Transform3D.IDENTITY


## Every station landmark in a world (content/core/worlds/*.json or a planet's).
static func landmarks(world: Dictionary) -> Array:
	return (world.get("landmarks", []) as Array).filter(func(lm): return str(lm.get("kind", "")) == LANDMARK_KIND)


# ------------------------------------------------------------------ places

## The landing pads: { id, at: Vector3 (on the deck, station frame), yaw (nose out),
## radius, local (its [out, across] in the bay), ship (the ship parked on it, or "") }.
func pads() -> Array:
	var out: Array = []
	if bay.is_empty():
		return out
	var bx: Transform3D = bay.xf
	var yaw := atan2(-bay_out().x, -bay_out().z)     # a ship's nose is its -z
	for p in cfg.get("pads", []):
		var a: Array = p.get("at", [0, 0])
		out.append({ "id": str(p.get("id", "")), "at": bx * Vector3(float(a[0]), 0.0, float(a[1])), "yaw": yaw,
			"radius": float(p.get("radius", 12.0)), "local": Vector2(float(a[0]), float(a[1])),
			"ship": str(p.get("ship", "")), "free": bool(p.get("free", false)) })
	return out


func pad(pad_id: String) -> Dictionary:
	for p in pads():
		if p.id == pad_id:
			return p
	return {}


func dock_pad() -> Dictionary:
	return pad(str(cfg.get("dock", {}).get("pad", "dock")))


## Where a walker is put back aboard: on the deck beside the dock pad, toward the back.
func spawn_point() -> Vector3:
	var p := dock_pad()
	if p.is_empty():
		return Vector3(0, 0.2, 0)
	return (bay.xf as Transform3D) * Vector3((p.local as Vector2).x - 18.0, 0.2, (p.local as Vector2).y)


## The F11 map's side view of the station (StationMapView): each place you can set
## a waypoint on, { id, tower, rect: Rect2 in (x, y) of the station's frame (seen
## from the side, +z toward you), at: Vector3 (where the pointer goes, on its
## floor) }: the landing bay (its deck beside the dock pad), then every floor of
## every tower (on its walkway where a bridge from the elevator lands).
func map_places() -> Array:
	var out: Array = []
	if not bay.is_empty():
		var bc: Vector2 = bay.c
		var br := float(bay.r)
		out.append({ "id": "bay", "tower": "", "rect": Rect2(bc.x - br, 0.0, br * 2.0, float(bay.height)), "at": spawn_point() })
	for t in towers:
		var c: Vector2 = t.c
		for i in (t.floors as Array).size():
			var f: Dictionary = t.floors[i]
			var a := float(bridge_angles(i)[0])
			var w := c + Vector2(cos(a), sin(a)) * (gap_r + walk * 0.5)
			out.append({ "id": str(f.id), "tower": str(t.id), "rect": Rect2(c.x - float(f.r), float(f.y) - plate, float(f.r) * 2.0, floor_h + plate * 2.0),
				"at": Vector3(w.x, float(f.y) + 1.0, w.y) })
	return out


## A map place's point (station frame), or INF. "<floor>.<k>" is room k of that
## floor (floor_rooms), in its middle.
func map_place(place_id: String) -> Vector3:
	if place_id.contains("."):
		var fid := place_id.get_slice(".", 0)
		var k := int(place_id.get_slice(".", 1))
		for t in towers:
			for i in (t.floors as Array).size():
				if str(t.floors[i].id) != fid:
					continue
				for rm in floor_rooms(t, i):
					if int(rm.k) == k:
						var a := float(rm.a)
						var m := (float(rm.r0) + float(rm.r1)) * 0.5
						var c: Vector2 = t.c
						return Vector3(c.x + cos(a) * m, float(t.floors[i].y) + 1.0, c.y + sin(a) * m)
		return Vector3.INF
	for p in map_places():
		if str(p.id) == place_id:
			return p.at
	return Vector3.INF


## The rooms round floor `i` of tower `t`, with what each one is, as the fill
## dresses them (StationFill, StationRemnant): [{ k, a, half, r0 (its door),
## r1 (its window), open, use }]. The Remnant's deck takes its uses from the
## config's "remnant" rooms, in turn; a floor whose fill block lists "rooms" gives
## them to its open rooms in turn; an open room with neither is a "suite", a shut
## one someone's locked "home". [] for an open floor (the markets, the favela).
func floor_rooms(t: Dictionary, i: int) -> Array:
	var f: Dictionary = t.floors[i]
	var list: Array = rooms_of(str(t.id), str(f.id))
	var out: Array = []
	if list.is_empty():
		return out
	var rc: Dictionary = cfg.get("remnant", {})
	var remnant := str(rc.get("tower", "")) == str(t.id) and str(rc.get("floor", "")) == str(f.id)
	var uses: Array = rc.get("rooms", []) if remnant else cfg.get("fill", {}).get("floors", {}).get(str(f.id), {}).get("rooms", [])
	var r0 := gap_r + walk + 0.4
	var r1 := float(f.r) - WALL
	var n := 0
	for k in list.size():
		var room: Dictionary = list[k]
		var open := bool(room.open)
		var use := "home"
		if remnant and not uses.is_empty():
			use = str(uses[k % uses.size()])
		elif open:
			use = str(uses[n % uses.size()]) if not uses.is_empty() else "suite"
			n += 1
		out.append({ "k": k, "a": float(room.a), "half": float(room.half), "r0": r0, "r1": r1, "open": open, "use": use })
	return out


## The cantina owner's spot behind the bar of the top floor's first cantina and
## the bar front before it, in the station's frame: { owner, front } (owner and
## front Vector3s on the floor), or {} with no cantina. The station config's
## "cantina" block says which floor ("floor") and how far from the wall each
## stands ("owner", "front": metres into the room from the wall, past the back
## bar and the stools).
func cantina_bar() -> Dictionary:
	var cc: Dictionary = cfg.get("cantina", {})
	if cc.is_empty():
		return {}
	for t in towers:
		for i in (t.floors as Array).size():
			var f: Dictionary = t.floors[i]
			if str(f.id) != str(cc.get("floor", "top")):
				continue
			for room in floor_rooms(t, i):
				if not bool(room.open) or str(room.use) != "cantina":
					continue
				var half := float(room.half)
				var x := float(room.r0) + BAR_IN + BAR_LEN * cos(half) * 0.5
				var wall_z := x * tan(half) - (INNER_WALL * 0.5) / cos(half)
				var at := Transform3D(Basis(Vector3(cos(float(room.a)), 0, sin(float(room.a))), UP,
					Vector3(cos(float(room.a)), 0, sin(float(room.a))).cross(UP)), Vector3(t.c.x, float(f.y), t.c.y))
				var wall := at * Transform3D(Basis(UP, half), Vector3(x, 0, -wall_z))   # side -1's wall, z into the room
				return { "owner": wall * Vector3(0, 0, float(cc.get("owner", 1.25))),
					"front": wall * Vector3(0, 0, float(cc.get("front", 3.4))) }
	return {}


## The open rooms a smuggling drop can lie in, in the station's frame: a
## spot `in_m` metres in from each one's door on its middle line, keyed
## "room_<floor id>_<k>" (the town's markers: town_for), with its use. The
## station config's "drop_rooms": { floor id: [the uses that take drops] }.
func drop_rooms() -> Array:
	var want: Dictionary = cfg.get("drop_rooms", {})
	var in_m := float(want.get("in_m", 3.0))
	var out: Array = []
	for t in towers:
		for i in (t.floors as Array).size():
			var f: Dictionary = t.floors[i]
			var uses: Array = want.get(str(f.id), [])
			if uses.is_empty():
				continue
			for room in floor_rooms(t, i):
				if not bool(room.open) or not uses.has(str(room.use)):
					continue
				var d := Vector3(cos(float(room.a)), 0, sin(float(room.a)))
				out.append({ "marker": "room_%s_%d" % [f.id, int(room.k)], "use": str(room.use), "floor": str(f.id),
					"at": Vector3(t.c.x, float(f.y), t.c.y) + d * (float(room.r0) + in_m) })
	return out


## Where the tunnels leave floor `i` of tower `t`: [{ a (round its middle), to (the
## tower or "bay" at the far end) }].
func floor_exits(t: Dictionary, i: int) -> Array:
	var out: Array = []
	var y := float(t.floors[i].y)
	var c: Vector2 = t.c
	for tn in tunnels:
		if absf(float(tn.y) - y) > 1.0:
			continue
		var xf: Transform3D = tn.xf
		var s := Vector2(xf.origin.x, xf.origin.z)
		var e3 := xf * Vector3(float(tn.length), 0, 0)
		var e := Vector2(e3.x, e3.z)
		if str(tn.from) == str(t.id):
			out.append({ "a": (s - c).angle(), "to": str(tn.to) })
		elif str(tn.to) == str(t.id):
			out.append({ "a": (e - c).angle(), "to": str(tn.from) })
	return out


## The elevator's stops in each tower: { tower, c: Vector2, stops: [y, ...] }.
func elevators() -> Array:
	var out: Array = []
	for t in towers:
		var ys: Array = t.floors.map(func(f): return float(f.y))
		if ys.size() >= 2:
			out.append({ "tower": str(t.id), "c": t.c, "stops": ys })
	return out


## Which way a floor's bridges run: along x (east-west) or z (north-south),
## alternating floor by floor from the bottom.
static func bridge_angles(floor_index: int) -> Array:
	return [PI * 0.5, PI * 1.5] if floor_index % 2 == 0 else [0.0, PI]


## Issue #643: the three vendors' booths in the favela (its fill block's
## "vendors": [{ marker, kind, a_deg, ring }]): [{ marker, kind, a, r, ring, face,
## d, w, at }], `at` where the keeper stands behind the counter (the station's
## frame). StationFill builds the booths there and town_for puts the vendors'
## markers on the same spots, so the gear trader, the fence and the droid
## merchant trade there as in town.
func favela_vendors() -> Array:
	var out: Array = []
	var floors: Dictionary = cfg.get("fill", {}).get("floors", {})
	for fid in floors:
		var fc: Dictionary = floors[fid]
		var list: Array = fc.get("vendors", [])
		if list.is_empty():
			continue
		for t in towers:
			for f in t.floors:
				if str(f.id) != str(fid):
					continue
				var rings: Array = fc.get("rings", [])
				var c: Vector2 = t.c
				for v in list:
					var ri := int(v.get("ring", 0))
					if ri < 0 or ri >= rings.size():
						continue
					var r := float(rings[ri].get("r", 30.0))
					var face := str(rings[ri].get("face", "in"))
					var d := float(v.get("depth", 3.2))
					var a := deg_to_rad(float(v.get("a_deg", 0.0)))
					var kr := r + (d * 0.5 - 1.2) * (1.0 if face == "out" else -1.0)
					out.append({ "marker": str(v.get("marker", "")), "kind": str(v.get("kind", "")), "a": a, "r": r, "ring": ri,
						"face": face, "d": d, "w": float(v.get("width", 4.0)),
						"at": Vector3(c.x + cos(a) * kr, float(f.y), c.y + sin(a) * kr) })
	return out


## Inside the walkable interior (a floor, the shaft and the gap's tube, a tunnel, the bay), in
## the station's frame.
func aboard(local: Vector3) -> bool:
	for t in towers:
		var c: Vector2 = t.c
		var d := Vector2(local.x - c.x, local.z - c.y).length()
		var fl: Array = t.floors
		for f in fl:
			if d <= float(f.r) and local.y >= float(f.y) - 2.0 and local.y <= float(f.y) + floor_h + 0.5:
				return true
		if not fl.is_empty() and d <= gap_r and local.y >= float(fl[0].y) - 2.0 \
				and local.y <= float(fl[-1].y) + floor_h + 0.5:
			return true
	for tn in tunnels:
		var l := (tn.xf as Transform3D).affine_inverse() * local
		if l.x >= -1.0 and l.x <= float(tn.length) + 1.0 and absf(l.z) <= tunnel_w * 0.5 + 0.5 \
				and l.y >= -2.0 and l.y <= tunnel_h + 0.5:
			return true
	if not bay.is_empty():
		var c: Vector2 = bay.c
		if Vector2(local.x - c.x, local.z - c.y).length() <= float(bay.r) + 0.5 \
				and local.y >= -2.0 and local.y <= float(bay.height):
			return true
	return false


## The points the docking autopilot flies through from `local` (the station's frame):
## round the towers first when starting behind the bay's mouth (over them from
## above their middle, under them from below), out off the mouth at hold height,
## in over the apron, and to a stop over the dock pad.
func dock_path(local: Vector3) -> Array:
	var dc: Dictionary = cfg.get("dock", {})
	var p := dock_pad()
	if bay.is_empty() or p.is_empty():
		return []
	var bx: Transform3D = bay.xf
	var lp: Vector2 = p.local
	var hold := float(dc.get("hold_y", 9.0))
	var off := float(bay.r) + float(dc.get("approach", 220.0))
	var b := bx.affine_inverse() * local
	var out: Array = []
	if b.x < float(bay.r) + 40.0:
		var mid := (top_y() + bottom_y()) * 0.5
		# Issue #317: with wrecks hanging in the belt under it, never under the towers
		# (the way under runs into them): over.
		var over := local.y >= mid or not BeltWrecks.cfg_of(self).is_empty()
		var y := maxf(local.y, float(dc.get("over_y", 150.0))) if over else minf(local.y, float(dc.get("under_y", -110.0)))
		out.append(Vector3(local.x, y, local.z))
		var o := bx * Vector3(off, 0.0, lp.y)
		out.append(Vector3(o.x, y, o.z))
	out.append(bx * Vector3(off, hold, lp.y))
	out.append(bx * Vector3(float(bay.r) + float(bay.apron) + 6.0, hold, lp.y))
	out.append(bx * Vector3(lp.x, hold, lp.y))
	return out


## The curved shield across the bay's round mouth, in the station's frame: { xf (its
## middle, x out of the mouth), size (its box: x the arc's bulge, y its height, z its
## chord), r (the wall's radius, from the bay's middle), half (the mouth's half angle),
## pieces: [{ xf, size }] (thin boxes along the arc, for its collider) }. Its own
## points: (r cos(t) - xf's x, y, r sin(t)) for t across the mouth, in the bay's frame
## shifted to xf.
func shield() -> Dictionary:
	if bay.is_empty():
		return {}
	var h := float(bay.height)
	var r := float(bay.r) + 0.5
	var half := float(bay.mouth)
	var mid := r * (1.0 + cos(half)) * 0.5
	var bx: Transform3D = bay.xf
	var pieces: Array = []
	var n := 10
	for k in n:
		var t := -half + (k + 0.5) * 2.0 * half / n
		var x := Vector3(cos(t), 0, sin(t))
		var w := 2.0 * r * tan(half / n) + 0.2
		pieces.append({ "xf": bx * Transform3D(Basis(x, UP, x.cross(UP)), x * r + Vector3(0, h * 0.5, 0)), "size": Vector3(0.4, h, w) })
	return { "xf": bx * Transform3D(Basis.IDENTITY, Vector3(mid, h * 0.5, 0)), "r": r, "half": half,
		"size": Vector3(r * (1.0 - cos(half)) + 0.4, h, 2.0 * r * sin(half)), "pieces": pieces }


# ------------------------------------------------------------------ reading

func _read_bay(b: Dictionary) -> void:
	bay = {}
	if b.is_empty():
		return
	var from := tower(str(b.get("from", "")))
	var at: Array = b.get("at", [-120, 0])
	var c := Vector2(float(at[0]), float(at[1]))
	var dir := Vector2(-1, 0)
	if not from.is_empty() and (c - (from.c as Vector2)).length() > 0.1:
		dir = (c - (from.c as Vector2)).normalized()
	var x := Vector3(dir.x, 0, dir.y)
	bay = { "xf": Transform3D(Basis(x, UP, x.cross(UP)), Vector3(c.x, 0, c.y)), "c": c, "dir": dir,
		"r": float(b.get("radius", 38.0)), "mouth": deg_to_rad(float(b.get("mouth_deg", 70.0))) * 0.5,
		"height": float(b.get("height", 30.0)), "apron": float(b.get("apron", 12.0)), "from": str(b.get("from", "")) }


func _read_tunnels(list: Array) -> void:
	tunnels = []
	for tn in list:
		var a := tower(str(tn.get("from", "")))
		var y := float(tn.get("y", 0.0))
		var fa := floor_at(a, y)
		if fa.is_empty():
			push_warning("StationHull %s: tunnel %s has no floor at %.0f in %s" % [id, str(tn.get("id", "")), y, str(tn.get("from", ""))])
			continue
		var ca: Vector2 = a.c
		var start := Vector2.ZERO
		var end := Vector2.ZERO
		var to_id := str(tn.get("to", ""))
		if to_id == "bay":
			if bay.is_empty():
				continue
			var dir: Vector2 = bay.dir
			start = ca + dir * (float(fa.r) - 0.4)
			end = (bay.c as Vector2) - dir * (float(bay.r) - 0.3)
		else:
			var b := tower(to_id)
			var fb := floor_at(b, y)
			if fb.is_empty():
				push_warning("StationHull %s: tunnel %s has no floor at %.0f in %s" % [id, str(tn.get("id", "")), y, to_id])
				continue
			var dir := ((b.c as Vector2) - ca).normalized()
			start = ca + dir * (float(fa.r) - 0.4)
			end = (b.c as Vector2) - dir * (float(fb.r) - 0.4)
		var d := (end - start)
		var x := Vector3(d.x, 0, d.y).normalized()
		tunnels.append({ "id": str(tn.get("id", "")), "from": str(tn.get("from", "")), "to": to_id, "y": y,
			"xf": Transform3D(Basis(x, UP, x.cross(UP)), Vector3(start.x, y, start.y)), "length": d.length() })


## The angles (round tower `t`'s middle, 0 = +x, PI/2 = +z) where tunnels leave its
## floor at `y` (what a floor's furniture keeps clear).
func door_angles(t: Dictionary, y: float) -> Array:
	return _door_angles(t, y)


func _door_angles(t: Dictionary, y: float) -> Array:
	var out: Array = []
	var c: Vector2 = t.c
	for tn in tunnels:
		if absf(float(tn.y) - y) > 1.0:
			continue
		var xf: Transform3D = tn.xf
		var s := Vector2(xf.origin.x, xf.origin.z)
		var e3 := xf * Vector3(float(tn.length), 0, 0)
		var e := Vector2(e3.x, e3.z)
		if str(tn.from) == str(t.id):
			out.append((s - c).angle())
		elif str(tn.to) == str(t.id):
			out.append((e - c).angle())
	return out


# ------------------------------------------------------------------ building

## The rooms of floor `floor_id` in tower `tower_id` that have a door on the
## walkway: { a, half, open } (see `rooms`), round the floor from angle 0.
func rooms_of(tower_id: String, floor_id: String) -> Array:
	return rooms.get(tower_id + "/" + floor_id, [])


## The corridors to the tunnels on floor `floor_id` of tower `tower_id` (see
## `corridors`).
func corridors_of(tower_id: String, floor_id: String) -> Array:
	return corridors.get(tower_id + "/" + floor_id, [])


func _build() -> void:
	parts = []
	doors = []
	hatches = []
	drop_shield = {}
	floor_hatches = []
	rooms = {}
	corridors = {}
	tubes = []
	gap_shields = []
	ladders = []
	for t in towers:
		var fl: Array = t.floors
		for i in fl.size():
			_floor(t, i)
		_tower_dressing(t)
	for tn in tunnels:
		_tunnel(tn)
	_bay()
	_built = true


func _add(pid: String, xf: Transform3D, size: Vector3, kind: String, finish: String) -> void:
	parts.append({ "id": pid, "xf": xf, "size": size, "kind": kind, "finish": finish })


## A box of `size` centred on `at`, its x along angle `a` (round the station's y).
func _at_angle(pid: String, at: Vector3, a: float, size: Vector3, kind: String, finish: String) -> void:
	var x := Vector3(cos(a), 0, sin(a))
	_add(pid, Transform3D(Basis(x, UP, x.cross(UP)), at), size, kind, finish)


## An annulus round `c` (x, z) from r0 to r1, between y0 and y1, as boxes no wider
## than one segment each, with `gaps` ([angle, half width in metres at the middle
## radius]) left open. Each box spans r0 to r1 along its middle angle; its sides
## meet the next box's at r1 (inside that they overlap, never open).
func _ring(pid: String, c: Vector2, r0: float, r1: float, y0: float, y1: float, kind: String, finish: String,
		gaps: Array = [], n: int = -1) -> void:
	var count := n if n > 0 else seg
	var step := TAU / count
	var rm := maxf((r0 + r1) * 0.5, 0.5)
	var spans: Array = [Vector2(0.0, TAU)]
	for g in gaps:
		var half := float(g[1]) / rm
		var a := fposmod(float(g[0]), TAU)
		spans = _cut(spans, a - half, a + half)
	var k := 0
	for s: Vector2 in spans:
		var pieces := maxi(1, ceili((s.y - s.x) / step - 0.001))
		var da := (s.y - s.x) / pieces
		for j in pieces:
			var m := s.x + da * (j + 0.5)
			var w := 2.0 * r1 * tan(da * 0.5)
			var at := Vector3(c.x + cos(m) * (r0 + r1) * 0.5, (y0 + y1) * 0.5, c.y + sin(m) * (r0 + r1) * 0.5)
			_at_angle("%s_%d" % [pid, k], at, m, Vector3(r1 - r0, y1 - y0, w), kind, finish)
			k += 1


## The spans left of `spans` (angles 0..TAU) with [a0, a1] taken out (wrapping).
static func _cut(spans: Array, a0: float, a1: float) -> Array:
	var cuts: Array = []
	if a0 < 0.0:
		cuts = [Vector2(a0 + TAU, TAU), Vector2(0.0, a1)]
	elif a1 > TAU:
		cuts = [Vector2(a0, TAU), Vector2(0.0, a1 - TAU)]
	else:
		cuts = [Vector2(a0, a1)]
	var out := spans
	for cut: Vector2 in cuts:
		var next: Array = []
		for s: Vector2 in out:
			if cut.y <= s.x or cut.x >= s.y:
				next.append(s)
				continue
			if cut.x > s.x + 0.0001:
				next.append(Vector2(s.x, cut.x))
			if cut.y < s.y - 0.0001:
				next.append(Vector2(cut.y, s.y))
		out = next
	return out


## A straight box along angle `a` from `c`, from r0 to r1 out, `width` across,
## `side` metres to the left of the line (along +z of its frame).
func _radial(pid: String, c: Vector2, a: float, r0: float, r1: float, y0: float, y1: float, width: float,
		kind: String, finish: String, side := 0.0) -> void:
	var dir := Vector3(cos(a), 0, sin(a))
	var at := Vector3(c.x, (y0 + y1) * 0.5, c.y) + dir * (r0 + r1) * 0.5 + dir.cross(UP) * side
	_at_angle(pid, at, a, Vector3(r1 - r0, y1 - y0, width), kind, finish)


## One round floor of tower `t`: its plate, the glass floor over the gap, the
## ceiling (and the shield round the gap up to the next floor, or the skylight on top), the glass
## outer wall with doors to its tunnels, the railing and bridges round the gap,
## the elevator shaft with its doors, and the rooms.
func _floor(t: Dictionary, i: int) -> void:
	var fl: Array = t.floors
	var f: Dictionary = fl[i]
	var c: Vector2 = t.c
	var y := float(f.y)
	var r := float(f.r)
	var top := i == fl.size() - 1
	var pre := "%s_%s" % [str(t.id), str(f.id)]
	var doors_at := _door_angles(t, y)
	var door_gaps: Array = doors_at.map(func(a): return [a, tunnel_w * 0.5])
	var ceil_y := y + floor_h
	# The plate, the gap's shield floor (the shaft's own floor at the bottom). Issue
	# #603: the gap is not glass you stand on but a shield you drop through, floor
	# after floor, out under the station from the lowest one (as the tunnels' hatches).
	# Issue #317: the floor with the belt's drop hatch lays its plate after its rooms
	# (_hatch_plate: the hatch is in one of them), round the hole.
	var hatch_here := _hatch_floor(t, i)
	var fh: Dictionary = gantry_hatch(t, i)
	if hatch_here:
		pass
	elif fh.is_empty():
		_ring(pre + "_plate", c, gap_r, r, y - plate, y, "floor", "deck")
	else:
		_gantry_hatch(t, pre, c, r, y, fh)
	gap_shields.append({ "tower": str(t.id), "floor": i, "c": c, "r0": shaft_r, "r1": gap_r, "y": y - 0.05 })
	if i == 0:
		_ring(pre + "_pit", c, 0.0, shaft_r, y - plate, y, "floor", "deck", [], 12)
	# A glowing band round the plate's edge outside, and the underside's trim.
	_ring(pre + "_edge_glow", c, r + 0.05, r + 0.35, y - 0.75, y - 0.45, "decor", "glow")
	_ceiling(t, i, pre, ceil_y)
	if top and bool(f.get("roof_ladder", false)):
		_roof_ladder(t, i, pre, ceil_y)
	# Issue #702: out on this floor's roof, a low rail round its edge (the roof walk's
	# own finish, 24 boxes in the station's one body): you stop there, not fall off.
	_ring(pre + "_roof_rail", c, r - 0.3, r, ceil_y + plate, ceil_y + plate + RAIL_H, "solid", "rail", [], 24)
	if top:
		# Over the top floor's gap, a shield too: jetpack up through it onto the roof.
		gap_shields.append({ "tower": str(t.id), "floor": i, "c": c, "r0": shaft_r, "r1": gap_r, "y": ceil_y + 0.15 })
		_ring(pre + "_shaft_cap", c, 0.0, shaft_r, ceil_y, ceil_y + plate, "solid", "hull", [], 12)
	else:
		# Round the gap between this floor and the next: a shield, not glass. It keeps
		# the air in and lets you through: jump the railing onto the gap's glass,
		# jetpack up through the ceiling's hole and out through the shield, and you
		# are outside on this floor's roof (on_roof), as on a tunnel's roof walk.
		var next_y := float(fl[i + 1].y) - plate
		# No ribs round it: dark trim rings there read as black bands across the shield.
		tubes.append({ "tower": str(t.id), "floor": i, "c": c, "r": gap_r, "y0": ceil_y, "y1": next_y })
	# The outer wall: a band of hull, tall glass, a band of hull, with lintels over the
	# tunnels' doors; mullions on the joints.
	var ro := r - WALL * 0.5
	var ri := r + WALL * 0.5
	_ring(pre + "_window", c, ro, ri, y, ceil_y, "solid", "glass", door_gaps)       # the collider: one box a segment
	_ring(pre + "_wall_base", c, ro - 0.05, ri + 0.05, y, y + 1.2, "decor", "hull", door_gaps)
	_ring(pre + "_wall_top", c, ro - 0.05, ri + 0.05, ceil_y - 1.0, ceil_y, "decor", "hull", door_gaps)
	for a in doors_at:
		var half := (tunnel_w * 0.5 + 0.3) / r
		_ring(pre + "_lintel_%d" % int(rad_to_deg(a)), c, ro, ri, y + tunnel_h, ceil_y, "solid", "hull",
			[[a + PI, PI * r - tunnel_w * 0.5 - 0.3]], maxi(1, ceili(half * 2.0 / (TAU / seg))))
	for k in seg:
		var a := TAU * k / seg
		var blocked := false
		for d in doors_at:
			if absf(wrapf(a - float(d), -PI, PI)) * r < tunnel_w * 0.5 + 0.5:
				blocked = true
		if not blocked:
			_radial("%s_mullion_%d" % [pre, k], c, a, r + 0.1, r + 0.5, y + 1.2, ceil_y - 1.0, 0.35, "decor", "trim")
	# The railing round the gap, open where the bridges cross; the bridges.
	var bridges := bridge_angles(i)
	var rail_gaps: Array = bridges.map(func(a): return [a, 1.7])
	_ring(pre + "_rail", c, gap_r - 0.1, gap_r + 0.1, y, y + RAIL_H, "solid", "rail", rail_gaps, 32)
	_ring(pre + "_rail_top", c, gap_r - 0.14, gap_r + 0.14, y + RAIL_H, y + RAIL_H + 0.08, "decor", "glow", rail_gaps, 32)
	for a in bridges:
		_radial("%s_bridge_%d" % [pre, int(rad_to_deg(a))], c, a, shaft_r, gap_r + 0.6, y, y + 0.08, 3.2, "floor", "grate")
		for side: float in [-1.6, 1.6]:
			_radial("%s_bridge_rail_%d_%d" % [pre, int(rad_to_deg(a)), int(side)], c, a, shaft_r + 0.4, gap_r - 0.1,
				y, y + RAIL_H, 0.12, "solid", "rail", side)
	# The shaft: glass round the car, doors at the bridges' ends, a full ring above
	# them up to the next floor (or the cap).
	var el: Dictionary = cfg.get("elevator", {})
	var dw := float(el.get("door_width", 3.2))
	var dh := float(el.get("door_height", 4.0))
	var shaft_top := ceil_y if top else float(fl[i + 1].y)
	_ring(pre + "_shaft", c, shaft_r - GLASS * 0.5, shaft_r + GLASS * 0.5, y, y + dh, "solid", "glass",
		bridges.map(func(a): return [a, dw * 0.5]), 24)
	_ring(pre + "_shaft_up", c, shaft_r - GLASS * 0.5, shaft_r + GLASS * 0.5, y + dh, shaft_top, "solid", "glass", [], 24)
	_ring(pre + "_shaft_frame", c, shaft_r + 0.15, shaft_r + 0.4, y + dh, y + dh + 0.35, "decor", "trim", [], 24)
	for a in bridges:
		var dir := Vector3(cos(a), 0, sin(a))
		var x := dir
		doors.append({ "tower": str(t.id), "floor": i, "size": Vector3(GLASS, dh, dw),
			"xf": Transform3D(Basis(x, UP, x.cross(UP)), Vector3(c.x, y + dh * 0.5, c.y) + dir * shaft_r) })
	if bool(f.rooms):
		_rooms(t, i, doors_at)
	if hatch_here:
		_hatch_plate(t, i)


# ------------------------------------------------------------------ the drop hatch (issue #317)

## Whether tower `t`'s floor `i` is the one the belt's drop hatch is in.
func _hatch_floor(t: Dictionary, i: int) -> bool:
	var hc: Dictionary = cfg.get("belt", {}).get("hatch", {})
	return not hc.is_empty() and str(hc.get("tower", "")) == str(t.id) \
		and str(hc.get("floor", "")) == str((t.floors as Array)[i].id) and bool((t.floors as Array)[i].rooms)


## Issue #317: the drop hatch over the wrecks in the belt (the station's "belt"
## block, "hatch"): a square hole in the floor of the first room of its floor whose
## fill use is "room" (the engine deck's first cargo hold), halfway from the room's
## door to its window. { tower, floor (index), room (index), a (the room's angle),
## r (out from the tower's middle), at (the middle of the hole, on the floor's top,
## station frame), size (its side), xf (the hole's frame: x out along the room) }, or
## {} with no hatch. A shield closes it (drop_shield): you drop through, the air does not.
func drop_hatch() -> Dictionary:
	var hc: Dictionary = cfg.get("belt", {}).get("hatch", {})
	if hc.is_empty():
		return {}
	var t := tower(str(hc.get("tower", "")))
	if t.is_empty():
		return {}
	var fi := -1
	for i in (t.floors as Array).size():
		if str(t.floors[i].id) == str(hc.get("floor", "")):
			fi = i
	var list := rooms_of(str(t.id), str(hc.get("floor", "")))
	if fi < 0 or list.is_empty():
		return {}
	var f: Dictionary = t.floors[fi]
	var uses: Array = cfg.get("fill", {}).get("floors", {}).get(str(f.id), {}).get("rooms", [])
	var k := 0
	for j in list.size():
		if not uses.is_empty() and str(uses[j % uses.size()]) == str(hc.get("room", "cargo")):
			k = j
			break
	var a := float(list[k].a)
	var r := (gap_r + walk + 0.4 + float(f.r) - WALL) * 0.5
	var c: Vector2 = t.c
	var dir := Vector3(cos(a), 0, sin(a))
	var at := Vector3(c.x, float(f.y), c.y) + dir * r
	return { "tower": str(t.id), "floor": fi, "room": k, "a": a, "r": r, "at": at,
		"size": float(hc.get("size", 4.0)), "xf": Transform3D(Basis(dir, UP, dir.cross(UP)), at) }


## The plate of the hatch's floor: the ring with a wedge left open along the hatch's
## room, and that wedge filled again round the hole (in from it, out from it and
## either side), so the hole is the hatch's square and nothing more.
func _hatch_plate(t: Dictionary, i: int) -> void:
	var f: Dictionary = t.floors[i]
	var c: Vector2 = t.c
	var y := float(f.y)
	var r := float(f.r)
	var pre := "%s_%s" % [str(t.id), str(f.id)]
	var h := drop_hatch()
	if h.is_empty():
		_ring(pre + "_plate", c, gap_r, r, y - plate, y, "floor", "deck")
		return
	var half := float(h.size) * 0.5
	var hr := float(h.r)
	var wedge := (half + 0.3) / (hr - half)        # its half angle: open past the hole's inner corners
	_ring(pre + "_plate", c, gap_r, r, y - plate, y, "floor", "deck", [[float(h.a), wedge * (gap_r + r) * 0.5]])
	var a := float(h.a)
	var wide := 2.0 * r * tan(wedge) + 0.4
	_radial(pre + "_plate_hatch_in", c, a, gap_r, hr - half, y - plate, y, 2.0 * (hr - half) * tan(wedge) + 0.2, "floor", "deck")
	_radial(pre + "_plate_hatch_out", c, a, hr + half, r, y - plate, y, wide, "floor", "deck")
	var side := (wide * 0.5 - half)
	for s: float in [-1.0, 1.0]:
		_radial(pre + "_plate_hatch_side_%d" % int(s), c, a, hr - half - 0.05, hr + half + 0.05, y - plate, y, side, "floor", "deck",
			s * (half + side * 0.5))
	# The shield across it (no collider: SpaceStation draws it, as the tunnels' roofs),
	# and a glowing rim round the hole, on the plate's edge.
	drop_shield = { "xf": (h.xf as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, -plate * 0.5, 0)),
		"size": Vector3(half * 2.0, 0.08, half * 2.0) }
	var hx: Transform3D = h.xf
	for s: float in [-1.0, 1.0]:
		_add(pre + "_hatch_rim_x_%d" % int(s), hx * Transform3D(Basis.IDENTITY, Vector3(s * (half + 0.1), -plate * 0.5, 0)),
			Vector3(0.2, plate + 0.04, half * 2.0 + 0.4), "decor", "glow")
		_add(pre + "_hatch_rim_z_%d" % int(s), hx * Transform3D(Basis.IDENTITY, Vector3(0, -plate * 0.5, s * (half + 0.1))),
			Vector3(half * 2.0, plate + 0.04, 0.2), "decor", "glow")


## Under (or over) the station, seen from above: within `grow` metres of a tower's
## widest floor or the bay (station frame; the tunnels between them are inside that).
func under(local: Vector3, grow: float = 0.0) -> bool:
	for t in towers:
		var r := 0.0
		for f in t.floors:
			r = maxf(r, float(f.r))
		var c: Vector2 = t.c
		if Vector2(local.x - c.x, local.z - c.y).length() <= r + grow:
			return true
	if not bay.is_empty():
		var bc: Vector2 = bay.c
		if Vector2(local.x - bc.x, local.z - bc.y).length() <= float(bay.r) + float(bay.apron) + grow:
			return true
	for tn in tunnels:
		var l := (tn.xf as Transform3D).affine_inverse() * local
		if l.x >= -grow and l.x <= float(tn.length) + grow and absf(l.z) <= tunnel_w * 0.5 + grow:
			return true
	return false


## Over the hatch's hole (station frame, the hole's footprint grown by `grow`).
func over_hatch(local: Vector3, grow: float = 0.0) -> bool:
	var h := drop_hatch()
	if h.is_empty():
		return false
	var l := (h.xf as Transform3D).affine_inverse() * local
	var half := float(h.size) * 0.5 + grow
	return absf(l.x) <= half and absf(l.z) <= half


## Issue #838: a ladder up to the top floor's first ceiling hatch (the floor's
## "roof_ladder": floor_hatch_angles' first), from the walkway to a handhold over the
## roof, up the hole's outer side. You climb it (Ladders, LadderClimb).
func _roof_ladder(t: Dictionary, i: int, pre: String, ceil_y: float) -> void:
	var f: Dictionary = t.floors[i]
	var at := floor_hatch_angles(f)
	if at.is_empty():
		return
	var fh: Dictionary = cfg.get("floor_hatch", {})
	var h0 := gap_r + float(fh.get("from_rail", 1.5))
	var h1 := minf(h0 + float(fh.get("length", 4.0)), gap_r + walk)
	var a: float = at[0]
	var dir := Vector3(cos(a), 0, sin(a))
	var side := dir.cross(UP)
	var b := Basis(dir, UP, side)
	var c: Vector2 = t.c
	var lx := Vector3(c.x, 0, c.y) + dir * (h1 - 0.25)
	var y_floor := float(f.y)
	var top := ceil_y + plate + RAIL_H
	for s: float in [-0.35, 0.35]:
		_add("%s_roof_ladder_rail_%d" % [pre, int(signf(s))], Transform3D(b, lx + side * s + Vector3(0, (y_floor + top) * 0.5, 0)),
			Vector3(0.08, top - y_floor, 0.08), "solid", "rail")
	var rungs := int((top - y_floor) / 0.35)
	for k in rungs:
		_add("%s_roof_ladder_rung_%d" % [pre, k], Transform3D(b, lx + Vector3(0, y_floor + 0.3 + k * 0.35, 0)),
			Vector3(0.06, 0.06, 0.7), "decor", "rail")
	# Climbed from the walkway inside the hole, facing out, onto the roof past it.
	ladders.append(Ladders.spec(lx + Vector3(0, y_floor, 0), dir, ceil_y + plate - y_floor))


## Issue #838: a hatch in a floor's plate (the floor's "gantry_hatch": { a_deg, r,
## width }), down to the tower's skimmer gantry below it: { a, r, hw },
## or {} for none. Only the lowest floor's plate opens to the outside.
func gantry_hatch(t: Dictionary, i: int) -> Dictionary:
	if i != 0:
		return {}
	var fh = (t.floors as Array)[i].get("gantry_hatch", {})
	if not (fh is Dictionary) or (fh as Dictionary).is_empty():
		return {}
	return { "a": deg_to_rad(float(fh.get("a_deg", 0.0))), "r": float(fh.get("r", 25.0)),
		"hw": float(fh.get("width", float(cfg.get("hatch", {}).get("width", 4.0)))) * 0.5 }


## The plate with the hatch cut in it, its shield (drop through it; jetpack back up),
## a rim round it, and a ladder from the gantry below up the hole's outer side to a
## handhold over the floor, climbed as the roof's.
func _gantry_hatch(t: Dictionary, pre: String, c: Vector2, r: float, y: float, fh: Dictionary) -> void:
	var a := float(fh.a)
	var hr := float(fh.r)
	var hw := float(fh.hw)
	_ring(pre + "_plate_in", c, gap_r, hr - hw, y - plate, y, "floor", "deck")
	_ring(pre + "_plate_hatch", c, hr - hw, hr + hw, y - plate, y, "floor", "deck", [[a, hw]])
	_ring(pre + "_plate_out", c, hr + hw, r, y - plate, y, "floor", "deck")
	var dir := Vector3(cos(a), 0, sin(a))
	var side := dir.cross(UP)
	var b := Basis(dir, UP, side)
	var mid := Vector3(c.x, 0, c.y) + dir * hr
	hatches.append({ "tunnel": pre + "_floor", "xf": Transform3D(b, mid + Vector3(0, y - plate * 0.5, 0)), "size": Vector3(hw * 2.0, 0.1, hw * 2.0) })
	for s: float in [-1.0, 1.0]:
		_add("%s_floor_hatch_rim_%d" % [pre, int(s)], Transform3D(b, mid + side * s * (hw + 0.15) + Vector3(0, y + 0.03, 0)),
			Vector3(hw * 2.0 + 0.6, 0.06, 0.3), "decor", "glow")
		_add("%s_floor_hatch_end_%d" % [pre, int(s)], Transform3D(b, mid + dir * s * (hw + 0.15) + Vector3(0, y + 0.03, 0)),
			Vector3(0.3, 0.06, hw * 2.0 + 0.6), "decor", "glow")
	var sk: Dictionary = t.get("skimmer", {})
	var bottom := y - plate - float(sk.get("depth", 20.0)) if not sk.is_empty() else y - plate - 4.0
	var top := y + RAIL_H
	var lx := mid + dir * (hw - 0.25)
	for s: float in [-0.35, 0.35]:
		_add("%s_floor_ladder_rail_%d" % [pre, int(signf(s))], Transform3D(b, lx + side * s + Vector3(0, (bottom + top) * 0.5, 0)),
			Vector3(0.08, top - bottom, 0.08), "solid", "rail")
	var rungs := int((y - plate - bottom) / 0.35)
	for k in rungs:
		_add("%s_floor_ladder_rung_%d" % [pre, k], Transform3D(b, lx + Vector3(0, bottom + 0.3 + k * 0.35, 0)),
			Vector3(0.06, 0.06, 0.7), "decor", "rail")
	# Climbed from the gantry's deck up through the hole, facing out, onto the floor past it.
	ladders.append(Ladders.spec(lx + Vector3(0, bottom, 0), dir, y - bottom))


## Issue #838: the tower's skimmer ("skimmer": { a_deg, r (the gantry's middle round
## the tower), depth (its deck this far under the lowest floor's plate), size: [along,
## across], pipe (the intake's length down toward the clouds), units: [{ style, at:
## [along, across] }] }): a gantry deck hung on two pairs of trusses, railed round,
## the intake pipe down from its middle with a glowing core and a scoop on its end.
## The tanks on it are QuantoniumRefinery's (SpaceStation builds them at
## skimmer_units()); everything here is boxes in the station's one body.
func _skimmer(t: Dictionary) -> void:
	var sk: Dictionary = t.get("skimmer", {})
	if sk.is_empty():
		return
	var g := skimmer_frame(t)
	var size: Array = sk.get("size", [16.0, 26.0])
	var la := float(size[0])
	var lc := float(size[1])
	var pre := "%s_skimmer" % str(t.id)
	var box := func(nm: String, at: Vector3, sz: Vector3, kind: String, finish: String):
		_add(pre + "_" + nm, g * Transform3D(Basis.IDENTITY, at), sz, kind, finish)
	box.call("deck", Vector3(0, -0.4, 0), Vector3(la, 0.8, lc), "floor", "grate")
	box.call("deck_edge", Vector3(0, -0.75, 0), Vector3(la + 0.4, 0.3, lc + 0.4), "decor", "hull")
	for s: float in [-1.0, 1.0]:
		box.call("rail_a_%d" % int(s), Vector3(0, RAIL_H * 0.5, s * (lc * 0.5 - 0.1)), Vector3(la, RAIL_H, 0.12), "solid", "rail")
		box.call("rail_c_%d" % int(s), Vector3(s * (la * 0.5 - 0.1), RAIL_H * 0.5, 0), Vector3(0.12, RAIL_H, lc), "solid", "rail")
		box.call("rail_glow_%d" % int(s), Vector3(0, RAIL_H + 0.04, s * (lc * 0.5 - 0.1)), Vector3(la, 0.08, 0.18), "decor", "glow")
	# The trusses: two pairs of legs up to the plate, braced across.
	var depth := float(sk.get("depth", 20.0))
	for sa: float in [-1.0, 1.0]:
		for sc: float in [-1.0, 1.0]:
			var at := Vector3(sa * (la * 0.5 - 1.5), depth * 0.5, sc * (lc * 0.5 - 3.0))
			box.call("leg_%d_%d" % [int(sa), int(sc)], at, Vector3(0.8, depth, 0.8), "solid", "trim")
		for k in 4:
			var yy := depth * (k + 0.5) / 4.0
			box.call("brace_%d_%d" % [int(sa), k], Vector3(sa * (la * 0.5 - 1.5), yy, 0), Vector3(0.3, 0.3, lc - 6.0), "decor", "trim")
	# The intake: a pipe down from the middle, its core glowing, a scoop on the end.
	var pipe := float(sk.get("pipe", 70.0))
	box.call("pipe", Vector3(0, -0.8 - pipe * 0.5, 0), Vector3(1.6, pipe, 1.6), "decor", "hull")
	box.call("pipe_core", Vector3(0, -0.8 - pipe * 0.5, 0), Vector3(0.6, pipe, 1.8), "decor", "glow")
	for k in 6:
		box.call("pipe_band_%d" % k, Vector3(0, -2.0 - k * pipe / 6.0, 0), Vector3(2.2, 0.4, 2.2), "decor", "trim")
	box.call("scoop", Vector3(0, -0.8 - pipe - 1.5, 0), Vector3(4.0, 3.0, 4.0), "decor", "hull")
	box.call("scoop_mouth", Vector3(0, -0.8 - pipe - 3.1, 0), Vector3(3.4, 0.3, 3.4), "decor", "glow")


## The skimmer gantry's frame (the station's): +x out along a_deg, on its deck's top.
func skimmer_frame(t: Dictionary) -> Transform3D:
	var sk: Dictionary = t.get("skimmer", {})
	var fl: Array = t.floors
	var a := deg_to_rad(float(sk.get("a_deg", 0.0)))
	var dir := Vector3(cos(a), 0, sin(a))
	var c: Vector2 = t.c
	var y := float(fl[0].y) - plate - float(sk.get("depth", 20.0)) if not fl.is_empty() else 0.0
	return Transform3D(Basis(dir, UP, dir.cross(UP)), Vector3(c.x, y, c.y) + dir * float(sk.get("r", 29.0)))


## Issue #885: the supply crate's spot on the first skimmer gantry (its "crate":
## [along, across]), on the gantry's deck in the station's frame, or INF for none.
func skimmer_crate_point() -> Vector3:
	for t in towers:
		var sk: Dictionary = t.get("skimmer", {})
		var c = sk.get("crate", null)
		if c is Array and (c as Array).size() >= 2:
			return skimmer_frame(t) * Vector3(float(c[0]), 0.0, float(c[1]))
	return Vector3.INF


## The tanks on every skimmer gantry: [{ tower, style, xf (the station's frame, on the
## gantry's deck, upright) }].
func skimmer_units() -> Array:
	var out: Array = []
	for t in towers:
		var sk: Dictionary = t.get("skimmer", {})
		if sk.is_empty():
			continue
		var g := skimmer_frame(t)
		for u in sk.get("units", []):
			var at: Array = u.get("at", [0, 0])
			out.append({ "tower": str(t.id), "style": str(u.get("style", "globe")),
				"xf": g * Transform3D(Basis.IDENTITY, Vector3(float(at[0]), 0.0, float(at[1]))) })
	return out


## Issue #838: what stands on a tower's roof past its mast ("antennas": [{ kind:
## "dish" (a tilted panel on a post) or "whip" (a thin rod), a_deg, r, size }]): boxes
## in the station's one body, solid where you would walk into them (cover).
func _antennas(t: Dictionary, roof: float) -> void:
	var c: Vector2 = t.c
	var k := 0
	for an in t.get("antennas", []):
		var a := deg_to_rad(float(an.get("a_deg", 0.0)))
		var dir := Vector3(cos(a), 0, sin(a))
		var at := Vector3(c.x, roof, c.y) + dir * float(an.get("r", 20.0))
		var size := float(an.get("size", 4.0))
		var pid := "%s_antenna_%d" % [str(t.id), k]
		if str(an.get("kind", "whip")) == "dish":
			var post := size * 0.5
			_add(pid + "_post", Transform3D(Basis.IDENTITY, at + Vector3(0, post * 0.5, 0)), Vector3(0.5, post, 0.5), "solid", "trim")
			var tilt := Basis(dir.cross(UP).normalized(), deg_to_rad(40.0)) * Basis(dir, UP, dir.cross(UP))
			_add(pid + "_dish", Transform3D(tilt, at + Vector3(0, post + 0.2, 0)), Vector3(size, 0.3, size), "solid", "hull")
			_add(pid + "_horn", Transform3D(Basis.IDENTITY, at + Vector3(0, post + size * 0.45, 0)), Vector3(0.25, size * 0.5, 0.25), "decor", "trim")
		else:
			_add(pid + "_base", Transform3D(Basis.IDENTITY, at + Vector3(0, 0.3, 0)), Vector3(0.7, 0.6, 0.7), "solid", "trim")
			_add(pid + "_rod", Transform3D(Basis.IDENTITY, at + Vector3(0, size * 0.5, 0)), Vector3(0.1, size, 0.1), "decor", "trim")
			_add(pid + "_tip", Transform3D(Basis.IDENTITY, at + Vector3(0, size + 0.1, 0)), Vector3(0.25, 0.25, 0.25), "decor", "beacon")
		k += 1


## Where a floor's ceiling hatches are (angles round its tower): `count` of the
## config's "floor_hatch" (a floor's own "hatches" first) spread evenly, half a
## step round from 0 so they sit between the bridges both ways (they run along x on
## one floor, along z on the next). None when the count is 0.
func floor_hatch_angles(f: Dictionary) -> Array:
	var n := int(f.get("hatches", -1))
	if n < 0:
		n = int(cfg.get("floor_hatch", {}).get("count", 4))
	var out: Array = []
	for k in maxi(0, n):
		out.append(TAU * (k + 0.5) / n)
	return out


## A floor's ceiling, from the gap's edge out to its glass, with the floor's hatches
## cut in it over the walkway: a square hole closed by a shield you jump (jetpack)
## up through onto the floor's roof, and drop back in by, as the tunnels' hatches.
## The ceiling is three rings: inside the hatches, round them (the holes left open)
## and outside them; a glowing rim round each hole, on the roof and underneath.
func _ceiling(t: Dictionary, i: int, pre: String, ceil_y: float) -> void:
	var f: Dictionary = t.floors[i]
	var c: Vector2 = t.c
	var r := float(f.r)
	var at := floor_hatch_angles(f)
	var fh: Dictionary = cfg.get("floor_hatch", {})
	var h0 := gap_r + float(fh.get("from_rail", 1.5))
	var h1 := minf(h0 + float(fh.get("length", 4.0)), gap_r + walk)
	var hw := float(fh.get("width", 4.0))
	if at.is_empty() or h1 - h0 < 1.0 or h1 >= r - 1.0:
		_ring(pre + "_ceiling", c, gap_r, r, ceil_y, ceil_y + plate, "solid", "hull")
		return
	var hm := (h0 + h1) * 0.5
	_ring(pre + "_ceiling_in", c, gap_r, h0, ceil_y, ceil_y + plate, "solid", "hull", [], maxi(12, seg / 2))
	_ring(pre + "_ceiling_hatch", c, h0, h1, ceil_y, ceil_y + plate, "solid", "hull", at.map(func(a): return [a, hw * 0.5]))
	_ring(pre + "_ceiling", c, h1, r, ceil_y, ceil_y + plate, "solid", "hull")
	# The hole is a little wider at its outer end (the cut is a wedge of the ring):
	# the shield is as wide as that end, its inner corners hidden in the ceiling.
	var sw := hw * h1 / hm + 0.1
	for a: float in at:
		var deg := int(rad_to_deg(a))
		for side: float in [ceil_y + plate + 0.1, ceil_y - 0.1]:
			var nm := "%s_hatch_%d_%s" % [pre, deg, "top" if side > ceil_y else "under"]
			for s: float in [-1.0, 1.0]:
				_radial("%s_rim_%d" % [nm, int(s)], c, a, h0, h1, side - 0.1, side + 0.1, 0.3, "decor", "glow", s * (sw * 0.5 + 0.15))
			for e: float in [h0 - 0.15, h1 + 0.15]:
				_radial("%s_end_%d" % [nm, int(e * 10.0)], c, a, e - 0.15, e + 0.15, side - 0.1, side + 0.1, sw + 0.6, "decor", "glow")
		var x := Vector3(cos(a), 0, sin(a))
		floor_hatches.append({ "tower": str(t.id), "floor": i, "a": a, "size": Vector3(h1 - h0, 0.1, sw),
			"xf": Transform3D(Basis(x, UP, x.cross(UP)), Vector3(c.x, ceil_y + plate * 0.5, c.y) + x * hm) })


## The rooms round the outside of a floor: an inner wall at the walkway's edge with
## a door into each room, dividers between them, and corridors from the walkway out
## to each tunnel.
func _rooms(t: Dictionary, i: int, doors_at: Array) -> void:
	var f: Dictionary = t.floors[i]
	var c: Vector2 = t.c
	var y := float(f.y)
	var r := float(f.r)
	var ceil_y := y + floor_h
	var pre := "%s_%s" % [str(t.id), str(f.id)]
	var rc: Dictionary = cfg.get("rooms", {})
	var n := int(f.get("room_count", rc.get("count", 8)))
	var dw := float(rc.get("door_width", 2.6))
	var dh := float(rc.get("door_height", 4.0))
	var rr := gap_r + walk
	var corr := tunnel_w * 0.5 + 0.4
	var gaps: Array = []
	var room_doors: Array = []
	for k in n:
		var a := TAU * (k + 0.5) / n
		var near := false
		for d in doors_at:
			if absf(wrapf(a - float(d), -PI, PI)) * rr < corr + dw:
				near = true
		if not near:
			room_doors.append(a)
			gaps.append([a, dw * 0.5])
	for d in doors_at:
		gaps.append([d, corr])
	_ring(pre + "_room_wall", c, rr - INNER_WALL * 0.5, rr + INNER_WALL * 0.5, y, ceil_y, "solid", "wall", gaps)
	# Which rooms are open ("open_rooms" on the floor; -1, all of them): spread evenly
	# round the floor. The rest are someone's locked home: a shut door, a warm lock.
	var n_open := int(f.get("open_rooms", -1))
	var open_set := {}
	var m := room_doors.size()
	if n_open < 0 or n_open >= m:
		for k in m:
			open_set[k] = true
	else:
		for j in n_open:
			open_set[floori((j + 0.5) * m / float(n_open))] = true
	var list: Array = []
	for k in m:
		var a: float = room_doors[k]
		var open := open_set.has(k)
		list.append({ "a": a, "half": PI / n, "open": open, "cut": _room_cut(a, PI / n, rr, r, corr, doors_at) })
		var deg := int(rad_to_deg(a))
		_ring(pre + "_door_head_%d" % deg, c, rr - INNER_WALL * 0.5, rr + INNER_WALL * 0.5, y + dh, ceil_y,
			"solid", "wall", [[a + PI, PI * rr - dw * 0.5 - 0.05]], 1)
		_radial("%s_door_light_%d" % [pre, deg], c, a, rr - 0.35, rr - 0.25, y + dh + 0.1, y + dh + 0.3,
			dw, "decor", "glow" if open else "lock")
		if not open:
			_radial("%s_door_shut_%d" % [pre, deg], c, a, rr - 0.12, rr + 0.12, y, y + dh, dw + 0.1, "solid", "trim")
			_radial("%s_door_lock_%d" % [pre, deg], c, a, rr - 0.2, rr - 0.12, y + 1.2, y + 1.45, 0.25, "decor", "lock", dw * 0.3)
	rooms[str(t.id) + "/" + str(f.id)] = list
	corridors[str(t.id) + "/" + str(f.id)] = doors_at.map(func(d): return { "a": float(d),
		"half": corr - INNER_WALL * 0.5, "r0": rr, "r1": r - WALL * 0.5 })
	for d in doors_at:
		_ring(pre + "_corr_head_%d" % int(rad_to_deg(d)), c, rr - INNER_WALL * 0.5, rr + INNER_WALL * 0.5, y + tunnel_h, ceil_y,
			"solid", "wall", [[d + PI, PI * rr - corr - 0.05]], 1)
		for side: float in [-corr, corr]:
			_radial("%s_corr_wall_%d_%d" % [pre, int(rad_to_deg(d)), int(side)], c, d, rr, r - WALL * 0.5, y, ceil_y,
				INNER_WALL, "solid", "wall", side)
	for k in n:
		var a := TAU * k / n
		var clear := true
		for d in doors_at:
			if absf(wrapf(a - float(d), -PI, PI)) * (rr + r) * 0.5 < corr + 3.0:
				clear = false
		if clear:
			_radial("%s_divider_%d" % [pre, k], c, a, rr, r - WALL * 0.5, y, ceil_y, INNER_WALL, "solid", "wall")


## Where the corridors (half width `corr` to their walls' middles, `doors_at` their
## angles) cut into the room at angle `a` (half its angle `half`, from the walkway
## at `rr` out to the glass at `r`): [side -1's, side +1's], how much further in
## than a divider's face that side's wall is (0: no corridor there). The room's
## dividers by a corridor are left out (the corridor's walls stand instead), so a
## room's wedge reaches into the corridor by about `corr` on that side.
static func _room_cut(a: float, half: float, rr: float, r: float, corr: float, doors_at: Array) -> Array:
	var cut := [0.0, 0.0]
	for d in doors_at:
		var off := float(d) - a
		off = wrapf(off, -PI, PI)
		if absf(off) > half * 1.5:
			continue
		var s := 1.0 if off > 0.0 else -1.0
		var e := (half - absf(off))            # how far the corridor's middle is inside this side's wedge line
		var reach := maxf(rr * sin(e), r * sin(e)) + corr
		if reach > 0.0:
			var i := 0 if s < 0.0 else 1
			cut[i] = maxf(float(cut[i]), reach)
	return cut


## The outside of a tower: a spire of shrinking plates under its lowest floor and a
## mast with beacons on its roof.
func _tower_dressing(t: Dictionary) -> void:
	var fl: Array = t.floors
	if fl.is_empty():
		return
	var c: Vector2 = t.c
	var low: Dictionary = fl[0]
	var high: Dictionary = fl[-1]
	var y0 := float(low.y) - plate
	var r0 := float(low.r) * 0.55
	# Issue #603: open round the gap, so a drop through the lowest floor's gap shield
	# falls out under the station; the shaft's core runs on down the middle.
	for k in 4:
		var rr := r0 * (1.0 - k * 0.22)
		var ky0 := y0 - (k + 1) * 3.0
		var ky1 := y0 - k * 3.0
		_ring("%s_keel_core_%d" % [str(t.id), k], c, 0.0, minf(rr, shaft_r), ky0, ky1, "solid", "hull", [], 12)
		if rr > gap_r + 0.5:
			_ring("%s_keel_%d" % [str(t.id), k], c, gap_r, rr, ky0, ky1, "solid", "hull", [], 24)
	_ring("%s_keel_glow" % str(t.id), c, shaft_r - 1.0, shaft_r - 0.4, y0 - 13.0, y0 - 12.0, "decor", "glow", [], 24)
	_ring("%s_keel_rim" % str(t.id), c, gap_r, gap_r + 0.4, y0 - 0.3, y0, "decor", "glow", [], 24)
	var roof := float(high.y) + floor_h + plate
	var mast_h := float(high.r) * 0.45
	_add("%s_mast" % str(t.id), Transform3D(Basis.IDENTITY, Vector3(c.x, roof + mast_h * 0.5, c.y)),
		Vector3(1.6, mast_h, 1.6), "solid", "trim")
	for k in 3:
		var yy := roof + mast_h * (0.35 + k * 0.22)
		_add("%s_mast_bar_%d" % [str(t.id), k], Transform3D(Basis(UP, k * 0.9), Vector3(c.x, yy, c.y)),
			Vector3(14.0 - k * 3.0, 0.5, 0.5), "decor", "trim")
	_add("%s_beacon" % str(t.id), Transform3D(Basis.IDENTITY, Vector3(c.x, roof + mast_h + 0.6, c.y)),
		Vector3(1.4, 1.2, 1.4), "decor", "beacon")
	# Issue #838: the ring leaves the way out of each ceiling hatch open (they sit over
	# the walkway, where a small tower's ring stands).
	var ring_gaps: Array = []
	var fhc: Dictionary = cfg.get("floor_hatch", {})
	var hr0 := gap_r + float(fhc.get("from_rail", 1.5))
	var hr1 := hr0 + float(fhc.get("length", 4.0))
	if hr1 > float(high.r) * 0.35 and hr0 < float(high.r) * 0.42:
		for a: float in floor_hatch_angles(high):
			ring_gaps.append([a, float(fhc.get("width", 4.0)) * 0.5 + 0.6])
	_ring("%s_roof_ring" % str(t.id), c, float(high.r) * 0.35, float(high.r) * 0.42, roof, roof + 1.2, "solid", "trim", ring_gaps, 32)
	_antennas(t, roof)
	_skimmer(t)


## A tunnel: deck, roof, glass walls between hull bands, ribs along it. In the
## middle of its roof a hatch closed by a shield you pass through (hatch in the
## config): jump up through it (the jetpack) and you are out on the roof, a walkway
## between railings over the tunnel, out in space.
func _tunnel(tn: Dictionary) -> void:
	var xf: Transform3D = tn.xf
	var l := float(tn.length)
	var w := tunnel_w
	var h := tunnel_h
	var pre := str(tn.id)
	var hc: Dictionary = cfg.get("hatch", {})
	var hl := minf(float(hc.get("length", 4.0)), l - 4.0)
	var hw := minf(float(hc.get("width", 4.0)), w - 1.0)
	var rt := 0.6                                   # the roof's thickness
	var box := func(nm: String, at: Vector3, size: Vector3, kind: String, finish: String):
		_add(pre + "_" + nm, xf * Transform3D(Basis.IDENTITY, at), size, kind, finish)
	box.call("deck", Vector3(l * 0.5, -plate * 0.5, 0), Vector3(l, plate, w + 1.0), "floor", "deck")
	# The roof, round the hatch: fore and aft of it, and either side of it.
	var a0 := (l - hl) * 0.5
	var a1 := (l + hl) * 0.5
	box.call("roof_a", Vector3(a0 * 0.5, h + rt * 0.5, 0), Vector3(a0, rt, w + 1.0), "floor", "hull")
	box.call("roof_b", Vector3((a1 + l) * 0.5, h + rt * 0.5, 0), Vector3(l - a1, rt, w + 1.0), "floor", "hull")
	for s: float in [-1.0, 1.0]:
		var side := (w + 1.0 - hw) * 0.5
		box.call("roof_side_%d" % int(s), Vector3(l * 0.5, h + rt * 0.5, s * (hw + side) * 0.5), Vector3(hl, rt, side), "floor", "hull")
		box.call("hatch_rim_%d" % int(s), Vector3(l * 0.5, h + rt + 0.1, s * (hw * 0.5 + 0.15)), Vector3(hl + 0.6, 0.2, 0.3), "decor", "glow")
	for e: float in [a0, a1]:
		box.call("hatch_end_%d" % int(e), Vector3(e, h + rt + 0.1, 0), Vector3(0.3, 0.2, hw + 0.6), "decor", "glow")
	hatches.append({ "tunnel": pre, "xf": xf * Transform3D(Basis.IDENTITY, Vector3(l * 0.5, h + rt * 0.5, 0)),
		"size": Vector3(hl, 0.1, hw) })
	# The walls: glass between hull bands.
	for s: float in [-1.0, 1.0]:
		var z := s * (w * 0.5 + 0.2)
		box.call("base_%d" % int(s), Vector3(l * 0.5, 0.5, z), Vector3(l, 1.0, 0.4), "solid", "hull")
		box.call("glass_%d" % int(s), Vector3(l * 0.5, (1.0 + h - 0.4) * 0.5, z), Vector3(l, h - 1.4, 0.3), "solid", "glass")
		box.call("top_%d" % int(s), Vector3(l * 0.5, h - 0.2, z), Vector3(l, 0.4, 0.4), "solid", "hull")
		box.call("strip_%d" % int(s), Vector3(l * 0.5, 0.05, s * (w * 0.5 - 0.4)), Vector3(l, 0.06, 0.2), "decor", "glow")
		# The roof walk's railings, along both edges.
		box.call("roof_rail_%d" % int(s), Vector3(l * 0.5, h + rt + RAIL_H * 0.5, s * (w * 0.5 + 0.35)), Vector3(l, RAIL_H, 0.12), "solid", "rail")
		box.call("roof_rail_top_%d" % int(s), Vector3(l * 0.5, h + rt + RAIL_H + 0.04, s * (w * 0.5 + 0.35)), Vector3(l, 0.08, 0.18), "decor", "glow")
	var ribs := maxi(1, floori(l / 8.0))
	for k in ribs + 1:
		var x := l * k / ribs
		for s: float in [-1.0, 1.0]:
			box.call("rib_%d_%d" % [k, int(s)], Vector3(x, h * 0.5, s * (w * 0.5 + 0.45)), Vector3(0.5, h + 0.6, 0.3), "decor", "trim")


## Out on a tunnel's roof walk (between its railings, up to a few metres over it)
## or on a floor's roof, in the open space under the next floor (through the gap's
## shield), or on the top floor's roof (up through its gap shield): the station's frame. Not aboard (you are outside), but not fallen out
## either.
func on_roof(local: Vector3) -> bool:
	for tn in tunnels:
		var l := (tn.xf as Transform3D).affine_inverse() * local
		if l.x >= -1.0 and l.x <= float(tn.length) + 1.0 and absf(l.z) <= tunnel_w * 0.5 + 1.0 \
				and l.y >= tunnel_h - 0.5 and l.y <= tunnel_h + 6.0:
			return true
	for tb in tubes:
		var t := tower(str(tb.tower))
		var f: Dictionary = t.floors[int(tb.floor)]
		var c: Vector2 = tb.c
		if Vector2(local.x - c.x, local.z - c.y).length() <= float(f.r) + 0.5 \
				and local.y >= float(tb.y0) + plate - 0.5 and local.y <= float(tb.y1) + 0.5:
			return true
	# Issue #603: up through the top floor's gap shield, out on the tower's roof.
	for t in towers:
		var fl: Array = t.floors
		if fl.is_empty():
			continue
		var top: Dictionary = fl[-1]
		var c: Vector2 = t.c
		var roof := float(top.y) + floor_h + plate
		if Vector2(local.x - c.x, local.z - c.y).length() <= float(top.r) + 0.5 \
				and local.y >= roof - 0.5 and local.y <= roof + 6.0:
			return true
	return false


## The covered landing bay: round, the port pit's size. A round deck with an apron
## out past the mouth, a curved wall open on the far side from its tower (the mouth,
## closed by the curved shield: SpaceStation) and at the back (the tunnel's door), a
## roof with a raised crown, glow round the floor, radial beams and the pads.
func _bay() -> void:
	if bay.is_empty():
		return
	var xf: Transform3D = bay.xf
	var c: Vector2 = bay.c
	var r := float(bay.r)
	var h := float(bay.height)
	var ap := float(bay.apron)
	var half := float(bay.mouth)
	var out := (bay.dir as Vector2).angle()
	var chord := 2.0 * r * sin(half)
	var mouth_gap := [out, r * half + 0.3]               # gaps are half widths along the arc
	var door_gap := [out + PI, tunnel_w * 0.5 + 0.1]
	var box := func(nm: String, at: Vector3, size: Vector3, kind: String, finish: String):
		_add("bay_" + nm, xf * Transform3D(Basis.IDENTITY, at), size, kind, finish)
	_ring("bay_deck", c, 0.0, r + 0.5, -plate, 0.0, "floor", "deck")
	box.call("apron", Vector3(r * cos(half) + (r - r * cos(half) + ap) * 0.5, -plate * 0.5, 0),
		Vector3(r - r * cos(half) + ap, plate, chord + 2.0), "floor", "deck")
	_ring("bay_wall", c, r, r + 1.0, 0.0, h, "solid", "hull", [mouth_gap, door_gap])
	_ring("bay_door_head", c, r, r + 1.0, tunnel_h, h, "solid", "hull",
		[[out, PI * (r + 0.5) - tunnel_w * 0.5 - 0.2]], 1)
	_ring("bay_band", c, r - 0.12, r, 6.0, 6.4, "decor", "glow", [mouth_gap, door_gap])
	_ring("bay_floor_glow", c, r - 2.2, r - 1.8, 0.0, 0.06, "decor", "glow", [mouth_gap, door_gap])
	# The roof, its crown, and the lip over the mouth.
	_ring("bay_roof", c, 0.0, r + 1.0, h, h + plate, "solid", "hull")
	_ring("bay_crown", c, 0.0, r * 0.62, h + plate, h + plate + 3.0, "solid", "hull", [], 32)
	_ring("bay_crown_glow", c, r * 0.62, r * 0.64, h + plate + 1.0, h + plate + 1.6, "decor", "glow", [], 32)
	_ring("bay_lip", c, r - 0.4, r + 1.6, h - 1.0, h + plate + 0.6, "solid", "trim", [[out + PI, PI * r - r * half - 0.3]])
	_ring("bay_lip_glow", c, r - 0.5, r - 0.4, h - 1.2, h - 0.9, "decor", "glow", [[out + PI, PI * r - r * half]])
	var g0 := 0.0                       # the lane lights start past the front pads
	for p in pads():
		g0 = maxf(g0, (p.local as Vector2).x + float(p.radius) + 1.0)
	var g1 := r * cos(half) + ap
	for s: float in [-1.0, 1.0]:
		var a := out + s * half
		_radial("bay_post_%d" % int(s), c, a, r - 0.6, r + 1.8, -plate, h + plate + 0.6, 2.4, "solid", "trim")
		if g1 > g0 + 1.0:
			box.call("guide_%d" % int(s), Vector3((g0 + g1) * 0.5, 0.04, s * (chord * 0.5 - 3.0)),
				Vector3(g1 - g0, 0.06, 0.5), "decor", "glow")
	box.call("door_glow", Vector3(-r + 0.25, tunnel_h + 0.3, 0), Vector3(0.1, 0.3, tunnel_w + 0.2), "decor", "glow")
	# Radial beams under the roof, and the pads.
	for k in 8:
		_radial("bay_beam_%d" % k, c, out + PI / 8.0 + k * PI / 4.0, 2.0, r - 0.2, h - 1.6, h, 1.2, "decor", "trim")
	for p in pads():
		var lp: Vector2 = p.local
		var pr := float(p.radius)
		box.call("pad_" + str(p.id), Vector3(lp.x, 0.06, lp.y), Vector3(pr * 2.0, 0.12, pr * 2.0), "floor", "pad")
