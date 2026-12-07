extends Node
## Issue #1104: the thief in a street event (StreetEvents' "thief" kind). A walker
## who took something breaks into a run as the victim's talk opens and runs the
## quarter's streets (QuarterStreets.plan stretches, taken as a graph: their ends
## and where they cross), never through a home, choosing at each corner the way
## that takes them farthest from you, a red dot on the minimap (hostile) and the
## objective pointer on them (Objective.street) while they run. The bounty runner's pacing, on foot
## (BountyRunner.pace_of): full tilt for start_s, easing off while you are well
## behind, pushing again when you close.
##
##   run       away from you along the streets.
##   dropped   hit, they give up (they stand, a local again: hurt them now and the
##             street sees it); killed, they fall. Either way the goods drop where
##             they are, once.
##   gone      past got_away_m from you: removed, not built again this visit.

enum State { RUN, DROPPED, GONE }

var events                      ## the StreetEvents
var life                        ## their QuarterLife
var thief: NpcBody
var run: Dictionary = {}        ## the event's `run` block
var goods: Dictionary = {}      ## what they took: { credits } or { item, count }, and label
var state := State.RUN
var drop: Node3D                ## the goods on the street, once dropped
var drops := 0                  ## times the goods dropped (always 0 or 1)
var gave_up := false
var trail: Array = []           ## Vector2 (the top's frame): where they ran (traces, tests)
var _nodes: Array = []          ## Vector2: the street graph's corners
var _links: Array = []          ## int arrays: _links[i] the corners joined to corner i
var _to := -1                   ## the corner they run to
var _from := -1                 ## the corner they came from
var _t := 0.0
var _full := 7.4                ## m/s at full tilt
var _sprint := 5.4              ## their own sprint, given back once they stop running


func setup(street_events, quarter_life, who: NpcBody, ev: Dictionary, took: Dictionary) -> void:
	events = street_events
	life = quarter_life
	thief = who
	run = ev.get("run", {})
	goods = took
	name = "StreetThief"
	_full = float(run.get("speed_ms", 7.4))
	_sprint = thief.controller.sprint_speed
	_graph()
	if life.folk != null and is_instance_valid(life.folk):
		life.folk.remove_member(thief)
	thief.free_walk = true
	thief.command.crouch = false     # (their folk may have had them hunkered down)
	thief.hurt.connect(_on_hurt)
	thief.died.connect(_on_died)
	thief.set_meta("street_thief", true)
	thief.hostile = true             # an enemy on the minimap (a red dot, kept on the rim) while they run
	var here := local(thief.global_position)
	var best := INF
	for i in _nodes.size():
		for j in _links[i]:
			var d := Geometry2D.get_closest_point_to_segment(here, _nodes[i], _nodes[j]).distance_to(here)
			if d < best:
				best = d
				_from = i
				_to = j
	if _to >= 0:
		var you := local(_you())
		if (_nodes[_from] as Vector2).distance_to(you) > (_nodes[_to] as Vector2).distance_to(you):
			var k := _from
			_from = _to
			_to = k


## A world point in the top's frame (x, z).
func local(p: Vector3) -> Vector2:
	var q: Vector3 = life._rock().affine_inverse() * p
	return Vector2(q.x, q.z)


func _you() -> Vector3:
	var p = events._player()
	return p.global_position if p != null else thief.global_position


## The quarter's streets as corners and the stretches between them: every
## stretch's two ends and where it crosses another, and ends close enough to be
## one corner (link_m) joined.
func _graph() -> void:
	var sts: Array = life.plan.get("stretches", [])
	var cuts: Array = []
	for s in sts:
		cuts.append([0.0, 1.0])
	for i in sts.size():
		for j in range(i + 1, sts.size()):
			var x = Geometry2D.segment_intersects_segment(sts[i].a, sts[i].b, sts[j].a, sts[j].b)
			if x == null:
				continue
			cuts[i].append(_along(sts[i], x))
			cuts[j].append(_along(sts[j], x))
	var key := {}
	for i in sts.size():
		var c: Array = cuts[i]
		c.sort()
		var prev := -1
		for t in c:
			var p: Vector2 = (sts[i].a as Vector2).lerp(sts[i].b, t)
			var n := _corner(p, key)
			if prev >= 0 and prev != n:
				_join(prev, n)
			prev = n
	var link_m := float(run.get("link_m", 6.0))
	for i in _nodes.size():
		if (_links[i] as Array).size() > 1:
			continue
		for j in _nodes.size():
			if j != i and (_nodes[i] as Vector2).distance_to(_nodes[j]) < link_m:
				_join(i, j)


func _along(s: Dictionary, x: Vector2) -> float:
	var ab: Vector2 = (s.b as Vector2) - (s.a as Vector2)
	return clampf((x - (s.a as Vector2)).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)


func _corner(p: Vector2, key: Dictionary) -> int:
	var k := Vector2i(roundi(p.x), roundi(p.y))
	if key.has(k):
		return key[k]
	key[k] = _nodes.size()
	_nodes.append(p)
	_links.append([])
	return _nodes.size() - 1


func _join(i: int, j: int) -> void:
	if not (_links[i] as Array).has(j):
		_links[i].append(j)
		_links[j].append(i)


## Is `p` (the top's frame) on a street: within a stretch's width, `slack` over.
func on_street(p: Vector2, slack := 1.0) -> bool:
	for s in life.plan.get("stretches", []):
		if Geometry2D.get_closest_point_to_segment(p, s.a, s.b).distance_to(p) <= float(s.w) * 0.5 + slack:
			return true
	return false


func corners() -> int:
	return _nodes.size()


func _physics_process(dt: float) -> void:
	if state != State.RUN:
		return
	if thief == null or not is_instance_valid(thief) or thief.dead:
		return
	_t += dt
	var you := _you()
	var gap := thief.global_position.distance_to(you)
	if gap > float(run.get("got_away_m", 140.0)):
		_gone()
		return
	thief.controller.sprint_speed = _full * BountyRunner.pace_of(run, gap, _t)
	var here := local(thief.global_position)
	if trail.is_empty() or (trail[-1] as Vector2).distance_to(here) > 2.0:
		trail.append(here)
	if _to < 0:
		thief.go_to(thief.global_position + (thief.global_position - you).normalized() * 6.0, true)
		return
	if here.distance_to(_nodes[_to]) < 1.5:
		_next(local(you))
	thief.go_to(life.world(_nodes[_to]), true)


## At a corner: the way on that ends farthest from you; back only at a dead end.
func _next(you: Vector2) -> void:
	var best := -1
	var best_d := -INF
	for j in _links[_to]:
		if j == _from and (_links[_to] as Array).size() > 1:
			continue
		var d := (_nodes[j] as Vector2).distance_to(you)
		if d > best_d:
			best_d = d
			best = j
	_from = _to
	_to = best


func _on_hurt(_amount: float) -> void:
	if state != State.RUN or thief.dead:
		return
	gave_up = true
	thief.stop()
	thief.say(str(events.line(run, "gave_up")), 3.0, true)
	_drop()
	# A local again: hurting them now is hurting a local (the quarter's folk sees it).
	thief.remove_meta("street_thief")
	life._join(thief, (thief.get_meta("slot", {}).get("pts", []) as Array).map(func(q): return life.world(q)))


func _on_died() -> void:
	if state == State.RUN:
		_drop()


func _drop() -> void:
	state = State.DROPPED
	if is_instance_valid(thief):
		thief.controller.sprint_speed = _sprint
		thief.hostile = false        # gave up or down: no longer the one you chase
	if drops > 0:
		return
	drops += 1
	var gear = events.demo.get("gear")
	if gear == null:
		return
	var at := thief.global_position
	var id := "street_goods_%d_%d" % [thief.get_instance_id(), events.started]
	if goods.has("credits"):
		drop = gear.drop_credits(id, int(goods.credits), at)
	else:
		drop = gear.drop_item({ "id": id, "item": str(goods.item), "count": int(goods.get("count", 1)), "reach": 2.2, "loose": true }, at)
	goods["pickup_id"] = id


func _gone() -> void:
	state = State.GONE
	if is_instance_valid(thief):
		for id in life.walkers.keys():
			if life.walkers[id] == thief:
				life.walkers.erase(id)
				life.gone[id] = true
		life.demo.locals.erase(thief)
		thief.queue_free()
