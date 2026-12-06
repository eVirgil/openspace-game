class_name RanchDroid
extends Node3D
## T-52, the droid at the gate of the ranch you can buy (issue #917). The ship
## salesmen's frame (T-89, T-99: DroidKit's assassin, unarmed, the calm idle) in
## his own colours. He stands outside the gate forever:
##   - nothing hurts him (a solid body nothing on it takes damage from),
##   - he turns to you, and calls out a line as you walk up (his walk-up line:
##     selling it before it is yours, offering to help after),
##   - [E] beside him: his menu. "Buy the ranch" while it is not yours (with the
##     money it takes it and the ranch is rebuilt yours; short, the row says by
##     how much), "Customize the ranch" once it is: his plan of the yard
##     (RanchPlanView), free, any time. Closing it with Save rebuilds the ranch
##     (RanchHomeSite.apply) and you stand by him, wherever the walls now are.
##   - LAN: only the host buys or lays out the ranch; a guest gets his "guest" line.
## Words: content/core/npcs/t52.json; the price: the ranch's location file.
##
## The headless test calls talk(), choose() through the menu, buy() and
## save_plan() directly: the same code paths as the keys.

const NpcVoiceT := preload("res://src/systems/voice/npc_voice.gd")
const CFG_PATH := "res://content/core/npcs/t52.json"
const CoreContent := preload("res://src/systems/dataload/core_content.gd")

static var _cfg_cache: Dictionary = {}

var demo
var site                               ## RanchHomeSite
var cfg: Dictionary = {}
var menu: DroidMenu
var plan: RanchPlanView
var body: StaticBody3D
var look: Node3D
var local := Vector3.ZERO              ## where he stands, in the ranch's frame
var in_reach := false
var said := ""
var _near := false                     ## within hello_m (the walk-up line once a visit)
var _was_locked := false


static func config() -> Dictionary:
	if _cfg_cache.is_empty():
		_cfg_cache = CoreContent.read_json(CFG_PATH)
	return _cfg_cache


static func _voice() -> NpcVoiceT:
	return NpcVoiceT.get_singleton()


func setup(p_demo, p_site) -> void:
	demo = p_demo
	site = p_site
	name = "T52"


func _ready() -> void:
	cfg = config()
	menu = TalkCard.new()     # issue #951: the small talk card
	add_child(menu)
	_build_body()


func npc_name() -> String:
	return str(cfg.get("name", "T-52"))


func _l(key: String) -> String:
	return str(cfg.get("labels", {}).get(key, key))


func _line(key: String) -> String:
	return str(cfg.get("lines", {}).get(key, key))


## A credit amount with thousands commas ("30,000").
static func cr(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# ------------------------------------------------------------------ body

func _build_body() -> void:
	body = StaticBody3D.new()
	body.name = "T52Body"
	var lc: Dictionary = cfg.get("look", {})
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.height = float(DroidRoster.kind_cfg(str(lc.get("kind", "assassin"))).get("height", 2.3))
	cyl.radius = 0.5
	cs.shape = cyl
	cs.position = Vector3(0, cyl.height * 0.5, 0)
	body.add_child(cs)
	if demo != null and demo.use_look:
		var mats: LookMaterials = demo._flat_mats() if demo.has_method("_flat_mats") else LookMaterials.new()
		look = DroidKit.build(str(lc.get("kind", "assassin")), lc, mats, ShipSalesman.model_look(lc))
		ShipSalesman._disarm(look)
		body.add_child(look)
		DroidKit.set_awake(look, true)
	add_child(body)


## Stand at `at` (the ranch's frame) outside the gate, facing out along +x.
func place_at(at: Vector3) -> void:
	local = at
	if body == null or site == null:
		return
	var p: Vector3 = site.world_point(at)
	var xf: Transform3D = site.r.xf
	# The look faces -z: turned to face +x of the ranch (out of the gate).
	body.global_transform = Transform3D(xf.basis * Basis(Vector3.UP, -PI * 0.5), p)


func pos() -> Vector3:
	return body.global_position if body != null else Vector3.INF


# ------------------------------------------------------------------ frame

func _physics_process(dt: float) -> void:
	var p: Node3D = demo._player if demo != null and "_player" in demo else null
	if p == null or not is_instance_valid(p) or body == null:
		return
	if menu.is_open() or (plan != null and plan.is_open()):
		return
	if _was_locked:
		p.set("locked", false)
		_was_locked = false
	var at := body.global_position
	var up: Vector3 = site.ground.up_at(at)
	var to := p.global_position - at
	var flat := to - up * to.dot(up)
	var d := flat.length()
	# He turns to you while you are near (round his own up), else back to the road.
	var xf: Transform3D = site.r.xf
	var rest := xf.basis * Basis(Vector3.UP, -PI * 0.5)
	var want := rest
	if d < 10.0 and d > 0.3:
		var local_dir := rest.inverse() * flat.normalized()
		want = rest * Basis(Vector3.UP, atan2(-local_dir.x, -local_dir.z))
	var q := body.global_transform.basis.get_rotation_quaternion().slerp(want.get_rotation_quaternion(), minf(1.0, dt * 4.0))
	body.global_transform = Transform3D(Basis(q), at)
	var hello := float(cfg.get("hello_m", 11.0))
	if d < hello and not _near:
		_near = true
		if p.get("piloting") != true:
			_say(_line("hello_owned" if HomeRanch.owned() else "hello_unowned"))
	elif d > hello + 6.0:
		_near = false
	var gear = demo.get("gear")
	in_reach = p.get("piloting") != true and d <= float(cfg.get("reach", 3.2)) and absf(to.dot(up)) <= 2.0 \
		and (gear == null or gear.focus.is_empty())
	if not in_reach:
		return
	if gear != null and gear.hud != null:
		gear.hud.set_prompt(_l("talk") % npc_name())
	if p.get("locked") != true and InputMap.has_action("interact") and Input.is_action_just_pressed("interact"):
		talk()


func _say(text: String) -> void:
	said = text
	var gear = demo.get("gear") if demo != null else null
	if gear != null and gear.hud != null and text != "":
		gear.hud.toast("%s: %s" % [npc_name(), text], 4.5)
	if look != null and DisplayServer.get_name() != "headless":
		_voice().speak(text, _voice().profile_for_npc("t89", {}), "calm", body)


# ------------------------------------------------------------------ menu

## His menu: buy it, or lay it out once it is yours.
func talk() -> void:
	if NetSession.is_guest():
		_say(_line("guest"))
		return
	var opts: Array = []
	var text := ""
	if HomeRanch.owned():
		text = _line("pitch_owned")
		opts.append({ "id": "customize", "text": _l("customize") })
	else:
		text = _line("pitch") % cr(HomeRanch.price())
		if HomeRanch.missing() > 0:
			opts.append({ "id": "short", "text": _l("buy_short") % [cr(HomeRanch.price()), cr(HomeRanch.missing())] })
		else:
			opts.append({ "id": "buy", "text": _l("buy") % cr(HomeRanch.price()) })
	opts.append({ "id": "leave", "text": _l("leave") })
	said = text
	menu.open(_l("menu_title") % [npc_name(), cr(WorldState.credits)], opts, _on_pick, text)
	var p = demo._player if demo != null else null
	if p != null and p.get("locked") != true:
		p.set("locked", true)
		_was_locked = true


func _on_pick(id: String) -> void:
	match id:
		"buy":
			buy()
		"short":
			_say(_line("short") % [cr(HomeRanch.price()), cr(WorldState.credits), cr(HomeRanch.missing())])
		"customize":
			customize()


## Buy it: the money taken, the ranch rebuilt yours. False (nothing taken) when
## you are short or own it already.
func buy() -> bool:
	if NetSession.is_guest() or not HomeRanch.buy():
		if not HomeRanch.owned():
			_say(_line("short") % [cr(HomeRanch.price()), cr(WorldState.credits), cr(HomeRanch.missing())])
		return false
	_say(_line("bought"))
	if site != null:
		site.apply()
	return true


## His plan of the yard (RanchPlanView), while it is yours and you are outside
## the walls (he is: you stand beside him).
func customize() -> void:
	if not HomeRanch.owned() or NetSession.is_guest():
		return
	if plan == null:
		plan = RanchPlanView.new()
		add_child(plan)
	# Issue #993: the 3D miniature, on the yard's own materials (look layer only).
	var on: bool = demo != null and demo.use_look and site != null
	plan.mini_mats = site._mats() if on else null
	plan.mini_env = demo.look if on else null
	plan.open(HomeRanch.layout(), save_plan, cancel_plan)
	var p = demo._player if demo != null else null
	if p != null:
		p.set("locked", true)
		_was_locked = true


## The plan was saved: the yard is rebuilt as laid out, and you stand by him,
## wherever the walls now are. False when the layout breaks a rule.
func save_plan(l: Dictionary) -> bool:
	if not HomeRanch.set_layout(l):
		return false
	if site != null:
		site.apply()
	_home_vehicles()
	var p = demo._player if demo != null else null
	if p != null and site != null and is_instance_valid(p):
		var at: Vector3 = site.world_point(HomeRanch.plan_exit_local(float(l.size)))
		p.global_position = at + site.ground.up_at(at) * 0.05
		if p.has_method("align_to_ground"):
			p.call("align_to_ground", true)
	_say(_line("saved"))
	return true


## Issue #919: the pads or the garages may have moved: your primary back on its
## pad if it was standing in the yard, your other ships on theirs, your speeders
## back in their garages.
func _home_vehicles() -> void:
	var post = demo.get("speeder_post") if demo != null else null
	if post != null and is_instance_valid(post):
		post.line_up()
	var pl = demo.get("pilot") if demo != null else null
	if pl == null or not is_instance_valid(pl) or pl.piloting or pl.calling:
		return
	pl.park_fleet_at_ranch()
	var i: int = pl.berth_of(Fleet.primary(), true)
	if i < 0 or not is_instance_valid(pl.berths[i].visual):
		return
	var at: Vector3 = pl.atmo.position() if i == pl.berth else (pl.berths[i].visual as Node3D).global_position
	if HomeRanch.near(site.ground, at, HomeRanch.half(HomeRanch.size_max()) + 6.0):
		pl.bring_primary_to_pit()


func cancel_plan() -> void:
	_say(_line("cancelled"))
