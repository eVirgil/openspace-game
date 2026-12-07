extends Node
## Issue #1103: street events on a city's streets. Now and then one of the
## quarter's walkers (QuarterLife.walkers: someone already strolling there) leaves
## their stroll, walks up to you and starts talking, unasked: an event from
## content/core/flow/street_events.json, picked by weight. The first is the grudge:
## a reason, then calm, pay or push back; push back (or walking off) and that one
## person fights you. The second is the thief (issue #1104): the victim comes to
## you, another walker runs (StreetThief), you run them down, and what they took
## goes back to the victim for a reward or stays with you and the market's keepers
## shut you out for a while.
##
## One at a time, gap_s game seconds apart, only on foot with walkers near. Heights
## makes one for the planet once a quarter has life; it looks at every centre's.
##
## The talk is the authored card (a line, then CheckpointHud's choice card). An AI
## card for the cast walker (ConversationHost opening the talk itself) is the next
## step once a talk can end in a fight (issue #980's go_hostile).

const CFG_PATH := "res://content/core/flow/street_events.json"
const Thief := preload("res://src/systems/world/street_thief.gd")
const Stolen := preload("res://src/systems/world/street_stolen.gd")

enum Phase { IDLE, WALK, TALK, CHASE, RETURN }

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
var runner: NpcBody             ## the thief's walker, picked with the victim (thief events)
var chase                       ## the StreetThief under way, else null
var stolen                      ## the StreetStolen under way (issue #1105), else null
var owner_slot: Dictionary = {} ## its owner's parked slot
var goods: Dictionary = {}      ## what the thief took: { label, credits | item, count, pickup_id }
var _t := 0.0                   ## seconds in this phase
var _tick := 0.0


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f := FileAccess.open(CFG_PATH, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			_cfg = d if d is Dictionary else {}
	return _cfg


## A line of the event's `lines` (a string, or a list: one by the events so far).
func line(ev: Dictionary, key: String) -> String:
	var l = (ev.get("lines", {}) as Dictionary).get(key, "")
	if l is Array:
		return str(l[started % l.size()]) if not (l as Array).is_empty() else ""
	return str(l)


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


func _exit_tree() -> void:
	Objective.street = {}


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
		Phase.CHASE:
			if stolen != null:
				_stolen_step()
			else:
				_chase_step()
		Phase.RETURN:
			_return_step()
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
	if near.is_empty():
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
	if ev.is_empty() or near.size() < int(ev.get("min_walkers", c.get("min_walkers", 2))):
		return false
	runner = null
	if str(ev.get("kind", "talk")) == "thief":
		# The runner: another walker on the same quarter, not on top of you.
		for n in near.slice(1):
			if n[1] == near[0][1] and n[0].global_position.distance_to(p.global_position) >= float(ev.get("run", {}).get("from_m", 6.0)):
				runner = n[0]
				break
		if runner == null:
			return false
		var took: Array = ev.get("stolen", [])
		goods = (took[pick_n % took.size()] as Dictionary).duplicate() if not took.is_empty() else { "credits": 50, "label": "purse" }
		if goods.get("credits") is Array:
			goods.credits = int(snappedi(roundi(lerpf(float(goods.credits[0]), float(goods.credits[1]), fposmod(pick_n * 0.37, 1.0))), 10))
	if str(ev.get("kind", "talk")) == "stolen_speeder":
		# Their speeder, from outside their door, on the skyway's traffic.
		var tr = heights.traffic if heights != null else null
		if tr == null or not is_instance_valid(tr) or tr.sim == null:
			return false
		owner_slot = {}
		var best := float(ev.get("door_near_m", 80.0))
		for sl in near[0][1].plan.get("parked", []):
			var d: float = near[0][1].world(sl.at).distance_to(near[0][0].global_position)
			if d < best:
				best = d
				owner_slot = sl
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
	who.command.crouch = false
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
	if str(event.get("kind", "talk")) == "thief":
		_open_thief(say_s)
		return
	if str(event.get("kind", "talk")) == "stolen_speeder":
		_open_stolen(say_s)
		return
	var line := str(event.get("opening", "%s"))
	line = line % reason if "%s" in line else line
	who.say(line, say_s)
	hud.say(_name(), line, say_s)
	_card()
	_go(Phase.TALK)


func _card() -> void:
	var list: Array = []
	for ch in event.get("choices", []):
		var label := str(ch.get("label", ch.get("id", "")))
		var cr := int(ch.get("pay_cr", 0))
		var reward := int(ch.get("reward_cr", 0))
		if cr > 0 or reward > 0:
			label = label % (cr if cr > 0 else reward) if "%d" in label else label
		var ok := cr <= 0 or WorldState.credits >= cr
		if bool(ch.get("give_back", false)):
			ok = has_goods()
		list.append({ "id": str(ch.id), "label": label, "enabled": ok })
	var title := str(event.get("title", "%s"))
	hud.show_card(title % _name() if "%s" in title else title, list)


## The victim says what was taken and by whom, and the runner goes.
func _open_thief(say_s: float) -> void:
	if runner == null or not is_instance_valid(runner) or runner.dead:
		_call_off()
		return
	var by := runner.display_name if runner.display_name != "" else line(event, "someone")
	var said := line(event, "opening")
	said = said % [str(goods.get("label", "")), by] if said.count("%s") == 2 else said
	who.say(said, say_s, true)
	hud.say(_name(), said, say_s)
	chase = Thief.new()
	chase.setup(self, life, runner, event, goods)
	add_child(chase)
	Objective.street = { "text": line(event, "pointer") % by if "%s" in line(event, "pointer") else line(event, "pointer"),
		"target": "street:thief", "key": "street" }
	_go(Phase.CHASE)


## Issue #1105: the owner says it is their speeder going, and it is in the traffic.
func _open_stolen(say_s: float) -> void:
	stolen = Stolen.new()
	if not stolen.setup(self, life, event, owner_slot):
		stolen = null
		_call_off()
		return
	add_child(stolen)
	var mc := HoverModel.load_config(stolen.model)
	var what := str(mc.get("label", stolen.model)).to_lower()
	var said := line(event, "opening")
	said = said % [stolen.paint, what] if said.count("%s") == 2 else said
	who.say(said, say_s, true)
	hud.say(_name(), said, say_s)
	Objective.street = { "text": line(event, "pointer") % what if "%s" in line(event, "pointer") else line(event, "pointer"),
		"target": "street:thief", "key": "street" }
	who.go_to(stolen.door, false)               # back to their door to wait
	_go(Phase.CHASE)


## The stolen speeder while the thief drives it (an enemy on the map), else null.
func enemy_speeder() -> SpeederNode:
	if stolen != null and is_instance_valid(stolen) and stolen.state == Stolen.State.RUN:
		return stolen.node()
	return null


## Hijack: you took the stolen speeder back.
func on_retaken(r: SpeederNode, g: NpcBody) -> void:
	if stolen != null and is_instance_valid(stolen):
		stolen.on_retaken(r, g)
		var what := str(r.cfg.get("label", "speeder")).to_lower()
		Objective.street = { "text": line(event, "pointer_back") % what if "%s" in line(event, "pointer_back") else line(event, "pointer_back"),
			"target": "street:thief", "key": "street" }


func _stolen_step() -> void:
	if not _still_on():
		_end()
		return
	var say_s := float(cfg().get("say_s", 4.0))
	var id := str(event.get("id", ""))
	var key := ""
	match stolen.state:
		Stolen.State.BACK:
			key = "back"
			WorldState.credits += int(event.get("reward_cr", 100))
			WorldState.change_standing("locals", int(event.get("standing_back", 3)), id)
		Stolen.State.WRECKED:
			key = "wrecked"
		Stolen.State.GONE:
			key = "got_away"
		Stolen.State.KEPT:
			key = "kept"
			WorldState.change_standing("locals", int(event.get("standing_keep", -4)), id)
	if key == "":
		if who.arrived():
			who.stop()
			if _player() != null:
				who.face_point(_player().global_position)
		return
	var l := line(event, key)
	if l != "":
		who.say(l, say_s, key != "back")
		hud.say(_name(), l, say_s)
	ended.append([id, key])
	_give_back()
	_end()


## Where the pointer points: the runner while they run, then the goods, then the victim.
func mark_pos() -> Vector3:
	if stolen != null and is_instance_valid(stolen):
		return stolen.mark_pos()
	match phase:
		Phase.CHASE:
			return runner.global_position if runner != null and is_instance_valid(runner) else Vector3.INF
		Phase.RETURN, Phase.TALK:
			if chase != null and is_instance_valid(chase.drop):
				return chase.drop.global_position
			return who.global_position if _still_on() else Vector3.INF
	return Vector3.INF


func _chase_step() -> void:
	if not _still_on():
		_end()
		return
	who.face_point(_player().global_position if _player() != null else who.global_position)
	match chase.state:
		Thief.State.GONE:
			var l := line(event, "got_away")
			who.say(l, float(cfg().get("say_s", 4.0)))
			hud.say(_name(), l, float(cfg().get("say_s", 4.0)))
			ended.append([str(event.get("id", "")), "got_away"])
			_give_back()
			_end()
		Thief.State.DROPPED:
			Objective.street = { "text": line(event, "pointer_back") % _name() if "%s" in line(event, "pointer_back") else line(event, "pointer_back"),
				"target": "street:thief", "key": "street" }
			_go(Phase.RETURN)


## Do you have what was taken? (Picked up off the street, and still on you.)
func has_goods() -> bool:
	var gear = demo.get("gear")
	var pid := str(goods.get("pickup_id", ""))
	# Picked up: the pickup is off the street (a loose one is never marked taken).
	var picked: bool = chase != null and is_instance_valid(chase) and chase.drops > 0 and (not is_instance_valid(chase.drop) or chase.drop.is_queued_for_deletion())
	if gear == null or pid == "" or bool(goods.get("handed", false)) or not picked:
		return false
	if goods.has("credits"):
		return WorldState.credits >= int(goods.credits)
	return gear.inv().count(str(goods.item)) >= int(goods.get("count", 1))


## The goods are down: bring them to the victim (the card), or walk off with them.
func _return_step() -> void:
	var p := _player()
	if not _still_on() or p == null:
		_end()
		return
	var d := who.global_position.distance_to(p.global_position)
	var leave := float(event.get("keep_m", 90.0))
	if has_goods():
		if d <= float(cfg().get("talk_m", 2.4)) + 1.0:
			who.face_point(p.global_position)
			var said := line(event, "thanks_due")
			who.say(said, float(cfg().get("say_s", 4.0)))
			hud.say(_name(), said, float(cfg().get("say_s", 4.0)))
			_card()
			_go(Phase.TALK)
		elif d > leave:
			_choose_now("keep", true)
	elif d > leave or _t > float(event.get("return_s", 240.0)):
		ended.append([str(event.get("id", "")), "left"])
		_give_back()
		_end()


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
	if bool(ch.get("give_back", false)):
		if not has_goods():
			return false
		_hand_over()
	WorldState.credits += int(ch.get("reward_cr", 0))
	var shut_s := float(ch.get("shut_s", 0.0))
	if shut_s > 0.0 and life != null and is_instance_valid(life):
		life.shut(shut_s, line(event, "shut"))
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


## Choose from code, out of a talk (walking off with the goods is keeping them).
func _choose_now(id: String, walked_off: bool) -> void:
	_go(Phase.TALK)
	choose(id, walked_off)


## The goods back to the victim: out of your purse or your pack.
func _hand_over() -> void:
	var gear = demo.get("gear")
	goods["handed"] = true
	if goods.has("credits"):
		WorldState.credits -= int(goods.credits)
	elif gear != null:
		gear.inv().remove(str(goods.item), int(goods.get("count", 1)))
		gear.sync_gear()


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
	Objective.street = {}
	if chase != null and is_instance_valid(chase):
		if chase.state == Thief.State.RUN:
			chase._gone()            # (called off mid-chase: they are away)
		chase.queue_free()
	chase = null
	runner = null
	if stolen != null and is_instance_valid(stolen):
		stolen._give_car_back()
		stolen.queue_free()
	stolen = null
	if _still_on():
		who.remove_meta("street_event")
	event = {}
	who = null
	life = null
	last_end = clock
	_go(Phase.IDLE)
