class_name PlanetBeast
extends StaticBody3D
## A planet's beast (issue #220; a monstrosity since #266): a giant armoured
## beetle-centipede that crawls about the desert, its long body of legged
## segments following its head's own path over the dunes. Every planet may have one, named in its own file
## (content/core/planets/<id>.json, a "beast" block: name, home, what the locals
## say of it); the numbers every beast shares are content/core/hazards/beast.json,
## and the planet's block may override any of them.
##
##   wander   it has nowhere to be: it crawls in long, lazy curves (never tighter
##            than min_turn_radius_m, so its body never coils over itself) and its
##            pace changes now and then, with no pull toward or away from the town;
##            only a loose leash round its own home spot turns it back if it strays.
##            If it still ends up milling about one spot (stuck_window_s spent
##            covering less than stuck_net_frac of the ground it walked), it picks
##            the way out, away from where it has been, and holds it for a while
##   touch    dead on the spot, whatever your health (on foot, or a speeder into it)
##   hurt     it has hp (1000) and takes bolts and blades like anything else. Hurt
##            by the player, it chases them, faster than a run, until they are
##            chase_give_up_m (1 km) away or dead, then goes back to wandering
##   dead     it sinks into a puddle and stays dead: WorldState flag
##            beast_slain_<planet id>, so it is not built again and the locals know
##
## Now and then it farts: a sound and a puff from its tail end.
##
## Its shell is weathered desert rock (beast_shell.gdshader: strata, cracks, sand
## on its back) and its eyes glow, brighter when it chases, out when it dies.
##
## It rides the ground (WorldGround: the home planet's ball), moved here rather
## than by physics. Its head and every segment are solid to bolts and blades
## (layer 4, "enemies") but nothing collides with it: touching any of it kills.
##
## Issue #402: in a LAN guest's game on the host's planet it is a copy of the
## host's (net_copy): its head goes where the host's goes (net_hear) and its body
## follows the trail as ever; touching it still kills you in your own game. Hits
## from you go to the host's (net_hit) and it dies when the host's does (net_die).
##
## Issue #914: in the host's game a guest's hit (NetWorld.beast_hit, with their
## body) sets it chasing too. It goes after the nearest of those who hurt it (you
## or a guest), gives up by that one's distance, and drops each who goes down.

signal killed_player
signal farted
signal provoked
signal gave_up
signal slain
signal unstuck

const DATA := "res://content/core/hazards/beast.json"
const SHELL := preload("res://src/systems/look/shaders/beast_shell.gdshader")
const LAYER_ENEMIES := 1 << 3
const TRAIL_STEP := 0.5

var demo                              ## town_demo.gd
var ground: WorldGround
var player: CharacterBody3D
var planet_id := ""
## Issue #612: the flag it dies under ("" = the planet's own, beast_slain_<planet>).
## A race's track beast is "<planet>_track", so killing it leaves the planet's
## beast alive (and the planet's beast's flag never touches it).
var slain_key := ""
var cfg: Dictionary = {}              ## the species defaults with the planet's block laid over
var beast_name := "the beast"
var radius := 3.6
var hp := 1000.0
var max_hp := 1000.0
var dead := false
var chasing := false
var home := Vector3.ZERO
var heading := Vector3.FORWARD        ## along the ground
var speed := 2.0
var kills := 0
var farts := 0
var hits_taken := 0
var travelled := 0.0                  ## metres crawled (traces)
var unsticks := 0                     ## times it found itself milling about and walked out
var _rng := RandomNumberGenerator.new()
var _ball: Node3D                     ## the head
var _mat: Material                    ## the carapace (armour plates): stone, or plain chitin with the look off
var _shell_mat: Material
var _leg_mat: Material
var _eye_mat: StandardMaterial3D
var _eye_core_mat: StandardMaterial3D
var _eye_light: OmniLight3D
var _curve := 0.0                     ## 1/m: how hard it is turning now (+ = to its left)
var _curve_want := 0.0
var _curve_left := 0.0
var _unstick_left := 0.0
var _unstick_dir := Vector3.ZERO
var _look_left := 0.0                 ## issue #700: s to the next look ahead
var _look_far := false                ## the looks take turns: half a body ahead, then a whole one
var _avoid_left := 0.0                ## s more turning away from what is ahead
var _avoid_dir := Vector3.ZERO
var avoids := 0                       ## times it turned away from something ahead (tests)
var _track: Array = []                ## [ground point, travelled] once a second, oldest first (stuck check)
var _track_left := 0.0
var segments: Array = []              ## { node, r, shape }: the body, head to tail
var _legs: Array = []                 ## every leg's hip
var _mandibles: Array = []
var _antennae: Array = []
var _teeth: Array = []                ## issue #878: the worm's tooth pivots
var _maw: Node3D                      ## issue #878: the worm's ring of teeth
var _trail: Array[Vector3] = []       ## ground points the head has walked, newest first
var _pose_tick := 0                   ## speeder race lag: far off, the body is posed every 2nd or 4th tick
var _head_ground := Vector3.ZERO
var _sink := 0.0                      ## 0 alive .. 1 slumped dead
var _shape: CollisionShape3D
var _speed_left := 0.0
var _fart_left := 10.0
var _squash := 0.0
var _t := 0.0
var _wake_left := -1.0
var _sfx: AudioStreamPlayer3D
var net_copy := false                 ## issue #402: a LAN guest's copy of the host's beast
var net_hit: Callable                 ## (amount) -> your hit on the copy, for the host's game
var _net_at := Vector3.INF            ## where the host's head is on the ground
var _net_vel := Vector3.ZERO
var _net_t := 0.0
## Issue #914: who it chases: the player and (LAN host) guests' bodies that hurt it.
var chasers: Array = []


static func defaults() -> Dictionary:
	var f := FileAccess.open(DATA, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f != null else null
	return d if d is Dictionary else {}


## The planet's beast (a built planet, PlanetGen.build): the defaults with its
## "beast" block laid over, or {} if it has none.
static func config(planet: Dictionary) -> Dictionary:
	var own: Dictionary = planet.get("beast", {})
	if own.is_empty():
		return {}
	var c := defaults()
	for k in own:
		if k == "lines" and c.get("lines") is Dictionary:
			var l: Dictionary = (c.lines as Dictionary).duplicate()
			l.merge(own.lines, true)
			c.lines = l
		else:
			c[k] = own[k]
	return c


static func slain_flag(id: String) -> String:
	return "beast_slain_" + id


static func is_slain(id: String) -> bool:
	return WorldState.has_flag(slain_flag(id))


## Whether the planet has a beast still alive to build.
static func lives_on(planet: Dictionary) -> bool:
	return not config(planet).is_empty() and not is_slain(str(planet.get("id", "")))


## What the locals say of the planet's beast (its "lore", or "lore_slain" once it
## is dead), [] if it has none. Issue #878: `town` (a place's folk, "port" for the
## port town's own locals) puts that town's own lines first ("locals_say": town ->
## lines, ghosts and curses as much as the beast), while the beast lives.
static func lore(planet: Dictionary, town := "") -> Array:
	var c := config(planet)
	if c.is_empty():
		return []
	if is_slain(str(planet.get("id", ""))):
		return c.get("lore_slain", c.get("lore", []))
	var own: Array = c.get("locals_say", {}).get(town, []) if town != "" else []
	return own + c.get("lore", [])


## One line for an AI character's briefing: the beast, by name, and what is said of it.
static func brief(planet: Dictionary) -> String:
	var c := config(planet)
	if c.is_empty():
		return ""
	var nm := str(c.get("name", "the beast"))
	var said := " ".join(PackedStringArray(lore(planet)))
	if is_slain(str(planet.get("id", ""))):
		return "THIS PLANET'S BEAST: %s, %s. Word is someone killed it. What people say: %s" % [nm, str(c.get("what_slain", c.get("what", "a giant beast"))), said]
	return "THIS PLANET'S BEAST: %s, %s. What people say: %s" % [nm, str(c.get("what", "a giant beast")), said]


func setup(town_demo, world_ground: WorldGround, planet: Dictionary) -> void:
	demo = town_demo
	ground = world_ground
	player = demo._player
	planet_id = str(planet.get("id", ""))
	cfg = config(planet)
	beast_name = str(cfg.get("name", cfg.get("label", "the beast")))
	radius = float(cfg.get("radius", 3.6))
	max_hp = float(cfg.get("hp", 1000))
	hp = max_hp
	_rng.seed = 220
	name = "PlanetBeast"
	collision_layer = LAYER_ENEMIES
	collision_mask = 0


func _ready() -> void:
	var h: Array = cfg.get("home", [520, 720])
	home = _surface(Vector2(float(h[0]), float(h[1])))
	heading = _flat(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)), home).normalized()
	_new_pace()
	_fart_left = _range("fart_every_s", 9.0, 26.0)
	_build_look()
	_shape = CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = radius
	_shape.shape = sph
	add_child(_shape)
	_place(home)
	_pose()
	var path := str(cfg.get("fart_sound", ""))
	_sfx = AudioStreamPlayer3D.new()
	if path != "" and ResourceLoader.exists(path):
		_sfx.stream = load(path)
	_sfx.unit_size = 16.0
	_sfx.max_distance = 220.0
	add_child(_sfx)


func _range(key: String, a: float, b: float) -> float:
	var r: Array = cfg.get(key, [a, b])
	return _rng.randf_range(float(r[0]), float(r[1]))


## A line from the data with its name put in ("" if there is none).
func line(key: String) -> String:
	return str(cfg.get("lines", {}).get(key, "")).replace("{name}", beast_name)


# ------------------------------------------------------------------ ground

func _surface(m: Vector2) -> Vector3:
	var sp := ground.sphere() if ground != null else null
	if sp != null:
		return sp.surface_at(m.x, m.y)
	var hgt := ground.terrain.height_at(m.x, m.y) if ground != null and ground.terrain != null else 0.0
	return Vector3(m.x, hgt, m.y)


func _up(p: Vector3) -> Vector3:
	return ground.up_at(p) if ground != null else Vector3.UP


func _flat(v: Vector3, at: Vector3) -> Vector3:
	var u := _up(at)
	return v - u * v.dot(u)


## The sand under (about) `at`: the terrain only, never a rock, a roof or a wreck
## (issue #700: with them in it stepped up onto whatever it crawled into).
func _ground_at(at: Vector3) -> Vector3:
	if ground == null:
		return Vector3(at.x, 0.0, at.z)
	var sp := ground.sphere()
	if sp != null:
		var q := at + _up(at) * 6.0
		return q - _up(q) * sp.height_above_ground(q)
	var hgt := ground.terrain.height_at(at.x, at.z) if ground.terrain != null else 0.0
	return Vector3(at.x, hgt, at.z)


# ------------------------------------------------------------------ look

## Issue #266: a giant armoured beetle-centipede. A beetle's head (horn, curved
## mandibles, antennae, glowing eyes) and a long body of armoured segments, each
## with a pair of walking legs, that follows the head's own path over the dunes.
func _build_look() -> void:
	if is_worm():
		_build_worm()
		return
	var lk: Dictionary = cfg.get("look", {})
	_mat = _stone("carapace", Color(str(lk.get("carapace", cfg.get("color", "#5a4632")))), 0.3, 0.35)
	_shell_mat = _stone("shell", Color(str(lk.get("shell", "#a07f55"))), 0.0, 0.7)
	_leg_mat = _stone("legs", Color(str(lk.get("legs", "#3a2d22"))), 0.2, 0.45)
	var bone := _stone("mandibles", Color(str(lk.get("mandibles", "#d8c7a0"))), 0.0, 0.3)
	var eyes: Dictionary = lk.get("eyes", {})
	var glow := Color(str(cfg.get("glow", "#c07aff")))
	var pupil := _eye_mats(glow, eyes)
	var r := radius
	# ---- the head (forward is -Z)
	_ball = Node3D.new()
	_ball.name = "Head"
	add_child(_ball)
	_ball.top_level = true
	_sphere(_ball, r * 0.95, Vector3(1.15, 0.75, 1.0), Vector3.ZERO, _mat)
	_sphere(_ball, r * 0.62, Vector3(1.2, 0.8, 1.0), Vector3(0, -0.2 * r, -0.62 * r), _shell_mat)
	for sx in [-1.0, 1.0]:
		# Eyes: a glowing orb with a white-hot core and a slit pupil; a smaller pair above.
		for e in [[0.17, Vector3(sx * 0.5 * r, 0.12 * r, -0.72 * r)], [0.1, Vector3(sx * 0.3 * r, 0.3 * r, -0.8 * r)]]:
			var er: float = r * float(e[0])
			var at: Vector3 = e[1]
			var out := Vector3(sx * 0.45, 0.15, -1.0).normalized()
			_eye(_ball, er, at, out, pupil)
		# Mandibles: curved pincers that open and close.
		var m := Node3D.new()
		m.name = "Mandible"
		m.position = Vector3(sx * 0.45 * r, -0.35 * r, -0.85 * r)
		_ball.add_child(m)
		_mandibles.append(m)
		var pts := [Vector3.ZERO, Vector3(sx * 0.35 * r, 0, -0.6 * r), Vector3(sx * 0.18 * r, 0, -1.2 * r), Vector3(-sx * 0.25 * r, -0.05 * r, -1.5 * r)]
		for i in 3:
			_limb(m, pts[i], pts[i + 1], r * (0.16 - 0.045 * i), r * (0.12 - 0.045 * i), bone)
		for i in 3:
			var at: Vector3 = (pts[1] as Vector3).lerp(pts[2], i / 2.0)
			_limb(m, at, at + Vector3(-sx * 0.22 * r, 0, -0.05 * r), r * 0.05, 0.0, bone)
		# Antennae: long, jointed, swaying.
		var a := Node3D.new()
		a.name = "Antenna"
		a.position = Vector3(sx * 0.35 * r, 0.45 * r, -0.6 * r)
		_ball.add_child(a)
		_antennae.append(a)
		var ap := [Vector3.ZERO, Vector3(sx * 0.5 * r, 0.9 * r, -0.6 * r), Vector3(sx * 1.1 * r, 1.4 * r, -1.6 * r), Vector3(sx * 1.6 * r, 1.3 * r, -2.6 * r)]
		for i in 3:
			_limb(a, ap[i], ap[i + 1], r * (0.06 - 0.015 * i), r * (0.045 - 0.015 * i), _leg_mat)
	_limb(_ball, Vector3(0, 0.45 * r, -0.5 * r), Vector3(0, 1.3 * r, -1.5 * r), r * 0.2, 0.0, bone)   # the horn
	_add_eye_light(glow, eyes, Vector3(0, 0.15 * r, -1.2 * r))
	# ---- the body: segments, each with a pair of legs
	var n := int(cfg.get("segments", 14))
	for i in n:
		var f := float(i) / maxf(1.0, n - 1.0)
		var sr := r * lerpf(0.85, float(cfg.get("tail_scale", 0.45)), f)
		var seg := Node3D.new()
		seg.name = "Seg%d" % i
		add_child(seg)
		seg.top_level = true
		_sphere(seg, sr, Vector3(1.35, 0.7, 1.15), Vector3.ZERO, _shell_mat)
		_sphere(seg, sr * 1.05, Vector3(1.4, 0.4, 0.95), Vector3(0, 0.32 * sr, 0.1 * sr), _mat)
		for sx in [-0.45, 0.45]:
			_limb(seg, Vector3(sx * sr, 0.6 * sr, 0), Vector3(sx * sr * 1.2, 1.15 * sr, 0.45 * sr), sr * 0.12, 0.0, _mat)
		for sx in [-1.0, 1.0]:
			var hip := Node3D.new()
			hip.name = "Leg%d" % (0 if sx < 0 else 1)
			hip.position = Vector3(sx * 1.1 * sr, -0.1 * sr, 0)
			hip.set_meta("side", sx)
			seg.add_child(hip)
			var knee := Vector3(sx * 0.8 * sr, 0.75 * sr, 0)
			var foot := Vector3(sx * 1.35 * sr, -0.9 * sr, -0.15 * sr)
			_limb(hip, Vector3.ZERO, knee, sr * 0.13, sr * 0.1, _leg_mat)
			_limb(hip, knee, foot, sr * 0.1, sr * 0.03, _leg_mat)
			_legs.append(hip)
		if i == n - 1:
			for sx in [-1.0, 1.0]:     # tail spikes
				_limb(seg, Vector3(sx * 0.3 * sr, 0.1 * sr, 0.6 * sr), Vector3(sx * 0.9 * sr, 0.4 * sr, 2.4 * sr), sr * 0.12, 0.0, _mat)
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = sr * 1.1
		cs.shape = sph
		add_child(cs)
		segments.append({ "node": seg, "r": sr, "shape": cs })
	_seed_trail()

## Issue #878: the eye materials (glow and white-hot core, kept for the pose's
## pulse) and the pupil's, for any kind of beast.
func _eye_mats(glow: Color, eyes: Dictionary) -> StandardMaterial3D:
	_eye_mat = _glow_mat(glow, float(eyes.get("energy", 4.0)))
	_eye_core_mat = _glow_mat(glow.lerp(Color.WHITE, float(eyes.get("core_white", 0.6))), float(eyes.get("core_energy", 9.0)))
	var pupil := StandardMaterial3D.new()
	pupil.albedo_color = Color(str(eyes.get("pupil", "#120a06")))
	pupil.roughness = 0.2
	return pupil


## One eye (issue #266, shared by the worm, issue #878): a glowing orb of radius
## `er` at `at`, a white-hot core toward `out`, and a slit pupil on top.
func _eye(parent: Node3D, er: float, at: Vector3, out: Vector3, pupil: Material) -> void:
	_sphere(parent, er, Vector3.ONE, at, _eye_mat)
	_sphere(parent, er * 0.54, Vector3.ONE, at + out * er * 0.5, _eye_core_mat)
	var slit := _sphere(parent, er * 0.5, Vector3.ONE, at + out * er * 0.98, pupil)
	slit.basis = Basis.looking_at(out, Vector3.UP) * Basis.from_scale(Vector3(0.16, 1.5, 0.3))


## The eyes light what is in front of them (the jaws, the sand) at dusk and night.
func _add_eye_light(glow: Color, eyes: Dictionary, at: Vector3) -> void:
	if not _looks():
		return
	_eye_light = OmniLight3D.new()
	_eye_light.name = "EyeGlow"
	_eye_light.light_color = glow
	_eye_light.light_energy = float(eyes.get("light", 1.6))
	_eye_light.omni_range = radius * float(eyes.get("light_range_r", 3.5))
	_eye_light.shadow_enabled = false
	_eye_light.position = at
	_ball.add_child(_eye_light)


## Issue #878: what kind of beast the data asks for ("beetle", the default, or
## "worm").
func is_worm() -> bool:
	return str(cfg.get("kind", "beetle")) == "worm"


## Issue #878: a giant sand worm, made of simple shapes in the beast's rock
## shell. A round head with a maw ringed by two rows of cone teeth (they splay
## open and shut, and the ring slowly turns), the beetle's glowing eyes in two
## pairs above it, and a long body of round segments, each a ball and a ridged
## band (about twice the beetle's segments, no legs), tapering to the tail.
func _build_worm() -> void:
	var lk: Dictionary = cfg.get("look", {})
	_mat = _stone("carapace", Color(str(lk.get("carapace", cfg.get("color", "#5a4632")))), 0.3, 0.35)
	_shell_mat = _stone("shell", Color(str(lk.get("shell", "#a07f55"))), 0.0, 0.7)
	_leg_mat = _mat
	var bone := _stone("mandibles", Color(str(lk.get("teeth", lk.get("mandibles", "#d8c7a0")))), 0.0, 0.3)
	var throat := StandardMaterial3D.new()
	throat.albedo_color = Color(str(lk.get("throat", "#0e0303")))
	throat.roughness = 0.9
	var eyes: Dictionary = lk.get("eyes", {})
	var glow := Color(str(cfg.get("glow", "#c07aff")))
	var pupil := _eye_mats(glow, eyes)
	var r := radius
	var mw: Dictionary = cfg.get("maw", {})
	# ---- the head (forward is -Z): one round ball, the throat a dark disc in front
	_ball = Node3D.new()
	_ball.name = "Head"
	add_child(_ball)
	_ball.top_level = true
	_sphere(_ball, r, Vector3(1.0, 1.0, 1.1), Vector3.ZERO, _shell_mat)
	_sphere(_ball, r * 0.7, Vector3(1.0, 1.0, 0.3), Vector3(0, 0, -0.95 * r), throat)
	var maw := Node3D.new()
	maw.name = "Maw"
	maw.position = Vector3(0, 0, -0.9 * r)
	_ball.add_child(maw)
	_maw = maw
	# The lip: a ring of knobs round the throat.
	var knobs := int(mw.get("lip_knobs", 16))
	for i in knobs:
		var a := TAU * i / knobs
		_sphere(maw, r * 0.13, Vector3.ONE, Vector3(cos(a), sin(a), 0) * r * 0.8, _mat)
	# The teeth: rings of cones from the lip, leaning in toward the throat.
	for ring in mw.get("rings", [{ "teeth": 14, "base_r": 0.72, "tip_r": 0.3, "len": 0.55, "thick": 0.09, "back": 0.0 },
			{ "teeth": 9, "base_r": 0.5, "tip_r": 0.1, "len": 0.55, "thick": 0.1, "back": 0.1 }]):
		var nt := int(ring.get("teeth", 12))
		var off := 0.5 if float(ring.get("back", 0.0)) > 0.0 else 0.0     # an inner row sits between the outer row's teeth
		for i in nt:
			var a := TAU * (i + off) / nt
			var rd := Vector3(cos(a), sin(a), 0)
			var tg := Vector3(-sin(a), cos(a), 0)
			var piv := Node3D.new()
			piv.name = "Tooth"
			piv.basis = Basis(tg, rd, tg.cross(rd))   # +Z is forward out of the maw
			piv.position = rd * r * float(ring.get("base_r", 0.7)) + Vector3(0, 0, float(ring.get("back", 0.0)) * r)
			maw.add_child(piv)
			piv.set_meta("rest", piv.basis)
			var tip := Vector3(0, (float(ring.get("tip_r", 0.3)) - float(ring.get("base_r", 0.7))) * r, float(ring.get("len", 0.5)) * r)
			_limb(piv, Vector3.ZERO, tip, r * float(ring.get("thick", 0.08)), 0.0, bone)
			_teeth.append(piv)
	# The eyes: the beetle's, two pairs high on the head over the lip.
	for sx in [-1.0, 1.0]:
		for e in [[0.18, Vector3(sx * 0.45 * r, 0.72 * r, -0.56 * r)], [0.11, Vector3(sx * 0.24 * r, 0.9 * r, -0.36 * r)]]:
			_eye(_ball, r * float(e[0]), e[1], Vector3(sx * 0.45, 0.6, -1.0).normalized(), pupil)
	_add_eye_light(glow, eyes, Vector3(0, 0.3 * r, -1.4 * r))
	# ---- the body: round segments, a ball and a ridged band each, no legs
	var n := int(cfg.get("segments", 28))
	for i in n:
		var f := float(i) / maxf(1.0, n - 1.0)
		var sr := r * lerpf(0.9, float(cfg.get("tail_scale", 0.4)), f)
		var seg := Node3D.new()
		seg.name = "Seg%d" % i
		add_child(seg)
		seg.top_level = true
		_sphere(seg, sr, Vector3(1.0, 0.95, 1.2), Vector3.ZERO, _shell_mat)
		_sphere(seg, sr * 1.06, Vector3(1.06, 1.0, 0.42), Vector3(0, 0.02 * sr, 0.45 * sr), _mat)
		if i == n - 1:
			_limb(seg, Vector3(0, 0, 0.8 * sr), Vector3(0, 0.2 * sr, 2.6 * sr), sr * 0.5, 0.0, _mat)    # the tail's point
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = sr * 1.1
		cs.shape = sph
		add_child(cs)
		segments.append({ "node": seg, "r": sr, "shape": cs })
	_seed_trail()


## Issue #878: how many legs it has (the worm has none).
func leg_count() -> int:
	return _legs.size()


## Issue #878: how many teeth ring its maw (the beetle has none).
func tooth_count() -> int:
	return _teeth.size()


func _looks() -> bool:
	return demo != null and bool(demo.get("use_look"))


## One part's shell: weathered stone (beast_shell.gdshader) in the part's colour,
## with its strata, cracks and lumps from the data's look.stone block; plain
## chitin where the look is off (headless runs), as cheap as it was.
func _stone(part: String, c: Color, metal: float, rough: float) -> Material:
	if not _looks():
		return _chitin(c, metal, rough)
	var st: Dictionary = cfg.get("look", {}).get("stone", {})
	var p: Dictionary = st.get(part, {})
	var dust := Color(str(st.get("dust", "#d3ad78")))
	var m := ShaderMaterial.new()
	m.shader = SHELL
	m.set_shader_parameter("noise_tex", LookEnvironment.make_noise_texture(512, 7, 0.012))
	m.set_shader_parameter("rock_a", c.darkened(0.25))
	m.set_shader_parameter("rock_b", c.lerp(dust, 0.35))
	m.set_shader_parameter("rock_dark", c.darkened(0.62))
	m.set_shader_parameter("dust", dust)
	m.set_shader_parameter("strata", float(p.get("strata", 3.0)))
	m.set_shader_parameter("cracks", float(p.get("cracks", 1.0)))
	m.set_shader_parameter("bump", float(p.get("bump", 1.0)))
	m.set_shader_parameter("dust_amount", float(p.get("dust", 1.0)))
	var sp := ground.sphere() if ground != null else null
	if sp != null:
		m.set_shader_parameter("planet_center", sp.center)
		m.set_shader_parameter("planet_radius", sp.radius)
	return m


## Lit, with a dark body: unshaded would drop the emission, so it would never
## get bright enough for the glow to bloom.
static func _glow_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c.darkened(0.7)
	m.roughness = 0.25
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.set_meta("energy", energy)
	return m


static func _chitin(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.4
	return m


static func _sphere(parent: Node3D, r: float, sc: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	return LookMeshKit.mi(parent, LookMeshKit.ball(r, 24, 12), mat, at, Basis.from_scale(sc))


## A tapered rod from a to b (r0 at a, r1 at b).
static func _limb(parent: Node3D, a: Vector3, b: Vector3, r0: float, r1: float, mat: Material) -> MeshInstance3D:
	var d := b - a
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.height = maxf(d.length(), 0.001)
	cm.bottom_radius = r0
	cm.top_radius = r1
	cm.radial_segments = 8
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = (a + b) * 0.5
	if d.length() > 0.0001:
		var dir := d.normalized()
		mi.basis = Basis(Quaternion(Vector3.UP, dir)) if dir.dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)
	parent.add_child(mi)
	return mi


# ------------------------------------------------------------------ the body follows the head

## The path the head has walked (ground points, newest first), straight out
## behind it at the start.
func _seed_trail() -> void:
	_trail.clear()
	for i in int(_body_len() / TRAIL_STEP) + 6:
		_trail.append(_ground_at(home - heading * (i + 1) * TRAIL_STEP))
	_head_ground = home


func _body_len() -> float:
	return float(cfg.get("segment_gap", 3.2)) * (int(cfg.get("segments", 14)) + 1) + radius


func _push_trail(g: Vector3) -> void:
	_head_ground = g
	if _trail.is_empty() or g.distance_to(_trail[0]) >= TRAIL_STEP:
		_trail.push_front(g)
		var keep := int(_body_len() / TRAIL_STEP) + 6
		if _trail.size() > keep:
			_trail.resize(keep)


## Lay the segments along the trail, legs stepping in a wave; the head turns to
## its heading, mandibles working, antennae swaying.
func _pose() -> void:
	if _ball == null:
		return
	var up := _up(global_position)
	var pitch := 0.08 * sin(_t * 1.7) - 0.5 * _sink
	if is_worm() and chasing and not dead:
		pitch += float(cfg.get("rear_chase", 0.3))       # issue #878: it rears its maw at you
	var fwd := (heading * cos(pitch) + up * sin(pitch)).normalized()
	_ball.global_transform = Transform3D(Basis.looking_at(fwd, up), global_position)
	var open := 1.0 if dead else 0.5 + 0.5 * sin(_t * (3.0 if chasing else 1.3))
	for m in _mandibles:
		(m as Node3D).rotation = Vector3(0, signf((m as Node3D).position.x) * (-0.15 + 0.55 * open), 0)
	for tooth in _teeth:          # issue #878: the worm's teeth splay open and shut
		(tooth as Node3D).basis = (tooth.get_meta("rest") as Basis) * Basis(Vector3.RIGHT, -0.5 * open)
	if _maw != null:
		_maw.rotation.z = _t * float(cfg.get("maw", {}).get("turn", 0.35)) * (1.0 - _sink)
	for i in _antennae.size():
		(_antennae[i] as Node3D).rotation = Vector3(0.2 * sin(_t * 1.1 + i), 0.15 * sin(_t * 0.7 + i * 2.0), 0) * (1.0 - _sink)
	# The eyes smoulder, flare when it chases, and go out as it dies.
	var eyes: Dictionary = cfg.get("look", {}).get("eyes", {})
	var glow := (1.0 + float(eyes.get("pulse", 0.15)) * sin(_t * 2.3)) * (float(eyes.get("chase", 1.7)) if chasing else 1.0) * (1.0 - _sink)
	for em in [_eye_mat, _eye_core_mat]:
		if em != null:
			(em as StandardMaterial3D).emission_energy_multiplier = float(em.get_meta("energy", 1.0)) * glow
	if _eye_light != null:
		_eye_light.light_energy = float(eyes.get("light", 1.6)) * glow
	# Walk the trail once, placing each segment its gap further back.
	var gap := float(cfg.get("segment_gap", 3.2))
	var want := radius * 0.9
	var prev := _head_ground
	var acc := 0.0
	var ti := 0
	var pts: Array[Vector3] = []
	for s in segments:
		var p := prev
		while ti < _trail.size():
			var q: Vector3 = _trail[ti]
			var d := prev.distance_to(q)
			if acc + d >= want:
				p = prev.lerp(q, (want - acc) / maxf(d, 0.0001))
				break
			acc += d
			prev = q
			p = q
			ti += 1
		pts.append(p + _up(p) * (float(s.r) * (1.0 - 0.65 * _sink) + _roll(pts.size(), float(s.r))))
		want += gap
	var stride := float(cfg.get("stride_m", 4.0))
	for i in segments.size():
		var s: Dictionary = segments[i]
		var ahead: Vector3 = global_position if i == 0 else pts[i - 1]
		var tan := ahead - pts[i]
		var u := _up(pts[i])
		var node: Node3D = s.node
		if tan.length() < 0.01 or absf(tan.normalized().dot(u)) > 0.95:
			# Bunched up (or the body runs straight up): keep facing the way it was,
			# rather than snapping round to the head's heading every frame.
			tan = _flat(-node.global_basis.z, pts[i])
			if tan.length() < 0.01:
				tan = heading
		node.global_transform = Transform3D(Basis.looking_at(tan.normalized(), u), pts[i])
		if i == segments.size() - 1:
			node.scale = Vector3.ONE * (1.0 + 0.25 * _squash)
		(s.shape as CollisionShape3D).position = pts[i] - global_position
		for leg in node.get_children():
			if str(leg.name).begins_with("Leg"):
				var side: float = leg.get_meta("side", 1.0)
				var ph := travelled / stride * TAU + i * 0.9 + (PI if side < 0 else 0.0)
				var lift := side * (0.18 * maxf(0.0, cos(ph)) + 0.9 * _sink)
				(leg as Node3D).rotation = Vector3(0, 0.4 * sin(ph) * (1.0 - _sink), lift)


## Issue #878: the worm's body rolls in and out of the sand: a wave down its
## length (undulate.amp_r of each segment's radius, a wavelength of wave_m of
## travel, phase_per_seg along the body). 0 for the beetle, and once dead.
func _roll(i: int, r: float) -> float:
	var u: Dictionary = cfg.get("undulate", {})
	if not is_worm() or u.is_empty() or dead:
		return 0.0
	var ph := travelled / maxf(1.0, float(u.get("wave_m", 24.0))) * TAU - i * float(u.get("phase_per_seg", 0.5))
	return r * float(u.get("amp_r", 0.5)) * sin(ph)


# ------------------------------------------------------------------ frame

func _physics_process(dt: float) -> void:
	_t += dt
	_tick_wake(dt)
	if dead:
		_place(_head_ground)
		_pose()
		return
	if net_copy:
		_follow(dt)
		_squash = move_toward(_squash, 0.0, dt * 1.6)
		_pose()
		_touch()
		return
	_wander(dt)
	_squash = move_toward(_squash, 0.0, dt * 1.6)
	_pose_lod()
	_touch()
	_tick_fart(dt)


## Speeder race lag: posing the body moves every segment, leg and collision
## sphere. Within pose_full_m of the player it is posed every tick, to
## pose_half_m every 2nd, further out every 4th (the head still moves every tick).
func _pose_lod() -> void:
	_pose_tick += 1
	var every := 1
	if player != null and is_instance_valid(player):
		var d := player.global_position.distance_to(global_position)
		if d > float(cfg.get("pose_half_m", 400.0)):
			every = 4
		elif d > float(cfg.get("pose_full_m", 150.0)):
			every = 2
	if _pose_tick % every == 0:
		_pose()


## Aimless: it crawls in long curves that bend one way, then another, now and
## then; the pace changes now and then. Only a loose leash round its own home
## turns it back if it strays very far. Chasing, it steers at the player instead,
## at its chase speed. Either way it turns along a curve (radius at least
## min_turn_radius_m, chase_turn_radius_m in a chase), never on the spot.
func _wander(dt: float) -> void:
	var at := global_position - _up(global_position) * radius
	_speed_left -= dt
	if _speed_left <= 0.0:
		_new_pace()
	var pace := float(cfg.get("chase_speed", 5.5)) if chasing else speed
	if chasing:
		_chase(at)
	else:
		_roam(at, dt)
	_look_ahead(at, dt)
	if _avoid_left > 0.0:
		_avoid_left -= dt
		_curve = _toward(at, _avoid_dir)
	heading = _flat(heading.rotated(_up(at), _curve * pace * dt), at).normalized()
	var step := heading * pace * dt
	var next := _ground_at(at + step)
	travelled += step.length()
	_place(next)
	_push_trail(next)
	if not chasing:
		_watch(at, dt)


## The tightest it bends its path, as a curvature (1/m).
func _max_curve() -> float:
	return 1.0 / maxf(0.5, float(cfg.get("chase_turn_radius_m", 6.0) if chasing else cfg.get("min_turn_radius_m", 14.0)))


## The curvature that brings its heading round to `dir`: as tight as it may while
## far off, easing out as it lines up (so it doesn't swing past and back).
func _toward(at: Vector3, dir: Vector3) -> float:
	var d := _flat(dir, at)
	if d.length() < 0.001:
		return 0.0
	var ang := heading.signed_angle_to(d.normalized(), _up(at))
	return _max_curve() * clampf(ang / 0.6, -1.0, 1.0)


## Wandering: now and then it settles on a new bend (most gentle, some tight,
## left or right) and eases into it. The leash and walking out of a muddle
## override that bend while they last.
func _roam(at: Vector3, dt: float) -> void:
	var kmax := _max_curve()
	_curve_left -= dt
	if _curve_left <= 0.0:
		_curve_left = _range("turn_change_s", 4.0, 12.0)
		_curve_want = clampf(_rng.randfn() / maxf(1.0, float(cfg.get("turn_radius_m", 40.0))), -kmax, kmax)
	var want := _curve_want
	if _unstick_left > 0.0:
		_unstick_left -= dt
		want = _toward(at, _unstick_dir)
	elif at.distance_to(home) > float(cfg.get("leash_m", 1400.0)):
		want = _toward(at, home - at)
	_curve = move_toward(_curve, want, dt * kmax / maxf(0.1, float(cfg.get("turn_ease_s", 2.0))))


## Is it milling about? Once a second, note where it is; if over the last
## stuck_window_s it has ended up less than stuck_net_frac of the way it walked
## from where it started (going round in circles, or caught on something and
## treading sand), it walks out.
func _watch(at: Vector3, dt: float) -> void:
	_track_left -= dt
	if _track_left > 0.0:
		return
	_track_left = 1.0
	_track.append([at, travelled])
	var win := maxi(2, int(cfg.get("stuck_window_s", 20.0)))
	if _track.size() > win + 1:
		_track.pop_front()
	if _unstick_left > 0.0 or _track.size() <= win:
		return
	var walked := travelled - float(_track[0][1])
	if walked > 4.0 and at.distance_to(_track[0][0]) < walked * float(cfg.get("stuck_net_frac", 0.3)):
		_unstick(at)


## Out of the muddle: away from the middle of where it has been milling about
## and of its own (likely coiled) body, held for unstick_s before it wanders again.
func _unstick(at: Vector3) -> void:
	unsticks += 1
	var mid := Vector3.ZERO
	for p in _track:
		mid += p[0] as Vector3
	for s in segments:
		mid += (s.node as Node3D).global_position
	mid /= maxf(1.0, _track.size() + segments.size())
	var away := _flat(at - mid, at)
	if away.length() < 0.5:
		away = heading.rotated(_up(at), PI * 0.5 * (1.0 if _rng.randf() < 0.5 else -1.0))
	_unstick_dir = away.normalized()
	_unstick_left = _range("unstick_s", 15.0, 25.0)
	_curve_want = 0.0
	_track.clear()
	unstuck.emit()


## After whoever hurt it: steer at the nearest of them; give up once they are far
## enough away (or every one is dead).
func _chase(at: Vector3) -> void:
	var who := quarry(at)
	if who == null:
		_calm()
		return
	var to := _flat(who.global_position - at, at)
	if to.length() > float(cfg.get("chase_give_up_m", 1000.0)) or _by_town(at):
		_calm()
		_toast(line("gave_up"))
		return
	_curve = _toward(at, to)


## Issue #914: the nearest of its chasers still up (you, or a LAN guest's body),
## or null; those gone or down are dropped from the list.
func quarry(at: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := INF
	for i in range(chasers.size() - 1, -1, -1):
		var c = chasers[i]
		if not _chaser_up(c):
			chasers.remove_at(i)
			continue
		var d := at.distance_squared_to((c as Node3D).global_position)
		if d < bd:
			bd = d
			best = c
	return best


func _chaser_up(c) -> bool:
	if c == null or not is_instance_valid(c) or not (c is Node3D):
		return false
	if c == player:
		return not bool(player.get("is_downed"))
	return NpcBody._guest_up(c)


## Issue #700: a few times a second (look_ahead_hz) one look down its way, half a
## body length out and then a whole one by turns (WorldGround.hit: the ground's own
## index, no physics). Something there (a box, a boulder, a column, the town) and it
## turns away along its usual curve, to whichever side is clear, for avoid_s.
func _look_ahead(at: Vector3, dt: float) -> void:
	_look_left -= dt
	if _look_left > 0.0 or ground == null:
		return
	_look_left = 1.0 / maxf(0.5, float(cfg.get("look_ahead_hz", 4.0)))
	_look_far = not _look_far
	var ahead := _body_len() * (1.0 if _look_far else 0.5)
	if not _blocked(at, heading, ahead):
		return
	avoids += 1
	var u := _up(at)
	var left := heading.rotated(u, PI * 0.25)
	var right := heading.rotated(u, -PI * 0.25)
	var turn := left if (_curve >= 0.0) else right      # keep turning the way it was
	if _blocked(at, turn, ahead):
		var other := right if turn == left else left
		turn = other if not _blocked(at, other, ahead) else -heading
	_avoid_dir = turn
	_avoid_left = float(cfg.get("avoid_s", 3.0))


func _blocked(at: Vector3, dir: Vector3, dist: float) -> bool:
	var p := _ground_at(at + dir * dist)
	return ground.hit(p + _up(p) * radius, radius) != "" or _by_town(p)


## Within town_keep_m of the town's walls (the ball's town site), where it never goes.
func _by_town(at: Vector3) -> bool:
	var sp := ground.sphere() if ground != null else null
	if sp == null or not sp.under_rect.has_area():
		return false
	return sp.under_rect.grow(float(cfg.get("town_keep_m", 30.0))).has_point(sp.world_to_map(at))


func _calm() -> void:
	chasers.clear()
	if not chasing:
		return
	chasing = false
	_curve = clampf(_curve, -_max_curve(), _max_curve())
	_curve_left = 0.0
	_unstick_left = 0.0
	_track.clear()
	_new_pace()
	gave_up.emit()


func _new_pace() -> void:
	speed = _range("speed", 1.2, 3.4)
	_speed_left = _range("speed_change_s", 3.0, 8.0)


# ------------------------------------------------------------------ LAN copy (issue #402)

## The host's beast now: its head on the ground, its heading, chasing, its health.
func net_hear(at: Vector3, head: Vector3, chase: bool, health: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _net_at != Vector3.INF and now - _net_t > 0.03:
		_net_vel = (at - _net_at) / (now - _net_t)
	if _net_at == Vector3.INF or at.distance_to(_head_ground) > float(cfg.get("net_snap_m", 25.0)):
		home = at                  # first word, or far off: it is there, body and all
		heading = _flat(head, at).normalized()
		_seed_trail()
		_place(at)
	_net_at = at
	_net_t = now
	heading = _flat(head, at).normalized() if head.length() > 0.01 else heading
	chasing = chase
	hp = health


## Crawl after the host's head, a little ahead of where it was last heard.
func _follow(dt: float) -> void:
	if _net_at == Vector3.INF:
		return
	var since := clampf(Time.get_ticks_msec() / 1000.0 - _net_t, 0.0, 0.3)
	var want := _ground_at(_net_at + _net_vel * since)
	var step := (want - _head_ground) * (1.0 - exp(-8.0 * dt))
	travelled += step.length()
	var next := _ground_at(_head_ground + step)
	_place(next)
	_push_trail(next)


## The host's beast died: so does this one, slumping as it does.
func net_die() -> void:
	if not dead:
		_die()


func _place(ground_point: Vector3) -> void:
	var u := _up(ground_point)
	global_position = ground_point + u * radius * (1.0 - 0.6 * _sink)


# ------------------------------------------------------------------ hurt, dead

## Bolts call this (bolt.gd). Only the player (on foot, or in what they ride)
## sets it chasing; a stray bolt from anyone else just hurts. A LAN guest's hit
## comes by NetWorld.beast_hit, with their body (issue #914).
func apply_damage_from(amount: float, shooter: Node) -> void:
	_hurt(amount, _is_player(shooter))


## Blades and anything that does not say who: only the player swings a blade here.
func apply_damage(amount: float) -> void:
	_hurt(amount, true)


func apply_blade_hit(amount: float, _dir: Vector3) -> void:
	_hurt(amount, true)


func _is_player(shooter: Node) -> bool:
	if shooter == null or player == null or not is_instance_valid(shooter):
		return shooter == null
	if shooter == player:
		return true
	var v = player.get("vehicle") if bool(player.get("piloting")) else null
	return v is Node and is_instance_valid(v) and (shooter == v or (v as Node).is_ancestor_of(shooter))


## `by`: a LAN guest's body here whose hit this is (issue #914), else null.
func _hurt(amount: float, by_player: bool, by: Node3D = null) -> void:
	if dead or amount <= 0.0:
		return
	if net_copy:
		_squash = maxf(_squash, 0.5)
		if by_player and net_hit.is_valid():
			net_hit.call(amount)           # the host's game says what it did
		return
	hits_taken += 1
	hp -= amount
	_squash = maxf(_squash, 0.5)
	if hp <= 0.0:
		_die()
		return
	var who: Node3D = player if by_player else by
	if who == null or (who != player and not NpcBody._guest_up(who)):
		return
	if not chasers.has(who):
		chasers.append(who)
	if not chasing:
		chasing = true
		if by_player:
			_toast(line("provoked"))
		provoked.emit()


## It slumps, legs curling, and stays dead (the flag keeps it from being built
## again, and the locals hear of it).
func _die() -> void:
	hp = 0.0
	dead = true
	chasing = false
	if _shape != null:
		_shape.set_deferred("disabled", true)
	var key := slain_key if slain_key != "" else planet_id
	if key != "":
		WorldState.set_flag(slain_flag(key))
	WorldState.log_event("Killed %s, the beast." % beast_name)
	_toast(line("slain"))
	for s in segments:
		(s.shape as CollisionShape3D).set_deferred("disabled", true)
	create_tween().tween_property(self, "_sink", 1.0, 2.5)       # it slumps and its legs curl
	slain.emit()


# ------------------------------------------------------------------ touch = death

func _touch() -> void:
	if player == null or not is_instance_valid(player) or bool(player.get("is_downed")):
		return
	var parts := body_points()
	if bool(player.get("piloting")):
		var v = player.get("vehicle")
		if v is SpeederNode:
			var at: Vector3 = (v as SpeederNode).model.position
			for p in parts:
				if at.distance_to(p[0]) <= float(p[1]) + float(cfg.get("speeder_margin", 1.4)):
					(v as SpeederNode).dismount()
					_kill()
					return
		return
	var chest := player.global_position + _up(player.global_position) * 0.9
	for p in parts:
		if chest.distance_to(p[0]) <= float(p[1]) + float(cfg.get("kill_margin", 0.35)):
			_kill()
			return


## Every part that kills on touch: [[centre, radius]], the head then each
## segment (issue #612: racers steer round these and die on them too).
func body_points() -> Array:
	var parts := [[global_position, radius]]
	for s in segments:
		parts.append([(s.node as Node3D).global_position, float(s.r) * 1.2])
	return parts


## True if a speeder at `at` is touching it (the player's own rule).
func touches_speeder(at: Vector3) -> bool:
	if dead:
		return false
	for p in body_points():
		if at.distance_to(p[0]) <= float(p[1]) + float(cfg.get("speeder_margin", 1.4)):
			return true
	return false


## Issue #612: a beast built from an event's block (a race's track beast) rather
## than the planet's: the planet's beast defaults and its planet block, with
## `block` over them (home, leash_m, ...), dying under its own `key`.
func setup_extra(town_demo, world_ground: WorldGround, planet: Dictionary, block: Dictionary, key: String) -> void:
	setup(town_demo, world_ground, planet)
	if cfg.is_empty():
		cfg = defaults()
	for k in block:
		cfg[k] = block[k]
	slain_key = key
	beast_name = str(cfg.get("name", cfg.get("label", "the beast")))
	name = "TrackBeast"


## Dead on the spot. Whoever handles a downed player (the town's garrison) wakes
## them; if nobody does in a few seconds, the beast does it, in the pit.
func _kill() -> void:
	kills += 1
	if "invulnerable_left" in player:
		player.invulnerable_left = 0.0
	player.apply_damage_from(float(player.health.hp) + 9999.0, self)
	_toast(line("killed"))
	_wake_left = 4.0
	chasers.erase(player)              # issue #914: a guest who hurt it is still chased
	if chasers.is_empty():
		_calm()
	killed_player.emit()


func _tick_wake(dt: float) -> void:
	if _wake_left < 0.0:
		return
	if not bool(player.get("is_downed")):
		_wake_left = -1.0
		return
	_wake_left -= dt
	if _wake_left <= 0.0:
		_wake_left = -1.0
		# Issue #918: your ranch once it is yours (the home planet), with your ship and
		# speeder there (ShipPilot.wake_spot); else the pit, as before.
		var pl = demo.get("pilot")
		var home: Vector3 = pl.ranch_wake() if pl != null and is_instance_valid(pl) else Vector3.INF
		player.global_position = (home if home != Vector3.INF else demo.town.spawn_pos()) + Vector3(0, 0.05, 0)
		if player.has_method("align_to_ground"):
			player.call("align_to_ground", true)
		player.revive()
		player.locked = false
		var woke := line("woke_ranch") if home != Vector3.INF else ""
		_toast(woke if woke != "" else line("woke"))
		if pl != null and is_instance_valid(pl):
			pl.woke_in_pit()             # issue #368: your primary ship is on the pad


func _toast(text: String) -> void:
	var gear = demo.get("gear") if demo != null else null
	if text != "" and gear != null and gear.hud != null:
		gear.hud.toast(text, 4.0)


# ------------------------------------------------------------------ farts

func _tick_fart(dt: float) -> void:
	_fart_left -= dt
	if _fart_left <= 0.0:
		fart()


## Pfffrt: a sound, a puff from its tail end and a twitch of the tail.
func fart() -> void:
	farts += 1
	_fart_left = _range("fart_every_s", 9.0, 26.0)
	_squash = 1.0
	if _sfx != null and _sfx.stream != null:
		_sfx.pitch_scale = _rng.randf_range(0.8, 1.2)
		_sfx.play()
	if demo != null and bool(demo.get("use_look")):
		_puff()
	farted.emit()


func _puff() -> void:
	var c := Color(str(cfg.get("puff", "#9a8a4a")))
	var tail: Node3D = segments[-1].node if not segments.is_empty() else self
	var base := tail.global_position + tail.global_basis.z * (float(segments[-1].r) * 1.4 if not segments.is_empty() else radius)
	for i in 6:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.6
		sm.height = 1.2
		sm.radial_segments = 10
		sm.rings = 6
		mi.mesh = sm
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(c.r, c.g, c.b, 0.55)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		demo.add_child(mi)
		var drift := (-heading * _rng.randf_range(0.5, 2.5) + _up(base) * _rng.randf_range(0.3, 1.6)
			+ heading.cross(_up(base)) * _rng.randf_range(-1.2, 1.2))
		mi.global_position = base + drift * 0.3
		var tw := mi.create_tween().set_parallel(true)
		tw.tween_property(mi, "global_position", base + drift * 2.2, 2.2)
		tw.tween_property(mi, "scale", Vector3.ONE * _rng.randf_range(2.5, 4.0), 2.2)
		tw.tween_property(m, "albedo_color:a", 0.0, 2.2)
		tw.chain().tween_callback(mi.queue_free)
