class_name Townsfolk
extends Node
## The port's own people: the director for every NpcBody whose soldier profile is
## in the "locals" faction, the way Garrison runs the Remnant troopers. Same pieces
## (GuardBrain per body, a TownAlarm for the lot), different rules:
##
##   calm      residents and shoppers walk their loops (marker "patrol" routes);
##             merchants and the fence mind their stall and look around
##   alarm     raised when the player hurts or kills any local. Every local in town
##             fights: walkers take cover and close in on their leash, merchants
##             (profile combat.hold_ground) duck behind the counter and shoot over
##             it, never leaving the stall. Everyone's pistol (profile "sidearm")
##             comes out when the alarm goes up and is put away after
##   scared    issue #605: shooting near them while all is calm (anyone's: the
##             Remnant at the gate, a droid, a grenade; any noise Scatter counts):
##             walkers run to cover and crouch there, those at a post (a merchant at
##             the stall, the band, a dancer, a patron at a table) crouch where they
##             stand; quiet for quiet_s, they go back to what they were doing. Their
##             stall does not trade while they hide. If the alarm goes up they fight.
##   after     calm again when the player flees or is downed. After fleeing the
##             locals remember the face for memory_s (short) and start again if
##             one sees you within remember_m; once the player wakes in the pit
##             they forget it (forgive_player)
##
## Their own alarm, not the garrison's: shooting a local does not call the Remnant,
## and a gate fight does not turn the market on you. While the locals are up in
## arms (or the stall keeper is dead) a vendor will not trade (vendor_open).
##
## Who does what comes from the profile's "role": "local" (walks a loop),
## "merchant" (holds a stall). Numbers: content/core/soldiers/local_*.json and
## the town's "locals" block; barks: content/core/dialogue/locals_lines.json.
##
## The locals' guards on the barracks posts (while they hold it) are not run
## here: they work the front gate and the barracks yard in a garrison of their own
## (Garrison, on the locals' side), and so do the locals at each outpost they hold.
## The barracks' alarm and this one go up together (alarm_up, join_alarm), so a
## fight at the gate is a fight with the port and back, but only one you started
## (Garrison.provoked): when the guards come for you only because you are wanted
## on sight (the hostile band by day, a face they remember), the port hides.
##
## They know the planet's beast (PlanetBeast): calm, a local you walk close by now
## and then says something about it, by name (its "lore" in the planet's file).
## They know the planet's native packs the same way: its natives' "locals_say"
## lines go in the same pool (an [audio tag] in one is voiced, never shown).

const CoreContent := preload("res://src/systems/dataload/core_content.gd")

const LINES_PATH := "res://content/core/dialogue/locals_lines.json"

var demo
var town
## Fights here count against the locals' standing (and fleeing one is
## remembered). Off for the party barge's crowd: its fights touch no one's.
var standing := true
var player: CharacterBody3D
var members: Array = []           ## every local NpcBody
var brains: Dictionary = {}       ## NpcBody -> GuardBrain
var alarm: TownAlarm
var cfg: Dictionary = {}          ## the town's "locals" block
var lines: Dictionary = {}
var claimed: Dictionary = {}      ## NpcBody -> Vector3 its cover spot

## Numbers the traces read.
var barks_said: Array = []
var beast_said: Array = []        ## what the locals have said about the beast (traces)
var nomads_said: Array = []       ## what the locals have said about the native packs (traces)
var alarm_t := -1.0               ## game seconds when the alarm last went up
var kills := 0

var _rng := RandomNumberGenerator.new()
var _attacked := false
var scared: Dictionary = {}       ## issue #605: NpcBody -> { until (_clock), at (the noise), cover (or INF) }
var scares := 0                   ## times someone was sent to hide (traces, tests)
var _noise_id := -1
var unfound: Array = []         ## issue #307: bodies of silent sword kills nobody has found yet
var silent_kills := 0           ## (traces)
var _clock := 0.0
var _last_key := ""
var _last_key_t := -100.0
var _beast_cfg: Dictionary = {}   ## PlanetBeast.config of this planet ({} if it has no beast)
var _beast_next := 0.0            ## game seconds before a local may talk of the beast or the packs again
var _talk_cfg: Dictionary = {}    ## locals_say_m / _every_s / _first_s: the beast's, else the beast defaults
var _nomad_lines: Array = []      ## the planet's natives' "locals_say" ([] if none)
var _audio_tag := RegEx.create_from_string("\\[[^\\]]*\\]\\s*")
var club_said: Array = []         ## issue #392: what the club's patrons have said as you passed (tests)
var _club_talk: Dictionary = {}   ## locals_lines.json "club_talk" ({} when the town has no club)
var _club_lines: Array = []       ## its lines for this club's style
var _club_next := 0.0             ## game seconds before a patron may talk again
var _pass_talk: Dictionary = {}   ## issue #1014: locals_lines.json "pass_talk" (lines by group, how near, how often)
var _pass_next := 0.0             ## game seconds before anyone may mutter a pass_talk line again
var pass_said: Array = []         ## what was muttered as you passed (tests)

## Where these people are, for the alarm toast (the town's locals, a village, the
## barge, the station): set by whoever builds them (TownAlarm.toast_text).
var place := ""
var lore_key := "port"             ## issue #878: whose lines they mutter (PlanetBeast.lore: a place's folk, or the port's)
## Calm, the local you walk close by talks of the beast, the packs or the club.
## Off for a speeder race crew: their leader speaks for them when you walk up.
var chatty := true

## The alarm went up here (any cause): the locals' barracks join it (Garrison.join_alarm).
signal alarm_up(at: Vector3)


## `all` = every local NpcBody in town.
func setup(town_demo, all: Array) -> void:
	demo = town_demo
	town = demo.town
	player = demo._player
	members = all
	_rng.seed = 11
	cfg = town.data.get("locals", {}) if town.data is Dictionary else {}
	alarm = TownAlarm.new(cfg.get("alarm", {}))
	add_to_group(Minimap.ALARM_GROUP)    # the minimap pulses red while this alarm is up near you
	lines = CoreContent.read_json(LINES_PATH).get("lines", {})
	var planet: Dictionary = demo.get("planet") if demo.get("planet") is Dictionary else {}
	_beast_cfg = PlanetBeast.config(planet)
	var natives = planet.get("natives", {})
	_nomad_lines = natives.get("locals_say", []) if natives is Dictionary else []
	_talk_cfg = _beast_cfg if not _beast_cfg.is_empty() else PlanetBeast.defaults()
	_beast_next = float(_talk_cfg.get("locals_say_first_s", 6.0))
	var style := str(town.data.get("club", {}).get("style", "")) if town.data is Dictionary else ""
	if style != "":
		_club_talk = CoreContent.read_json(LINES_PATH).get("club_talk", {})
		_club_lines = _club_talk.get(style, [])
		_club_next = float(_club_talk.get("locals_say_first_s", 3.0))
	_pass_talk = CoreContent.read_json(LINES_PATH).get("pass_talk", {})
	_pass_next = float(_pass_talk.get("first_s", 4.0))
	for g in members:
		if (not (g.has_meta("outpost") or g.has_meta("ranch")) or not is_same(members, demo.locals)) and not on_barracks(g):
			_adopt(g)              # (issue #187: the town's leaves the outposts' and ranches' locals to theirs)
	if player != null and player.has_signal("downed"):
		player.downed.connect(_on_player_downed)


## A local guard on a barracks post: the locals' barracks garrison runs it, not this.
static func on_barracks(g: NpcBody) -> bool:
	return g.has_meta("barracks_locals")


func _adopt(g: NpcBody) -> void:
	var b := GuardBrain.new(g.profile, 211 + brains.size() * 37)
	var m: Dictionary = town.get_marker(g.post_id)
	var pts: Array = town.route_points_3d(str(m.get("patrol", ""))) if m.has("patrol") else []
	b.patrol_points = pts if pts.size() >= 2 else [g.post_pos]
	if pts.size() >= 2:
		b.patrol_faces = town.route_faces_3d(str(m.patrol))    # issue #1016: a dancer turned to who she chats to
	b.set_post_facing(g.post_facing)
	brains[g] = b
	g.watches_guests = true
	g.died.connect(_on_local_died.bind(g))
	g.hit_by.connect(_on_local_hit.bind(g))


## Issue #187: a local joins after setup (the locals' guards moving into the
## barracks or an outpost), and leaves (the Remnant take the outpost back).
func add_member(g: NpcBody) -> void:
	if g == null or brains.has(g) or on_barracks(g):
		return
	if not members.has(g):
		members.append(g)
	_adopt(g)


func remove_member(g: NpcBody) -> void:
	members.erase(g)
	brains.erase(g)
	claimed.erase(g)
	# Ours no more: let go of their signals too, so they can join again (issue #1103).
	if is_instance_valid(g):
		for sig in [g.died, g.hit_by]:
			for c in (sig as Signal).get_connections():
				if (c.callable as Callable).get_object() == self:
					(sig as Signal).disconnect(c.callable)


var _alarm_in := {}                  ## what TownAlarm.update reads each tick (it keeps nothing)


func _physics_process(dt: float) -> void:
	if alarm == null or player == null:
		return
	_clock += dt
	var alive := _alive()
	var ppos := _player_pos()
	var seen := false
	var nearest := INF
	var seen_at := Vector3.INF        ## the player where seen, else a guest (LAN)
	var close := false                ## a local sees the player within remember_m
	var remember_m := alarm.n("remember_m", 15.0)
	for g in alive:
		var gt = g.guest_target()
		var tpos: Vector3 = gt.global_position if gt != null else ppos
		seen = seen or g.perception.visible
		if g.perception.visible and (gt == null or seen_at == Vector3.INF):
			seen_at = tpos
		if tpos != Vector3.INF:
			var d: float = g.global_position.distance_to(tpos)
			nearest = minf(nearest, d)
			close = close or (g.perception.visible and d <= remember_m)
	# A face they remember starts it again, but only seen up close: a glance from
	# across the street is not enough (they forget fast: memory_s).
	if not alarm.active() and alarm.remembers() and close and ppos != Vector3.INF:
		_raise("remembered")
	if not alarm.active():
		_find_bodies(alive)
	if _attacked:
		_raise("attacked")
	_attacked = false
	_alarm_in["seen"] = seen                           # issue #540: one dictionary, filled each tick
	_alarm_in["player_pos"] = seen_at if seen_at != Vector3.INF else ppos
	_alarm_in["nearest_dist"] = nearest
	_alarm_in["alive"] = alive.size()
	alarm.update(dt, _alarm_in)
	_handle(alarm.drain())
	if alarm.active():
		scared.clear()                                 # up in arms: they fight, as ever
		_noise_id = NoiseEvents.last_id()
	else:
		_hear(alive)
	for g in alive:
		var b: GuardBrain = brains[g]
		g.drawn = alarm.active() or not g.sidearm   # pistols out while the port is up in arms (a guard's rifle always is)
		if alarm.active():
			b.engage()
			b.alarm_pos = alarm.last_known
		else:
			b.alarm_pos = Vector3.INF
		var due: float = g.brain_step(dt)   # issue #541: thinner far off, none asleep (NpcRings)
		if due >= 0.0:
			_run_brain(g, due, ppos)
	if chatty and not alarm.active():
		var calm: Array = alive if scared.is_empty() else alive.filter(func(g): return not scared.has(g))
		_calm_talk(calm, ppos)
		_club_chat(calm, ppos)
		_pass_chat(calm, ppos)


func _run_brain(g: NpcBody, dt: float, ppos: Vector3) -> void:
	var b: GuardBrain = brains[g]
	var gt = g.guest_target()
	if gt != null:
		g.brief(b, gt.global_position, gt.velocity)      # LAN: the guest it is watching
	else:
		g.brief(b, ppos, player.velocity if ppos != Vector3.INF else Vector3.ZERO)
	b.update(dt)
	if b.want_cover:
		b.want_cover = false
		b.cover = _pick_cover(g, b)
	if scared.has(g):
		_cower(g, b)
	elif alarm.active() and bool(g.profile.get("noncombat", false)):
		_hunker(g, b)
	g.carry_out(b, dt)
	if b.bark != "":
		_say(g, b.bark)


func _raise(why: String) -> void:
	if not alarm.raise(why, _player_pos()):
		return
	_handle(alarm.drain())
	if why != "remembered" and standing:
		WorldState.change_standing("locals", int(cfg.get("alarm", {}).get("raise_standing", -10)),
			"Someone opened fire on the port's own people.")


## The locals' barracks went up in arms: the port fights too. No standing here;
## the barracks already took it. `provoked` false (the guards came for you only
## because you are wanted on sight): it is the guards' fight, and the port hides
## from it as from any shooting, until you hurt one of them.
func join_alarm(at: Vector3, provoked := true) -> void:
	if alarm == null:
		return
	if not provoked:
		if not alarm.active():
			for g in _alive():
				_scare(g, at)
		return
	if alarm.raise("joined", at):
		_handle(alarm.drain())


func _handle(events: Array) -> void:
	for e in events:
		match str(e.type):
			"alarm":
				alarm_t = _clock
				for g in _alive():
					g.perception.awareness = 1.0
					g.perception.noticed = true
				_say(_lead(_alive()), "alarm")
				alarm_up.emit(alarm.last_known)
				if str(e.get("why", "")) != "joined":
					_toast(TownAlarm.toast_text(place))   # joined: whoever sounded it said where
			"standing":
				var cd := float(cfg.get("alarm", {}).get("standing_cooldown_s", 120.0))
				if standing and WorldState.cooldown_ok("fled:locals", cd):
					WorldState.change_standing("locals", int(e.delta), "Someone shot up the port's locals and got away.")
			"flag":
				if standing:
					WorldState.set_flag("fled_locals_fight")
			"calm":
				for g in _alive():
					var b: GuardBrain = brains[g]
					if str(e.why) == "fled":
						g.perception.forget()      # you got away: nobody still "sees" you
					if str(e.why) == "downed":
						b.stand_down()
					else:
						b.calm()
				claimed.clear()


## True when the stall at `marker` is open for trade: its keeper (the local posted
## there, if any) is alive and the locals are not fighting. A stall with nobody
## posted at it is always open.
func vendor_open(marker: String) -> bool:
	for g in members:
		if g.post_id == marker:
			return not g.dead and not alarm.active() and not scared.has(g)
	return true


## What a closed stall's keeper says ("" if none is posted there, or they are
## dead). The same line every frame: the prompt asks each frame.
func closed_line(marker: String) -> String:
	var list: Array = lines.get("shop_closed", [])
	for g in members:
		if g.post_id == marker and not g.dead and not list.is_empty():
			return str(list[absi(hash(marker)) % list.size()])
	return ""


# ------------------------------------------------------------------ cover

## A free cover spot within the profile's cover_search_radius (none for a merchant:
## radius 0). Spots come from the garrison's grid when the town has one; without it
## the locals fight in the open. Same "returning our own spot means none" rule.
func _pick_cover(g: NpcBody, b: GuardBrain) -> Vector3:
	var c: Dictionary = g.profile.get("combat", {})
	var reach := float(c.get("cover_search_radius", 0.0))
	var garrison = demo.get("garrison")
	if reach <= 0.0 or garrison == null:
		return Vector3.INF
	var threat: Vector3 = b.target_pos if b.visible else b.last_seen
	if threat == Vector3.INF:
		threat = b.alarm_pos
	if threat == Vector3.INF:
		return Vector3.INF
	var taken: Array = []
	for other in claimed:
		if other != g and not other.dead:
			taken.append(claimed[other])
	var mine: Array = []
	for sp in garrison.spots_near(g.global_position, reach):
		var p: Vector3 = sp.pos
		if Vector2(p.x - g.global_position.x, p.z - g.global_position.z).length() <= reach:
			mine.append(sp)
	var i := CoverPicker.pick(g.global_position, threat, mine, taken,
		float(c.get("cover_min_threat_dist", 5.0)), float(c.get("cover_max_threat_dist", 30.0)))
	if i < 0:
		claimed.erase(g)
		return Vector3.INF
	var at: Vector3 = mine[i].pos
	if claimed.has(g) and (claimed[g] as Vector3).distance_to(at) < 1.2 and g.global_position.distance_to(at) < 1.5:
		claimed.erase(g)
		return Vector3.INF
	claimed[g] = at
	return at


# ------------------------------------------------------------------ a fight nearby (issue #605)

## Noises since last tick: everyone in reach goes to hide; the quiet ones get up.
func _hear(alive: Array) -> void:
	if _noise_id < 0:
		_noise_id = NoiseEvents.last_id()
	for e in NoiseEvents.after(_noise_id):
		_noise_id = maxi(_noise_id, int(e.id))
		for g in alive:
			if Scatter.hears(e, g.global_position):
				_scare(g, e.pos)
	for g in scared.keys():
		if not is_instance_valid(g) or g.dead or _clock >= float(scared[g].until):
			scared.erase(g)


## Hide `g` from a fight at `at`: to a cover spot within cover_m if it walks a
## loop, else down where it stands. Already hiding: the quiet starts again.
func _scare(g: NpcBody, at: Vector3) -> void:
	var until := _clock + Scatter.quiet_s()
	if scared.has(g):
		scared[g].until = until
		scared[g].at = at
		return
	scares += 1
	var b: GuardBrain = brains.get(g)
	var posted: bool = b == null or b.patrol_points.size() < 2 \
		or bool(g.profile.get("combat", {}).get("hold_ground", false))
	scared[g] = { "until": until, "at": at, "cover": Vector3.INF if posted else _scatter_cover(g, at) }


## A free cover spot (the garrison's grid) within cover_m of `g`, away from `at`; INF if none.
func _scatter_cover(g: NpcBody, at: Vector3) -> Vector3:
	var garrison = demo.get("garrison") if demo != null else null
	if garrison == null:
		return Vector3.INF
	var reach := float(Scatter.cfg().get("cover_m", 18.0))
	var taken: Array = []
	for other in scared:
		if scared[other].cover != Vector3.INF:
			taken.append(scared[other].cover)
	for other in claimed:
		taken.append(claimed[other])
	var mine: Array = garrison.spots_near(g.global_position, reach)
	var i := CoverPicker.pick(g.global_position, at, mine, taken, 3.0, 80.0)
	return (mine[i].pos as Vector3) if i >= 0 else Vector3.INF


## This tick's orders for someone hiding: run to cover, then crouch facing away;
## no gun, no talk.
func _cower(g: NpcBody, b: GuardBrain) -> void:
	var s: Dictionary = scared[g]
	b.fire = false
	b.aim = Vector3.INF
	b.bark = ""
	var cv: Vector3 = s.cover
	if cv != Vector3.INF and Vector2(g.global_position.x - cv.x, g.global_position.z - cv.z).length() > 0.9:
		b.go_to = cv
		b.sprint = true
		b.crouch = false
		b.face = Vector3.INF
	else:
		b.go_to = Vector3.INF
		b.sprint = false
		b.crouch = true
		b.face = g.global_position * 2.0 - (s.at as Vector3)


## Issue #1014: someone who never fights (profile "noncombat": the prison farm's
## inmates) while the alarm is up: crouched where they stand, facing away from the
## trouble; no gun, no shouting.
func _hunker(g: NpcBody, b: GuardBrain) -> void:
	b.fire = false
	b.aim = Vector3.INF
	b.bark = ""
	b.go_to = Vector3.INF
	b.sprint = false
	b.crouch = true
	var at: Vector3 = alarm.last_known
	b.face = g.global_position * 2.0 - at if at != Vector3.INF else Vector3.INF


# ------------------------------------------------------------------ events

## The player hurt someone this director speaks for who is not one of its bodies
## (a dancer on the party barge): the alarm goes up next tick, as if a member was hit.
func provoke() -> void:
	_attacked = true


## The player did something the port hates as much as a killing (stole one of
## Skrugs's own speeders): the standing hit a local's death costs (killed_standing),
## and the alarm goes up next tick, as if a local was killed.
func outrage(why: String) -> void:
	if standing:
		WorldState.change_standing("locals", int(cfg.get("alarm", {}).get("killed_standing", -8)), why)
	_attacked = true


func _on_local_hit(shooter: Node, _amount: float, g: NpcBody) -> void:
	if DroidController.by_player(shooter, player) and SilentKill.unaware_cut(g):
		_check_cut.call_deferred(g)            # issue #307: silent if the cut killed them unseen
		return
	brains[g].notify_hit()
	# Off the speeder you ride (its lasers, a seeker's or a mine's splash) it is you as much as on foot.
	if DroidController.by_player_or_ride(shooter, player) or NpcBody.is_guest(shooter):
		_attacked = true


## Issue #307: an unaware local was cut. Dead and unseen: nobody knows.
func _check_cut(g: NpcBody) -> void:
	if is_instance_valid(g) and g.dead and not SilentKill.witnessed(g, _alive()):
		return
	_attacked = true
	if is_instance_valid(g) and brains.has(g):
		brains[g].notify_hit()


## Issue #307: a local who walks within sight of a silent kill finds the body.
func _find_bodies(alive: Array) -> void:
	if unfound.is_empty():
		return
	unfound = unfound.filter(func(b): return is_instance_valid(b))
	var f := SilentKill.finder(alive, unfound)
	if f.is_empty():
		return
	unfound.erase(f[1])
	_say(f[0], "found_body" if lines.has("found_body") else "man_down")
	_attacked = true


func _on_local_died(g: NpcBody) -> void:
	kills += 1
	claimed.erase(g)
	var left0 := _alive()
	if SilentKill.unaware_cut(g) and not SilentKill.witnessed(g, left0):
		if standing:                         # issue #307: the standing hit still lands, quietly
			WorldState.change_standing("locals", int(cfg.get("alarm", {}).get("killed_standing", -8)),
				"A local was killed in the street.")
		silent_kills += 1
		unfound.append(g)
		return
	if DroidController.by_player_or_ride(g.last_hit_by, player):
		if standing:
			WorldState.change_standing("locals", int(cfg.get("alarm", {}).get("killed_standing", -8)),
				"A local was killed in the street.")
		_attacked = true
	var left := _alive()
	if not left.is_empty():
		_say(_nearest(left, g.global_position), "man_down")


func _on_player_downed() -> void:
	if alarm.active():
		_say(_lead(_alive()), "downed")
	alarm.stand_down()
	_handle(alarm.drain())


## The player died and woke in the pit (Garrison._wake_in_pit): like the guards,
## the locals forget the fight and the face, whatever happened while the player
## was out (a stray bolt landing then would have raised the alarm again).
func forgive_player() -> void:
	alarm.stand_down()
	_handle(alarm.drain())
	_attacked = false
	claimed.clear()
	for g in _alive():
		g.perception = Perception.new(g.profile.get("perception", {}))
		var b: GuardBrain = brains.get(g)
		if b != null and b.state != GuardBrain.State.PATROL and b.state != GuardBrain.State.RETURN:
			b.stand_down()


# ------------------------------------------------------------------ helpers

## A line on the HUD: the garrison's (it shows on foot and in a ship alike), else
## the gear's or the cockpit's.
func _toast(text: String, secs := 3.5) -> void:
	if demo == null:
		return
	var g = demo.get("garrison")
	if g != null and is_instance_valid(g) and g.get("hud") != null:
		g.hud.toast(text, secs)
		return
	var gear = demo.get("gear")
	if gear != null and gear.get("hud") != null:
		gear.hud.toast(text, secs)
		return
	var pilot = demo.get("pilot")
	if pilot != null and pilot.get("hud") != null:
		pilot.hud.toast(text, secs)


func _player_pos() -> Vector3:
	if player == null or not is_instance_valid(player) or player.get("piloting") == true or player.get("is_downed") == true:
		return Vector3.INF
	return player.global_position


## (Only those it runs: the town's members list is the scene's own locals, which
## also holds the locals at the outposts, each run by its outpost's Townsfolk.)
func _alive() -> Array:
	var out: Array = []
	for g in members:
		if is_instance_valid(g) and not g.dead and brains.has(g):
			out.append(g)
	return out


func _lead(among: Array) -> NpcBody:
	if among.is_empty() or player == null:
		return null
	return _nearest(among, player.global_position)


func _nearest(among: Array, at: Vector3) -> NpcBody:
	var best: NpcBody = null
	var bd := INF
	for g in among:
		var d: float = g.global_position.distance_to(at)
		if d < bd:
			bd = d
			best = g
	return best


## Calm, a local the player walks close by now and then talks of the beast or the
## native packs, one line at random from both.
func _calm_talk(alive: Array, ppos: Vector3) -> void:
	if ppos == Vector3.INF or _clock < _beast_next:
		return
	var g := _nearest(alive, ppos)
	if g == null or g.global_position.distance_to(ppos) > float(_talk_cfg.get("locals_say_m", 4.0)):
		return
	var lore := PlanetBeast.lore(demo.planet, lore_key) if not _beast_cfg.is_empty() else []
	var n := lore.size() + _nomad_lines.size()
	if n == 0:
		return
	var i := _rng.randi() % n
	var text := str(lore[i]) if i < lore.size() else str(_nomad_lines[i - lore.size()])
	_beast_next = _clock + float(_talk_cfg.get("locals_say_every_s", 30.0))
	(beast_said if i < lore.size() else nomads_said).append(text)
	g.say(_audio_tag.sub(text, "", true).strip_edges(), 4.0, false)


## Issue #392: calm, a club patron you walk close by says one of the club's
## lines (locals_lines.json "club_talk"), at most one every so often for the room.
func _club_chat(alive: Array, ppos: Vector3) -> void:
	if _club_lines.is_empty() or ppos == Vector3.INF or _clock < _club_next:
		return
	var who: Array = _club_talk.get("who", [])
	var near := alive.filter(func(g): return who.has(str(g.profile.get("id", ""))))
	var g := _nearest(near, ppos)
	if g == null or g.global_position.distance_to(ppos) > float(_club_talk.get("locals_say_m", 3.5)):
		return
	var text := str(_club_lines[_rng.randi() % _club_lines.size()])
	if club_said.size() > 0 and _club_lines.size() > 1:
		while text == str(club_said.back()):
			text = str(_club_lines[_rng.randi() % _club_lines.size()])
	_club_next = _clock + float(_club_talk.get("locals_say_every_s", 12.0))
	club_said.append(text)
	g.say(text, 3.5, false)


## Issue #1014: calm, someone with a profile "pass_talk" group you walk close by
## mutters one of its lines (locals_lines.json "pass_talk"), at most one every so
## often for the town, never the same line twice running.
func _pass_chat(alive: Array, ppos: Vector3) -> void:
	if _pass_talk.is_empty() or ppos == Vector3.INF or _clock < _pass_next:
		return
	var reach := float(_pass_talk.get("say_m", 3.5))
	var best: NpcBody = null
	var bd := reach
	for g in alive:
		if not g.profile.has("pass_talk"):
			continue
		var d: float = g.global_position.distance_to(ppos)
		if d <= bd:
			bd = d
			best = g
	if best == null:
		return
	var list: Array = _pass_talk.get(str(best.profile.pass_talk), [])
	if list.is_empty():
		return
	var text := str(list[_rng.randi() % list.size()])
	if pass_said.size() > 0 and list.size() > 1:
		while text == str(pass_said.back()):
			text = str(list[_rng.randi() % list.size()])
	_pass_next = _clock + float(_pass_talk.get("every_s", 14.0))
	pass_said.append(text)
	best.say(text, 3.5, false)


func _say(g: NpcBody, key: String) -> void:
	var list: Array = lines.get(key, [])
	if g == null or list.is_empty():
		return
	if key == _last_key and _clock - _last_key_t < 1.5:
		return
	_last_key = key
	_last_key_t = _clock
	barks_said.append(key)
	var shout_keys: Array = NpcBody.sound_cfg().get("shout_keys", [])
	g.say(str(list[_rng.randi() % list.size()]), 2.6, shout_keys.has(key))
