class_name StationVault
extends Node
## Issue #901: the vault in a station's Remnant control room, robbed on a heist
## like an outpost's (RemnantOutposts' console, issue #309 and #722) but aboard:
## the heist names the deck's place ("station_<landmark id>", Heist.target())
## and the vault is the control room's console (StationRemnant.control_room,
## OutpostRoom.stand). The same rules and lines (content/core/story/heist.json):
## the plasma welder drawn, [E] held or [RMB] clicked for Heist.hack_seconds()
## starts the breach, then it runs Heist.run_seconds() while you stay within
## Heist.stay_m(); starting it sends the wave (Heist.wave_cfg() count of the
## deck's own troopers, from its walkway and barricade posts, on its garrison's
## alarm), and once it has run the stash lies in front of the console
## (Heist.stash_entry) until you take it.
##
## step() is the whole rule with no input or scene (the tests drive it); the
## node reads the player and the HUD each frame and calls it.

const Deck := preload("res://src/systems/world/station_remnant.gd")

var deck                            ## StationRemnant
var running := -1.0                 ## seconds left on a started breach (< 0: none)
var hacking := 0.0                  ## seconds held toward a start
var clicked_on := false
var hacks := 0                      ## breaches finished (tests, traces)
var waves := 0
var wave: Array = []                ## NpcBody
var _stash: Node3D
var _bar_up := false


func setup(remnant) -> void:
	deck = remnant
	name = "Vault"


func place() -> String:
	return str(deck.place) if deck != null else ""


## The control room's frame in the world (its +x toward the door), or null.
func room_frame():
	if deck == null or deck.hull == null:
		return null
	for r in Deck.rooms(deck.hull):
		if str(r.use) == "control":
			var cr: Dictionary = Deck.control_room(deck.hull, r)
			return { "xf": deck.station.frame * (cr.frame as Transform3D), "b": cr.b }
	return null


## Where you stand to breach it, in the world (INF: no control room).
func stand_point() -> Vector3:
	var rf = room_frame()
	return (rf.xf as Transform3D) * OutpostRoom.stand(rf.b) if rf != null else Vector3.INF


## The vault door's face, where the welder's sparks land.
func vault_point() -> Vector3:
	var rf = room_frame()
	return (rf.xf as Transform3D) * (OutpostRoom.stand(rf.b) + Vector3(-OutpostRoom.STAND, 1.0, 0.0)) if rf != null else Vector3.INF


func in_reach(p: Vector3) -> bool:
	var rf = room_frame()
	if rf == null:
		return false
	var l: Vector3 = (rf.xf as Transform3D).affine_inverse() * p - OutpostRoom.stand(rf.b)
	return Vector2(l.x, l.z).length() <= Heist.reach() and absf(l.y) <= 1.6


## One frame at the vault (RemnantOutposts.hack_step's states): "" (not in reach),
## "locked", "wiped", "no_welder", "ready", "hacking", "started", "running",
## "broken" or "done".
func step(dt: float, held: bool, p: Vector3, welder_out := true, clicked := false) -> String:
	if running >= 0.0:
		if not Heist.armed(place()):
			running = -1.0               # the heist ended under it
		elif p.distance_to(stand_point()) > Heist.stay_m():
			running = -1.0
			_toast(Heist.line("broken"))
			return "broken"
		else:
			running -= dt
			return "running" if running > 0.0 else _finish()
	if not in_reach(p):
		hacking = 0.0
		clicked_on = false
		return ""
	if not Heist.armed(place()):
		hacking = 0.0
		clicked_on = false
		return "wiped" if Heist.target() == place() else "locked"
	if not welder_out:
		hacking = 0.0
		clicked_on = false
		return "no_welder"
	if clicked:
		clicked_on = true
	if not held and not clicked_on:
		hacking = 0.0
		return "ready"
	hacking += dt
	if hacking < Heist.hack_seconds():
		return "hacking"
	hacking = 0.0
	clicked_on = false
	if Heist.run_seconds() <= 0.0:
		return _finish()
	running = Heist.run_seconds()
	_send_wave()
	_toast(Heist.line("started") % [roundi(Heist.stay_m()), roundi(Heist.run_seconds())])
	return "started"


func _finish() -> String:
	running = -1.0
	Heist.on_hacked(place(), Story.outpost_label(place()))
	hacks += 1
	_toast(Heist.line("hacked") % [Heist.stash_count(), str(WorldState._item(Heist.stash_item()).get("label", "")).to_lower()])
	sync_stash()
	return "done"


## The deck's own troopers come for you, once a heist (Heist.take_wave): from its
## walkway and barricade posts (the ones that patrol, else the deck's first), on
## its garrison's alarm at the vault.
func _send_wave() -> void:
	if deck == null or deck.demo == null or not deck.demo.has_method("make_soldier") or not Heist.take_wave():
		return
	var run := int(WorldState.heist.get("run", 0))
	var n := maxi(0, int(Heist.wave_cfg().get("count", 4)))
	var from: Array = Deck.posts(deck.hull).filter(func(p): return not bool(p.get("top", false)))
	from.sort_custom(func(a, b): return (a.get("patrol", []) as Array).size() > (b.get("patrol", []) as Array).size())
	var home := stand_point()
	var profile := str(deck.cfg.get("trooper", "outpost_trooper"))
	var mine: Array = []
	for i in mini(n, from.size()):
		var at: Vector3 = deck.station.to_world(from[i].at) + Vector3(0, 0.05, 0)
		var g: NpcBody = deck.demo.make_soldier(profile, at, atan2(home.x - at.x, home.z - at.z),
			"%s/heist_wave_%d" % [place(), i], "npc:%s/heist_wave/%d#%d" % [place(), run, i], deck)
		if g == null:
			continue
		g.align_to_ground()
		g.set_meta("outpost", place())
		g.set_meta("heist_wave", run)
		g.nav = null
		g.free_walk = true
		g.post_pos = home
		mine.append(g)
	if mine.is_empty():
		return
	wave.append_array(mine)
	waves += 1
	var gar = deck.garrison
	if gar == null and bool(deck.demo.get("npc_brains")) and deck.demo.has_method("_make_garrison"):
		gar = deck.demo._make_garrison("Garrison_" + place() + "_wave", mine, false, home, true)
		deck.garrison = gar
	elif gar != null:
		for g in mine:
			gar.add_member(g)
	if gar != null:
		gar.join_alarm(home, "heist")


## The stash lies in front of the breached console until you take it (and is put
## back there when the deck is built again).
func sync_stash() -> void:
	var e := Heist.stash_entry()
	if _stash != null and (not is_instance_valid(_stash) or e.is_empty() or str(_stash.pickup.get("id", "")) != str(e.get("id", ""))):
		_stash = null
	if e.is_empty() or Heist.target() != place() or deck == null or deck.demo == null:
		return
	var gear = deck.demo.get("gear")
	if gear == null or gear.pickup_node(str(e.id)) != null:
		return
	var rf = room_frame()
	if rf == null:
		return
	var at: Vector3 = (rf.xf as Transform3D) * (OutpostRoom.stand(rf.b) + Vector3(0, 0.02, 0.8))
	var n: Node3D = gear.drop_item(e, at)
	if n != null:
		n.transform = Transform3D((rf.xf as Transform3D).basis, at)
		_stash = n


func _process(dt: float) -> void:
	if deck == null or Heist.target() != place():
		return
	sync_stash()
	var demo = deck.demo
	var p = demo.get("_player") if demo != null else null
	if p == null or not is_instance_valid(p):
		return
	var gear = demo.get("gear")
	var busy: bool = p.get("locked") == true or p.get("piloting") == true \
		or (gear != null and (not gear.focus.is_empty() or gear.menu.is_open()))
	var held := not busy and InputMap.has_action("interact") and Input.is_action_pressed("interact")
	var kit = demo.get("player_kit")
	var weapons: PlayerWeapons = kit.weapons if kit != null and is_instance_valid(kit) else null
	var welder_out := weapons != null and weapons.holder.current == Welder.ITEM and weapons.holder.is_ready()
	var clicked := not busy and InputMap.has_action("alt_fire") and Input.is_action_pressed("alt_fire") \
		and not (weapons != null and weapons.wheel.is_open)
	var state := "" if busy and running < 0.0 else step(dt, held, p.global_position, welder_out, clicked)
	if weapons != null and (state == "hacking" or _bar_up):
		weapons.welding = state == "hacking"
		var w = demo.get("welder")
		if w != null and is_instance_valid(w):
			w.spark_target(vault_point(), state == "hacking")
	if gear == null or gear.hud == null:
		return
	match state:
		"locked", "wiped":
			gear.hud.set_prompt(Heist.line(state))
		"no_welder":
			gear.hud.set_prompt(Heist.line("draw_welder" if Welder.owned() else "need_welder"))
		"ready":
			gear.hud.set_prompt(Heist.line("ready") % roundi(Heist.hack_seconds()))
		"hacking":
			gear.hud.set_prompt(Heist.line("hacking") % int(100.0 * hacking / Heist.hack_seconds()))
		"running":
			gear.hud.set_prompt(Heist.line("running") % [ceili(running), roundi(Heist.stay_m())])
	var bar := state == "hacking" or state == "running"
	if bar or _bar_up:
		var frac := -1.0
		if state == "hacking":
			frac = hacking / Heist.hack_seconds()
		elif state == "running":
			frac = 1.0 - running / maxf(0.001, Heist.run_seconds())
		gear.hud.set_progress(frac)
	_bar_up = bar


func _toast(text: String) -> void:
	if text == "" or deck == null or deck.demo == null:
		return
	var gear = deck.demo.get("gear")
	if gear != null and gear.hud != null:
		gear.hud.toast(text, 4.0)
