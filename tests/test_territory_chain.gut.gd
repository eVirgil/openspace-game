extends GutTest
## Issue #941: territory goes top down. The cruiser over a body falls first, then
## that body's barracks are cleared (every trooper there dead, and they stay dead
## once the cruiser is down), then its outposts open. While the Remnant hold a
## cruiser its barracks are locked; while they hold a barracks its outposts are
## locked. On the Remnant side (the dark master's oath) the locals hold the
## barracks and clearing them hands it to the Remnant, the cruiser still theirs.
## An outpost the locals held in an older save stays theirs.

const NEAR := "remnant_outpost_near"
const MOON := "remnant_outpost_moon_crater"
const RED := "remnant_outpost_red_spur"
const SKIMMER := "station_skimmer_east"
const POSTS := ["trooper_gate_n", "trooper_gate_s", "trooper_tower", "trooper_yard_a", "trooper_yard_b", "trooper_roof_w"]


func before_each() -> void:
	WorldState.new_game(WorldState.FREEPLAY)


func after_all() -> void:
	WorldState.reset()


func _clear_barracks(f: String) -> void:
	for post in POSTS:
		Territory.remnant_guard_died(str(post), POSTS, f)


func test_a_fresh_save_cannot_take_a_home_outpost() -> void:
	assert_true(Territory.locked(NEAR), "the home outposts wait on the home barracks")
	Territory.take(NEAR)
	assert_eq(Territory.owner(NEAR), Territory.REMNANT, "clearing it hands nothing over")


func test_the_barracks_are_locked_while_the_cruiser_is_the_remnant_s() -> void:
	assert_true(Territory.barracks_locked(Territory.HOME))
	_clear_barracks(Territory.HOME)
	assert_eq(Territory.owner(Territory.BARRACKS), Territory.REMNANT, "the troopers come back")
	assert_true(Territory.remnant_dead().is_empty())


func test_cruiser_then_barracks_then_the_home_outposts() -> void:
	WorldState.set_flag("cruiser_taken")
	assert_eq(Territory.owner(Territory.BARRACKS), Territory.REMNANT, "the cruiser's fall alone hands nothing over")
	assert_false(Territory.barracks_locked(Territory.HOME))
	assert_true(Territory.locked(NEAR), "not till the barracks are cleared")
	_clear_barracks(Territory.HOME)
	assert_eq(Territory.owner(Territory.BARRACKS), Territory.LOCALS, "every trooper dead: the locals have it")
	assert_false(Territory.locked(NEAR))
	Territory.take(NEAR)
	assert_eq(Territory.owner(NEAR), Territory.LOCALS)


func test_the_moon_waits_on_its_own_barracks() -> void:
	WorldState.set_flag("cruiser_taken")
	_clear_barracks(Territory.HOME)
	assert_true(Territory.locked(MOON), "the home barracks open the home outposts only")
	Territory.take(MOON)
	assert_eq(Territory.owner(MOON), Territory.REMNANT)
	_clear_barracks("moon")
	assert_eq(Territory.owner(Territory.barracks_of("moon")), Territory.LOCALS)
	Territory.take(MOON)
	assert_eq(Territory.owner(MOON), Territory.LOCALS)


func test_a_red_system_body_waits_on_the_red_cruiser() -> void:
	WorldState.set_flag("cruiser_taken")
	assert_true(Territory.barracks_locked("red"), "the home cruiser is not the red one")
	_clear_barracks("red")
	assert_eq(Territory.owner("red_barracks"), Territory.REMNANT)
	assert_true(Territory.locked(RED))
	WorldState.set_flag("red_cruiser_taken")
	_clear_barracks("red")
	assert_eq(Territory.owner("red_barracks"), Territory.LOCALS)
	Territory.take(RED)
	assert_eq(Territory.owner(RED), Territory.LOCALS)
	assert_true(Territory.locked("remnant_outpost_tide_spit"), "the tide world has barracks of its own")


func test_the_belt_skimmers_wait_on_the_station_deck() -> void:
	assert_true(Territory.station_locked(SKIMMER), "a skimmer waits on the station barracks")
	WorldState.control["station_orbital_station"] = { "owner": Territory.LOCALS }
	assert_false(Territory.station_locked(SKIMMER))
	Territory.take(SKIMMER)
	assert_eq(Territory.owner(SKIMMER), Territory.LOCALS)


func test_every_front_names_its_cruiser() -> void:
	for f in ["red", "tide", "field"]:
		assert_eq(Territory.cruiser_of(f), "red_cruiser", f)
	assert_eq(Territory.cruiser_of("belt"), "belt_cruiser")
	assert_eq(Territory.cruiser_of("lava_moon"), "belt_cruiser")
	assert_eq(Territory.cruiser_of("moon"), "", "the moon answers to the story's cruiser, as home does")


func test_on_the_remnant_side_clearing_the_barracks_hands_it_to_the_remnant() -> void:
	WorldState.new_game(WorldState.STORY)
	WorldState.set_flag("cruiser_taken")
	WorldState.set_flag("dark_offered")
	WorldState.set_flag("dark_pact")
	assert_eq(Territory.owner(Territory.BARRACKS), Territory.LOCALS, "the locals hold the barracks")
	assert_eq(RemnantCruiser.home_holder(), Territory.REMNANT, "the cruiser is still the Remnant's")
	for post in Territory.barracks_posts():
		Territory.barracks_guard_died(str(post))
	assert_eq(Territory.owner(Territory.BARRACKS), Territory.REMNANT, "cleared for the Remnant")
	assert_eq(RemnantCruiser.home_holder(), Territory.REMNANT)


func test_an_older_save_keeps_what_the_locals_held() -> void:
	var d := WorldState.to_save()
	d.control = { NEAR: { "owner": Territory.LOCALS, "hold": 300.0 } }
	d.flags = { "cruiser_taken": true, "remnant_fleet_beaten": true }
	WorldState.reset()
	WorldState.from_save(JSON.parse_string(JSON.stringify(d)))
	assert_eq(Territory.owner(NEAR), Territory.LOCALS, "an outpost the locals held stays theirs")
	assert_eq(Territory.owner(Territory.BARRACKS), Territory.LOCALS, "and the barracks the fleet's defeat gave them")
	var fresh := WorldState.to_save()
	WorldState.reset()
	WorldState.from_save(JSON.parse_string(JSON.stringify(fresh)))
	assert_eq(Territory.owner(Territory.BARRACKS), Territory.LOCALS, "still theirs after the next save")


func test_a_new_game_s_barracks_are_not_handed_over_by_an_old_save_rule() -> void:
	WorldState.set_flag("cruiser_taken")
	WorldState.set_flag("remnant_fleet_beaten")
	var d := WorldState.to_save()
	WorldState.reset()
	WorldState.from_save(JSON.parse_string(JSON.stringify(d)))
	assert_eq(Territory.owner(Territory.BARRACKS), Territory.REMNANT, "a new save still has to clear them")


func test_the_map_says_what_a_locked_place_waits_on() -> void:
	assert_ne(Territory.waits_on(NEAR), "", "a home outpost waits on the barracks")
	assert_ne(Territory.waits_on(Territory.BARRACKS), "", "the barracks wait on the cruiser")
	WorldState.set_flag("cruiser_taken")
	assert_eq(Territory.waits_on(Territory.BARRACKS), "", "open once the cruiser is down")
	_clear_barracks(Territory.HOME)
	assert_eq(Territory.waits_on(NEAR), "")
