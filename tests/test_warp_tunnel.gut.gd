extends GutTest
## Issue #943: the warp looks like a trip. A tunnel of colour (WarpTunnel: a few
## batched streak and cloud meshes, from content/look/space.json warp_tunnel)
## rushes past outside while the warp runs, built once and shown only while
## warping. In the cockpit view the camera's field of view stays put
## (space.warp.cockpit_fov_kick), so the canopy frame, dash and yoke, which are
## fitted to the lens, keep their shape. The real cockpit is checked in the warp
## trace (tests/test_warp_trace.gut.gd, HOME_COCKPIT_*).


class FakeHud extends RefCounted:
	var said: Array = []
	var fade := 0.0
	func toast(text: String, _s := 0.0) -> void:
		said.append(text)
	func set_fade(f: float) -> void:
		fade = f


class FakeTravel extends RefCounted:
	var open := true
	var traveling := ""


class FakeChase extends RefCounted:
	var cockpit := false
	func is_cockpit() -> bool:
		return cockpit


class FakePilot extends Node:
	var ship_id := "interceptor"
	var travel := FakeTravel.new()
	var fight = null
	var hud := FakeHud.new()
	var piloting := false
	var demo := {}
	var chase := FakeChase.new()
	var sky = null
	var fov_kick := 0.0
	var flame_stretch := 1.0
	var _throttle := 0.0


func before_each() -> void:
	WorldState.new_game(WorldState.FREEPLAY)


func after_all() -> void:
	WorldState.reset()


func _drive(cockpit := false) -> WarpDrive:
	var pilot := FakePilot.new()
	pilot.chase.cockpit = cockpit
	add_child_autofree(pilot)
	ShipUpgrades.fit(pilot.ship_id, "warp")
	var w := WarpDrive.new()
	w.pilot = pilot
	w.change = false
	pilot.add_child(w)
	return w


func _run(w: WarpDrive, secs: float) -> void:
	var dt := 1.0 / 60.0
	for i in int(secs / dt):
		w._physics_process(dt)


func test_the_tunnel_is_a_few_batched_meshes_from_the_data() -> void:
	var t := WarpTunnel.new()
	add_child_autofree(t)
	var c := WarpTunnel.cfg()
	var meshes := t.find_children("*", "MultiMeshInstance3D", true, false)
	var pal := (c.palette as Array).size()
	assert_eq(meshes.size(), pal * 2, "one streak mesh and one cloud mesh a colour")
	var streaks := 0
	for m: MultiMeshInstance3D in meshes:
		if m.name.begins_with("Streaks"):
			streaks += m.multimesh.instance_count
	assert_eq(streaks, int(c.streaks), "the streak count from the data")
	assert_false(t.visible, "built hidden")


func test_it_shows_only_while_warping() -> void:
	var w := _drive()
	assert_true(w.pick("red_reach"))
	_run(w, 2.0)
	assert_not_null(w.tunnel, "the warp has its tunnel")
	assert_true(w.tunnel.visible, "colour rushing past mid-warp")
	assert_gt(w.tunnel.level, 0.5, "built up with the spin-up")
	var first := w.tunnel
	w.arrived("red_reach")
	_run(w, WarpDrive.setting("settle_s", 1.2) + 0.5)
	assert_eq(w.phase, WarpDrive.Phase.IDLE)
	assert_false(w.tunnel.visible, "cleared after the drop-out")
	assert_same(w.tunnel, first, "built once, not per warp")


func test_the_streaks_rush_past() -> void:
	var t := WarpTunnel.new()
	add_child_autofree(t)
	t.set_level(1.0)
	var before := t.streak_z(0)
	t.step(0.05)
	assert_ne(t.streak_z(0), before, "they move")
	t.set_level(0.0)
	assert_false(t.visible)


func test_the_cockpit_lens_holds_still_through_the_warp() -> void:
	var w := _drive(true)
	assert_true(w.pick("red_reach"))
	var most := 0.0
	for i in 240:
		w._physics_process(1.0 / 60.0)
		most = maxf(most, absf(w.pilot.fov_kick))
	assert_almost_eq(most, WarpDrive.setting("cockpit_fov_kick", 0.0), 0.001,
		"the cockpit's lens does not widen, so its frame is never refitted")


func test_the_chase_view_still_kicks() -> void:
	var w := _drive(false)
	assert_true(w.pick("red_reach"))
	_run(w, 4.0)
	assert_gt(w.pilot.fov_kick, 20.0, "outside the cockpit the field of view still opens")
