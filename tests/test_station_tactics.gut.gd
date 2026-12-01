extends GutTest
## How the station's Remnant fight aboard (src/systems/world/station_tactics.gd):
## every walk routed out of the room by its door and round the walkway (never
## through a wall into a corner), cover behind the furniture of their own room,
## and on the alarm: cover first, then out of the room to hunt.

const TownDemo := preload("res://scenes/town_demo.gd")
const StationRemnant := preload("res://src/systems/world/station_remnant.gd")
const HOST := "ringed_giant"
const CITY := "orbital_station"

var _sphere_before: PlanetSphere


func before_each() -> void:
	WorldState.reset()
	_sphere_before = PlanetSphere.current


func after_each() -> void:
	PlanetSphere.current = _sphere_before
	GameFlow.reset()
	WorldState.reset()


func _tactics() -> StationTactics:
	return StationTactics.new(null, StationHull.for_id(CITY))


func _top(who: String) -> Array:
	return StationRemnant.top_posts(StationHull.for_id(CITY)).filter(func(p): return str(p.soldier) == who)


## Follow route_local from `from` to `to`, a waypoint at a time: [the points walked
## through, whether it got there].
static func _walk(t: StationTactics, from: Vector3, to: Vector3, steps := 120) -> Array:
	var p := from
	var pts: Array = [p]
	for i in steps:
		var nxt := t.route_local(p, to)
		if nxt.distance_to(p) < 0.05:
			break
		p = nxt
		pts.append(p)
		if p.distance_to(to) < 0.05:
			return [pts, true]
	return [pts, p.distance_to(to) < 0.05]


## Every leg of `pts` crosses only open floor: the rooms in `rooms_ok` (keys), the
## walkway and nothing else (no other room, no wall, no locked room).
static func _legs_clear(t: StationTactics, pts: Array, rooms_ok: Array) -> String:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		for j in 21:
			var q := a.lerp(b, j / 20.0)
			var w := t.where(q)
			var k := str(w.kind)
			if k == "walk":
				continue
			if k == "room" and rooms_ok.has(StationTactics.area_key(w)):
				continue
			return "leg %d crosses %s at %s" % [i, StationTactics.area_key(w) if k == "room" else k, q]
	return ""


# ------------------------------------------------------------------ where

func test_it_knows_a_room_the_walkway_and_the_open_middle() -> void:
	var t := _tactics()
	var bar: Dictionary = _top("off_duty")[0]
	var w := t.where(bar.at)
	assert_eq(str(w.kind), "room")
	assert_eq(str(w.room.use), "barracks")
	var tw: Dictionary = StationHull.for_id(CITY).tower("main")
	var y := float((tw.floors as Array).back().y)
	assert_eq(str(t.where(Vector3(tw.c.x + t.ring_r(), y, tw.c.y)).kind), "walk")
	assert_eq(str(t.where(Vector3(tw.c.x, y, tw.c.y)).kind), "gap")
	assert_eq(str(t.where(Vector3(tw.c.x, y + 400.0, tw.c.y)).kind), "none")


# ------------------------------------------------------------------ route

func test_from_a_barracks_to_the_bridge_out_the_door_round_the_walkway_and_in() -> void:
	var t := _tactics()
	var from: Vector3 = _top("off_duty")[0].at
	var to: Vector3 = _top("general")[0].at
	to.y = from.y
	var r := _walk(t, from, to)
	assert_true(r[1], "gets there")
	var ok := [StationTactics.area_key(t.where(from)), StationTactics.area_key(t.where(to))]
	assert_eq(_legs_clear(t, r[0], ok), "", "never through a wall")
	var on_walk := (r[0] as Array).filter(func(p): return str(t.where(p).kind) == "walk")
	assert_gt(on_walk.size(), 2, "round the walkway")


func test_a_corner_of_a_room_walks_to_its_door_first() -> void:
	var t := _tactics()
	var bar: Dictionary = _top("off_duty")[0]
	var w := t.where(bar.at)
	var room: Dictionary = w.room
	# A back corner, by the window (the glass is round), against a side wall.
	var ang := float(room.half) * 0.93
	var rc := float(room.r1) - 1.5
	var corner := StationTactics.area_frame(w) * Vector3(rc * cos(ang), 0, rc * sin(ang))
	assert_eq(StationTactics.area_key(t.where(corner)), StationTactics.area_key(w), "the corner is in the room")
	var outside: Vector3 = StationTactics.polar(w, float(room.a) + PI * 0.5, t.ring_r())
	var first := t.route_local(corner, outside)
	var fw := t.where(first)
	assert_eq(StationTactics.area_key(fw), StationTactics.area_key(w), "still in the room")
	assert_lt(absf(wrapf(float(fw.a) - float(room.a), -PI, PI)) * float(fw.r), 0.1, "on its middle line")
	assert_almost_eq(float(fw.r), float(room.r0) + t.n("door_in_m", 0.8), 0.05, "just inside the door")
	var r := _walk(t, corner, outside)
	assert_true(r[1])
	assert_eq(_legs_clear(t, r[0], [StationTactics.area_key(w)]), "")


func test_another_floor_is_as_far_as_the_walkway_facing_it() -> void:
	var t := _tactics()
	var from: Vector3 = _top("off_duty")[0].at
	var deck: Array = StationRemnant.posts(StationHull.for_id(CITY)).filter(func(p): return str(p.soldier) == "commander")
	assert_eq(deck.size(), 1)
	var r := _walk(t, from, deck[0].at)
	assert_false(r[1], "no stairs or elevator for them")
	var last: Vector3 = (r[0] as Array).back()
	var w := t.where(last)
	assert_eq(str(w.kind), "walk", "waiting on the walkway")
	assert_eq(str(w.tower.id), "main")
	assert_eq(int(w.fi), (StationHull.for_id(CITY).tower("main").floors as Array).size() - 1, "on his own floor")
	assert_eq(_legs_clear(t, r[0], [StationTactics.area_key(t.where(from))]), "")


## #978: where a body can actually get on the way to a point: the point itself
## in its own room or on its walkway; the walkway rail facing it over the open
## middle or on another floor (so a guard searching there looks from the rail).
func test_reach_is_the_point_itself_or_the_rail_facing_it() -> void:
	var t := _tactics()
	var from: Vector3 = _top("off_duty")[0].at
	var w := t.where(from)
	var same := StationTactics.polar(w, float(w.room.a), float(w.room.r0) + 3.0)
	assert_eq(t.reach_local(from, same), same, "its own room: there")
	var on_walk := StationTactics.polar(w, float(w.room.a) + 0.5, t.ring_r())
	assert_eq(t.reach_local(from, on_walk), on_walk, "its walkway: there")
	var gap := StationTactics.polar(w, float(w.room.a) + 0.3, t.ring_r() * 0.3)
	assert_eq(str(t.where(gap).kind), "gap")
	var r := t.reach_local(from, gap)
	assert_eq(str(t.where(r).kind), "walk", "over the open middle: the rail")
	assert_true(StationTactics._same_floor(t.where(r), w), "on its own floor")
	var below := same - Vector3(0, StationHull.for_id(CITY).floor_h, 0)
	r = t.reach_local(from, below)
	assert_eq(str(t.where(r).kind), "walk", "another floor: the rail")
	assert_true(StationTactics._same_floor(t.where(r), w))


func test_the_walkway_route_clears_the_decks_barricade_and_checkpoint() -> void:
	var t := _tactics()
	var h := StationHull.for_id(CITY)
	var rooms := StationRemnant.rooms(h)
	assert_gt(rooms.size(), 4)
	var a: Dictionary = rooms[0]
	var b: Dictionary = rooms[rooms.size() / 2]
	var from: Vector3 = (a.frame as Transform3D) * Vector3(float(a.r0) + 6.0, 0, 0)
	var to: Vector3 = (b.frame as Transform3D) * Vector3(float(b.r0) + 6.0, 0, 0)
	var r := _walk(t, from, to)
	assert_true(r[1])
	# Barricades: 0.7 m deep at gap_r + walk - 3.5; checkpoint posts at gap_r + walk - 1.2.
	var rr := h.gap_r + h.walk
	for p in r[0]:
		var w := t.where(p)
		if str(w.kind) == "walk":
			assert_between(float(w.r), rr - 3.5 + 0.35 + 0.4, rr - 1.2 - 0.18 - 0.4, "a walkway point clear of both")


# ------------------------------------------------------------------ in the scene

func _host(brains := false) -> Node:
	GameFlow.reset()
	GameFlow.resumed = true
	GameFlow.planet_id = HOST
	GameFlow.change_scene = func(_p: String) -> void: pass
	var t = TownDemo.new()
	t.use_look = false
	t.npc_brains = brains
	add_child_autofree(t)
	return t


func _city(t):
	for i in 120:
		for s in t.stations:
			if str(s.id) == CITY:
				return s
		await wait_physics_frames(1)
	return null


func _fill(s) -> void:
	for i in 400:
		for k in 300:
			s._step_fill()
		var done := true
		for ff in s.fill_floors:
			if not bool(ff.built):
				done = false
		if done:
			break
		await wait_physics_frames(1)
	await wait_physics_frames(2)


func test_cover_in_a_barracks_is_behind_its_furniture_from_the_door() -> void:
	var t = _host()
	var s = await _city(t)
	assert_not_null(s)
	if s == null:
		return
	await _fill(s)
	var tac := StationTactics.new(s)
	var taken: Array = []
	for p in _top("off_duty"):
		var body := Node3D.new()
		add_child_autofree(body)
		body.global_position = s.to_world(p.at)
		var w := tac.where(p.at)
		var door: Vector3 = s.to_world(StationTactics.polar(w, float(w.room.a), tac.ring_r()))
		var spot := tac.cover(body, door, taken)
		assert_ne(spot, Vector3.INF, "%s finds cover" % p.id)
		if spot == Vector3.INF:
			continue
		var sw := tac.where(s.to_local_point(spot))
		assert_eq(StationTactics.area_key(sw), StationTactics.area_key(w), "%s's cover is in his own room" % p.id)
		# Something solid between the spot and the door, at crouching height.
		var space: PhysicsDirectSpaceState3D = s.get_world_3d().direct_space_state
		var up: Vector3 = s.frame.basis.y
		var q := PhysicsRayQueryParameters3D.create(spot + up * 0.6, door + up * 0.6)
		assert_false(space.intersect_ray(q).is_empty(), "%s's cover hides him from the door" % p.id)
		for o in taken:
			assert_gt((o as Vector3).distance_to(spot), 1.0, "two never share a spot")
		taken.append(spot)


func test_on_the_alarm_they_take_cover_in_the_barracks_then_leave_it_to_hunt() -> void:
	var t = _host(true)
	var s = await _city(t)
	assert_not_null(s)
	if s == null or s.remnant == null:
		return
	await _fill(s)
	if not s.remnant.woke:
		s.remnant._wake()
	for i in 240:
		await wait_physics_frames(1)
		if s.remnant._queue.is_empty():
			break
	var gar: Garrison = s.remnant.top_garrison
	assert_not_null(gar, "the top floor's garrison")
	if gar == null:
		return
	assert_not_null(gar.tactics, "with the station's tactics")
	var tac: StationTactics = gar.tactics
	var off: Array = s.remnant.troopers.filter(func(g): return str(g.profile.get("id", "")) == "station_off_duty")
	assert_eq(off.size(), 8)
	# The alarm: someone saw you on the walkway outside the first barracks. You are
	# then a floor below it, near (the alarm holds) and out of sight (so they hunt),
	# held there; a camera at the barracks door keeps them awake (StationRemnant._sleep).
	var w0 := tac.where(s.to_local_point(off[0].global_position))
	var seen: Vector3 = s.to_world(StationTactics.polar(w0, float(w0.room.a) + 0.6, tac.ring_r()))
	var cam := Camera3D.new()
	add_child_autofree(cam)
	cam.global_position = s.to_world(StationTactics.polar(w0, float(w0.room.a), float(w0.room.r0)) + Vector3(0, 2.0, 0))
	cam.make_current()
	var p = t.get("_player")
	if p != null:
		p.process_mode = Node.PROCESS_MODE_DISABLED
		var below := StationTactics.polar(w0, float(w0.room.a), float(w0.room.r0) + 10.0)
		below.y -= StationHull.for_id(CITY).floor_h
		p.global_position = s.to_world(below + Vector3(0, 0.1, 0))
	gar.join_alarm(seen, "test")
	var covered := {}
	var out_of_room := {}
	var homes := {}
	for g in off:
		homes[g] = StationTactics.area_key(tac.where(s.to_local_point(g.global_position)))
	# The station staggers them (hunt_after_s plus each one's share of
	# hunt_stagger_s): they come out of the rooms over time, not all at once.
	var hunt_from := 0.0
	var hunt_to := 0.0
	for g in off:
		if gar.brains.has(g):
			hunt_from = (gar.brains[g] as GuardBrain).c("hunt_after_s", 6.0)
			hunt_to = hunt_from + (gar.brains[g] as GuardBrain).c("hunt_stagger_s", 0.0)
			break
	var hunted_at := {}
	var f0 := Engine.get_physics_frames()          # a GUT wait can be more than one frame: count the engine's
	while Engine.get_physics_frames() - f0 < int(60 * (hunt_to + 8.0)):
		await wait_physics_frames(1)
		var i := Engine.get_physics_frames() - f0
		for g in off:
			if not is_instance_valid(g) or g.dead or not gar.brains.has(g):
				continue
			var b: GuardBrain = gar.brains[g]
			if b.cover != Vector3.INF and g.global_position.distance_to(b.cover) < 1.2 and not b.hunting():
				covered[g] = true
			if b.hunting() and not hunted_at.has(g):
				hunted_at[g] = i / 60.0
			var w := tac.where(s.to_local_point(g.global_position))
			if covered.has(g) and StationTactics.area_key(w) != homes[g] and b.hunting():
				out_of_room[g] = true
		if out_of_room.size() >= 4 and hunted_at.size() >= 6:
			break
	assert_gte(covered.size(), 4, "at least half of them reached cover in their own room (got %d)" % covered.size())
	assert_gte(out_of_room.size(), 3, "and after a while they leave it to hunt (got %d)" % out_of_room.size())
	var times: Array = hunted_at.values()
	times.sort()
	assert_gte(times.size(), 6, "most of them go hunting")
	if times.size() >= 2:
		assert_gt(float(times.back()) - float(times.front()), 4.0, "one by one, not all at once (%s)" % [times])
		assert_gte(float(times.front()), hunt_from - 0.1, "none before hunt_after_s")
	var stuck := 0
	for g in off:
		stuck += int(g.stuck_events)
	assert_lt(stuck, 8 * 4, "nobody pinned in a corner over and over (stuck events %d)" % stuck)
	gut.p("station tactics: %d of 8 reached cover, %d left the room to hunt, %d stuck events, hunts began at %s s" % [covered.size(), out_of_room.size(), stuck, times.map(func(x): return snappedf(x, 0.1))])


## Issue #978, the key test for the guards getting confused aboard: on the alarm, with you out
## of sight, nobody on the deck or the top floor stands frozen with somewhere it is
## trying to walk. Before the fix a hunter picked search spots anywhere round where
## you were seen, most of them over the open middle; the route can only bring him
## to the walkway rail, so he never got there and stood at the rail for the rest of
## the alarm (20 s and more). A run for cover at a spot wedged between bunks never
## gave up either.
func test_on_the_alarm_nobody_freezes_with_somewhere_to_go() -> void:
	var t = _host(true)
	var s = await _city(t)
	assert_not_null(s)
	if s == null or s.remnant == null:
		return
	await _fill(s)
	if not s.remnant.woke:
		s.remnant._wake()
	for i in 300:
		await wait_physics_frames(1)
		if s.remnant._queue.is_empty():
			break
	var tac: StationTactics = s.remnant.tactics
	# Both floors awake for the whole run (the towers are further apart than sleep_m).
	s.remnant.cfg = s.remnant.cfg.duplicate()
	s.remnant.cfg["sleep_m"] = 100000.0
	var gars: Array = [s.remnant.garrison, s.remnant.top_garrison].filter(func(g): return g != null)
	assert_eq(gars.size(), 2, "the deck's garrison and the top floor's")
	# Seen on the walkway outside a deck bunk room and outside the first barracks;
	# you are then held out of sight a floor below the barracks, a camera keeping
	# both floors awake.
	var bunk: Array = s.remnant.troopers.filter(func(g): return str(g.post_id).contains("bunks"))
	var off: Array = s.remnant.troopers.filter(func(g): return str(g.profile.get("id", "")) == "station_off_duty")
	assert_false(bunk.is_empty() or off.is_empty())
	if bunk.is_empty() or off.is_empty():
		return
	var cam := Camera3D.new()
	add_child_autofree(cam)
	var w0 := tac.where(s.to_local_point(off[0].global_position))
	cam.global_position = s.to_world(StationTactics.polar(w0, float(w0.room.a), float(w0.room.r0)) + Vector3(0, 2.0, 0))
	cam.make_current()
	var p = t.get("_player")
	if p != null:
		p.process_mode = Node.PROCESS_MODE_DISABLED
		var below := StationTactics.polar(w0, float(w0.room.a), float(w0.room.r0) + 10.0)
		below.y -= StationHull.for_id(CITY).floor_h
		p.global_position = s.to_world(below + Vector3(0, 0.1, 0))
	for k in 2:
		var g0: Node3D = bunk[0] if k == 0 else off[0]
		var w := tac.where(s.to_local_point(g0.global_position))
		(gars[k] as Garrison).join_alarm(s.to_world(StationTactics.polar(w, float(w.room.a) + 0.6, tac.ring_r())), "test")
	# Every half second: a body in the fight that can not see you, has a goal more
	# than 1.5 m off and has not moved half a metre in the last 6 s is frozen.
	var hist := {}
	var frozen := {}
	var f0 := Engine.get_physics_frames()
	var tick := -1
	while Engine.get_physics_frames() - f0 < 60 * 40:
		await wait_physics_frames(1)
		var now := (Engine.get_physics_frames() - f0) / 30
		if now == tick:
			continue
		tick = now
		for gar in gars:
			for g in (gar as Garrison).brains:
				if not is_instance_valid(g) or g.dead:
					continue
				var b: GuardBrain = gar.brains[g]
				var walking: bool = b.state == GuardBrain.State.COMBAT and b.fight != GuardBrain.Fight.HIDE and b.go_to != Vector3.INF \
						and not b.visible and g.global_position.distance_to(b.go_to) > 1.5
				# Only the time spent trying to get somewhere counts (not hiding, not shooting).
				var h: Array = hist.get(g, []) if walking else []
				if walking:
					h.append(g.global_position)
				if h.size() > 12:
					h.pop_front()
				hist[g] = h
				if walking and h.size() == 12 \
						and (h[0] as Vector3).distance_to(g.global_position) < 0.5:
					frozen[str(g.post_id).get_file()] = "%s %.1f m from its goal (%s) at %.1f s" % [b.state_name(),
						g.global_position.distance_to(b.go_to), str(tac.where(s.to_local_point(b.go_to)).kind), now / 2.0]
	assert_eq(frozen.size(), 0, "nobody frozen with somewhere to go: %s" % [frozen])
