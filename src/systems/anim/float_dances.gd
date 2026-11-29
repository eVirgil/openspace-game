class_name FloatDances
extends RefCounted
## Five slow, sultry club dances for low gravity, for any NpcBody (a profile's
## "dance_style") or a party barge's crowd spot ("move"). Pure math like
## BodyAnimator's cantina dance: a style and a time give joint rotations
## (degrees), the pelvis's position, a turn of the whole body, and hands that rest
## on the dancer's own body (a hip, the back of the head, a thigh).
##
## What makes them read as real people rather than puppets:
##   - The feet are planted. Each dance says where each ankle is (on the floor,
##     up on the ball of the foot, or drifting under the hips in the air) and the
##     legs are solved to put them there, so the knees bend and the hips can
##     swing without the boots sliding.
##   - Weight moves. A sway puts the hips over one leg, that hip rides up, the
##     other heel lifts and the shoulders tilt back the other way.
##   - Motion travels. A body wave starts in the chest and reaches the hips a
##     beat later; the head and the arms trail what moved them.
##   - Low gravity. Arms float half up instead of hanging, every lift drifts up
##     slowly, hangs and settles, toes pointed, and turns happen in the air.
##
## Every dance is one LOOP_S loop at BEATS beats (84 bpm), so it closes on its own
## first pose and a dancer's clock can wrap with the cantina dance's (both 20 s).
##
## Conventions are CharacterKit's: the model faces +Z, its left is +X, limbs hang
## along -Y. A negative X on a shoulder lifts the arm forward, a positive Z on the
## left shoulder (negative on the right) lifts it out to the side, a negative X on
## an elbow bends it. A positive X on the pelvis, spine or chest bows forward; a
## positive Z lifts the body's left side. A positive X on the head looks down and a
## positive Y turns it to the dancer's left.

const LOOP_S := 20.0
const BEATS := 28.0
const STYLES := ["moon_sway", "body_roll", "zero_g_turn", "low_grind", "over_shoulder"]
## Shown to the player / in data: what each one is.
const LABELS := {
	"moon_sway": "Moon sway",
	"body_roll": "Body roll",
	"zero_g_turn": "Zero-g turn",
	"low_grind": "Low grind",
	"over_shoulder": "Over the shoulder",
}

const PELVIS_Y := 0.97
const HIP := Vector3(0.09, -0.04, 0.0)          ## the left hip joint, pelvis space
const THIGH := 0.46
const SHIN := 0.43
const ANKLE_Y := PELVIS_Y + HIP.y - THIGH - SHIN  ## a standing ankle over the floor
const ANKLE_ABOVE_SOLE := 0.085
const BALL_AHEAD := 0.14
## Arms at rest in low gravity: a little forward and out from the body, elbows
## bent, drifting slowly.
const FLOAT_ARM := Vector3(-9.0, 0.0, 13.0)
const FLOAT_ELBOW := -26.0
## Where a hand rests on the body, in the joint's own space, for the left hand
## (mirror x for the right). Measured on the kit model (parts.glb, as worn by the
## cantina dancer): the head is about 0.24 m wide and its back 0.13 m behind the
## head joint; the thigh and the jacket are thicker than the bones.
const BEHIND_HEAD := Vector3(0.1, 0.07, -0.16)     ## head: cradling the back of the skull
const IN_HAIR := Vector3(0.15, 0.06, -0.06)        ## head: fingers in the hair over the ear
const ON_HIP := Vector3(0.2, 0.06, 0.03)           ## pelvis: hand on the hip bone
const SIDE_THIGH := Vector3(0.11, 0.0, 0.03)       ## l_hip: outside of the thigh (y down it)
const FRONT_THIGH := Vector3(0.02, 0.0, 0.11)      ## l_hip: front of the thigh (y down it)
const BACK_HIP := Vector3(0.07, -0.05, -0.13)      ## l_hip: the back of the hip
const DOWN_SIDE := Vector3(0.15, 0.0, 0.15)        ## chest: down the side of the body (y down it)
## A hand on its way to or from the body swings out and forward this far at the
## middle of the move (chest space, left hand), not straight through the body.
const SWING := Vector3(0.16, 0.04, 0.14)
## The elbow's pull for a hand on the body (chest space, as NpcBody's HAND_POLES).
const POLE_DOWN := { "l": Vector3(0.7, -0.6, -0.4), "r": Vector3(-0.7, -0.6, -0.4) }
const POLE_UP := { "l": Vector3(0.9, 0.6, 0.25), "r": Vector3(-0.9, 0.6, 0.25) }


static func is_style(style: String) -> bool:
	return style in STYLES


## One of the five, picked by `key` (a name, an id): a crowd that does not all
## dance the same one.
static func pick(key: int) -> String:
	return STYLES[posmod(key, STYLES.size())]


## "cycle": every dance in turn, one loop each, so a dancer never repeats for
## long. Loop `loop_n` dances STYLES[loop_n]; the last CYCLE_BLEND_S of each loop
## blends into the next dance (whose loop ends where it begins), so the change
## never snaps. A hand on the body lets go before the blend's middle and the next
## dance's hand takes over after it.
const CYCLE_BLEND_S := 1.5


static func is_dance(style: String) -> bool:
	return style == "cycle" or is_style(style)


static func cycle_pose(loop_n: int, seconds: float) -> Dictionary:
	var t := fposmod(seconds, LOOP_S)
	var a := pose(STYLES[posmod(loop_n, STYLES.size())], t)
	var w := smoothstep(LOOP_S - CYCLE_BLEND_S, LOOP_S, t)
	if w <= 0.0:
		return a
	var b := pose(STYLES[posmod(loop_n + 1, STYLES.size())], t)
	var joints := {}
	for jn in a.joints:
		joints[jn] = (a.joints[jn] as Vector3).lerp(b.joints.get(jn, a.joints[jn]), w)
	var hands := {}
	var reach := {}
	for side in ["l", "r"]:
		var first := w < 0.5
		var from: Dictionary = a if first else b
		hands[side] = from.hands.get(side)
		reach[side] = float(from.reach.get(side, 0.0)) * (1.0 - 2.0 * w if first else 2.0 * w - 1.0)
	return {
		"joints": joints,
		"pelvis_y": lerpf(a.pelvis_y, b.pelvis_y, w), "pelvis_x": lerpf(a.pelvis_x, b.pelvis_x, w),
		"pelvis_z": lerpf(a.pelvis_z, b.pelvis_z, w), "yaw": lerp_angle(a.yaw, b.yaw, w),
		"hands": hands, "reach": reach,
	}


## The pose of `style` at `seconds`:
## { joints: {name: Vector3 deg}, pelvis_y, pelvis_x, pelvis_z, yaw (radians),
##   hands: {"l"/"r": null or {on: joint, at: Vector3 in that joint's space, pole}},
##   reach: {"l"/"r": 0..1} }
static func pose(style: String, seconds: float) -> Dictionary:
	var t := fposmod(seconds, LOOP_S)
	var p := _blank()
	match style:
		"body_roll":
			_body_roll(p, t)
		"zero_g_turn":
			_zero_g_turn(p, t)
		"low_grind":
			_low_grind(p, t)
		"over_shoulder":
			_over_shoulder(p, t)
		_:
			_moon_sway(p, t)
	_solve_legs(p)
	var pel: Vector3 = p.pelvis
	return {
		"joints": p.joints, "pelvis_y": pel.y, "pelvis_x": pel.x, "pelvis_z": pel.z,
		"yaw": float(p.yaw), "hands": p.hands, "reach": p.reach,
	}


# ------------------------------------------------------------------ the dances

## Moon sway: the slow one. Weight rolling hip to hip in a lazy figure eight, a
## hand drawn up the neck into the hair, the other trailing down a hip, and twice
## a loop they drift up off the floor on pointed toes and settle back.
static func _moon_sway(p: Dictionary, t: float) -> void:
	var j: Dictionary = p.joints
	var b := _beat(t)
	var f1 := _arc(t, 6.0, 8.8)
	var f2 := _arc(t, 15.2, 18.0)
	var air := _win(t, 5.9, 8.9, 0.5, 0.6) + _win(t, 15.1, 18.1, 0.5, 0.6)
	var ground := 1.0 - air
	_float_arms(p, t, 0.0)
	_sway(p, b, 0.35 + 0.65 * ground, 0.0)
	_wave(p, b * 0.5, 0.25)
	p.pelvis.y += 0.14 * (f1 + f2)
	p.pelvis.y -= 0.035 * (_bump(t, 5.5, 6.2) + _bump(t, 8.7, 9.6) + _bump(t, 14.7, 15.4) + _bump(t, 17.9, 18.8))
	# In the air: toes pointed, the right knee drifting back, the free arm floating
	# up in front, soft at the elbow, the wrist trailing.
	_air_feet(p, air, Vector3(0.1, -0.88, 0.03), 38.0, Vector3(-0.08, -0.8, -0.12), 46.0)
	j.spine += Vector3(-5.0, 0.0, 0.0) * air
	j.head += Vector3(-12.0, 0.0, 0.0) * air
	var drift := sin(TAU * t / 2.5)
	j.r_shoulder += Vector3(-62.0 - 10.0 * drift, 0.0, -28.0 - 6.0 * drift) * air
	j.r_elbow += Vector3(-12.0 + 8.0 * sin(TAU * t / 2.5 - 0.8), 0.0, 0.0) * air
	j.r_wrist += Vector3(18.0 * sin(TAU * t / 2.5 - 1.6), 0.0, -8.0 * drift) * air
	# The left hand up the neck into the hair, held there through the first float.
	var hair := _win(t, 1.4, 9.8, 1.4, 1.2)
	_hand(p, "l", "head", BEHIND_HEAD + Vector3(0.0, 0.02 * sin(TAU * t / 2.5), 0.0), hair, POLE_UP)
	j.l_wrist += Vector3(0.0, 0.0, 12.0) * hair
	j.head += Vector3(0.0, 0.0, -6.0) * hair            # leaning into the hand
	# The right hand trailing down the hip and back up, twice.
	var hip := _win(t, 10.4, 15.6, 1.0, 1.0)
	var slide := 0.5 - 0.5 * cos(TAU * (t - 10.4) / 2.6)
	_hand(p, "r", "r_hip", _mx(SIDE_THIGH, "r") + Vector3(0.0, lerpf(-0.02, -0.26, slide), 0.0), hip, POLE_DOWN)
	# A slow look away and back to whoever is watching, chin dipped.
	j.head += Vector3(5.0, 16.0 * sin(TAU * t / 10.0), 0.0) * ground


## Body roll: waves rolling down through chest, waist and hips, knees giving with
## each one, turned three-quarters to the room so the curve shows; one hand traces
## down the front of the body while the other is up in the hair, and they swap
## halfway. A big slow roll hangs in the air in the middle.
static func _body_roll(p: Dictionary, t: float) -> void:
	var j: Dictionary = p.joints
	var b := _beat(t)
	var w := b * 0.5
	p.yaw = 0.55 * sin(TAU * t / LOOP_S)
	var f := _arc(t, 8.6, 11.6)
	var air := _win(t, 8.5, 11.7, 0.5, 0.6)
	_float_arms(p, t, 0.6)
	_sway(p, b, 0.35, 0.4)
	_wave(p, w, 1.0 + 0.4 * air)
	# Knees give as the hips go back.
	p.pelvis.y = PELVIS_Y - 0.05 - 0.035 * (0.5 - 0.5 * sin(w - 1.6)) + 0.16 * f
	p.pelvis.y -= 0.04 * (_bump(t, 8.0, 8.7) + _bump(t, 11.5, 12.3))
	_air_feet(p, air, Vector3(0.07, -0.86, 0.06), 40.0, Vector3(-0.07, -0.84, -0.05), 40.0)
	# Which hand is up: the left at the start, the right halfway. A hand lets go
	# (back to floating) before it goes anywhere else.
	var u := cos(TAU * t / LOOP_S)
	var first := _smooth01((u - 0.15) / 0.45)
	var second := _smooth01((-u - 0.15) / 0.45)
	var trace := 0.5 - 0.5 * cos(b * 0.25)          # down the front and up, every four beats
	var down := Vector3(0.0, lerpf(0.08, -0.22, trace), -0.04 * trace)   # the waist is slimmer
	_hand(p, "l", "head", IN_HAIR, first, POLE_UP)
	_hand(p, "r", "chest", _mx(DOWN_SIDE, "r") + down, first * (1.0 - air), POLE_DOWN)
	_hand(p, "r", "head", _mx(IN_HAIR, "r"), second, POLE_UP)
	_hand(p, "l", "chest", DOWN_SIDE + down, second * (1.0 - air), POLE_DOWN)
	# Between the two the hands cross: the one going up to the hair rises out to
	# the side, wrist rolling, while the other floats down from the head.
	var swap := _clamp01(1.0 - first - second)
	var r_up := 1.0 if sin(TAU * t / LOOP_S) > 0.0 else 0.0     # the first swap: the right rises
	var rise_l := Vector3(-30.0, 0.0, 95.0)
	var fall_l := Vector3(-12.0, 0.0, 6.0)
	j.l_shoulder += rise_l.lerp(fall_l, r_up) * swap
	j.r_shoulder += fall_l.lerp(rise_l, r_up) * Vector3(1.0, -1.0, -1.0) * swap    # mirrored: out is -Z
	j.l_elbow += Vector3(lerpf(-30.0, -20.0, r_up), 0.0, 0.0) * swap
	j.r_elbow += Vector3(lerpf(-20.0, -30.0, r_up), 0.0, 0.0) * swap
	j.l_wrist += Vector3(0.0, 0.0, 24.0 * sin(TAU * t / 1.25)) * swap * (1.0 - r_up)
	j.r_wrist += Vector3(0.0, 0.0, -24.0 * sin(TAU * t / 1.25 + 0.6)) * swap * r_up
	# Eyes stay on the room through the turn; the head rolls with the wave.
	j.head += Vector3(0.0, -rad_to_deg(p.yaw) * 0.6, 5.0 * sin(w - 0.4))
	j.neck += Vector3(0.0, -rad_to_deg(p.yaw) * 0.25, 0.0)


## Zero-g turn: a hip sway with the hands on the hips, then a dip, a push off the
## floor and a long slow turn in the air, one knee drawn up and the other leg long,
## arms opening overhead and head thrown back, landing soft. Left, then right.
static func _zero_g_turn(p: Dictionary, t: float) -> void:
	var j: Dictionary = p.joints
	var b := _beat(t)
	var f := _arc(t, 3.2, 7.4) + _arc(t, 13.2, 17.4)
	var air1 := _win(t, 3.1, 7.5, 0.4, 0.6)
	var air2 := _win(t, 13.1, 17.5, 0.4, 0.6)
	var air := air1 + air2
	var dip := _bump(t, 2.5, 3.4) + _bump(t, 12.5, 13.4)
	var land := _bump(t, 7.3, 8.2) + _bump(t, 17.3, 18.2)
	var spin1 := _smoother01((t - 3.4) / 3.5)
	var spin2 := _smoother01((t - 13.4) / 3.5)
	p.yaw = TAU * spin1 - TAU * spin2
	var rate := _rate(t, 3.4, 3.5) - _rate(t, 13.4, 3.5)    # -1..1, how fast it turns
	_float_arms(p, t, 1.2)
	_sway(p, b, 1.0 - air, 0.0)
	p.pelvis.y += 0.42 * f - 0.09 * dip - 0.07 * land
	# The dip: knees in, chest over, arms swinging down and back to push off.
	j.chest += Vector3(14.0, 0.0, 0.0) * dip
	j.l_shoulder += Vector3(30.0, 0.0, -10.0) * dip
	j.r_shoulder += Vector3(30.0, 0.0, 10.0) * dip
	# In the air: a knee drawn up (the left on the first turn, the right on the
	# second), the other leg long and pointed, body arched, arms opening overhead.
	_air_feet(p, air1, Vector3(0.03, -0.5, 0.22), 30.0, Vector3(-0.06, -0.88, -0.03), 44.0)
	_air_feet(p, air2, Vector3(0.06, -0.88, -0.03), 44.0, Vector3(-0.03, -0.5, 0.22), 30.0)
	var open := _win(t, 3.3, 7.6, 1.6, 1.0) + _win(t, 13.3, 17.6, 1.6, 1.0)
	j.l_shoulder += Vector3(-10.0, 0.0, 120.0 + 8.0 * sin(TAU * t / 1.25)) * open
	j.r_shoulder += Vector3(-10.0, 0.0, -120.0 - 8.0 * sin(TAU * t / 1.25 + 0.7)) * open
	j.l_elbow += Vector3(10.0, 0.0, 0.0) * open
	j.r_elbow += Vector3(10.0, 0.0, 0.0) * open
	j.l_wrist += Vector3(0.0, 0.0, 20.0 * sin(TAU * t / 1.0)) * open
	j.r_wrist += Vector3(0.0, 0.0, -20.0 * sin(TAU * t / 1.0 + 0.5)) * open
	j.spine += Vector3(-8.0, 0.0, 0.0) * air
	j.chest += Vector3(-10.0, 0.0, 0.0) * air
	j.head += Vector3(-18.0, 0.0, 0.0) * air
	# The shoulders and head trail the turn.
	j.chest += Vector3(0.0, -22.0 * rate, 0.0)
	j.neck += Vector3(0.0, -10.0 * rate, 0.0)
	j.head += Vector3(0.0, -14.0 * rate, 0.0)
	# On the floor: hands on the hips, sliding with the sway.
	var hands := 1.0 - _clamp01(open + dip * 0.8)
	var s := sin(b * 0.5)
	_hand(p, "l", "pelvis", ON_HIP + Vector3(0.0, 0.02 * s, 0.0), hands, POLE_DOWN)
	_hand(p, "r", "pelvis", _mx(ON_HIP, "r") - Vector3(0.0, 0.02 * s, 0.0), hands, POLE_DOWN)
	j.head += Vector3(4.0, 0.0, -6.0 * sin(b * 0.5 - 1.0)) * (1.0 - air)


## Low grind: a wide stance, sinking low into slow hip circles with the hands on
## the thighs, chest still and eyes up; then the hands slide up the thighs as a
## wave rolls them up off the floor into a float, arms up behind the head for a
## standing circle, and the arms drift back down.
static func _low_grind(p: Dictionary, t: float) -> void:
	var j: Dictionary = p.joints
	var b := _beat(t)
	var c := b * 0.5
	var sink := _smooth01((t - 1.6) / 2.4) * (1.0 - _smooth01((t - 9.8) / 2.4))
	var f := _arc(t, 11.6, 14.2)
	var air := _win(t, 11.5, 14.3, 0.6, 0.7)
	var up := _win(t, 13.2, 18.4, 1.0, 1.6)
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		p.feet[side] = _foot(sx * lerpf(0.13, 0.23, _clamp01(sink * 1.4)), 0.0, 0.0, lerpf(6.0, 38.0, sink))
	_float_arms(p, t, 1.8)
	# The hip circle: round and tilting (out the back as it goes back), the chest
	# kept still over it.
	var r := 0.035 + 0.015 * sink
	var circle := Vector3(r * cos(c), 0.0, 0.8 * r * sin(c))
	p.pelvis += circle * (1.0 - air)
	var tilt := Vector3(-11.0 * sin(c), 4.0 * cos(c + 0.5), 8.0 * cos(c)) * (1.0 - air)
	j.pelvis += tilt
	j.spine += Vector3(-0.6 * tilt.x, -0.5 * tilt.y, -0.7 * tilt.z)
	j.chest += Vector3(-0.3 * tilt.x + 3.0 * sin(c - 0.8), -0.3 * tilt.y, -0.3 * tilt.z)
	# Low: leaning in over the knees, eyes up.
	p.pelvis.y = PELVIS_Y - 0.04 - 0.15 * sink + 0.14 * f - 0.04 * _bump(t, 14.0, 14.9)
	j.spine += Vector3(16.0, 0.0, 0.0) * sink
	j.chest += Vector3(10.0, 0.0, 0.0) * sink
	j.neck += Vector3(-10.0, 0.0, 0.0) * sink
	j.head += Vector3(-16.0, 0.0, 6.0 * sin(c - 1.0)) * sink
	# Rolling up: the hips lead and the chest follows, arching back.
	var roll := _bump(t, 10.4, 13.4)
	j.pelvis += Vector3(-10.0, 0.0, 0.0) * _bump(t, 10.2, 12.4)
	j.spine += Vector3(-8.0, 0.0, 0.0) * roll
	j.chest += Vector3(-14.0, 0.0, 0.0) * _bump(t, 10.9, 13.8)
	j.head += Vector3(-16.0, 0.0, 0.0) * _bump(t, 11.4, 14.2)
	_air_feet(p, air, Vector3(0.07, -0.88, 0.02), 42.0, Vector3(-0.07, -0.88, 0.02), 42.0)
	# Hands down the thighs to the knees, there through the circles, and up again.
	var hands := _win(t, 1.3, 12.6, 0.5, 0.8)
	var down := _smooth01((t - 1.5) / 2.3) - _smooth01((t - 10.0) / 2.4)
	var along := Vector3(0.0, lerpf(-0.06, -0.36, down), 0.0)
	_hand(p, "l", "l_hip", FRONT_THIGH + along, hands, POLE_DOWN)
	_hand(p, "r", "r_hip", _mx(FRONT_THIGH, "r") + along, hands, POLE_DOWN)
	# Both hands up behind the head for the standing circle.
	_hand(p, "l", "head", BEHIND_HEAD, up, POLE_UP)
	_hand(p, "r", "head", _mx(BEHIND_HEAD, "r"), up, POLE_UP)
	j.head += Vector3(-8.0, 0.0, 8.0 * sin(c - 1.2)) * up


## Over the shoulder: beckoning the room with a curl of the hand, a slow turn in
## the air to face away, hips swaying wide with a look back over one shoulder and
## then the other (a hand on the back of the hip, the other in the hair), a turn
## back round, and a long stretch up onto the toes, arms floating up and down.
static func _over_shoulder(p: Dictionary, t: float) -> void:
	var j: Dictionary = p.joints
	var b := _beat(t)
	var turn1 := _smoother01((t - 3.0) / 2.2)
	var turn2 := _smoother01((t - 12.0) / 2.2)
	p.yaw = PI * (turn1 + turn2)
	var f := _arc(t, 2.8, 5.6) + _arc(t, 11.8, 14.6)
	var air := _win(t, 2.7, 5.7, 0.5, 0.6) + _win(t, 11.7, 14.7, 0.5, 0.6)
	var back := _win(t, 4.6, 12.4, 0.8, 0.8)
	var beckon := 1.0 - _smooth01((t - 2.2) / 0.9) + _smooth01((t - 18.4) / 1.4)
	var stretch := _win(t, 14.6, 18.8, 1.4, 1.8)
	var rise := _smooth01((t - 14.8) / 1.6) * (1.0 - _smooth01((t - 17.4) / 1.6))
	if rise > 0.0:
		p.feet.l = _foot(0.11, 0.02, 34.0 * rise)
		p.feet.r = _foot(-0.11, -0.03, 34.0 * rise)
	_float_arms(p, t, 2.4)
	_sway(p, b, (1.0 - air) * (1.0 + 0.4 * back), 0.0)
	p.pelvis.y += 0.12 * f
	_air_feet(p, air, Vector3(0.05, -0.88, -0.02), 40.0, Vector3(-0.05, -0.62, -0.18), 36.0)
	# Facing away: hips out, back arched, a look back over each shoulder in turn.
	j.pelvis += Vector3(14.0, 0.0, 0.0) * back
	j.spine += Vector3(-8.0, 0.0, 0.0) * back
	j.chest += Vector3(-4.0, 0.0, 0.0) * back
	var look := sin(TAU * (t - 4.6) / 3.9) * back
	j.chest += Vector3(0.0, 18.0 * look, 0.0)
	j.neck += Vector3(0.0, 24.0 * look, 0.0)
	j.head += Vector3(6.0, 34.0 * look, -8.0 * look)
	_hand(p, "r", "r_hip", _mx(BACK_HIP, "r") - Vector3(0.0, 0.04 * (0.5 + 0.5 * sin(b * 0.5)), 0.0), back, POLE_DOWN)
	_hand(p, "l", "head", IN_HAIR, back, POLE_UP)
	# Facing the room: the right hand out, curling the watcher in on the beat, the left on
	# the hip, head tipped.
	var curl := pow(maxf(0.0, sin(b)), 2.0)
	j.r_shoulder = j.r_shoulder.lerp(Vector3(-58.0, 8.0, -14.0), beckon)
	j.r_elbow = j.r_elbow.lerp(Vector3(-38.0 - 14.0 * curl, 0.0, 0.0), beckon)
	j.r_wrist = j.r_wrist.lerp(Vector3(-50.0 * curl, 0.0, 0.0), beckon)
	_hand(p, "l", "pelvis", ON_HIP, beckon * (1.0 - air), POLE_DOWN)
	j.head += Vector3(6.0, -8.0, 9.0) * beckon
	# The stretch: up on the toes, a slow wave, arms rising overhead and back down.
	p.pelvis.y += 0.06 * rise
	_wave(p, b * 0.5, 0.7 * stretch)
	j.l_shoulder += Vector3(-14.0, 0.0, 128.0 + 6.0 * sin(TAU * t / 1.25)) * stretch
	j.r_shoulder += Vector3(-14.0, 0.0, -128.0 - 6.0 * sin(TAU * t / 1.25 + 0.8)) * stretch
	j.l_elbow += Vector3(-4.0, 0.0, 0.0) * stretch
	j.r_elbow += Vector3(-4.0, 0.0, 0.0) * stretch
	j.l_wrist += Vector3(0.0, 0.0, 16.0 * sin(TAU * t / 1.25 - 0.5)) * stretch
	j.r_wrist += Vector3(0.0, 0.0, -16.0 * sin(TAU * t / 1.25 + 0.3)) * stretch
	j.head += Vector3(-12.0, 0.0, 0.0) * stretch * rise


# ------------------------------------------------------------------ the parts

static func _blank() -> Dictionary:
	var j := {}
	for n in BodyAnimator.JOINTS:
		j[n] = Vector3.ZERO
	return {
		"joints": j, "pelvis": Vector3(0.0, PELVIS_Y - 0.035, 0.0), "yaw": 0.0,
		"feet": { "l": _foot(0.11, 0.02), "r": _foot(-0.11, -0.03) },
		"hands": { "l": null, "r": null }, "reach": { "l": 0.0, "r": 0.0 },
	}


static func _beat(t: float) -> float:
	return TAU * BEATS * t / LOOP_S


## Weight rolling from foot to foot every two beats: the hips over the standing
## leg, that hip riding up and turning in, the free heel up, the shoulders tilting
## back the other way and the head following last.
static func _sway(p: Dictionary, b: float, amt: float, ph: float) -> void:
	if amt <= 0.0:
		return
	var j: Dictionary = p.joints
	var s := sin(b * 0.5 + ph)
	p.pelvis.x += 0.055 * amt * s
	p.pelvis.y -= 0.012 * amt * absf(s)
	j.pelvis += Vector3(4.0 * sin(b + ph + 0.5), 7.0 * sin(b * 0.5 + ph + 0.6), 7.0 * s) * amt
	j.spine += Vector3(0.0, -3.0 * sin(b * 0.5 + ph + 0.9), -6.0 * sin(b * 0.5 + ph - 0.35)) * amt
	j.chest += Vector3(0.0, -4.0 * sin(b * 0.5 + ph + 1.2), -4.0 * sin(b * 0.5 + ph - 0.7)) * amt
	j.neck += Vector3(0.0, 0.0, 2.0 * sin(b * 0.5 + ph - 1.0)) * amt
	j.head += Vector3(0.0, 3.0 * sin(b * 0.5 + ph + 1.5), 5.0 * sin(b * 0.5 + ph - 1.3)) * amt
	var fl: Dictionary = p.feet.l
	var fr: Dictionary = p.feet.r
	p.feet.l = _foot(fl.x, fl.z, float(fl.heel) + 20.0 * amt * maxf(0.0, -s), float(fl.turn))
	p.feet.r = _foot(fr.x, fr.z, float(fr.heel) + 20.0 * amt * maxf(0.0, s), float(fr.turn))


## A body wave on phase `w`: chest first, then the waist, then the hips (they push
## back as the chest comes forward), the head held level on top.
static func _wave(p: Dictionary, w: float, amt: float) -> void:
	if amt <= 0.0:
		return
	var j: Dictionary = p.joints
	j.chest += Vector3(12.0 * sin(w), 0.0, 0.0) * amt
	j.spine += Vector3(9.0 * sin(w - 0.8), 0.0, 0.0) * amt
	j.pelvis += Vector3(10.0 * sin(w - 1.6), 0.0, 0.0) * amt
	p.pelvis.z -= 0.045 * amt * sin(w - 1.6)
	j.neck += Vector3(-7.0 * sin(w + 0.3), 0.0, 0.0) * amt
	j.head += Vector3(-8.0 * sin(w + 0.7), 0.0, 0.0) * amt


## Arms drifting half up, as in water, each on its own slow phase.
static func _float_arms(p: Dictionary, t: float, ph: float) -> void:
	var j: Dictionary = p.joints
	var a := TAU * t / 5.0 + ph
	var c := TAU * t / 4.0 + ph
	j.l_shoulder = FLOAT_ARM + Vector3(-7.0 * sin(a), 0.0, 5.0 * sin(c + 0.6))
	j.r_shoulder = Vector3(FLOAT_ARM.x, 0.0, -FLOAT_ARM.z) + Vector3(-7.0 * sin(a + 2.1), 0.0, -5.0 * sin(c + 2.7))
	j.l_elbow = Vector3(FLOAT_ELBOW - 8.0 * sin(a - 0.6), 0.0, 0.0)
	j.r_elbow = Vector3(FLOAT_ELBOW - 8.0 * sin(a + 1.5), 0.0, 0.0)
	j.l_wrist = Vector3(-10.0 * sin(c - 1.0), 0.0, 6.0 * sin(a - 1.2))
	j.r_wrist = Vector3(-10.0 * sin(c + 1.1), 0.0, -6.0 * sin(a + 0.9))


## A foot: its ankle `x` to the left and `z` ahead, on the ball of the foot with the
## heel `heel` degrees up, toes turned `turn` degrees out.
static func _foot(x: float, z: float, heel := 0.0, turn := 0.0) -> Dictionary:
	var h := deg_to_rad(heel)
	var at := Vector3(x, ANKLE_Y, z)
	if heel > 0.0:
		# The ball stays put, the ankle rises round it.
		at.y += ANKLE_ABOVE_SOLE * cos(h) + BALL_AHEAD * sin(h) - ANKLE_ABOVE_SOLE
		at.z += ANKLE_ABOVE_SOLE * sin(h) - BALL_AHEAD * cos(h) + BALL_AHEAD
	return { "x": x, "z": z, "heel": heel, "turn": turn, "at": at, "toe": heel }


## The feet leaving the floor, `w` 0..1: each ankle drifts to its place under the
## hips (`l` / `r`, from the pelvis), toes pointed `l_toe` / `r_toe` degrees.
static func _air_feet(p: Dictionary, w: float, l: Vector3, l_toe: float, r: Vector3, r_toe: float) -> void:
	if w <= 0.0:
		return
	w = _clamp01(w)
	var pel: Vector3 = p.pelvis
	for side: String in ["l", "r"]:
		var f: Dictionary = p.feet[side]
		var to := pel + (l if side == "l" else r)
		to.y = maxf(to.y, (f.at as Vector3).y)          # never down through the floor
		f.at = (f.at as Vector3).lerp(to, w)
		f.toe = lerpf(float(f.toe), l_toe if side == "l" else r_toe, w)
		f.turn = float(f.turn) * (1.0 - w)


## A left-hand touch point for the right hand.
static func _mx(v: Vector3, side: String) -> Vector3:
	return Vector3(-v.x, v.y, v.z) if side == "r" else v


## A hand on the dancer's own body: at `at` in joint `on`'s space, weight `w`.
static func _hand(p: Dictionary, side: String, on: String, at: Vector3, w: float, poles: Dictionary) -> void:
	w = _clamp01(w)
	if w <= 0.001:
		return
	p.hands[side] = { "on": on, "at": at, "pole": poles[side] }
	p.reach[side] = w


## The legs from where the feet are: two-bone IK per leg in the pelvis's frame,
## the knee forward (turned out with the foot), the ankle set so the foot meets
## the floor flat, on its ball, or pointed in the air. A foot out of reach is
## left hanging as far as the leg goes.
static func _solve_legs(p: Dictionary) -> void:
	var j: Dictionary = p.joints
	var pel: Vector3 = p.pelvis
	var pb := Basis.from_euler(_rad(j.pelvis))
	var inv := pb.inverse()
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var f: Dictionary = p.feet[side]
		var turn := float(f.turn)
		var hy := deg_to_rad(sx * turn)
		var to := inv * ((f.at as Vector3) - pel) - Vector3(HIP.x * sx, HIP.y, 0.0)
		to = Basis(Vector3.UP, hy).inverse() * to
		var d := clampf(to.length(), 0.3, (THIGH + SHIN) * 0.999)
		to = to.normalized() * d
		var k := PI - acos(clampf((THIGH * THIGH + SHIN * SHIN - d * d) / (2.0 * THIGH * SHIN), -1.0, 1.0))
		var reach := THIGH + SHIN * cos(k)
		var c := asin(clampf(to.x / reach, -1.0, 1.0))
		var a := wrapf(atan2(to.z, to.y) - atan2(-SHIN * sin(k), -reach * cos(c)), -PI, PI)
		var hip := Vector3(a, hy, c)
		var knee := Vector3(k, 0.0, 0.0)
		var chain := pb * Basis.from_euler(hip) * Basis.from_euler(knee)
		var foot := Basis(Vector3.UP, deg_to_rad(sx * turn)) * Basis(Vector3.RIGHT, deg_to_rad(float(f.toe)))
		var ankle := (chain.inverse() * foot).get_euler()
		j[side + "_hip"] = _deg(hip)
		j[side + "_knee"] = _deg(knee)
		j[side + "_ankle"] = _deg(ankle)


# ------------------------------------------------------------------ timing

## A slow lift off the floor between `a` and `b`, 0..1: in low gravity it rises
## fast, hangs and settles.
static func _arc(t: float, a: float, b: float) -> float:
	if t <= a or t >= b:
		return 0.0
	return sin(PI * (t - a) / (b - a))


## 1 between `a` and `b`, easing in over `fa` and out over `fb`.
static func _win(t: float, a: float, b: float, fa: float, fb: float) -> float:
	return _smooth01((t - a) / fa) * (1.0 - _smooth01((t - (b - fb)) / fb))


## Up and back down between `a` and `b`, smooth at both ends.
static func _bump(t: float, a: float, b: float) -> float:
	if t <= a or t >= b:
		return 0.0
	var u := (t - a) / (b - a)
	return 0.5 - 0.5 * cos(TAU * u)


## How fast a _smoother01 ramp from `a` over `span` is moving, 0..1 (1 at its middle).
static func _rate(t: float, a: float, span: float) -> float:
	var u := clampf((t - a) / span, 0.0, 1.0)
	return 16.0 * u * u * (1.0 - u) * (1.0 - u)


static func _smooth01(x: float) -> float:
	var u := clampf(x, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


static func _smoother01(x: float) -> float:
	var u := clampf(x, 0.0, 1.0)
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)


static func _clamp01(x: float) -> float:
	return clampf(x, 0.0, 1.0)


static func _rad(v: Vector3) -> Vector3:
	return Vector3(deg_to_rad(v.x), deg_to_rad(v.y), deg_to_rad(v.z))


static func _deg(v: Vector3) -> Vector3:
	return Vector3(rad_to_deg(v.x), rad_to_deg(v.y), rad_to_deg(v.z))


# ------------------------------------------------------------------ the hands

## Puts each hand where the pose has it (a dance's `hands` / `reach`) with the kit's
## arm IK, after the joints are set this frame. `body` is the CharacterKit body.
static func reach_hands(kit, body: Node3D, joints: Dictionary, pose: Dictionary) -> void:
	var chest := joints.get("chest") as Node3D
	if kit == null or chest == null:
		return
	var hands: Dictionary = pose.get("hands", {})
	var reach: Dictionary = pose.get("reach", {})
	var to_chest := chest.global_transform.affine_inverse()
	for side: String in ["l", "r"]:
		var w := float(reach.get(side, 0.0))
		var h = hands.get(side)
		var wrist := joints.get(side + "_wrist") as Node3D
		if w <= 0.01 or not (h is Dictionary) or wrist == null:
			continue
		var on := joints.get(str(h.on)) as Node3D
		if on == null:
			continue
		var from := to_chest * wrist.global_position
		var at := to_chest * (on.global_transform * (h.at as Vector3))
		var out := Vector3(SWING.x * (1.0 if side == "l" else -1.0), SWING.y, SWING.z)
		kit.reach(body, side, from.lerp(at, w) + out * sin(PI * w), h.get("pole", POLE_DOWN[side]))
