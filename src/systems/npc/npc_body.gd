class_name NpcBody
extends "res://src/systems/player/character_body.gd"
## An NPC on foot: the player's own body node (CharacterController + collision
## capsule + move_and_slide) with a look, Health, Perception and path following
## bolted on. Same rule as the starfighters: an AI and a human move through one
## implementation, so a guard can never walk faster, climb higher or clip through
## something the player cannot.
##
## The fighter pattern: a brain (next push) writes `command`, this node carries it
## out. Until there is a brain, a body with no orders holds its post and faces
## the way it was placed, while its senses run and its head follows what it sees.
##
##   command.go_to   Vector3.INF = stay put; else walk there along the navmesh
##   command.face    Vector3.INF = face the way we walk (or the post); else face it
##   command.sprint  run instead of walk
##   command.crouch  crouch
##
## Every number comes from a soldier profile (content/core/soldiers/*.json).

const NpcVoiceT := preload("res://src/systems/voice/npc_voice.gd")


## The NpcVoice autoload (issue #545: named through a preload, see get_singleton).
static func _voice() -> NpcVoiceT:
	return NpcVoiceT.get_singleton()


const NpcLocomotion := preload("res://src/systems/ai/npc_locomotion.gd")
const BodyAnimatorT := preload("res://src/systems/anim/body_animator.gd")

signal died
signal hit_by(shooter: Node, amount: float)   ## after the damage lands (not for friendly fire)
signal noticed_target          ## awareness crossed the notice line
signal lost_target             ## noticed cleared again

## Show the floating debug line over every NPC (town_demo toggles it on F4).
static var show_debug := false

var profile: Dictionary = {}
var soldier_id := ""
var post_id := ""              ## the marker this NPC was placed at
var display_name := ""         ## issue #15: "Corporal Varo Kesh" (assign_name); "" until named
var nameplate_range := 0.0     ## metres from the profile's naming block; unused since issue #65 (no floating names)
var command := { "go_to": Vector3.INF, "face": Vector3.INF, "sprint": false, "crouch": false }

var perception: Perception
var locomotion
var nav: TownNav               ## where paths come from (null = cannot walk anywhere)
var target: Node3D             ## who the senses watch (the player)
var target_armed: Callable     ## -> bool; is the target holding a weapon out
var target_crouched: Callable  ## -> bool
## LAN (the host's game): the senses turn to whichever player is nearest, this
## game's own (home_target) or a guest's body here (RemotePlayer), so a guest is
## seen, warned and shot on the same standing as the player. The directors turn
## it on (Garrison, Townsfolk); target_armed / target_crouched stay the player's.
var watches_guests := false
var home_target: Node3D        ## this game's player (set on the first pick)
var _pick_left := 0.0
## Issue #55: a garrison trooper also watches the target's speeder or ship while
## it is a threat in town (the vehicle's hostile_in_town()). Townsfolk do not.
var sees_vehicles := false
## An outpost's trooper watches the speeder or ship the target is in wherever it
## is (the vehicle's targetable()): out there it is just you, harder to hit.
var vehicles_anywhere := false
## Its garrison is fighting you (the alarm is up): the speeder or ship you are in
## is a target wherever it is, as at an outpost. You shot first; staying outside
## the town's footprint, or in a story save, is no cover (Garrison sets it each tick).
var vehicle_fight := false
## A speeder in town is no offence to its garrison right now (you are not wanted
## on sight and the alarm is down: Garrison.speeder_welcome, set each tick): it
## does not watch yours.
var speeder_ok := false
## Issue #96: a desert pack walks open ground with no navmesh: straight at its
## goal, along the ground (the ball's up), instead of standing still.
var free_walk := false

var dead := false
var faction := ""              ## from the profile; bolts from the same faction do no harm
var last_hit_by: Node          ## who shot us last (null = unknown)
var cut_unaware := false       ## issue #307: the last hit was the player's sword, before we had noticed them
var damage_usec := -1000000000         ## Time.get_ticks_usec() of the last accepted hit (hit markers read it)
## Issue #65: set by brief() from the brain: true while this NPC is fighting. With
## "has taken damage" it decides whether the health bar shows.
var hostile := false
## The port's locals (profile "sidearm"): a pistol kept out of sight until they
## fight. Their director sets `drawn` while their alarm is up; once it is false
## and the pistol is back down at rest, it is put away again.
var sidearm := false
var drawn := true

## M15: the rifle. A brain sets aim_point and calls fire_at(); the body owns the
## weapon state (ammo, rate, reload) and spawns real bolts.
const WeaponActorT := preload("res://src/systems/combat/weapon_actor.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
var weapon_actor
var weapon_cfg: Dictionary = {}
## A guard with the seeker launcher (profile "launcher"): it locks and fires at the
## ship or speeder you ride (NpcLauncher); null for everyone else.
var launcher: NpcLauncher = null
var bolt_parent: Node3D        ## where bolts live (the scene root)
var aim_point := Vector3.INF   ## where the rifle points (INF = at ease)
var shots_fired := 0
var _speech: Label3D

## M15: what it sounds like (content/look/npc_sounds.json). Counts are for traces.
const SOUNDS_PATH := "res://content/look/npc_sounds.json"
static var _sound_cfg: Dictionary = {}
var sounds_played: Dictionary = {}     ## "rifle" | "voice" | "hurt" | "death" -> count
var steps_playing := false
var _sfx: Dictionary = {}              ## key -> AudioStreamPlayer3D
var _rng_sfx := RandomNumberGenerator.new()
var _speech_left := 0.0
var facing := 0.0              ## radians, rotation.y the body is turning toward
var post_pos := Vector3.ZERO
var post_facing := 0.0
var turn_rate := deg_to_rad(260.0)

## Look (null in the greybox: a plain capsule mesh stands in).
var kit: CharacterKit
var look_body: Node3D
var look_scale := Vector3.ZERO ## the look's size, kept through _stand_on_ground's tilt: the kit's (archetype height and bulk, a pack child's look_scale) or a stall keeper's (issue #147); ZERO = no look (the greybox)
var joints: Dictionary = {}
## Issue #261: a club performer's set ("dj", "drum", "bass"; ClubMoves), from the
## profile's "perform"; "" for everyone else.
var perform := ""
## Issue #261: the club crowd's bottle, in the right hand (profile "drinks"), with a
## sip every so often while their pistol is put away.
var bottle: Node3D
var blade: Node3D              ## issue #303: an energy sword in the right hand (hold_blade)
## Issue #1015: a cutter's plasma welder (profile "welds"), held out to the work in
## front of the chest, the right hand on its grip, the sparks off its nozzle running
## while they stand working and the camera is within the profile's weld_m.
var welder: Node3D
var weld_fx: WelderFx
var _weld_t := 0.0
var blade_grip := Transform3D(Basis.from_euler(Vector3(deg_to_rad(90.0), 0.0, 0.0)), Vector3(0.0, -0.08, -0.06))   ## in the hand
var _blade_bone := -1          ## the rigged model's hand bone the blade follows (-1: the wrist joint holds it)
## The blade stays hung on the left hip, dark, until its owner draws it. `blade_drawn`
## says where it should be; `blade_out` eases there over BLADE_DRAW_S (0 = on the hip,
## 1 = lit in the fist): the hilt swings hip -> hand over the first half, the blade
## ignites over the second, and hold_pose (the guard) comes up with it.
var blade_drawn := true
var blade_out := 1.0
const BLADE_DRAW_S := 0.4
## The hilt on the hip: at the left hip joint, hung from the pelvis (so it does not
## swing with the thigh), emitter down and a little forward (the player's l_hip holster).
var _blade_holster := Transform3D(Basis.from_euler(Vector3(PI * 0.85, 0.0, 0.25)), Vector3(0.14, -0.02, 0.06))
var _blade_lit := -1.0         ## the Blade node's last extent (skip the scale write when unchanged)
var hold_pose: Dictionary = {} ## joint -> degrees, held over the walk while no move plays (a sword's guard)
## Issue #303: (amount, shooter, by_blade) -> the damage that gets through (0 = turned
## aside). The dark master's red blade deflects bolts and parries cuts.
var guard_hit: Callable
## Issue #402: a LAN guest's copy of one of the host's people (NetWorld). Hits on it
## go here, (amount, shooter, blade sweep or INF), instead of hurting it: the host's
## game applies them to the real one and says when it dies.
var net_hit: Callable
var sips := 0
var _sip_wait := 0.0
const SIP_EVERY := Vector2(6.0, 14.0)
## Issue #1015: where a cutter holds the welder (chest space: right of the middle,
## low, out in front; tipped forward so the nozzle points ahead at the work), and
## how near the camera has to be for the sparks (unless the profile says weld_m).
const WELD_AT := Vector3(-0.12, -0.12, 0.3)
const WELD_TILT_DEG := 65.0
const WELD_M := 45.0
const HAND_POLES := { "l": Vector3(0.7, -0.6, -0.4), "r": Vector3(-0.7, -0.6, -0.4) }
var anim = BodyAnimatorT.new()
var dance_style := ""          ## a FloatDances style from the profile's "dance_style" ("" = none)
## Issue #87: the rifle rests low across the body until there is something to aim
## at, comes up before the first shot and goes back down a moment after.
var carry := WeaponCarry.new()
var _rifle_aim_xf := Transform3D()     ## the rifle where CharacterKit's "rifle" pose shoulders it

## Numbers the traces and tests read.
var walked_m := 0.0
var repaths := 0
var path_failures := 0
var stuck_events := 0
var rays_cast := 0
var last_path_ok := true

var _repath_s := 1.5
var _repath_move := 1.5
var _repath_clock := 0.0
var _path_goal := Vector3.INF
## The ground's frame the path was handed to the locomotion in (its points and the
## body's position go through its inverse): the walk is measured along the ground
## as the controller walks it, not in world x/z, which round the ball's far side
## is nothing like the ground (troopers there walked off and never arrived).
var _path_tilt := Basis.IDENTITY
var _path_origin := Vector3.ZERO      ## ... about this point (small numbers, and a frame kept per goal)
var _backoff_t := 0.0                ## s left stepping back off whatever pinned us
var _backoff_dir := Vector3.ZERO
## Issue #701: free walk's own stuck check (no path to measure): where the body was
## at the start of the window, the window's clock, and the way out once pinned:
## step back, then by turn straight on, a side-step left, a side-step right.
var _fw_from := Vector3.INF
var _fw_clock := 0.0
var _fw_tries := 0
var _fw_side := Vector3.ZERO
var _fw_side_t := 0.0
var _side_step_s := 1.0
var _last_pos := Vector3.INF
var _los_clear := false
var _was_noticed := false
var _flinch := 0.0
var _fall_t := 0.0
var _last_damage := 0.0
var _blade_sweep := Vector3.ZERO   ## set only while a sword hit lands: which way to fling the body
var _blast_from := Vector3.INF     ## issue #372: set only while a blast lands: where it burst
var _blast_reach := 0.0            ## ... and how far it reached (closer flings harder)
## Issue #25: the body falls as a ragdoll (null in the greybox, which still tips over).
var ragdoll: Ragdoll
var dropped_weapon: RigidBody3D
var _label: Label3D
var _bar_bg: MeshInstance3D     ## issue #65: the enemy health bar (dark back, red fill)
var _bar_fill: MeshInstance3D
var _bar_fill_frac := 1.0
var _shape: CollisionShape3D


## `materials` null = greybox (capsule mesh, no CharacterKit).
func setup(soldier: Dictionary, at: Vector3, yaw: float, materials: LookMaterials = null) -> void:
	profile = soldier
	soldier_id = str(soldier.get("id", ""))
	name = "Npc_" + (post_id if post_id != "" else soldier_id)
	position = at + Vector3(0, 0.05, 0)
	post_pos = at
	post_facing = yaw
	facing = yaw
	rotation.y = yaw
	controller.walk_speed = float(soldier.get("walk_speed", 3.2))
	controller.sprint_speed = float(soldier.get("sprint_speed", 6.2))
	turn_rate = deg_to_rad(float(soldier.get("turn_rate_deg", 260.0)))
	faction = str(soldier.get("faction", ""))
	perform = str(soldier.get("perform", ""))
	# One of the five low-gravity dances (FloatDances), "any" for one picked by
	# the post, so a crowd does not all dance the same, or "cycle" for all five in
	# turn; each starts at its own point in the loop so no two move in step.
	dance_style = str(soldier.get("dance_style", ""))
	var key := hash(post_id if post_id != "" else str(at.snapped(Vector3.ONE * 0.1)))
	if dance_style == "any":
		dance_style = FloatDances.pick(key)
	if not FloatDances.is_dance(dance_style):
		dance_style = ""
	elif dance_style == "cycle" and soldier.has("dance_offset"):
		# "cycle" (every dance in turn) from the profile's own place in the round:
		# dancers that start a different number of dances apart change together, so
		# they never dance the same one (the VIP room's three podiums).
		anim.dance_round = int(soldier.dance_offset)
		anim.dance_time = 0.0
	else:
		anim.dance_round = posmod(key, FloatDances.STYLES.size())
		anim.dance_time = fposmod(float(posmod(key, 1000)) * 0.0617, BodyAnimatorT.DANCE_LOOP_S)
	# Health is the player body's (character_body.gd); guards do not regenerate.
	max_health = int(soldier.get("hp", 60))
	health = HealthT.new(max_health)
	regen_per_s = 0.0
	weapon_cfg = _weapon_config(soldier.get("weapon", {}))
	if soldier.get("launcher") is Dictionary:
		# The seeker launcher instead of the profile's gun: npc_seeker.json, with the
		# profile's "launcher" keys on top; its "vehicle" block is NpcLauncher's.
		weapon_cfg = _weapon_config({ "base": "npc_seeker" })
		for k in soldier.launcher:
			weapon_cfg[k] = soldier.launcher[k]
		launcher = NpcLauncher.new(self, weapon_cfg.get("vehicle", {}))
		add_to_group(NpcLauncher.GROUP)
	weapon_actor = WeaponActorT.new()
	weapon_actor.set_weapon(weapon_cfg)
	weapon_actor.configure_bolt = func(b):
		b.shooter = self
		b.sweep = true
		b.stylize = true
		b.color = Color.html(str(weapon_cfg.get("bolt_color", "#ff3a24")))
		# Issue #96: a thrown rock is a small, short, dark streak with no glow.
		b.matte = bool(weapon_cfg.get("bolt_matte", false))
		b.streak_length = float(weapon_cfg.get("bolt_length", b.streak_length))
		b.streak_radius = float(weapon_cfg.get("bolt_radius", b.streak_radius))
		if weapon_cfg.has("blast_size"):
			# The seeker launcher on foot: an unguided seeker that bursts where it lands.
			b.blast_size = float(weapon_cfg.blast_size)
			b.splash_radius = float(weapon_cfg.get("splash_radius", 0.0))
			b.splash_damage = float(weapon_cfg.get("splash_damage", 0.0))
			if is_inside_tree():
				Sound.play("ship_missile", global_position)
	perception = Perception.new(soldier.get("perception", {}))
	var navc: Dictionary = soldier.get("nav", {})
	locomotion = NpcLocomotion.new(navc)
	locomotion.reuse_out = true          # issue #540: one result dict, read at once
	_repath_s = float(navc.get("repath_s", 1.5))
	_repath_move = float(navc.get("repath_move", 1.5))
	_side_step_s = float(navc.get("side_step_s", 1.0))
	_fit_capsule(soldier)
	if materials != null:
		kit = CharacterKit.new(materials, -1000.0)
		look_body = kit.build(str(soldier.get("archetype", "remnant_trooper")), "", soldier.get("outfit", {}))
		# Issue #96: a smaller body (a desert pack's children) from the same model.
		if soldier.has("look_scale"):
			look_body.scale *= float(soldier.look_scale)
		# The kit's size (the archetype's height and bulk, times a pack child's
		# look_scale) is kept through _stand_on_ground's tilt.
		look_scale = look_body.scale
		look_body.name = "Look"
		add_child(look_body)
		joints = look_body.get_meta("joints")
		if bool(soldier.get("sidearm", false)) and not look_body.has_meta("weapon"):
			kit.pistol(look_body, false)
			sidearm = look_body.has_meta("weapon")
			drawn = not sidearm
		if launcher != null:
			kit.launcher(look_body)
		if look_body.has_meta("weapon"):
			_rifle_aim_xf = (look_body.get_meta("weapon") as Node3D).transform
			(look_body.get_meta("weapon") as Node3D).visible = drawn
		if bool(soldier.get("drinks", false)):
			_hold_bottle()
		if bool(soldier.get("welds", false)):
			_hold_welder()
		if bool(soldier.get("sticks", false)):
			ClubProps.sticks(joints)      # issue #261: the drummer's sticks
	else:
		var mesh := CapsuleMesh.new()
		mesh.radius = 0.35
		mesh.height = 1.8
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.90, 0.90, 0.90)
		mesh.material = mat
		var mi := MeshInstance3D.new()
		mi.name = "Look"
		mi.mesh = mesh
		mi.position.y = 0.9
		add_child(mi)
	_label = Label3D.new()
	_label.name = "Debug"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 2.65        # the F4 line, above the speech
	_label.pixel_size = 0.004
	_label.no_depth_test = true
	_label.visible = false
	add_child(_label)
	_speech = Label3D.new()
	_speech.name = "Speech"
	_speech.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_speech.position.y = 2.35       # above the health bar (2.05)
	_speech.pixel_size = 0.005
	_speech.font_size = 40
	_speech.outline_size = 10
	_speech.modulate = Color(1.0, 0.93, 0.78)
	_speech.visible = false
	add_child(_speech)
	_build_sounds()
	_build_health_bar()


## Issue #697: the capsule (the hitbox and what walks) takes the body's size: its
## height with the look's height, its radius with the look's width, crouching
## too. Set once, before the body is in the tree (CharacterBody._ready builds it);
## the same with the look on or off.
func _fit_capsule(soldier: Dictionary) -> void:
	var size := CharacterKit.size_of(str(soldier.get("archetype", "remnant_trooper"))) * float(soldier.get("look_scale", 1.0))
	capsule_height *= size.y
	capsule_radius *= size.x
	controller.stand_height *= size.y
	controller.crouch_height *= size.y


## Issue #147: the look's size (a stall keeper's height and build).
func set_look_scale(v: Vector3) -> void:
	look_scale = v
	if look_body != null and is_instance_valid(look_body):
		look_body.scale = v


## Issue #147: dress the body again in `outfit` (CharacterKit's), at `scale` (a
## stall keeper being tried out in the NPC builder). Keeps its sidearm. No-op in
## the greybox (no kit).
func redress(archetype: String, outfit: Dictionary, scale: Vector3) -> void:
	if kit == null or look_body == null or not is_instance_valid(look_body):
		return
	var old := look_body
	remove_child(old)
	old.queue_free()
	look_body = kit.build(archetype, "", outfit)
	look_body.scale = scale
	look_scale = scale
	look_body.name = "Look"
	add_child(look_body)
	joints = look_body.get_meta("joints")
	if bool(profile.get("sidearm", false)) and not look_body.has_meta("weapon"):
		kit.pistol(look_body, false)
		sidearm = look_body.has_meta("weapon")
	if launcher != null:
		kit.launcher(look_body)
	if look_body.has_meta("weapon"):
		_rifle_aim_xf = (look_body.get_meta("weapon") as Node3D).transform
		(look_body.get_meta("weapon") as Node3D).visible = drawn
	_look_rest = Vector3.INF


static func sound_cfg() -> Dictionary:
	if _sound_cfg.is_empty():
		_sound_cfg = CoreContent.read_json(SOUNDS_PATH)
	return _sound_cfg


func _player3d(key: String, stream_path: String, c: Dictionary) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.name = "Sfx_" + key
	if stream_path != "" and ResourceLoader.exists(stream_path):
		a.stream = load(stream_path)
	a.volume_db = float(c.get("volume_db", 0.0))
	a.unit_size = float(c.get("unit_size", 6.0))
	a.max_distance = float(c.get("max_distance", 60.0))
	a.position.y = 1.4
	a.bus = Sound.SFX_BUS
	add_child(a)
	_sfx[key] = a
	return a


func _build_sounds() -> void:
	_rng_sfx.seed = hash(name)
	var cfg := sound_cfg()
	for key in ["rifle", "hurt", "death"]:
		var c: Dictionary = cfg.get(key, {})
		_player3d(key, str(c.get("stream", "")), c)
	var st: Dictionary = cfg.get("steps", {})
	var steps := _player3d("steps", "", st)
	steps.position.y = 0.1
	var sp := str(st.get("stream", ""))
	if sp != "" and ResourceLoader.exists(sp):
		var stream = (load(sp) as AudioStream).duplicate()
		if stream is AudioStreamOggVorbis:
			stream.loop = true
		steps.stream = stream
	_player3d("voice", "", cfg.get("voice", {}))


## Play a one-shot: the stream is set, a pitch picked from the config's range.
func play_sfx(key: String, stream: AudioStream = null, volume_db := INF) -> void:
	var a: AudioStreamPlayer3D = _sfx.get(key)
	if a == null:
		return
	if stream != null:
		a.stream = stream
	if a.stream == null:
		return
	var c: Dictionary = sound_cfg().get(key, {})
	var pr: Array = c.get("pitch", [1.0, 1.0])
	a.pitch_scale = _rng_sfx.randf_range(float(pr[0]), float(pr[1]))
	if volume_db != INF:
		a.volume_db = volume_db
	if a.is_inside_tree():
		a.play()
	sounds_played[key] = int(sounds_played.get(key, 0)) + 1


## Footsteps loop while walking or running on the ground; quieter crouched.
func _tick_steps() -> void:
	var a: AudioStreamPlayer3D = _sfx.get("steps")
	if a == null or a.stream == null:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	var on := not dead and is_on_floor() and speed > 0.6
	var c: Dictionary = sound_cfg().get("steps", {})
	a.volume_db = float(c.get("crouch_db", -18.0)) if bool(command.crouch) else float(c.get("volume_db", -8.0))
	a.pitch_scale = clampf(speed / 3.2, 0.8, 1.5)
	if on and not a.playing and a.is_inside_tree():
		a.play()
	elif not on and a.playing:
		a.stop()
	steps_playing = on


## The profile's weapon block over the base weapon's data (content/core/weapons).
static func _weapon_config(w: Dictionary) -> Dictionary:
	var cfg: Dictionary = {}
	var base := str(w.get("base", ""))
	if base != "":
		cfg = preload("res://src/systems/dataload/core_content.gd").shared().get_weapon(base).duplicate()
	for k in w:
		cfg[k] = w[k]
	return cfg


## Give this NPC its name, from the soldier profile's "naming" block (NameHooks,
## issue #15). `key` is stable for this NPC ("npc:port_town/trooper_gate_n"), so
## the same post always has the same person, across scenes and saves. Call after
## setup(), as soon as it spawns.
func assign_name(key: String) -> String:
	var naming: Dictionary = profile.get("naming", {})
	display_name = NameHooks.person(naming, key)
	nameplate_range = float(naming.get("nameplate_range", 0.0))
	return display_name


## Issue #65: names no longer float over heads (enemies show a health bar). The
## name is still data (debug line F4, dialogue, briefings). Always false; kept so
## callers and the names trace keep one place to ask.
func nameplate_shown() -> bool:
	return false


func _ready() -> void:
	super._ready()          # builds the capsule and a fresh Health(max_health)
	add_to_group(Minimap.NPC_GROUP)      # the minimap's dots
	health.on_death.connect(_on_death)
	for c in get_children():
		if c is CollisionShape3D:
			_shape = c
	_last_pos = global_position
	if weapon_actor != null:
		weapon_actor.bolt_parent = bolt_parent if bolt_parent != null else get_parent() as Node3D


# ------------------------------------------------------------------ orders

## Issue #96: play a one-off move over the walk for `seconds` (NativeMoves: "swing",
## "throw", "thrust", the gestures). The upper body blends into it and back out.
var action := ""
var action_t := 0.0
var action_len := 0.0
var acts := 0                         ## moves played (issue #402: a LAN host sends each one)


func act(move: String, seconds: float = -1.0) -> void:
	acts += 1
	action = move
	action_t = 0.0
	action_len = seconds if seconds > 0.0 else NativeMoves.length(move)


func go_to(point: Vector3, sprint: bool = false) -> void:
	command.go_to = point
	command.sprint = sprint


func stop() -> void:
	command.go_to = Vector3.INF
	locomotion.clear()
	_path_goal = Vector3.INF


func face_point(point: Vector3) -> void:
	command.face = point


func clear_face() -> void:
	command.face = Vector3.INF


func is_moving() -> bool:
	return locomotion.has_path()


func arrived() -> bool:
	if free_walk and (nav == null or not nav.is_ready) and command.go_to != Vector3.INF:
		var d: Vector3 = tilt.inverse() * (command.go_to - global_position)
		return Vector2(d.x, d.z).length() < 1.0
	return command.go_to == Vector3.INF or (locomotion.arrived and _path_goal != Vector3.INF \
		and NpcLocomotion._flat(tilt.inverse() * (global_position - _path_goal)).length() <= locomotion.arrive_radius + 0.25)


func forward() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))


func eye_position() -> Vector3:
	var h: float = perception.eye_height
	if bool(command.crouch):
		h = float(profile.get("perception", {}).get("eye_height_crouched", 0.95))
	return global_position + tilt.y * h      # along the ground's up: a tilted deck's (issue #838)


## Where a bolt leaves the rifle: forward of the chest, toward the aim.
func muzzle_position() -> Vector3:
	var chest := eye_position() - tilt.y * 0.25
	var to := tilt.inverse() * ((aim_point - chest) if aim_point != Vector3.INF else forward())
	to.y = clampf(to.y, -2.0, 2.0)
	return chest + (tilt * to).normalized() * 0.75


## Pull the trigger this frame at `point` (the brain calls it while firing). The
## weapon decides whether a bolt actually leaves (rate, ammo, reload). True on a shot.
func fire_at(point: Vector3, dt: float) -> bool:
	if dead or weapon_actor == null:
		return false
	aim_point = point
	var before: int = weapon_actor.shots_fired
	var origin := muzzle_position()
	if weapon_actor.bolt_parent == null:
		weapon_actor.bolt_parent = get_parent() as Node3D
	weapon_actor.fire_at(point, origin, dt, true)
	if weapon_actor.shots_fired == before:
		return false
	shots_fired += 1
	if str(weapon_cfg.get("sfx", "rifle")) != "":
		play_sfx(str(weapon_cfg.get("sfx", "rifle")))     # a thrown rock is silent ("sfx": "")
	Sound.battle()           # issue #16: NPCs only ever shoot at the player
	NoiseEvents.emit(origin, float(weapon_cfg.get("noise_radius", 50.0)), "shot_guard")
	return true


## Advance the weapon without firing (cooldowns, reloads).
func hold_fire(dt: float) -> void:
	if weapon_actor != null and weapon_actor.weapon != null:
		weapon_actor.weapon.start_firing(dt, false)


func reloading() -> bool:
	return weapon_actor != null and weapon_actor.weapon != null and weapon_actor.weapon.get("_reloading") == true


# ------------------------------------------------------------------ the brain (M15)

## The fighter pattern, the half before update(): what this body knows, written
## into its GuardBrain. `at` / `vel` are the target's feet and velocity (INF when
## there is nobody to fight). A calm brain turns toward footsteps or a shot it
## just heard. Garrison and Townsfolk both run their bodies through this.
func brief(b: GuardBrain, at: Vector3, vel: Vector3) -> void:
	b.pos = global_position
	b.facing = rotation.y
	b.tilt = tilt
	b.hp_frac = float(health.hp) / maxf(1.0, float(max_health))
	hostile = b.state == GuardBrain.State.COMBAT
	b.arrived = arrived()
	b.visible = perception.visible
	b.target_pos = at
	b.target_vel = vel
	b.target_chest = target_chest_height()
	b.last_seen = perception.last_seen_pos
	b.heard_pos = perception.heard_pos
	b.reloading = reloading()
	if perception.heard and not perception.visible:
		b.investigate(perception.heard_pos)


## The half after update(): the brain's outputs onto the body (walk, face, crouch,
## aim, fire). Cover and barks stay with the director.
func carry_out(b: GuardBrain, dt: float) -> void:
	if b.go_to == Vector3.INF:
		if command.go_to != Vector3.INF:
			stop()
	else:
		go_to(b.go_to, b.sprint)
	command.sprint = b.sprint
	command.crouch = b.crouch
	if b.face != Vector3.INF:
		face_point(b.face)
	else:
		clear_face()
	aim_point = b.aim
	if launcher != null and launcher.engaged():
		# The tube is on your ship or speeder (NpcLauncher fires it), not the brain's aim.
		face_point(launcher.aim)
		aim_point = launcher.aim
		hold_fire(dt)
		return
	# Issue #87: the rifle has to come up before a bolt leaves it.
	if b.fire and b.aim != Vector3.INF and carry.on_target():
		if fire_at(b.aim, dt):
			b.on_shot()
	else:
		hold_fire(dt)


## A line over the guard's head for a few seconds (barks; the HUD may also show it).
## `radio`: heard over the comms (a racer on the course): flat and scratchy, as
## loud wherever they are (NpcVoice.speak).
func say(text: String, seconds: float = 2.6, shout: bool = false, radio: bool = false) -> void:
	if _speech == null or dead:
		return
	_speech.text = text
	_speech.visible = text != ""
	_speech_left = seconds
	if text.strip_edges() == "" or not bool(profile.get("voiced", true)):
		return             # issue #96: the desert packs yell and gesture, never through TTS
	var stable_id := post_id if post_id != "" else display_name
	if stable_id == "":
		stable_id = soldier_id
	var voice_profile := _voice().profile_for_npc(stable_id, profile)
	var mood := str(profile.get("voice_mood", ""))
	if mood == "":
		mood = "angry" if hostile else ("wary" if faction == "imperial_remnant" else "warm")
	_voice().speak(text, voice_profile, mood, self, shout, false, false, radio)


func speaking() -> String:
	return _speech.text if _speech != null and _speech.visible else ""


# ------------------------------------------------------------------ per frame

## Issue #541: how often this body senses and thinks (NpcRings sets it by distance
## to the nearest player): 1 every tick, n every n-th tick with the time between
## added up, 0 asleep (the directors skip its brain; its process is off too).
## Walking, turning and the physics run every tick whatever it is.
var think_stride := 1
var brain_dt := 0.0                  ## time a director has not yet given this body's brain
var _sense_dt := 0.0
var _think_tick := -1                ## staggered per body on its first tick, so a ring's bodies do not all think on the same one


## A director's question each tick: run this body's brain now, and for how long?
## Returns the seconds to run it for, or -1.0 to skip it this tick.
func brain_step(dt: float) -> float:
	if think_stride <= 0:
		return -1.0
	if think_stride == 1:
		var out := dt + brain_dt
		brain_dt = 0.0
		return out
	brain_dt += dt
	if _think_tick % think_stride != 0:
		return -1.0
	var due := brain_dt
	brain_dt = 0.0
	return due


func _physics_process(delta: float) -> void:
	if dead:
		_fall(delta)
		return
	_think_tick = (_think_tick + 1) if _think_tick >= 0 else int(get_instance_id() % 7919)
	if think_stride <= 1:
		_sense(delta + _sense_dt)
		_sense_dt = 0.0
	else:
		_sense_dt += delta
		if _think_tick % think_stride == 0:
			_sense(_sense_dt)
			_sense_dt = 0.0
	if _speech_left > 0.0:
		_speech_left -= delta
		if _speech_left <= 0.0:
			_speech.visible = false
	if launcher != null:
		launcher.tick(delta)
		if launcher.engaged():
			aim_point = launcher.aim
			face_point(launcher.aim)
	carry.step(delta, aim_point != Vector3.INF)
	if action != "":
		action_t += delta
		if action_t >= action_len:
			action = ""
	_tick_sip(delta)
	_tick_weld(delta)
	_tick_blade(delta)
	var move := _walk(delta)
	_turn(delta, move)
	var dir := NpcLocomotion.world_to_command(move, -rotation.y)
	set_command(dir, bool(command.sprint), bool(command.crouch), false)
	super._physics_process(delta)
	_stand_on_ground()
	if _last_pos != Vector3.INF:
		walked_m += NpcLocomotion._flat(global_position - _last_pos).length()
	_last_pos = global_position
	_animate_lod(delta, move)
	_tick_steps()
	_debug_line()
	_update_health_bar()


## Render smoothing: draw the look at the body's origin between the last two physics
## ticks (the body steps at 60 Hz; the screen may not). Position only: the facing is
## set in physics and the look's basis is the ground tilt. Skipped headless, when
## hidden, when dead (the ragdoll owns the look) and out beyond ANIM_FAR.
func _process(_delta: float) -> void:
	if look_body == null or not is_instance_valid(look_body) or not smoothing_active():
		return
	if _look_rest == Vector3.INF:
		_look_rest = look_body.position
	if dead or _anim_dist > ANIM_FAR or not is_visible_in_tree():
		if look_body.position != _look_rest:
			look_body.position = _look_rest
		return
	look_body.position = _look_rest + local_offset(global_basis, render_origin(), global_position)
	_place_blade()


func _walk(dt: float) -> Vector3:
	var goal: Vector3 = command.go_to
	if goal == Vector3.INF:
		if locomotion.has_path():
			locomotion.clear()
		return Vector3.ZERO
	if nav == null or not nav.is_ready:
		if free_walk:
			return _free_walk(goal, dt)
		return Vector3.ZERO
	_repath_clock -= dt
	var goal_moved := _path_goal == Vector3.INF or goal.distance_to(_path_goal) > _repath_move
	if goal_moved or (locomotion.has_path() and _repath_clock <= 0.0):
		_repath(goal)
	# Stuck on a corner (a door jamb cut too early): step back off it for a moment,
	# then a fresh path takes the corner properly from a little way out (issue #545).
	if _backoff_t > 0.0:
		_backoff_t -= dt
		if _backoff_t <= 0.0:
			_repath(goal)
		return _backoff_dir * 0.5
	# In the path's ground frame (_path_tilt): the move comes back in it, which is
	# the frame the controller walks in (as _free_walk's does).
	var to_ground := _path_tilt.inverse()
	var v := tilt.inverse() * velocity
	var out: Dictionary = locomotion.update(dt, to_ground * (global_position - _path_origin), Vector2(v.x, v.z).length())
	if out.stuck:
		stuck_events += 1
		var m: Vector3 = out.move
		if m.length() > 0.001:
			_backoff_dir = -m.normalized()
			_backoff_t = 0.5
			return _backoff_dir * 0.5
		_repath(goal)
	return (out.move as Vector3) * float(out.speed)


## Issue #96: straight at `goal` across open ground, in the body's own (tilted)
## frame, so it walks along the ball like the player does.
## Issue #701: no path aboard to measure, so a body that has not moved stuck_move in
## stuck_s is pinned on something (a stall, a bunk, the barricade): it steps back off
## it as the barracks' bodies do (#545), then tries straight on again, then a side-step
## left, then right, and round again until it gets there.
func _free_walk(goal: Vector3, dt: float) -> Vector3:
	var d := goal - global_position
	var local := tilt.inverse() * d
	local.y = 0.0
	if local.length() < 0.8:
		_fw_from = Vector3.INF
		_fw_tries = 0
		return Vector3.ZERO
	var ahead := local.normalized()
	if _backoff_t > 0.0:
		_backoff_t -= dt
		return _backoff_dir * 0.5
	if _fw_side_t > 0.0:
		_fw_side_t -= dt
		return _fw_side
	_fw_clock += dt
	if _fw_from == Vector3.INF or global_position.distance_to(_fw_from) >= locomotion.stuck_move:
		_fw_from = global_position
		_fw_clock = 0.0
	elif _fw_clock >= locomotion.stuck_s:
		stuck_events += 1
		_fw_from = Vector3.INF                   # a fresh window once it walks on
		_backoff_dir = -ahead
		_backoff_t = 0.5
		var turn := _fw_tries % 3                # 0 straight on, 1 left, 2 right
		_fw_tries += 1
		if turn > 0:
			_fw_side = Vector3.UP.cross(ahead) * (1.0 if turn == 1 else -1.0)
			_fw_side_t = _side_step_s                # counted down after the step back
		return _backoff_dir * 0.5
	return ahead * clampf(local.length() / 2.0, 0.35, 1.0)


func _repath(goal: Vector3) -> void:
	var p := nav.path(global_position, goal)
	repaths += 1
	_repath_clock = _repath_s
	# The same goal keeps its frame (the locomotion's stuck window compares goals),
	# unless the ground has turned under the body by more than a degree or so.
	if _path_goal == Vector3.INF or goal.distance_to(_path_goal) > _repath_move or tilt.y.dot(_path_tilt.y) < 0.9998:
		_path_tilt = tilt
		_path_origin = global_position if tilt != Basis.IDENTITY else Vector3.ZERO   # flat ground: world coordinates, as ever
	_path_goal = goal
	var to_ground := _path_tilt.inverse()
	last_path_ok = p.size() >= 2 and NpcLocomotion._flat(to_ground * (p[p.size() - 1] - goal)).length() < 1.5
	if p.size() < 2:
		path_failures += 1
		locomotion.clear()
		return
	if not last_path_ok:
		path_failures += 1      # walk as close as the mesh allows, but say so
	if _path_tilt != Basis.IDENTITY:
		for i in p.size():
			p[i] = to_ground * (p[i] - _path_origin)
	locomotion.set_path(p)


## Issue #77: on the home planet's ball the body turns only by its facing (yaw),
## so stand the look along the ground's up (the body's tilt) or, far round the
## curve, it walks along lying down.
func _stand_on_ground() -> void:
	if look_body == null or not is_instance_valid(look_body):
		return
	var yaw := Basis(Vector3.UP, rotation.y)
	var stand := Basis.IDENTITY if tilt == Basis.IDENTITY else yaw.inverse() * tilt * yaw
	# Every body keeps its size: the kit's (archetype height and bulk, a pack
	# child's look_scale, set in setup) or a stall keeper's (issue #147).
	look_body.basis = stand if look_scale == Vector3.ZERO else stand * Basis.from_scale(look_scale)


func _turn(dt: float, move: Vector3) -> void:
	var want := facing
	if command.face != Vector3.INF:
		var d: Vector3 = tilt.inverse() * (command.face - global_position)   # along the ground, as the yaw turns
		want = atan2(d.x, d.z)
	elif move.length() > 0.05:
		want = atan2(move.x, move.z)
	elif command.go_to == Vector3.INF:
		want = post_facing if global_position.distance_to(post_pos) < 1.5 else facing
	facing = NpcLocomotion.approach_angle(rotation.y, want, turn_rate * dt)
	rotation.y = facing


var _was_crouched := false
## Issue #540: what the senses and the animator are handed each tick, filled in
## place (two dictionaries a body, not two new ones a tick).
var _sense_in := {}
var _anim_in := {}


func _sense(dt: float) -> void:
	# Standing up from cover: the last look was from behind it. Look again now.
	if _was_crouched and not bool(command.crouch):
		perception.force_ray()
	_was_crouched = bool(command.crouch)
	_pick_target(dt)
	var tpos := Vector3.INF
	# A player in a ship's seat is not someone on foot to watch; a trooper still
	# watches the speeder or ship they are in while it is a threat in town.
	var hv: Node = null
	if target != null and is_instance_valid(target) and target.is_inside_tree():
		var riding: bool = target.get("piloting") == true
		hv = hostile_vehicle() if riding else null
		if not riding or hv != null:
			tpos = target.global_position
	perception.on_vehicle = hv != null       # a ship is seen much further off than a man
	var crouched := _target_crouched()
	var armed: bool = guest_target().armed() if guest_target() != null \
		else (target_armed.call() if target_armed.is_valid() else false)
	perception.cone_update(global_position, forward(), tpos, crouched)
	if perception.wants_ray(dt):
		_los_clear = _ray_clear(tpos)
		rays_cast += 1
	elif not perception.in_cone:
		_los_clear = false
	_sense_in["self_pos"] = global_position
	_sense_in["forward"] = forward()
	_sense_in["target_pos"] = tpos
	_sense_in["crouched"] = crouched
	_sense_in["armed"] = armed
	_sense_in["los_clear"] = _los_clear
	_sense_in["target_speed"] = _target_speed() if tpos != Vector3.INF else 0.0
	perception.update(dt, _sense_in)
	if perception.noticed and not _was_noticed:
		noticed_target.emit()
	elif _was_noticed and not perception.noticed:
		lost_target.emit()
	_was_noticed = perception.noticed


## LAN host: every half second (at once if the guest watched went down or into a
## ship), the nearest of the player and the guests' bodies here.
func _pick_target(dt: float) -> void:
	if not watches_guests or not NetSession.is_host():
		return
	if home_target == null:
		home_target = target
	_pick_left -= dt
	if _pick_left > 0.0 and (target == home_target or guest_target() != null):
		return
	_pick_left = 0.5
	var best: Node3D = home_target
	var bd := INF
	if you() != null and (you().get("piloting") != true or hostile_vehicle(you()) != null):
		bd = global_position.distance_to(you().global_position)
	for b in NetSession.link.bodies.values():
		if _guest_up(b) and global_position.distance_to(b.global_position) < bd:
			best = b
			bd = global_position.distance_to(b.global_position)
	if best != target:
		target = best
		perception.force_ray()


## The guest's body the senses are on now (LAN host, a RemotePlayer), null for the player.
func guest_target():
	return target if watches_guests and target != home_target and _guest_up(target) else null


static func _guest_up(b) -> bool:
	return is_guest(b) and b.is_inside_tree() and b.visible and not b.downed()


## A LAN guest's body in this game (RemotePlayer): a shooter or someone to watch.
static func is_guest(n) -> bool:
	return n != null and is_instance_valid(n) and n is Node3D and n.get("peer_id") != null


## This game's player (the one whose sword and HUD are here), whoever the senses watch.
func you() -> Node3D:
	return home_target if home_target != null and is_instance_valid(home_target) else target


func _target_crouched() -> bool:
	if guest_target() != null:
		return guest_target().crouched()
	return target_crouched.call() if target_crouched.is_valid() else false


## Issue #55: the vehicle the target is in, if this trooper should treat it as a
## threat right now (or the one `of` is in); null otherwise.
func hostile_vehicle(of: Node3D = null) -> Node:
	var who := of if of != null else target
	if not sees_vehicles or who == null or not is_instance_valid(who):
		return null
	var v = who.get("vehicle")
	if v == null or not is_instance_valid(v):
		return null
	var town_threat: bool = v.hostile_in_town() and not (speeder_ok and v is SpeederNode)
	if not town_threat and not ((vehicles_anywhere or vehicle_fight) and v.targetable()):
		return null
	return v


func _target_speed() -> float:
	var v := hostile_vehicle()
	var vel: Vector3 = v.threat_velocity() if v != null else (target.velocity if "velocity" in target else Vector3.ZERO)
	return Vector2(vel.x, vel.z).length()


## Eye to the target's chest. Clear if nothing but the target is in the way.
## A crouched target's chest is lower, so waist-high cover really hides it.
func _ray_clear(tpos: Vector3) -> bool:
	if tpos == Vector3.INF or not is_inside_tree():
		return false
	var to := tpos + tilt.y * target_chest_height()
	var q := PhysicsRayQueryParameters3D.create(eye_position(), to)
	q.exclude = [get_rid()]
	q.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return true
	var n: Node = hit.collider
	var v := hostile_vehicle()
	var hull: Node = v.hull_body() if v != null else null
	while n != null:
		if n == target or (hull != null and n == hull):
			return true
		n = n.get_parent()
	return false


## Issue #699: eye to `to`, clear if nothing but `other` (or a part of it) is in the
## way. SilentKill's body check; one ray.
func sight_clear(to: Vector3, other: Node = null) -> bool:
	if not is_inside_tree():
		return false
	var q := PhysicsRayQueryParameters3D.create(eye_position(), to)
	q.exclude = [get_rid()]
	q.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return true
	var n: Node = hit.collider
	while n != null:
		if other != null and n == other:
			return true
		n = n.get_parent()
	return false


func target_chest_height() -> float:
	if hostile_vehicle() != null:
		return 0.0                # aim at the hull, not a rider's chest above it
	if _target_crouched():
		return float(profile.get("perception", {}).get("target_chest_crouched", 0.75))
	return perception.target_chest


# ------------------------------------------------------------------ damage

## Bolts call this when they know who fired them. Same-faction bolts do nothing
## (guards do not shoot each other); anything else is a real hit.
func apply_damage_from(amount: float, shooter: Node) -> void:
	if dead:
		return
	if net_hit.is_valid():
		net_hit.call(amount, shooter, Vector3.INF)
		return
	if shooter != null and is_instance_valid(shooter) and "faction" in shooter and str(shooter.faction) == faction and faction != "":
		return                         # (issue #187: a droid on the same side too)
	last_hit_by = shooter
	cut_unaware = false
	if shooter is Node3D and is_instance_valid(shooter):
		last_hit_from = (shooter as Node3D).global_position
	if guard_hit.is_valid():
		amount = float(guard_hit.call(amount, shooter, false))
		if amount <= 0.0:
			return
	apply_damage(amount)
	hit_by.emit(shooter, amount)


## Bolts and blades call this (bolt.gd looks for apply_damage).
func apply_damage(amount: float) -> void:
	if dead or net_hit.is_valid():
		return
	hits_taken += 1
	damage_usec = Time.get_ticks_usec()
	_last_damage = amount
	_flinch = 1.0
	hurt.emit(amount)
	health.apply_damage(amount)
	if not dead:
		play_sfx("hurt")


## Issue #372: a blast (Blast.hit). Taken like a bolt from `shooter` (friendly
## fire, the town alarm and standing as for a shot); a kill flings the body away
## from `from`, harder the closer it stood.
func apply_blast(amount: float, from: Vector3, shooter: Node, _wreck := 0.0, reach := 6.0) -> void:
	if dead:
		return
	_blast_from = from
	_blast_reach = reach
	apply_damage_from(amount, shooter)
	_blast_from = Vector3.INF


## The player's energy sword calls this instead of apply_damage. `sweep` is the way
## the blade was moving (flat); a killing cut flings the body that way.
func apply_blade_hit(amount: float, sweep: Vector3) -> void:
	if dead:
		return
	if net_hit.is_valid():
		net_hit.call(amount, you(), Vector3(sweep.x, 0.0, sweep.z))
		return
	cut_unaware = not perception.noticed
	_blade_sweep = Vector3(sweep.x, 0.0, sweep.z).normalized()
	last_hit_from = global_position - _blade_sweep     # the kick follows the blade too
	if guard_hit.is_valid():
		amount = float(guard_hit.call(amount, you(), true))
		if amount > 0.0:
			hit_by.emit(you(), amount)          # (issue #303: he knows who cut him)
	if amount > 0.0:
		apply_damage(amount)
	_blade_sweep = Vector3.ZERO


func _on_death() -> void:
	dead = true
	stop()
	var was_moving := velocity
	velocity = Vector3.ZERO
	# Out of the way: bolts, rays and the player pass through the body.
	collision_layer = 0
	collision_mask = 1          # still rests on the floor
	if _shape != null:
		_shape.set_deferred("disabled", true)
	# The dead stop talking: the speech timer only ticks while alive, so a line
	# cut off mid-sentence would otherwise hang over the body for good.
	if _speech != null:
		_speech.visible = false
	_speech_left = 0.0
	var voice := _voice()
	if voice != null:
		voice.stop(self)
	play_sfx("death")
	_go_limp(was_moving)
	var st: AudioStreamPlayer3D = _sfx.get("steps")
	if st != null:
		st.stop()
	died.emit()


## Issue #25: let the look fall as a ragdoll, pushed away from whoever hit us last,
## and throw the rifle out of its hands.
func _go_limp(was_moving: Vector3) -> void:
	if look_body == null or joints.is_empty() or not is_inside_tree():
		return
	var cfg := Ragdoll.load_config()
	var kick := Ragdoll.kick_for(global_position, last_hit_from, _last_damage, cfg, tilt.y)
	if _blade_sweep != Vector3.ZERO:
		# Cut down by the sword: the whole body goes flying sideways along the blade.
		was_moving += _blade_sweep * float(cfg.get("blade_fling", 8.0)) \
			+ tilt.y * float(cfg.get("blade_fling_up", 5.5))
	if _blast_from != Vector3.INF:
		was_moving += Ragdoll.blast_fling(global_position, _blast_from, _blast_reach, tilt.y, cfg)
	ragdoll = Ragdoll.new(joints, cfg)
	# Falls along the ground's own down: far round the ball (the Blue Basin) world
	# down runs into the slope and the body slid away.
	ragdoll.start(was_moving, kick, get_world_3d().direct_space_state, [get_rid()], tilt.y)
	if look_body.has_meta("skin"):
		(look_body.get_meta("skin") as SkinnedBody).holds.clear()   # issue #324: the hands let go
	if look_body.has_meta("weapon"):
		var w: Node3D = look_body.get_meta("weapon")
		look_body.remove_meta("weapon")
		w.visible = true              # a local cut down before drawing still drops it
		dropped_weapon = Ragdoll.drop(w, get_parent() as Node3D, was_moving + kick * 0.6, cfg, tilt.y)   # along the ground's down, as the body


func _fall(dt: float) -> void:
	if ragdoll != null:
		var moving := not ragdoll.asleep
		ragdoll.step(dt)
		if moving and look_body.has_meta("skin"):
			(look_body.get_meta("skin") as SkinnedBody).sync(look_body)
		if moving:
			_place_blade()
		_debug_line()
		_update_health_bar()
		return
	_fall_t = minf(1.0, _fall_t + dt * 2.5)
	var look := get_node_or_null("Look") as Node3D
	if look != null:
		var k := _fall_t * _fall_t
		look.rotation.x = -PI * 0.5 * k
		look.position.y = (0.9 if kit == null else 0.0) * (1.0 - k) + 0.25 * k
	_debug_line()
	_update_health_bar()


# ------------------------------------------------------------------ look

## Animation level of detail: a rigged body is the most expensive thing an NPC
## does each frame, and nobody sees a trooper across town (or from a ship 8 km
## up). Full rate near the player, a quarter rate past anim_near, none past
## anim_far. Gameplay (movement, senses, firing) always runs at full rate.
const ANIM_NEAR := 40.0
const ANIM_FAR := 150.0
var anim_frames := 0           ## how many times the body was actually posed (tests)
var _anim_acc := 0.0
var _anim_tick := 0
var _anim_dist := 0.0          ## distance to the target at the last tick (render smoothing LOD)
var _look_rest := Vector3.INF  ## look_body's rest position, noted before the first offset


func _animate_lod(dt: float, move: Vector3) -> void:
	if _staged():
		_anim_dist = 0.0
		_animate(dt, move)
		anim_frames += 1
		return
	var d := 0.0
	if you() != null:
		d = global_position.distance_to(you().global_position)
	_anim_dist = d
	if d > ANIM_FAR or not _in_view(global_position):
		_anim_acc = 0.0
		return
	_anim_acc += dt
	_anim_tick += 1
	if d > ANIM_NEAR and _anim_tick % 4 != 0:
		return
	_animate(_anim_acc, move)
	_anim_acc = 0.0
	anim_frames += 1


## Issue #715: a body out of the camera's view is not posed either: its pose
## waits, as a far one's does, and picks up the tick it comes into view. One
## frustum a tick for every body; a body is "in view" up to VIEW_MARGIN m past
## an edge (its arms and a held gun). Always in view headless (nothing is drawn).
const VIEW_MARGIN := 2.5
static var _view_tick := -1
static var _view_planes: Array = []


func _in_view(p: Vector3) -> bool:
	var f := Engine.get_physics_frames()
	if f != _view_tick:
		_view_tick = f
		var cam := get_viewport().get_camera_3d() if is_inside_tree() and DisplayServer.get_name() != "headless" else null
		_view_planes = cam.get_frustum() if cam != null else []
	for pl in _view_planes:
		if (pl as Plane).distance_to(p) > VIEW_MARGIN:
			return false
	return true


func _animate(dt: float, move: Vector3) -> void:
	_flinch = maxf(0.0, _flinch - dt * 4.0)
	if kit == null or look_body == null:
		return
	var v := tilt.inverse() * velocity      # in the ground's frame (issue #77)
	var flat := Vector3(v.x, 0, v.z)
	var speed := flat.length()
	var local := Basis(Vector3.UP, rotation.y).inverse() * flat
	var move_local := Vector2(local.x, local.z) / maxf(speed, 0.001) if speed > 0.05 else Vector2(0, 1)
	anim.share_out = true                 # issue #540: read here at once, kept nowhere
	_anim_in["speed"] = speed
	_anim_in["move_local"] = move_local
	_anim_in["grounded"] = is_on_floor()
	_anim_in["vy"] = v.y
	_anim_in["crouch"] = bool(command.crouch)
	_anim_in["sprint"] = bool(command.sprint)
	_anim_in["upper"] = str(profile.get("upper", BodyAnimatorT.UPPER_RIFLE))
	_anim_in["aim_pitch"] = _aim_pitch()
	_anim_in["ready"] = carry.eased()
	_anim_in["twist"] = -_blade_deg() * carry.eased()
	_anim_in["dance"] = dancing()
	_anim_in["dance_style"] = dance_style
	_anim_in["perform"] = perform
	_anim_in["bpm"] = float(profile.get("bpm", 110.0))
	var out: Dictionary = anim.step(dt, _anim_in)
	if dancing():
		rotation.y = post_facing + float(out.get("dance_yaw", 0.0))
	for jn in out.joints:
		if joints.has(jn):
			(joints[jn] as Node3D).rotation_degrees = out.joints[jn]
	(joints.pelvis as Node3D).position.y = out.pelvis_y
	(joints.pelvis as Node3D).position.x = out.pelvis_x
	(joints.pelvis as Node3D).position.z = float(out.get("pelvis_z", 0.0))
	if _flinch > 0.0:
		(joints.chest as Node3D).rotation_degrees.x -= 14.0 * _flinch
	# Hands back on the rifle: shouldered at CharacterKit's "rifle" pose when aiming,
	# slung low across the body at rest (issue #87). A local's put-away pistol
	# leaves the hands to the walk.
	var w: Node3D = look_body.get_meta("weapon") if look_body.has_meta("weapon") else null
	if w != null:
		w.visible = drawn or carry.ready > 0.0
	if w != null and w.visible:
		var grips: Dictionary = w.get_meta("grips", {})
		var kind := str(w.get_meta("carry", "rifle"))      # issue #76: the marked officer's pistol
		var aimed := _gun_aim_xf(w, kind) if look_body.has_meta("skin") else _rifle_aim_xf
		w.transform = WeaponCarry.blend(WeaponCarry.rest_xf(kind, grips.get("r", Vector3.ZERO)), aimed, carry.eased())
		if grips.has("r"):
			kit.reach(look_body, "r", w.transform * (grips.r as Vector3), Vector3(-0.5, -0.7, -0.5))
		if grips.has("l"):
			kit.reach(look_body, "l", w.transform * (grips.l as Vector3), Vector3(0.6, -0.7, -0.4))
	if perform != "":
		_reach_instrument(out)
	elif dance_style != "":
		FloatDances.reach_hands(kit, look_body, joints, out)
	if action == "" and not hold_pose.is_empty():
		var hw := hold_pose_weight()
		for jn in hold_pose:
			if joints.has(jn):
				var hj := joints[jn] as Node3D
				hj.rotation_degrees = hj.rotation_degrees.lerp(hold_pose[jn], hw)
	if welder != null and action == "" and not bool(command.crouch):
		var wg: Dictionary = welder.get_meta("grips", {})
		if wg.has("r"):
			kit.reach(look_body, "r", welder.transform * (wg.r as Vector3), HAND_POLES.r)
		if wg.has("l"):
			kit.reach(look_body, "l", welder.transform * (wg.l as Vector3), HAND_POLES.l)
	if bottle != null:
		bottle.visible = not drawn
		if bottle.visible and action == "":
			ClubMoves.hold(joints, 1.0)
			if speed < 0.2:     # nodding along to the music while they stand
				_groove(float(profile.get("groove", 0.0)))
	elif profile.has("groove") and (not drawn or w == null) and action == "" and perform == "" and dance_style == "" and speed < 0.2:
		_groove(float(profile.groove))     # issue #392: no bottle (the rave's merchants), still moving to the music; #1016: or nothing in hand (a dancer chatting)
	# Head follows what the senses have: the target while seen, else straight ahead.
	if not _staged():
		var look_at := Vector3.INF
		if perception.visible:
			look_at = target.global_position + tilt.y * 1.5
		elif perception.heard and perception.heard_pos != Vector3.INF:
			look_at = perception.heard_pos
		var yaw := 0.0
		if look_at != Vector3.INF:
			var l := (tilt * Basis(Vector3.UP, rotation.y)).inverse() * (look_at - eye_position())
			yaw = clampf(rad_to_deg(atan2(l.x, l.z)), -70.0, 70.0)
		(joints.neck as Node3D).rotation_degrees.y = yaw * 0.4
		(joints.head as Node3D).rotation_degrees.y = yaw * 0.6
		if _blade_deg() != 0.0:
			# Issue #324: the head turns back out of the bladed torso, down the gun.
			var back := rad_to_deg(-_torso_yaw()) * carry.eased()
			(joints.neck as Node3D).rotation_degrees.y += back * 0.4
			(joints.head as Node3D).rotation_degrees.y += back * 0.6
	# Issue #96: a swing, a throw or a gesture over the walk (NativeMoves).
	if action != "":
		var mw := NativeMoves.weight(action, action_t / maxf(action_len, 0.001))
		var pose := NativeMoves.pose(action, action_t / maxf(action_len, 0.001), action_t)
		if action == "sip":      # issue #261: its own easing in and out
			mw = 1.0
			pose = ClubMoves.sip_pose(action_t / maxf(action_len, 0.001))
		for jn in pose:
			if joints.has(jn):
				var j := joints[jn] as Node3D
				j.rotation_degrees = j.rotation_degrees.lerp(pose[jn], mw)
	# A rigged model (SkinnedBody, characters.json "model") follows the joints only
	# when told to, after they have moved this frame.
	if look_body.has_meta("skin"):
		var gun := _close_on_gun(w)
		(look_body.get_meta("skin") as SkinnedBody).sync(look_body)
		if gun:
			_gun_into_fist(w)
		_place_blade()


## Issue #261: the dancer and the band play their loop every frame wherever the
## player is, facing where they were put; their heads follow the loop, not the senses.
func _staged() -> bool:
	return perform != "" or dancing()


## Dancing a loop where they stand: the cantina's ("dance_loop") or a FloatDances
## style ("dance_style").
func dancing() -> bool:
	return dance_style != "" or bool(profile.get("dance_loop", false))


## Issue #261: a performer's hands on their instrument. The loop says where each
## hand goes (ClubMoves, the performer's own space) and how much (0 = the arm's own
## pose); the arm IK puts it there, blended from where the pose had it.
func _reach_instrument(out: Dictionary) -> void:
	var hands: Dictionary = out.get("hands", {})
	var reach: Dictionary = out.get("reach", {})
	var chest := joints.get("chest") as Node3D
	if chest == null:
		return
	var to_chest := chest.global_transform.affine_inverse() * global_transform
	for side in ["l", "r"]:
		var w := float(reach.get(side, 0.0))
		var at = hands.get(side)
		var wrist := joints.get(side + "_wrist") as Node3D
		if w <= 0.01 or at == null or wrist == null:
			continue
		var from := chest.global_transform.affine_inverse() * wrist.global_position
		kit.reach(look_body, side, from.lerp(to_chest * (at as Vector3), w), HAND_POLES[side])


## Issue #303: an energy sword in the right hand, the blade up out of the fist while
## the forearm is level (as the bottle). Its look is CharacterKit's (the player's).
## A rigged model draws its hand off the joints, so there the blade follows the
## model's own hand bone (`grip` in that bone's space), not the wrist joint.
## `drawn`: in the fist and lit from the start (false: hung on the hip, dark, until
## blade_drawn is set).
func hold_blade(color: Color, hilt: String = "", length: float = -1.0, grip = null, drawn := true) -> Node3D:
	var wrist := joints.get("r_wrist") as Node3D
	if wrist == null or kit == null:
		return null
	blade = kit.make_energy_sword(color, length, hilt)
	blade.name = "HeldBlade"
	if grip is Transform3D:
		blade_grip = grip
	var skin: SkinnedBody = look_body.get_meta("skin") if look_body.has_meta("skin") else null
	if skin != null and skin.bone_of.has("r_wrist"):
		_blade_bone = int(skin.bone_of.r_wrist)
		# Issue #324: a skin with finger bones closes its fist on the hilt, and the
		# hilt goes where that fist is (the profile's `grip` is for one without).
		var fist := _fist_blade_grip(skin)
		if fist != Transform3D():
			blade_grip = fist
	blade_drawn = drawn
	blade_out = 1.0 if drawn else 0.0
	_blade_lit = -1.0
	look_body.add_child(blade)
	blade.top_level = true
	_place_blade()
	return blade


## Issue #324: the hands' grips from content/look/hand_weapons.json ("hold_3p"),
## read once: weapon id -> hold_3p.
static var _holds: Dictionary = {}
const HALF_GRIP := 0.45     ## how far the left hand closes on a gun it cannot reach


static func hold_3p(id: String) -> Dictionary:
	if _holds.is_empty():
		var all := CoreContent.read_json(CharacterKit.HAND_WEAPONS_PATH)
		for k in all:
			if all[k] is Dictionary and (all[k] as Dictionary).has("hold_3p"):
				_holds[k] = all[k].hold_3p
		_holds["_read"] = {}
	return _holds.get(id, {})


## A point in the gun model's own space (hand_weapons.json) in its holder's space:
## the line rifle's model sits slid inside its holder (CharacterKit "model_at").
static func _gun_pt(w: Node3D, a) -> Vector3:
	return (w.get_meta("model_at", Vector3.ZERO) as Vector3) + _v3(a)


## Issue #324: the whole hand_weapons.json entry for a gun (its "aim", "muzzle").
static var _guns: Dictionary = {}


static func gun_spec(id: String) -> Dictionary:
	if _guns.is_empty():
		_guns = CoreContent.read_json(CharacterKit.HAND_WEAPONS_PATH)
	return _guns.get(id, {})


## Issue #324: a rifle carrier's chest turns this much more into the shot as the
## gun comes up (hand_weapons.json rifle "aim" "blade_deg"); 0 without a skinned
## rifle.
func _blade_deg() -> float:
	if look_body == null or not look_body.has_meta("skin") or not look_body.has_meta("weapon"):
		return 0.0
	var w: Node3D = look_body.get_meta("weapon")
	if str(w.get_meta("carry", "rifle")) == "pistol" or not w.visible:
		return 0.0
	return float((gun_spec(_gun_of(w)).get("aim", {}) as Dictionary).get("blade_deg", 0.0))


## Issue #324: how far the chest is turned from the way the body faces (radians,
## + toward the body's left).
func _torso_yaw() -> float:
	var f := SkinnedBody._rel(look_body, joints.chest).basis.orthonormalized().inverse() * Vector3(0, 0, 1)
	return -atan2(f.x, f.z)


## Issue #324: a gun up, shouldered as the player's third person gun is
## (hand_weapons.json "aim": the rifle's butt in the right shoulder pocket), turned
## back about its butt by the torso's turn (the bladed stance), then onto what this
## body aims at. Visual only: shots leave from muzzle_position(). The holder's
## transform (chest space).
func _gun_aim_xf(w: Node3D, kind: String) -> Transform3D:
	var spec := gun_spec(_gun_of(w))
	var a: Dictionary = spec.get("aim", {})
	if a.is_empty():
		return _rifle_aim_xf
	var grips: Dictionary = w.get_meta("grips", {})
	var model_at: Vector3 = w.get_meta("model_at", Vector3.ZERO)
	var pivot_m := _v3(a.pivot) if a.has("pivot") else (grips.get("r", Vector3.ZERO) as Vector3) - model_at
	var xf := Transform3D(Basis.from_euler(_v3(a.get("rot", [0, 0, 0])) * PI / 180.0), _v3(a.get("pos", [0, 0, 0.4])))
	var pivot := xf * pivot_m
	var r := Basis(Vector3.UP, -_torso_yaw())
	xf = Transform3D(r * xf.basis, pivot + r * (xf.origin - pivot))
	if aim_point != Vector3.INF and is_inside_tree():
		var target := (joints.chest as Node3D).global_transform.affine_inverse() * aim_point
		xf = WeaponCarry.aim_at(xf, pivot_m, _v3(spec.get("muzzle", [0, 0, 1])), target)
	return xf * Transform3D(Basis(), -model_at)


static func _v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and a.size() >= 3 else Vector3.ZERO


## Which hand_weapons.json entry a held gun poses and grips by: its "gun" meta (the
## seeker launcher's), else the pistol or the rifle by how it is carried.
static func _gun_of(w: Node3D) -> String:
	if w.has_meta("gun"):
		return str(w.get_meta("gun"))
	return "pistol_blaster" if str(w.get_meta("carry", "rifle")) == "pistol" else "rifle_blaster"


## Issue #324: a gun in hand (the troopers' rifles, a pistol): the right wrist turns
## so the gun's grip runs through the skin's fist (HandGrip's frame lined up with
## the grip's `bar` and `palm`), and the fingers close on it; the left hand half
## closes (the carry holds the gun past the kit's left arm). Before the skin's sync.
## False (and the gun hands let go) when nothing is held.
func _close_on_gun(w: Node3D) -> bool:
	return close_on_gun(kit, look_body, w, blade == null)


## _close_on_gun for any kit body with a skin (the party barge's guards hold their
## rifles this way too). `free_r`: let go of the right hand when nothing is held
## (false while it holds a blade).
static func close_on_gun(kit: CharacterKit, body: Node3D, w: Node3D, free_r := true) -> bool:
	var skin: SkinnedBody = body.get_meta("skin")
	var joints: Dictionary = body.get_meta("joints")
	var hold := hold_3p(_gun_of(w) if w != null else "rifle_blaster")
	var r: Dictionary = (hold.get("hands", {}) as Dictionary).get("r", {})
	if w == null or not w.visible or r.is_empty() or not skin.bone_of.has("r_wrist"):
		if free_r:
			skin.set_hold("r", {})
		skin.set_hold("l", {})
		return false
	# Each hand that can get there: where its fist's middle goes, the hand's turn.
	var seats := {}
	var reach := CharacterKit.UPPER_ARM + CharacterKit.FOREARM + CharacterKit.HAND_REACH
	for side in ["r", "l"]:
		var spec: Dictionary = (hold.get("hands", {}) as Dictionary).get(side, {})
		if spec.is_empty() or not spec.has("bar") or not skin.bone_of.has(side + "_wrist"):
			continue
		var g := w.transform * _gun_pt(w, spec.get("grip", [0, 0, 0]))
		if side == "l" and (g - kit.chest_space(body, joints.l_shoulder).origin).length() > reach + 0.02:
			continue
		var z := (w.transform.basis * _v3(spec.bar)).normalized()
		var p := w.transform.basis * _v3(spec.get("palm", [0, 1, 0]))
		var x := (p - z * p.dot(z)).normalized()
		var frame := skin.grip_frame(side, spec)
		var hand := (Basis(x, z.cross(x), z) * frame.basis.inverse()).orthonormalized()
		seats[side] = { "wrist": g - hand * frame.origin, "hand": hand }
	# The arms re-aimed so the fists' middles, not the wrists, come to the grips; then
	# once more by how far the skin's wrist lands from the kit's (its arm is not the
	# kit's length): one extra sync.
	_reach_seats(kit, body, seats, {})
	var err := {}
	if not seats.is_empty():
		skin.sync(body)
		var to_chest := SkinnedBody._rel(body, joints.chest).affine_inverse()
		for side in seats:
			err[side] = (to_chest * skin.joint_xf(side + "_wrist")).origin - kit.chest_space(body, joints[side + "_wrist"]).origin
		_reach_seats(kit, body, seats, err)
	skin.set_hold("r", r, 1.0)
	var l: Dictionary = (hold.get("hands", {}) as Dictionary).get("l", {})
	skin.set_hold("l", l, 1.0 if seats.has("l") else HALF_GRIP)
	return true


const SEAT_POLES := { "r": Vector3(-0.5, -0.7, -0.5), "l": Vector3(0.6, -0.7, -0.4) }


static func _reach_seats(kit: CharacterKit, body: Node3D, seats: Dictionary, err: Dictionary) -> void:
	var joints: Dictionary = body.get_meta("joints")
	for side in seats:
		var hand: Basis = seats[side].hand
		var elbow: Node3D = joints[side + "_elbow"]
		var fdir := -kit.chest_space(body, elbow).basis.y.normalized()
		var at: Vector3 = seats[side].wrist - (err.get(side, Vector3.ZERO) as Vector3)
		kit.reach(body, side, at + fdir * CharacterKit.HAND_REACH, SEAT_POLES[side])
		var el := kit.chest_space(body, elbow)
		(joints[side + "_wrist"] as Node3D).basis = (el.basis.orthonormalized().inverse() * hand).orthonormalized()


## Issue #324: after the sync, the gun moved the last few centimetres into the
## skin's fist (the skin's arm is not the kit's length, so the kit's IK leaves its
## hand beside the grip). The gun keeps its turn, so its aim does not change.
func _gun_into_fist(w: Node3D) -> void:
	gun_into_fist(look_body, w)


static func gun_into_fist(body: Node3D, w: Node3D) -> void:
	var skin: SkinnedBody = body.get_meta("skin")
	var joints: Dictionary = body.get_meta("joints")
	var hold := hold_3p(_gun_of(w))
	var r: Dictionary = (hold.get("hands", {}) as Dictionary).get("r", {})
	var to_chest := SkinnedBody._rel(body, joints.chest).affine_inverse()
	var fist: Vector3 = to_chest * (skin.joint_xf("r_wrist") * skin.grip_frame("r", r).origin)
	var g := w.transform * _gun_pt(w, r.get("grip", [0, 0, 0]))
	var miss := fist - g
	if miss.length() < 0.12:       # a bigger gap is a pose the hand never reaches: leave it
		w.transform.origin += miss


## Issue #324: the blade in the skin's closed fist: the sword's grip point
## (energy_blade hold_3p "grip") on the middle of the fist's bar, the blade out past
## the thumb, in the hand bone's space. Identity when the skin has no finger bones.
func _fist_blade_grip(skin: SkinnedBody) -> Transform3D:
	var hold := hold_3p("energy_blade")
	var spec: Dictionary = (hold.get("hands", {}) as Dictionary).get("r", {})
	var g := skin.grip("r", spec) if not spec.is_empty() else {}
	if g.is_empty():
		return Transform3D()
	var f: Transform3D = g.frame
	var y := f.basis.z.normalized()
	var x := f.basis.x.normalized()
	var b := Basis(x, y, x.cross(y)).orthonormalized()
	return Transform3D(b, f.origin * skin._unit() - b * _v3(hold.get("grip", [0, -0.085, 0])))


## The held blade gone from the body (its owner's fell as a pickup; one sword, not two).
func drop_blade() -> void:
	if blade != null and is_instance_valid(blade):
		blade.queue_free()
	blade = null


## Where the hilt would sit in the fist (world): the rigged hand bone's frame
## without its scale, or the wrist joint's, then the grip.
func _blade_hand_xf() -> Transform3D:
	var hand: Transform3D
	if _blade_bone >= 0 and look_body.has_meta("skin"):
		var skin: SkinnedBody = look_body.get_meta("skin")
		hand = skin.skeleton.global_transform * skin.skeleton.get_bone_global_pose(_blade_bone)
	else:
		hand = (joints.r_wrist as Node3D).global_transform
	hand.basis = hand.basis.orthonormalized()
	return hand * blade_grip


## Where the hilt hangs on the hip (world).
func _blade_hip_xf() -> Transform3D:
	var pelvis := (joints.pelvis as Node3D).global_transform if joints.has("pelvis") else global_transform
	var hip := (joints.l_hip as Node3D).global_transform if joints.has("l_hip") else pelvis
	return Transform3D(pelvis.basis.orthonormalized(), hip.origin) * _blade_holster


## The blade between the hip and the fist (blade_out), and lit only once it is there.
func _place_blade() -> void:
	if blade == null or not is_instance_valid(blade) or joints.is_empty():
		return
	var hand := _blade_hand_xf()
	var swing := clampf(blade_out * 2.0, 0.0, 1.0)
	if look_body.has_meta("skin"):
		# Issue #324: the fist closes as the hilt comes up into it (kept from the next sync).
		var spec: Dictionary = (hold_3p("energy_blade").get("hands", {}) as Dictionary).get("r", {})
		(look_body.get_meta("skin") as SkinnedBody).set_hold("r", spec, swing * swing * (3.0 - 2.0 * swing))
	if swing >= 1.0:
		blade.global_transform = hand
	else:
		swing = swing * swing * (3.0 - 2.0 * swing)
		blade.global_transform = _blade_hip_xf().interpolate_with(hand, swing)
	var lit := clampf(blade_out * 2.0 - 1.0, 0.0, 1.0)
	if lit != _blade_lit:
		_blade_lit = lit
		var bl := blade.get_node_or_null("Blade") as Node3D
		if bl != null:
			bl.scale = Vector3(1.0, maxf(lit, 0.001), 1.0)
			bl.visible = lit > 0.01


func _tick_blade(dt: float) -> void:
	if blade == null:
		return
	blade_out = move_toward(blade_out, 1.0 if blade_drawn else 0.0, dt / BLADE_DRAW_S)


## How far the hold pose (the sword's guard) is up: with the blade, as it is drawn.
func hold_pose_weight() -> float:
	return 1.0 if blade == null else clampf(blade_out * 2.0, 0.0, 1.0)


## 0 = the hilt on the hip, dark; 1 = lit in the fist.
func blade_extent() -> float:
	return clampf(blade_out * 2.0 - 1.0, 0.0, 1.0)


## Issue #261: a bottle in the right hand, upright while the forearm is level
## (ClubMoves.HOLD); a colour of its own.
func _hold_bottle() -> void:
	var wrist := joints.get("r_wrist") as Node3D
	if wrist == null:
		return
	var colors := CantinaDressing.SERVED_COLORS
	bottle = CantinaDressing.bottle_mesh(Color(colors[absi(hash(post_id)) % colors.size()]))
	bottle.name = "HeldBottle"
	wrist.add_child(bottle)
	bottle.position = Vector3(0.0, -0.08, -0.09)
	bottle.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_sip_wait = randf_range(1.0, SIP_EVERY.y)


## Issue #1015: the plasma welder (hand_weapons.json "plasma_welder", the player's
## own torch) held out at WELD_AT under the chest, with its sparks on the nozzle.
func _hold_welder() -> void:
	var chest := joints.get("chest") as Node3D
	if chest == null:
		return
	var spec: Dictionary = CoreContent.read_json(CharacterKit.HAND_WEAPONS_PATH).get("plasma_welder", {})
	var tint: Dictionary = spec.get("tint", {})
	welder = WelderLook.build(tint, spec)
	welder.name = "HeldWelder"
	chest.add_child(welder)
	welder.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(WELD_TILT_DEG)), WELD_AT)
	weld_fx = WelderFx.make(Color(str(tint.get("arc", "#a8e4ff"))))
	var nozzle := welder.get_node_or_null("Nozzle") as Node3D
	(nozzle if nozzle != null else welder).add_child(weld_fx)


## Issue #1015: the sparks run while the cutter stands at the work (not moving, not
## crouched at an alarm, no move playing) and the camera is near; checked a few
## times a second. `eye` for tests (INF: the viewport's camera).
func _tick_weld(dt: float, eye := Vector3.INF) -> void:
	if weld_fx == null:
		return
	_weld_t -= dt
	if _weld_t > 0.0 and eye == Vector3.INF:
		return
	_weld_t = 0.4
	if eye == Vector3.INF:
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		eye = cam.global_position if cam != null else Vector3.INF
	var near := eye != Vector3.INF and eye.distance_to(global_position) < float(profile.get("weld_m", WELD_M))
	var working := not dead and action == "" and not bool(command.crouch) and Vector2(velocity.x, velocity.z).length() < 0.2
	if weld_fx.on != (near and working):
		weld_fx.set_on(near and working)


## Standing with a drink: a nod on the beat; a raver ("groove" > 0) bounces at the
## knees, sways and throws the free hand up for a few bars now and then.
func _groove(g: float) -> void:
	var beat: float = anim.time * TAU * float(profile.get("bpm", 110.0)) / 60.0
	(joints.neck as Node3D).rotation_degrees.x += (5.0 + 5.0 * g) * sin(beat)
	if g <= 0.0:
		return
	var b := 0.5 + 0.5 * sin(beat)
	for side in ["l", "r"]:
		(joints[side + "_knee"] as Node3D).rotation_degrees.x += 16.0 * g * b
		(joints[side + "_hip"] as Node3D).rotation_degrees.x -= 8.0 * g * b
	(joints.pelvis as Node3D).position.y -= 0.035 * g * b
	(joints.chest as Node3D).rotation_degrees.z += 6.0 * g * sin(beat * 0.5)
	var phase := hash(post_id) % 8
	var up := clampf((sin(beat / 16.0 + phase) - 0.3) * 3.0, 0.0, 1.0)
	var ls := joints.l_shoulder as Node3D
	ls.rotation_degrees = ls.rotation_degrees.lerp(Vector3(-25.0, 0.0, 150.0 + 12.0 * sin(beat)), up)
	var le := joints.l_elbow as Node3D
	le.rotation_degrees = le.rotation_degrees.lerp(Vector3(-20.0 - 30.0 * b, 0.0, 0.0), up)


func _tick_sip(dt: float) -> void:
	if bottle == null or drawn or action != "":
		return
	_sip_wait -= dt
	if _sip_wait <= 0.0:
		_sip_wait = randf_range(SIP_EVERY.x, SIP_EVERY.y)
		sips += 1
		act("sip", ClubMoves.SIP_S)


## Radians up (+) or down toward the aim point, for the chest bend. Measured from
## the ground's up (tilt), not the world's: on a deck stood level with the ball (the
## skimmer outposts, 52 degrees round) a level aim read as up to 52 degrees up or
## down, and the guards leant back with the rifle at the sky.
func _aim_pitch() -> float:
	if aim_point == Vector3.INF:
		return -0.25
	var to := tilt.inverse() * (aim_point - eye_position())
	return atan2(to.y, Vector2(to.x, to.z).length())
## Issue #65: a billboarded bar over enemies. Enemy = fighting right now (hostile,
## from the brain) or hurt (it only loses hp to the player; same-faction fire is
## ignored). Calm and unhurt townsfolk and guards show nothing. Hidden when dead
## or farther than HEALTH_BAR_RANGE.
const HEALTH_BAR_RANGE := 40.0
const BAR_W := 0.7
const BAR_H := 0.07

func _build_health_bar() -> void:
	_bar_bg = _bar_quad(Color(0.05, 0.04, 0.04), 0)
	_bar_fill = _bar_quad(Color(0.9, 0.18, 0.1), 1)
	_bar_bg.name = "HealthBarBack"
	_bar_fill.name = "HealthBarFill"
	for q in [_bar_bg, _bar_fill]:
		q.position.y = 2.05
		q.visible = false
		add_child(q)


## Unshaded billboard quad. Drawn through walls off (depth tested), fill on top of back.
func _bar_quad(col: Color, priority: int) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = col
	m.render_priority = priority
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(BAR_W, BAR_H)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func health_bar_fill() -> float:
	return clampf(float(health.hp) / maxf(1.0, float(health.max_hp)), 0.0, 1.0)


func health_bar_shown() -> bool:
	return _bar_bg != null and _bar_bg.visible


func _update_health_bar() -> void:
	if _bar_bg == null:
		return
	var hurt: bool = health.hp < health.max_hp
	var near: bool = you() != null \
		and global_position.distance_to(you().global_position) <= HEALTH_BAR_RANGE
	var show: bool = not dead and (hostile or hurt) and near
	_bar_bg.visible = show
	_bar_fill.visible = show
	if not show:
		return
	var f := health_bar_fill()
	if is_equal_approx(f, _bar_fill_frac):
		return
	_bar_fill_frac = f
	# Shrink the fill toward the left edge: size follows hp, centre shifts to keep
	# the left edge fixed. Billboarding works in view space, so the offset rotates with it.
	var fm := _bar_fill.mesh as QuadMesh
	fm.size = Vector2(maxf(0.0001, BAR_W * f), BAR_H * 0.7)
	fm.center_offset = Vector3(-BAR_W * (1.0 - f) * 0.5, 0.0, 0.002)


func debug_text() -> String:
	var who := ("%s (%s)" % [display_name, post_id]) if display_name != "" else post_id
	if dead:
		return "%s  DEAD" % who
	var p := perception
	var goal := "post" if command.go_to == Vector3.INF else ("walk" if is_moving() else "there")
	return "%s  hp %d  %s\nsee %s  aware %.2f%s%s" % [
		who, health.hp, goal, "yes" if p.visible else ("cone" if p.in_cone else "no"),
		p.awareness, "  NOTICED" if p.noticed else "", "  heard " + p.heard_kind if p.since_heard < 2.0 else ""]


func _debug_line() -> void:
	if _label == null:
		return
	_label.visible = show_debug
	if show_debug:
		_label.text = debug_text()
