extends GutTest
## Issue #942: the galaxy view. It lists exactly the systems in types.json
## space.systems, each at its own galaxy_at on a spiral arm; the two systems sit
## close together on one arm; the warp drive's picker is this view, and choosing
## the red system from it starts the same warp the old button did. On the Map
## page the wheel out on a system's chart goes up to the galaxy, and a system
## picked there opens its chart.


class FakeHud extends RefCounted:
	var said: Array = []
	func toast(text: String, _s := 0.0) -> void:
		said.append(text)


class FakeTravel extends RefCounted:
	var open := true
	var traveling := ""


class FakePilot extends Node:
	var ship_id := "interceptor"
	var travel := FakeTravel.new()
	var fight = null
	var hud := FakeHud.new()
	var piloting := false
	var demo := {}


func before_each() -> void:
	WorldState.new_game(WorldState.FREEPLAY)


func after_all() -> void:
	WorldState.reset()


func _drive() -> WarpDrive:
	var pilot := FakePilot.new()
	add_child_autofree(pilot)
	ShipUpgrades.fit(pilot.ship_id, "warp")
	var w := WarpDrive.new()
	w.pilot = pilot
	w.change = false
	pilot.add_child(w)
	return w


func test_it_lists_exactly_the_systems_in_the_data() -> void:
	var ids: Array = GalaxyView.entries().map(func(e): return str(e.id))
	var want: Array = PlanetGen.system_ids()
	ids.sort()
	want.sort()
	assert_eq(ids, want, "every system and nothing else")


func test_each_system_sits_at_its_configured_spot() -> void:
	for e in GalaxyView.entries():
		var at: Dictionary = PlanetGen.systems()[e.id].get("galaxy_at", {})
		assert_false(at.is_empty(), "%s has a galaxy_at" % e.id)
		assert_eq(e.at, GalaxyView.arm_point(int(at.arm), float(at.t), float(at.get("off", 0.0))), str(e.id))


func test_the_two_systems_are_close_on_one_arm() -> void:
	var home: Dictionary = PlanetGen.systems().home.galaxy_at
	var red: Dictionary = PlanetGen.systems().red_reach.galaxy_at
	assert_eq(int(home.arm), int(red.arm), "the same arm")
	var d := GalaxyView.spot("home").distance_to(GalaxyView.spot("red_reach"))
	assert_between(d, 0.02, 0.15, "neighbours, a sliver of the galaxy apart")
	assert_gt(GalaxyView.spot("home").length(), 0.4, "out on the arm, not in the core")


func test_the_spiral_is_one_field_of_stars() -> void:
	var f := GalaxyView.field()
	var c := GalaxyView.cfg()
	assert_eq((f.pts as PackedVector2Array).size(), int(c.stars) + int(c.core_stars))
	assert_eq((f.pts as PackedVector2Array).size(), (f.cols as PackedColorArray).size())


func test_the_warp_picker_is_the_galaxy() -> void:
	var w := _drive()
	w.open_picker()
	assert_eq(w.phase, WarpDrive.Phase.PICKING)
	assert_not_null(w.galaxy, "the picker is a galaxy view")
	assert_eq(w.galaxy.here, "home", "your system ringed")
	assert_eq(w.galaxy.pickable, ["red_reach"], "only somewhere else can be picked")
	assert_false(w.galaxy.click("home"), "not the system you are in")


func test_choosing_the_red_system_starts_the_same_warp_as_the_button() -> void:
	var a := _drive()
	a.open_picker()
	assert_true(a.galaxy.click("red_reach"))
	var b := _drive()
	assert_true(b.pick("red_reach"), "the old button's call")
	for w in [a, b]:
		assert_eq(w.phase, WarpDrive.Phase.WARPING)
		assert_eq(w.target, "red_reach")
		assert_eq(str(w.pilot.travel.traveling), "warp:red_reach")


func test_the_arrow_keys_and_enter_pick_from_it() -> void:
	var w := _drive()
	w.open_picker()
	assert_eq(w.galaxy.step(1), "red_reach", "the only other star")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	w._unhandled_input(enter)
	assert_eq(w.phase, WarpDrive.Phase.WARPING)
	assert_eq(w.target, "red_reach")


func test_wheel_out_on_the_chart_goes_up_to_the_galaxy() -> void:
	var v := SystemView.new()
	add_child_autofree(v)
	watch_signals(v)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	v.set_zoom(4.0)
	v._gui_input(wheel)
	assert_signal_not_emitted(v, "zoomed_out", "zoomed in: the wheel zooms out first")
	v.set_zoom(SystemView.ZOOM_MIN)
	v._gui_input(wheel)
	assert_signal_emitted(v, "zoomed_out", "the whole system shown: up to the galaxy")


func test_the_map_page_opens_a_chart_from_the_galaxy() -> void:
	var panel := DevSettingsPanel.new()
	add_child_autofree(panel)
	panel._build_tabs()          # the pages are built when the panel first opens
	panel.open_map("galaxy")
	assert_true(panel.galaxy_view.visible, "the galaxy shows")
	assert_false(panel.system_view.visible)
	panel.galaxy_view.click("red_reach")
	assert_eq(panel._map_view, "system:red_reach", "the red system's chart")
	assert_true(panel.system_view.visible)
	var ids: Array = panel.system_view.bodies.map(func(b): return str(b.id))
	assert_true(ids.has("port_red"), "its planets")
	assert_false(ids.has("port_desert"), "not home's")
	panel.galaxy_view.click("home")
	assert_eq(panel._map_view, "system", "your own system's chart")


func _red_chart() -> SystemView:
	var v := SystemView.new()
	v.size = Vector2(800, 600)
	add_child_autofree(v)
	v.bodies = GlobeMap.system("red_reach")
	v.reset()
	return v


func test_the_field_is_drawn_beside_the_red_planet_not_on_it() -> void:
	var v := _red_chart()
	var field := v.body("scatter_field")
	var red := v.body("port_red")
	assert_false(field.is_empty() or red.is_empty(), "both on the red chart")
	assert_false((field.field as Dictionary).is_empty(), "the field knows its spiral")
	assert_eq(str(v.host_of(field).get("id", "")), "port_red", "it hangs straight over the red planet")
	for z in [1.0, 4.0, 20.0, v.zoom_max()]:
		v.set_zoom(z)
		var gap := v.body_px(field).distance_to(v.body_px(red)) - v.disc_px(field) - v.disc_px(red)
		assert_gt(gap, 0.0, "at zoom %.1f the two discs do not overlap" % z)
	assert_true(v.host_of(red).is_empty(), "the planet itself stays where it is")


func test_the_wheel_in_on_the_chart_always_reaches_a_globe() -> void:
	var v := _red_chart()
	watch_signals(v)
	v.zoomed_in.connect(func(_id): pass)
	var corner := Vector2(5, 5)             # empty space: it heads for the nearest planet
	for i in 80:
		v.zoom_in(corner)
		if get_signal_emit_count(v, "zoomed_in") > 0:
			break
	assert_signal_emitted(v, "zoomed_in", "no dead end: the wheel in gets to a globe")
	var id: String = get_signal_parameters(v, "zoomed_in")[0]
	var b := v.body(id)
	assert_almost_eq(v.body_px(b).distance_to(v.size * 0.5), 0.0, 2.0, "it is centred as its globe opens")
	assert_almost_eq(v.true_px(b), v.enter_px(), v.enter_px() * 0.02, "the same size as the globe's ball: no jump")


func test_the_wheel_out_on_the_chart_slides_back_to_the_whole_system() -> void:
	var v := _red_chart()
	v.focus_body("port_red")
	for i in 80:
		if v.zoom <= SystemView.ZOOM_MIN + 0.001:
			break
		v.zoom_out(SystemView.ZOOM_STEP, Vector2(10, 10))
	assert_almost_eq(v.zoom, SystemView.ZOOM_MIN, 0.001)
	assert_almost_eq(v.pan.distance_to(v.home_pan()), 0.0, 1.0, "the whole system, centred")


func test_the_wheel_in_on_the_galaxy_always_opens_a_chart() -> void:
	var g := GalaxyView.new()
	g.size = Vector2(800, 600)
	add_child_autofree(g)
	g.zoomed_in.connect(func(_id): pass)
	watch_signals(g)
	g.reset()
	for i in 40:
		g.zoom_in(Vector2(5, 5))
		if get_signal_emit_count(g, "zoomed_in") > 0:
			break
	assert_signal_emitted(g, "zoomed_in", "no dead end: the wheel in opens a system's chart")
	var sys: String = get_signal_parameters(g, "zoomed_in")[0]
	assert_almost_eq(g.project(GalaxyView.spot(sys)).distance_to(g.size * 0.5), 0.0, 2.0, "centred on it first")


func test_out_of_a_chart_the_star_stands_alone_and_zooming_out_finds_the_next() -> void:
	var g := GalaxyView.new()
	g.size = Vector2(800, 600)
	add_child_autofree(g)
	g.focus("home", g.enter_zoom("home"))
	var view := Rect2(Vector2.ZERO, g.size)
	assert_true(view.has_point(g.project(GalaxyView.spot("home"))), "your star in the middle")
	assert_false(view.has_point(g.project(GalaxyView.spot("red_reach"))), "the next star is off screen")
	var outs := 0
	while not view.has_point(g.project(GalaxyView.spot("red_reach"))) and outs < 40:
		g.zoom_out(Vector2(400, 300))
		outs += 1
	assert_between(outs, 2, 20, "a few wheels out and the red star comes into view")
	while g.zoom > GalaxyView.ZOOM_MIN + 0.001 and outs < 60:
		g.zoom_out(Vector2(400, 300))
		outs += 1
	assert_almost_eq(g.pan.length(), 0.0, 0.001, "all the way out: the whole galaxy, centred")


func test_the_galaxy_has_zoom_buttons() -> void:
	var g := GalaxyView.new()
	g.size = Vector2(800, 600)
	add_child_autofree(g)
	var plus := g.find_child("ZoomIn", true, false) as Button
	var minus := g.find_child("ZoomOut", true, false) as Button
	assert_not_null(plus)
	assert_not_null(minus)
	plus.pressed.emit()
	assert_gt(g.zoom, 1.0, "+ zooms in")
	var z := g.zoom
	minus.pressed.emit()
	assert_lt(g.zoom, z, "- zooms out")
