extends GutTest
## Issue #52: the 80s HUD. RetroUI (the look), RetroSkin (puts it on everything,
## re-skins on a colour change) and RetroHud (banner, footer, F1 info screen).

var _was: Color


func before_all() -> void:
	RetroUI.load_settings()
	_was = RetroUI.accent


func after_all() -> void:
	RetroUI.accent = _was
	RetroUI.save_settings()


func test_text_bars() -> void:
	assert_eq(RetroUI.bar(0.5, 10), "[|||||.....]")
	assert_eq(RetroUI.bar(2.0, 4), "[||||]", "clamped")
	assert_eq(RetroUI.bar(-1.0, 4), "[....]")


func test_the_font_is_bundled() -> void:
	assert_true(ResourceLoader.exists("res://assets/fonts/AnonymousPro-Regular.ttf"))
	assert_true(FileAccess.file_exists("res://assets/fonts/OFL.txt"), "its licence ships with it")
	assert_ne(RetroUI.font(), ThemeDB.fallback_font)


func test_neutral_text_turns_phosphor_but_meaning_stays() -> void:
	RetroUI.accent = Color("#4dff88")
	var white := Label.new()
	white.add_theme_color_override("font_color", Color(0.97, 0.92, 0.82))
	var plain := Label.new()
	var red := Label.new()
	red.add_theme_color_override("font_color", Color(1, 0.2, 0.2))
	for l in [white, plain, red]:
		RetroUI.skin(l)
	assert_eq(white.get_theme_color("font_color"), RetroUI.accent, "cream text -> phosphor")
	assert_eq(plain.get_theme_color("font_color"), RetroUI.accent)
	assert_eq(red.get_theme_color("font_color"), Color(1, 0.2, 0.2), "a warning keeps its red")
	RetroUI.accent = Color("#3fe0ff")
	RetroUI.skin(white)
	assert_eq(white.get_theme_color("font_color"), Color("#3fe0ff"), "re-skins to a new colour")
	for l in [white, plain, red]:
		l.free()


func test_panels_get_the_glowing_rim() -> void:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.set_content_margin_all(14)
	p.add_theme_stylebox_override("panel", sb)
	RetroUI.skin(p)
	var now := p.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(now.border_color, RetroUI.accent)
	assert_eq(now.content_margin_left, 14.0, "keeps its padding")
	var clear := PanelContainer.new()
	clear.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	RetroUI.skin(clear)
	assert_true(clear.get_theme_stylebox("panel") is StyleBoxEmpty, "layout boxes stay invisible")
	p.free()
	clear.free()


func test_prompts_are_big() -> void:
	var l := Label.new()
	l.offset_left = -300
	l.offset_right = 300
	RetroUI.prompt(l)
	assert_eq(l.get_theme_font_size("font_size"), RetroUI.PROMPT_SIZE)
	assert_gte(RetroUI.PROMPT_SIZE, 32, "issue #52: interaction text is bigger")
	assert_eq(l.offset_left + l.offset_right, 0.0, "still centred")
	l.free()


func test_skin_follows_new_nodes_and_colour_changes() -> void:
	var skin := RetroSkin.new()
	add_child_autofree(skin)
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var l := Label.new()
	layer.add_child(l)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(l.get_theme_font("font"), RetroUI.font("Bold"), "skinned as it appeared (bold for legibility, 31524b8)")
	skin.set_color(Color("#ff4fd8"))
	assert_eq(l.get_theme_color("font_color"), Color("#ff4fd8"))
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(RetroUI.SETTINGS_PATH), OK, "the favourite colour is saved")
	assert_eq(cfg.get_value("hud", "color"), Color("#ff4fd8"))


func test_banner_footer_and_info() -> void:
	WorldState.reset()
	WorldState.credits = 160
	var hud := RetroHud.new()
	add_child_autofree(hud)
	assert_true(hud._money.text.contains("CR 160"))
	assert_false(hud._money.text.contains("F1"), "no key hint in the banner")
	assert_eq(hud.banner.get_child(0).get_child_count(), 2, "place and credits: nothing in the middle")
	assert_eq(hud._hint.text, "[M] SETTINGS")
	assert_false(hud.info.visible)
	hud.toggle_info()
	assert_true(hud.info.visible)
	var t := hud._info_text.text
	for f in WorldState.FACTIONS:
		if StandingNews.shown(f):
			assert_true(t.contains(str(f).capitalize()), "standing with " + f)
		else:
			assert_false(t.contains(str(f).capitalize()), "nothing reads it, so it is not listed: " + f)
	assert_true(t.contains("HOSTILE") or t.contains("UNFRIENDLY"), "the Remnant does not like you yet")
	assert_eq(RetroHud.standing_word(60), "ALLIED")
	assert_eq(RetroHud.standing_word(0), "NEUTRAL")


func test_vital_ticks_go_red_when_low() -> void:
	assert_gt(VitalBars.ticks("hp"), 12, "finer than the old 12 cells")
	assert_eq(VitalBars.lit("hp", 1.0), VitalBars.ticks("hp"))
	assert_eq(VitalBars.lit("hp", 0.01), 1, "any health keeps a tick")
	assert_eq(VitalBars.lit("hp", 0.0), 0)
	var low := Color(str(VitalBars.cfg().colors.low))
	for key in ["hp", "sta", "fuel"]:
		assert_ne(VitalBars.tick_color(key, 0.9), low, key + " keeps its own colour")
		assert_eq(VitalBars.tick_color(key, 0.1), low, key + " goes red when low")


func test_minimap_places_and_grows() -> void:
	assert_true(Minimap.to_map(Vector3(0, 0, -25), 50.0, 60.0).is_equal_approx(Vector2(0, -30)), "north is up")
	assert_eq(Minimap.to_map(Vector3(500, 0, 0), 50.0, 60.0), Vector2.INF, "out of range: dropped")
	assert_eq(Minimap.to_map(Vector3(500, 0, 0), 50.0, 60.0, true), Vector2(57, 0), "a hostile stays on the rim")
	assert_almost_eq(Minimap.heading_of(Vector3(1, 0, 0), Basis.IDENTITY), PI * 0.5, 0.001, "east is 90")
	var walk := Minimap.size_for(3.0, false)
	var sprint := Minimap.size_for(7.0, false)
	var ride := Minimap.size_for(0.0, true)
	assert_gt(float(sprint[0]), float(walk[0]), "bigger at a sprint")
	assert_gt(float(sprint[1]), float(walk[1]), "and sees farther")
	assert_gt(float(ride[1]), float(sprint[1]), "farther still on a speeder")
	var cruise := Minimap.size_for(25.0, true)
	var flat_out := Minimap.size_for(60.0, true)
	assert_eq(float(cruise[0]), float(ride[0]), "the circle keeps its size on a speeder")
	assert_eq(float(flat_out[0]), float(ride[0]), "at any speed")
	assert_gt(float(cruise[1]), float(ride[1]), "it zooms out as the speeder speeds up")
	assert_gt(float(flat_out[1]), float(cruise[1]), "farther still flat out")
	assert_eq(float(Minimap.size_for(-9.0, true)[1]), float(Minimap.size_for(9.0, true)[1]), "reversing counts as speed")


func test_minimap_vehicle_icons() -> void:
	var MapIcons = load("res://src/ui/map_icons.gd")
	for shape in ["ship", "speeder", "barge"]:
		assert_true(MapIcons.has(shape), shape + " has a Map icon")
	var m := Minimap.new()
	m.radius = 60.0
	m.range_m = 50.0
	var reach := 60.0 - Minimap.ride_px() - 1.0
	assert_true(m._ride_at(Vector3(0, 0, -25), false).is_equal_approx(Vector2(0, -30)), "a ship in range: where it is")
	assert_eq(m._ride_at(Vector3(5000, 0, 0), false), Vector2.INF, "someone else's far away: dropped")
	assert_almost_eq(m._ride_at(Vector3(5000, 0, 0), true).length(), reach, 0.01, "kept on the rim with room for its icon")
	assert_true(m._keeps_on_rim("ship_yours", Vector3(90000, 0, 0)), "your ship is on the rim however far")
	assert_true(m._keeps_on_rim("speeder_yours", Vector3(90000, 0, 0)), "and your speeder")
	assert_true(m._keeps_on_rim("ship_enemy", Vector3(100, 0, 0)), "the enemy's just out of range")
	assert_false(m._keeps_on_rim("ship_enemy", Vector3(90000, 0, 0)), "but not from across the planet")
	assert_false(m._keeps_on_rim("", Vector3(100, 0, 0)), "anyone else's drops off")
	m.free()
