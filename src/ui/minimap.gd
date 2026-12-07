class_name Minimap
extends Control
## The minimap: a circle bottom left, over the footer and under the LAN chat. You
## are the mark in the middle and it turns with your view: N, E, S and W ride the
## rim. It shows who and what is nearest (people, LAN players, the objective);
## anyone fighting you is a red dot, kept on the rim when just out of range.
## Ships, speeders and the party barge show as their F11 Map icons in the Map's
## colours (GlobeMap.vehicles: yours, the enemy's, a rival racer's; any other in
## the Map's neutral): a ship's top-down icon turned the way she points, a
## speeder's and the barge's side view upright. Yours stay on the rim however far
## away they are, so you can always find your ship; the enemy's while within
## rim_ranges. It grows, and sees farther, when you sprint or ride a speeder.
## On a speeder it zooms right out (range_vehicle_m at rest, out to
## range_vehicle_max_m at vehicle_top_mps) while the circle keeps its size, and
## the F11 Map's places (GlobeMap.pins: the port, outposts, camps, villages,
## wrecks, traders) show as their Map icons, upright; plain people drop off once
## it sees farther than people_far_m (fighters still show).
## While an alarm is up near you a red ring pulses out from the rim, until the
## alarm stops or you are far enough away.
## A race course near you shows as its suggested line (RaceCourse.suggested_line),
## faint; in a race you are in it is bright yellow like a GPS route, the next
## checkpoint a bar across it, and the other racers dots in racer_colors (the
## colours the rival's card shows them in), kept on the rim when out of range.
##
## It only reads: the player, the camera, the "npc_bodies" / speeder / hull groups,
## the alarm keepers (Garrison, Townsfolk) and ObjectiveHud's target. Hidden in a
## ship (the flight HUD has that corner) and while you talk. Numbers and colours:
## content/look/ui.json "minimap". Render rules: the dots are one batch, redrawn
## every refresh_s on a card that only turns in between. The place icons are one
## more batch on an unturned layer (with the vehicle icons), redrawn on refresh
## and while the view turns; the place list is read once per planet and on
## climbing aboard.

const MapIcons := preload("res://src/ui/map_icons.gd")

const NPC_GROUP := "npc_bodies"
const ALARM_GROUP := "alarm_keepers"
const FOOTER := 40.0                  ## RetroHud's footer
const LETTERS := ["N", "E", "S", "W"]
const SEGS := 48

var hud                               ## RetroHud
var radius := 58.0                    ## px now (it grows and shrinks)
var range_m := 50.0                   ## metres from the middle to the rim now
var heading := 0.0                    ## radians, clockwise from north: where the view looks
var alarm_on := false
var dots: Array = []                  ## [{ at (px, north up), kind, col }] as last read
var _card: Control                    ## ticks and dots, north up; turned by -heading
var _letters: Array = []              ## Label per LETTERS
var _left := 0.0
var _pulse := 0.0
var _speed := 0.0
var _drawn_at := Vector2.INF
var places: Array = []                ## [{ at (px, north up), shape, col }] in range, as last read
var _marks: Control                   ## the place icons, upright (not turned with the card)
var _you: Control                     ## your mark, over everything (a ship parked beside you included)
var _place_list: Array = []           ## [{ pos: Vector3, shape, col }] this planet's places (GlobeMap.pins)
var _place_key := ""                  ## which planet _place_list is for
var _riding := false
var _marks_heading := INF
var rides: Array = []                 ## [{ at (px, north up), shape, col, hdg (radians, clockwise from north; INF: upright) }] vehicles near, drawn last on top
var course_lines: Array = []          ## [{ pts: PackedVector2Array (px, north up, not clipped), live: bool }]
var next_gate: Array = []             ## [a, b] px of the checkpoint you race for next, or []


static func cfg() -> Dictionary:
	return RetroUI.ui().get("minimap", {})


static func n(key: String, fallback: float) -> float:
	return float(cfg().get(key, fallback))


## Where `rel` (metres from you, in the ground's frame: +X east, -Z north) lands
## on a north-up map `radius` px across `reach` metres. `on_rim` keeps something
## farther than that on the rim instead of dropping it (Vector2.INF).
static func to_map(rel: Vector3, reach: float, radius_px: float, on_rim := false) -> Vector2:
	var p := Vector2(rel.x, rel.z) * (radius_px / maxf(reach, 1.0))
	if p.length() <= radius_px - 3.0:
		return p
	return p.normalized() * (radius_px - 3.0) if on_rim else Vector2.INF


## [radius px, range m] wanted on foot at `speed` m/s, or on a speeder. On a
## speeder the circle stays put and only the range grows with speed.
static func size_for(speed: float, on_speeder: bool) -> Array:
	if on_speeder:
		var t := clampf(absf(speed) / maxf(n("vehicle_top_mps", 56.0), 1.0), 0.0, 1.0)
		return [n("radius_fast", 78.0), lerpf(n("range_vehicle_m", 600.0), n("range_vehicle_max_m", 2000.0), t)]
	if speed > n("fast_mps", 5.5):
		return [n("radius_fast", 78.0), n("range_fast_m", 160.0)]
	return [n("radius", 58.0), n("range_m", 50.0)]


## The view's heading in the ground's frame `tilt` (up +Y, north -Z), radians
## clockwise from north.
static func heading_of(view_forward: Vector3, tilt: Basis) -> float:
	var f := tilt.inverse() * view_forward
	return atan2(f.x, -f.z) if Vector2(f.x, f.z).length() > 0.0001 else 0.0


## How far up from the screen's bottom the LAN chat must start to clear the map.
static func top_px() -> float:
	return FOOTER + n("margin", 14.0) * 2.0 + n("radius_fast", 78.0) * 2.0


## How far in from the screen's left edge the map reaches at its biggest (a
## speeder's), so a line along the bottom can keep clear of it.
static func width_reserved() -> float:
	return n("margin", 14.0) * 2.0 + n("radius_fast", 78.0) * 2.0


func _init() -> void:
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	radius = n("radius", 58.0)
	range_m = n("range_m", 50.0)
	_card = Control.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	add_child(_card)
	_marks = Control.new()
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	_you = Control.new()
	_you.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_you.draw.connect(_draw_you)
	add_child(_you)
	for i in LETTERS.size():
		var l := Label.new()
		l.text = LETTERS[i]
		l.add_theme_font_size_override("font_size", 14 if i == 0 else 12)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size = Vector2(20, 20)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		_letters.append(l)
	_place()


func _demo():
	return hud.demo if hud != null else null


func _player():
	var d = _demo()
	return d._player if d != null and d._player != null and is_instance_valid(d._player) else null


## The middle of the map on screen: it grows up and right out of the bottom left
## corner, over the footer.
func center() -> Vector2:
	var m := n("margin", 14.0)
	return Vector2(m + radius, get_viewport_rect().size.y - FOOTER - m - radius)


func _process(dt: float) -> void:
	var p = _player()
	var d = _demo()
	var cam := get_viewport().get_camera_3d()
	var in_ship: bool = p != null and p.piloting and not (p.vehicle is SpeederNode)
	var talking: bool = d != null and d.bar != null and d.bar.is_talking()
	visible = p != null and cam != null and not in_ship and not talking and not bool(p.is_downed)
	if not visible:
		return
	var here := _here(p)
	var up := _tilt(here).y
	var riding: bool = p.vehicle is SpeederNode
	if riding and p.vehicle.model != null:
		_speed = absf(float(p.vehicle.model.speed))   # the rider's own body does not move
	else:
		var vel: Vector3 = (p as CharacterBody3D).velocity
		_speed = (vel - up * vel.dot(up)).length()    # over the ground: a fall is not a sprint
	if riding and not _riding:
		_place_key = ""                               # climbing aboard: read the places afresh
	_riding = riding
	var want := size_for(_speed, riding)
	var k := minf(1.0, dt / maxf(n("grow_s", 0.35), 0.01) * 3.0)
	var was := radius
	radius = lerpf(radius, float(want[0]), k)
	range_m = lerpf(range_m, float(want[1]), k)
	heading = heading_of(-cam.global_transform.basis.z, _tilt(here))
	_left -= dt
	if _left <= 0.0:
		_left = n("refresh_s", 0.1)
		_read(p, here)
		_card.queue_redraw()
		_marks.queue_redraw()
	if absf(radius - was) > 0.01:
		_card.queue_redraw()
		queue_redraw()
	if alarm_on:
		_pulse = fposmod(_pulse + dt / maxf(n("alarm_pulse_s", 1.1), 0.1), 1.0)
		queue_redraw()
	if c_moved():
		queue_redraw()
	if not (places.is_empty() and rides.is_empty()) and absf(angle_difference(heading, _marks_heading)) > 0.004:
		_marks.queue_redraw()                         # upright icons move round as the view turns
	_place()


## The window changed size: the glass moves with the corner.
func c_moved() -> bool:
	var c := center()
	var moved := not c.is_equal_approx(_drawn_at)
	_drawn_at = c
	return moved


func _here(p) -> Vector3:
	if p.vehicle is Node3D:
		return (p.vehicle as Node3D).global_position
	return (p as Node3D).global_position


func _tilt(at: Vector3) -> Basis:
	return PlanetSphere.current.tilt_at(at) if PlanetSphere.current != null else Basis.IDENTITY


## Turn the card and put the letters round the rim, upright.
func _place() -> void:
	var c := center()
	_card.position = c
	_card.rotation = -heading
	_marks.position = c
	_you.position = c
	for i in _letters.size():
		var l: Label = _letters[i]
		var a := float(i) * PI * 0.5 - heading - PI * 0.5
		l.position = c + Vector2.from_angle(a) * (radius - 11.0) - l.size * 0.5


## Who and what is near, as dots on the north-up card.
func _read(p, here: Vector3) -> void:
	dots.clear()
	var inv := _tilt(here).inverse()
	var red := Color(str(cfg().get("hostile", "#ff3b30")))
	var plain := Color(RetroUI.accent, 0.85)
	var people: Array = []
	for b in get_tree().get_nodes_in_group(NPC_GROUP):
		var body := b as NpcBody
		if body == null or body.dead or not body.is_visible_in_tree():
			continue
		if not body.hostile and range_m > n("people_far_m", 400.0):
			continue                  # zoomed out on a speeder: only fighters
		var rel := inv * (body.global_position - here)
		var chasing := body.hostile and Vector2(rel.x, rel.z).length() <= range_m * n("rim_ranges", 3.0)
		var at := to_map(rel, range_m, radius, chasing)       # a fight just past the edge shows on the rim
		if at != Vector2.INF:
			people.append({ "at": at, "kind": "hostile" if body.hostile else "dot", "col": red if body.hostile else plain })
	if people.size() > int(n("max_dots", 40.0)):
		people.sort_custom(func(a, b): return (a.kind == "hostile" and b.kind != "hostile") \
			or (a.kind == b.kind and a.at.length_squared() < b.at.length_squared()))
		people.resize(int(n("max_dots", 40.0)))
	var racing := _read_courses(inv, here)
	_read_rides(p, inv, here, racing)
	dots.append_array(people)
	for node in racing:
		dots.append({ "at": to_map(inv * ((node as Node3D).global_position - here), range_m, radius, true),
			"kind": "racer", "col": racing[node] })
	for o in NetSession.others():
		var at := to_map(inv * ((o.pos as Vector3) - here), range_m, radius, true)
		dots.append({ "at": at, "kind": "dot", "col": NetSession.mark_color() })
	var d = _demo()
	var goal: Vector3 = d.objective_hud.target_pos if d != null and d.get("objective_hud") != null else Vector3.INF
	if goal != Vector3.INF:
		dots.append({ "at": to_map(inv * (goal - here), range_m, radius, true), "kind": "goal",
			"col": Color(str(cfg().get("goal", "#e0a050"))) })
	_read_places(inv, here)
	var was := alarm_on
	alarm_on = _alarm_near(here)
	if was != alarm_on:
		_pulse = 0.0
		queue_redraw()


## The race courses near you as their suggested lines, the one you are racing
## bright with its next checkpoint, and the speeders racing you: speeder -> its
## colour (racer_colors, the crew file's order).
func _read_courses(inv: Basis, here: Vector3) -> Dictionary:
	course_lines.clear()
	next_gate = []
	var d = _demo()
	var out := {}
	if d == null or not ("race_courses" in d):
		return out
	var crew: RaceCrew = live_crew(d.get("race_crews"))
	var k := radius / maxf(range_m, 1.0)
	for c in d.race_courses:
		var rc := c as RaceCourse
		if rc == null or not is_instance_valid(rc) or rc.gates.size() < 3:
			continue
		var live := crew != null and crew.course == rc
		if not live and here.distance_to(rc.center) > rc.radius + range_m * 1.5:
			continue
		var pts := PackedVector2Array()
		for w in rc.suggested_line():
			var rel := inv * ((w as Vector3) - here)
			pts.append(Vector2(rel.x, rel.z) * k)
		course_lines.append({ "pts": pts, "live": live })
		if live and crew.laps != null:
			var g: Dictionary = rc.gates[crew.laps.next_gate(RaceCrew.YOU) % rc.gates.size()]
			var a := inv * ((g.pos as Vector3) - (g.right as Vector3) * float(g.half) - here)
			var b := inv * ((g.pos as Vector3) + (g.right as Vector3) * float(g.half) - here)
			next_gate = [Vector2(a.x, a.z) * k, Vector2(b.x, b.z) * k]
	if crew != null:
		var cols := RaceCourseView.racer_colors()
		for i in crew.racers.size():
			var r: Dictionary = crew.racers[i]
			var s = r.get("speeder")
			if s is SpeederNode and is_instance_valid(s) and not bool(r.get("out", false)):
				out[s] = cols[i % cols.size()]
	return out


## The crew racing you now (on the grid, counting down or racing, you still in
## it), or null.
static func live_crew(crews) -> RaceCrew:
	if not (crews is Array):
		return null
	for c in crews:
		var crew := c as RaceCrew
		if crew != null and is_instance_valid(crew) and crew.player_out == "" \
				and crew.phase in [RaceCrew.Phase.GRID, RaceCrew.Phase.COUNTDOWN, RaceCrew.Phase.RACING]:
			return crew
	return null


## Segment a-b cut to the circle of radius `r` about the middle: [a', b'], or []
## when none of it is inside.
static func clip_seg(a: Vector2, b: Vector2, r: float) -> Array:
	var ia := a.length() <= r
	var ib := b.length() <= r
	if ia and ib:
		return [a, b]
	var d := b - a
	var qa := d.dot(d)
	if qa < 0.000001:
		return []
	var qb := 2.0 * a.dot(d)
	var qc := a.dot(a) - r * r
	var disc := qb * qb - 4.0 * qa * qc
	if disc <= 0.0:
		return []
	var sq := sqrt(disc)
	var t0 := maxf((-qb - sq) / (2.0 * qa), 0.0)
	var t1 := minf((-qb + sq) / (2.0 * qa), 1.0)
	if t0 >= t1:
		return []
	return [a + d * t0, a + d * t1]


## How far from its middle to its box's edge a vehicle icon is drawn, px.
static func ride_px() -> float:
	return n("vehicle_icon_px", 5.5) * float(GlobeMap.look().get("icon_scale", 1.3))


## Where a vehicle `rel` metres away lands, or Vector2.INF: inside the rim with
## room for its icon, or (`on_rim`) on the rim when farther.
func _ride_at(rel: Vector3, on_rim: bool) -> Vector2:
	var reach := radius - ride_px() - 1.0
	var at := Vector2(rel.x, rel.z) * (radius / maxf(range_m, 1.0))
	if at.length() <= reach:
		return at
	return at.normalized() * reach if on_rim else Vector2.INF


## The ships, speeders and the party barge near you as their Map icons: whose
## they are from GlobeMap.vehicles (its kind's colour), any other in the Map's
## neutral colour. Yours on the rim however far, the enemy's within rim_ranges;
## the nearest max_rides, yours and the enemy's first. The racers you race are
## the race's own dots, the one you ride is your mark.
func _read_rides(p, inv: Basis, here: Vector3, racing: Dictionary) -> void:
	rides.clear()
	var d = _demo()
	var kinds := {}                   # node -> its GlobeMap.vehicles kind
	for v in GlobeMap.vehicles(d):
		if v.get("node") != null:
			kinds[v.node] = str(v.kind)
	var neutral := Color(str(GlobeMap.look().get("roles", {}).get("neutral", "#b8ad98")))
	var tilt := _tilt(here)
	var near := ride_px() * 1.2       # closer than this sits under your mark
	# A Map vehicle that is not rideable (issue #1105: a street event's stolen
	# speeder in the skyway's traffic) is in no group: drawn with the speeders.
	var extra: Array = kinds.keys().filter(func(v): return v is SpeederNode and is_instance_valid(v) \
		and not (v as Node).is_in_group(SpeederNode.GROUP))
	for group in [SpeederNode.GROUP, ShipHull.GROUP]:
		var ship: bool = group == ShipHull.GROUP
		var list: Array = get_tree().get_nodes_in_group(group)
		if not ship:
			list.append_array(extra)
		for v in list:
			var node := v as Node3D
			if node == null or node == p.vehicle or not node.is_visible_in_tree() or racing.has(node):
				continue
			if ship and bool(node.get("dead")):
				continue
			var kind: String = kinds.get(node, "")
			var rel := inv * (node.global_position - here)
			var at := _ride_at(rel, _keeps_on_rim(kind, rel))
			if at == Vector2.INF or at.length() < near:
				continue
			rides.append({ "at": at, "shape": "ship" if ship else "speeder", "kind": kind,
				"col": Color(str(GlobeView.pin_look({ "kind": kind }).get("color", "#b8ad98"))) if kind != "" else neutral,
				"hdg": heading_of(-node.global_basis.z, tilt) if ship else INF })
	var barge = d.get("barge") if d != null else null
	if barge is Node3D and is_instance_valid(barge) and (barge as Node3D).is_visible_in_tree() and not bool(barge.get("wrecked")):
		var kind := "ship_yours" if bool(barge.get("owned")) else ""
		var rel := inv * ((barge as Node3D).global_position - here)
		var at := _ride_at(rel, _keeps_on_rim(kind, rel))
		if at != Vector2.INF and at.length() >= near:
			rides.append({ "at": at, "shape": "barge", "kind": kind, "hdg": INF,
				"col": Color(str(GlobeView.pin_look({ "kind": kind }).get("color", "#b8ad98"))) if kind != "" else neutral })
	var rank := func(r) -> int: return 0 if str(r.kind).ends_with("_yours") else (1 if str(r.kind).ends_with("_enemy") else 2)
	rides.sort_custom(func(a, b): return rank.call(a) < rank.call(b) \
		or (rank.call(a) == rank.call(b) and a.at.length_squared() < b.at.length_squared()))
	if rides.size() > int(n("max_rides", 24.0)):
		rides.resize(int(n("max_rides", 24.0)))
	rides.reverse()                   # drawn in order: the nearest, then the enemy's, then yours on top


## A vehicle of GlobeMap kind `kind` `rel` metres away stays on the rim when out
## of range: yours always, the enemy's within rim_ranges.
func _keeps_on_rim(kind: String, rel: Vector3) -> bool:
	if kind.ends_with("_yours"):
		return true
	return kind.ends_with("_enemy") and Vector2(rel.x, rel.z).length() <= range_m * n("rim_ranges", 3.0)


## The places in range, while riding a speeder.
func _read_places(inv: Basis, here: Vector3) -> void:
	places.clear()
	if not _riding:
		return
	_ensure_place_list()
	var px := n("place_icon_px", 6.0)
	var reach := radius - px * float(GlobeMap.look().get("icon_scale", 1.3))
	for pl in _place_list:
		var at := to_map(inv * ((pl.pos as Vector3) - here), range_m, radius)
		if at != Vector2.INF and at.length() <= reach and at.length() > px * 1.5:   # inside the rim, not under your mark
			places.append({ "at": at, "shape": pl.shape, "col": pl.col })
	var most := int(n("max_places", 24.0))
	if places.size() > most:
		places.sort_custom(func(a, b): return a.at.length_squared() < b.at.length_squared())
		places.resize(most)


## This planet's places (the F11 Map's pins), as world positions, read once per
## planet (and again each time you climb aboard: who holds an outpost changes).
func _ensure_place_list() -> void:
	var d = _demo()
	var sp := PlanetSphere.current
	if d == null or sp == null:
		_place_list = []
		return
	var planet: Dictionary = d.get("planet") if d.get("planet") is Dictionary else {}
	var world: Dictionary = d.get("world") if d.get("world") is Dictionary else {}
	var key := "%s/%s" % [str(planet.get("id", "")), str(world.get("id", ""))]
	if key == _place_key:
		return
	_place_key = key
	_place_list = []
	if planet.is_empty() or world.is_empty():
		return
	for pin in GlobeMap.pins(world, planet):
		if not (pin.get("map") is Vector2) or str(pin.get("kind", "")) in ["spot", "barge"]:
			continue                  # the barge is drawn where it really is (_read_rides)
		var look := GlobeView.pin_look(pin)
		var shape := str(look.get("shape", ""))
		if not MapIcons.has(shape):
			continue                  # only the silhouettes (the drawn marks are the Map's own)
		var m: Vector2 = pin.map
		_place_list.append({ "pos": sp.center + sp.map_dir(m.x, m.y) * sp.radius, "shape": shape,
			"col": Color(str(look.get("color", "#f2e2b0"))) })


## An alarm is up and it is about here: where it last saw you, or its nearest
## living fighter, is within alarm_far_m.
func _alarm_near(here: Vector3) -> bool:
	var far := n("alarm_far_m", 220.0)
	for k in get_tree().get_nodes_in_group(ALARM_GROUP):
		var alarm = k.get("alarm")
		if alarm == null or not alarm.active():
			continue
		if alarm.last_known != Vector3.INF and here.distance_to(alarm.last_known) <= far:
			return true
		for g in k.members:
			if is_instance_valid(g) and not g.dead and here.distance_to(g.global_position) <= far:
				return true
	return false


# ------------------------------------------------------------------ drawing

## The glass, the rim and the alarm's ring: one batch.
func _draw() -> void:
	var c := center()
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var red := Color(str(cfg().get("hostile", "#ff3b30")))
	var rim := red if alarm_on else RetroUI.accent
	_disc(pts, cols, c, radius, Color(RetroUI.accent.darkened(0.92), 0.72))
	_ring(pts, cols, c, radius * 0.5, 1.0, Color(RetroUI.accent, 0.22))
	_ring(pts, cols, c, radius, 2.0, rim)
	if alarm_on:
		_ring(pts, cols, c, radius + 3.0 + _pulse * 14.0, 3.0, Color(red, 1.0 - _pulse))
		_ring(pts, cols, c, radius + 3.0, 2.0, Color(red, 0.55))
	CockpitDash.tris(self, pts, cols)


## You: a chevron pointing up (the way you look), with a dark edge, about this
## Control's origin.
func _draw_you() -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for pass_i in 2:
		var k := 1.45 if pass_i == 0 else 1.0
		var col := Color(0, 0, 0, 0.8) if pass_i == 0 else RetroUI.accent.lightened(0.5)
		for q in [[Vector2(0, -6), Vector2(4.5, 5), Vector2(0, 2.5)], [Vector2(0, -6), Vector2(0, 2.5), Vector2(-4.5, 5)]]:
			for v in q:
				pts.append((v as Vector2) * k + (Vector2(0, -0.4) if pass_i == 0 else Vector2.ZERO))
				cols.append(col)
	CockpitDash.tris(_you, pts, cols)


## The compass ticks and every dot, north up, about this Control's origin.
func _draw_card() -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var tick := Color(RetroUI.accent, 0.75)
	for i in 24:
		if i % 6 == 0:
			continue                  # a letter sits there
		var dir := Vector2.from_angle(TAU * float(i) / 24.0)
		var side := dir.orthogonal() * 0.6
		var a := dir * (radius - (7.0 if i % 3 == 0 else 4.0))
		var b := dir * (radius - 1.0)
		_quad(pts, cols, a - side, a + side, b + side, b - side, tick)
	_draw_courses(pts, cols)
	for d in dots:
		var at: Vector2 = d.at
		match str(d.kind):
			"hostile":
				_diamond(pts, cols, at, 4.0, d.col)
			"goal":
				_diamond(pts, cols, at, 5.5, d.col)
				_diamond(pts, cols, at, 2.5, Color(0, 0, 0, 0.9))
			"racer":
				_diamond(pts, cols, at, 5.0, Color(0, 0, 0, 0.85))
				_diamond(pts, cols, at, 3.6, d.col)
			_:
				_diamond(pts, cols, at, 2.6, d.col)
	CockpitDash.tris(_card, pts, cols)


## The courses' lines, inside the rim: faint, or bright with a dark edge for the
## one you are racing, and its next checkpoint across it.
func _draw_courses(pts: PackedVector2Array, cols: PackedColorArray) -> void:
	var r := radius - 3.0
	var yellow := Color(str(cfg().get("course", "#ffd23f")))
	for cl in course_lines:
		var line: PackedVector2Array = cl.pts
		var live := bool(cl.live)
		var w := n("course_live_px", 3.0) if live else n("course_px", 1.5)
		var col := yellow if live else Color(yellow, n("course_alpha", 0.4))
		for pass_i in (2 if live else 1):
			var ww := w + 2.0 if pass_i == 0 and live else w
			var cc := Color(0, 0, 0, 0.6) if pass_i == 0 and live else col
			for i in line.size():
				var seg := clip_seg(line[i], line[(i + 1) % line.size()], r)
				if not seg.is_empty():
					_line(pts, cols, seg[0], seg[1], ww, cc)
	if not next_gate.is_empty():
		var seg := clip_seg(next_gate[0], next_gate[1], r)
		if not seg.is_empty():
			_line(pts, cols, seg[0], seg[1], 4.0, Color(0, 0, 0, 0.7))
			_line(pts, cols, seg[0], seg[1], 2.0, Color.WHITE)


static func _line(pts: PackedVector2Array, cols: PackedColorArray, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var d := b - a
	if d.length_squared() < 0.0001:
		return
	var s := d.normalized().orthogonal() * (w * 0.5)
	_quad(pts, cols, a - s, a + s, b + s, b - s, col)


## The place icons, then the vehicles', upright: each spot on the north-up card
## turned by the view; a ship's icon turned the way she points.
func _draw_marks() -> void:
	_marks_heading = heading
	if places.is_empty() and rides.is_empty():
		return
	var b := MapIcons.Batch.new()
	var r := n("place_icon_px", 6.0) * float(GlobeMap.look().get("icon_scale", 1.3))
	for pl in places:
		MapIcons.add(b, str(pl.shape), (pl.at as Vector2).rotated(-heading), r, pl.col)
	var rr := ride_px()
	for rd in rides:
		var hdg := float(rd.hdg)
		MapIcons.add(b, str(rd.shape), (rd.at as Vector2).rotated(-heading), rr, rd.col, MapIcons.EDGE,
			0.0 if is_inf(hdg) else hdg - heading)
	b.flush(_marks)


static func _quad(pts: PackedVector2Array, cols: PackedColorArray, a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	for v in [a, b, c, a, c, d]:
		pts.append(v)
		cols.append(col)


static func _diamond(pts: PackedVector2Array, cols: PackedColorArray, at: Vector2, r: float, col: Color) -> void:
	_quad(pts, cols, at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0), col)


static func _disc(pts: PackedVector2Array, cols: PackedColorArray, c: Vector2, r: float, col: Color) -> void:
	for i in SEGS:
		pts.append(c)
		pts.append(c + Vector2.from_angle(TAU * float(i) / SEGS) * r)
		pts.append(c + Vector2.from_angle(TAU * float(i + 1) / SEGS) * r)
		for _j in 3:
			cols.append(col)


static func _ring(pts: PackedVector2Array, cols: PackedColorArray, c: Vector2, r: float, w: float, col: Color) -> void:
	for i in SEGS:
		var d0 := Vector2.from_angle(TAU * float(i) / SEGS)
		var d1 := Vector2.from_angle(TAU * float(i + 1) / SEGS)
		_quad(pts, cols, c + d0 * (r - w * 0.5), c + d0 * (r + w * 0.5), c + d1 * (r + w * 0.5), c + d1 * (r - w * 0.5), col)
