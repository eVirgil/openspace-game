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


## "cycle" (the VIP room's dancers): all five in turn, a loop each, with no pop where
## one dance hands over to the next, and the animator's clock moving on a dance a loop.
func test_cycle_dances_all_five_in_turn_without_a_pop() -> void:
	var last := BodyAnimator.dance_pose(0.0, "cycle", 0)
	for n in FloatDances.STYLES.size():
		var t := 0.0
		while t < FloatDances.LOOP_S - 0.001:
			t += 1.0 / 30.0
			var r := n
			var at := t
			if at >= FloatDances.LOOP_S:
				r += 1
				at -= FloatDances.LOOP_S
			var p := BodyAnimator.dance_pose(at, "cycle", r)
			for j in p.joints:
				var d: float = (p.joints[j] as Vector3).distance_to(last.joints[j])
				assert_lt(d, 15.0, "cycle: no pop in %s at round %d, %.2fs" % [j, r, at])
			last = p
		var mid := BodyAnimator.dance_pose(5.0, "cycle", n)
		var own := FloatDances.pose(FloatDances.STYLES[n], 5.0)
		assert_eq(mid.joints, own.joints, "loop %d dances %s" % [n, FloatDances.STYLES[n]])
	var anim := BodyAnimator.new()
	for i in int(FloatDances.LOOP_S * 30.0) + 3:
		anim.step(1.0 / 30.0, { "dance": true, "dance_style": "cycle" })
	assert_eq(anim.dance_round, 1, "a loop later the animator is on the next dance")


func test_vip_dancers_start_on_different_dances() -> void:
	var cc = preload("res://src/systems/dataload/core_content.gd").new()
	cc.load_from()
	var on := {}
	for id in ["rave_dancer_leather", "rave_dancer_whites", "rave_dancer_harness"]:
		var s: Dictionary = cc.get_soldier(id)
		assert_eq(str(s.get("dance_style", "")), "cycle", id + " dances all five in turn")
		on[posmod(int(s.get("dance_offset", -1)), FloatDances.STYLES.size())] = true
	assert_eq(on.size(), 3, "the three podiums are always on three different dances")
