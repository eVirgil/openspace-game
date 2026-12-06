class_name PlayerWeapons
extends Node
## The player's hand weapons in the port (M11): blaster pistol, energy sword and
## rifle, the fence's sniper rifle, the swap between them, firing, the sword's
## swings and block, and turning enemy bolts around. Owns the HUD bits for weapons (crosshair, ammo); stamina
## shows in the RetroHud footer.
##
## Controls (project.godot actions):
##   1 / 2 / 3 / 8 blaster / rifle / sniper rifle / energy sword (same key again holsters;
##                 5 and 6 are free for guns to come)
##   4             the seeker launcher, over the shoulder: it fires your grenades
##                 as seekers. Hip or aimed, a shot flies straight at the crosshair;
##                 aimed in (right-click), holding a ship or speeder in its cone
##                 locks on (SeekerAim, the ship seekers' MissileLock) and the
##                 next seeker homes on it.
##   7             issue #722: the plasma welder, a tool held like the sword. Fire
##                 makes it spit sparks and arc; PlayerWelder does the welding.
##   Q             last weapon        mouse wheel   cycle        H   holster
##   Tab           tap: next weapon, and hands free after the last one
##                 hold: the weapon wheel (issue #410), see WeaponWheel. Point with
##                 the mouse, WASD or the arrows, let go to draw. The game runs on;
##                 the wheel takes look, walking and firing until it closes.
##   LMB (fire)    shoot / swing: a click swipes left, the next right, and so on;
##                 a double click is the combo, left-right-centre
##   RMB (alt)     right-click TOGGLES: blaster aim/zoom in-out, sword block on-off
##                 (re-click to undo; with the sword, block just before a bolt lands
##                 to deflect it back). The sniper rifle: a second click while
##                 aimed zooms in further (hand_weapons ads "zoom_steps"), a third
##                 puts it down; its scope draws a digital reticle with the range.
##   R             reload
##   F (throw)     issue #372: hold to aim a grenade (the zoomed view and a dotted
##                 arc to where it lands), let go to throw it. Nothing with none left.
##
## The pure parts are proven headless: WeaponHolder (swap), SwordCombo (chain,
## active frames), Weapon (ammo/reload) and EnergyBlade (stamina, deflect window).

const Weapon := preload("res://src/systems/combat/weapon.gd")
const SwordCombo := preload("res://src/systems/combat/sword_combo.gd")
const WeaponHolder := preload("res://src/systems/combat/weapon_holder.gd")
const BodyAnimator := preload("res://src/systems/anim/body_animator.gd")
const Ads := preload("res://src/systems/look/ads.gd")
const WheelView := preload("res://src/ui/weapon_wheel_view.gd")
const DigitalReticle := preload("res://src/ui/digital_reticle.gd")
const BoltScene := preload("res://scenes/entities/bolt.tscn")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const LOOK_PATH := "res://content/look/hand_weapons.json"

signal fired(weapon_id: String)
signal swung(name: String)
signal deflected(bolt: Node)
signal hit_something(target: Node, damage: float)
signal bolt_fired(origin: Vector3, dir: Vector3, reach: float, bolt: Node)   ## issue #401: LAN shows it to the others
signal threw(grenade: Node)         ## issue #372

var player: CharacterBody3D
var avatar: PlayerAvatar
var rig_node: Node3D                ## camera_rig_node.gd
var bolt_parent: Node3D
## Slot n is number key n and wheel slot n. 4 is the seeker launcher; 5 and 6 are
## left free for guns to come; 7 is the energy blade; 8 is the plasma welder (issue
## #722), a tool, not a gun, after the blade.
const LAUNCHER := "seeker_launcher"
var holder := WeaponHolder.new(["pistol_blaster", "rifle_blaster", "sniper_rifle", LAUNCHER, "", "", "energy_blade", Welder.ITEM])
var guns: Dictionary = {}           ## id -> Weapon (ammo + timing)
var combo: SwordCombo
var wheel := WeaponWheel.new()      ## hold Tab (issue #410)
## Wheel slots after the holder's that do something instead of drawing, in slot
## order from 9: [{ id, run: Callable, can: Callable -> bool, info: Callable ->
## { name, detail, verb } }]. Slot 9 is your droids' safety (DroidController).
var actions: Array = []
const ACTION_IDS := ["droid_safety"]
var look: Dictionary = {}
var cfg: Dictionary = {}            ## core weapon data by id
var enabled := true                 ## false while talking at the bar
var in_range_zone: Callable = Callable()   ## (pos) -> bool: on the sanctioned range?
var off_record_zone: Callable = Callable() ## (pos) -> bool: nobody counts shots here (at the party barge)
var street_zone: Callable = Callable()     ## (pos) -> bool: in a town, where a shot costs standing (unset: everywhere)

var grenade_cfg: Dictionary = {}    ## issue #372: content/core/weapons/grenade.json
var seeker := SeekerAim.new()       ## the seeker launcher's lock, aimed in
var seekers_fired := 0
var last_seeker: Node               ## the last seeker fired
var throw_aiming := false           ## the throw key is held with a grenade to throw
var grenades_thrown := 0
var last_arc: Dictionary = {}       ## the preview's GrenadeArc.trace, while aiming
var last_grenade: Node              ## the last one thrown
var _release_left := -1.0           ## seconds until the swinging hand lets go (< 0: none)
var _release_aim: Array = []        ## [origin, velocity] as the key was let go

var blade_extent := 0.0
var welding := false                ## issue #722: PlayerWelder is welding with it (sparks whatever the trigger)
var _weld_raise := 0.0              ## issue #722: 0 the welder hangs low, 1 held out in front
var aiming := false
var shots := 0
var deflections := 0
var blocks := 0
var sword_hits := 0

var _wheel_view: Control
var _arc_view: GrenadeArcView
var _grenades: Label
var _fire_held := false
var _alt_on := false
var _zoom_step := 0                 ## which of the gun's ads zoom_steps (the sniper's second click)
var _hitstop := 0.0
var _tip_was := Vector3.INF         ## the blade tip last frame of a swing (INF = not swinging)
var _sfx: Dictionary = {}
var _sfx_pitch: Dictionary = {}     ## key -> base pitch (the rifle is the pistol's shot, slowed and deeper)
var _hum: AudioStreamPlayer
var _hud: CanvasLayer
var _cross: Control
var _scope_hud: Control             ## DigitalReticle: the sniper's scope, aimed in
var _lock_view: SeekerLockView      ## the seeker launcher's lock box
var _ammo: Label
var _name: Label
var _name_left := 0.0
var feedback: HitFeedback           ## hit markers + thud (issue #65)

## Issue #133: the Shift sprint. While it is on the gun is down, nothing fires or
## swings, and it spends the blade's stamina (one STA bar for both). Run dry and
## you drop to the run until stamina is back up to sprint_resume.
var sprint_drain := 20.0            ## stamina per second (100 lasts 5 s)
var sprint_resume := 25.0
var sprinting := false
var winded := false


func setup(p: CharacterBody3D, a: PlayerAvatar, rig: Node3D, bolts_into: Node3D) -> void:
	player = p
	avatar = a
	rig_node = rig
	bolt_parent = bolts_into
	look = CoreContent.read_json(LOOK_PATH)
	for id in holder.weapon_ids():
		cfg[id] = GearUpgrades.apply(CoreContent.read_json("res://content/core/weapons/%s.json" % id), id)
		if id != "energy_blade" and id != Welder.ITEM:
			guns[id] = Weapon.new(cfg[id])
	combo = SwordCombo.new(cfg.get("energy_blade", {}))
	grenade_cfg = CoreContent.read_json(Grenade.CFG_PATH)
	seeker.configure(cfg.get(LAUNCHER, {}))
	holder.can_draw = func(id): return WorldState.weapon_allowed(id)      # issue #200: a story save starts with the pistol only
	_setup_wheel()
	avatar.build_weapons(holder.weapon_ids())
	avatar.set_blade_extent(0.0)


## Issue #410: the wheel shows the holder's slots and asks it what may be drawn.
func _setup_wheel() -> void:
	var w: Dictionary = look.get("wheel", {})
	wheel.set_slots(holder.slots + ACTION_IDS)
	wheel.can_draw = func(id):
		if id in ACTION_IDS:
			var a := action(id)
			return not a.is_empty() and bool(a.can.call())    # dim until something is hooked up
		return holder.can_draw.call(id)
	wheel.hold_time = float(w.get("hold_time", wheel.hold_time))
	wheel.dead_zone = float(w.get("dead_zone", wheel.dead_zone))
	wheel.mouse_pixels = float(w.get("mouse_pixels", wheel.mouse_pixels))
	if _wheel_view != null:
		_wheel_view.radius = float(w.get("radius", _wheel_view.radius))
		_wheel_view.inner = float(w.get("inner", _wheel_view.inner))


## A wheel action (slot 9 on: ACTION_IDS): `run` when picked or its number key is
## pressed, `can` whether it is lit, `info` its name and state on the wheel.
func add_action(id: String, run: Callable, can: Callable, info: Callable) -> void:
	actions = actions.filter(func(a): return str(a.id) != id)
	actions.append({ "id": id, "run": run, "can": can, "info": info })


func action(id: String) -> Dictionary:
	for a in actions:
		if str(a.id) == id:
			return a
	return {}


## Runs a wheel action now. False when there is none or it is not available.
func run_action(id: String) -> bool:
	var a := action(id)
	if a.is_empty() or not bool(a.can.call()):
		return false
	a.run.call()
	return true


## Issue #208: the fence fitted an upgrade: each gun takes its data again with
## every upgrade on (the magazine keeps its rounds).
func refit() -> void:
	for id in guns:
		cfg[id] = GearUpgrades.apply(CoreContent.read_json("res://content/core/weapons/%s.json" % id), id)
		(guns[id] as Weapon).config = cfg[id]
	seeker.configure(cfg.get(LAUNCHER, {}))


## Issue #703: a gun just sold goes back in its holster if it is out (or being
## drawn); any other weapon in hand stays.
func put_away(id: String) -> void:
	if id != "" and (holder.current == id or holder.pending == id):
		holder.request("")


func _ready() -> void:
	name = "Weapons"
	_build_sfx()
	_build_hud()
	_arc_view = GrenadeArcView.new()
	_arc_view.name = "GrenadeArc"
	add_child(_arc_view)


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseMotion:
		wheel.move_mouse((event as InputEventMouseMotion).relative)
	if event is InputEventMouseButton and event.pressed and not wheel.is_open:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			holder.cycle(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			holder.cycle(1)
	for n in holder.slots.size():
		if InputMap.has_action("weapon_%d" % (n + 1)) and event.is_action_pressed("weapon_%d" % (n + 1)):
			holder.request_slot(n + 1)
	for k in ACTION_IDS.size():           # 9: the droids' safety, all at once
		var key := "weapon_%d" % (holder.slots.size() + k + 1)
		var a := action(ACTION_IDS[k])
		if not a.is_empty() and InputMap.has_action(key) and event.is_action_pressed(key):
			a.run.call()                  # it says so itself when there is nothing to toggle
	if event.is_action_pressed("weapon_last"):
		holder.request_last()
	if event.is_action_pressed("weapon_cycle"):
		wheel.press()
	elif event.is_action_released("weapon_cycle"):
		_release_cycle()
	if event.is_action_pressed("holster"):
		holder.request("")
	if event.is_action_pressed("reload") and guns.has(holder.current) and (holder.current != LAUNCHER or seeker_rounds() > 0):
		(guns[holder.current] as Weapon).start_reloading()
	if wheel.is_open and (event.is_action_pressed("fire") or event.is_action_pressed("alt_fire")):
		return          # choosing a weapon, not using one
	if event.is_action_pressed("fire"):
		_fire_held = true
		if holder.current == "energy_blade" and holder.is_ready() and not sprinting:
			if combo.attack():
				_on_swing_started()
	elif event.is_action_released("fire"):
		_fire_held = false
	if event.is_action_pressed("alt_fire"):
		toggle_alt()
	if InputMap.has_action("throw"):
		if event.is_action_pressed("throw"):
			press_throw()
		elif event.is_action_released("throw"):
			release_throw()


## Tab let go: a tap cycles as it always did; after a hold it draws what the wheel
## points at. The weapon already in hand is left alone (the number key would
## holster it).
func _release_cycle() -> void:
	var was_held := wheel.is_held()
	var was_open := wheel.is_open
	var id := wheel.release()
	if was_open:
		_wheel_closed()
		if not action(id).is_empty():
			run_action(id)                # slot 9: toggles, draws nothing
			return
		var target := holder.pending if holder.is_swapping() else holder.current
		if id != "" and id != target:
			holder.request(id)
	elif was_held:
		holder.cycle_to_empty()


func _wheel_opened() -> void:
	_fire_held = false
	_alt_on = false
	if rig_node != null and "look_blocked" in rig_node:
		rig_node.look_blocked = true
	if player != null and "move_blocked" in player:
		player.move_blocked = true
	if _wheel_view != null:
		_wheel_view.current_id = holder.current


func _wheel_closed() -> void:
	if rig_node != null and "look_blocked" in rig_node:
		rig_node.look_blocked = false
	if player != null and "move_blocked" in player:
		player.move_blocked = false


## WASD and the arrows as a direction for the wheel (y down).
func _wheel_keys() -> Vector2:
	var x := Input.get_axis("move_left", "move_right") + float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
	var y := Input.get_axis("move_forward", "move_back") + float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP))
	return Vector2(clampf(x, -1.0, 1.0), clampf(y, -1.0, 1.0))


## Bot / test seam: drive the same paths without input events.
func press_fire() -> void:
	_fire_held = true
	if holder.current == "energy_blade" and holder.is_ready() and not sprinting and combo.attack():
		_on_swing_started()


func release_fire() -> void:
	_fire_held = false


## Issue #372: the throw key down: aim, if there is a grenade to throw.
func press_throw() -> void:
	if not enabled or wheel.is_open or sprinting or grenades() <= 0 or player.get("is_downed") == true \
			or _release_left >= 0.0:
		return
	throw_aiming = true
	_fire_held = false


## Let go: the arm swings over (ThrowPose) and the grenade leaves the hand
## part way through, along the arc shown then. Returns whether a throw started.
func release_throw() -> bool:
	if not throw_aiming:
		return false
	throw_aiming = false
	if _arc_view != null:
		_arc_view.hide_arc()
	if not enabled or grenades() <= 0:
		return false
	var delay := ThrowPose.release_delay(ThrowPose.spec(avatar.look if avatar != null else look))
	if avatar != null:
		avatar.start_throw_swing()
	if delay <= 0.0 or avatar == null:
		throw_grenade(throw_origin(), throw_velocity())
		return true
	_release_left = delay
	_release_aim = [throw_origin(), throw_velocity()]
	return true


## How many grenades the player carries.
func grenades() -> int:
	return WorldState.inventory.count(str(grenade_cfg.get("item", "grenade")))


## Throw one from `at` at `v` (world): one comes out of the inventory.
func throw_grenade(at: Vector3, v: Vector3) -> Node:
	if not WorldState.inventory.remove(str(grenade_cfg.get("item", "grenade"))):
		return null
	var g := Grenade.new()
	g.setup(grenade_cfg, at, v, player)
	g.player = player
	g.host = player.get_parent() if player != null else null
	var into: Node = bolt_parent if bolt_parent != null else (player.get_parent() if player != null else null)
	if into != null:
		into.add_child(g)
		g.global_position = at
	grenades_thrown += 1
	last_grenade = g
	_play("blade_swing")
	threw.emit(g)
	return g


## Where a throw leaves the hand: shoulder height, a little to the right and ahead.
func throw_origin() -> Vector3:
	var up := _up()
	var view := _view()
	var right := view.basis.x.normalized()
	var fwd := -view.basis.z.normalized()
	var flat := (fwd - up * fwd.dot(up)).normalized() if absf(fwd.dot(up)) < 0.99 else fwd
	return avatar.global_position + up * 1.55 + right * 0.28 + flat * 0.35


## The throw along the view, lifted (GrenadeArc.launch_velocity).
func throw_velocity() -> Vector3:
	return GrenadeArc.launch_velocity(-_view().basis.z, _up(), float(grenade_cfg.get("throw_speed", 30.0)),
		float(grenade_cfg.get("lift_deg", 18.0)))


## The preview: the arc from the hand to where it first touches (the same steps
## and rays the grenade uses).
func throw_arc() -> Dictionary:
	var space := player.get_world_3d().direct_space_state if player != null and player.is_inside_tree() else null
	var thrower := player
	var hit := func(a: Vector3, b: Vector3) -> Dictionary:
		return Grenade.ray(space, a, b, thrower) if space != null else {}
	var up_at := func(p: Vector3) -> Vector3:
		return PlanetSphere.current.up_at(p) if PlanetSphere.current != null else Vector3.UP
	return GrenadeArc.trace(throw_origin(), throw_velocity(), float(grenade_cfg.get("gravity", 20.0)), up_at, hit,
		float(grenade_cfg.get("preview_s", 4.0)), 1.0 / float(Engine.physics_ticks_per_second))


func _up() -> Vector3:
	var p: Vector3 = player.global_position if player != null else Vector3.ZERO
	return PlanetSphere.current.up_at(p) if PlanetSphere.current != null else Vector3.UP


func _view() -> Transform3D:
	var cam: Camera3D = rig_node.camera() if rig_node != null else null
	if cam != null and cam.is_inside_tree():
		return rig_node.aim_transform() if rig_node.has_method("aim_transform") else cam.global_transform
	return avatar.global_transform.rotated_local(Vector3.UP, PI) if avatar != null else Transform3D.IDENTITY


func _tick_throw(dt: float) -> void:
	if _release_left >= 0.0:
		_release_left -= dt
		if _release_left < 0.0:
			# Along the arc shown when the key came up (the view may have moved since):
			# from where the hand is now, at the speed and heading the dots promised.
			throw_grenade(throw_origin(), _release_aim[1] if _release_aim.size() == 2 else throw_velocity())
	if avatar != null:
		avatar.throw_hold = throw_aiming
	if throw_aiming and (not enabled or grenades() <= 0 or player.get("is_downed") == true or wheel.is_open):
		throw_aiming = false
	if not throw_aiming:
		last_arc = {}
		if _arc_view != null and _arc_view.visible:
			_arc_view.hide_arc()
		return
	last_arc = throw_arc()
	if _arc_view != null:
		_arc_view.show_arc(last_arc, int(grenade_cfg.get("preview_every", 3)))


func set_alt(on: bool) -> void:
	_alt_on = on
	if not on:
		_zoom_step = 0


## Right-click: flip aim (blaster zoom) with the sword's block. Re-click undoes it,
## except on a gun with more zoom steps (the sniper): aimed, it zooms in a step,
## and only past the last one goes back down.
func toggle_alt() -> void:
	if _alt_on and guns.has(holder.current) and _zoom_step + 1 < Ads.zoom_steps(look, holder.current):
		_zoom_step += 1
		return
	_alt_on = not _alt_on
	_zoom_step = 0


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		wheel.cancel()
		_wheel_closed()
		_fire_held = false
		_alt_on = false
		throw_aiming = false
		_release_left = -1.0
		if _arc_view != null:
			_arc_view.hide_arc()
		combo.set_block(false)
		aiming = false
		if rig_node != null:
			rig_node.set_zoom(1.0)
	_hud.visible = on


# ------------------------------------------------------------------ frame

func _physics_process(dt: float) -> void:
	if player == null:
		return
	if wheel.is_held() and wheel.tick(dt):
		_wheel_opened()
	if wheel.is_open:
		wheel.push_keys(_wheel_keys())
		if player.get("is_downed") == true:
			wheel.cancel()
			_wheel_closed()
	for ev in holder.update(dt):
		_on_holder_event(str(ev))
	var cur := holder.current
	# Blade extent follows the swap: ignite while drawing, retract while holstering.
	var want := 0.0
	if cur == "energy_blade":
		want = 1.0 if holder.phase != WeaponHolder.Phase.HOLSTERING else 0.0
	blade_extent = move_toward(blade_extent, want, dt / 0.15)
	avatar.set_blade_extent(blade_extent)
	if _hum != null:
		var on := cur == "energy_blade" and blade_extent > 0.5
		if on and not _hum.playing:
			_hum.play()
		elif not on and _hum.playing:
			_hum.stop()

	_tick_sprint(dt)
	_tick_throw(dt)

	# Guns tick every frame (cooldowns, reloads) whether or not the trigger is down.
	# Issue #87: in third person a resting gun comes up first, then fires.
	avatar.aim_wanted = enabled and not sprinting and (_fire_held or _alt_on)
	# Third person: the gun points where the crosshair does, not straight out of the chest.
	avatar.aim_target = aim_point() if not avatar.first_person and guns.has(cur) else Vector3.INF
	for id in guns:
		var g: Weapon = guns[id]
		var trigger: bool = enabled and id == cur and holder.is_ready() and _fire_held and avatar.gun_up() \
			and not sprinting and not throw_aiming and not (avatar != null and avatar.throwing())
		if id == LAUNCHER and seeker_rounds() <= 0:
			trigger = false                 # it loads your grenades: none, no shot
		var r: int = g.start_firing(dt, trigger)
		if r == Weapon.Result.SHOT:
			if id == LAUNCHER:
				fire_seeker()
				if seeker_rounds() > 0:
					g.start_reloading()     # the next one goes in now
			else:
				_shoot(id)
	aiming = enabled and guns.has(cur) and holder.is_ready() and _alt_on and not sprinting
	seeker.update(dt, aiming and cur == LAUNCHER, _view().origin, -_view().basis.z, get_tree() if is_inside_tree() else null)
	if not _alt_on:
		_zoom_step = 0
	if rig_node != null:
		# Each gun has its own magnification (issue #65): fov = base / mag.
		if throw_aiming:
			rig_node.set_zoom(1.0 / maxf(1.0, float(grenade_cfg.get("aim_mag", 1.25))))
		else:
			rig_node.set_zoom(Ads.zoom(look, cur, _zoom_step) if aiming else 1.0)
		avatar.ads_camera = rig_node.camera()
		var cam: Camera3D = rig_node.camera()
		avatar.ads_relief_scale = Ads.relief_scale(look, cur, float(rig_node.get("base_fov") if rig_node.get("base_fov") != null else 75.0), cam.fov) \
			if guns.has(cur) and cam != null else 1.0
	avatar.ads_on = aiming

	# Sword.
	var sdt := dt * (0.08 if _hitstop > 0.0 else 1.0)
	_hitstop = maxf(0.0, _hitstop - dt)
	combo.set_block(enabled and cur == "energy_blade" and holder.is_ready() and _alt_on and not sprinting)
	for ev in combo.update(sdt):
		if str(ev).begins_with("swing:"):
			_on_swing_started()
		elif str(ev) == "block_broken":
			# Out of stamina: let go of the toggle, or the guard goes straight back
			# up the moment the cooldown ends and stamina never gets to recover.
			_alt_on = false
	if cur == "energy_blade" and combo.is_active():
		_sword_hits()
	else:
		_tip_was = Vector3.INF
	if cur == "energy_blade" and blade_extent > 0.5:
		_intercept_bolts()
	avatar.sword_pose = combo.pose(avatar.first_person) if cur == "energy_blade" else {}
	avatar.sword_trail_on = cur == "energy_blade" and combo.cutting()
	avatar.current = cur
	avatar.drawn = holder.drawn()
	avatar.reload = (guns[cur] as Weapon).reload_progress() if guns.has(cur) else -1.0
	# Issue #722: the welder hangs low; fire held (or PlayerWelder welding) brings it
	# up and out in front over Welder.raise_s, and it sparks once it is up.
	var weld_on := cur == Welder.ITEM and holder.is_ready() and (welding or (enabled and _fire_held and not sprinting))
	_weld_raise = move_toward(_weld_raise, 1.0 if weld_on else 0.0, dt / Welder.raise_s())
	avatar.weld_raise = _weld_raise
	avatar.set_welder_fx(weld_on and _weld_raise > 0.75)
	_update_hud(dt)


func upper_mode() -> String:
	match holder.current:
		"pistol_blaster":
			return BodyAnimator.UPPER_AIM
		"rifle_blaster", "sniper_rifle", LAUNCHER:
			return BodyAnimator.UPPER_RIFLE
		"energy_blade", "plasma_welder":
			return BodyAnimator.UPPER_SWORD
	return BodyAnimator.UPPER_FREE


## Issue #133: read the sprint off the movement controller, spend stamina on it and
## tell the controller whether it may keep sprinting.
func _tick_sprint(dt: float) -> void:
	var ctl = player.get("controller")
	if ctl == null or not ctl.has_method("is_dashing"):
		sprinting = false
		return
	sprinting = ctl.is_dashing()
	var b = combo.blade
	if sprinting:
		b.exert(sprint_drain * dt)
	if b.stamina <= 0.0:
		winded = true
	elif winded and b.stamina >= sprint_resume:
		winded = false
	ctl.dash_allowed = not winded
	avatar.sprint_lowered = sprinting


func _on_holder_event(ev: String) -> void:
	var parts := ev.split(":")
	match parts[0]:
		"drawing":
			_zoom_step = 0
			if parts[1] == "energy_blade":
				_alt_on = false     # an aim toggled on with a gun is not a block
			_play("blade_on" if parts[1] == "energy_blade" else "swap")
			_show_name(str(cfg.get(parts[1], {}).get("label", parts[1])))
		"holstered":
			if parts[1] == "energy_blade":
				_play("blade_off")
				combo.reset()
			if holder.pending == "":
				_show_name("Holstered")


# ------------------------------------------------------------------ blasters

## Where the crosshair points: the first thing under the screen center. In the
## cinematic view (no crosshair) it is the third person view's center.
func aim_point() -> Vector3:
	var cam: Camera3D = rig_node.camera() if rig_node != null else null
	if cam == null or not cam.is_inside_tree():
		return avatar.global_position + avatar.global_basis.z * 50.0
	var view: Transform3D = rig_node.aim_transform() if rig_node.has_method("aim_transform") else cam.global_transform
	var from := view.origin
	var dir := -view.basis.z
	var to := from + dir * maxf(250.0, float(cfg.get(holder.current, {}).get("range", 0.0)))
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [player.get_rid()]
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else to


## Metres from the eye to whatever is under the screen centre, out to `reach`;
## -1 when nothing is (open sky). The sniper scope's rangefinder.
func aim_range(reach := 1000.0) -> float:
	var cam: Camera3D = rig_node.camera() if rig_node != null else null
	if cam == null or not cam.is_inside_tree():
		return -1.0
	var view: Transform3D = rig_node.aim_transform() if rig_node.has_method("aim_transform") else cam.global_transform
	var q := PhysicsRayQueryParameters3D.create(view.origin, view.origin - view.basis.z * reach)
	q.exclude = [player.get_rid()]
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	return view.origin.distance_to(hit.position) if not hit.is_empty() else -1.0


## Degrees a shot may wander: a touch of spread, less when aiming. A gun with
## "hip_spread_deg" (the sniper) uses that instead when not aimed in.
static func shot_spread_deg(c: Dictionary, aimed: bool) -> float:
	var deg := float(c.get("spread_deg", 1.2))
	if aimed:
		return deg * 0.35
	return float(c.get("hip_spread_deg", deg))


func _shoot(id: String) -> void:
	var c: Dictionary = cfg[id]
	var origin := avatar.muzzle_position()
	var target := aim_point()
	var dir := (target - origin).normalized()
	var spread := deg_to_rad(shot_spread_deg(c, aiming))
	if spread > 0.0:        # none (the sniper, scoped in): dead on the crosshair
		dir = dir.rotated(dir.cross(Vector3.UP).normalized(), randf_range(-spread, spread)).rotated(Vector3.UP, randf_range(-spread, spread))
	var b = BoltScene.instantiate()
	b.direction = dir
	b.speed = float(c.get("bolt_speed", 40.0))
	b.damage = float(c.get("damage", 10.0))
	b.range_m = float(c.get("range", 80.0))
	b.shooter = player
	b.stylize = true
	b.sweep = true
	b.color = Color.html(str(c.get("bolt_color", "#ff6a2a")))
	b.streak_length = float(look.get("bolt", {}).get("length", 0.7))
	b.streak_radius = float(look.get("bolt", {}).get("radius", 0.018))
	b.on_hit.connect(func(t): hit_something.emit(t, b.damage))
	if bolt_parent != null:
		bolt_parent.add_child(b)
		b.global_position = origin
	bolt_fired.emit(origin, dir, minf(origin.distance_to(target) + 0.3, b.range_m), b)
	shots += 1
	if rig_node != null:
		rig_node.kick(float(c.get("recoil", 2.0)) * (0.5 if aiming else 1.0))
		rig_node.shake(0.15)
	_play("shot_" + id)
	_muzzle_flash(origin, dir, b.color)
	avatar.fire_kick()
	var in_range: bool = in_range_zone.is_valid() and bool(in_range_zone.call(player.global_position))
	if not (off_record_zone.is_valid() and bool(off_record_zone.call(player.global_position))):
		WorldState.on_player_fired(in_range, in_street(player.global_position))
	# Guards hear it (NoiseEvents). On the range it is "shot_range", which a brain can shrug off.
	NoiseEvents.emit(avatar.global_position, float(c.get("noise_radius", 45.0)), "shot_range" if in_range else "shot")
	fired.emit(id)


## In a town, where people hear a shot (street_zone; unset, everywhere counts).
func in_street(p: Vector3) -> bool:
	return not street_zone.is_valid() or bool(street_zone.call(p))


## A shot off the speeder the player rides, fired at `at`: it counts as one from
## a blaster on foot (in the street it costs standing: WorldState.on_player_fired)
## and guards hear it out to `noise_radius`. There is no practice range in the saddle.
func report_ride_shot(at: Vector3, noise_radius: float) -> void:
	if not (off_record_zone.is_valid() and bool(off_record_zone.call(at))):
		WorldState.on_player_fired(false, in_street(at))
	NoiseEvents.emit(at, noise_radius, "shot")


## How many seekers the launcher can fire: the grenades you carry (its "item").
func seeker_rounds() -> int:
	return WorldState.inventory.count(str(cfg.get(LAUNCHER, {}).get("item", "grenade")))


## One seeker off the tube (one grenade out of the inventory): at the crosshair,
## homing on the locked target if there is one, straight if not. The ship
## missile's bolt made small: it turns after `seek`, goes up like a vehicle where
## it lands and hurts everything round it. Returns it, or null with no grenade.
func fire_seeker() -> Node:
	var c: Dictionary = cfg.get(LAUNCHER, {})
	if not WorldState.inventory.remove(str(c.get("item", "grenade"))):
		return null
	var origin := avatar.muzzle_position()
	var dir := (aim_point() - origin).normalized()
	if dir == Vector3.ZERO:
		dir = -_view().basis.z
	var b = BoltScene.instantiate()
	b.direction = dir
	b.speed = float(c.get("bolt_speed", 70.0))
	b.damage = float(c.get("damage", 90.0))
	b.soft_damage = float(c.get("personnel_damage", 200.0))
	b.range_m = float(c.get("range", 700.0))
	b.shooter = player
	b.stylize = true
	b.sweep = true
	b.color = Color.html(str(c.get("color", "#ffd28a")))
	b.streak_length = float(c.get("length", 1.0))
	b.streak_radius = float(c.get("width", 0.2)) * 0.5
	b.seek = seeker.seek_node()
	b.turn_rate = float(c.get("turn_rate", 2.4))
	b.proximity = float(c.get("proximity", 3.0)) if b.seek != null else 0.0
	b.blast_size = float(c.get("blast_size", 0.6))
	# Where it bursts it is the grenade it loaded: that weapon's blast ("blast").
	b.blast = CoreContent.read_json("res://content/core/weapons/%s.json" % str(c.get("blast", "grenade")))
	var sphere := PlanetSphere.current
	if sphere != null:
		# Round the ball, the ground far off has no collider: ask how high it is.
		b.over_ground = func(p: Vector3) -> float: return sphere.height_above_ground(p)
		b.ground_up = func(p: Vector3) -> Vector3: return sphere.up_at(p)
	b.on_hit.connect(func(t): hit_something.emit(t, b.damage))
	b.on_splash.connect(func(t): hit_something.emit(t, float(b.blast.get("blast_damage", 0.0))))
	if bolt_parent != null:
		bolt_parent.add_child(b)
		b.global_position = origin
	bolt_fired.emit(origin, dir, b.range_m, b)
	seekers_fired += 1
	last_seeker = b
	shots += 1
	if rig_node != null:
		rig_node.kick(float(c.get("recoil", 6.0)) * (0.5 if aiming else 1.0))
		rig_node.shake(0.35)
	Sound.play("ship_missile", origin)
	_muzzle_flash(origin, dir, b.color)
	avatar.fire_kick()
	var in_range: bool = in_range_zone.is_valid() and bool(in_range_zone.call(player.global_position))
	if not (off_record_zone.is_valid() and bool(off_record_zone.call(player.global_position))):
		WorldState.on_player_fired(in_range, in_street(player.global_position))
	NoiseEvents.emit(avatar.global_position, float(c.get("noise_radius", 90.0)), "shot_range" if in_range else "shot")
	fired.emit(LAUNCHER)
	return b


## A short orange light at the muzzle. At the muzzle itself it was ~0.35 m from
## the grip hand and turned the whole glove and sleeve flat orange (issue #229).
func _muzzle_flash(at: Vector3, dir: Vector3, col: Color) -> void:
	if not is_inside_tree():
		return
	var ml: Dictionary = look.get("muzzle_light", {})
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = float(ml.get("energy", 6.0))
	l.omni_range = float(ml.get("range", 4.5))
	l.shadow_enabled = false
	var host: Node = bolt_parent if bolt_parent != null else self
	host.add_child(l)
	l.global_position = at + dir * float(ml.get("ahead", 0.0))
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.08)
	tw.tween_callback(l.queue_free)


# ------------------------------------------------------------------ sword

func _on_swing_started() -> void:
	_play("blade_swing")
	swung.emit(str(combo.swing_def().name))


func _sword_hits() -> void:
	var space := player.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = 0.2
	var pts := avatar.blade_points([0.35, 0.7, 1.0])
	# Which way the blade is sweeping: a sword kill flings the body that way.
	var sweep := Vector3.ZERO
	if not pts.is_empty():
		if _tip_was != Vector3.INF:
			sweep = pts[-1] - _tip_was
		_tip_was = pts[-1]
	for p in pts:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(Basis(), p)
		q.exclude = [player.get_rid()]
		q.collide_with_areas = false
		for r in space.intersect_shape(q, 8):
			var col: Object = r.collider
			var target := _damage_receiver(col)
			if target == null:
				continue
			var key := target.get_instance_id()
			if combo.hits_this_swing.has(key):
				continue
			combo.hits_this_swing[key] = true
			var dmg := float(combo.damage())
			if target.has_method("apply_blade_hit"):
				target.apply_blade_hit(dmg, _fling_dir(sweep, target))
			else:
				target.apply_damage(dmg)
			sword_hits += 1
			ExplosionFx.bolt(player.get_parent(), p)      # sparks where the blade bit
			var heavy: bool = combo.swing_def().heavy
			_hitstop = 0.09 if heavy else 0.06          # the combo's centre chop lands harder
			_play("blade_clash")
			if rig_node != null:
				rig_node.shake(0.6 if heavy else 0.35)
			hit_something.emit(target, dmg)


## Mostly along the blade's sweep, a little away from the player so nobody is
## flung back into you; straight away when the blade was not moving sideways.
func _fling_dir(sweep: Vector3, target: Object) -> Vector3:
	var away := Vector3.ZERO
	if target is Node3D:
		away = (target as Node3D).global_position - player.global_position
	away = Vector3(away.x, 0.0, away.z).normalized()
	var side := Vector3(sweep.x, 0.0, sweep.z)
	if side.length() < 0.001:
		return away
	return (side.normalized() + away * 0.35).normalized()


static func _damage_receiver(o: Object) -> Object:
	if o == null:
		return null
	if o.has_method("apply_damage"):
		return o
	if o is Node and (o as Node).get_parent() != null and (o as Node).get_parent().has_method("apply_damage"):
		return (o as Node).get_parent()
	return null


## Enemy bolts that reach the blade: deflect (timed block or a live swing), block
## (late), or let through.
func _intercept_bolts() -> void:
	var chest: Vector3 = avatar.global_position + Vector3(0, 1.25, 0)
	for b in get_tree().get_nodes_in_group("bolts"):
		if not is_instance_valid(b) or b.shooter == player or b.get_meta("intercepted", false):
			continue
		var to_me: Vector3 = chest - b.global_position
		if to_me.length() > 1.5 or b.direction.dot(to_me) <= 0.0:
			continue
		var res := intercept(b)
		if res == "pierced":
			continue
		b.set_meta("intercepted", true)


## Resolve one incoming bolt. Returns "deflected", "blocked" or "pierced".
func intercept(b: Node) -> String:
	var res: int
	if combo.mode == SwordCombo.Mode.SWING and combo.is_active():
		res = combo.blade.BoltResult.DEFLECTED
	else:
		res = combo.blade.intercept_bolt()
	match res:
		combo.blade.BoltResult.DEFLECTED:
			var back: Vector3
			if b.shooter is Node3D and is_instance_valid(b.shooter):
				back = ((b.shooter as Node3D).global_position + Vector3(0, 0.3, 0) - b.global_position).normalized()
			else:
				back = (aim_point() - b.global_position).normalized()
			b.reflect(back, player)
			if b.reflected == 1:    # a bolt you sent back that lands counts as your hit
				b.on_hit.connect(func(t): hit_something.emit(t, b.damage))
			deflections += 1
			WorldState.on_deflection()
			_play("blade_deflect")
			deflected.emit(b)
			return "deflected"
		combo.blade.BoltResult.BLOCKED:
			b.apply_to(null)
			blocks += 1
			_play("blade_clash")
			if rig_node != null:
				rig_node.shake(0.2)
			return "blocked"
	return "pierced"


## Issue #303: your blade met the dark master's (a parry either way): the clash
## sound, a short hitstop and a jolt of the camera.
func on_clash() -> void:
	_hitstop = 0.08
	_play("blade_clash")
	if rig_node != null:
		rig_node.shake(0.5)


# ------------------------------------------------------------------ audio + hud

func _build_sfx() -> void:
	var sounds: Dictionary = CoreContent.read_json(LOOK_PATH).get("sounds", {})
	var map := {
		"swap": sounds.get("swap", ""), "blade_on": sounds.get("blade_on", ""),
		"blade_off": sounds.get("blade_off", ""), "blade_swing": sounds.get("blade_swing", ""),
		"blade_clash": sounds.get("blade_clash", ""), "blade_deflect": sounds.get("blade_deflect", ""),
	}
	var lk: Dictionary = CoreContent.read_json(LOOK_PATH)
	var blade_vol: Dictionary = lk.get("blade_volume", {})
	for id in lk:
		if lk[id] is Dictionary and str(lk[id].get("sound", "")) != "":
			map["shot_" + id] = lk[id].sound
			_sfx_pitch["shot_" + id] = float(lk[id].get("sound_pitch", 1.0))
	for k in map:
		var path := str(map[k])
		if path == "" or not ResourceLoader.exists(path):
			continue
		var p := AudioStreamPlayer.new()
		p.stream = load(path)
		# Issue #16: the blade sat on top of everything; its sounds are a step down.
		p.volume_db = float(blade_vol.get("db", -13.0)) if k.begins_with("blade") else -6.0
		p.max_polyphony = 4
		p.bus = Sound.SFX_BUS
		add_child(p)
		_sfx[k] = p
	var hum_path := str(sounds.get("blade_hum", ""))
	if hum_path != "" and ResourceLoader.exists(hum_path):
		var s = load(hum_path)
		if s is AudioStreamWAV:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(s.get_length() * s.mix_rate)
		_hum = AudioStreamPlayer.new()
		_hum.stream = s
		_hum.volume_db = float(blade_vol.get("hum_db", -24.0))
		_hum.bus = Sound.SFX_BUS
		add_child(_hum)


func _play(key: String) -> void:
	if _sfx.has(key) and is_inside_tree():
		var p: AudioStreamPlayer = _sfx[key]
		p.pitch_scale = float(_sfx_pitch.get(key, 1.0)) * randf_range(0.94, 1.06)
		p.play()


## The crosshair shows with a gun ready, unless a cinematic (the bar's two-shot, or
## V's cinematic view) owns the camera or the sights are up in first person (then
## the sight is the crosshair).
static func crosshair_shown(has_gun: bool, ready: bool, overridden: bool, first_person: bool, ads_blend: float) -> bool:
	return has_gun and ready and not overridden and not (first_person and ads_blend >= 0.95)


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "WeaponHUD"
	_hud.layer = 4
	add_child(_hud)
	_cross = Control.new()
	_cross.set_anchors_preset(Control.PRESET_CENTER)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_cross)
	feedback = HitFeedback.new()
	add_child(feedback)
	feedback.setup(_hud)
	hit_something.connect(feedback.on_hit)
	for r in [Rect2(-12, -1, 7, 2), Rect2(5, -1, 7, 2), Rect2(-1, -12, 2, 7), Rect2(-1, 5, 2, 7), Rect2(-1, -1, 2, 2)]:
		var c := ColorRect.new()
		c.position = r.position
		c.size = r.size
		c.color = Color(1, 0.92, 0.8, 0.85)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cross.add_child(c)
	_scope_hud = DigitalReticle.new()
	_hud.add_child(_scope_hud)
	_lock_view = SeekerLockView.new()
	_hud.add_child(_lock_view)
	_ammo = _label(Control.PRESET_BOTTOM_RIGHT, Vector2(-220, -114), 26)
	_name = _label(Control.PRESET_BOTTOM_RIGHT, Vector2(-220, -148), 18)
	_grenades = _label(Control.PRESET_BOTTOM_RIGHT, Vector2(-220, -80), 18)
	var view := WheelView.new()
	view.wheel = wheel
	view.info = _wheel_info
	_wheel_view = view
	_hud.add_child(view)
	_setup_wheel()


## What the wheel says about a weapon id: its name, and a gun's rounds.
func _wheel_info(id: String) -> Dictionary:
	var a := action(id)
	if not a.is_empty():
		return a.info.call()
	var detail := ""
	if id == LAUNCHER:
		detail = "%d SEEKERS" % seeker_rounds() if seeker_rounds() > 0 else "NO GRENADES"
	elif guns.has(id):
		var g: Weapon = guns[id]
		detail = "RELOADING" if g.is_reloading() else "%d / %d" % [g.ammo, int(g.config.get("mag", 0))]
	return { "name": str(cfg.get(id, {}).get("label", id)), "detail": detail }


func _label(preset: int, offset: Vector2, size: int) -> Label:
	var l := Label.new()
	l.set_anchors_preset(preset)
	l.offset_left = offset.x
	l.offset_top = offset.y
	l.offset_right = offset.x + 190
	l.offset_bottom = offset.y + 32
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(l)
	return l


func _show_name(text: String) -> void:
	if _name != null:
		_name.text = text
		_name_left = 1.6


func _update_hud(dt: float) -> void:
	if _hud == null:
		return
	var cur := holder.current
	_cross.visible = crosshair_shown(guns.has(cur), holder.is_ready(),
		rig_node != null and (rig_node.is_overridden() or rig_node.has_method("is_cinematic") and rig_node.is_cinematic()),
		avatar.first_person, avatar.ads_blend)
	_update_scope_hud(cur)
	_update_lock_view(cur)
	if cur == LAUNCHER:
		var n_s := seeker_rounds()
		_ammo.text = "NO GRENADES" if n_s <= 0 else ("LOADING" if (guns[cur] as Weapon).is_reloading() else \
			"%s %d" % [str(cfg.get(LAUNCHER, {}).get("hud", "SEEKERS")), n_s])
		_ammo.visible = true
	elif guns.has(cur):
		var g: Weapon = guns[cur]
		_ammo.text = "RELOADING" if g.is_reloading() else "%d / %d" % [g.ammo, int(g.config.get("mag", 0))]
		_ammo.visible = true
	else:
		_ammo.visible = false
	_name_left = maxf(0.0, _name_left - dt)
	_name.visible = _name_left > 0.0
	var n := grenades()
	_grenades.visible = n > 0
	if n > 0:
		_grenades.text = "%s  x%d" % [str(grenade_cfg.get("hud", "GRENADES")), n]


## The seeker launcher's lock: a box on what it is locking, the ring filling round
## it, LOCKED once it holds. Third person and first, while aimed in with it.
func _update_lock_view(cur: String) -> void:
	var t: Node3D = seeker.target if cur == LAUNCHER and aiming else null
	_lock_view.visible = t != null and is_instance_valid(t)
	if not _lock_view.visible:
		return
	_lock_view.target_pos = t.global_position
	_lock_view.fraction = seeker.fraction()
	_lock_view.locked = seeker.locked()
	_lock_view.dist = _view().origin.distance_to(t.global_position)
	_lock_view.queue_redraw()


## The sniper's digital reticle (its scope spec "digital"), fully aimed in first
## person: inside the scope's opening, with the range to what is under it and the zoom.
func _update_scope_hud(cur: String) -> void:
	var sc: Dictionary = (look.get(cur, {}) as Dictionary).get("scope", {})
	var cam: Camera3D = rig_node.camera() if rig_node != null else null
	var on := guns.has(cur) and bool(sc.get("digital", false)) and avatar.first_person \
		and avatar.ads_blend >= 0.95 and cam != null
	_scope_hud.visible = on
	if not on:
		return
	var relief := float(Ads.spec(look, cur).relief) * avatar.ads_relief_scale
	var half_h := _hud.get_viewport().get_visible_rect().size.y * 0.5
	var px_per_m := 1.0 / tan(deg_to_rad(cam.fov) * 0.5) * half_h
	if sc.get("panel") is Dictionary:
		# The launcher's panel: its glass is `relief` in front of the eye, square.
		var p: Dictionary = sc.panel
		_scope_hud.panel_half = float(p.get("size", 0.075)) * 0.5 / relief * px_per_m
		_scope_hud.panel_color = Color.html(str(p.get("lines", "#7cc4ff")))
		_scope_hud.reach = _scope_hud.panel_half * 0.55
	else:
		# The narrowest the view through the tube gets is its far end (the tube's radius
		# just behind the objective bell); the reticle stays inside that opening.
		var far := relief + float(sc.get("length", 0.24)) - 0.045
		_scope_hud.panel_half = 0.0
		_scope_hud.reach = 0.8 * float(sc.get("radius", 0.024)) / far * px_per_m
	_scope_hud.color = Color.html(str(sc.get("reticle", "#ff2a1a")))
	_scope_hud.meters = aim_range()
	_scope_hud.mag = Ads.magnification(look, cur, _zoom_step)
	_scope_hud.queue_redraw()
