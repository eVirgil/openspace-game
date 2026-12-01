class_name DamageSmoke
extends RefCounted
## A hurt ship or speeder smokes: once its hull is down to hurt_smoke_at of full
## (content/look/crash.json, per kind) a trail of smoke streams off its model, thin
## at first and thicker as the hull runs out, and it stops when the hull is patched
## back up past that. One CPUParticles3D per hurt vehicle, a child of its model
## (so a wreck, which strips particles off the model it takes, drops it too), on
## ExplosionFx's shared smoke material (warmed by FxWarmup: no compile on the first
## hit). `track` is cheap to call every tick: unhurt, it is a compare and a meta
## lookup.

const META := "hurt_smoke"

static var _cfg: Dictionary = {}     ## kind -> its crash numbers (CrashPath.for_kind copies, so cache them)


## Keeps the smoke on `look` in step with its hull (`hp` of `max_hp`). Dead (0 hp)
## it stops too: the wreck has its own smoke.
static func track(look: Node3D, hp: float, max_hp: float, kind: String) -> void:
	if look == null or not is_instance_valid(look):
		return
	var c := _for(kind)
	var at := float(c.get("hurt_smoke_at", 0.5))
	var frac := hp / max_hp if max_hp > 0.0 else 1.0
	var hurt := hp > 0.0 and frac <= at and look.is_inside_tree()
	var s: CPUParticles3D = null
	if look.has_meta(META):
		s = look.get_meta(META) as CPUParticles3D
		if s == null or not is_instance_valid(s):
			look.remove_meta(META)
			s = null
	if not hurt:
		if s != null:
			look.remove_meta(META)
			_stop(s)
		return
	if s == null:
		var pos: Array = c.get("hurt_smoke_pos", [0.0, 0.5, 0.5])
		s = ExplosionFx.smoke_trail(look, Vector3(float(pos[0]), float(pos[1]), float(pos[2])),
			float(c.get("hurt_smoke_size", 0.45)), int(c.get("hurt_smoke_amount", 12)), float(c.get("hurt_smoke_life_s", 2.5)))
		if s == null:
			return
		s.name = "HurtSmoke"
		var ls := look.global_transform.basis.get_scale()
		if ls.x > 0.001 and ls.y > 0.001 and ls.z > 0.001:
			s.scale = Vector3(1.0 / ls.x, 1.0 / ls.y, 1.0 / ls.z)   # world-sized puffs on a scaled model
		look.set_meta(META, s)
	var k := 1.0 - clampf(frac / maxf(0.001, at), 0.0, 1.0)
	s.color = Color(1, 1, 1, lerpf(float(c.get("hurt_smoke_thin", 0.35)), 1.0, k))   # the ramp is multiplied by it


## True while `look` is smoking (tests).
static func smoking(look: Node3D) -> bool:
	if look == null or not is_instance_valid(look) or not look.has_meta(META):
		return false
	var s = look.get_meta(META)
	return s is CPUParticles3D and is_instance_valid(s) and (s as CPUParticles3D).emitting


## Patched up: the last puffs drift off, then it goes.
static func _stop(s: CPUParticles3D) -> void:
	s.emitting = false
	if not s.is_inside_tree():
		s.queue_free()
		return
	var life := s.lifetime
	s.get_tree().create_timer(life).timeout.connect(func(): if is_instance_valid(s): s.queue_free())


static func _for(kind: String) -> Dictionary:
	if not _cfg.has(kind):
		_cfg[kind] = CrashPath.for_kind(kind)
	return _cfg[kind]
