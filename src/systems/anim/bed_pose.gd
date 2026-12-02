class_name BedPose
extends RefCounted
## Getting into bed, and out of it in the morning: the player's own body (so it is
## whatever they wear), posed by hand. Pure, like BodyAnimator.sit_pose: BedShot
## puts the avatar where it says. Out of bed is the same moves run backwards.
##
## The bed's frame (RanchHouse.bed_xf): its middle on the floor at the origin, x
## toward its foot, y up, z across; `side` (+1 or -1) is the aisle you get in
## from. The bed is StudioHome's: the frame's edge 0.85 m out from the middle, the
## mattress top 0.57 m up, the cover over x -0.28..0.98 (0.64 m up), the pillow
## round x -0.72 (0.68 m up), the headboard at x -1.12 (1.08 m up).
##
## The moves (MOVES), each its own seconds in the shot's file:
##   stand  standing in the aisle, back to the bed;
##   sit    down onto its edge, feet planted (two-bone leg IK, BodyAnimator.leg_ik);
##   edge   sat on the edge;
##   swing  turning on the seat to face the bed's foot, legs up over the edge and
##          out along the cover, sat up;
##   lie    back onto the pillow, the legs kept along the cover.
## Conventions are BodyAnimator's (the model faces +Z, its left is +X, +X on a hip
## swings the leg back, foot pitch = -(hip + knee + ankle)).

const BodyAnimator := preload("res://src/systems/anim/body_animator.gd")

const MOVES := ["stand", "sit", "edge", "swing", "lie"]
const PY := BodyAnimator.PELVIS_Y
const HIP_DROP := -BodyAnimator.HIP_Y          ## the hip joints under the pelvis joint
const ANKLE_Y := BodyAnimator.ANKLE_REST_Y     ## a planted ankle, as the walk stands
const FEET_OUT := 1.2           ## the feet stand this far out from the bed's middle
const EDGE := Vector3(0.0, 0.70, 0.66)        ## the pelvis sat on the edge (z: out to the aisle)
const SWING := Vector3(0.0, 0.73, 0.33)       ## half way round, legs over the edge
const LONG := Vector3(0.0, 0.75, 0.0)         ## sat up in the middle, facing the foot
const LIE := Vector3(0.0, 0.74, 0.0)          ## lying, head on the pillow
const SWING_TURN := 50.0        ## degrees round from facing the aisle, half way
const SWING_LEAN := 12.0        ## leaning back on the hands half way round
const LIE_BACK := 85.0          ## lying: reclined from sat up (short of flat: head on the pillow)


## Seconds getting into bed takes with these move lengths (`d`: MOVES' names).
static func total(d: Dictionary) -> float:
	var s := 0.0
	for m in MOVES:
		s += float(d.get(m, 0.0))
	return s


## The body `t` seconds into getting into bed: { basis, origin (the avatar's root,
## the bed's frame), pelvis (the pelvis joint's local position), joints (degrees) }.
## Past the end it lies still.
static func at(t: float, side: float, d: Dictionary) -> Dictionary:
	var left := t
	var move := "lie"
	var u := 1.0
	for m in MOVES:
		var n := float(d.get(m, 0.0))
		if left < n:
			move = m
			u = left / n
			break
		left -= n
	var k := u * u * (3.0 - 2.0 * u)
	var p: Dictionary
	match move:
		"stand":
			p = _stand(side)
		"sit":
			p = _sit(k, side)
		"edge":
			p = _sit(1.0, side)
		"swing":
			p = _swing(k, side)
		_:
			p = _lie(k, side)
	return _place(p, side)


## Getting out: `t` seconds into the morning's moves (`d`), the climb in backwards.
static func out_at(t: float, side: float, d: Dictionary) -> Dictionary:
	return at(total(d) - t, side, d)


# ------------------------------------------------------------------ the keys

static func _zero() -> Dictionary:
	var j := {}
	for n in BodyAnimator.JOINTS:
		j[n] = Vector3.ZERO
	return j


## Arms: shoulder (X forward/back, Z out) and elbow, both sides mirrored.
static func _arms(j: Dictionary, sx: float, sz: float, el: float) -> void:
	j.l_shoulder = Vector3(sx, 0.0, sz)
	j.r_shoulder = Vector3(sx, 0.0, -sz)
	j.l_elbow = Vector3(el, 0.0, 0.0)
	j.r_elbow = Vector3(el, 0.0, 0.0)


static func _legs(j: Dictionary, hip: float, knee: float, ankle: float, splay: float) -> void:
	j.l_hip = Vector3(hip, 0.0, splay)
	j.r_hip = Vector3(hip, 0.0, -splay)
	j.l_knee = Vector3(knee, 0.0, 0.0)
	j.r_knee = Vector3(knee, 0.0, 0.0)
	j.l_ankle = Vector3(ankle, 0.0, 0.0)
	j.r_ankle = Vector3(ankle, 0.0, 0.0)


## Upright, facing the aisle, the feet planted FEET_OUT out: the legs by IK for a
## pelvis at `pel` (bed frame, z as a distance out toward the aisle).
static func _planted(j: Dictionary, pel: Vector3) -> void:
	var ik := BodyAnimator.leg_ik(FEET_OUT - pel.z, ANKLE_Y - (pel.y - HIP_DROP))
	_legs(j, ik.x, ik.y, -(ik.x + ik.y), 4.0)


static func _stand(_side: float) -> Dictionary:
	var j := _zero()
	_planted(j, Vector3(0.0, PY, FEET_OUT))
	_arms(j, 0.0, 6.0, -8.0)
	return { "turn": 0.0, "lean": 0.0, "pelvis": Vector3(0.0, PY, FEET_OUT), "joints": j }


## Standing (0) to sat on the edge (1): the hips back and down over planted feet,
## the chest tipping forward as the weight goes back, the hands to the mattress.
static func _sit(k: float, _side: float) -> Dictionary:
	var pel := Vector3(0.0, PY, FEET_OUT).lerp(EDGE, k)
	pel.y = lerpf(PY, EDGE.y, k * k * (3.0 - 2.0 * k))       # down later than back: over the feet first
	var j := _zero()
	_planted(j, pel)
	j.spine = Vector3(lerpf(0.0, 8.0, k) + 16.0 * sin(PI * k), 0.0, 0.0)
	j.head = Vector3(lerpf(0.0, 4.0, k) - 6.0 * sin(PI * k), 0.0, 0.0)
	_arms(j, lerpf(0.0, 10.0, k), lerpf(6.0, 18.0, k), lerpf(-8.0, -6.0, k))
	return { "turn": 0.0, "lean": 0.0, "pelvis": pel, "joints": j }


## The edge key's numbers, for the swing to start from.
static func _edge_key() -> Dictionary:
	return _sit(1.0, 1.0)


## Sat up in the middle facing the bed's foot, legs straight out along the cover.
static func _long_key() -> Dictionary:
	var j := _zero()
	_legs(j, -90.0, 4.0, 14.0, 3.0)
	j.spine = Vector3(4.0, 0.0, 0.0)
	j.head = Vector3(4.0, 0.0, 0.0)
	_arms(j, 24.0, 16.0, -5.0)
	return { "turn": 90.0, "lean": 0.0, "pelvis": LONG, "joints": j }


## Half way round: leaning back on the hands, the legs lifted over the edge.
static func _swing_key() -> Dictionary:
	var j := _zero()
	_legs(j, -104.0, 32.0, 10.0, 4.0)
	j.spine = Vector3(-4.0, 0.0, 0.0)
	j.head = Vector3(6.0, 0.0, 0.0)
	_arms(j, 32.0, 20.0, -4.0)
	return { "turn": SWING_TURN, "lean": SWING_LEAN, "pelvis": SWING, "joints": j }


## The edge (0) round to sat up facing the foot (1), through the swing key at
## half way: a curve through all three (no corner at the middle).
static func _swing(k: float, _side: float) -> Dictionary:
	return _through(_edge_key(), _swing_key(), _long_key(), k)


## Sat up (0) to lying on the pillow (1). The hips open as the back goes down,
## so the legs stay along the cover the whole way.
static func _lie(k: float, _side: float) -> Dictionary:
	var a := _long_key()
	var j := _zero()
	_legs(j, -90.0 + LIE_BACK * k, lerpf(4.0, 3.0, k), lerpf(14.0, 20.0, k), 3.0)
	j.spine = Vector3(lerpf(4.0, 0.0, k), 0.0, 0.0)
	j.head = Vector3(lerpf(4.0, 12.0, k), 0.0, 0.0)
	_arms(j, lerpf(24.0, -4.0, k), lerpf(16.0, 12.0, k), lerpf(-5.0, -15.0, k))
	return { "turn": 90.0, "lean": LIE_BACK * k, "pelvis": (a.pelvis as Vector3).lerp(LIE, k), "joints": j }


## A quadratic through `a` (0), `m` (0.5) and `b` (1), every number of the keys.
static func _through(a: Dictionary, m: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var j := {}
	for n in a.joints:
		j[n] = _q(a.joints[n], m.joints[n], b.joints[n], k)
	return { "turn": _q(a.turn, m.turn, b.turn, k), "lean": _q(a.lean, m.lean, b.lean, k),
		"pelvis": _q(a.pelvis, m.pelvis, b.pelvis, k), "joints": j }


static func _q(a, m, b, k: float):
	var c = m * 2.0 - (a + b) * 0.5           # the control point that puts m at half way
	return (a * (1.0 - k) + c * k) * (1.0 - k) + (c * (1.0 - k) + b * k) * k


## A key in the bed's frame: `turn` degrees round from facing the aisle toward the
## foot, `lean` degrees back, the pelvis's z out toward the aisle.
static func _place(p: Dictionary, side: float) -> Dictionary:
	var a := deg_to_rad(float(p.turn))
	var face := Vector3(sin(a), 0.0, cos(a) * side)
	var b := Basis(Vector3.UP.cross(face), Vector3.UP, face) * Basis(Vector3.RIGHT, -deg_to_rad(float(p.lean)))
	var pel: Vector3 = p.pelvis
	var at := Vector3(pel.x, pel.y, pel.z * side)
	return { "basis": b, "origin": at - b * Vector3(0.0, PY, 0.0), "pelvis": Vector3(0.0, PY, 0.0), "joints": p.joints }
