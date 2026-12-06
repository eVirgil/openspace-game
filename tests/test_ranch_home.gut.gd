extends GutTest
## Issues #917-#920: the ranch you can buy from T-52, live in and lay out. The
## headless checks each issue asks for, on the pure rules (HomeRanch), the ship's
## ground and T-52's plan (RanchPlanView), with no town built.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")


var _was_sphere: PlanetSphere


func before_each() -> void:
	WorldState.reset()
	GameFlow.planet_id = ""
	_was_sphere = PlanetSphere.current
	PlanetSphere.current = PlanetSphere.new(5000.0)      # the home planet's ball, as the town makes it


func after_each() -> void:
	PlanetSphere.current = _was_sphere


func after_all() -> void:
	WorldState.reset()


func _ground(l: Dictionary = {}) -> WorldGround:
	var world: Dictionary = CoreContent.shared().world_for_town("port_town")
	var g := WorldGround.new()
	g.setup({ "terrain": world.get("terrain", {}), "landmarks": [HomeRanch.landmark()] }, null, CoreContent.shared())
	if not l.is_empty():
		HomeRanch.add_to_ground(g, HomeRanch.frame(g), l, false)
	return g


# ------------------------------------------------------------------ #917

func test_a_fresh_world_has_the_ranch_unowned_and_wrecked() -> void:
	assert_false(HomeRanch.landmark().is_empty(), "the ranch stands in the home world")
	assert_false(HomeRanch.owned(), "nobody owns it in a new world")
	assert_true(bool(HomeRanch.check(HomeRanch.layout()).ok), "its default yard keeps every rule")
	var g := _ground()
	assert_true(g.boxes.any(func(b): return str(b.id) == HomeRanch.GROUND_PREFIX + "gate_bar"), "its gate is barred")
	assert_true(g.boxes.any(func(b): return str(b.id) == HomeRanch.GROUND_PREFIX + "home_door"), "its house is shut")
	var lm := HomeRanch.landmark()
	var d := Vector2(float(lm.at[0]), float(lm.at[2])).length()
	assert_between(d, 2000.0, 3000.0, "a few km out from the port")


func test_buying_needs_the_whole_price() -> void:
	assert_eq(HomeRanch.price(), 30000)
	WorldState.credits = 29999
	assert_false(HomeRanch.buy(), "a credit short: no sale")
	assert_eq(WorldState.credits, 29999, "and the money is kept")
	assert_false(HomeRanch.owned())
	WorldState.credits = 30000
	assert_true(HomeRanch.buy())
	assert_eq(WorldState.credits, 0, "the whole price is paid")
	assert_true(HomeRanch.owned())
	var save := WorldState.to_save()
	WorldState.reset()
	assert_false(HomeRanch.owned())
	WorldState.from_save(save)
	assert_true(HomeRanch.owned(), "a save and load keeps it yours")


# ------------------------------------------------------------------ #918

func test_owned_you_wake_beside_your_bed() -> void:
	assert_false(HomeRanch.wakes_here(), "not yours: the pit, as before")
	WorldState.set_flag(HomeRanch.OWNED)
	assert_true(HomeRanch.wakes_here(), "yours, on the home planet: the ranch")
	var g := _ground()
	var at := HomeRanch.wake_world(g.sphere())
	assert_ne(at, Vector3.INF)
	var local := HomeRanch.frame(g).affine_inverse() * at
	var home: Dictionary = HomeRanch.pieces_of(HomeRanch.layout(), "home")[0]
	assert_true(HomeRanch.foot_of(home).has_point(Vector2(local.x, local.z)), "inside the house")
	var bed := HomeRanch.bed_local()
	assert_lt(Vector2(local.x - bed.x, local.z - bed.z).length(), 2.2, "beside the bed, within [E] reach of it")
	GameFlow.planet_id = "port_red"
	assert_false(HomeRanch.wakes_here(), "on another planet you wake where you always did")


func test_sleeping_at_night_wakes_you_in_the_morning() -> void:
	WorldState.time_of_day = "dusk"
	var morning := str(HomeRanch.cfg().get("sleep", {}).get("morning", "golden"))
	assert_eq(DayClock.sleep(morning), morning, "the light to put on")
	assert_eq(WorldState.time_of_day, morning)
	assert_eq(WorldState.day_step, DayClock.order().find(morning))
	WorldState.new_game(WorldState.STORY)
	WorldState.time_of_day = "dusk"
	assert_eq(DayClock.sleep(morning), "", "a story chapter holds the time")


func test_the_station_still_builds_its_studio_through_the_shared_builder() -> void:
	var src: String = (load("res://src/systems/world/station_fill.gd") as GDScript).source_code
	assert_true(src.contains("studio(half).dress("), "the station's homes are the shared StudioHome")


# ------------------------------------------------------------------ #919

func test_the_refinery_fills_while_you_play_and_empties_into_your_pack() -> void:
	HomeRanch.tick(600.0)
	assert_eq(HomeRanch.tank(), 0, "not yours: it makes nothing")
	WorldState.set_flag(HomeRanch.OWNED)
	HomeRanch.state()["next_s"] = HomeRanch.rate_s()
	WorldState.tick(540.0)
	assert_eq(HomeRanch.tank(), 10, "540 s of play: ten units")
	for i in 30:
		WorldState.tick(102.0)
	assert_eq(HomeRanch.tank(), 60, "a full tank stops at its cap")
	WorldState.tick(500.0)
	assert_eq(HomeRanch.tank(), 60)
	var before := WorldState.inventory.count("refined_quantonium")
	assert_eq(HomeRanch.empty_tank(), 60)
	assert_eq(WorldState.inventory.count("refined_quantonium") - before, 60, "everything into your inventory")
	assert_eq(HomeRanch.tank(), 0, "and it starts again")
	var save := WorldState.to_save()
	WorldState.tick(54.0 * 3.0)
	var n := HomeRanch.tank()
	WorldState.from_save(save)
	assert_eq(HomeRanch.tank(), 0, "the tank's count is saved")
	assert_eq(n, 3)


func test_owned_your_ship_and_speeder_have_their_spots() -> void:
	WorldState.set_flag(HomeRanch.OWNED)
	var g := _ground()
	var pad := HomeRanch.pad_spot(g)
	assert_eq(pad.size(), 2, "the pad's spot")
	var local := HomeRanch.frame(g).affine_inverse() * (pad[0] as Vector3)
	var p: Dictionary = HomeRanch.pieces_of(HomeRanch.layout(), "pad")[0]
	assert_true(HomeRanch.foot_of(p).has_point(Vector2(local.x, local.z)), "the ship stands on the pad")
	var gs := HomeRanch.garage_spot(g)
	var gl := HomeRanch.frame(g).affine_inverse() * (gs[0] as Vector3)
	var gp: Dictionary = HomeRanch.pieces_of(HomeRanch.layout(), "garage")[0]
	assert_true(HomeRanch.foot_of(gp).has_point(Vector2(gl.x, gl.z)), "the speeder waits in the garage")


# ------------------------------------------------------------------ #920

func test_the_plan_moves_adds_deletes_and_resizes() -> void:
	WorldState.set_flag(HomeRanch.OWNED)
	var plan := RanchPlanView.new()
	add_child_autofree(plan)
	var saved := []
	plan.open(HomeRanch.layout(), func(l): saved.append(l); return HomeRanch.set_layout(l), func(): pass)
	var old_garage: Vector3 = HomeRanch.spot_local("garage")[0]
	assert_true(plan.move_piece("garage", -12, 22), "the garage moves")
	assert_ne(plan.add_piece("stall_fence", 2, -8), "", "a stall goes in")
	assert_ne(plan.add_piece("stall_droid", 2, 8), "", "and another")
	var rancher := plan.add_piece("rancher", 10, 0)
	assert_ne(rancher, "", "and an armed rancher")
	assert_true(plan.delete_piece("house_a"), "a house comes out")
	assert_false(plan.delete_piece("pad"), "the pad can never be deleted")
	assert_false(plan.move_piece("garage", 30, 0), "nothing in the gate's lane")
	assert_false(plan.move_piece("garage", -20, -21), "nothing on another piece")
	assert_true(plan.set_size(80), "the walls grow")
	assert_true(plan.save())
	assert_eq(saved.size(), 1)
	var l := HomeRanch.layout()
	assert_eq(float(l.size), 80.0, "the new walls are kept")
	assert_true(HomeRanch.piece(l, "house_a").is_empty())
	var r := HomeRanch.piece(l, rancher)
	assert_true(HomeRanch.inner_rect(80).encloses(HomeRanch.foot_of(r)), "the rancher stands inside")
	# The ship's ground has the garage where it is now, not where it was.
	var g := _ground(l)
	var xf := HomeRanch.frame(g)
	var roof := HomeRanch.size_of("garage").y - 0.15
	var now := xf * Vector3(-12, roof, 22)          # (the bare test ball has no level pad: the ranch's frame)
	var was := xf * Vector3(old_garage.x, roof, old_garage.z)
	assert_eq(g.hit(now, 0.1), HomeRanch.GROUND_PREFIX + "garage_roof", "ships hit the garage at its new spot")
	assert_eq(g.hit(was, 0.1), "", "and not the old one")
	assert_false(g.boxes.any(func(b): return str(b.id) == HomeRanch.GROUND_PREFIX + "gate_bar"), "yours: the gate is open")
	var save := WorldState.to_save()
	WorldState.reset()
	WorldState.from_save(save)
	assert_eq(HomeRanch.layout(), l, "a save and load keeps the layout")


func test_the_rules_refuse_a_broken_layout() -> void:
	var l := HomeRanch.layout()
	var no_pad := l.duplicate(true)
	no_pad.pieces = (no_pad.pieces as Array).filter(func(p): return str(p.kind) != "pad")
	assert_eq(str(HomeRanch.check(no_pad).why), "keep")
	var small := l.duplicate(true)
	small.size = 48.0
	assert_eq(str(HomeRanch.check(small).why), "outside", "a yard too small for what is in it")
	var big := l.duplicate(true)
	big.size = 120.0
	assert_eq(str(HomeRanch.check(big).why), "size")
	var crowd := l.duplicate(true)
	for i in 20:
		(crowd.pieces as Array).append({ "id": "x%d" % i, "kind": "local", "at": [-30 + i * 1.5, 28], "turn": 0 })
	assert_eq(str(HomeRanch.check(crowd).why), "cap_npcs", "at most 16 people")
	assert_false(HomeRanch.set_layout(small), "a broken plan is never kept")


# ------------------------------------------------------------------ #993

## T-52's plan with the 3D miniature (the look layer's materials), open on the
## yard as it is, everything built.
func _mini_plan() -> RanchPlanView:
	WorldState.set_flag(HomeRanch.OWNED)
	var plan := RanchPlanView.new()
	plan.mini_mats = LookMaterials.new()
	add_child_autofree(plan)
	plan.open(HomeRanch.layout(), func(l): return HomeRanch.set_layout(l), func(): pass)
	plan.mini.build_now()
	return plan


## How far the meshes under `n` reach along z, metres.
func _span_z(n: Node3D) -> float:
	var box := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var b := mi.transform * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box.size.z


func test_the_miniature_has_every_piece_and_follows_the_plan() -> void:
	var plan := _mini_plan()
	var m := plan.mini
	assert_not_null(m, "the look layer: a 3D miniature beside the flat plan")
	for p in plan.work.pieces:
		assert_true(m.nodes.has(str(p.id)), "a node for %s" % p.id)
		assert_gt((m.nodes[str(p.id)] as Node3D).get_child_count(), 0, "%s is built" % p.id)
	assert_eq(m.batches, 1, "settled: the buildings merged into one batch")
	assert_eq(m.drawn_by("house_a"), m.batch_node, "a house the plan has not touched is drawn by the batch")
	# Move and turn the garage: its node is at the new spot and turn, nothing rebuilt.
	var built := m.built
	plan.picked = "garage"                       # clicked, as on the flat map
	assert_true(plan.move_piece("garage", -12, 22))
	plan.turn_piece("garage")
	plan.sync_mini()
	var g: Node3D = m.nodes["garage"]
	assert_eq(g.transform, HomeRanch.piece_xf(HomeRanch.piece(plan.work, "garage")), "the garage's node at its new spot and turn")
	assert_eq(g.transform.origin, Vector3(-12, 0, 22))
	assert_eq(m.drawn_by("garage"), g, "moved: drawn by its own node again")
	assert_eq(m.built, built, "a move rebuilds nothing")
	# The picked piece is marked; a piece in the way is red.
	assert_eq(m.picked, "garage")
	assert_not_null(m.yard.get_node_or_null("Marks/Mark_garage"), "the picked garage is marked")
	# Delete a house: its node is gone. Grow the walls to 80 m: they are 80 m a side.
	assert_true(plan.delete_piece("house_a"))
	plan.sync_mini()
	assert_false(m.nodes.has("house_a"), "the house's node is gone")
	assert_true(plan.set_size(80))
	plan.sync_mini()
	assert_almost_eq(_span_z(m.walls_node), 80.0 + HomeRanch.wall_t() + 0.25, 0.05, "the walls are 80 m a side (and their caps)")
	# A new rancher stands as a posed figure; the home's next style is rebuilt alone.
	var r := plan.add_piece("rancher", 10, 0)
	plan.style_piece("home")
	plan.sync_mini()
	m.build_now(false)
	assert_true(m.nodes.has(r), "the rancher stands in the miniature")
	assert_eq(m.built, built + 2, "only the rancher and the restyled home were built")
	plan.cancel()
	assert_null(plan.mini, "freed when the plan closes")


func test_no_look_layer_no_miniature() -> void:
	WorldState.set_flag(HomeRanch.OWNED)
	var plan := RanchPlanView.new()
	add_child_autofree(plan)
	plan.open(HomeRanch.layout(), func(l): return HomeRanch.set_layout(l), func(): pass)
	assert_null(plan.mini, "use_look off: the flat plan alone")
	assert_true(plan.move_piece("garage", -12, 22), "and it works as before")


# ------------------------------------------------------------------ #994

## Press at yard point `from` in the miniature, drag to `to`, let go there.
func _drag_3d(m: RanchMiniature, from: Vector3, to: Vector3) -> void:
	m.press(m.screen_of(from))
	m.drag(m.screen_of(to))
	m.release(m.screen_of(to))


func test_the_miniature_picks_drags_and_resizes_like_the_flat_map() -> void:
	var plan := _mini_plan()
	var m := plan.mini
	assert_true(plan.show_3d and m.visible and not plan.plan.visible, "the 3D view first")
	plan.toggle_view()
	assert_true(plan.plan.visible and not m.visible, "Tab: the flat map")
	plan.toggle_view()
	# A fixed view from almost straight above.
	m.stretch = false
	m.vp.size = Vector2i(900, 600)
	m.pitch = deg_to_rad(85.0)
	m.dist = 140.0
	m._place_camera()
	var g0 := HomeRanch.piece(plan.work, "garage")
	var g_at := Vector3(float(g0.at[0]), 0, float(g0.at[1]))
	m.press(m.screen_of(g_at))
	m.release(m.screen_of(g_at))
	assert_eq(plan.picked, "garage", "a click on the garage picks it")
	# Drag it to a free spot: it is there, snapped to the grid.
	_drag_3d(m, g_at, Vector3(-12.3, 0, 22.4))
	assert_eq(HomeRanch.piece(plan.work, "garage").at, [-12.0, 22.0], "dragged and snapped")
	# Onto the pad: red while held, refused, back where it was.
	var pad := HomeRanch.piece(plan.work, "pad")
	m.press(m.screen_of(Vector3(-12, 0, 22)))
	m.drag(m.screen_of(Vector3(float(pad.at[0]), 0, float(pad.at[1]))))
	var held: Node3D = m.nodes["garage"]
	var gi := held.find_children("*", "GeometryInstance3D", true, false)[0] as GeometryInstance3D
	assert_eq(gi.material_overlay, m._mark_mat("bad", "#ff4a3a", float(m.cfg.get("ghost_alpha", 0.45))), "held on the pad: red")
	m.release(m.screen_of(Vector3(float(pad.at[0]), 0, float(pad.at[1]))))
	assert_eq(HomeRanch.piece(plan.work, "garage").at, [-12.0, 22.0], "dropped on the pad: back where it was")
	assert_null(gi.material_overlay, "let go: no ghost")
	# A corner out to 80 m; then in past a hut: refused, the hut red.
	_drag_3d(m, m.corners(float(plan.work.size))[0], Vector3(40, 0, 40))
	assert_eq(float(plan.work.size), 80.0, "the corner dragged out: 80 m walls")
	_drag_3d(m, m.corners(80.0)[0], Vector3(24, 0, 24))
	assert_eq(float(plan.work.size), 80.0, "dragged in past a hut: refused")
	assert_true(plan._bad.has("house_a"), "the hut in the way is red")
	assert_true(m.bad.has("house_a"), "red in the miniature too")
	# The same moves on the flat map make the same layout, and it saves.
	var flat := RanchPlanView.new()
	add_child_autofree(flat)
	flat.open(HomeRanch.layout(), func(_l): return true, func(): pass)
	flat.move_piece("garage", -12, 22)
	flat.move_piece("garage", float(pad.at[0]), float(pad.at[1]))
	flat.set_size(80)
	flat.set_size(48)
	assert_eq(plan.work, flat.work, "the 3D moves made the flat map's layout")
	assert_true(plan.save(), "and it saves")
	assert_eq(HomeRanch.layout(), flat.work)


# ------------------------------------------------------------------ wall styles

func test_the_walls_take_the_homes_styles_picked_like_the_home() -> void:
	var plan := _mini_plan()
	var m := plan.mini
	assert_eq(HomeRanch.wall_style(plan.work), "lookout", "a new ranch: the plaster walls")
	# The walls are picked on the flat map (not through the gate's gap) and in 3D.
	assert_true(plan.plan.on_wall(Vector2(0, -32), 64.0), "the north wall on the flat map")
	assert_false(plan.plan.on_wall(Vector2(32, 0), 64.0), "the gate's gap is no wall")
	m.stretch = false
	m.vp.size = Vector2i(900, 600)
	m.pitch = deg_to_rad(85.0)
	m.dist = 140.0
	m._place_camera()
	m.press(m.screen_of(Vector3(0, 3.0, -32)))
	m.release(m.screen_of(Vector3(0, 3.0, -32)))
	assert_eq(plan.picked, RanchPlanView.WALLS, "a click on the wall in 3D picks the walls")
	assert_true(plan.style_row.visible, "the walls picked: their styles to pick from")
	assert_eq(plan.style_buttons.size(), RanchHouse.styles().size(), "one button a style, the home's styles")
	assert_true(plan.set_style(RanchPlanView.WALLS, "casa"))
	plan.sync_mini()
	assert_eq(HomeRanch.wall_style(plan.work), "casa")
	assert_eq(m.walls_style, "casa", "the miniature's walls rebuilt in stone and tile")
	assert_true((plan.style_buttons["casa"] as Button).button_pressed, "the picked style shows pressed")
	# The home picked: the same buttons, the home's styles.
	plan.picked = "home"
	plan.refresh()
	assert_true(plan.style_row.visible)
	assert_true(plan.set_style("home", "noir"))
	assert_eq(RanchHouse.style_of(HomeRanch.piece(plan.work, "home")), "noir")
	# Anything else: no styles.
	plan.picked = "garage"
	plan.refresh()
	assert_false(plan.style_row.visible, "the garage has no style")
	assert_false(plan.set_style("garage", "casa"))
	# Kept by the save, and through a save and load.
	assert_true(plan.save())
	assert_eq(HomeRanch.wall_style(HomeRanch.layout()), "casa", "the walls' style is kept")
	var save := WorldState.to_save()
	WorldState.reset()
	WorldState.from_save(save)
	assert_eq(HomeRanch.wall_style(HomeRanch.layout()), "casa", "through a save and load")


func test_every_wall_style_builds() -> void:
	WorldState.set_flag(HomeRanch.OWNED)
	var mats := LookMaterials.new()
	for st in RanchHouse.styles():
		var yl := RanchYardLook.new(mats, null, {}, true)
		var n := Node3D.new()
		add_child_autofree(n)
		yl.walls(64.0, str(st))
		assert_gt(yl.flush(n), 0, "%s walls have parts" % st)
		assert_gt(n.get_child_count(), 0, "%s walls are drawn" % st)


# ------------------------------------------------------------------ many garages

## The garage is a kept piece you may have many of: the palette offers it, the
## plan adds them up to the yard's cap, deletes them down to one (never the last),
## and your speeders wait one to a garage, in the layout's order.
func test_as_many_garages_as_you_like_one_speeder_each() -> void:
	WorldState.set_flag(HomeRanch.OWNED)
	assert_true(HomeRanch.addable("garage"), "the garage can be added")
	assert_false(HomeRanch.addable("home"), "the home still can't")
	var plan := RanchPlanView.new()
	add_child_autofree(plan)
	plan.open(HomeRanch.layout(), func(l): return HomeRanch.set_layout(l), func(): pass)
	assert_true(plan.palette_buttons.has("garage"), "the palette offers garages")
	assert_false(plan.palette_buttons.has("home"), "but not homes")
	var a := plan.add_piece("garage", -22, 9)
	var b := plan.add_piece("garage", -10, 20)
	assert_ne(a, "", "a second garage")
	assert_ne(b, "", "a third")
	assert_true(bool(HomeRanch.check(plan.work).ok), "three garages keep the rules: %s" % [HomeRanch.check(plan.work)])
	assert_true(plan.delete_piece(a), "an extra one can go")
	assert_true(plan.delete_piece("garage"), "so can the first, while another stands")
	assert_false(plan.delete_piece(b), "never the last one")
	plan.picked = b
	plan.refresh()
	assert_true(plan.del_btn.disabled, "Delete is off for the last garage")
	var two := plan.add_piece("garage", -22, 20)
	assert_ne(two, "", "another again")
	assert_true(plan.save(), "saved")
	# The speeders: one to a garage, in the layout's order; the next has none.
	var g := _ground()
	assert_eq(HomeRanch.garage_count(), 2, "two garages")
	var gps := HomeRanch.pieces_of(HomeRanch.layout(), "garage")
	for i in 2:
		var gs := HomeRanch.garage_spot(g, i)
		var gl := HomeRanch.frame(g).affine_inverse() * (gs[0] as Vector3)
		assert_true(HomeRanch.foot_of(gps[i]).has_point(Vector2(gl.x, gl.z)), "speeder %d waits in garage %d" % [i, i])
	assert_true(HomeRanch.garage_spot(g, 2).is_empty(), "a third speeder has no garage (it waits in the row)")
	var post := SpeederPost.new()
	post.ground = g
	autofree(post)
	assert_almost_eq((post.line_spot(1)[0] as Vector3).distance_to(HomeRanch.garage_spot(g, 1)[0]), 0.0, 0.01, "the post parks speeder 1 in garage 1")
	# A layout with no garage, or two of a kept kind you can't have many of, is refused.
	var none := HomeRanch.layout().duplicate(true)
	none.pieces = (none.pieces as Array).filter(func(p): return str(p.kind) != "garage")
	assert_eq(str(HomeRanch.check(none).why), "keep", "at least one garage")
	var homes := HomeRanch.layout().duplicate(true)
	(homes.pieces as Array).append({ "id": "home_2", "kind": "home", "at": [0, 0], "turn": 0 })
	assert_eq(str(HomeRanch.check(homes).why), "keep", "still one home")


# ------------------------------------------------------------------ many pads

## The landing pad is a kept piece you may have many of, like the garage. Each
## ship of yours has a pad: the primary the first, the rest in the fleet's order,
## any more than the yard has pads none (they wait where they were left).
func test_many_landing_pads_one_ship_each() -> void:
	WorldState.set_flag(HomeRanch.OWNED)
	assert_true(HomeRanch.addable("pad"), "the pad can be added")
	var plan := RanchPlanView.new()
	add_child_autofree(plan)
	plan.open(HomeRanch.layout(), func(l): return HomeRanch.set_layout(l), func(): pass)
	assert_true(plan.palette_buttons.has("pad"), "the palette offers pads")
	assert_true(plan.set_size(HomeRanch.size_max()), "the walls out to the biggest yard, for room")
	var b := plan.add_piece("pad", -36, 36)
	assert_ne(b, "", "a second pad: %s" % [plan.work.pieces.map(func(q): return [q.id, q.at])])
	assert_true(bool(HomeRanch.check(plan.work).ok), "two pads keep the rules: %s" % [HomeRanch.check(plan.work)])
	assert_true(plan.save(), "saved")
	assert_eq(HomeRanch.pad_count(), 2, "two pads")
	var g := _ground()
	var pps := HomeRanch.pieces_of(HomeRanch.layout(), "pad")
	for i in 2:
		var ps := HomeRanch.pad_spot(g, i)
		var pl := HomeRanch.frame(g).affine_inverse() * (ps[0] as Vector3)
		assert_true(HomeRanch.foot_of(pps[i]).has_point(Vector2(pl.x, pl.z)), "pad %d's spot is on pad %d" % [i, i])
	assert_true(HomeRanch.pad_spot(g, 2).is_empty(), "no third pad")
	# Three ships: the primary on the first pad, the next on the second, the third none.
	WorldState.hangar = "interceptor"
	WorldState.kept_ships = [{ "key": "k1", "ship": "courier" }, { "key": "k2", "ship": "gunship" }]
	Fleet.set_primary("k1")
	assert_eq(ShipPilot.ranch_pad_of("k1"), 0, "the primary's is the first pad")
	assert_eq(ShipPilot.ranch_pad_of(Fleet.T89), 1, "the next ship's the second")
	assert_eq(ShipPilot.ranch_pad_of("k2"), -1, "more ships than pads: none")
	assert_eq(ShipPilot.ranch_pad_of(""), -1, "no key, no pad")
	assert_true(plan.delete_piece("pad"), "the first pad can go while another stands")
	assert_false(plan.delete_piece(b), "never the last one")


# ------------------------------------------------------------------ the refinery's tanks

## The refinery piece is the reactor column and the big globe tank side by side on
## a steel floor as wide as the piece: a floor you walk on (a solid), both tanks
## lit by the one fill glow, [E] from beside either, and the yard a new world
## starts with still keeps every rule.
func test_the_refinery_is_two_tanks_on_a_wide_floor() -> void:
	WorldState.set_flag(HomeRanch.OWNED)
	var l := HomeRanch.layout()
	assert_true(bool(HomeRanch.check(l).ok), "the starting yard keeps the rules: %s" % [HomeRanch.check(l)])
	var tanks := HomeRanch.refinery_tanks()
	assert_eq(tanks.size(), 2, "two tanks")
	assert_eq([str(tanks[0].style), str(tanks[1].style)], ["core", "globe"], "the column and the globe")
	var p: Dictionary = HomeRanch.pieces_of(l, "refinery")[0]
	var s := HomeRanch.size_of("refinery")
	var floor_box: Dictionary = {}
	for b in HomeRanch.solids(p, false):
		if str(b.id).ends_with("_floor"):
			floor_box = b
	assert_false(floor_box.is_empty(), "its floor is a solid")
	assert_almost_eq((floor_box.size as Vector3).y, HomeRanch.refinery_floor_h(), 0.001, "a low step up")
	assert_almost_eq((floor_box.size as Vector3).x * (floor_box.size as Vector3).z, s.x * s.z, 0.01, "as wide as the piece")
	var spots := HomeRanch.tank_spots(l)
	assert_eq(spots.size(), 2, "[E] from beside either tank")
	assert_almost_eq((spots[0] as Vector3).distance_to(spots[1]), 12.0, 0.01, "12 m apart, as at the outposts")
	# The look: the first tank, the second beside it, the floor under both, one glow.
	var host := Node3D.new()
	add_child_autofree(host)
	var q := RanchYardLook.refinery(p, "", null)
	host.add_child(q)
	RanchYardLook.build_refinery(q, LookMaterials.new(), true)
	var all := RanchYardLook.tanks_of(q)
	assert_eq(all.size(), 2, "both tanks built")
	assert_eq((all[1] as QuantoniumRefinery).style, "globe", "the second is the globe")
	assert_true((all[1] as QuantoniumRefinery).invulnerable, "it never goes up either")
	var fl := q.get_node_or_null("RefineryFloor") as MeshInstance3D
	assert_not_null(fl, "the floor is drawn")
	var top := (fl.global_position.y + (fl.mesh as BoxMesh).size.y * 0.5)
	assert_almost_eq(top, HomeRanch.refinery_floor_h(), 0.001, "the tanks stand on its top")
	var g := RanchYardLook.own_glow(q)
	var shared := 0
	for t in all:
		for n in (t as Node).get_children():
			if n is MeshInstance3D and str(n.name).ends_with("_glow") and (n as MeshInstance3D).material_override == g.mat:
				shared += 1
	assert_eq(shared, 2, "one fill glow on both tanks")
	assert_eq((g.lights as Array).size(), 2, "both lamps follow the fill")


# ------------------------------------------------------------------ bug: the relay's pit

## The Ridgeback droid relay stands on the ranch's level ground beside its gate.
## Its own small pad (at the raw dune height, and first in the list) used to cut
## a 20 m square pit with hard walls into the ranch's pad; now the ground under
## the relay, its counter and its edge is the ranch's pad.
func test_the_droid_relay_by_the_gate_stands_on_the_ranch_pad_not_in_a_pit() -> void:
	var planet := PlanetGen.build(PlanetGen.home_id())
	var sp := PlanetTerrain.for_planet(planet).sphere
	var relay := Vector3.ZERO
	var ranch_rect := Rect2()
	for lm in planet.get("world", {}).get("landmarks", []):
		if str(lm.get("location", "")) == "droid_post_ridge":
			relay = WorldGround._v3(lm.at)
	for s in PlanetTerrain.outpost_flat_sites(planet, sp):
		if (s.rect as Rect2).has_point(Vector2(relay.x, relay.z)):
			ranch_rect = s.rect
	assert_true(ranch_rect.has_area(), "the relay stands inside the ranch's pad")
	# The pad's level just past where the pit's edge was, toward the ranch's middle
	# (the pad is a plane, so it drifts a little from the ball's height across it).
	var inward := (ranch_rect.get_center() - Vector2(relay.x, relay.z)).normalized() * 16.0
	var pad := sp.elevation(sp.map_dir(relay.x + inward.x, relay.z + inward.y))
	for off in [Vector2.ZERO, Vector2(9.0, 0.0), Vector2(-9.0, 9.0), Vector2(11.0, -11.0), Vector2(0.0, 14.0)]:
		var y := sp.elevation(sp.map_dir(relay.x + off.x, relay.z + off.y))
		assert_almost_eq(y, pad, 0.5, "ground %s from the relay is the ranch's level (was a pit)" % off)
