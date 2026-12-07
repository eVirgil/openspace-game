extends Node3D
## Issue #1107: a Remnant checkpoint at the foot of one of the Red Heights
## skyway's ramps (the planet's `skyway_checkpoint`), some visits and not others.
## Heights makes one with the skyway's traffic; it rolls whether it stands today
## and at which ramp (roll), and if it does:
##   the place    a barrier across the lane coming down, a booth, an officer and
##                two troopers (a garrison of their own, so shooting them is what
##                shooting Remnant troopers always is), a parked Remnant speeder
##   traffic      every car coming down stops at the barrier for a few seconds
##                and is waved on (TrafficSim.add_stop): a short queue
##   you          coming down within `halt_m` the officer halts you; stop near the
##                barrier and the talk opens (his card, like the general's pit
##                meeting): let_go, or search (WorldState.search_player). With AI
##                characters off it is his written lines, the topic menu and the
##                insult count, and the game gives the verdict
##   running it   cross the barrier on the way down without being waved on and
##                the troopers fire and their speeder comes after you, a driver
##                and a gunner, until you lose them. One chase a visit.
## The other two ramps are open: going round is a fair answer. Off in a LAN game.

const Routes := preload("res://src/systems/world/skyway_routes.gd")

enum State { IDLE, HALTED, TALK, CLEARED, RUN }

## Tests: "" rolls as the data says, "off" never stands, a ramp id always stands there.
static var force := ""

var demo
var ground: WorldGround
var cfg: Dictionary = {}
var ramp_id := ""                ## where it stands this visit ("": nowhere)
var xf := Transform3D()          ## the barrier: origin on the ramp's line, -Z down the ramp (the way it stops), Y up
var lane := Vector3.ZERO         ## the middle of the lane coming down, at the barrier
var tracks_stopped := 0          ## traffic lines that stop at it
var officer: Node3D
var troopers: Array = []
var parked: Node3D               ## the Remnant speeder (SpeederNode), parked
var garrison                     ## its people's Garrison
var state := State.IDLE
var halts := 0
var talks := 0
var searches := 0
var runs := 0
var host                         ## ConversationHost (the bar's), null without one
var spot                         ## the officer's TalkSpot
var verdict := ""
var chaser: Node3D               ## the speeder after you (SpeederNode)
var crew: Array = []

var _side := 0.0                 ## where you were last, along the ramp from the barrier (+: past it)
var _lines := 0
var _insults := 0
var _insults_seen := 0
var _was_talking := false
var _far_t := 0.0
var _closed := false


## Which ramp it stands at this visit, from `chance` and `ramps` ("" for none):
## `r1` rolls whether, `r2` which (each 0..1).
static func roll(c: Dictionary, r1: float, r2: float) -> String:
	var ramps: Array = c.get("ramps", [])
	if c.is_empty() or ramps.is_empty() or force == "off":
		return ""
	if force != "":
		return force if ramps.has(force) else ""
	if r1 >= float(c.get("chance", 0.0)):
		return ""
	return str(ramps[mini(int(r2 * ramps.size()), ramps.size() - 1)])


## `sky`: Heights.skyway_of's; `traffic`: the skyway's SkywayTraffic (or null).
func setup(town_demo, world_ground: WorldGround, sky: Dictionary, checkpoint_cfg: Dictionary, traffic = null) -> void:
	demo = town_demo
	ground = world_ground
	cfg = checkpoint_cfg
	name = "RampCheckpoint"
	if NetSession.active():
		return
	ramp_id = roll(cfg, randf(), randf())
	if ramp_id == "" or not place_at(sky, ramp_id):
		ramp_id = ""
		return
	var sim = traffic.sim if traffic != null else null
	if sim != null:
		tracks_stopped = sim.add_stop(xf.origin, float(cfg.get("stop_r_m", 9.0)), -xf.basis.z, cfg.get("hold_s", [3.0, 5.0]))
		lane = _lane_of(traffic)
	if is_inside_tree():
		build()


## The barrier's frame at ramp `id`'s foot (`at_m` back up it). False: no such ramp.
func place_at(sky: Dictionary, id: String) -> bool:
	for r in sky.get("ramps", []):
		if str(r.id) != id:
			continue
		var path: PackedVector3Array = r.path
		var foot := clampi(int(r.get("foot", path.size() - 1)), 1, path.size() - 2)
		# Back up the ramp from its foot, `at_m`.
		var k := foot
		var back := float(cfg.get("at_m", 3.0))
		while k > 1 and back > 0.0:
			back -= path[k].distance_to(path[k - 1])
			k -= 1
		var at := path[k]
		var down := (path[k + 1] - path[k]).normalized()
		var up: Vector3 = ground.up_at(at) if ground != null else Vector3.UP
		down = (down - up * down.dot(up)).normalized()
		var right := down.cross(up).normalized()
		xf = Transform3D(Basis(right, up, -down), at)
		lane = at
		return true
	return false


## The lane the traffic comes down, where it stops (else the ramp's line).
func _lane_of(traffic) -> Vector3:
	var best := xf.origin
	var bd := INF
	for ti in traffic.sim.stop_s:
		var tr: Dictionary = traffic.tracks[ti]
		var p: Vector3 = (tr.pts as PackedVector3Array)[int(float(traffic.sim.stop_s[ti]) / float(tr.step)) % int(tr.n)]
		var d := p.distance_to(xf.origin)
		if d < bd:
			bd = d
			best = p
	return best


func _ready() -> void:
	if ramp_id != "" and get_child_count() == 0:
		build()


# ------------------------------------------------------------------ the place

## The barrier, its booth, the officer and his troopers, the speeder.
func build() -> void:
	if ramp_id == "" or get_child_count() > 0:
		return
	var off := (lane - xf.origin).dot(xf.basis.x)
	var w := 3.4                                   # the lane's width
	var side := 1.0 if off >= 0.0 else -1.0        # the lane's outer side
	var red := _mat(Color(0.62, 0.12, 0.1))
	var white := _mat(Color(0.86, 0.84, 0.8))
	var grey := _mat(Color(0.3, 0.31, 0.33))
	# The boom across the lane, striped (three slabs), on a post at its outer end.
	for i in 3:
		var seg := w / 3.0
		_box(Vector3(seg - 0.02, 0.14, 0.14), Vector3(off - w * 0.5 + seg * (float(i) + 0.5), 1.0, 0.0), red if i % 2 == 0 else white)
	_box(Vector3(0.3, 1.2, 0.3), Vector3(off + side * (w * 0.5 + 0.25), 0.6, 0.0), grey)
	# The booth beside it, off the road.
	_box(Vector3(1.8, 2.4, 1.8), Vector3(off + side * (w * 0.5 + 2.2), 1.2, 1.6), grey)
	_box(Vector3(1.9, 0.12, 1.9), Vector3(off + side * (w * 0.5 + 2.2), 2.46, 1.6), red)
	# People: the officer by the boom on the lane's outer side, a trooper either side.
	var face := xf.basis.z                          # they face the traffic coming down
	var yaw := atan2(face.x, face.z)
	if demo != null and demo.has_method("make_soldier"):
		officer = demo.make_soldier(str(cfg.get("officer", "checkpoint_officer")), _on_ground(Vector3(off + side * (w * 0.5 + 0.9), 0.0, 1.2)),
			yaw, "skyway_checkpoint/officer", "npc:skyway_checkpoint/officer")
		var spots := [Vector3(off + side * (w * 0.5 + 1.2), 0.0, 4.5), Vector3(off - side * (w * 0.5 + 1.4), 0.0, 2.0)]
		var ids: Array = cfg.get("troopers", ["outpost_trooper", "outpost_trooper"])
		for i in mini(ids.size(), spots.size()):
			var g = demo.make_soldier(str(ids[i]), _on_ground(spots[i]), yaw, "skyway_checkpoint/%d" % i, "npc:skyway_checkpoint/%d" % i)
			if g != null:
				troopers.append(g)
		var members: Array = troopers.duplicate()
		if officer != null:
			members.append(officer)
		if not members.is_empty() and demo.has_method("_make_garrison"):
			garrison = demo._make_garrison("Garrison_skyway_checkpoint", members, false, xf.origin, true, [])
			garrison.place = "the skyway checkpoint"
		# The speeder, nose down the ramp, behind the booth.
		var sp := SpeederNode.new()
		sp.setup(demo, ground, {}, true, str(cfg.get("paint", "remnant")))
		add_child(sp)
		var at := _on_ground(Vector3(off + side * (w * 0.5 + 2.4), 0.0, 6.0))
		var down := -xf.basis.z
		sp.place(at, atan2(-down.x, -down.z))
		parked = sp


func _on_ground(local: Vector3) -> Vector3:
	var p := xf * local
	if ground != null:
		p = ground.surface_below(p + xf.basis.y * 4.0)
	return p


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m


func _box(size: Vector3, local: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	add_child(mi)
	mi.global_transform = Transform3D(xf.basis, xf * local)


# ------------------------------------------------------------------ you

func _physics_process(dt: float) -> void:
	if ramp_id == "" or demo == null:
		return
	var p = demo.get("_player")
	if not (p is Node3D) or not is_instance_valid(p):
		return
	var riding: bool = bool(p.get("piloting")) and p.get("vehicle") is SpeederNode
	var at: Vector3 = (p.get("vehicle") as SpeederNode).model.position if riding else (p as Node3D).global_position
	var vel: Vector3 = (p.get("vehicle") as SpeederNode).threat_velocity() if riding else ((p as CharacterBody3D).velocity if p is CharacterBody3D else Vector3.ZERO)
	step_player(dt, at, vel)
	if host == null and demo.get("bar") != null:
		attach_host(demo.bar)
	if host != null and spot != null:
		_watch_talk()
	if chaser != null:
		_tick_chase(dt, p, riding, at, vel)


## You, at `at` going `vel`: halted, talked to, waved on, or running it.
func step_player(_dt: float, at: Vector3, vel: Vector3) -> void:
	var rel := at - xf.origin
	var along := rel.dot(-xf.basis.z)              # +: past the barrier, down the ramp
	var across := absf((at - lane).dot(xf.basis.x))
	var dist := rel.length()
	var was := _side
	_side = along
	if absf(rel.dot(xf.basis.y)) > 4.0 and state != State.TALK:
		return                                     # on the ramp's spiral over it, or under the deck: not at it
	if state == State.CLEARED or state == State.RUN:
		if dist > float(cfg.get("clear_m", 220.0)):
			state = State.IDLE                     # a stranger again
			verdict = ""
		return
	if state == State.TALK:
		if along > 1.5 and across < 4.0:
			run_it()                               # drove off mid-talk, through the barrier
		return
	# Coming down towards it.
	if along < 0.0 and dist < float(cfg.get("halt_m", 34.0)) and across < 6.0 and state == State.IDLE:
		state = State.HALTED
		halts += 1
		_toast(_line("halt"))
	if state == State.HALTED:
		if along < 0.5 and dist < float(cfg.get("talk_m", 10.0)) and vel.length() < float(cfg.get("stop_ms", 1.6)):
			open_talk()
		elif along > 0.5 and was <= 0.5 and across < 4.0:
			run_it()
		elif dist > float(cfg.get("halt_m", 34.0)) * 1.6:
			state = State.IDLE                     # went back up: no harm done
	elif state == State.IDLE and along > 0.5 and was <= 0.5 and was > -8.0 and across < 4.0:
		run_it()                                   # straight through, never stopped


## The talk at the barrier: his card, and he decides.
func open_talk() -> void:
	state = State.TALK
	talks += 1
	_lines = 0
	_insults = 0
	verdict = ""
	if host == null or spot == null:
		return                                     # (no host: headless) decide() ends it
	var tc: Dictionary = cfg.get("talk", {})
	spot.hold_line = _line("hold")
	spot.near_voice = true
	spot.brain.builder.extra_actions = ["let_go", "search"]
	_insults_seen = spot.brain.insults
	if not host.is_talking():
		host.start_talk(spot)
	spot.radius = float(tc.get("reach", 4.0))


func attach_host(h) -> void:
	if h == null or host == h or officer == null:
		return
	host = h
	var tc: Dictionary = cfg.get("talk", {})
	var brain := NpcBrain.new(null, str(tc.get("card", "res://content/core/npcs/checkpoint_officer_card.json")))
	spot = TalkSpot.new(brain, officer, officer.global_position)
	spot.manual = true
	spot.radius = float(tc.get("reach", 4.0))
	spot.face_height = 1.65
	spot.available = func(): return state == State.TALK and officer != null and is_instance_valid(officer) and not officer.dead
	brain.verdict.connect(func(kind: String) -> void: decide(kind))
	host.add_spot(spot)
	brain.line_done.connect(_on_line)


## His line: end_conversation is letting you go; after enough lines with no
## verdict the game gives his (a search).
func _on_line(turn: Dictionary) -> void:
	if state != State.TALK:
		return
	if (turn.get("applied", []) as Array).has("end_conversation"):
		decide("let_go")
		return
	_lines += 1
	var tc: Dictionary = cfg.get("talk", {})
	var offline: bool = host != null and host.llm != null and not host.llm.ai_on()
	if _lines >= int(tc.get("turns_offline" if offline else "turns", 4)):
		decide(str(tc.get("default", "search")))


## Each insult costs standing; too many and he searches you.
func _watch_talk() -> void:
	var talking: bool = host.is_talking() and host.active == spot
	if talking and state == State.TALK:
		while _insults_seen < spot.brain.insults:
			_insults_seen += 1
			WorldState.change_standing("imperial_remnant", int(cfg.get("standing", {}).get("insult", -3)), "Someone mouthed off at a Remnant checkpoint.")
			_insults += 1
			if _insults >= int(cfg.get("talk", {}).get("search_after", 2)):
				decide("search")
	elif _was_talking and state == State.TALK:
		decide(str(cfg.get("talk", {}).get("default", "search")))   # it closed with no verdict: the game gives one
	_was_talking = talking


## His verdict: wave you on, or search you. Either way you may drive on.
func decide(kind: String) -> bool:
	if state != State.TALK or not kind in ["let_go", "search"]:
		return false
	verdict = kind
	state = State.CLEARED
	var st: Dictionary = cfg.get("standing", {})
	var said := _line("let_go")
	if kind == "search":
		searches += 1
		var took := WorldState.search_player()
		WorldState.change_standing("imperial_remnant", int(st.get("search_found" if not took.is_empty() else "search_clean", 0)),
			"The Remnant searched a driver at the skyway checkpoint.")
		said = _line("search_took") % ", ".join(PackedStringArray(took)) if not took.is_empty() else _line("search_clean")
	else:
		WorldState.change_standing("imperial_remnant", int(st.get("let_go", 0)))
	_toast(said)
	if spot != null:
		spot.hold_line = ""
		spot.near_voice = false
		spot.brain.builder.extra_actions = []
		if host != null and host.is_talking() and host.active == spot:
			host.panel.post_notice(said)
			var t := get_tree().create_timer(float(cfg.get("talk", {}).get("end_delay", 2.5))) if is_inside_tree() else null
			if t != null:
				t.timeout.connect(func() -> void: if host.is_talking() and host.active == spot: host.end_talk())
	return true


# ------------------------------------------------------------------ running it

## Through the barrier without being waved on: the troopers fire and, once a
## visit, the speeder comes after you.
func run_it() -> void:
	if state == State.RUN:
		return
	var first := runs == 0
	state = State.RUN
	runs += 1
	if spot != null:
		spot.hold_line = ""
		if host != null and host.is_talking() and host.active == spot:
			host.end_talk()
	_toast(_line("run"))
	if garrison != null and is_instance_valid(garrison):
		garrison._raise("checkpoint_run")
	if first:
		_start_chase()


func _start_chase() -> void:
	if demo == null or not demo.has_method("make_soldier"):
		return
	var sp: SpeederNode = parked if parked != null and is_instance_valid(parked) and not parked.riding else null
	if sp == null:
		return                                     # (you took it)
	var ids: Array = cfg.get("chase", {}).get("crew", ["gate_guard", "gate_guard"])
	var seats := ["driver", "rider"]
	for i in mini(ids.size(), 2):
		var g: NpcBody = demo.make_soldier(str(ids[i]), sp.model.position, 0.0, "skyway_checkpoint/chase_%d" % i, "npc:skyway_checkpoint/chase#%d" % i)
		if g == null:
			continue
		sp.seat_npc(g, seats[i])
		crew.append(g)
		if garrison != null and is_instance_valid(garrison):
			garrison.add_member(g)
	if not sp.npc_driven():
		return
	var skill := str(cfg.get("chase", {}).get("skill", "chaser"))
	sp.brain = SpeederBrain.new(sp.model, skill, 1107)
	sp.aim_error_deg = SpeederBrain.skill_block(skill).get("aim_error_deg", 6.0)
	sp.brain.route = sp.nav_route
	sp.brain.pursue()
	chaser = sp
	parked = null
	_far_t = 0.0
	_closed = false


func _tick_chase(dt: float, p, riding: bool, at: Vector3, vel: Vector3) -> void:
	var sp := chaser as SpeederNode
	if sp == null or not is_instance_valid(sp) or not sp.npc_driven() or sp.brain == null:
		chaser = null
		return
	sp.brain.target_pos = at
	sp.brain.target_vel = vel
	if not riding:
		# Off on foot: they pull up near you and fight on foot.
		sp.brain.shoot_at = Vector3.INF
		sp.brain.park(sp.pull_up_spot(at, 18.0), sp.model.yaw)
		sp.step_off()
		chaser = null
		return
	var d := sp.model.position.distance_to(at)
	var escape := float(cfg.get("chase", {}).get("escape_m", 320.0))
	if d <= escape:
		_closed = true
		_far_t = 0.0
	elif _closed:
		_far_t += dt
		if _far_t >= float(cfg.get("chase", {}).get("give_up_s", 6.0)):
			sp.brain.shoot_at = Vector3.INF
			sp.brain.flee()
			_toast(_line("lost_them"))
			chaser = null


func _line(key: String) -> String:
	return str((cfg.get("lines", {}) as Dictionary).get(key, ""))


func _toast(text: String) -> void:
	var g = demo.get("gear") if demo != null else null
	if text != "" and g != null and g.get("hud") != null:
		g.hud.toast(text, 4.0)
