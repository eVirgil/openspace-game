class_name BossFight
extends Node
## Issue #902: a boss fight in phases, on a cruiser's bridge. The boss is the
## cruiser's general when its soldier profile has a "phases" block (the red
## cruiser's warlord, content/core/soldiers/red_warlord.json); the bridge's own
## parts (its doors, shutters, shield banks, cover and where a wave comes from)
## are the cruiser's "boss" block (content/core/cruiser/red_cruiser.json), in the
## cruiser's frame. Any boss after this one is those two blocks in data.
##
## - Step well onto the bridge and the fight starts: the great door seals behind
##   you and the boss's health bar shows (GearHud.set_boss).
## - Each phase starts once the boss's health falls to its "at" (a fraction of
##   hp), in order: "doors": "open" opens the door, "wave" sends troopers in from
##   behind it (the cruiser's "wave_from"), "shutters" drops the blast shutters
##   over the great window, "lights": "lockdown" turns the bridge's lights red,
##   "shield" raises a shield nothing gets through (NpcBody.guard_hit) until both
##   shield banks are held for "hold_s" ([E], as at an outpost console); it then
##   stays down "down_s" seconds and comes back if the boss still stands. While
##   it is up glowing wires run along the floor from his shield to each bank (the
##   cruiser's "wires"; a cut bank's goes dark), and the objective pointer leads
##   to the nearest bank still to cut (Objective.boss).
## - A "wave" comes from the cruiser's "wave_from" (the top landing behind the
##   door), or the cruiser's list its "from" names ("wave_below": two landings
##   down the ramp shaft, so it climbs up behind you), with "droids" Remnant droids
##   (the cruiser's "droid_wave": up its "climb", then round its "loop") and a
##   "toast" (a cruiser line) to warn you.
## - The boss moves between the bridge's cover spots every "cover_every_s" (its
##   brain's hold point), shouts "say" as a phase starts and "lines" between.
## - Downed aboard: you wake by your ship in the bay (Garrison.wake_at), and the
##   fight goes back to the start: the boss whole and at his post, the door open,
##   the shutters up, the wave's living troopers gone. Those you killed stay dead.
## - The boss dead: everything opens up and the cruiser pays the boss's "purse"
##   on top of its reward (RemnantCruiser._on_general_died calls finish()).
##
## step() is the whole rule with no input or scene (the tests drive it); _process
## reads the player and the HUD each frame and calls it.

const WIRE_MAX := 16                 ## segments in one wire (with its bank's frame)

var cruiser                          ## RemnantCruiser
var warlord: NpcBody
var cfg: Dictionary = {}             ## the cruiser's "boss" block
var bcfg: Dictionary = {}            ## the profile's "boss" block
var phases: Array = []               ## the profile's "phases"
var phase := -1                      ## the phase on (-1: not started)
var started := false
var done := false
var shield := false
var shield_left := 0.0               ## seconds before a dropped shield comes back (> 0: down)
var consoles: Array = []             ## [{ at: Vector3 (cruiser frame), held: float, cut: bool }]
var doors_open := true
var shutters_down := false
var lights_red := false
var wave: Array = []                 ## NpcBody, the waves' troopers
var wave_droids: Array = []          ## DroidUnit, the waves' droids
var cover_i := 0                     ## the cover spot the boss holds
var resets := 0                      ## times it started again (you went down, or left the cruiser)
var last_said := ""
var _cover_left := 0.0
var _line_left := 0.0
var _line_i := 0
var _home := Vector3.ZERO            ## the boss's post (cruiser frame)
var _root: Node3D
var _door_shapes: Array = []         ## CollisionShape3D, port then starboard
var _door_meshes: Array = []
var _door_t := 1.0                   ## 1 open, 0 shut
var _shutter: MeshInstance3D
var _shutter_t := 0.0                ## 0 up, 1 down
var _ward: MeshInstance3D            ## the shield's look: a glass box round the boss
var _lights_was: Dictionary = {}     ## OmniLight3D -> [color, energy]
var _bar_up := false
var _prompt_up := false
var _retry_note := false
var _wires: Array = []               ## MultiMeshInstance3D, a wire to each bank (cruiser frame)
var _wire_mat: StandardMaterial3D    ## the glow; a cut bank's wire wears the trim
var _wire_at := Vector3.INF          ## where the boss stood when the wires were last laid (cruiser frame)
var _wire_t := 0.0


## Whether general `g`'s profile makes a boss fight of its bridge.
static func wants(g) -> bool:
	return g != null and not (g.profile.get("phases", []) as Array).is_empty()


func setup(c, g: NpcBody) -> void:
	name = "BossFight"
	cruiser = c
	warlord = g
	cfg = c.cfg.get("boss", {})
	bcfg = g.profile.get("boss", {})
	phases = g.profile.get("phases", [])
	consoles = (cfg.get("consoles", []) as Array).map(func(a): return { "at": WorldGround._v3(a), "held": 0.0, "cut": false })
	var cover: Array = cfg.get("cover", [])
	_home = WorldGround._v3(cover[0]) if not cover.is_empty() else c.to_local_point(g.global_position)
	g.guard_hit = _guard
	_build()
	var p = _player()
	if p != null and p.has_signal("downed"):
		p.downed.connect(on_player_downed)
	# Whichever garrison counts a downed player out (the town's, or with no Remnant
	# left in town the first outpost's: TownDemo._make_garrisons) wakes you here.
	var gars: Array = []
	var gar = c.demo.get("garrison") if c.demo != null else null
	if gar != null:
		gars.append(gar)
	var outs = c.demo.get("outposts") if c.demo != null else null
	if outs != null:
		gars.append_array(outs.garrisons.values())
	for gr in gars:
		if gr != null and is_instance_valid(gr):
			gr.wake_at = wake_spot


func line(key: String) -> String:
	return cruiser.line(key) if cruiser != null else ""


func hp_frac() -> float:
	if warlord == null or not is_instance_valid(warlord):
		return 0.0
	return clampf(float(warlord.health.hp) / maxf(1.0, float(warlord.health.max_hp)), 0.0, 1.0)


func phase_id() -> String:
	return str(phases[phase].get("id", "")) if phase >= 0 and phase < phases.size() else ""


## The shield's numbers ({} until a phase with a shield has started).
func shield_cfg() -> Dictionary:
	for i in range(phase, -1, -1):
		var sh: Dictionary = phases[i].get("shield", {})
		if not sh.is_empty():
			return sh
	return {}


## Well onto the bridge (cruiser frame): aft of the great window and fore of start_z.
func on_bridge(local: Vector3) -> bool:
	return absf(local.x) <= CruiserHull.BRIDGE_X and local.y >= CruiserHull.BRIDGE_Y - 4.0 \
		and local.y <= CruiserHull.BRIDGE_TOP and local.z >= CruiserHull.BRIDGE_Z.x - 2.0 \
		and local.z <= float(cfg.get("start_z", CruiserHull.BRIDGE_Z.y - 8.0))


## Anywhere in the bridge's room (cruiser frame), up to its great door: on_bridge
## without start_z.
func in_bridge_room(local: Vector3) -> bool:
	return absf(local.x) <= CruiserHull.BRIDGE_X and local.y >= CruiserHull.BRIDGE_Y - 4.0 \
		and local.y <= CruiserHull.BRIDGE_TOP and local.z >= CruiserHull.BRIDGE_Z.x - 2.0 \
		and local.z <= CruiserHull.BRIDGE_Z.y + 1.0


## One frame of the fight with you at world point `p`, [E] held or not. What the
## shield banks show: "" (nothing), "ready" (at a bank, not holding), "holding",
## "cut" (one bank done), "broken" (the shield just fell), "done" (at a bank cut).
func step(dt: float, p: Vector3, held: bool) -> String:
	if done or warlord == null or not is_instance_valid(warlord) or warlord.dead:
		return ""
	var local: Vector3 = cruiser.to_local_point(p)
	if not started:
		if not on_bridge(local):
			return ""
		start()
	var frac := hp_frac()
	while phase + 1 < phases.size() and frac <= float(phases[phase + 1].get("at", 0.0)):
		_enter(phase + 1)
	_tick_cover(dt, local)
	_tick_lines(dt)
	_tick_droids()
	var state := _tick_shield(dt, local, held)
	_point(local)
	return state


## The fight starts: the door seals behind you.
func start() -> void:
	if started:
		return
	started = true
	doors_open = false
	_toast(line("sealed"))
	_enter(0)


func _enter(i: int) -> void:
	phase = i
	var ph: Dictionary = phases[i]
	_say(str(ph.get("say", "")))
	_line_left = float(bcfg.get("line_every_s", 11.0))
	_line_i = 0
	if str(ph.get("doors", "")) == "open":
		doors_open = true
		_toast(line("doors_open"))
	var w: Dictionary = ph.get("wave", {})
	if not w.is_empty():
		_send_wave(w)
	if bool(ph.get("shutters", false)):
		shutters_down = true
	if str(ph.get("lights", "")) == "lockdown":
		_red(true)
	if not (ph.get("shield", {}) as Dictionary).is_empty():
		_raise_shield()
		_toast(line("lockdown"))


func _raise_shield() -> void:
	shield = true
	shield_left = 0.0
	for c in consoles:
		c.cut = false
		c.held = 0.0


func _tick_shield(dt: float, local: Vector3, held: bool) -> String:
	var sh := shield_cfg()
	if sh.is_empty():
		return ""
	if not shield:
		shield_left -= dt
		if shield_left <= 0.0:
			_raise_shield()
			_toast(line("shield_up"))
		return ""
	var reach := float(cfg.get("reach", 1.8))
	for c in consoles:
		var at: Vector3 = c.at
		if Vector2(local.x - at.x, local.z - at.z).length() > reach or absf(local.y - at.y) > 1.6:
			continue
		if c.cut:
			return "done"
		if not held:
			c.held = 0.0
			return "ready"
		c.held += dt
		if c.held < float(sh.get("hold_s", 3.0)):
			return "holding"
		c.cut = true
		c.held = 0.0
		if consoles.all(func(k): return k.cut):
			shield = false
			shield_left = float(sh.get("down_s", 18.0))
			_toast(line("shield_down") % roundi(shield_left))
			return "broken"
		_toast(line("console_cut"))
		return "cut"
	return ""


## The bank you are at: how far its hold has got, 0..1 (-1: at none).
func console_frac(p: Vector3) -> float:
	var local: Vector3 = cruiser.to_local_point(p)
	var reach := float(cfg.get("reach", 1.8))
	var hold := float(shield_cfg().get("hold_s", 3.0))
	for c in consoles:
		var at: Vector3 = c.at
		if Vector2(local.x - at.x, local.z - at.z).length() <= reach and absf(local.y - at.y) <= 1.6:
			return clampf(float(c.held) / maxf(0.01, hold), 0.0, 1.0)
	return -1.0


## Where the bank `i` is cut from, in the world (tests, traces).
func console_point(i: int) -> Vector3:
	return cruiser.to_world(consoles[i].at)


## The nearest bank still to cut from world point `from` (INF: none, or no shield).
func bank_point(from: Vector3) -> Vector3:
	if not shield or done:
		return Vector3.INF
	var best := Vector3.INF
	for c in consoles:
		if c.cut:
			continue
		var at: Vector3 = cruiser.to_world(c.at)
		if best == Vector3.INF or from.distance_to(at) < from.distance_to(best):
			best = at
	return best


## The objective pointer (Objective.boss) while the shield is up: to the nearest
## bank still to cut, and how many are left; nothing otherwise (the general again).
func _point(_local: Vector3) -> void:
	var left := consoles.filter(func(k): return not k.cut).size()
	if shield and not done and left > 0 and line("objective_bank") != "":
		Objective.boss = { "text": line("objective_bank") % left, "target": "cruiser:bank", "key": "cruiser" }
	elif not Objective.boss.is_empty():
		Objective.boss = {}


func _exit_tree() -> void:
	Objective.boss = {}


## NpcBody.guard_hit: nothing gets through the shield. A hit before the fight has
## begun begins it when you are in the bridge's room (shot from the strip by the
## door, short of start_z), and does nothing from anywhere else, so he cannot be
## worn down unsealed. And no one hit takes him past the next phase's mark: each
## phase's waves, shield and lines come in turn (step enters it the next frame),
## never all at once under a burst.
func _guard(amount: float, _shooter: Node, _by_blade: bool) -> float:
	if done or warlord == null or not is_instance_valid(warlord):
		return amount
	if not started:
		var p = _player()
		if p == null or not in_bridge_room(cruiser.to_local_point(p.global_position)):
			return 0.0
		start()
	if shield:
		return 0.0
	if phase + 1 < phases.size():
		var mark := float(phases[phase + 1].get("at", 0.0)) * float(warlord.health.max_hp)
		amount = minf(amount, maxf(0.0, float(warlord.health.hp) - mark))
	return amount


# ------------------------------------------------------------------ cover and lines

## Every cover_every_s the boss goes to the cover spot furthest from you (not the
## one he holds): his brain's hold point, which he walks to while he fights.
func _tick_cover(dt: float, local: Vector3) -> void:
	var cover: Array = cfg.get("cover", [])
	if cover.size() < 2:
		return
	_cover_left -= dt
	if _cover_left > 0.0:
		return
	_cover_left = float(bcfg.get("cover_every_s", 7.0))
	var best := -1
	var far := -1.0
	for i in cover.size():
		if i == cover_i:
			continue
		var d := WorldGround._v3(cover[i]).distance_to(local)
		if d > far:
			far = d
			best = i
	_hold(best)


func _hold(i: int) -> void:
	var cover: Array = cfg.get("cover", [])
	if i < 0 or i >= cover.size():
		return
	cover_i = i
	var at: Vector3 = cruiser.to_world(WorldGround._v3(cover[i]))
	if warlord != null and is_instance_valid(warlord):
		warlord.post_pos = at
		var gar = cruiser.garrison
		if gar != null and is_instance_valid(gar) and gar.brains.has(warlord):
			gar.brains[warlord].patrol_points = [at]


func _tick_lines(dt: float) -> void:
	var lines: Array = phases[phase].get("lines", []) if phase >= 0 else []
	if lines.is_empty():
		return
	_line_left -= dt
	if _line_left > 0.0:
		return
	_line_left = float(bcfg.get("line_every_s", 11.0))
	_say(str(lines[_line_i % lines.size()]))
	_line_i += 1


func _say(text: String) -> void:
	if text == "" or warlord == null or not is_instance_valid(warlord) or warlord.dead:
		return
	last_said = text
	warlord.say(text, 3.2, true)


# ------------------------------------------------------------------ the wave

## A wave: troopers from the cruiser's list the wave's "from" names (the top
## landing behind the door, or down the ramp shaft), its droids with them, on the
## cruiser's alarm.
func _send_wave(w: Dictionary) -> void:
	var demo = cruiser.demo
	var from: Array = cfg.get(str(w.get("from", "wave_from")), [])
	if demo == null or not demo.has_method("make_soldier") or from.is_empty():
		return
	_toast(line(str(w.get("toast", ""))))
	var toward: Vector3 = cruiser.to_world(_home)
	var n := wave.size()             # names stay unique past the first wave
	for i in maxi(0, int(w.get("count", 4))):
		var at: Vector3 = cruiser.to_world(WorldGround._v3(from[i % from.size()]) + Vector3(0, 0, 1.5 * (i / from.size())))
		var g: NpcBody = demo.make_soldier(str(w.get("soldier", "cruiser_trooper")), at + Vector3(0, 0.05, 0),
			atan2(toward.x - at.x, toward.z - at.z), "%s/boss_wave_%d_%d" % [cruiser.id, resets, n + i],
			"npc:%s/boss_wave/%d#%d" % [cruiser.id, resets, n + i], cruiser)
		if g == null:
			continue
		g.set_meta("boss_wave", resets)
		cruiser._enlist(g)
		wave.append(g)
	_send_droids(maxi(0, int(w.get("droids", 0))))
	var gar = cruiser.garrison
	var p = _player()
	if gar != null and is_instance_valid(gar) and p != null:
		gar.join_alarm(p.global_position, "boss")


## The wave's droids (the cruiser's "droid_wave"): hostile, on its garrison, up
## the climb; _tick_droids puts them on the loop once they are through the door.
func _send_droids(count: int) -> void:
	var dc = cruiser.demo.get("droids") if cruiser.demo != null else null
	var dw: Dictionary = cfg.get("droid_wave", {})
	var starts: Array = dw.get("at", [])
	var climb: Array = (dw.get("climb", []) as Array).map(func(r): return cruiser.to_world(WorldGround._v3(r)))
	if dc == null or count <= 0 or starts.is_empty() or climb.is_empty():
		return
	for i in count:
		var spec := { "kind": str(dw.get("kind", "assassin")), "variant": str(dw.get("variant", "remnant")),
			"hp": int(dw.get("hp", 60)), "site": cruiser.id, "hostile": true, "respawn": false }
		if dw.has("gun"):
			spec["gun"] = (dw.gun as Dictionary).duplicate(true)
		if cruiser.garrison != null:
			spec["garrison"] = cruiser.garrison
		# The patrol starts where it stands, so the first leg is the climb's first point.
		spec["patrol"] = [cruiser.to_world(WorldGround._v3(starts[i % starts.size()]))] + climb
		var u = dc.spawn_site_unit(spec)
		if u == null:
			continue
		u.set_meta("boss_wave", resets)
		cruiser.units.append(u)
		wave_droids.append(u)


## A wave droid past the end of the climb walks the loop on the walkway from then
## on (a patrol goes round, and the climb's round would take it back down).
func _tick_droids() -> void:
	var dw: Dictionary = cfg.get("droid_wave", {})
	for u in wave_droids:
		if not is_instance_valid(u) or u.dead or u.has_meta("boss_loop"):
			continue
		if int(u.patrol_i) == 0 and float(u.get_meta("boss_climbed", 0.0)) > 0.0:
			var loop: Array = (dw.get("loop", []) as Array).map(func(r): return cruiser.to_world(WorldGround._v3(r)))
			if not loop.is_empty():
				u.patrol = loop
				u.patrol_i = 0
			u.set_meta("boss_loop", true)
		elif int(u.patrol_i) == (u.patrol as Array).size() - 1:
			u.set_meta("boss_climbed", 1.0)      # on the last leg: the next wrap is the end of the climb


# ------------------------------------------------------------------ going down, and the end

## Downed aboard: the fight starts again from the top, and you wake by your ship.
func on_player_downed() -> void:
	if done or not started:
		return
	_reset()
	_retry_note = true


## Off the cruiser mid-fight (out the opened door in the call phase, down the
## ramps and away in your ship): the fight starts again from the top the next time
## you are on the bridge, and its bar and the banks' pointer go with you.
func _walked_away() -> void:
	_reset()


## The fight back to before it began: the warlord whole at his post, the banks
## whole, the doors open, the shutters up, the lights back and the waves gone.
func _reset() -> void:
	resets += 1
	started = false
	phase = -1
	shield = false
	shield_left = 0.0
	for c in consoles:
		c.cut = false
		c.held = 0.0
	doors_open = true
	shutters_down = false
	_red(false)
	_cover_left = 0.0
	if warlord != null and is_instance_valid(warlord) and not warlord.dead:
		warlord.health.hp = warlord.health.max_hp
		warlord.global_position = cruiser.to_world(_home) + Vector3(0, 0.05, 0)
		_hold(0)
	for g in wave:
		if not is_instance_valid(g):
			continue
		if not g.dead:
			if cruiser.garrison != null and is_instance_valid(cruiser.garrison):
				cruiser.garrison.remove_member(g)
			cruiser.crew.erase(g)
			if cruiser.demo != null:
				cruiser.demo.npcs.erase(g)
			g.queue_free()
	wave.clear()
	var dc = cruiser.demo.get("droids") if cruiser.demo != null else null
	for u in wave_droids:
		if not is_instance_valid(u):
			continue
		cruiser.units.erase(u)
		if not u.dead and dc != null:
			dc.remove_site_unit(u)
	wave_droids.clear()
	Objective.boss = {}
	_hide_hud()


## Where a downed player wakes: by your ship on the bay's dock pad while you are
## aboard (Garrison.wake_at), else the pit (INF).
func wake_spot() -> Vector3:
	var p = _player()
	if cruiser == null or p == null or not cruiser.aboard(p.global_position):
		return Vector3.INF
	var pd := CruiserHull.dock_pad()
	return cruiser.frame * ((pd.get("at", Vector3.ZERO) as Vector3) + Vector3(-16, 0.1, 0))


## The boss is dead: the door and the shutters open, the lights come back, and the
## boss's purse (credits) is returned for the cruiser to pay.
func finish() -> int:
	if done:
		return 0
	done = true
	shield = false
	Objective.boss = {}
	doors_open = true
	shutters_down = false
	_red(false)
	_hide_hud()
	return int(cfg.get("purse", 0))


func _hide_hud() -> void:
	var hud = _hud()
	if hud != null:
		hud.set_boss("", -1.0)
		if _prompt_up:
			hud.set_prompt("")
			hud.set_progress(-1.0)
	_bar_up = false
	_prompt_up = false


# ------------------------------------------------------------------ the bridge's parts

## The great door's two panels (one body, a box each) and the window's shutters
## (drawn only: they stand behind the window rail), in the cruiser's frame.
func _build() -> void:
	if cruiser._hull == null:
		return
	_root = Node3D.new()
	_root.name = "BossFight"
	cruiser._hull.add_child(_root)
	var d: Dictionary = cfg.get("door", {})
	if not d.is_empty():
		var hx := float(d.get("half_x", 12.0))
		var ys: Array = d.get("y", [58.0, 66.0])
		var size := Vector3(hx, float(ys[1]) - float(ys[0]), 0.8)
		var body := StaticBody3D.new()
		body.name = "BridgeDoor"
		_root.add_child(body)
		for side: float in [-1.0, 1.0]:
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = size
			cs.shape = box
			body.add_child(cs)
			_door_shapes.append(cs)
			if cruiser.demo.use_look and cruiser._mats.has("trim"):
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = size
				mi.mesh = bm
				mi.material_override = cruiser._mats["trim"]
				_root.add_child(mi)
				_door_meshes.append(mi)
	var s: Dictionary = cfg.get("shutters", {})
	if not s.is_empty() and cruiser.demo.use_look and cruiser._mats.has("wall"):
		var sy: Array = s.get("y", [58.6, 71.4])
		_shutter = MeshInstance3D.new()
		_shutter.name = "BridgeShutters"
		var sm := BoxMesh.new()
		sm.size = Vector3(float(s.get("x", 28.0)) * 2.0, float(sy[1]) - float(sy[0]), 0.3)
		_shutter.mesh = sm
		_shutter.material_override = cruiser._mats["wall"]
		_shutter.visible = false
		_root.add_child(_shutter)
	var w: Dictionary = cfg.get("ward", {})
	if not w.is_empty() and cruiser.demo.use_look and warlord != null:
		# The cruiser's glass material (its windows' shader variant, already
		# compiled), tinted from data: a box, no new shader.
		var m := cruiser._glass() as StandardMaterial3D
		var c := Color(str(w.get("color", "#ff5a2a")))
		c.a = float(w.get("alpha", 0.4))
		m.albedo_color = c
		_ward = MeshInstance3D.new()
		_ward.name = "Ward"
		var wm := BoxMesh.new()
		var ws: Array = w.get("size", [1.6, 2.6, 1.6])
		wm.size = Vector3(float(ws[0]), float(ws[1]), float(ws[2]))
		_ward.mesh = wm
		_ward.material_override = m
		_ward.position = Vector3(0, float(ws[1]) * 0.5, 0)
		_ward.visible = false
		warlord.add_child(_ward)
	_build_wires()
	_animate(0.0, true)


## The wires from the shield to the banks: one MultiMesh of thin boxes a bank (a
## draw each, made once, shown only while the shield is up), under _root in the
## cruiser's frame and laid again when the boss moves (_tick_wires).
func _build_wires() -> void:
	var wc: Dictionary = cfg.get("wires", {})
	if wc.is_empty() or _root == null or not cruiser.demo.use_look:
		return
	var c := Color(str(wc.get("color", "#ff5a2a")))
	_wire_mat = RemnantCruiser._emissive(c, float(wc.get("energy", 3.0)))
	var w := float(wc.get("width", 0.16))
	var box := BoxMesh.new()
	box.size = Vector3(w, w, 1.0)
	for i in consoles.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = box
		mm.instance_count = WIRE_MAX
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.name = "ShieldWire_%d" % i
		mi.multimesh = mm
		mi.material_override = _wire_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		_root.add_child(mi)
		_wires.append(mi)


## Bank `i`'s wire with the boss at `boss_local` (cruiser frame): up from his
## shield's middle, down to the floor under him, along the floor to the dais's
## edge (by the hub when he is off the dais), then the bank's own route.
func wire_path(i: int, boss_local: Vector3) -> PackedVector3Array:
	var wc: Dictionary = cfg.get("wires", {})
	var routes: Array = wc.get("routes", [])
	var pts := PackedVector3Array()
	if i < 0 or i >= routes.size():
		return pts
	var hub := WorldGround._v3(wc.get("hub", [0, 58.05, 225.2]))
	pts.append(boss_local + Vector3(0, 0.9, 0))
	pts.append(Vector3(boss_local.x, hub.y, boss_local.z))
	if boss_local.z > hub.z + 0.5:
		pts.append(hub)
	for r in routes[i]:
		pts.append(WorldGround._v3(r))
	return pts


## What bank `i`'s wire draws: [from, to] pairs, the path's legs and the glowing
## frame round the bank's screen (the cruiser's wires "frames": its middle, and
## half its height and length, in the y-z plane facing into the pit).
func wire_segments(i: int, boss_local: Vector3) -> Array:
	var pts := wire_path(i, boss_local)
	var segs: Array = []
	for k in range(pts.size() - 1):
		segs.append([pts[k], pts[k + 1]])
	var frames: Array = cfg.get("wires", {}).get("frames", [])
	if i < frames.size():
		var fr: Dictionary = frames[i]
		var c := WorldGround._v3(fr.get("at", [0, 0, 0]))
		var hh := float(fr.get("half_h", 0.8))
		var hl := float(fr.get("half_l", 2.4))
		var corners := [c + Vector3(0, hh, -hl), c + Vector3(0, hh, hl), c + Vector3(0, -hh, hl), c + Vector3(0, -hh, -hl)]
		for k in 4:
			segs.append([corners[k], corners[(k + 1) % 4]])
	return segs


func _lay_wire(mi: MultiMeshInstance3D, segs: Array) -> void:
	var mm := mi.multimesh
	var n := mini(segs.size(), WIRE_MAX)
	for k in n:
		var a: Vector3 = segs[k][0]
		var d: Vector3 = (segs[k][1] as Vector3) - a
		var l := d.length()
		if l < 0.01:
			mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), a))
			continue
		var z := d / l
		var x := (Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).cross(z).normalized()
		mm.set_instance_transform(k, Transform3D(Basis(x, z.cross(x), z * l), a + d * 0.5))
	mm.visible_instance_count = n


## The wires show while the shield is up (a cut bank's in the trim, dark), follow
## the boss, and pulse.
func _tick_wires(dt: float) -> void:
	if _wires.is_empty():
		return
	var on := shield and not done and warlord != null and is_instance_valid(warlord) and not warlord.dead
	for i in _wires.size():
		var mi: MultiMeshInstance3D = _wires[i]
		mi.visible = on and (not consoles[i].cut or cruiser._mats.has("trim"))
		if on:
			mi.material_override = cruiser._mats["trim"] if consoles[i].cut and cruiser._mats.has("trim") else _wire_mat
	if not on:
		_wire_at = Vector3.INF
		return
	var at: Vector3 = cruiser.to_local_point(warlord.global_position)
	if not _wire_at.is_finite() or at.distance_to(_wire_at) > 0.15:
		_wire_at = at
		for i in _wires.size():
			_lay_wire(_wires[i], wire_segments(i, at))
	_wire_t += dt
	var wc: Dictionary = cfg.get("wires", {})
	var c := Color(str(wc.get("color", "#ff5a2a")))
	var pulse := 0.8 + 0.2 * sin(_wire_t * 5.0)
	_wire_mat.albedo_color = Color(c.r * pulse, c.g * pulse, c.b * pulse)
	_wire_mat.emission_energy_multiplier = float(wc.get("energy", 3.0)) * pulse


## The door slides and the shutters drop toward where the fight has them.
func _animate(dt: float, snap := false) -> void:
	if _ward != null and is_instance_valid(_ward):
		_ward.visible = shield and not done
	_tick_wires(dt)
	var d: Dictionary = cfg.get("door", {})
	if not d.is_empty() and not _door_shapes.is_empty():
		var slide := float(d.get("slide", 12.0))
		var want := 1.0 if doors_open else 0.0
		_door_t = want if snap else move_toward(_door_t, want, dt * float(d.get("speed", 8.0)) / maxf(0.1, slide))
		var hx := float(d.get("half_x", 12.0))
		var ys: Array = d.get("y", [58.0, 66.0])
		var y := (float(ys[0]) + float(ys[1])) * 0.5
		for i in _door_shapes.size():
			var side := -1.0 if i == 0 else 1.0
			var at := Vector3(side * (hx * 0.5 + slide * _door_t), y, float(d.get("z", 271.0)))
			(_door_shapes[i] as CollisionShape3D).position = at
			if i < _door_meshes.size():
				(_door_meshes[i] as MeshInstance3D).position = at
	if _shutter != null:
		var s: Dictionary = cfg.get("shutters", {})
		var want := 1.0 if shutters_down else 0.0
		_shutter_t = want if snap else move_toward(_shutter_t, want, dt / maxf(0.1, float(s.get("drop_s", 1.6))))
		var sy: Array = s.get("y", [58.6, 71.4])
		var h := float(sy[1]) - float(sy[0])
		_shutter.visible = _shutter_t > 0.001
		_shutter.scale = Vector3(1, maxf(0.001, _shutter_t), 1)
		_shutter.position = Vector3(0, float(sy[1]) - h * _shutter_t * 0.5, float(s.get("z", 218.4)))


## The bridge's lights (the cruiser's interior lights over the bridge and its pits)
## red while the shutters are down, as they were after.
func _red(on: bool) -> void:
	if on == lights_red:
		return
	lights_red = on
	var inside: Node3D = cruiser._inside
	if inside == null:
		return
	var lc: Dictionary = cfg.get("lockdown", {})
	if on:
		_lights_was.clear()
		for o in inside.get_children():
			var l := o as OmniLight3D
			if l == null or l.position.y < CruiserHull.PIT_Y or l.position.z < CruiserHull.BRIDGE_Z.x - 4.0 or l.position.z > CruiserHull.BRIDGE_Z.y + 2.0:
				continue
			_lights_was[l] = [l.light_color, l.light_energy]
			l.light_color = Color(str(lc.get("color", "#ff2a1e")))
			l.light_energy = l.light_energy * float(lc.get("energy", 1.4))
	else:
		for l in _lights_was:
			if is_instance_valid(l):
				l.light_color = _lights_was[l][0]
				l.light_energy = _lights_was[l][1]
		_lights_was.clear()


# ------------------------------------------------------------------ each frame

func _process(dt: float) -> void:
	_animate(dt)
	if done or cruiser == null:
		return
	var demo = cruiser.demo
	var p = _player()
	if p == null:
		return
	var gear = demo.get("gear")
	if bool(p.get("is_downed")):
		return
	var on_board: bool = cruiser.aboard(p.global_position)
	if _retry_note and on_board:
		_retry_note = false
		_toast(line("retry"))
	if started and not on_board:
		_walked_away()
	var busy: bool = p.get("locked") == true or p.get("piloting") == true \
		or (gear != null and (not gear.focus.is_empty() or gear.menu.is_open()))
	var held := not busy and InputMap.has_action("interact") and Input.is_action_pressed("interact")
	var state := step(dt, p.global_position, held)
	var hud = _hud()
	if hud == null:
		return
	if started and not done and warlord != null and is_instance_valid(warlord):
		var who := warlord.display_name
		hud.set_boss(str(bcfg.get("bar_shielded" if shield else "bar", "%s")) % who, hp_frac())
		_bar_up = true
	elif _bar_up:
		hud.set_boss("", -1.0)
		_bar_up = false
	match state:
		"ready", "holding":
			hud.set_prompt(line("console_prompt") % int(100.0 * maxf(0.0, console_frac(p.global_position))))
			hud.set_progress(console_frac(p.global_position) if state == "holding" else -1.0)
			_prompt_up = true
		"done":
			hud.set_prompt(line("console_done"))
			hud.set_progress(-1.0)
			_prompt_up = true
		_:
			if _prompt_up:
				hud.set_prompt("")
				hud.set_progress(-1.0)
				_prompt_up = false


func _player():
	var demo = cruiser.demo if cruiser != null else null
	var p = demo.get("_player") if demo != null else null
	return p if p != null and is_instance_valid(p) else null


func _hud():
	var demo = cruiser.demo if cruiser != null else null
	var gear = demo.get("gear") if demo != null else null
	return gear.hud if gear != null and gear.hud != null else null


func _toast(text: String) -> void:
	if text == "":
		return
	var hud = _hud()
	if hud != null:
		hud.toast(text, 4.0)
