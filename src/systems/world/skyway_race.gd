extends Node
## Issue #1108: a race that starts from the road. Ride the Red Heights skyway's
## deck fast enough and now and then a racer already in its traffic drops in
## beside you and calls you on the comms: one lap of the ring, through whatever
## is on it, for a stake (road_crews/skyway.json, road_courses/skyway_ring.json).
##
##   the offer   while you ride the deck above `min_ms`, a roll every `check_s`
##               (`chance`, never sooner than `gap_s` after the last); the rival is
##               the nearest racer on the ring going your way (one nobody can see
##               is set down behind you); it matches your pace alongside, then
##               calls you. [Z] takes it; ignore it and it pulls away
##   the race    the buy-in is taken, a count over the comms, then one lap of the
##               ring back to where you both were. The rival is a traffic car at
##               race pace (TrafficSim.keen): it uses the passing lane and goes
##               through no car. Lines over the comms as the crews' are
##   the stake   win and you are paid the crew's multiple of it; lose and it is
##               gone. Off the deck (a ramp, the edge), stopped, or off your
##               speeder, and you forfeit. Your best ring lap is kept, as the
##               crews keep best laps (WorldState counter race_best_<course>)

const CREW := "res://content/core/racing/road_crews/skyway.json"
const COURSES := "res://content/core/racing/road_courses/"

enum State { IDLE, PACING, OFFER, COUNT, RACE, AWAY }

## Tests: the roll always comes up.
static var force := false

var demo
var traffic                      ## SkywayTraffic: its sim and its tracks
var crew: Dictionary = {}
var course: Dictionary = {}
var rings: Array = []            ## track indices it is raced on
var state := State.IDLE
var rival := -1                  ## the rival's car id (-1: none)
var ring := -1                   ## the track it is raced on
var stake := 0
var lap_len := 0.0
var you_m := 0.0                 ## how far round you have come since the start
var rival_m := 0.0
var race_t := 0.0
var offers := 0
var races := 0
var wins := 0
var losses := 0
var forfeits := 0
var said := ""                   ## the rival's last line (tests)
var result := ""                 ## "win", "lose", "forfeit" for the last race

var _t := 0.0
var _check_t := 0.0
var _last_t := -INF              ## when the last offer was
var _state_t := 0.0
var _along_t := 0.0
var _count := 0
var _you_i := -1                 ## your point on the ring, last step
var _you_s := 0.0
var _rival_s := 0.0
var _off_t := 0.0
var _stop_t := 0.0
var _chat_t := 0.0
var _chat_i := 0


func setup(town_demo, skyway_traffic) -> void:
	demo = town_demo
	traffic = skyway_traffic
	name = "SkywayRace"
	crew = read(CREW)
	course = read(COURSES + str(crew.get("course", "skyway_ring")) + ".json")
	rings.clear()
	if traffic == null or traffic.sim == null or course.is_empty():
		return
	for ti in traffic.tracks.size():
		if (course.get("circuits", []) as Array).has(str(traffic.tracks[ti].id)):
			rings.append(ti)


static func read(path: String) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return d if d is Dictionary else {}


func _c(key: String, fallback: float) -> float:
	return float((course.get("challenge", {}) as Dictionary).get(key, fallback))


func _r(key: String, fallback: float) -> float:
	return float((course.get("race", {}) as Dictionary).get(key, fallback))


func _physics_process(dt: float) -> void:
	if rings.is_empty() or demo == null or NetSession.active():
		return
	var p = demo.get("_player")
	if not (p is Node3D) or not is_instance_valid(p):
		return
	var riding: bool = bool(p.get("piloting")) and p.get("vehicle") is SpeederNode
	var at: Vector3 = (p.get("vehicle") as SpeederNode).model.position if riding else (p as Node3D).global_position
	var vel: Vector3 = (p.get("vehicle") as SpeederNode).threat_velocity() if riding else Vector3.ZERO
	step(dt, at, vel, riding)
	if state == State.OFFER and not bool(p.get("locked")) and InputMap.has_action("bay_land") and Input.is_action_just_pressed("bay_land"):
		accept()


## You, at `at` going `vel` (`riding`: on a speeder): the offer, the race.
func step(dt: float, at: Vector3, vel: Vector3, riding: bool) -> void:
	_t += dt
	_state_t += dt
	match state:
		State.IDLE:
			_look_for_offer(dt, at, vel, riding)
		State.PACING, State.OFFER:
			_pace(dt, at, vel, riding)
		State.COUNT:
			_pace(dt, at, vel, riding)
			if state == State.COUNT and _state_t >= _r("count_s", 1.0) * float(_count + 1):
				var counts: Array = crew.get("lines", {}).get("count", ["3", "2", "1", "Go!"])
				_say(str(counts[mini(_count, counts.size() - 1)]))
				_count += 1
				if _count >= counts.size():
					_go(at)
		State.RACE:
			_race(dt, at, vel, riding)
		State.AWAY:
			if _state_t >= _c("pull_away_s", 8.0):
				_release()


# ------------------------------------------------------------------ the offer

func _look_for_offer(dt: float, at: Vector3, vel: Vector3, riding: bool) -> void:
	if not riding or vel.length() < _c("min_ms", 16.0) or _t - _last_t < _c("gap_s", 240.0):
		return
	_check_t += dt
	if _check_t < _c("check_s", 2.0):
		return
	_check_t = 0.0
	if not force and randf() >= _c("chance", 0.12):
		return
	# The ring going your way, and you on its deck.
	var best_ti := -1
	var loc: Array = []
	for ti in rings:
		var l := locate(ti, at, -1)
		if l.is_empty() or not _on_deck(l):
			continue
		var tr: Dictionary = traffic.tracks[ti]
		if vel.dot((tr.tans as PackedVector3Array)[int(l[0])]) > 0.0:
			best_ti = ti
			loc = l
	if best_ti < 0:
		return
	var tr: Dictionary = traffic.tracks[best_ti]
	var len := float(tr.len)
	var models: Array = crew.get("models", ["racer"])
	var pick = null
	var pick_d := _c("find_m", 1200.0)
	for c in traffic.sim.cars:
		if c.track != best_ti or c.out_s > 0.0 or not models.has(c.model):
			continue
		var d := absf(fposmod(float(c.s) - float(loc[1]) + len * 0.5, len) - len * 0.5)
		if d < pick_d:
			pick_d = d
			pick = c
	if pick == null:
		return
	ring = best_ti
	rival = int(pick.id)
	_you_i = int(loc[0])
	_you_s = float(loc[1])
	offers += 1
	_last_t = _t
	var sim = traffic.sim
	sim.keen(rival, true, _r("pace_ms", 33.0), _r("limit_x", 1.22))
	# One nobody can see drops in behind you; one in sight comes up as it is.
	if not traffic.nodes.has(rival):
		_drop_in(pick, float(loc[2]), vel.length())
	_go_to(State.PACING)


## Set the rival down `drop_in_m` behind you (out of the camera's sight), in the
## lane you are not in (`lat`: you, right of the ring's line), clear of the cars
## there, going a little faster than you (`v`).
func _drop_in(c, lat: float, v: float) -> void:
	var sim = traffic.sim
	var tr: Dictionary = traffic.tracks[ring]
	var len := float(tr.len)
	var pass_lat := -(float(traffic.cfg.get("lane_m", 5.4)) - float(traffic.cfg.get("pass_m", 2.0)))
	var lane := pass_lat if lat > pass_lat * 0.5 else 0.0
	var back := _c("drop_in_m", 45.0)
	for _k in 8:
		c.s = fposmod(_you_s - back, len)
		c.lat = lane
		c.lat_to = lane
		sim._place(c)
		var clear := true
		for o in sim.cars:
			if o != c and o.out_s <= 0.0 and (o.pos as Vector3).distance_to(c.pos) < 14.0:
				clear = false
				break
		if clear:
			break
		back += 12.0
	c.v = v + 4.0
	c.goal = c.v
	c.zone = -1
	c.waiting = false


## The rival matches your pace beside you; alongside long enough, it calls you.
func _pace(dt: float, at: Vector3, vel: Vector3, riding: bool) -> void:
	var c = _car()
	var l := locate(ring, at, _you_i)
	if c == null or l.is_empty():
		_pull_away()
		return
	_you_i = int(l[0])
	var tr: Dictionary = traffic.tracks[ring]
	var len := float(tr.len)
	var tan: Vector3 = (tr.tans as PackedVector3Array)[_you_i]
	var gap := fposmod(float(l[1]) - float(c.s) + len * 0.5, len) - len * 0.5    # +: you are ahead of it
	var yours := maxf(0.0, vel.dot(tan))
	c.chase_v = clampf(yours + gap * 0.6, 3.0, _r("pace_ms", 33.0))
	if state == State.COUNT:
		if not riding or not _on_deck(l):
			_say(_line("forfeit"))
			_pull_away()
		return
	if absf(gap) < _c("alongside_m", 10.0):
		_along_t += dt
	else:
		_along_t = 0.0
	if state == State.PACING:
		if _along_t >= _c("alongside_s", 1.5):
			_say(_pick("challenge"))
			_prompt(_line("prompt"))
			_go_to(State.OFFER)
		elif _state_t > 60.0 or not riding:
			_pull_away()                           # it never caught you
	elif state == State.OFFER and (_state_t >= _c("offer_s", 8.0) or not riding or not _on_deck(l)):
		_say(_pick("wave_off"))
		_pull_away()


## Take it: the buy-in, then the count.
func accept() -> bool:
	if state != State.OFFER:
		return false
	var buy := int(crew.get("rules", {}).get("buy_in", 250))
	if WorldState.credits < buy:
		_say(_line("poor"))
		_pull_away()
		return false
	WorldState.credits -= buy
	stake = buy
	races += 1
	_count = 0
	_say(_pick("accept"))
	_go_to(State.COUNT)
	return true


# ------------------------------------------------------------------ the race

## Go: from where you both are, once round.
func _go(at: Vector3) -> void:
	var c = _car()
	var l := locate(ring, at, _you_i)
	if c == null or l.is_empty():
		_pull_away()
		return
	c.chase_v = -1.0                               # race pace
	var tr: Dictionary = traffic.tracks[ring]
	lap_len = _r("lap_m", 0.0) if _r("lap_m", 0.0) > 0.0 else float(tr.len)
	_you_i = int(l[0])
	_you_s = float(l[1])
	_rival_s = float(c.s)
	you_m = 0.0
	rival_m = 0.0
	race_t = 0.0
	_off_t = 0.0
	_stop_t = 0.0
	_chat_t = 0.0
	result = ""
	_go_to(State.RACE)


func _race(dt: float, at: Vector3, vel: Vector3, riding: bool) -> void:
	race_t += dt
	var c = _car()
	var tr: Dictionary = traffic.tracks[ring]
	var len := float(tr.len)
	if c != null:
		rival_m += fposmod(float(c.s) - _rival_s + len * 0.5, len) - len * 0.5
		_rival_s = float(c.s)
	var l := locate(ring, at, _you_i)
	var on := not l.is_empty() and _on_deck(l)
	if not l.is_empty():
		_you_i = int(l[0])
		you_m += fposmod(float(l[1]) - _you_s + len * 0.5, len) - len * 0.5
		_you_s = float(l[1])
	# Forfeits: off the deck, stopped, or off your speeder.
	_off_t = 0.0 if on else _off_t + dt
	_stop_t = _stop_t + dt if vel.length() < _r("stop_ms", 4.0) else 0.0
	if not riding or _off_t >= _r("off_deck_s", 1.2) or _stop_t >= _r("stop_s", 3.0):
		_end("forfeit")
		return
	if you_m >= lap_len:
		_end("win")
		return
	if rival_m >= lap_len:
		_end("lose")
		return
	_chat_t += dt
	if _chat_t >= _r("chatter_s", 11.0):
		_chat_t = 0.0
		var lines: Array = crew.get("lines", {}).get("chatter_ahead" if rival_m > you_m else "chatter_behind", [])
		if not lines.is_empty():
			_say(str(lines[_chat_i % lines.size()]))
			_chat_i += 1


func _end(how: String) -> void:
	result = how
	var pot := stake * int(crew.get("rules", {}).get("multiple", 3))
	match how:
		"win":
			wins += 1
			WorldState.credits += pot
			_say(_line("win").format({ "pot": pot }))
			WorldState.log_event("Won a ring lap on the skyway for %d cr." % pot)
			_best(race_t)
		"lose":
			losses += 1
			_say(_line("lose"))
			if you_m >= lap_len * 0.98:
				_best(race_t)
		_:
			forfeits += 1
			_say(_line("forfeit"))
	_pull_away()


## A ring lap: your best is kept as the crews keep theirs.
func _best(seconds: float) -> void:
	var key := "race_best_" + str(course.get("id", "skyway_ring"))
	var ms := int(seconds * 1000.0)
	var had := int(WorldState.counters.get(key, 0))
	if had <= 0 or ms < had:
		WorldState.counters[key] = ms
		_prompt(_line("best").format({ "time": "%d:%04.1f" % [int(seconds) / 60, fmod(seconds, 60.0)] }))


func best_lap() -> float:
	return float(WorldState.counters.get("race_best_" + str(course.get("id", "skyway_ring")), 0)) / 1000.0


# ------------------------------------------------------------------ the rival

func _car():
	if rival < 0 or traffic == null or traffic.sim == null or rival >= traffic.sim.cars.size():
		return null
	var c = traffic.sim.cars[rival]
	return c if c.out_s <= 0.0 else null


## It goes on at race pace for a while, then back to its own ways.
func _pull_away() -> void:
	var c = _car()
	if c != null:
		c.chase_v = -1.0
	_go_to(State.AWAY)


func _release() -> void:
	if rival >= 0 and traffic != null and traffic.sim != null:
		traffic.sim.keen(rival, false)
	rival = -1
	ring = -1
	_go_to(State.IDLE)


func _go_to(s: State) -> void:
	state = s
	_state_t = 0.0
	_along_t = 0.0


# ------------------------------------------------------------------ the ring

## Where `at` is on track `ti`: [point index, m along it, m off its line across,
## m above it], or [] when it is nowhere near. `hint`: last step's index (-1: look
## along the whole track).
func locate(ti: int, at: Vector3, hint: int) -> Array:
	if ti < 0:
		return []
	var tr: Dictionary = traffic.tracks[ti]
	var n := int(tr.n)
	var pts: PackedVector3Array = tr.pts
	var best := -1
	var bd := INF
	# Near last step's point, else every third point along the whole track.
	var ks := range(-60, 61) if hint >= 0 else range(0, n, 3)
	for k in ks:
		var j := posmod(maxi(hint, 0) + k, n)
		var d := pts[j].distance_squared_to(at)
		if d < bd:
			bd = d
			best = j
	if best < 0:
		return []
	# Settle on the nearest point round it.
	for k in range(-3, 4):
		var j := posmod(best + k, n)
		var d := pts[j].distance_squared_to(at)
		if d < bd:
			bd = d
			best = j
	var rel := at - pts[best]
	var up: Vector3 = (tr.ups as PackedVector3Array)[best]
	var tan: Vector3 = (tr.tans as PackedVector3Array)[best]
	var along := clampf(rel.dot(tan), -float(tr.step), float(tr.step))
	return [best, fposmod(float(best) * float(tr.step) + along, float(tr.len)), rel.dot((tr.rights as PackedVector3Array)[best]), rel.dot(up)]


func _on_deck(l: Array) -> bool:
	return absf(float(l[3])) < _r("off_deck_up_m", 3.0) and absf(float(l[2])) < _r("off_deck_side_m", 13.0)


# ------------------------------------------------------------------ the comms

func _line(key: String) -> String:
	var v = crew.get("lines", {}).get(key, "")
	return str(v[0] if v is Array and not v.is_empty() else v).format({ "stake": stake if stake > 0 else _buy(), "pot": (stake if stake > 0 else _buy()) * int(crew.get("rules", {}).get("multiple", 3)) })


func _pick(key: String) -> String:
	var v = crew.get("lines", {}).get(key, [])
	var list: Array = v if v is Array else [v]
	if list.is_empty():
		return ""
	var b := _buy()
	return str(list[randi() % list.size()]).format({ "stake": b, "pot": b * int(crew.get("rules", {}).get("multiple", 3)) })


func _buy() -> int:
	return int(crew.get("rules", {}).get("buy_in", 250))


## Over the comms: the crews' scratchy radio voice from its speeder, and a caption.
func _say(text: String) -> void:
	said = text
	if text == "":
		return
	var g = demo.get("gear") if demo != null else null
	if g != null and g.get("hud") != null:
		g.hud.toast_after("%s: %s" % [str(crew.get("name", "Racer")), text], 3.0)
	var node = traffic.nodes.get(rival) if traffic != null and rival >= 0 else null
	var voice = Engine.get_main_loop().root.get_node_or_null(^"NpcVoice") if Engine.get_main_loop() is SceneTree else null
	if voice != null and node != null and is_instance_valid(node):
		var profile: String = voice.profile_for_npc("skyway_racer_%d" % rival, crew)
		voice.speak(text, profile, str(crew.get("voice_mood", "")), node, false, false, false, true)


func _prompt(text: String) -> void:
	var g = demo.get("gear") if demo != null else null
	if text != "" and g != null and g.get("hud") != null:
		g.hud.toast(text, _c("offer_s", 8.0))
