extends GateChase
## Issue #1102: heat in the city (the planet's `city_heat` block). The gate chase
## (GateChase) pointed at the Red Heights: steal a speeder where someone sees it
## and the guards of whoever holds the port come after you on a chase speeder
## from a stand on the Crown, a driver and a gunner, as at the home port's gate.
##
##   seen       a theft (Hijack's scenery take) counts when a guard or a local is
##              within witness_m and facing it (witness_fov_deg). Unseen, nothing.
##   the chase  seen: the holder's alarm goes up and the speeder is hot. The chase
##              speeder and its two riders are made then, on the stand (beside the
##              guard post nearest the port's middle), and ride after you: the
##              gate chase from there (shoot, pull up when you get off, a wrecked
##              one replaced after respawn_s).
##   lose them  more than escape_m away for give_up_s: they give up and go home.
##   hot        ride a hot speeder within spot_m of a guard facing it and the
##              alarm goes up again (and the chase, when they are home).
##   respray    any new paint at a tuner's bench or a seller's lot (SpeederShop)
##              cools it (cool). A hot speeder you keep is hot in the save (its
##              fit's "hot").
##   standing   each chase costs the locals chased_standing; shooting the crew is
##              the garrison's own rule.
## Heights makes one when the planet has the block; it costs nothing until the
## first theft.

var heat_cfg: Dictionary = {}
var thefts := 0                       ## speeders stolen here (traces, tests)
var witnessed := 0                    ## of those, seen
var spots := 0                        ## times a hot speeder was spotted
var armed := false                    ## the stand, its speeder and riders are made
var _spot_t := 0.0


func setup_city(town_demo, world_ground: WorldGround, block: Dictionary) -> void:
	setup(town_demo, world_ground)
	heat_cfg = block
	name = "CityHeat"


func h(key: String, fallback: float) -> float:
	return float(heat_cfg.get(key, fallback))


func _ready() -> void:
	pass                              # nothing until something is stolen (arm)


## Who holds the port: the locals while their guards stand the barracks posts,
## else the Remnant.
func _holder_here() -> String:
	var lg = demo.get("locals_garrison")
	return "locals" if lg != null and is_instance_valid(lg) else "remnant"


## The stand, its chase speeder and two riders, by the guard post nearest the
## port's middle. False with no garrison to raise.
func arm() -> bool:
	if armed:
		return true
	holder_now = _holder_here()
	var g := garrison()
	if g == null:
		return false
	var best := Vector3.INF
	for m in g.members:
		if is_instance_valid(m) and not m.dead:
			var at: Vector3 = m.post_pos if "post_pos" in m else m.global_position
			if best == Vector3.INF or Vector2(at.x, at.z).length() < Vector2(best.x, best.z).length():
				best = at
	if best == Vector3.INF:
		return false
	var side := Vector3(best.x, 0.0, best.z).normalized() if Vector2(best.x, best.z).length() > 1.0 else Vector3.RIGHT
	var at := best + side * h("stand_out_m", 6.0)
	if ground != null and ground.terrain != null:
		at.y = ground.terrain.height_at(at.x, at.z)
	home = Transform3D(Basis(Vector3.UP, atan2(-side.x, -side.z)), at)
	_spawn_chaser()
	_spawn_riders()
	armed = true
	return true


func _spawn_riders() -> void:
	var ids: Array = heat_cfg.get("riders", [])
	if ids.is_empty():
		super._spawn_riders()
		return
	riders.clear()
	_joined = false
	var side := home.basis.x
	for i in ids.size():
		var soldier: Dictionary = demo._content().get_soldier(str(ids[i]))
		if soldier.is_empty():
			continue
		var at := home.origin + side * (3.0 if i == 0 else -3.0)
		riders.append(demo.make_npc(soldier, at, _yaw(), "city_heat/%d" % i, "npc:city_heat/%d" % i, self))


# ------------------------------------------------------------------ thefts

## Speeder `s` was just stolen at `at` (Hijack). Seen: hot, and the alarm.
func on_theft(s: SpeederNode, at: Vector3) -> bool:
	thefts += 1
	if seen_by(at) == null:
		return false
	witnessed += 1
	set_hot(s, true)
	_alarm(at, "speeder_stolen")
	_toast(_line("seen"))
	return true


## Whoever sees `at` now: a guard of the port's or a local on the street, alive,
## within witness_m and facing it (not the one thrown off it). null: nobody.
func seen_by(at: Vector3, reach := -1.0, guards_only := false) -> NpcBody:
	var r := h("witness_m", 30.0) if reach < 0.0 else reach
	var half := deg_to_rad(h("witness_fov_deg", 140.0)) * 0.5
	var who: Array = []
	var g := garrison() if armed else _any_garrison()
	if g != null:
		who.append_array(g.members)
	if not guards_only:
		who.append_array(demo.locals)
		var hj = demo.get("hijack")
		if hj != null:
			who = who.filter(func(b): return not hj.drivers.has(b))
		var hs = demo.get("heights")
		if hs != null:
			for e in hs.centres:
				var life = e.get("life")
				if life != null and is_instance_valid(life):
					who.append_array(life.walkers.values())
					who.append_array(life.people)
	for b in who:
		if not is_instance_valid(b) or not (b is NpcBody) or b.dead or riders.has(b):   # (validity first: `is` on a freed one is an error)
			continue
		var rel: Vector3 = at - b.global_position
		if rel.length() > r or rel.length() < 0.1:
			continue
		var fwd: Vector3 = -(b as Node3D).global_transform.basis.z
		if fwd.dot(rel.normalized()) >= cos(half):
			return b
	return null


func _any_garrison() -> Garrison:
	holder_now = _holder_here()
	return garrison()


func _alarm(at: Vector3, why: String) -> void:
	if not arm():
		return
	var g := garrison()
	if g != null:
		g._raise(why, at)


## Is `s` hot: marked so this visit, or kept with a hot fit.
func is_hot(s: SpeederNode) -> bool:
	if s == null or not is_instance_valid(s):
		return false
	if bool(s.get_meta("hot", false)):
		return true
	var post = demo.get("speeder_post")
	return post != null and post.speeders.has(s) and bool(post.fit_for(int(s.get_meta("slot", 0))).get("hot", false))


static func set_hot(s: SpeederNode, on: bool) -> void:
	if s == null or not is_instance_valid(s):
		return
	if on:
		s.set_meta("hot", true)
	elif s.has_meta("hot"):
		s.remove_meta("hot")
	var post = s.demo.get("speeder_post") if s.demo != null else null
	if post != null and post.speeders.has(s):
		var fit: Dictionary = post.fit_for(int(s.get_meta("slot", 0)))
		if on:
			fit["hot"] = true
		else:
			fit.erase("hot")


## A respray (SpeederShop): `s` is not hot any more. True if it was.
static func cool(s: SpeederNode) -> bool:
	var was := bool(s.get_meta("hot", false)) if s != null and is_instance_valid(s) else false
	var post = s.demo.get("speeder_post") if s != null and s.demo != null else null
	if post != null and post.speeders.has(s):
		was = was or bool(post.fit_for(int(s.get_meta("slot", 0))).get("hot", false))
	set_hot(s, false)
	return was


func _line(key: String) -> String:
	return str(heat_cfg.get("lines", {}).get(key, ""))


# ------------------------------------------------------------------ frame

func tick(dt: float) -> void:
	if not armed:
		return
	var was := state
	super.tick(dt)
	if was != State.CHASE and state == State.CHASE:
		WorldState.change_standing("locals", int(h("chased_standing", -3)), _line("standing"))
	_spot_t -= dt
	if _spot_t > 0.0 or state == State.CHASE or state == State.PULL_UP:
		return
	_spot_t = 0.5
	var p = demo._player
	if p == null or not (p.vehicle is SpeederNode) or not p.vehicle.riding or not is_hot(p.vehicle):
		return
	var at: Vector3 = p.vehicle.model.position
	if seen_by(at, h("spot_m", 25.0), true) != null and not alarm_up():
		spots += 1
		_alarm(at, "speeder_spotted")
		_toast(_line("spotted"))
		if state == State.RETURN:
			state = State.IDLE            # home or not, after you again
