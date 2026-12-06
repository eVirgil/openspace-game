class_name TownGen
extends RefCounted
## A town of any size, from data (issue #45). Pure: returns the same layout
## dictionary content/core/towns/port_square.json holds (boxes, markers,
## routes, zones, garrison, locals), so TownLayout loads it, validates it rule for
## rule, and town_demo builds, dresses and populates it exactly like the port.
##
## size 1..100. 50 is the port's scale; the area inside the walls grows as
## (size / 50) ^ area_power (5x at 100). Size 1 is the smallest compound that holds
## what every town needs: a cantina with its owner and its stage, a Remnant guard
## at its door, a merchant in front of it, locals walking the street, and a
## landing bay. Every number is in content/core/planets/town_kit.json.
##
## Layout, west to east along the main street (gate in the east wall, like the
## port): [cantina] [square: the merchants' stalls both sides of the street]
## [landing bays both sides of the street] [market south / barracks north] ...
## [gate]. With opts.bay "pit" (issue #75: the asteroid) there are no bays inside
## the walls: the port's round landing pit sits outside the gate, past the apron,
## ringed in paving. Everything else inside the walls is
## a grid of lots, each holding one hut or tower, with lanes between them that the
## residents stroll round (issue #945: the kit's `chaos` loosens the grid, see
## _loose_lots). Nothing overlaps by construction: every block is a
## rectangle, and a lot is only used if it keeps a lane clear of every block.
##
## Ids follow the port's, so the decor, the cantina dressing, the bar and the
## launch pad find what they look for: cantina_wall_w/n/s/e_s/e_n,
## cantina_door_lintel, cantina_roof, bar_counter; markers player_spawn, gate,
## desert_exit, cantina_door, bar_front, cantina_owner; the pad's box is "ship".

const KIT_PATH := "res://content/core/planets/town_kit.json"
const BreakerYard := preload("res://src/systems/planets/breaker_yard_layout.gd")
const TownPalace := preload("res://src/systems/planets/town_palace.gd")

var kit: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _boxes: Array = []
var _markers: Array = []
var _routes: Array = []
var _zones: Array = []
var _core: Array = []           ## Rect2s (x, z) nothing else may use (plus a lane)
var _tower_posts: Array = []    ## sentries on the towers past the gate's own (_watchtower, _barracks)
var _yard_posts: Array = []     ## the drill in a barracks compound's yard


func _init(kit_data: Dictionary = {}) -> void:
	kit = kit_data if not kit_data.is_empty() else _read(KIT_PATH)


## The town's layout. `opts`:
##   cantina_card / cantina_look  -- who runs its cantina (on the cantina_owner marker)
##   cantina_planet               -- issue #75: the planet whose own Oda runs it
##                                   (a generated card: see PlanetOwner)
##   bay                          -- "pits": two landing pits inside the walls, one each
##                                   side of the main street (_pits: the red port's Crown);
##                                   "pit": the port's landing pit outside the gate;
##                                   "none" (issue #877: a town on a peak): no bays and
##                                   no pit, nothing lands inside its walls
##   pit_clear                    -- how far past the walls (x their half-width) the
##                                   pit must start (the asteroid's dome)
##   club_dome                    -- issue #261 (a round station only): no cantina
##                                   building, the whole dome is the club, a rave
##                                   ({ style, bpm, dim } becomes the town's "club");
##                                   droid_merchant: the droid stall (#392), vip_room:
##                                   the VIP back room with its dancers (#905)
##   guards_side                 -- issue #1016: the cantina as the prison guards'
##                                   (AZ-406): its dim, the stage dancer, tables and
##                                   groups of off-duty guards and patrons, dancers
##                                   working the room, the homes beside it as guard
##                                   bunks (see _guards_side)
##   domes                       -- a round station with a pit only: more domes, each
##                                   at the end of its own tunnel out of the pit:
##                                   [{ id, side ("+x", "+z", "-z"), fill ("barracks",
##                                   "homes") }] (kit "domes"; station.domes)
static func generate(town_id: String, size: int, seed: int = 1, opts: Dictionary = {}, kit_data: Dictionary = {}) -> Dictionary:
	var g := TownGen.new(kit_data)
	return g.build(town_id, size, seed, opts)


## How much bigger than the port, by area (1.0 at 50, 5.0 at 100).
func area_factor(size: int) -> float:
	return pow(clampf(float(size), 1.0, 100.0) / 50.0, float(kit.get("area_power", 2.3219)))


## How many of something a town of this size holds ("guards", "stalls"...).
func count(what: String, size: int) -> int:
	var c: Dictionary = kit.get("counts", {}).get(what, {})
	var n := int(round(float(c.get("per", 0)) * area_factor(size)))
	return clampi(n, int(c.get("min", 0)), int(c.get("max", 999)))


func build(town_id: String, size: int, seed: int, opts: Dictionary = {}) -> Dictionary:
	size = clampi(size, 1, 100)
	_rng.seed = seed * 7919 + size
	_boxes = []
	_markers = []
	_routes = []
	_zones = []
	_core = []
	_tower_posts = []
	_yard_posts = []
	var lane := float(kit.get("lane", 5.0))
	var margin := float(kit.get("margin", 3.0))
	var sh := float(kit.get("street_half", 6.0))
	var bay := float(kit.get("bay", 16.0))
	var wall: Dictionary = kit.get("wall", {})
	var wt := float(wall.get("thickness", 2.0))
	var guards := count("guards", size)
	var residents := count("residents", size)
	var stalls := count("stalls", size)
	var merchants := mini(count("merchants", size), stalls)
	var bays := count("bays", size)
	var ccfg: Dictionary = kit.get("cantina", {})
	var full := size >= int(ccfg.get("full_from_size", 20))
	var cdim: Dictionary = ccfg.get("full" if full else "small", {})
	var cl := float(cdim.get("length", 18.0))
	var cw := float(cdim.get("width", 14.0))
	var roamers := count("roamers", size)
	var pit := str(opts.get("bay", "")) == "pit"
	var pits := str(opts.get("bay", "")) == "pits"      # two pits inside the walls (_pits)
	var no_bay := str(opts.get("bay", "")) == "none"
	# Issue #75: every merchant works a stall in the square in front of the cantina;
	# the stalls nobody keeps fill the market (if there are two or more).
	var front := maxi(1, merchants)
	var rest := stalls - front
	var market := rest >= 2
	var barracks := size >= int(kit.get("barracks_from_size", 25)) and guards >= 3
	var tower := size >= int(kit.get("tower_from_size", 35)) and guards >= 4
	var cols := 0 if pit or pits or no_bay else int(ceil(bays / 2.0))
	var pits_w := 2.0 * (float(kit.get("pit", {}).get("half", 28.0)) + float(kit.get("pit", {}).get("ring", 6.0))) if pits else 0.0
	var market_w := ceili(rest / 2.0) * 8.0 if market else 0.0
	var bk: Dictionary = kit.get("barracks", {})
	var compound := barracks and bool(bk.get("compound", false))
	var barracks_w := (32.0 + 2.0 * float(bk.get("side", 10.0)) if compound else 32.0) if barracks else 0.0
	var district_need := maxf(market_w, barracks_w) + 16.0      # + gate clearance
	# The kit's "palace": a palace at the head of the street (TownPalace), a forecourt
	# before the stalls, the cantina beside the palace with its door on a yard of its own.
	var pal: Dictionary = kit.get("palace", {})
	var palace := not pal.is_empty() and (opts.get("ring", {}) as Dictionary).is_empty()
	var fore := float(pal.get("forecourt", 10.0)) if palace else 0.0
	var head_l := float(pal.get("depth", 40.0)) if palace else cl
	var square := maxf(float(kit.get("square", 8.0)), ceili(front / 2.0) * 8.0 + 4.0) + fore
	# Inside the walls: big enough for the area factor and for what must fit.
	var area := float(kit.get("area_at_50", 30000.0)) * area_factor(size)
	var aspect := float(kit.get("aspect", 1.333))
	var w_need := margin + head_l + square + cols * bay + pits_w + district_need + margin
	var d_need := maxf(cw + 2.0 * (lane + margin), 2.0 * (sh + 6.0 + lane) + 2.0 * margin)
	if palace:
		d_need = maxf(d_need, float(pal.get("width", 60.0)) + 2.0 * (cw + 2.0 * lane + margin))
	if cols > 0:
		d_need = maxf(d_need, 2.0 * (sh + 1.0 + bay) + 2.0 * margin)
	if pits:
		d_need = maxf(d_need, 2.0 * (sh + 1.0 + pits_w) + 2.0 * margin)
	if market:
		d_need = maxf(d_need, 2.0 * (sh + 21.0) + 2.0 * margin)
	if barracks:
		var deep := 20.0
		if compound:
			deep += float(bk.get("yard", 16.0)) + float((bk.get("annex", [12.0, 9.0]) as Array)[0])
		d_need = maxf(d_need, 2.0 * (sh + lane + deep) + 2.0 * margin)
	var w := snappedf(maxf(sqrt(area * aspect), w_need), 1.0)
	var d := snappedf(maxf(sqrt(area / aspect), d_need), 2.0)
	var xi0 := -w * 0.5
	var xi1 := w * 0.5
	var zi0 := -d * 0.5
	var zi1 := d * 0.5

	# Issue #99: a sealed station is round: no square walls, a ring (built by
	# AsteroidWorld) round the whole town, its gate on the main street.
	var ring_cfg: Dictionary = opts.get("ring", {})
	var round := not ring_cfg.is_empty()
	var rw := ceilf(Vector2((xi1 - xi0) * 0.5, (zi1 - zi0) * 0.5).length() + 3.0)
	var rc := Vector2((xi0 + xi1) * 0.5, (zi0 + zi1) * 0.5)
	var station := {}
	var more_gates: Array = wall.get("gates", []) if not round else []
	if round:
		_ground_round(rc, rw)
	else:
		_ground(town_id, xi0 - wt, xi1 + wt, zi0 - wt, zi1 + wt, wt, wall, not more_gates.is_empty())
	var x := xi0 + margin
	var dome: Dictionary = opts.get("club_dome", {}) if round else {}
	# The building at the head of the street: the palace, else the cantina. Beside a
	# palace the cantina stands a lane off its north wall, its door on its own yard.
	var head := {}
	var cz := 0.0
	if palace:
		head = TownPalace.stamp(self, x, pal)
		cz = float(head.z1) + float(pal.get("cantina_gap", lane)) + cw * 0.5
		_palace_towers(head, pal.get("towers", {}))
	var cantina := _cantina(x, cl, cw, float(cdim.get("height", 5.5)), float(ccfg.get("door_half", 2.0)), opts,
		size >= int(ccfg.get("patrons_from_size", 10)), full, Rect2(rc.x - rw, rc.y - rw, rw * 2.0, rw * 2.0) if not dome.is_empty() else Rect2(), cz)
	if not palace:
		head = cantina
	else:
		# The forecourt across the palace's face, and the cantina's yard off its north end.
		var yard := float(pal.get("cantina_yard", 24.0))
		_core.append(Rect2(float(head.end), float(head.z0), square, float(head.z1) - float(head.z0)))
		_core.append(Rect2(float(cantina.x0), float(head.z1), float(cantina.end) - float(cantina.x0) + yard, float(cantina.z1) - float(head.z1)))
	if dome.is_empty():
		_front_stalls(float(head.end) + fore, square - fore, front, sh)
	var gs: Dictionary = opts.get("guards_side", {})
	if round and dome.is_empty():
		_cantina_homes(cantina, sh, gs.get("homes", {}))
	if not gs.is_empty():
		_guards_side(cantina, gs)
	x = float(head.end) + square
	if pit and round:
		var pk: Dictionary = kit.get("pit", {})
		var half := float(pk.get("half", 28.0))
		var pring := float(pk.get("ring", 6.0))
		var hall_min := float(ring_cfg.get("hall_min", 14.0))
		var px := ceilf(rc.x + rw + hall_min + pring + half)
		var hw := float(ring_cfg.get("hall_width", 9.0)) * 0.5
		# The planet's other domes (its "domes"): each a tunnel of its own out of the
		# landing pit, over a ramp of its own (+x reuses the pit's east ramp).
		var wings: Array = []
		var drop := ["ramp_ne"]
		var ramps: Array = []
		var lanes: Array = []
		for wd in opts.get("domes", []):
			var side := _side(str(wd.get("side", "")))
			if side == Vector2.ZERO:
				continue
			wings.append([wd, side])
			lanes.append(_lane(side, 10.0, half, hw + 1.5))
			if side == Vector2.RIGHT:
				drop.erase("ramp_ne")
			else:
				ramps.append(_ramp_toward(side, half))
		_pit(px, drop, ramps, lanes)
		var hall_end := px - half - pring
		_layout_box("hall_floor", "hall", "floor", [rc.x + rw, -0.5, -hw], [hall_end, 0, hw])
		_zones.append({ "id": "hall", "min": [rc.x + rw, -hw], "max": [hall_end, hw] })
		_marker("desert_exit", [snappedf((rc.x + rw + hall_end) * 0.5, 0.5), 0, 0], "waypoint")
		station = {
			"center": [rc.x, 0.0, rc.y], "radius": rw,
			"gate_half": hw, "wall_height": float(ring_cfg.get("wall_height", 6.0)),
			"dome_height": float(ring_cfg.get("dome_height", 0.85)) * rw,
			"hall": { "x0": rc.x + rw, "rim": px - half, "end": px - 10.0, "half": hw,
				"height": float(ring_cfg.get("hall_height", 5.0)) },
			"pit": { "center": [px, 0.0, 0.0], "radius": half, "liner_height": float(ring_cfg.get("liner_height", 13.0)),
				"door_height": float(ring_cfg.get("liner_door_height", 6.0)) },
			"domes": [],
		}
		for wing in wings:
			station.domes.append(_dome_wing(wing[0], wing[1], Vector2(px, 0.0), half, pring, hall_min, rw, hw, ring_cfg))
	elif pit:
		var spread := float(opts.get("pit_clear", 1.0))
		var ring := float(kit.get("pit", {}).get("ring", 6.0))
		var half := float(kit.get("pit", {}).get("half", 28.0))
		var start := maxf(xi1 + wt + float(kit.get("apron", 30.0)), (xi0 + xi1) * 0.5 + (xi1 - xi0 + 2.0 * wt) * 0.5 * spread + 6.0)
		_pit(ceilf(start + ring + half))     # whole metres: the zone check is exact
	elif pits:
		_pits(x, sh)
	elif not no_bay:
		_spaceport(x, cols, bays, sh, bay)
	x += cols * bay + pits_w
	var district_x0 := x + lane
	if market:
		_market(district_x0, rest, 0, sh, opts)
	var tower_rect := Rect2()
	if barracks:
		_barracks(xi1 - 16.0 - 30.0, sh + lane)
	if tower:
		tower_rect = _watchtower(xi1)
	_street(float(head.end), xi1, sh)
	_guards(guards, head, xi1, sh, district_x0, tower)
	_roamers(roamers, float(head.end), xi1 - wt, sh)
	_street_patrol(float(head.end), xi1 - wt)
	if not more_gates.is_empty():
		_gated_walls(xi0 - wt, xi1 + wt, zi0 - wt, zi1 + wt, wt, wall, more_gates, lane)
	_lots(xi0, xi1, zi0, zi1, sh, residents)
	var zones := _zone_list(xi0, xi1, zi0, zi1, sh)
	var klaxon := ""
	for m in _markers:
		if str(m.get("role", "")) == "trooper_post":
			klaxon = str(m.id) if klaxon == "" or str(m.id) == "trooper_tower" else klaxon
	var alarms: Dictionary = kit.get("alarms", {})
	return {
		"id": town_id,
		"kind": "port",
		"units": "meters",
		"generated": { "by": "TownGen", "size": size, "seed": seed, "area_factor": snappedf(area_factor(size), 0.0001) },
		"note": "Generated by src/systems/planets/town_gen.gd (issue #45) from content/core/planets/town_kit.json. Do not edit: change the planet's town_size or seed.",
		"bounds": { "min": [rc.x - rw, rc.y - rw], "max": [rc.x + rw, rc.y + rw] } if round \
			else { "min": [xi0 - wt, zi0 - wt], "max": [xi1 + wt, zi1 + wt] },
		"station": station,
		"player_clearance": 0.6,
		"walk_speed_hint": 4.5,
		"blocking_kinds": ["wall", "solid", "cover", "counter", "ship"],
		"zones": zones,
		"boxes": _boxes,
		"markers": _markers,
		"routes": _routes,
		"garrison": { "alarm": alarms.get("garrison", {}), "klaxon_marker": klaxon },
		"locals": { "alarm": alarms.get("locals", {}) },
		"counts": { "guards": guards, "residents": residents, "roamers": roamers, "stalls": stalls, "merchants": front,
			"bays": 1 if pit else (0 if no_bay else (_boxes.filter(func(b): return str(b.kind) == "ship").size() if pits else bays)) },
		"club": dome.duplicate() if not opts.has("band") else (opts.band as Dictionary).get("club", {}).duplicate(),
		"cantina": { "dim": float(gs.dim) } if gs.has("dim") else {},    # issue #1016: its own house lights down
		"palace": _palace_block(pal, xi0 + margin) if palace else {},     # TownPalaceLook draws it; the cantina beside it takes its style
	}


## The town data's "palace" block: the kit's, and where its back wall stands.
static func _palace_block(pal: Dictionary, x0: float) -> Dictionary:
	var out := pal.duplicate(true)
	out.erase("note")
	out["x0"] = x0
	return out


# ------------------------------------------------------------------ blocks

## Issue #99: the round station's floor: one square of paving under the whole
## ring (AsteroidWorld draws it round), the gate on the main street.
func _ground_round(c: Vector2, r: float) -> void:
	_layout_box("ground", "ground", "floor", [c.x - r, -0.5, c.y - r], [c.x + r, 0, c.y + r])
	_marker("gate", [c.x + r - 1.0, 0, c.y], "waypoint")


## `gated`: the west, north and south walls have openings of their own (the
## kit's `wall.gates`) and are built by _gated_walls, once the town's blocks are
## known.
func _ground(_town_id: String, x0: float, x1: float, z0: float, z1: float, wt: float, wall: Dictionary, gated := false) -> void:
	var h := float(wall.get("height", 6.0))
	var gh := float(wall.get("gate_width", 12.0)) * 0.5
	var apron := float(kit.get("apron", 30.0))
	_layout_box("ground", "ground", "floor", [x0, -0.5, z0], [x1, 0, z1])
	_layout_box("gate_apron", "ground", "floor", [x1, -0.5, z0], [x1 + apron, 0, z1])
	# The kit's `wall.open`: a town with no wall round it (the Crown, the middle
	# of a city). Its floor, its apron and its gates' markers are as a walled
	# town's, so everything that finds its way by them still does.
	var open := bool(wall.get("open", false))
	if not open:
		_layout_box("wall_east_s", "perimeter", "wall", [x1 - wt, 0, z0], [x1, h, -gh])
		_layout_box("wall_east_n", "perimeter", "wall", [x1 - wt, 0, gh], [x1, h, z1])
		_layout_box("gate_lintel", "perimeter", "overhead", [x1 - wt, h - 1.0, -gh], [x1, h, gh])
	if not gated and not open:
		_layout_box("wall_west", "perimeter", "wall", [x0, 0, z0], [x0 + wt, h, z1])
		_layout_box("wall_north", "perimeter", "wall", [x0 + wt, 0, z1 - wt], [x1 - wt, h, z1])
		_layout_box("wall_south", "perimeter", "wall", [x0 + wt, 0, z0], [x1 - wt, h, z0 + wt])
	_marker("gate", [x1 - wt * 0.5, 0, 0], "waypoint")
	_marker("desert_exit", [x1 + 6.0, 0, 0], "waypoint")


## The west, north and south walls with more ways through them (the kit's
## `wall.gates`: [{ side "west" / "north" / "south", at (0 to 1 along the side,
## from its south or west end), width, kind }]). kind "gate": a wide opening
## under a lintel, as the east gate; "door": a doorway, the wall carried over it
## from door_height up; "gap": the wall just stops and starts again. Each has a
## marker "gate_<side>_<n>" in its middle and keeps `reach` metres clear inside
## it (no house stands in its way: a core rect), so a lane leads in from it.
## The pieces of a side are wall_<side>_1, _2... and the same boxes the plain
## wall is: kind wall, zone perimeter.
func _gated_walls(x0: float, x1: float, z0: float, z1: float, wt: float, wall: Dictionary, gates: Array, lane: float) -> void:
	var h := float(wall.get("height", 6.0))
	var reach := float(wall.get("gate_reach", 24.0))
	var door_h := float(wall.get("door_height", 3.4))
	var open := bool(wall.get("open", false))      # no wall: the ways in keep their markers and their clear lanes
	for side in ["west", "north", "south"]:
		# Along the side: `a0` to `a1` (z for the west wall, x for the others).
		var a0 := z0 if side == "west" else x0 + wt
		var a1 := z1 if side == "west" else x1 - wt
		var cuts: Array = []
		for g in gates:
			if str(g.get("side", "")) != side:
				continue
			var w := float(g.get("width", 8.0))
			var mid := snappedf(lerpf(a0, a1, clampf(float(g.get("at", 0.5)), 0.0, 1.0)), 1.0)
			mid = clampf(mid, a0 + wt + w * 0.5 + 2.0, a1 - wt - w * 0.5 - 2.0)
			cuts.append([mid - w * 0.5, mid + w * 0.5, str(g.get("kind", "gate"))])
		cuts.sort_custom(func(p, q): return float(p[0]) < float(q[0]))
		var at := a0
		var n := 0
		var gn := 0
		for c in cuts:
			if float(c[0]) < at + 1.0:
				continue                 # two openings in one place: the first stands
			n += 1
			if not open:
				_wall_piece("wall_%s_%d" % [side, n], side, at, float(c[0]), 0.0, h, x0, x1, z0, z1, wt, "wall")
			gn += 1
			var top0 := h - 1.0 if str(c[2]) == "gate" else door_h
			if str(c[2]) != "gap" and not open:
				_wall_piece("gate_%s_%d_lintel" % [side, gn], side, float(c[0]), float(c[1]), top0, h, x0, x1, z0, z1, wt, "overhead")
			var mid := (float(c[0]) + float(c[1])) * 0.5
			var half := (float(c[1]) - float(c[0])) * 0.5
			# What stays clear inside it: a strip a lane narrower than the street it
			# makes (a lot keeps a lane off every core rect).
			var keep := maxf(half - lane, 0.25)
			match side:
				"west":
					_marker("gate_west_%d" % gn, [x0 + wt * 0.5, 0, mid], "waypoint")
					_core.append(Rect2(x0 + wt, mid - keep, reach, keep * 2.0))
				"north":
					_marker("gate_north_%d" % gn, [mid, 0, z1 - wt * 0.5], "waypoint")
					_core.append(Rect2(mid - keep, z1 - wt - reach, keep * 2.0, reach))
				_:
					_marker("gate_south_%d" % gn, [mid, 0, z0 + wt * 0.5], "waypoint")
					_core.append(Rect2(mid - keep, z0 + wt, keep * 2.0, reach))
			at = float(c[1])
		n += 1
		if not open:
			_wall_piece("wall_%s_%d" % [side, n] if n > 1 else "wall_" + side, side, at, a1, 0.0, h, x0, x1, z0, z1, wt, "wall")


## One piece of a side's wall from `a` to `b` along it, `y0` to `y1` high.
func _wall_piece(id: String, side: String, a: float, b: float, y0: float, y1: float,
		x0: float, x1: float, z0: float, z1: float, wt: float, kind: String) -> void:
	match side:
		"west":
			_layout_box(id, "perimeter", kind, [x0, y0, a], [x0 + wt, y1, b])
		"north":
			_layout_box(id, "perimeter", kind, [a, y0, z1 - wt], [b, y1, z1])
		_:
			_layout_box(id, "perimeter", kind, [a, y0, z0], [b, y1, z0 + wt])


## `dome` (issue #261): the dome's floor when the whole dome is the club: no
## building, the club's stage, DJ, dancer and crowd from the kit's "club_dome".
func _cantina(x0: float, l: float, w: float, h: float, door: float, opts: Dictionary, patrons: bool, full: bool = false,
		dome := Rect2(), cz := 0.0) -> Dictionary:
	var x1 := x0 + l
	var z0 := cz - w * 0.5
	var z1 := cz + w * 0.5
	if dome.has_area():
		_club_dome(dome, opts)
		_marker("cantina_door", [x1 + 1.0, 0, 0], "waypoint")
		_core.append(Rect2(x0, z0, l, w))
		_zones.append({ "id": "cantina", "min": [dome.position.x, dome.position.y], "max": [dome.end.x, dome.end.y] })
		return { "x0": x0, "end": x1, "z0": z0, "z1": z1 }
	_layout_box("cantina_wall_w", "cantina", "wall", [x0, 0, z0], [x0 + 0.5, h, z1])
	_layout_box("cantina_wall_n", "cantina", "wall", [x0 + 0.5, 0, z1 - 0.5], [x1 - 0.5, h, z1])
	_layout_box("cantina_wall_s", "cantina", "wall", [x0 + 0.5, 0, z0], [x1 - 0.5, h, z0 + 0.5])
	_layout_box("cantina_wall_e_s", "cantina", "wall", [x1 - 0.5, 0, z0], [x1, h, cz - door])
	_layout_box("cantina_wall_e_n", "cantina", "wall", [x1 - 0.5, 0, cz + door], [x1, h, z1])
	_layout_box("cantina_door_lintel", "cantina", "overhead", [x1 - 0.5, 3.0, cz - door], [x1, h, cz + door])
	_layout_box("cantina_roof", "cantina", "roof", [x0, h, z0], [x1, h + 0.3, z1])
	var cx0 := _cantina_bar(x0, l, w, opts, cz)
	var cz0 := snappedf(cz - w * 0.3, 0.1)
	var cz1 := snappedf(cz + w * 0.18, 0.1)
	# Issue #75: every cantina has a stage, off the path from the door to the bar.
	var st: Dictionary = kit.get("cantina", {}).get("stage", {})
	var sd := float(st.get("full" if full else "small", 4.0))
	var sz1 := z1 - 0.6
	var sx := x0 + l * float(st.get("at", 0.68))
	_layout_box("cantina_stage", "cantina", "cover", [snappedf(sx - sd * 0.5, 0.1), 0, snappedf(sz1 - sd, 0.1)],
		[snappedf(sx + sd * 0.5, 0.1), float(st.get("height", 0.6)), snappedf(sz1, 0.1)], { "shape": "round", "look": "stage", "standable": true })
	var gs: Dictionary = opts.get("guards_side", {})
	if bool(opts.get("stage_dancer", false)) or gs.has("stage_dancer"):
		var stage_y := float(st.get("height", 0.6))
		var dancer_x := snappedf(sx, 0.1)
		_markers.append({
			"id": "cantina_dancer",
			"pos": [dancer_x, stage_y, snappedf(sz1 - sd * 0.5, 0.1)],
			"role": "ambient", "soldier": str(gs.get("stage_dancer", "cantina_dancer")),     # issue #1016: AZ-406's
			"face": [dancer_x, 0.0, cz],
		})
	_band(opts.get("band", {}), Vector2(snappedf(sx, 0.1), snappedf(sz1 - sd * 0.5, 0.1)), float(st.get("height", 0.6)))
	_marker("cantina_door", [x1 + 1.0, 0, cz], "waypoint")
	if patrons:
		var n := 1
		for z in [cz0 + 3.2, cz1 - 1.6]:
			_markers.append({ "id": "patron_%d" % n, "pos": [cx0 + 2.75, 0, snappedf(z, 0.1)], "role": "ambient",
				"soldier": "local_patron", "face": [cx0 - 2.0, 0, cz] })
			n += 1
	_core.append(Rect2(x0, z0, l, w))
	_zones.append({ "id": "cantina", "min": [x0, z0], "max": [x1, z1] })
	return { "x0": x0, "end": x1, "z0": z0, "z1": z1, "cz": cz }


## The band on the cantina's stage (opts "band": { players: [{ id, soldier, prop,
## at: [toward the room, across], face: [..] }] }, metres from the stage's middle;
## the home port's three, port_square.json band_*). The stage is against the north
## wall, so "toward the room" is south. ClubDressing stands each one's instrument
## in front of them (the town's "club" block).
func _band(band: Dictionary, stage: Vector2, y: float) -> void:
	for p in band.get("players", []):
		var at := Vector2(stage.x + float(p.at[1]), stage.y - float(p.at[0]))
		var to := Vector2(stage.x + float(p.face[1]), stage.y - float(p.face[0]))
		_markers.append({ "id": str(p.id), "pos": [snappedf(at.x, 0.01), y, snappedf(at.y, 0.01)], "role": "ambient",
			"soldier": str(p.soldier), "prop": str(p.prop), "face": [snappedf(to.x, 0.01), y, snappedf(to.y, 0.01)] })


## The bar: its counter, the owner behind it and the spot in front of it. Returns
## the counter's back edge.
func _cantina_bar(x0: float, l: float, w: float, opts: Dictionary, cz := 0.0) -> float:
	var cx0 := x0 + 0.5 + maxf(4.0, l * 0.25)
	var cz0 := snappedf(cz - w * 0.3, 0.1)
	var cz1 := snappedf(cz + w * 0.18, 0.1)
	# A cantina that is not on the street's line says where its room's middle is,
	# so the back bar, the stools and the taps are drawn there (CantinaDressing.bar_frame).
	_layout_box("bar_counter", "cantina", "counter", [cx0, 0, cz0], [cx0 + 2.0, 1.1, cz1], { "room_z": cz } if cz != 0.0 else {})
	var owner := { "id": "cantina_owner", "pos": [cx0 - 2.0, 0, cz], "role": "npc", "npc": "cantina_owner" }
	if opts.has("cantina_card"):
		owner["card"] = str(opts.cantina_card)
	if opts.has("cantina_look"):
		owner["look"] = str(opts.cantina_look)
	if opts.has("cantina_planet"):
		owner["planet"] = str(opts.cantina_planet)
	_markers.append(owner)
	_marker("bar_front", [cx0 + 3.5, 0, cz], "interact")
	return cx0


## Issue #261: the whole dome is the club, a rave (the kit's "club_dome", metres from
## the ring's centre): a round stage with the DJ alone on it behind the desk, facing
## the dance floor; the station's dancer on the floor beside it; ravers standing on
## the dance floor and walking loops round the room, bottles in hand.
func _club_dome(dome: Rect2, opts: Dictionary = {}) -> void:
	var k: Dictionary = kit.get("club_dome", {})
	var c := dome.get_center()
	var st: Dictionary = k.get("stage", {})
	var at := c + _v2(st.get("at", [0.0, 0.0]))
	var r := float(st.get("diameter", 8.0)) * 0.5
	var h := float(st.get("height", 0.9))
	_layout_box("cantina_stage", "cantina", "cover", [at.x - r, 0, at.y - r], [at.x + r, h, at.y + r],
		{ "shape": "round", "standable": true, "band": true, "note": "Issue #261: the rave's stage; the DJ plays here alone." })
	var floor_mid: Vector2 = c + (_v2(k.floor.min) + _v2(k.floor.max)) * 0.5
	var dj := at + (floor_mid - at).normalized() * -0.6
	_markers.append({ "id": "band_dj", "pos": [snappedf(dj.x, 0.01), h, snappedf(dj.y, 0.01)], "role": "ambient", "soldier": "club_dj_rave",
		"prop": "dj_desk", "face": [floor_mid.x, h, floor_mid.y] })
	var dz := c + _v2(k.get("dancer", [r + 2.0, 0.0]))
	_markers.append({ "id": "cantina_dancer", "pos": [dz.x, 0.0, dz.y], "role": "ambient", "soldier": "cantina_dancer",
		"face": [floor_mid.x, 0.0, floor_mid.y] })
	var n := 1
	for p in k.get("standing", []):
		var q := c + _v2(p)
		_markers.append({ "id": "raver_%d" % n, "pos": [q.x, 0, q.y], "role": "ambient", "soldier": "local_raver",
			"face": [at.x, h, at.y] })
		n += 1
	var w := 1
	for loop in k.get("walks", []):
		var pts: Array = []
		for p in loop:
			var q := c + _v2(p)
			pts.append([q.x, q.y])
		var rid := "club_walk_%d" % w
		_routes.append({ "id": rid, "points": pts })
		_markers.append({ "id": "raver_walk_%d" % w, "pos": [pts[0][0], 0, pts[0][1]], "role": "ambient", "soldier": "local_raver",
			"patrol": rid })
		w += 1
	_dome_bar(c, k, floor_mid, opts, dome.size.x * 0.5)
	_dome_lounge(c, k)
	_dome_pillars(c, k)
	if bool(opts.get("club_dome", {}).get("vip_room", false)):
		_dome_vip(c, k)
	_dome_stalls(c, k, bool(opts.get("club_dome", {}).get("droid_merchant", false)))


## Issue #392: the bar across the dance floor from the stage (the kit's "bar"), at
## the back of the dome: a counter bowed toward the room on a circle through its
## middle and its two ends (`bar_arc`), in pieces: bar_counter the straight middle
## one (Oda, bar_front and every bar's dressing go by it), the rest turned along the
## curve ("turn_deg" and "fit", as the market's crooked huts). Oda behind it,
## bar_front in front, the armed patrons along it. The curve rides on bar_counter
## ("arc") for the dressing: the counter's circle, its ends and the dome's wall the
## back bar stands against.
func _dome_bar(c: Vector2, k: Dictionary, floor_mid: Vector2, opts: Dictionary, wall_r := 36.0) -> void:
	var b: Dictionary = k.get("bar", {})
	var at := c + _v2(b.get("at", [0.0, 12.0]))
	var hd := float(b.get("depth", 3.0)) * 0.5
	var h := float(b.get("height", 1.1))
	var front := signf(floor_mid.y - at.y) if not is_equal_approx(floor_mid.y, at.y) else -1.0   # +1: its front faces +z
	var arc := bar_arc(at, Vector2(0.0, -front), float(b.get("length", 12.0)), float(b.get("bow", 0.0)))
	var pieces := maxi(1, int(b.get("pieces", 1)))
	if float(arc.r) <= 0.0 or pieces < 3:
		# Straight: one box, as long as the kit says.
		var hl := float(b.get("length", 12.0)) * 0.5
		_layout_box("bar_counter", "cantina", "counter", [at.x - hl, 0, at.y - hd], [at.x + hl, h, at.y + hd],
			{ "front": "+z" if front > 0.0 else "-z", "note": "Issue #392: the rave's long bar, across the floor from the stage." })
	else:
		var r := float(arc.r)
		var half := float(arc.half)
		var mid_half := asin(clampf(float(b.get("middle", 4.0)) * 0.5 / r, 0.0, 1.0))
		var side := (pieces - 1) / 2
		var step := (half - mid_half) / side
		# The middle one: straight across the curve's middle, centred between its
		# middle and its ends so the curve runs through it.
		var hm := r * sin(mid_half)
		var sag := r * (1.0 - cos(mid_half)) * 0.5
		var mc: Vector2 = at + (arc.back as Vector2) * sag
		var ac: Vector2 = arc.c
		_layout_box("bar_counter", "cantina", "counter", [snappedf(mc.x - hm, 0.01), 0, snappedf(mc.y - hd, 0.01)],
			[snappedf(mc.x + hm, 0.01), h, snappedf(mc.y + hd, 0.01)],
			{ "front": "+z" if front > 0.0 else "-z", "note": "Issue #392: the rave's bar, the straight middle of its curve.",
				"arc": { "c": [snappedf(ac.x, 0.001), snappedf(ac.y, 0.001)], "r": snappedf(r, 0.001), "half_deg": snappedf(rad_to_deg(half), 0.01),
					"back": [arc.back.x, arc.back.y], "depth": hd * 2.0,
					"wall": [c.x, c.y, wall_r - float(b.get("back_in", 0.9))], "back_span": float(b.get("back_span", 8.0)) } })
		var pn := 1
		for s in [-1.0, 1.0]:
			for i in side:
				var a0 := mid_half + step * i
				var a1 := a0 + step
				var am: float = s * (a0 + a1) * 0.5
				var p := bar_point(arc, am, 0.0)
				var along := bar_tangent(arc, am)
				var chord := 2.0 * r * sin(step * 0.5) + hd * 2.0 * tan(step * 0.5)    # meet on the front face too
				var ex := absf(along.x) * chord * 0.5 + absf(along.y) * hd
				var ez := absf(along.y) * chord * 0.5 + absf(along.x) * hd
				_layout_box("bar_counter_%d" % pn, "cantina", "counter", [snappedf(p.x - ex, 0.01), 0, snappedf(p.y - ez, 0.01)],
					[snappedf(p.x + ex, 0.01), h, snappedf(p.y + ez, 0.01)],
					{ "turn_deg": snappedf(rad_to_deg(atan2(-along.y, along.x)), 0.01), "fit": [snappedf(chord, 0.001), hd * 2.0],
						"hollow": true, "note": "Issue #392: a piece of the bar's curve, turned along it (its square box overlaps its neighbours')." })
				pn += 1
	var oz := at.y - front * (hd + float(b.get("owner", 2.0)))
	var owner := { "id": "cantina_owner", "pos": [at.x, 0, oz], "role": "npc", "npc": "cantina_owner",
		"face": [at.x, 0, at.y] }
	for key in ["card", "look", "planet"]:
		if opts.has("cantina_" + key):
			owner[key] = str(opts["cantina_" + key])
	_markers.append(owner)
	_marker("bar_front", [at.x, 0, at.y + front * (hd + float(b.get("front", 2.5)))], "interact")
	var n := 1
	for p in k.get("patrons", []):
		var q: Vector2
		var f: Vector2
		if float(arc.r) > 0.0:
			# [degrees round the curve, metres out from its front edge] for both.
			q = bar_point(arc, deg_to_rad(float(p[0])), hd + float(p[1]))
			f = bar_point(arc, deg_to_rad(float(p[2])), hd + float(p[3]))
		else:
			q = c + Vector2(float(p[0]), float(p[1]))
			f = c + Vector2(float(p[2]), float(p[3]))
		_markers.append({ "id": "patron_%d" % n, "pos": [snappedf(q.x, 0.01), 0, snappedf(q.y, 0.01)], "role": "ambient", "soldier": "local_patron",
			"face": [snappedf(f.x, 0.01), 0, snappedf(f.y, 0.01)] })
		n += 1


## The bar's curve: a circle through its middle `at` and its two ends, `length`
## apart and `bow` metres further toward `back` (the way to the wall, away from the
## room), so it bows toward the room. { c: the circle's centre, r, half: the angle
## either side of the middle to an end, back }; r 0 when it is straight.
static func bar_arc(at: Vector2, back: Vector2, length: float, bow: float) -> Dictionary:
	if bow <= 0.001:
		return { "c": at, "r": 0.0, "half": 0.0, "back": back }
	var r := (length * length * 0.25 + bow * bow) / (2.0 * bow)
	return { "c": at + back * r, "r": r, "half": asin(clampf(length * 0.5 / r, 0.0, 1.0)), "back": back }


## A point on the bar's curve `ang` radians round from its middle (+ toward the
## side to the right of `back`), `out` metres off its middle line toward the room.
static func bar_point(arc: Dictionary, ang: float, out: float) -> Vector2:
	var back: Vector2 = arc.back
	var right := Vector2(back.y, -back.x)
	var rr := float(arc.r) + out
	return (arc.c as Vector2) - back * rr * cos(ang) + right * rr * sin(ang)


## The way along the bar's curve at `ang` (toward + angles).
static func bar_tangent(arc: Dictionary, ang: float) -> Vector2:
	var back: Vector2 = arc.back
	var right := Vector2(back.y, -back.x)
	return (back * sin(ang) + right * cos(ang)).normalized()


## Issue #392: the lounge round the bar: booths, each with a low table in front,
## and high cocktail tables, with patrons standing round them in twos and threes.
## The tables are round boxes, so they block like the jazz club's.
func _dome_lounge(c: Vector2, k: Dictionary) -> void:
	var l: Dictionary = k.get("lounge", {})
	var bk: Dictionary = l.get("booth", {})
	var tk: Dictionary = l.get("table", {})
	var stand := float(l.get("stand", 1.25))
	var n := 1
	var people := 0
	for b in l.get("booths", []):
		var face := _face(str(b.get("face", "-z")))
		var t := _dome_booth("lounge_booth_%d" % n, "lounge_booth_table_%d" % n, c + _v2(b.at), str(b.get("face", "-z")),
			float(b.get("length", 3.0)), bk)
		# Its people stand on the open side, either side of the way the seat looks.
		var ang := face.angle()
		for i in int(b.get("people", 0)):
			people += 1
			_lounge_patron(people, t + Vector2.from_angle(ang + (PI / 3.0 if i % 2 == 0 else -PI / 3.0)) * stand, t)
		n += 1
	n = 1
	for tb in l.get("tables", []):
		var t := c + _v2(tb.at)
		var r := float(tk.get("r", 0.4))
		_layout_box("lounge_table_%d" % n, "cantina", "cover", [t.x - r, 0, t.y - r], [t.x + r, float(tk.get("h", 1.08)), t.y + r],
			{ "shape": "round" })
		var count := int(tb.get("people", 0))
		for i in count:
			people += 1
			_lounge_patron(people, t + Vector2.from_angle(deg_to_rad(float(tb.get("turn", 0.0))) + TAU * i / maxf(count, 1)) * stand, t)
		n += 1
	# The pockets of couches either side of the bar: a booth along the back and one
	# down each side, round one low table, open on one side; people at the mouth.
	n = 1
	for pk in l.get("pockets", []):
		var t := c + _v2(pk.at)
		var size := _v2(pk.get("size", [2.8, 3.0]))
		var open_s := str(pk.get("open", "-z"))
		var open := _face(open_s)
		var across := Vector2(-open.y, open.x)
		var depth := float(bk.get("depth", 0.7))
		var hw := size.x * 0.5
		var hz := size.y * 0.5
		var back_s := str({ "+z": "-z", "-z": "+z", "+x": "-x", "-x": "+x" }.get(open_s, "+z"))
		# The back booth's seat back is the nook's far edge plus its seat; it looks out.
		_pocket_booth("lounge_pocket_%d_back" % n, t - open * (hz + depth), open_s, size.x + depth * 2.0, bk)
		# Each side's seat back is on the nook's side; they look across at each other.
		# Short of the back booth, so the boxes only touch.
		var side_len := size.y - 0.1
		for sd in [-1.0, 1.0]:
			var face_v: Vector2 = -across * float(sd)
			_pocket_booth("lounge_pocket_%d_%s" % [n, "l" if sd < 0.0 else "r"], t + across * sd * (hw + depth) + open * 0.05,
				_face_of(face_v), side_len, bk)
		var tr := float(bk.get("table_r", 0.38))
		_layout_box("lounge_pocket_%d_table" % n, "cantina", "cover", [t.x - tr, 0, t.y - tr], [t.x + tr, float(bk.get("table_h", 0.72)), t.y + tr],
			{ "shape": "round", "note": "A pocket of couches' low table (%s side open)." % open_s })
		var count := int(pk.get("people", 0))
		for i in count:
			people += 1
			var u := 0.0 if count == 1 else lerpf(-0.5, 0.5, float(i) / (count - 1))
			_lounge_patron(people, t + open * (hz + 0.3) + across * u * hw * 0.9, t)
		n += 1


## A leather booth (box `id`, its seat's back on `at`, looking `face`, `length`
## along the back) with its low round table in front (box `table_id`); `bk` is the
## lounge's booth sizes. Returns the table's middle.
func _dome_booth(id: String, table_id: String, at: Vector2, face_s: String, length: float, bk: Dictionary) -> Vector2:
	var face := _face(face_s)
	var across := Vector2(-face.y, face.x)
	var hl := length * 0.5
	var a := at - across * hl
	var e := at + across * hl + face * float(bk.get("depth", 0.7))
	_layout_box(id, "cantina", "cover", [minf(a.x, e.x), 0, minf(a.y, e.y)], [maxf(a.x, e.x), float(bk.get("height", 1.2)), maxf(a.y, e.y)],
		{ "face": face_s, "back": [at.x, at.y] })
	var t := at + face * float(bk.get("table_at", 1.15))
	var tr := float(bk.get("table_r", 0.38))
	_layout_box(table_id, "cantina", "cover", [t.x - tr, 0, t.y - tr], [t.x + tr, float(bk.get("table_h", 0.72)), t.y + tr],
		{ "shape": "round" })
	return t


## A booth with no table of its own (a pocket's): its seat's back on `at`, looking
## `face_s`, `length` along the back.
func _pocket_booth(id: String, at: Vector2, face_s: String, length: float, bk: Dictionary) -> void:
	var face := _face(face_s)
	var across := Vector2(-face.y, face.x)
	var a := at - across * length * 0.5
	var e := at + across * length * 0.5 + face * float(bk.get("depth", 0.7))
	_layout_box(id, "cantina", "cover", [snappedf(minf(a.x, e.x), 0.01), 0, snappedf(minf(a.y, e.y), 0.01)],
		[snappedf(maxf(a.x, e.x), 0.01), float(bk.get("height", 1.2)), snappedf(maxf(a.y, e.y), 0.01)],
		{ "face": face_s, "back": [snappedf(at.x, 0.01), snappedf(at.y, 0.01)], "booth": true })


## The kit's "pillars": four tall light pillars, each a round column in pieces
## between thin round rings (a lip to land on), all boxes, so they block and
## hold you up. ClubDressing draws them (RavePillars) and runs their light.
func _dome_pillars(c: Vector2, k: Dictionary) -> void:
	var pk: Dictionary = k.get("pillars", {})
	if pk.is_empty():
		return
	var r := float(pk.get("r", 0.45))
	var lip := float(pk.get("lip", 0.3))
	var t := float(pk.get("ring_t", 0.12)) * 0.5
	var top := float(pk.get("height", 20.0))
	var rings: Array = pk.get("rings", [])
	var n := 1
	for p in pk.get("at", []):
		var q := c + _v2(p)
		var y0 := 0.0
		var kk := 1
		for ry in rings + [top + t]:
			var y1 := float(ry) - t
			_layout_box("rave_pillar_%d_%d" % [n, kk], "cantina", "solid", [q.x - r, snappedf(y0, 0.01), q.y - r], [q.x + r, snappedf(y1, 0.01), q.y + r],
				{ "shape": "round", "pillar": n, "note": "A rave light pillar, between its rings." })
			if kk <= rings.size():
				_layout_box("rave_pillar_%d_ring_%d" % [n, kk], "cantina", "solid", [q.x - r - lip, snappedf(y1, 0.01), q.y - r - lip],
					[q.x + r + lip, snappedf(float(ry) + t, 0.01), q.y + r + lip], { "shape": "round", "standable": true, "pillar": n,
						"note": "A thin ring round a rave light pillar: a lip to stand on." })
			y0 = float(ry) + t
			kk += 1
		n += 1


## Issue #905: the VIP back room (the kit's "club_dome.vip_room"), on a planet whose
## club_dome has "vip_room": true. Rails round a corner of the dome with a gap in
## the front, a velvet curtain along the back, a Rave Dancer on each round podium,
## booths along the sides and the bouncer outside the gap. Boxes are vip_*, drawn
## by ClubDressing._rave_vip (and the booths by _rave_lounge).
func _dome_vip(c: Vector2, k: Dictionary) -> void:
	var v: Dictionary = k.get("vip_room", {})
	if v.is_empty():
		return
	var mid := c + _v2(v.get("at", [0.0, 0.0]))
	var half := _v2(v.get("size", [12.0, 10.0])) * 0.5
	var rail: Array = v.get("rail", [0.2, 1.0])
	var t := float(rail[0])
	var rh := float(rail[1])
	var open := _face(str(v.get("open", "+z")))
	var gap := float(v.get("gap", 2.6)) * 0.5
	var x0 := mid.x - half.x
	var x1 := mid.x + half.x
	var z0 := mid.y - half.y
	var z1 := mid.y + half.y
	# The four sides as [from, to] corners, inside the room's edge; the open side
	# is split round its gap, the side opposite it is the curtain.
	var sides := {
		"+z": [Vector2(x0, z1 - t), Vector2(x1, z1)], "-z": [Vector2(x0, z0), Vector2(x1, z0 + t)],
		"+x": [Vector2(x1 - t, z0 + t), Vector2(x1, z1 - t)], "-x": [Vector2(x0, z0 + t), Vector2(x0 + t, z1 - t)],
	}
	var open_s := str(v.get("open", "+z"))
	var back_s := str({ "+z": "-z", "-z": "+z", "+x": "-x", "-x": "+x" }.get(open_s, "-z"))
	var n := 1
	for s in sides:
		var a: Vector2 = sides[s][0]
		var b: Vector2 = sides[s][1]
		if s == back_s:
			_layout_box("vip_curtain", "cantina", "cover", [a.x, 0, a.y], [b.x, float(v.get("curtain_h", 3.2)), b.y],
				{ "note": "Issue #905: the VIP room's back curtain." })
			continue
		if s == open_s:
			# Two rails either side of the gap in the middle of the open side.
			if absf(open.y) > 0.5:
				for r in [[a.x, mid.x - gap], [mid.x + gap, b.x]]:
					_layout_box("vip_rail_%d" % n, "cantina", "cover", [float(r[0]), 0, a.y], [float(r[1]), rh, b.y], { "rail": true })
					n += 1
			else:
				for r in [[a.y, mid.y - gap], [mid.y + gap, b.y]]:
					_layout_box("vip_rail_%d" % n, "cantina", "cover", [a.x, 0, float(r[0])], [b.x, rh, float(r[1])], { "rail": true })
					n += 1
			continue
		_layout_box("vip_rail_%d" % n, "cantina", "cover", [a.x, 0, a.y], [b.x, rh, b.y], { "rail": true })
		n += 1
	# Podiums, a Rave Dancer on each, facing the room's open side.
	var pk: Dictionary = v.get("podium", {})
	var pr := float(pk.get("r", 0.8))
	var ph := float(pk.get("h", 0.6))
	var look := mid + open * Vector2(half.x, half.y).dot(open.abs()) * 0.5
	var who: Array = v.get("dancers", ["rave_dancer"])
	n = 1
	for p in v.get("podiums", []):
		var q := c + _v2(p)
		_layout_box("vip_podium_%d" % n, "cantina", "cover", [q.x - pr, 0, q.y - pr], [q.x + pr, ph, q.y + pr],
			{ "shape": "round", "standable": true, "podium": true })
		_markers.append({ "id": "vip_dancer_%d" % n, "pos": [snappedf(q.x, 0.01), ph, snappedf(q.y, 0.01)], "role": "ambient",
			"soldier": str(who[(n - 1) % who.size()]), "face": [snappedf(look.x, 0.01), ph, snappedf(look.y, 0.01)] })
		n += 1
	var bk: Dictionary = k.get("lounge", {}).get("booth", {})
	n = 1
	for b in v.get("booths", []):
		_dome_booth("vip_booth_%d" % n, "vip_booth_table_%d" % n, c + _v2(b.at), str(b.get("face", "+x")), float(b.get("length", 3.0)), bk)
		n += 1
	if v.has("bouncer"):
		var bq := c + _v2(v.bouncer)
		var out := bq + open * 4.0
		_markers.append({ "id": "vip_bouncer", "pos": [snappedf(bq.x, 0.01), 0, snappedf(bq.y, 0.01)], "role": "ambient",
			"soldier": "rave_bouncer", "face": [snappedf(out.x, 0.01), 0, snappedf(out.y, 0.01)] })


func _lounge_patron(n: int, at: Vector2, table: Vector2) -> void:
	_markers.append({ "id": "lounge_patron_%d" % n, "pos": [snappedf(at.x, 0.01), 0, snappedf(at.y, 0.01)], "role": "ambient",
		"soldier": "local_patron", "face": [table.x, 0, table.y], "lounge": true })


## Issue #392: the stalls round the rave (the kit's "stall" sizes): the fence's,
## on the way from the hallway to the bar (stall_fn1 / vendor_1, its trade in
## content/core/vendors), the droid merchant's where the planet has one
## (`droids`: droids.json "club_vendor"), and the rave stalls round the edge, set
## dressing with a merchant at each.
func _dome_stalls(c: Vector2, k: Dictionary, droids := false) -> void:
	var f: Dictionary = k.get("fence", {})
	if not f.is_empty():
		_dome_stall("stall_fn1", "vendor_1", c + _v2(f.at), str(f.get("face", "-z")), k, "")
	var dv: Dictionary = k.get("droid_vendor", {})
	if droids and not dv.is_empty():
		_dome_stall("stall_droids", "droid_vendor_club", c + _v2(dv.at), str(dv.get("face", "+z")), k, "")
	var n := 1
	for s in k.get("stalls", []):
		_dome_stall("stall_rave_%d" % n, "rave_vendor_%d" % n, c + _v2(s.at), str(s.get("face", "+x")), k, "rave")
		n += 1


func _dome_stall(id: String, keeper: String, at: Vector2, face_s: String, k: Dictionary, wares: String) -> void:
	var sk: Dictionary = k.get("stall", {})
	var size := _v2(sk.get("size", [4.0, 1.0]))
	var face := _face(face_s)
	var across := Vector2(-face.y, face.x)
	var ext := across.abs() * size.x * 0.5 + face.abs() * size.y * 0.5
	var extra := { "look": "stall", "face": face_s }
	if wares != "":
		extra["wares"] = wares
	_layout_box(id, "cantina", "cover", [at.x - ext.x, 0, at.y - ext.y], [at.x + ext.x, float(sk.get("height", 1.1)), at.y + ext.y], extra)
	var bc := at - face * float(sk.get("back", 3.3))
	var bext := across.abs() * size.x * 0.5 + face.abs() * 0.2
	_layout_box(id + "_back", "cantina", "solid", [bc.x - bext.x, 0, bc.y - bext.y], [bc.x + bext.x, float(sk.get("back_h", 2.6)), bc.y + bext.y],
		{ "look": "stall_back" })
	var m := at - face * float(sk.get("keeper", 1.8))
	var mk := { "id": keeper, "pos": [snappedf(m.x, 0.01), 0, snappedf(m.y, 0.01)], "role": "ambient", "soldier": "local_merchant",
		"face": [snappedf(at.x + face.x * 4.0, 0.01), 0, snappedf(at.y + face.y * 4.0, 0.01)] }
	if k.has("merchant"):
		mk["profile"] = (k.merchant as Dictionary).duplicate()      # issue #392: they move to the music
	_markers.append(mk)


## "+x" / "-x" / "+z" / "-z" as a direction on the (x, z) floor.
static func _face(f: String) -> Vector2:
	return { "+x": Vector2.RIGHT, "-x": Vector2.LEFT, "+z": Vector2.DOWN, "-z": Vector2.UP }.get(f, Vector2.UP)


static func _v2(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


## Issue #75: the merchants' stalls, in the square in front of the cantina, both
## sides of the street (the port's stall: a counter facing the street, a back
## panel, the merchant between them).
func _front_stalls(x0: float, length: float, n: int, sh: float) -> void:
	for i in n:
		var north := i % 2 == 0
		var sx := x0 + 2.0 + (i / 2) * 8.0
		var sg := 1.0 if north else -1.0
		var id := "stall_f%s%d" % ["n" if north else "s", i / 2 + 1]
		var c0 := sg * (sh + 1.0)
		var c1 := sg * (sh + 2.0)
		var b0 := sg * (sh + 4.6)
		var b1 := sg * (sh + 5.0)
		_layout_box(id, "square", "cover", [sx, 0, minf(c0, c1)], [sx + 4.0, 1.1, maxf(c0, c1)],
			{ "look": "stall", "face": "-z" if north else "+z" })
		_layout_box(id + "_back", "square", "solid", [sx, 0, minf(b0, b1)], [sx + 4.0, 2.6, maxf(b0, b1)], { "look": "stall_back" })
		_markers.append({ "id": "vendor_%d" % (i + 1), "pos": [sx + 2.0, 0, sg * (sh + 3.3)], "role": "ambient",
			"soldier": "local_merchant", "face": [sx + 2.0, 0, 0] })
	_core.append(Rect2(x0, -(sh + 5.5), length, 2.0 * (sh + 5.5)))
	_zones.append({ "id": "square", "min": [x0, -(sh + 5.5)], "max": [x0 + length, sh + 5.5] })


## Issue #114: on the station, four short gray homes beside the cantina, two
## each side of the street past the square's stalls, their doors facing in.
## Issue #1016: `hk` ({ look, style, number }) gives all four another look (AZ-406's
## guard bunks), numbered "<number><1..4>".
func _cantina_homes(cantina: Dictionary, sh: float, hk: Dictionary = {}) -> void:
	var z0 := maxf(sh + 5.5, float(cantina.z1)) + 1.0
	var looks := [["hut_block", "hut_round"], ["hut_stepped", "hut_block"]]
	for side in 2:
		var north := side == 0
		var sg := 1.0 if north else -1.0
		for k in 2:
			var x0 := float(cantina.end) - 2.0 + k * 10.0
			var h := 3.5 if k == 0 else 4.0
			var extra := { "look": looks[side][k], "face": "-z" if north else "+z", "style": "gray" }
			if hk.has("look"):
				extra["look"] = str(hk.look)
				extra["style"] = str(hk.get("style", "gray"))
				extra["number"] = "%s%d" % [str(hk.get("number", "")), side * 2 + k + 1]
			if str(extra.look) == "hut_round":
				extra["shape"] = "round"
			_layout_box("cantina_home_%s_%02d" % ["n" if north else "s", k + 1], "cantina_homes", "solid",
				[x0, 0, minf(sg * z0, sg * (z0 + 6.0))], [x0 + 6.0, h, maxf(sg * z0, sg * (z0 + 6.0))], extra)
	var x := float(cantina.end) - 2.0
	_core.append(Rect2(x, -(z0 + 6.0), 16.0, 2.0 * (z0 + 6.0)))
	_zones.append({ "id": "cantina_homes", "min": [x, -(z0 + 6.0)], "max": [x + 16.0, z0 + 6.0] })


## Issue #1016: the cantina as the prison guards' (AZ-406's "guards_side"): round
## tables with off-duty guards and squid-cyborg patrons standing round them,
## groups standing together outside, and dancers working the room. Places are
## metres from the cantina's door wall (dx, negative toward the bar) and across (z).
func _guards_side(cantina: Dictionary, gs: Dictionary) -> void:
	var door_x := float(cantina.end)
	var cz := float(cantina.get("cz", 0.0))          # a cantina off the street's middle (beside a palace)
	var tk: Dictionary = gs.get("table", {})
	var r := float(tk.get("r", 0.55))
	var seated: Array = []          # where everyone stands, for the dancers' stops
	var count := {}
	var n := 1
	for tb in gs.get("tables", []):
		var t := Vector2(door_x + float(tb.at[0]), cz + float(tb.at[1]))
		_layout_box("cantina_table_%d" % n, "cantina", "cover", [snappedf(t.x - r, 0.01), 0, snappedf(t.y - r, 0.01)],
			[snappedf(t.x + r, 0.01), float(tk.get("h", 0.8)), snappedf(t.y + r, 0.01)], { "shape": "round" })
		_gather(tb, t, float(tb.get("stand", gs.get("stand", 1.3))), gs, count, seated)
		n += 1
	for gp in gs.get("groups", []):
		_gather(gp, Vector2(door_x + float(gp.at[0]), cz + float(gp.at[1])), float(gp.get("stand", gs.get("stand", 1.3))), gs, count, seated)
	_room_dancers(door_x, gs.get("room_dancers", {}), seated, cz)


## The people round one table or group, evenly round it facing its middle: an
## off-duty guard ("guard") on a Territory post, or a patron ("patron") dealt the
## next of the patrons' looks.
func _gather(spot: Dictionary, t: Vector2, stand: float, gs: Dictionary, count: Dictionary, seated: Array) -> void:
	var who: Array = spot.get("people", [])
	var turn := deg_to_rad(float(spot.get("turn", 0.0)))
	for i in who.size():
		var q := t + Vector2.from_angle(turn + TAU * i / who.size()) * stand
		var kind := str(who[i])
		count[kind] = int(count.get(kind, 0)) + 1
		var mk := { "pos": [snappedf(q.x, 0.01), 0, snappedf(q.y, 0.01)], "face": [snappedf(t.x, 0.01), 0, snappedf(t.y, 0.01)] }
		if kind == "guard":
			var od: Dictionary = gs.get("off_duty", {})
			mk["id"] = "%s_%d" % [str(od.get("prefix", "offduty")), count[kind]]
			mk["role"] = "trooper_post"
			mk["soldier"] = str(od.get("soldier", "yard_trooper"))
		else:
			# "patron" is the block "patrons"; any other kind names its own (the Crown's "squid": "squids").
			var pk: Dictionary = gs.get(kind + "s", gs.get("patrons", {}))
			mk["id"] = "%s_%d" % [str(pk.get("prefix", "patron")), count[kind]]
			mk["role"] = "ambient"
			mk["soldier"] = str(pk.get("soldier", "local_patron"))
			var looks: Array = pk.get("looks", [])
			if not looks.is_empty():
				mk["profile"] = { "archetype": str(looks[(int(count[kind]) - 1) % looks.size()]) }   # TownDemo lays it over the profile
		_markers.append(mk)
		seated.append(q)


## Dancers working the room: one loop of stops between the tables, each dancer
## starting at another stop (spread evenly round it), the route's "faces" turning
## her at each stop to the nearest person within reach (GuardBrain.patrol_faces).
func _room_dancers(door_x: float, rd: Dictionary, seated: Array, cz := 0.0) -> void:
	var pts: Array = []
	var faces: Array = []
	var reach := float(rd.get("reach", 2.0))
	for p in rd.get("stops", []):
		var q := Vector2(door_x + float(p[0]), cz + float(p[1]))
		pts.append([snappedf(q.x, 0.01), snappedf(q.y, 0.01)])
		var best := Vector2.INF
		for o in seated:
			if q.distance_to(o) <= reach and (best == Vector2.INF or q.distance_to(o) < q.distance_to(best)):
				best = o
		faces.append([snappedf(best.x, 0.01), snappedf(best.y, 0.01)] if best != Vector2.INF else [])
	var who: Array = rd.get("soldiers", [])
	var looks: Array = rd.get("looks", [])
	if pts.size() < 2:
		return
	for i in who.size():
		var k := (pts.size() * i) / who.size()
		var id := "cantina_dancer_room_%d" % (i + 1)
		var rp: Array = pts.slice(k) + pts.slice(0, k)
		var rf: Array = faces.slice(k) + faces.slice(0, k)
		_routes.append({ "id": id, "points": rp, "faces": rf })
		var look_at: Array = rf[0] if not (rf[0] as Array).is_empty() else rp[1]
		var mk := { "id": id, "pos": [rp[0][0], 0, rp[0][1]], "role": "ambient", "soldier": str(who[i]), "patrol": id,
			"face": [look_at[0], 0, look_at[1]] }
		if i < looks.size() and str(looks[i]) != "":
			mk["profile"] = { "archetype": str(looks[i]) }
		_markers.append(mk)


## Issue #607: the droids' street patrol ("street_patrol", read by DroidController):
## down the middle of the main street from the cantina door to the gate and back,
## where nothing stands (the front stalls are past the street's edge).
func _street_patrol(x_door: float, x_gate: float) -> void:
	var xa := x_door + 4.0
	var xb := maxf(xa + 6.0, x_gate - 4.0)
	_routes.append({ "id": "street_patrol", "points": [[xa, 0.0], [xb, 0.0]] })


## Issue #75: locals who walk the streets (and fight, like every local): loops up
## and down the main street from the cantina door to the gate, each its own.
func _roamers(n: int, x_door: float, x_gate: float, _sh: float) -> void:
	for k in n:
		var zr := 1.5 + float(k % 3) * 1.5
		var inset := float(k % 2) * 6.0
		var xa := x_door + 2.0 + inset
		var xb := maxf(xa + 6.0, x_gate - 3.0 - inset)
		var id := "roamer_%d" % (k + 1)
		_routes.append({ "id": "roam_" + id, "points": [[xa, -zr], [xb, -zr], [xb, zr], [xa, zr], [xa, -zr]] })
		_markers.append({ "id": id, "pos": [xa, 0, -zr], "role": "ambient", "soldier": "local_resident",
			"patrol": "roam_" + id })


## Issue #75: the port's round landing pit (content/core/planets/town_kit.json
## "pit", copied from port_town.json), centred at (cx, 0), ringed in paving.
## `ramps`: more ramps (pit-local boxes) cut into the bowl, one per extra tunnel;
## `lanes`: pit-local rects (x, z) where those tunnels run, kept clear of crates.
func _pit(cx: float, drop: Array = [], ramps: Array = [], lanes: Array = []) -> void:
	var pk: Dictionary = kit.get("pit", {})
	var half := float(pk.get("half", 28.0))
	var ring := float(pk.get("ring", 6.0))
	var o := half + ring
	for b in (pk.get("boxes", []) as Array) + ramps:
		if drop.has(str(b.id)):
			continue                   # issue #99: the station's pit has one way out, the hallway
		if str(b.kind) == "cover" and lanes.any(func(l): return (l as Rect2).intersects(
				Rect2(float(b.min[0]), float(b.min[2]), float(b.max[0]) - float(b.min[0]), float(b.max[2]) - float(b.min[2])))):
			continue                   # a crate in another tunnel's way down
		var nb: Dictionary = (b as Dictionary).duplicate(true)
		if nb.has("gaps"):
			nb["gaps"] = (nb.gaps as Array).filter(func(g): return not drop.has(str(g))) \
				+ ramps.map(func(r): return str(r.id))
		nb["zone"] = "landing_bay"
		nb["min"] = [float(b.min[0]) + cx, b.min[1], b.min[2]]
		nb["max"] = [float(b.max[0]) + cx, b.max[1], b.max[2]]
		_boxes.append(nb)
	_layout_box("bay_ground_n", "landing_bay", "floor", [cx - o, -0.5, half], [cx + o, 0, o])
	_layout_box("bay_ground_s", "landing_bay", "floor", [cx - o, -0.5, -o], [cx + o, 0, -half])
	_layout_box("bay_ground_w", "landing_bay", "floor", [cx - o, -0.5, -half], [cx - half, 0, half])
	_layout_box("bay_ground_e", "landing_bay", "floor", [cx + half, -0.5, -half], [cx + o, 0, half])
	var sp: Array = pk.get("spawn", [6, -6, 13])
	_marker("player_spawn", [float(sp[0]) + cx, float(sp[1]), float(sp[2])], "spawn")
	_zones.append({ "id": "landing_bay", "min": [cx - o, -o], "max": [cx + o, o] })


## Two landing pits inside the walls (opts.bay "pits": the red port's Crown): the
## kit's `pit` built twice from x0 east, one north of the main street and its
## mirror south of it, each ringed in `ring` metres of floor. The north pit is
## the port's own: the player's `ship`, the `spare_pad`, the spawn and the kit's
## `pit.markers` (the salesman), every id as the kit has it. The south pit's ids
## end "_b" and its bay 1 holds a parked ship (the kit's second bay ship). Zone
## "spaceport", as the home port's Pit. `pit.lining` (say "metal") is stamped on
## the bowls, the floors and the ramps for the decor (TownDecor.material_for). The
## town's ground is cut round both (a ramp runs up through the ground's level).
func _pits(x0: float, sh: float) -> void:
	var pk: Dictionary = kit.get("pit", {})
	var half := float(pk.get("half", 28.0))
	var ring := float(pk.get("ring", 6.0))
	var o := half + ring
	var cx := x0 + o
	var cz := sh + 1.0 + o
	var lining := str(pk.get("lining", ""))
	var holes: Array = []
	for sd in [1.0, -1.0]:
		var side := float(sd)
		var tag := "" if side > 0.0 else "_b"
		var c := Vector2(cx, cz * side)
		for b in pk.get("boxes", []):
			var nb: Dictionary = (b as Dictionary).duplicate(true)
			nb.erase("note")
			nb["id"] = str(b.id) + tag
			nb["zone"] = "spaceport"
			var za := float(b.min[2]) * side
			var zb := float(b.max[2]) * side
			var mn := [snappedf(float(b.min[0]) + c.x, 0.01), b.min[1], snappedf(minf(za, zb) + c.y, 0.01)]
			var mx := [snappedf(float(b.max[0]) + c.x, 0.01), b.max[1], snappedf(maxf(za, zb) + c.y, 0.01)]
			if nb.has("gaps"):
				nb["gaps"] = (nb.gaps as Array).map(func(g): return str(g) + tag)
			if side < 0.0 and str(nb.get("rise_toward", "")).ends_with("z"):
				nb["rise_toward"] = "+z" if str(nb.rise_toward) == "-z" else "-z"
			if side < 0.0 and str(b.id) == "ship":
				# The mirror of the player's bay: a parked ship stands on it.
				var ships: Array = kit.get("bay_ships", ["freighter"])
				var sid := str(ships[1 % ships.size()])
				var dims: Array = kit.get("ship_boxes", {}).get(sid, [9.0, 2.5, 8.0])
				var mid := Vector2((float(mn[0]) + float(mx[0])) * 0.5, (float(mn[2]) + float(mx[2])) * 0.5)
				mn = [snappedf(mid.x - float(dims[0]) * 0.5, 0.01), b.min[1], snappedf(mid.y - float(dims[2]) * 0.5, 0.01)]
				mx = [snappedf(mid.x + float(dims[0]) * 0.5, 0.01), float(b.min[1]) + float(dims[1]), snappedf(mid.y + float(dims[2]) * 0.5, 0.01)]
				nb["ship"] = sid
				nb["parked_yaw_deg"] = 90
			if lining != "" and str(b.kind) in ["bowl", "floor", "ramp"]:
				nb["lining"] = lining
			nb["min"] = mn
			nb["max"] = mx
			_boxes.append(nb)
		var extra := { "lining": lining } if lining != "" else {}
		_layout_box("bay_ring_n" + tag, "spaceport", "floor", [c.x - o, -0.5, c.y + half], [c.x + o, 0, c.y + o], extra)
		_layout_box("bay_ring_s" + tag, "spaceport", "floor", [c.x - o, -0.5, c.y - o], [c.x + o, 0, c.y - half], extra)
		_layout_box("bay_ring_w" + tag, "spaceport", "floor", [c.x - o, -0.5, c.y - half], [c.x - half, 0, c.y + half], extra)
		_layout_box("bay_ring_e" + tag, "spaceport", "floor", [c.x + half, -0.5, c.y - half], [c.x + o, 0, c.y + half], extra)
		var r := Rect2(c.x - o, c.y - o, 2.0 * o, 2.0 * o)
		_core.append(r)
		holes.append(r)
	var sp: Array = pk.get("spawn", [6, -6, 13])
	_marker("player_spawn", [float(sp[0]) + cx, float(sp[1]), float(sp[2]) + cz], "spawn")
	for m in pk.get("markers", []):
		var nm: Dictionary = (m as Dictionary).duplicate(true)
		nm.erase("note")
		nm["pos"] = [float(m.pos[0]) + cx, m.pos[1], float(m.pos[2]) + cz]
		if nm.has("face"):
			nm["face"] = [float(m.face[0]) + cx, m.face[1], float(m.face[2]) + cz]
		_markers.append(nm)
	_zones.append({ "id": "spaceport", "min": [cx - o, -cz - o], "max": [cx + o, cz + o] })
	_cut_ground(holes)


## The town's one ground box cut round `holes` (Rect2s in x, z): strips across
## the town, south to north, each strip's runs between the holes; strips with
## the same runs are one box. The first piece keeps the id "ground", the rest
## are "ground_2" and on. Pieces butt, so no two share a plane.
func _cut_ground(holes: Array) -> void:
	var g := {}
	for b in _boxes:
		if str(b.id) == "ground":
			g = b
	if g.is_empty() or holes.is_empty():
		return
	_boxes.erase(g)
	var x0 := float(g.min[0])
	var x1 := float(g.max[0])
	var zs: Array = [float(g.min[2]), float(g.max[2])]
	for h in holes:
		for z in [(h as Rect2).position.y, (h as Rect2).end.y]:
			if z > float(g.min[2]) and z < float(g.max[2]) and not zs.has(z):
				zs.append(z)
	zs.sort()
	var strips: Array = []          ## [z0, z1, [[xa, xb], ...]]
	for i in zs.size() - 1:
		var zm := (float(zs[i]) + float(zs[i + 1])) * 0.5
		var cuts: Array = []
		for h in holes:
			var hr := h as Rect2
			if zm > hr.position.y and zm < hr.end.y:
				cuts.append([maxf(hr.position.x, x0), minf(hr.end.x, x1)])
		cuts.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
		var runs: Array = []
		var x := x0
		for c in cuts:
			if float(c[0]) > x:
				runs.append([x, float(c[0])])
			x = maxf(x, float(c[1]))
		if x < x1:
			runs.append([x, x1])
		if not strips.is_empty() and strips.back()[2] == runs:
			strips.back()[1] = float(zs[i + 1])
		else:
			strips.append([float(zs[i]), float(zs[i + 1]), runs])
	var n := 0
	for s in strips:
		for run in s[2]:
			n += 1
			_layout_box("ground" if n == 1 else "ground_%d" % n, "ground", "floor",
				[run[0], g.min[1], s[0]], [run[1], g.max[1], s[1]])


# ------------------------------------------------------------------ the station's other domes

## A dome's side of the pit: "+x" (east, past the pit's east ramp), "+z" or "-z".
static func _side(s: String) -> Vector2:
	return { "+x": Vector2.RIGHT, "+z": Vector2(0, 1), "-z": Vector2(0, -1) }.get(s, Vector2.ZERO)


## Pit-local rect (x, z) of a tunnel along `d` from s0 to s1 metres out, hw either side.
static func _lane(d: Vector2, s0: float, s1: float, hw: float) -> Rect2:
	var a := d * s0 + Vector2(-d.y, d.x) * hw
	var b := d * s1 - Vector2(-d.y, d.x) * hw
	return Rect2(minf(a.x, b.x), minf(a.y, b.y), absf(a.x - b.x), absf(a.y - b.y))


## A ramp up the pit's bowl toward `d`, the east ramp's shape turned that way.
func _ramp_toward(d: Vector2, half: float) -> Dictionary:
	var src: Dictionary = {}
	for b in kit.get("pit", {}).get("boxes", []):
		if str(b.id) == "ramp_ne":
			src = b
	var s0 := float(src.get("min", [10.0])[0]) if not src.is_empty() else 10.0
	var w := float(src.get("max", [0, 0, 3.5])[2]) if not src.is_empty() else 3.5
	var r := _lane(d, s0, half, w)
	var id := "ramp_%s" % ("n" if d.y > 0.0 else "s")
	return { "id": id, "kind": "ramp", "min": [r.position.x, -6.0, r.position.y], "max": [r.end.x, 0.0, r.end.y],
		"rise_toward": "+z" if d.y > 0.0 else "-z" }


## The door side ("+x", "-x", "+z", "-z") facing along `v`.
static func _face_of(v: Vector2) -> String:
	if absf(v.x) >= absf(v.y):
		return "+x" if v.x > 0.0 else "-x"
	return "+z" if v.y > 0.0 else "-z"


## A dome-local point: `a` metres from the dome's middle toward its gate (`g`), `b`
## across (to the gate's left looking out).
static func _dl(c: Vector2, g: Vector2, a: float, b: float) -> Vector2:
	return c + g * a + Vector2(-g.y, g.x) * b


## A dome-local box (a0..a1 toward the gate, b0..b1 across) as town box corners.
func _dome_box(id: String, zone: String, kind: String, c: Vector2, g: Vector2, a0: float, a1: float,
		b0: float, b1: float, y0: float, y1: float, extra: Dictionary = {}) -> void:
	var p := _dl(c, g, a0, b0)
	var q := _dl(c, g, a1, b1)
	_layout_box(id, zone, kind, [snappedf(minf(p.x, q.x), 0.01), y0, snappedf(minf(p.y, q.y), 0.01)],
		[snappedf(maxf(p.x, q.x), 0.01), y1, snappedf(maxf(p.y, q.y), 0.01)], extra)


## One more dome off the pit (the planet's "domes": { id, side, fill }), like the
## first: its own tunnel from the pit (a ramp of its own, a door in the liner, a
## shield at each end) and its own floor. `fill`: "barracks" (the Remnant's metal
## barracks, kit domes.barracks) or "homes" (the station's gray homes, kit
## domes.homes), both as big as the first; issue #949: or a kind laid out from parts
## (kit domes.<fill>: salvage_hall, hydro_terraces, dug_barracks), its own radius
## (x the first's) and glass height, and maybe its own floors. Returns its block
## for the town's "station".
func _dome_wing(wd: Dictionary, d: Vector2, pit: Vector2, half: float, pring: float, hall_min: float,
		rw: float, hw: float, ring_cfg: Dictionary) -> Dictionary:
	var id := str(wd.get("id", "dome"))
	var fill := str(wd.get("fill", ""))
	var k: Dictionary = kit.get("domes", {}).get(fill, {})
	var r := ceilf(rw * float(wd.get("radius", k.get("radius", 1.0))))
	var far := half + pring + hall_min + float(wd.get("hall_extra", 0.0))   # issue #949: a longer hallway out to a wide bulb
	var c := pit + d * (far + r)
	var g := -d
	if not bool(k.get("own_floor", false)):
		_layout_box("dome_%s_ground" % id, "dome_" + id, "floor", [c.x - r, -0.5, c.y - r], [c.x + r, 0, c.y + r])
	_zones.append({ "id": "dome_" + id, "min": [c.x - r, c.y - r], "max": [c.x + r, c.y + r] })
	var hl := _lane(d, half + pring, far, hw)
	hl.position += pit
	_layout_box("hall_%s_floor" % id, "hall_" + id, "floor", [hl.position.x, -0.5, hl.position.y], [hl.end.x, 0, hl.end.y])
	_zones.append({ "id": "hall_" + id, "min": [hl.position.x, hl.position.y], "max": [hl.end.x, hl.end.y] })
	var mid := _dl(c, g, r * 0.5, 0.0)        # half way in from the gate: clear of what fills it
	_marker("dome_" + id, [snappedf(mid.x, 0.5), 0, snappedf(mid.y, 0.5)], "waypoint")
	var back := Vector2.ZERO
	match fill:
		"barracks":
			back = _barracks_dome(id, c, g, r)
		"homes":
			_homes_dome(id, c, g)
		_:
			_dome_parts(id, c, g, r, k)
	var out := { "id": id, "fill": fill, "center": [c.x, 0.0, c.y], "radius": r,
		"gate": [g.x, g.y], "hall": { "dir": [d.x, d.y], "end": 10.0, "rim": half, "far": far, "half": hw,
			"height": float(ring_cfg.get("hall_height", 5.0)) } }
	if wd.has("dome_height") or k.has("dome_height"):
		out["dome_height"] = snappedf(float(wd.get("dome_height", k.get("dome_height", 0.85))) * r, 0.01)   # its glass over its wall
	if back != Vector2.ZERO:
		out["back"] = [back.x, back.y]      # the back door's way out (AsteroidWorld)
	if k.has("farm"):
		out["farm"] = k.farm                # issue #1014: how its crops are drawn (FarmDressing)
	if k.has("hull"):
		out["hull"] = k.hull                # issue #1015: the breaker yard's hull and scaffold (BreakerYard)
	return out


## Issue #949: a bulb laid out from its kit's parts (town_kit.json domes
## "parts_note"): floors and ramps (terraces, catwalks, a walkway over a sunken
## yard), solids (a wreck section, hydro beds, a barracks hall), homes standing on
## any floor, crates, locals walking and standing, trooper posts and where a dead
## trooper comes back. Every point is dome-local (_dl), so a bulb on any side of
## the pit is the same bulb turned.
func _dome_parts(id: String, c: Vector2, g: Vector2, r: float, k: Dictionary) -> void:
	var zone := "dome_" + id
	var left := Vector2(-g.y, g.x)
	var n := 1
	# Issue #1014: a farm's terraces carry its irrigation header along the edge
	# toward the gate (FarmDressing: 'face' is that edge).
	var terrace := { "draw": "terrace", "face": _face_of(g) } if k.has("farm") else {}
	# Issue #1015: a breaker yard's hull (BreakerYard.layout): its decks, bridges and
	# scaffold levels are floors you walk, the plating behind the decks, the arch's
	# foot and its bulkhead are walls; people stand on them like any floor.
	if k.has("hull"):
		var yard := BreakerYard.layout(k.hull)
		var more: Array = []
		for f in yard.floors:
			var top := float(f.y)
			_dome_box("%s_%s_%d" % [id, str(f.draw), n], zone, "floor", c, g, float(f.a0), float(f.a1), float(f.b0), float(f.b1),
				top - float(BreakerYard.THICK.get(str(f.draw), 0.3)), top, { "draw": str(f.draw) })
			more.append([float(f.a0), float(f.a1), float(f.b0), float(f.b1), top])
			n += 1
		for w in yard.walls:
			_dome_box("%s_hull_wall_%d" % [id, n], zone, "solid", c, g, float(w.a0), float(w.a1), float(w.b0), float(w.b1),
				float(w.y0), float(w.y1), { "draw": "hull_wall" })
			n += 1
		k = k.duplicate()
		k["hull_floors"] = more             # for _floor_y, not laid again as plain floors
		n = 1
	for f in k.get("floors", []):
		var top := float(f[4])
		_dome_box("%s_floor_%d" % [id, n], zone, "floor", c, g, float(f[0]), float(f[1]), float(f[2]), float(f[3]),
			float(f[5]) if f.size() > 5 else top - 0.5, top, terrace)
		n += 1
	n = 1
	for rp in k.get("ramps", []):
		var up: Vector2 = { "in": -g, "out": g, "left": left, "right": -left }.get(str(rp[6]), -g)
		_dome_box("%s_ramp_%d" % [id, n], zone, "ramp", c, g, float(rp[0]), float(rp[1]), float(rp[2]), float(rp[3]),
			float(rp[4]), float(rp[5]), { "rise_toward": _face_of(up) })
		n += 1
	var bzone := str(k.get("zone", ""))
	for sd in k.get("solids", []):
		var at: Array = sd.at
		var y: Array = sd.get("y", [0.0, 3.0])
		var extra := {}
		for key in ["look", "style", "draw", "crop"]:
			if sd.has(key):
				extra[key] = str(sd[key])
		if sd.has("look"):
			extra["face"] = _face_of(g)
		var sz := bzone if bzone != "" and str(sd.id) == "hall" else zone
		_dome_box("%s_%s" % [id, str(sd.id)], sz, "solid", c, g, float(at[0]), float(at[1]), float(at[2]), float(at[3]),
			float(y[0]), float(y[1]), extra)
		if sz == bzone:
			var p0 := _dl(c, g, float(at[0]), float(at[2]))
			var p1 := _dl(c, g, r, float(at[3]))
			_zones.append({ "id": bzone, "min": [minf(p0.x, p1.x), minf(p0.y, p1.y)], "max": [maxf(p0.x, p1.x), maxf(p0.y, p1.y)] })
	n = 1
	for hm in k.get("homes", []):
		var a := float(hm.at[0])
		var b := float(hm.at[1])
		var s: Array = hm.get("size", [6.0, 6.0])
		var y0 := float(hm.get("y", 0.0))
		var extra := { "look": str(hm.get("look", "hut_block")), "face": _face_of(left * (-signf(b))) }
		if hm.has("style"):
			extra["style"] = str(hm.style)     # issue #1014: the bunkhouses in the gray homes' metal
		if str(extra.look) == "hut_round":
			extra["shape"] = "round"
		_dome_box("%s_home_%02d" % [id, n], zone, "solid", c, g, a - float(s[0]) * 0.5, a + float(s[0]) * 0.5,
			b - float(s[1]) * 0.5, b + float(s[1]) * 0.5, y0, y0 + float(hm.get("h", 4.0)), extra)
		n += 1
	n = 1
	for cr in k.get("crates", []):
		var y0 := float(cr[2]) if cr.size() > 2 else 0.0
		_dome_box("%s_crates_%d" % [id, n], zone, "cover", c, g, float(cr[0]) - 0.9, float(cr[0]) + 0.9,
			float(cr[1]) - 1.1, float(cr[1]) + 1.1, y0, y0 + 1.3, { "look": "crates" })
		n += 1
	# Issue #1014: a farm's water tanks (round, solid) and harvest carts and crates
	# (cover), drawn by FarmDressing.
	var tank: Dictionary = k.get("farm", {}).get("tank", {})
	var tr := float(tank.get("radius", 1.3))
	n = 1
	for tk in k.get("tanks", []):
		var y0 := float(tk[2]) if tk.size() > 2 else 0.0
		_dome_box("%s_tank_%d" % [id, n], zone, "solid", c, g, float(tk[0]) - tr, float(tk[0]) + tr,
			float(tk[1]) - tr, float(tk[1]) + tr, y0, y0 + float(tank.get("height", 2.8)), { "draw": "tank", "shape": "round" })
		n += 1
	n = 1
	for hv in k.get("harvest", []):
		var y0 := float(hv[2]) if hv.size() > 2 else 0.0
		var cart: bool = hv.size() > 3 and str(hv[3]) == "cart"
		var ha := 1.3 if cart else 0.9
		var hb := 0.8 if cart else 1.1
		_dome_box("%s_harvest_%d" % [id, n], zone, "cover", c, g, float(hv[0]) - ha, float(hv[0]) + ha,
			float(hv[1]) - hb, float(hv[1]) + hb, y0, y0 + (1.1 if cart else 1.3), { "draw": "harvest", "style": "cart" if cart else "crates" })
		n += 1
	# Issue #1015: the breaker yard's props ('yard' [a, b, kind]): cut plates on a
	# pallet, a scrap bin, a cart (cover, drawn by BreakerYard).
	const YARD := { "plates": [1.2, 0.9, 1.0], "bin": [1.3, 0.9, 1.3], "cart": [1.4, 0.8, 1.2] }
	n = 1
	for yd in k.get("yard", []):
		var kind := str(yd[2]) if yd.size() > 2 else "bin"
		var sz: Array = YARD.get(kind, YARD.bin)
		_dome_box("%s_scrap_%d" % [id, n], zone, "cover", c, g, float(yd[0]) - float(sz[0]), float(yd[0]) + float(sz[0]),
			float(yd[1]) - float(sz[1]), float(yd[1]) + float(sz[1]), 0.0, float(sz[2]), { "draw": "scrap", "style": kind })
		n += 1
	# Issue #1014: who walks and stands in the bulb ('people': a profile or a list
	# of them, dealt out in turn; the station's locals when it names none).
	var people: Array = k.people if k.get("people") is Array else [str(k.get("people", "local_resident"))]
	n = 1
	for loop in k.get("walks", []):
		var pts: Array = []
		for p in loop:
			var q := _dl(c, g, float(p[0]), float(p[1]))
			pts.append([snappedf(q.x, 0.1), snappedf(q.y, 0.1)])
		var rid := "%s_walk_%d" % [id, n]
		_routes.append({ "id": rid, "points": pts })
		_markers.append({ "id": "%s_resident_%d" % [id, n], "pos": [pts[0][0], _floor_y(k, float(loop[0][0]), float(loop[0][1])), pts[0][1]],
			"role": "ambient", "soldier": _person(people, n - 1), "patrol": rid })
		n += 1
	var walkers := n - 1
	n = 1
	for p in k.get("standing", []):
		var q := _dl(c, g, float(p[0]), float(p[1]))
		var f := _dl(c, g, float(p[2]) if p.size() > 2 else 0.0, float(p[3]) if p.size() > 3 else 0.0)
		# Issue #1015: a fifth number stands them at that height (a deck, a scaffold),
		# and "cut" hands them a plasma welder, sparking at the work (NpcBody "welds").
		var y := float(p[4]) if p.size() > 4 else _floor_y(k, float(p[0]), float(p[1]))
		var mk := { "id": "%s_local_%d" % [id, n], "pos": [snappedf(q.x, 0.1), y, snappedf(q.y, 0.1)], "role": "ambient",
			"soldier": _person(people, walkers + n - 1), "face": [snappedf(f.x, 0.1), y, snappedf(f.y, 0.1)] }
		if p.size() > 5 and str(p[5]) == "cut":
			mk["profile"] = { "welds": true }   # TownDemo lays it over the profile
		_markers.append(mk)
		n += 1
	var gate := _dl(c, g, r, 0.0)
	for p in k.get("posts", []):
		var at: Array = p.at
		var q := _dl(c, g, float(at[0]), float(at[1]))
		# Issue #1016: a post can face a spot ([a, b]: off-duty guards round each
		# other), be someone ambient ("role", a patron) and carry a "profile".
		var f := _dl(c, g, float(p.face[0]), float(p.face[1])) if p.has("face") else gate
		var mk := { "id": str(p.id), "pos": [snappedf(q.x, 0.1), float(at[2]) if at.size() > 2 else 0.0, snappedf(q.y, 0.1)],
			"role": str(p.get("role", "trooper_post")), "soldier": str(p.get("soldier", "yard_trooper")), "face": [snappedf(f.x, 0.1), 0, snappedf(f.y, 0.1)] }
		if p.has("profile"):
			mk["profile"] = p.profile
		_markers.append(mk)
	if k.has("respawn"):
		var rs: Array = k.respawn
		var q := _dl(c, g, float(rs[0]), float(rs[1]))
		_marker(str(k.get("respawn_marker", "remnant_respawn")), [snappedf(q.x, 0.1), float(rs[2]) if rs.size() > 2 else 0.0, snappedf(q.y, 0.1)], "waypoint")


## Issue #1014: the floor a person stands on at dome-local (a, b) in a bulb laid
## out from parts: the top of the highest of its floors there (a terrace, a
## catwalk), else the bulb's own floor (0). Without it the farm's people on the
## upper terraces started under the terrace slabs.
static func _floor_y(k: Dictionary, a: float, b: float) -> float:
	var y := 0.0
	var any := false
	for f in (k.get("floors", []) as Array) + (k.get("hull_floors", []) as Array):
		if a >= float(f[0]) and a <= float(f[1]) and b >= float(f[2]) and b <= float(f[3]):
			y = float(f[4]) if not any else maxf(y, float(f[4]))
			any = true
	return y


## The `i`th person of a bulb's 'people' (issue #1014), round the list.
static func _person(people: Array, i: int) -> String:
	return "local_resident" if people.is_empty() else str(people[i % people.size()])


## The Remnant's barracks under a dome (kit domes.barracks): a metal hall at the
## back, its doors toward the gate, crates in the yard and trooper posts
## (role trooper_post) that change hands like the port's barracks (Territory).
## With the kit's back_door: a door out of the back wall onto the rock, an apron
## outside it and the barracks' speeders on it (_barracks_back_door); returns the
## way out through it (Vector2.ZERO when there is none).
func _barracks_dome(id: String, c: Vector2, g: Vector2, rw: float) -> Vector2:
	var k: Dictionary = kit.get("domes", {}).get("barracks", {})
	var h: Dictionary = k.get("hall", {})
	var front := float(h.get("front", 2.0))
	var depth := float(h.get("depth", 16.0))
	var wide := float(h.get("width", 30.0)) * 0.5
	_dome_box("%s_hall" % id, "moon_barracks", "solid", c, g, front - depth, front, -wide, wide, 0.0,
		float(h.get("height", 6.0)), { "look": "hall", "face": _face_of(g), "style": str(h.get("style", "gray_garrison")) })
	var p0 := _dl(c, g, front - depth, -wide)
	var p1 := _dl(c, g, front + float(k.get("yard", 30.0)), wide)
	_zones.append({ "id": "moon_barracks", "min": [minf(p0.x, p1.x), minf(p0.y, p1.y)], "max": [maxf(p0.x, p1.x), maxf(p0.y, p1.y)] })
	var n := 1
	for cr in k.get("crates", []):
		_dome_box("%s_crates_%d" % [id, n], "dome_" + id, "cover", c, g, float(cr[0]) - 0.9, float(cr[0]) + 0.9,
			float(cr[1]) - 1.1, float(cr[1]) + 1.1, 0.0, 1.3, { "look": "crates" })
		n += 1
	var gate := _dl(c, g, 40.0, 0.0)
	for p in k.get("posts", []):
		var at := _dl(c, g, float(p.at[0]), float(p.at[1]))
		_markers.append({ "id": str(p.id), "pos": [snappedf(at.x, 0.1), 0, snappedf(at.y, 0.1)], "role": "trooper_post",
			"soldier": str(p.get("soldier", "yard_trooper")), "face": [snappedf(gate.x, 0.1), 0, snappedf(gate.y, 0.1)] })
	var rs: Array = k.get("respawn", [-20.0, 0.0])
	var at := _dl(c, g, float(rs[0]), float(rs[1]))
	_marker(str(k.get("respawn_marker", "remnant_respawn")), [snappedf(at.x, 0.1), 0, snappedf(at.y, 0.1)], "waypoint")
	var bd: Dictionary = k.get("back_door", {})
	if bd.is_empty():
		return Vector2.ZERO
	_barracks_back_door(id, c, g, rw, bd)
	return -g


## Outside the barracks dome's back door (kit domes.barracks.back_door): a floor
## box for the apron (so the ground under it is levelled with the station's floor,
## PlanetSphere.configure_site), a "vehicle" marker for each speeder on it, nose
## out, painted for whoever holds the barracks when the town parks them, and a
## "vehicle_chase" marker for the holder's chase speeder (GateChase).
func _barracks_back_door(id: String, c: Vector2, g: Vector2, rw: float, bd: Dictionary) -> void:
	var ap: Array = bd.get("apron", [20.0, 16.0])
	var zone := "dome_%s_apron" % id
	_dome_box(zone, zone, "floor", c, g, -rw - float(ap[0]), -rw, -float(ap[1]), float(ap[1]), -0.5, 0.0)
	var p0 := _dl(c, g, -rw - float(ap[0]), -float(ap[1]))
	var p1 := _dl(c, g, -rw, float(ap[1]))
	_zones.append({ "id": zone, "min": [minf(p0.x, p1.x), minf(p0.y, p1.y)], "max": [maxf(p0.x, p1.x), maxf(p0.y, p1.y)] })
	var yaw := snappedf(rad_to_deg(atan2(g.x, g.y)), 0.1)      # nose along -g (SpeederNode.place: yaw 0 = nose -z)
	var n := 1
	for sp in bd.get("speeders", []):
		var at := _dl(c, g, -rw - float(sp[0]), float(sp[1]))
		_markers.append({ "id": "%s_speeder_%d" % [id, n], "pos": [snappedf(at.x, 0.1), 0, snappedf(at.y, 0.1)],
			"role": "vehicle", "yaw_deg": yaw, "paint": "remnant" })
		n += 1
	# The holder's chase speeder and its two guards (GateChase): steal one of the
	# above and they ride after you.
	var ch: Array = bd.get("chase", [])
	if ch.size() >= 2:
		var at := _dl(c, g, -rw - float(ch[0]), float(ch[1]))
		_markers.append({ "id": "%s_chase_speeder" % id, "pos": [snappedf(at.x, 0.1), 0, snappedf(at.y, 0.1)],
			"role": "vehicle_chase", "yaw_deg": yaw })


## Homes under a dome (kit domes.homes): the station's gray homes either side of a
## street from the gate, locals strolling up and down it and round the back.
func _homes_dome(id: String, c: Vector2, g: Vector2) -> void:
	var k: Dictionary = kit.get("domes", {}).get("homes", {})
	var n := 1
	for hm in k.get("homes", []):
		var a := float(hm.at[0])
		var b := float(hm.at[1])
		var s: Array = hm.get("size", [6.0, 6.0])
		var extra := { "look": str(hm.get("look", "hut_block")), "style": "gray",
			"face": _face_of(Vector2(-g.y, g.x) * (-signf(b))) }
		if str(extra.look) == "hut_round":
			extra["shape"] = "round"
		_dome_box("%s_home_%02d" % [id, n], "dome_" + id, "solid", c, g, a - float(s[0]) * 0.5, a + float(s[0]) * 0.5,
			b - float(s[1]) * 0.5, b + float(s[1]) * 0.5, 0.0, float(hm.get("h", 4.0)), extra)
		n += 1
	var w := 1
	for loop in k.get("walks", []):
		var pts: Array = []
		for p in loop:
			var q := _dl(c, g, float(p[0]), float(p[1]))
			pts.append([snappedf(q.x, 0.1), snappedf(q.y, 0.1)])
		var rid := "%s_walk_%d" % [id, w]
		_routes.append({ "id": rid, "points": pts })
		_markers.append({ "id": "%s_resident_%d" % [id, w], "pos": [pts[0][0], 0, pts[0][1]], "role": "ambient",
			"soldier": "local_resident", "patrol": rid })
		w += 1
	var m := 1
	for p in k.get("standing", []):
		var q := _dl(c, g, float(p[0]), float(p[1]))
		var f := _dl(c, g, float(p[2]) if p.size() > 2 else 0.0, float(p[3]) if p.size() > 3 else 0.0)
		_markers.append({ "id": "%s_local_%d" % [id, m], "pos": [snappedf(q.x, 0.1), 0, snappedf(q.y, 0.1)], "role": "ambient",
			"soldier": "local_resident", "face": [snappedf(f.x, 0.1), 0, snappedf(f.y, 0.1)] })
		m += 1


func _spaceport(x0: float, cols: int, bays: int, sh: float, cell: float) -> Dictionary:
	var sizes: Dictionary = kit.get("ship_boxes", {})
	var ships: Array = kit.get("bay_ships", ["freighter"])
	var z_n0 := sh + 1.0
	var z_s1 := -sh - 1.0
	for i in bays:
		var col := i / 2
		var north := i % 2 == 0
		var cx := x0 + col * cell + cell * 0.5
		var cz := (z_n0 + cell * 0.5) if north else (z_s1 - cell * 0.5)
		var ship_id := "" if i == 0 else str(ships[(i - 1) % ships.size()])
		var dims: Array = sizes.get("pad" if i == 0 else ship_id, [9.0, 2.5, 8.0])
		var hx := float(dims[0]) * 0.5
		var hz := float(dims[2]) * 0.5
		var extra := {}
		if i > 0:
			extra = { "ship": ship_id, "parked_yaw_deg": 90 if north else -90 }
		var id := "ship" if i == 0 else "ship_%d" % (i + 1)
		_layout_box(id, "spaceport", "ship", [snappedf(cx - hx, 0.01), 0, snappedf(cz - hz, 0.01)],
			[snappedf(cx + hx, 0.01), float(dims[1]), snappedf(cz + hz, 0.01)], extra)
		if i == 0:
			_marker("player_spawn", [cx, 0, z_n0 + 1.5], "spawn")
	var z0 := (z_s1 - cell) if bays > 1 else z_n0
	_core.append(Rect2(x0, z_n0, cols * cell, cell))
	if bays > 1:
		_core.append(Rect2(x0, z_s1 - cell, cols * cell, cell))
	_zones.append({ "id": "spaceport", "min": [x0, z0], "max": [x0 + cols * cell, z_n0 + cell] })
	return { "x0": x0, "x1": x0 + cols * cell }


## Two rows of stalls facing an aisle south of the main street, the port's own
## stall (a counter on the aisle, a back panel, the merchant between them).
func _market(x0: float, stalls: int, merchants: int, sh: float, _opts: Dictionary) -> void:
	var za := -(sh + 10.0)
	var per_row := ceili(stalls / 2.0)
	var placed := 0
	var vendor := 0
	for row in 2:
		var north := row == 0
		for i in per_row:
			if placed >= stalls:
				break
			placed += 1
			var sx := x0 + i * 8.0
			var id := "stall_%s%d" % ["n" if north else "s", i + 1]
			if north:
				_layout_box(id, "market", "cover", [sx, 0, za + 4.0], [sx + 4.0, 1.1, za + 5.0], { "look": "stall", "face": "-z" })
				_layout_box(id + "_back", "market", "solid", [sx, 0, za + 8.6], [sx + 4.0, 2.6, za + 9.0], { "look": "stall_back" })
			else:
				_layout_box(id, "market", "cover", [sx, 0, za - 5.0], [sx + 4.0, 1.1, za - 4.0], { "look": "stall", "face": "+z" })
				_layout_box(id + "_back", "market", "solid", [sx, 0, za - 9.0], [sx + 4.0, 2.6, za - 8.6], { "look": "stall_back" })
			if vendor < merchants:
				vendor += 1
				var mz := za + 7.3 if north else za - 7.3
				_markers.append({ "id": "vendor_%d" % vendor, "pos": [sx + 2.0, 0, mz], "role": "ambient",
					"soldier": "local_merchant", "face": [sx + 2.0, 0, za] })
	var w := per_row * 8.0
	_core.append(Rect2(x0 - 1.0, za - 10.0, w + 2.0, 20.0))
	_zones.append({ "id": "market", "min": [x0 - 1.0, za - 10.0], "max": [x0 + w + 1.0, za + 10.0] })


func _barracks(x0: float, z0: float) -> void:
	_layout_box("barracks_hall", "barracks", "solid", [x0, 0, z0 + 2.0], [x0 + 30.0, 6.0, z0 + 20.0],
		{ "look": "hall", "face": "-z", "style": "garrison", "interior": "barracks" })   # issue #321: you walk in (BarracksHall)
	var bk: Dictionary = kit.get("barracks", {})
	if not bool(bk.get("compound", false)):
		_core.append(Rect2(x0, z0, 30.0, 22.0))
		_zones.append({ "id": "barracks", "min": [x0, z0], "max": [x0 + 30.0, z0 + 22.0] })
		return
	# The kit's `barracks.compound` (issue #1111): the hall, a drill yard behind
	# it, a second block across the yard and a watchtower on each corner (the
	# gate's own tower is the corner by the gate). Metres from the hall: `side`
	# out to the corner towers, `yard` deep, the `annex` [deep, tall], a tower
	# `tower` [across, tall]. `drill`: troopers in the yard, in rows of three.
	var side := float(bk.get("side", 10.0))
	var yard := float(bk.get("yard", 16.0))
	var annex: Array = bk.get("annex", [12.0, 9.0])
	var tw: Array = bk.get("tower", [6.0, 12.0])
	var ts := float(tw[0])
	var ya := z0 + 20.0                 # the hall's back wall
	var yb := ya + yard                 # the annex's front
	var zb := yb + float(annex[0])      # the compound's back
	var xa := x0 - side
	var xb := x0 + 30.0 + side
	_layout_box("barracks_annex", "barracks", "solid", [x0, 0, yb], [x0 + 30.0, float(annex[1]), zb],
		{ "look": "hall", "face": "-z", "style": "garrison" })
	# The corner towers: the two at the back, and the street corner away from the gate.
	var spots := [[xa, z0 + 2.0], [xa, zb - ts], [xb - ts, zb - ts]]
	for i in spots.size():
		var q: Array = spots[i]
		_layout_box("watchtower_%d" % (i + 2), "barracks", "solid", [float(q[0]), 0, float(q[1])], [float(q[0]) + ts, float(tw[1]), float(q[1]) + ts],
			{ "look": "watchtower", "face": "-x" if i < 2 else "+x", "style": "garrison" })
		_tower_posts.append({ "id": "trooper_tower_%d" % (i + 2), "pos": [float(q[0]) + ts * 0.5, float(tw[1]), float(q[1]) + ts * 0.5],
			"soldier": "tower_sentry" })
	# The drill: rows of three across the yard, facing the hall's back.
	var drill := int(bk.get("drill", 6))
	for i in drill:
		var col := i % 3
		var row := i / 3
		var px := snappedf(x0 + 15.0 + (float(col) - 1.0) * 3.0, 0.1)
		var pz := snappedf(ya + yard * 0.35 + float(row) * 2.4, 0.1)
		_yard_posts.append({ "id": "trooper_drill_%d" % (i + 1), "pos": [px, 0, pz], "soldier": "yard_trooper", "face": [px, 0, ya] })
	_core.append(Rect2(xa, z0, xb - xa, zb - z0))
	_zones.append({ "id": "barracks", "min": [xa, z0], "max": [xb, zb] })


## The gate's watchtower, north of the main street. The kit's `gate_towers` 2:
## its twin across the street (a town with no wall still has a front gate: the
## street runs in between two towers).
func _watchtower(xi1: float) -> Rect2:
	var r := Rect2(xi1 - 10.0, 13.0, 6.0, 6.0)
	_layout_box("watchtower", "gatehouse", "solid", [r.position.x, 0, r.position.y], [r.end.x, 12.0, r.end.y],
		{ "look": "watchtower", "face": "-x", "style": "garrison" })
	_core.append(r)
	_zones.append({ "id": "gatehouse", "min": [r.position.x, r.position.y], "max": [r.end.x, r.end.y] })
	if int(kit.get("gate_towers", 1)) >= 2:
		var t := Rect2(r.position.x, -r.end.y, r.size.x, r.size.y)
		_layout_box("watchtower_s", "gatehouse_s", "solid", [t.position.x, 0, t.position.y], [t.end.x, 12.0, t.end.y],
			{ "look": "watchtower", "face": "-x", "style": "garrison" })
		_core.append(t)
		_zones.append({ "id": "gatehouse_s", "min": [t.position.x, t.position.y], "max": [t.end.x, t.end.y] })
		_tower_posts.append({ "id": "trooper_tower_s", "pos": [t.position.x + 3.0, 12.0, t.position.y + 3.0], "soldier": "tower_sentry" })
	return r


## The palace's own towers (its `towers`: { size, height, look, villa, out }): one
## off each front corner, `out` m past the palace's side walls and level with its
## face, so from the gate the street ends between two towers with the palace's
## face between them. A tower house of the town's kit, in the palace's style.
func _palace_towers(head: Dictionary, tk: Dictionary) -> void:
	if tk.is_empty():
		return
	var ts := float(tk.get("size", 7.0))
	var h := float(tk.get("height", 26.0))
	var gap := float(tk.get("out", 1.0))
	for sd in [1.0, -1.0]:
		var side := float(sd)
		var za := float(head.z1) + gap if side > 0.0 else float(head.z0) - gap - ts
		# (`forward`: clear of the palace's face, so the two share no plane.)
		var r := Rect2(float(head.end) + float(tk.get("forward", 0.6)), za, ts, ts)
		var extra := { "look": str(tk.get("look", "tower_block")), "face": "+x" }
		if tk.has("villa"):
			extra["villa"] = str(tk.villa)
		_layout_box("palace_tower_" + ("n" if side > 0.0 else "s"), "residential_e" if side > 0.0 else "residential_w", "solid",
			[r.position.x, 0, r.position.y], [r.end.x, h, r.end.y], extra)
		_core.append(r)


func _street(x0: float, x1: float, sh: float) -> void:
	_zones.append({ "id": "main_street", "min": [x0, -sh], "max": [x1, sh] })


## Remnant posts, most important first: the gate pair, the cantina door, the
## tower, then along the north side of the street.
func _guards(n: int, cantina: Dictionary, xi1: float, sh: float, district_x0: float, tower: bool) -> void:
	var posts: Array = []
	var door := float(cantina.end)
	if n >= 2:
		posts.append({ "id": "trooper_gate_n", "pos": [xi1 - 3.0, 0, 9.0], "soldier": "gate_guard" })
		posts.append({ "id": "trooper_gate_s", "pos": [xi1 - 3.0, 0, -9.0], "soldier": "gate_guard" })
	posts.append({ "id": "trooper_door", "pos": [door + 1.5, 0, 3.5], "soldier": "gate_guard",
		"face": [door + 20.0, 0, 3.5] })
	if tower:
		posts.append({ "id": "trooper_tower", "pos": [xi1 - 7.0, 12.0, 16.0], "soldier": "tower_sentry" })
		posts.append_array(_tower_posts)       # the gate's twin and the barracks' corners
	posts.append_array(_yard_posts)            # the drill in the barracks' yard
	var x := district_x0 + 4.0
	var k := 1
	while posts.size() < n and x < xi1 - 16.0:
		posts.append({ "id": "trooper_street_%d" % k, "pos": [snappedf(x, 0.1), 0, sh + 1.2], "soldier": "yard_trooper",
			"face": [snappedf(x, 0.1), 0, 0] })
		x += 18.0
		k += 1
	for i in mini(n, posts.size()):
		var p: Dictionary = posts[i]
		p["role"] = "trooper_post"
		_markers.append(p)


## The rest of the town: a grid of lots, each a hut (or now and then a tower),
## and the residents strolling round some of them.
func _lots(xi0: float, xi1: float, zi0: float, zi1: float, sh: float, residents: int) -> void:
	var lane := float(kit.get("lane", 5.0))
	var lot := float(kit.get("lot", 14.0))
	var pitch := lot + lane
	var inner := Rect2(xi0 + lane, zi0 + lane, (xi1 - xi0) - 2.0 * lane, (zi1 - zi0) - 2.0 * lane)
	var gate_clear := Rect2(xi1 - 16.0, -16.0, 16.0, 32.0)
	var street := Rect2(xi0, -sh, xi1 - xi0, 2.0 * sh)
	var lots: Array = []
	var fits := func(r: Rect2) -> bool:
		var grown := r.grow(lane - 0.01)
		if not inner.encloses(r) or grown.intersects(street) or r.grow(2.0).intersects(gate_clear):
			return false
		for c in _core:
			if grown.intersects((c as Rect2).grow(0.5)):
				return false
		return true
	var z := zi0 + lane
	while z + lot <= zi1 - lane:
		var x := xi0 + lane
		while x + lot <= xi1 - lane:
			var r := Rect2(x, z, lot, lot)
			if fits.call(r):
				lots.append(r)
			x += pitch
		z += pitch
	var chaos := clampf(float(kit.get("chaos", 0.0)), 0.0, 1.0)
	if chaos > 0.0:
		lots = _loose_lots(xi0, xi1, zi0, zi1, sh, lot, lane, chaos, fits)
	var towers_ok := residents >= 3
	var share := float(kit.get("tower_share", 0.3))
	var both := bool(kit.get("towers_both_sides", false))
	var n := 0
	for r in lots:
		n += 1
		var north: bool = (r as Rect2).get_center().y > 0.0
		# (Towers stand north of the street, so the street keeps its sun; the kit's
		# `towers_both_sides` puts them on both: the middle of a city.)
		var pool: Array = kit.get("towers", []) if towers_ok and (north or both) and _rng.randf() < share else kit.get("huts", [])
		_building("house_%s_%02d" % ["e" if north else "w", n], r, _weighted(pool), north)
	# Residents stroll round a lot each, along the lanes.
	var order := range(lots.size())
	for i in range(order.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t = order[i]
		order[i] = order[j]
		order[j] = t
	for i in mini(residents, lots.size()):
		var r: Rect2 = (lots[order[i]] as Rect2).grow(lane * 0.5)
		var id := "resident_%d" % (i + 1)
		var pts := [[r.position.x, r.position.y], [r.end.x, r.position.y], [r.end.x, r.end.y], [r.position.x, r.end.y],
			[r.position.x, r.position.y]]
		_routes.append({ "id": "stroll_" + id, "points": pts })
		_markers.append({ "id": id, "pos": [r.position.x, 0, r.position.y], "role": "ambient",
			"soldier": "local_resident", "patrol": "stroll_" + id })


## Issue #945: lots for a town grown, not planned (the kit's `chaos`, 0 to 1). Each
## side of the main street fills outward from it in rows, the way a town spreads:
## every house is its own width and depth (lot x 0.85 to 1 + 0.2 chaos), with a lane
## up to 1 + 0.3 chaos lanes wide beside it, and it sits a lane plus up to a quarter
## lot (x chaos) behind whatever stands in front of it, so the rows wander and the
## lanes between them bend and dog-leg. A house that would land in the cantina, the
## square, the bays or the market goes on behind it. About one plot in sixteen (at
## chaos 1) is left as a yard. Every lot keeps a lane clear of every other, and
## `fits` keeps it off the street, the gate and the core as the grid does. Whole
## half metres, as the grid. The grid itself is untouched at chaos 0.
func _loose_lots(xi0: float, xi1: float, zi0: float, zi1: float, sh: float, lot: float, lane: float,
		chaos: float, fits: Callable) -> Array:
	var out: Array = []
	for side in [1.0, -1.0]:
		# Work in (x, d): d is the distance out from the street's middle on this side.
		var to_world := func(r: Rect2) -> Rect2:
			return r if side > 0.0 else Rect2(r.position.x, -r.end.y, r.size.x, r.size.y)
		var core: Array = []
		for c in _core:
			core.append(to_world.call(c))  # mirroring is its own inverse
		var d_max := (zi1 if side > 0.0 else -zi0) - lane
		var behind: Array = [Rect2(xi0, sh - 1.0, xi1 - xi0, 1.0)]  # the street's edge
		while true:
			var any := false
			var x := xi0 + lane + snappedf(_rng.randf_range(0.0, 0.5 * lot * chaos), 0.5)
			while x + 0.85 * lot <= xi1 - lane:
				var w := minf(snappedf(lot * _rng.randf_range(0.85, 1.0 + 0.2 * chaos), 0.5), xi1 - lane - x)
				var dep := snappedf(lot * _rng.randf_range(0.85, 1.0 + 0.2 * chaos), 0.5)
				var d := 0.0
				for r in behind:
					var q := r as Rect2
					if q.position.x < x + w + lane and q.end.x > x - lane:
						d = maxf(d, q.end.y)
				d += lane + snappedf(_rng.randf_range(0.0, 0.25 * lot * chaos), 0.5)
				var r := Rect2(x, d, w, dep)
				for _try in 4:
					var moved := false
					for c in core:
						if r.grow(lane - 0.01).intersects((c as Rect2).grow(0.5)):
							r.position.y = ceilf((c.end.y + 0.5 + lane) * 2.0) * 0.5
							moved = true
					if not moved:
						break
				x += w + lane + snappedf(_rng.randf_range(0.0, 0.3 * lane * chaos), 0.5)
				if r.end.y > d_max:
					continue
				any = true
				behind.append(r)
				var world: Rect2 = to_world.call(r)
				if _rng.randf() >= 0.06 * chaos and fits.call(world):
					out.append(world)
			if not any:
				break
	return out


func _building(id: String, lot: Rect2, look: Dictionary, north: bool) -> void:
	var wr: Array = look.get("w", [5, 7])
	var round := bool(look.get("round", false))
	var bw := float(_rng.randi_range(int(wr[0]), int(wr[1])))
	var dr: Array = look.get("d", wr)
	var bd := bw if round else float(_rng.randi_range(int(dr[0]), int(dr[1])))
	var hr: Array = look.get("h", [4.0, 5.0])
	var h := snappedf(_rng.randf_range(float(hr[0]), float(hr[1])), 0.5)
	# Issue #944: never past its lot (a hut as wide as a small kit's lot sits square
	# in it), so the resident strolling round the lot never walks into it.
	var slack_x := maxf((lot.size.x - bw) * 0.5 - 1.0, 0.0)
	var slack_z := maxf((lot.size.y - bd) * 0.5 - 1.0, 0.0)
	var c := lot.get_center() + Vector2(_rng.randf_range(-slack_x, slack_x), _rng.randf_range(-slack_z, slack_z))
	c = Vector2(snappedf(c.x, 0.5), snappedf(c.y, 0.5))
	var extra := { "look": str(look.look), "face": "-z" if north else "+z" }
	if round:
		extra["shape"] = "round"
	if look.has("villa"):
		extra["villa"] = str(look.villa)     # one villa in a town of another style (TownVilla.cfg_for)
	_layout_box(id, "residential_e" if north else "residential_w", "solid",
		[c.x - bw * 0.5, 0, c.y - bd * 0.5], [c.x + bw * 0.5, h, c.y + bd * 0.5], extra)


func _zone_list(xi0: float, xi1: float, zi0: float, zi1: float, _sh: float) -> Array:
	var out := _zones.duplicate()
	out.append({ "id": "residential_e", "min": [xi0, 0.0], "max": [xi1, zi1] })
	out.append({ "id": "residential_w", "min": [xi0, zi0], "max": [xi1, 0.0] })
	return out


# ------------------------------------------------------------------ helpers

func _layout_box(id: String, zone: String, kind: String, mn: Array, mx: Array, extra: Dictionary = {}) -> void:
	var b := { "id": id, "zone": zone, "kind": kind, "min": mn, "max": mx }
	for k in extra:
		b[k] = extra[k]
	_boxes.append(b)


func _marker(id: String, pos: Array, role: String) -> void:
	_markers.append({ "id": id, "pos": pos, "role": role })


func _weighted(pool: Array) -> Dictionary:
	var total := 0.0
	for p in pool:
		total += float(p.get("weight", 1))
	var r := _rng.randf() * total
	for p in pool:
		r -= float(p.get("weight", 1))
		if r <= 0.0:
			return p
	return pool.back()


static func _read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}
