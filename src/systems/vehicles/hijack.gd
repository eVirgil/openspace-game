extends Node
## Hijacking: on foot (or on your own speeder), within reach of a ship or speeder
## someone else is flying or riding, E hops you up onto it (`hop_s`, an arc over
## the line from you to its top, following it as it moves), then the one at the
## controls is thrown out (on their feet on the ground beside it, a little hurt)
## and you have it. Numbers and words: content/core/flow/hijack.json.
##
## Who can be taken:
##   - LAN (above all): another player in their ship (seated, on the ground or in
##     the air down here: NetLink's ship packet says so) or on their speeder
##     (NetLink's speeder packet). Their game owns it, so the hop ends with a word
##     to it (NetLink.hijack_take); it throws them out and answers with what it was
##     (ship id, look, where, speed, hull; a speeder's data and paint), and this
##     game builds that here and seats you (ShipPilot.seat_taken; a SpeederNode).
##     Everyone else sees their ship go and yours come, where it was. It stays
##     theirs: get out (or eject, or get off) and it is back in their game where
##     you left it, on the ground below; wreck it and it is wrecked there too.
##   - The Remnant interceptor, while it flies low enough to reach (coming down on
##     its pad, a jetpack's hop under it): its pilot is thrown clear and the ship is
##     stolen, as one taken off its pad (AtmoFighter.hijack).
##   - Issue #1101, on foot only: a scenery speeder, one of the skyway's traffic
##     (SkywayTraffic) or one parked on a quarter's street (QuarterLife). Its car
##     leaves the road (or its slot stays empty), a rideable speeder of the same
##     model and paint is under you where it was, doing its speed, and its driver
##     (made then: one of the planet's locals, by `scenery.drivers`) stands up
##     beside it, or for a parked one its owner comes out of the nearest door. By
##     their profile they fight you or cower, and they shout a line. The speeder
##     is stolen: yours (counted, saved) as SpeederPost.adopt keeps the gate
##     speeder, or a loose one when you own all you can.
## The town builds one (TownDemo.hijack); ShipPilot and SpeederNode leave E to it
## while it has something to take (claims_e).

const CFG_PATH := "res://content/core/flow/hijack.json"
const SHIP := "ship"
const SPEEDER := "speeder"
const SCENERY := "scenery"     ## issue #1101: a traffic or parked speeder nobody plays (it uses the speeder numbers)

static var _cfg: Dictionary = {}

var demo                       ## town_demo.gd
var target: Dictionary = {}    ## what E would take now: { kind, peer (0: the AI), node, label, dist }
var hops := 0                  ## hops started (traces, tests)
var takes := 0                 ## vehicles taken (traces, tests)
var thrown := 0                ## times you were thrown out of yours (traces, tests)
var drivers: Array = []        ## issue #1101: the locals thrown out of (or come out for) scenery speeders
var last_taken: SpeederNode    ## issue #1101: the speeder a scenery hijack last put you on
var _hop: Dictionary = {}      ## the hop under way: { kind, peer, node, from, t, waiting, left }
var _cool := 0.0
var _prompt: Label
var _taken_speeders: Dictionary = {}   ## peer id -> your SpeederNode they ride (hidden here)


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f := FileAccess.open(CFG_PATH, FileAccess.READ)
		var d = JSON.parse_string(f.get_as_text()) if f != null else null
		_cfg = d if d is Dictionary else {}
	return _cfg


static func n(key: String, fallback: float) -> float:
	return float(cfg().get(key, fallback))


static func label(key: String) -> String:
	return str(cfg().get("labels", {}).get(key, key))


static func fmt(key: String, args: Array) -> String:
	var line := label(key)
	return line % args if line.count("%s") == args.size() else line


func setup(town) -> void:
	demo = town
	name = "Hijack"


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	_prompt = Label.new()
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.position = Vector2(-300, -200)
	_prompt.size = Vector2(600, 28)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_prompt.add_theme_constant_override("outline_size", 4)
	_prompt.visible = false
	RetroUI.prompt(_prompt)
	layer.add_child(_prompt)


## E is ours this frame: there is something to take, or a hop is under way.
func claims_e() -> bool:
	return not target.is_empty() or not _hop.is_empty()


func hopping() -> bool:
	return not _hop.is_empty()


func _pilot():
	var p = demo.get("pilot") if demo != null else null
	return p if p != null and is_instance_valid(p) else null


func _player() -> CharacterBody3D:
	var p = demo.get("_player") if demo != null else null
	return p if p is CharacterBody3D and is_instance_valid(p) else null


func _link():
	return NetSession.link if NetSession.active() else null


# ------------------------------------------------------------------ frame

func _physics_process(dt: float) -> void:
	_cool -= dt
	if not _hop.is_empty():
		target = {}
		_prompt.visible = false
		_hop_step(dt)
		return
	target = find() if _cool <= 0.0 else {}
	_prompt.visible = not target.is_empty()
	if not target.is_empty():
		_prompt.text = fmt("prompt", [str(target.label)])
		if InputMap.has_action("interact") and Input.is_action_just_pressed("interact"):
			start(target)


## The nearest vehicle you could take now, or {}. You are on foot or riding your
## own speeder (not in a ship, not down, not mid-hop).
func find() -> Dictionary:
	var p := _player()
	var pilot = _pilot()
	if p == null or pilot == null or pilot.piloting or bool(p.get("is_downed")):
		return {}
	var on_speeder: bool = p.vehicle is SpeederNode and (p.vehicle as SpeederNode).riding
	if not on_speeder and (p.locked or p.piloting):
		return {}
	var me := p.global_position
	var best: Dictionary = {}
	var link = _link()
	if link != null:
		var now := Time.get_ticks_msec() / 1000.0
		var stale := NetSession.n("ship_stale_s", 2.0)
		for id in link.ship_bodies:
			var rs = link.ship_bodies[id]
			var s: Dictionary = link.ships.get(id, {})
			if rs == null or not is_instance_valid(rs) or not rs.is_visible_in_tree() \
					or not bool(s.get("seated", false)) or now - float(s.get("t", 0.0)) > stale:
				continue
			best = _closer(best, me, SHIP, int(id), rs, (rs as Node3D).global_position,
				fmt("ship_of", [str(rs.player_name)]))
		for id in link.ride_bodies:
			var rb = link.ride_bodies[id]
			var r: Dictionary = link.rides.get(id, {})
			if rb == null or not is_instance_valid(rb) or not rb.is_visible_in_tree() or now - float(r.get("t", 0.0)) > stale:
				continue
			best = _closer(best, me, SPEEDER, int(id), rb, (rb as Node3D).global_position,
				fmt("speeder_of", [str(rb.player_name)]))
	var foe = demo.get("interceptor")
	if foe != null and is_instance_valid(foe) and foe.has_method("can_hijack") and foe.can_hijack():
		best = _closer(best, me, SHIP, 0, foe, foe.position(), str(foe.cfg.get("label", "")))
	for s in scenery():
		# On foot only, but a street event's stolen speeder from your own too (issue #1105).
		if not on_speeder or s.has_meta("street_stolen"):
			var b := _closer(best, me, SPEEDER, 0, s, s.global_position, _scenery_label(s))
			if b != best:
				b.kind = SCENERY
				best = b
	return best


## Issue #1101: the scenery speeders built now (traffic near you, parked ones).
func scenery() -> Array:
	var out: Array = []
	var h = demo.get("heights") if demo != null else null
	if h == null or not is_instance_valid(h):
		return out
	var tr = h.traffic
	if tr != null and is_instance_valid(tr):
		for id in tr.nodes:
			if is_instance_valid(tr.nodes[id]):
				out.append(tr.nodes[id])
	for e in h.centres:
		var life = e.get("life")
		if life != null and is_instance_valid(life):
			for id in life.parked:
				if is_instance_valid(life.parked[id]):
					out.append(life.parked[id])
	return out


func _scenery_label(s: SpeederNode) -> String:
	return fmt("scenery_of", [str(s.cfg.get("label", label("speeder")))])


func _closer(best: Dictionary, me: Vector3, kind: String, peer: int, node: Node, at: Vector3, text: String) -> Dictionary:
	var u := _up(at)
	var rel := me - at
	var along := rel.dot(u)
	var flat := (rel - u * along).length()
	var reach := n(kind + "_reach_m", 6.0)
	if flat > reach or absf(along) > n(kind + "_rise_m", 4.0):
		return best
	if not best.is_empty() and float(best.dist) <= flat:
		return best
	return { "kind": kind, "peer": peer, "node": node, "label": text, "dist": flat }


func _up(at: Vector3) -> Vector3:
	var pilot = _pilot()
	return pilot.ground.up_at(at) if pilot != null and pilot.ground != null else Vector3.UP


## Where on vehicle `node` you land.
func _top(kind: String, node: Node) -> Vector3:
	var at: Vector3 = node.position() if node.has_method("can_hijack") else (node as Node3D).global_position
	return at + _up(at) * n(kind + "_top_m", 1.5)


# ------------------------------------------------------------------ the hop

## Hop onto `t` (find()'s): off your speeder first if you ride one.
func start(t: Dictionary) -> bool:
	var p := _player()
	if p == null or t.is_empty() or not _hop.is_empty():
		return false
	if p.vehicle is SpeederNode and (p.vehicle as SpeederNode).riding:
		(p.vehicle as SpeederNode).dismount()
	_hop = { "kind": str(t.kind), "peer": int(t.peer), "node": t.node, "from": p.global_position,
		"t": 0.0, "waiting": false, "left": n("wait_s", 2.0) }
	p.locked = true
	p.velocity = Vector3.ZERO
	p.process_mode = Node.PROCESS_MODE_DISABLED
	_collide(p, false)
	hops += 1
	var link = _link()
	if int(t.peer) != 0 and link != null:
		link.hijack_warn.rpc_id(int(t.peer), str(t.kind))
	return true


func _hop_step(dt: float) -> void:
	var p := _player()
	var node = _hop.node
	if p == null or node == null or not is_instance_valid(node) or not _still_there():
		_slip()
		return
	var kind := str(_hop.kind)
	var top := _top(kind, node)
	_hop.t = float(_hop.t) + dt
	var f := clampf(float(_hop.t) / maxf(0.05, n("hop_s", 1.0)), 0.0, 1.0)
	var from: Vector3 = _hop.from
	var at := from.lerp(top, smoothstep(0.0, 1.0, f)) + _up(top) * sin(PI * f) * n("hop_arc_m", 1.8)
	p.global_position = at
	if f < 1.0:
		return
	if kind == SCENERY:
		_take_scenery(node)
		return
	if int(_hop.peer) == 0:
		_take_ai(node)
		return
	if not bool(_hop.waiting):
		_hop.waiting = true
		var link = _link()
		if link == null:
			_slip()
			return
		link.hijack_take.rpc_id(int(_hop.peer), kind)
	_hop.left = float(_hop.left) - dt
	if float(_hop.left) <= 0.0:
		_slip()


## The vehicle hopped at is still taken by someone (they did not get out, or go).
func _still_there() -> bool:
	var peer := int(_hop.peer)
	if str(_hop.kind) == SCENERY:
		return true                     # nobody aboard to drive off: it is there while it exists
	if peer == 0:
		return bool(_hop.node.can_hijack()) or bool(_hop.waiting)
	var link = _link()
	if link == null or not link.roster.has(peer):
		return false
	if bool(_hop.waiting):
		return true                     # their answer decides now
	if str(_hop.kind) == SHIP:
		return bool(link.ships.get(peer, {}).get("seated", false))
	return link.rides.has(peer)


## Back on your feet (falling from where you are), the hop over.
func _release() -> void:
	var p := _player()
	_hop = {}
	_cool = n("cooldown_s", 1.0)
	if p == null:
		return
	p.locked = false
	p.process_mode = Node.PROCESS_MODE_INHERIT
	_collide(p, true)
	p.velocity = Vector3.ZERO
	if p.get("controller") != null:
		p.controller.velocity = Vector3.ZERO
		p.controller.body_pos = p.global_position


func _slip() -> void:
	_release()
	_toast(label("slipped"))


func _collide(p: Node, on: bool) -> void:
	for ch in p.get_children():
		if ch is CollisionShape3D:
			ch.set_deferred("disabled", not on)


func _take_ai(foe) -> void:
	_release()
	if foe.hijack():
		takes += 1
		_pilot().hud.toast(fmt("ai_thrown", [str(foe.cfg.get("label", ""))]), 4.0)


# ------------------------------------------------------------------ scenery (issue #1101)

## On top of scenery speeder `s`: it leaves the traffic (or its street), a
## rideable one of the same model and paint is under you doing its speed, its
## driver or owner is out, and it is stolen.
func _take_scenery(s: SpeederNode) -> void:
	_release()
	var pilot = _pilot()
	var p := _player()
	if pilot == null or p == null or not is_instance_valid(s):
		return
	var xf := s.global_transform
	var speed: float = s.model.speed if s.model != null else 0.0
	var mc: Dictionary = s.cfg
	var paint := s.paint
	var fwd := -xf.basis.z
	var up := _up(xf.origin)
	fwd = (fwd - up * fwd.dot(up)).normalized()
	var right := fwd.cross(up).normalized()
	# Off the road, or out of its slot; who comes for it, from where.
	var from := xf.origin - right * 2.4
	var driven := s.has_meta("traffic")
	var h = demo.get("heights")
	if driven:
		if h != null and h.traffic != null:
			h.traffic.take(int(s.get_meta("traffic")))
		else:
			s.queue_free()
	else:
		var life = s.get_parent()
		from = life.take(s) if life != null and life.has_method("take") else xf.origin - right * 6.0
	var r := SpeederNode.new()
	r.setup(demo, pilot.ground, mc, true, paint)
	demo.add_child(r)
	r.name = "Hijacked_%d" % takes
	r.place(xf.origin - up * 0.6, atan2(-fwd.x, -fwd.z))
	r.model.speed = speed
	p.global_position = r.model.position
	if not r.mount():
		r.queue_free()
		return
	takes += 1
	last_taken = r
	# Issue #1105: a street event's stolen speeder, taken back: not a theft (yet).
	var street = h.street if h != null and h.get("street") != null else null
	var back: bool = street != null and s.has_meta("street_stolen")
	if not back:
		_mark_stolen(r)
	var g := _driver(from, xf.origin, driven)
	if back:
		street.on_retaken(r, g)
	elif h != null and h.get("heat") != null:
		h.heat.on_theft(r, xf.origin)    # issue #1102: seen, and the city's guards come after you
	_toast(fmt("took", [_scenery_label(r)]))
	if g != null:
		var lines: Array = (cfg().get("scenery", {}) as Dictionary).get("shouts", [])
		if not lines.is_empty():
			_toast(fmt("shout", [g.display_name, str(lines[takes % lines.size()])]), 3.0)


## Stolen, not bought: yours if there is room in your row (counted against what
## you may own, saved), else a loose one (not saved), as the gate speeder.
func _mark_stolen(r: SpeederNode) -> void:
	r.set_meta("stolen", true)
	var post = demo.get("speeder_post")
	var fit := SpeederUpgrades.new_fit(r.paint, str(r.cfg.get("id", "speeder")))
	fit["stolen"] = true
	if post != null and is_instance_valid(post) and post.adopt(r, fit):
		r.set_meta("adopted", true)
	else:
		r.set_meta("loose", true)


## The one at the controls (or its owner, out of a door at `at`): one of the
## planet's locals by `scenery.drivers`, pushed clear of `from` if they were
## aboard, then by their profile fighting you or cowering.
func _driver(at: Vector3, from: Vector3, aboard: bool) -> NpcBody:
	var sc: Dictionary = cfg().get("scenery", {})
	var pool: Array = sc.get("drivers", [])
	if pool.is_empty() or not demo.has_method("make_soldier"):
		return null
	var weight := 0.0
	for d in pool:
		weight += float(d.get("weight", 1.0))
	var pick := fposmod(float(takes) * 0.618, 1.0) * weight
	var soldier := str(pool[0].soldier)
	for d in pool:
		pick -= float(d.get("weight", 1.0))
		if pick <= 0.0:
			soldier = str(d.soldier)
			break
	var face := from - at
	var post := "hijacked_driver_%d" % takes
	var g: NpcBody = demo.make_soldier(soldier, at, atan2(face.x, face.z), post, "npc:" + post)
	if g == null:
		return null
	g.set_meta("hijacked_driver", true)
	drivers.append(g)
	if aboard:
		_shove(g, from)
	if bool(demo.get("npc_brains")):
		var folk = demo.make_townsfolk("HijackedFolk_%d" % takes, [g], str(sc.get("place", "")))
		folk.provoke()               # their alarm: armed, they fight; unarmed, they cower
	return g


# ------------------------------------------------------------------ LAN: the hijacker's side

## Their game answered: `st` is what you took ({} = they got away first).
func on_answer(peer: int, kind: String, st: Dictionary) -> void:
	var mine := not _hop.is_empty() and int(_hop.peer) == peer and str(_hop.kind) == kind
	if st.is_empty():
		if mine:
			_slip()
		return
	if not mine:
		_send_back(peer, kind, st.get("xf", Transform3D.IDENTITY), false)   # too late: theirs again
		return
	_release()
	var link0 = _link()
	if link0 != null and int(st.get("owner", 0)) == link0.my_id():
		on_back(peer, kind, st.get("xf", Transform3D.IDENTITY), false)   # issue #551: your own, taken back
		takes += 1
		return
	var ok := _seat_ship(peer, st) if kind == SHIP else _seat_speeder(peer, st)
	if not ok:
		_send_back(peer, kind, st.get("xf", Transform3D.IDENTITY), false)
		return
	takes += 1
	var link = _link()
	var who := str(link.roster.get(peer, {}).get("name", "")) if link != null else ""
	_toast(fmt("took", [fmt(kind + "_of", [who])]))


func _seat_ship(peer: int, st: Dictionary) -> bool:
	var pilot = _pilot()
	if pilot == null:
		return false
	if not pilot.hijack_let_go.is_connected(_on_ship_let_go):
		pilot.hijack_let_go.connect(_on_ship_let_go)
	return pilot.seat_taken(st, _owner(peer, st)) >= 0


## Issue #551: whose it is: the owner it came with (taken from someone who had
## taken it), else the one you took it from.
static func _owner(peer: int, st: Dictionary) -> int:
	var o := int(st.get("owner", 0))
	return o if o != 0 else peer


func _on_ship_let_go(peer: int, xf: Transform3D, wrecked: bool) -> void:
	_send_back(peer, SHIP, xf, wrecked)


func _seat_speeder(peer: int, st: Dictionary) -> bool:
	var pilot = _pilot()
	var p := _player()
	var c = st.get("cfg", {})
	if pilot == null or p == null or not (c is Dictionary) or (c as Dictionary).is_empty():
		return false
	var xf: Transform3D = st.get("xf", Transform3D.IDENTITY)
	var s := SpeederNode.new()
	s.setup(demo, pilot.ground, c, true, str(st.get("paint", "")))
	s.set_meta("hijacked_from", _owner(peer, st))
	demo.add_child(s)
	s.place(xf.origin, float(st.get("yaw", 0.0)))
	s.model.speed = float(st.get("speed", 0.0))
	p.global_position = s.model.position
	if not s.mount():
		s.queue_free()
		return false
	s.dismounted.connect(func(): _speeder_let_go(s))
	return true


## Off their speeder (or it burst under you): back to them where it is.
func _speeder_let_go(s: SpeederNode) -> void:
	if s.has_meta("given_back") or s.has_meta("hijacked_by"):
		return                          # issue #551: thrown off it by someone else: it goes on to them
	s.set_meta("given_back", true)
	var peer := int(s.get_meta("hijacked_from", 0))
	var wrecked := not s.model.alive()
	_send_back(peer, SPEEDER, s.model.transform(), wrecked)
	var link = _link()
	if link != null:
		link.vehicle_gone.rpc(SPEEDER)
	if not wrecked:
		s.queue_free.call_deferred()


func _send_back(peer: int, kind: String, xf: Transform3D, wrecked: bool) -> void:
	var link = _link()
	if link != null and link.roster.has(peer) and peer != link.my_id():
		link.hijack_back.rpc_id(peer, kind, xf, wrecked)


# ------------------------------------------------------------------ LAN: the victim's side

## Player `peer` is hopping onto yours.
func on_warn(peer: int, kind: String) -> void:
	var link = _link()
	var who := str(link.roster.get(peer, {}).get("name", "")) if link != null else ""
	_toast(fmt("climbing", [who, label(kind)]), 2.0)


## Player `peer` is on top of yours: if you still sit in it, you are thrown out and
## it is theirs. Returns what it was for their game ({} = nothing to take).
func on_take(peer: int, kind: String) -> Dictionary:
	var p := _player()
	var pilot = _pilot()
	if p == null or pilot == null:
		return {}
	var st: Dictionary = {}
	var at := p.global_position
	if kind == SHIP:
		st = pilot.thrown_out(peer)
		if not st.is_empty():
			at = (st.xf as Transform3D).origin
	elif kind == SPEEDER and p.vehicle is SpeederNode and (p.vehicle as SpeederNode).can_be_hijacked():
		var s := p.vehicle as SpeederNode
		at = s.model.position
		st = s.thrown_out(peer)
		if st.has("owner"):
			s.queue_free.call_deferred()     # issue #551: theirs, not yours: nothing here waits for it
		elif not st.is_empty():
			_taken_speeders[peer] = s
	if st.is_empty():
		return {}
	if st.has("owner"):
		_pass_on(int(st.owner), kind, peer)
	thrown += 1
	_shove(p, at)
	var link = _link()
	var who := str(link.roster.get(peer, {}).get("name", "")) if link != null else ""
	_toast(fmt("thrown_out", [who, label(kind)]))
	return st


## Thrown clear: a little hurt, pushed away from the vehicle.
func _shove(p: CharacterBody3D, from: Vector3) -> void:
	var u := _up(p.global_position)
	var away := p.global_position - from
	away -= u * away.dot(u)
	away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
	p.last_hit_from = from
	p.apply_damage(n("victim_damage", 6.0))
	if p.has_method("launch"):
		p.launch(u * n("victim_kick", 3.0), away * n("victim_push", 6.0), n("victim_push_fade", 10.0))


## Player `peer` let yours go at `xf` (or wrecked it).
func on_back(peer: int, kind: String, xf: Transform3D, wrecked: bool) -> void:
	var back := false
	if kind == SHIP:
		var pilot = _pilot()
		back = pilot != null and pilot.hijack_returned(peer, xf, wrecked)
	else:
		var s = _taken_speeders.get(peer, null)
		_taken_speeders.erase(peer)
		if s != null and is_instance_valid(s):
			s.hijack_returned(xf, wrecked)
			back = true
	if not back:
		return
	var link = _link()
	var who := str(link.roster.get(peer, {}).get("name", "")) if link != null else ""
	_toast(fmt("wrecked", [who, label(kind)]) if wrecked else fmt("given_back", [label(kind), who]))


## Issue #551: the one you had taken from `owner` was taken from you by `to`: tell
## the owner's game, so `to` is the one who gives it back.
func _pass_on(owner: int, kind: String, to: int) -> void:
	var link = _link()
	if link != null and owner != to and link.roster.has(owner) and owner != link.my_id():
		link.hijack_moved.rpc_id(owner, kind, to)


## Issue #551: player `peer`, who had yours, lost it to player `to`: it is `to`'s
## to give back now (or back where it was, if `to` is gone already).
func on_moved(peer: int, kind: String, to: int) -> void:
	var link = _link()
	var here: bool = link != null and link.roster.has(to)
	if kind == SHIP:
		var pilot = _pilot()
		if pilot != null and pilot.hijack_passed(peer, to) and not here:
			on_left(to)
		return
	var s = _taken_speeders.get(peer, null)
	_taken_speeders.erase(peer)
	if s == null or not is_instance_valid(s):
		return
	s.set_meta("hijacked_by", to)
	_taken_speeders[to] = s
	if not here:
		on_left(to)


## Player `peer` left the game holding yours: it is back where they took it.
func on_left(peer: int) -> void:
	var pilot = _pilot()
	if pilot != null:
		pilot.hijack_returned(peer, Transform3D(Basis.IDENTITY, Vector3.INF), false)
	var s = _taken_speeders.get(peer, null)
	_taken_speeders.erase(peer)
	if s != null and is_instance_valid(s):
		s.hijack_returned(s.model.transform(), false)


func _toast(text: String, secs := 4.0) -> void:
	var pilot = _pilot()
	if text == "" or pilot == null:
		return
	if pilot.piloting:
		pilot.hud.toast(text, secs)
	else:
		pilot._foot_toast(text)
