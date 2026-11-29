extends GutTest
## FloatDances: the five low-gravity dances any NPC body can dance.

const THIGH := 0.46
const SHIN := 0.43


func _rad(v: Vector3) -> Vector3:
	return Vector3(deg_to_rad(v.x), deg_to_rad(v.y), deg_to_rad(v.z))


## Where an ankle is (the body's space) from the pose's pelvis and leg joints.
func _ankle(p: Dictionary, side: String) -> Vector3:
	var sx := 1.0 if side == "l" else -1.0
	var pb := Basis.from_euler(_rad(p.joints.pelvis))
	var hb := Basis.from_euler(_rad(p.joints[side + "_hip"]))
	var kb := Basis.from_euler(_rad(p.joints[side + "_knee"]))
	var pel := Vector3(p.pelvis_x, p.pelvis_y, p.pelvis_z)
	return pel + pb * (Vector3(0.09 * sx, -0.04, 0.0) + hb * (Vector3(0, -THIGH, 0) + kb * Vector3(0, -SHIN, 0)))


func test_five_styles_each_a_closed_twenty_second_loop() -> void:
	assert_eq(FloatDances.STYLES.size(), 5)
	assert_eq(FloatDances.LOOP_S, BodyAnimator.DANCE_LOOP_S, "wraps with the cantina dance's clock")
	for style in FloatDances.STYLES:
		var a := FloatDances.pose(style, 0.0)
		var b := FloatDances.pose(style, FloatDances.LOOP_S)
		for j in a.joints:
			assert_almost_eq((a.joints[j] as Vector3).distance_to(b.joints[j]), 0.0, 0.01, "%s %s loops" % [style, j])
		assert_almost_eq(fposmod(a.yaw - b.yaw, TAU), 0.0, 0.001, style + " ends facing the way it began")


func test_no_pops_anywhere_in_the_loop() -> void:
	for style in FloatDances.STYLES:
		var last := FloatDances.pose(style, 0.0)
		var t := 0.0
		while t < FloatDances.LOOP_S:
			t += 1.0 / 30.0
			var p := FloatDances.pose(style, t)
			for j in p.joints:
				var d: float = (p.joints[j] as Vector3).distance_to(last.joints[j])
				assert_lt(d, 15.0, "%s: no pop in %s at %.2fs" % [style, j, t])
			last = p


func test_feet_stay_on_the_floor_and_lift_in_the_floats() -> void:
	for style in FloatDances.STYLES:
		var lowest := 9.0
		var highest_hips := 0.0
		var t := 0.0
		while t < FloatDances.LOOP_S:
			var p := FloatDances.pose(style, t)
			for side in ["l", "r"]:
				lowest = minf(lowest, _ankle(p, side).y)
			highest_hips = maxf(highest_hips, float(p.pelvis_y))
			t += 0.1
		assert_almost_eq(lowest, FloatDances.ANKLE_Y, 0.005, style + ": the boots reach the floor, never through it")
		assert_gt(highest_hips, BodyAnimator.PELVIS_Y + 0.05, style + ": drifts up off the floor")


func test_hands_rest_on_the_dancers_own_body() -> void:
	var touched := {}
	for style in FloatDances.STYLES:
		var t := 0.0
		while t < FloatDances.LOOP_S:
			var p := FloatDances.pose(style, t)
			for side in ["l", "r"]:
				var h = p.hands[side]
				if h is Dictionary and float(p.reach[side]) > 0.9:
					touched[style] = true
					assert_true(h.on in BodyAnimator.JOINTS, "%s touches a joint the body has" % style)
			t += 0.25
	assert_eq(touched.size(), 5, "every dance puts a hand on the body somewhere")


func test_body_animator_dances_a_style_when_asked() -> void:
	var a := BodyAnimator.new()
	var out: Dictionary
	for i in 240:
		out = a.step(1.0 / 60.0, { "dance": true, "dance_style": "zero_g_turn", "grounded": true, "speed": 0.0 })
	assert_eq(out.state, "DANCE")
	assert_true(out.has("pelvis_z"))
	assert_true(out.hands.l is Dictionary, "the hands come through for NpcBody to reach with")
	var plain := BodyAnimator.dance_pose(1.0)
	var styled := BodyAnimator.dance_pose(1.0, "moon_sway")
	assert_false(plain.has("hands"), "no style: the cantina dance, as before")
	assert_true(styled.has("hands"))
	assert_eq(BodyAnimator.dance_pose(1.0, "nonsense").joints, plain.joints, "an unknown style is the cantina dance")


func test_pick_spreads_a_crowd_over_all_five() -> void:
	var seen := {}
	for k in 5:
		seen[FloatDances.pick(k)] = true
	assert_eq(seen.size(), 5)
