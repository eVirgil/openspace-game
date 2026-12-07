extends Node
## Issue #1103: street events on a city's streets. Now and then one of the
## quarter's walkers (QuarterLife.walkers: someone already strolling there) leaves
## their stroll, walks up to you and starts talking, unasked: an event from
## content/core/flow/street_events.json, picked by weight. The first is the grudge:
## a reason, then calm, pay or push back; push back (or walking off) and that one
## person fights you.
##
## One at a time, gap_s game seconds apart, only on foot with walkers near. Heights
## makes one for the planet once a quarter has life; it looks at every centre's.
##
## The talk is the authored card (a line, then CheckpointHud's choice card). An AI
## card for the cast walker (ConversationHost opening the talk itself) is the next
## step once a talk can end in a fight (issue #980's go_hostile).

const CFG_PATH := "res://content/core/flow/street_events.json"

enum Phase { IDLE, WALK, TALK }

static var _cfg: Dictionary = {}

var demo                        ## town_demo.gd
var heights                     ## the Heights node
var hud: CheckpointHud
var phase := Phase.IDLE
var event: Dictionary = {}      ## the event under way ({} with none)
var who: NpcBody                ## the walker cast in it
var life                        ## their QuarterLife
var reason := ""                ## what they said first
var clock := 0.0                ## game seconds since we started
var last_end := -INF            ## clock when the last one ended (or was called off)
var force := ""                 ## tests: the next event's id, picked now, gap or not
var pick_n := 0                 ## events picked (the weighted pick walks on with it)
var started := 0                ## events that reached the talk (traces, tests)
var ended: Array = []           ## [event id, choice id] each, in order (traces, tests)
var fighters: Array = []        ## NpcBody: people who fought you over one
var _t := 0.0                   ## seconds in this phase
var _tick := 0.0


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f := FileAccess.open(CFG_PATH, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			_cfg = d if d is Dictionary else {}
	return _cfg


func setup(town_demo, heights_node) -> void:
	demo = town_demo
	heights = heights_node
	name = "StreetEvents"
	last_end = float(cfg().get("first_s", 60.0)) - float(cfg().get("gap_s", 300.0))
	hud = CheckpointHud.new()
	add_child(hud)
	hud.chosen.connect(choose)


## The event `n`-th by weight (a walk round the weights, so a run is the same each time).
static func pick(events: Array, n: int) -> Dictionary:
	var total := 0.0
	for ev in events:
		total += maxf(float(ev.get("weight", 1.0)), 0.0)
	if events.is_empty() or total <= 0.0:
		return {}
	var at := fposmod(float(n) * 0.618034 + 0.31, 1.0) * total
	for ev in events:
		at -= maxf(float(ev.get("weight", 1.0)), 0.0)
		if at <= 0.0:
			return ev
	return events[-1]


func _player() -> CharacterBody3D:
	var p = demo.get("_player") if demo != null else null
	return p if p is CharacterBody3D and is_instance_valid(p) else null


## On foot: not riding a speeder, not flying a ship.
func on_foot() -> bool:
	var p := _player()
	if p == null or bool(p.get("piloting")) or not p.visible:
		return false
	for s in get_tree().get_nodes_in_group(SpeederNode.GROUP):
		if is_instance_valid(s) and bool(s.get("riding")):
			return false
	return true


func _lives() -> Array:
	var out: Array = []
	if heights == null:
		return out
	for e in heights.centres:
		var l = (e as Dictionary).get("life")
		if l != null and is_instance_valid(l):
			out.append(l)
	return out


## The quarter's walkers within near_m of `at`: [[NpcBody, its QuarterLife], ...], nearest first.
func near_walkers(at: Vector3) -> Array:
	var near_m := float(cfg().get("near_m", 30.0))
	var out: Array = []
	for l in _lives():
		for id in l.walkers:
			var g = l.walkers[id]
			if not is_instance_valid(g) or g.dead or g.hostile or fighters.has(g):
				continue
			if g.global_position.distance_to(at) <= near_m:
				out.append([g, l])
	out.sort_custom(func(a, b): return a[0].global_position.distance_squared_to(at) < b[0].global_position.distance_squared_to(at))
	return out


func busy() -> bool:
	return phase != Phase.IDLE


func _physics_process(dt: float) -> void:
	clock += dt
	if demo == null or NetSession.active():
		return
	_t += dt
	match phase:
		Phase.WALK:
			_walk_step()
		Phase.TALK:
			_talk_step()
		_:
			_tick += dt
			if _tick >= 0.5:
				_tick = 0.0
				try_start()


## Start one if it is time: past the gap (or `force`), on foot, enough walkers near.
func try_start() -> bool:
	if busy():
		return false
	var c := cfg()
	if force == "" and clock - last_end < float(c.get("gap_s", 300.0)):
		return false
	var p := _player()
	if p == null or not on_foot():
		return false
	var near := near_walkers(p.global_position)
	if near.size() < int(c.get("min_walkers", 2)):
		return false
	var events: Array = c.get("events", [])
	var ev := {}
	if force != "":
		for e in events:
			if str(e.get("id", "")) == force:
				ev = e
		force = ""
	else:
		ev = pick(events, pick_n)
	if ev.is_empty():
		return false
	pick_n += 1
	event = ev
	who = near[0][0]
	life = near[0][1]
	var reasons: Array = ev.get("reasons", [])
	reason = str(reasons[(pick_n * 7 + started * 3) % reasons.size()]) if not reasons.is_empty() else ""
	# Out of their stroll: the quarter's folk lets go of them till it is over.
	if life.folk != null and is_instance_valid(life.folk):
		life.folk.remove_member(who)
	who.set_meta("street_event", str(ev.get("id", "")))
	_go(Phase.WALK)
	return true


func _go(to: Phase) -> void:
	phase = to
	_t = 0.0


func _walk_step() -> void:
	var p := _player()
	if not _still_on() or p == null:
		_call_off()
		return
	var to := p.global_position
	if who.global_position.distance_to(to) <= float(cfg().get("talk_m", 2.4)):
		who.stop()
		who.face_point(to)
		_open()
	elif _t > float(cfg().get("walk_up_s", 25.0)) or not on_foot():
		_call_off()
	else:
		var off := who.global_position - to
		off.y = 0.0
		who.go_to(to + off.normalized() * 1.4 if off.length() > 0.01 else to, false)


## They are there: the line, then the card. No [E].
func _open() -> void:
	started += 1
	var say_s := float(cfg().get("say_s", 4.0))
	var line := str(event.get("opening", "%s"))
	line = line % reason if "%s" in line else line
	who.say(line, say_s)
	hud.say(_name(), line, say_s)
	var list: Array = []
	for ch in event.get("choices", []):
		var label := str(ch.get("label", ch.get("id", "")))
		var cr := int(ch.get("pay_cr", 0))
		if cr > 0:
			label = label % cr if "%d" in label else label
		list.append({ "id": str(ch.id), "label": label, "enabled": cr <= 0 or WorldState.credits >= cr })
	var title := str(event.get("title", "%s"))
	hud.show_card(title % _name() if "%s" in title else title, list)
	_go(Phase.TALK)


func _talk_step() -> void:
	var p := _player()
	if not _still_on() or p == null:
		_call_off()
		return
	who.face_point(p.global_position)
	if who.global_position.distance_to(p.global_position) > float(cfg().get("leave_m", 12.0)) or not on_foot():
		var walked := str(event.get("walked_off", ""))
		if walked != "":
			who.say(walked, float(cfg().get("say_s", 4.0)), true)
		choose(str(event.get("walk_off", "push")), true)


func _still_on() -> bool:
	return who != null and is_instance_valid(who) and not who.dead


func _name() -> String:
	return who.display_name if _still_on() and who.display_name != "" else "A local"


## A choice on the card (or from code: traces, tests). False if no talk is open
## or it is greyed out.
func choose(id: String, walked_off := false) -> bool:
	if phase != Phase.TALK:
		return false
	var ch := {}
	for c in event.get("choices", []):
		if str(c.get("id", "")) == id:
			ch = c
	if ch.is_empty():
		return false
	var cr := int(ch.get("pay_cr", 0))
	if cr > 0:
		if WorldState.credits < cr:
			return false
		WorldState.credits -= cr
	var delta := int(ch.get("standing", 0))
	if delta != 0:
		WorldState.change_standing("locals", delta, str(event.get("id", "")))
	if not walked_off and _still_on():
		var reply := str(ch.get("reply", ""))
		if reply != "":
			who.say(reply, float(cfg().get("say_s", 4.0)), bool(ch.get("fight", false)))
			hud.say(_name(), reply, float(cfg().get("say_s", 4.0)))
	if bool(ch.get("fight", false)):
		_fight()
	else:
		_give_back()
	ended.append([str(event.get("id", "")), id])
	_end()
	return true


## Push back: that one person, with an alarm of their own already up (as a
## hijacked driver). Nobody else on the street joins in.
func _fight() -> void:
	if not _still_on():
		return
	fighters.append(who)
	who.set_meta("street_fight", true)
	if bool(demo.get("npc_brains")) and demo.has_method("make_townsfolk"):
		var place := str(life.cfg.get("label", "")) if life != null else ""
		var folk = demo.make_townsfolk("StreetFight_%d" % fighters.size(), [who], place)
		folk.provoke()


## Back to their stroll, as QuarterLife made them.
func _give_back() -> void:
	if not _still_on() or life == null or not is_instance_valid(life):
		return
	var slot: Dictionary = who.get_meta("slot", {})
	var pts: Array = (slot.get("pts", []) as Array).map(func(q): return life.world(q))
	life._join(who, pts)


func _call_off() -> void:
	_give_back()
	_end()


func _end() -> void:
	if hud != null:
		hud.hide_card()
	if _still_on():
		who.remove_meta("street_event")
	event = {}
	who = null
	life = null
	last_end = clock
	_go(Phase.IDLE)
