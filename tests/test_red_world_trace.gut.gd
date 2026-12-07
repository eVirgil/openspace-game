extends GutTest
## Issue #875: the red desert world, from the headless trace
## (scenes/red_world_trace.gd, real physics, the real town scene): it loads in
## the red system, its town is valid, tall and full of red locals, its five
## Remnant outposts and its own people stand, a skirmish waits on the way up,
## and the mountain pocket costs no more frame than the street.

const Reader := preload("res://tests/trace_reader.gd")
var t: Dictionary


func before_all() -> void:
	t = Reader.read("res://test_results/red_world_trace.txt")


func _n(k: String) -> float:
	return float(t.get(k, "-1"))


func test_trace_exists() -> void:
	assert_false(t.is_empty(), "run scenes/red_world_trace.gd first (test_all.sh does)")


func test_it_loads_in_the_red_system() -> void:
	assert_eq(t.get("PLACE"), "port_red")
	assert_eq(t.get("SYSTEM"), "red_reach")
	assert_eq(t.get("TYPE"), "red_desert")
	assert_eq(_n("BALL_R"), 4000.0, "80% of the home world")
	assert_eq(t.get("PLAYER_ON_GROUND"), "true")


func test_a_tall_town_of_red_locals() -> void:
	assert_eq(_n("TOWN_ERRORS"), 0.0, "the generated town validates")
	assert_gt(_n("TOWN_BOXES"), 150.0, "a big city")
	assert_gte(_n("TOWN_TOWERS"), 20.0, "towers over the street")
	assert_gt(_n("TOWN_RED_LOCALS"), 10.0, "its people are the red folk")


func test_five_outposts_and_their_guards() -> void:
	assert_eq(_n("OUTPOSTS_BUILT"), 5.0)
	assert_gte(_n("OUTPOSTS_GUARDS"), 10.0)
	for id in ["spur", "gorge", "dunes", "flats", "far"]:
		assert_string_contains(str(t.get("OUTPOSTS_IDS")), "remnant_outpost_red_" + id)


func test_its_own_people() -> void:
	assert_gte(_n("NATIVES_PACKS"), 2.0)
	assert_string_ends_with(str(t.get("NATIVES_LABEL")), " folk", "named for this world by the name engine")


func test_a_skirmish_on_the_way_up() -> void:
	assert_eq(t.get("ENCOUNTER"), "orbital_skirmish")


func test_mountain_country_without_the_frame_cost() -> void:
	assert_between(_n("MOUNTAINS"), 180.0, 260.0, "the Red Heights: 185 packed peaks and the pockets")
	assert_eq(_n("TUNNEL_RANGES"), 3.0, "the race country's; the roads thread the valleys")
	assert_gte(_n("POCKET_PEAKS"), 4.0, "the trace stood in a real pocket")
	assert_lt(_n("FRAME_STREET_MS"), 50.0, "the frame budget in the street")
	assert_lt(_n("FRAME_POCKET_MS"), 50.0, "and among the peaks")


## City life on the Crown's quarter: people walking its streets, speeders of
## every kind parked on them, markets, speeder sellers and tuners on its squares.
func test_the_crown_s_streets_are_lived_in() -> void:
	assert_eq(t.get("LIFE_NODE"), "true", "the quarter has its life")
	assert_gt(_n("LIFE_WALKER_SLOTS"), 120.0)
	assert_gt(_n("LIFE_PARKED_SLOTS"), 25.0)
	assert_gte(_n("LIFE_WALKERS"), 6.0, "people on the streets round you")
	assert_lte(_n("LIFE_WALKERS"), _n("LIFE_WALKERS_MAX"), "never more than its budget")
	assert_gte(_n("LIFE_WALKERS_MOVED"), _n("LIFE_WALKERS_KEPT") * 0.7, "and they walk")
	assert_lte(_n("LIFE_WALKERS_STUCK"), 6.0, "without getting stuck on the homes")
	assert_eq(_n("LIFE_WALKERS_OFF_FLOOR"), 0.0, "on the paving")
	assert_gte(_n("LIFE_PARKED"), 6.0, "speeders parked along the streets")
	assert_gte(_n("LIFE_PARKED_KINDS"), 3.0, "of different models and paints")
	assert_eq(_n("LIFE_PARKED_TICKING"), 0.0, "scenery: not ticked")
	assert_eq(_n("LIFE_PARKED_RIDEABLE"), 0.0)
	assert_eq(_n("LIFE_PARKED_OFF_FLOOR"), 0.0, "hovering over the paving")
	assert_gte(_n("LIFE_SQUARES"), 4.0, "the squares near you are built")
	assert_gte(_n("LIFE_SQUARE_PEOPLE"), 8.0, "keepers and patrons")
	assert_gte(_n("LIFE_VENDORS"), 3.0, "stalls that trade")
	assert_eq(_n("LIFE_VENDORS_GIVEN"), _n("LIFE_VENDORS"), "through the port's GearController")
	assert_eq(_n("LIFE_VENDORS_OPEN"), _n("LIFE_VENDORS"), "open while their keepers stand")
	assert_gte(_n("LIFE_STALLS"), 2.0, "speeder stalls")
	assert_eq(_n("LIFE_STALLS_WATCHED"), _n("LIFE_STALLS"), "drawn by distance with the race crews'")
	assert_eq(t.get("LIFE_FOLK"), "true", "one Townsfolk of their own runs the walkers")
	assert_eq(_n("LIFE_WALKERS_AFTER_LEAVING"), 0.0, "let go when you leave")
	assert_gt(_n("LIFE_FREES"), 5.0)
	assert_gt(_n("LIFE_PEOPLE_ASLEEP"), 3.0, "the squares' people sleep far off")
	assert_lt(_n("FRAME_LIFE_MS"), 50.0, "inside the frame budget")
	assert_lt(_n("FRAME_LIFE_BUILD_MS"), 60.0, "no hitch while it is built (a thing a tick)")


## Traffic on the skyway: speeders that drive the deck and the ramps for ever.
func test_the_skyway_carries_traffic() -> void:
	assert_eq(t.get("TRAFFIC_NODE"), "true", "the skyway has its traffic")
	assert_eq(_n("TRAFFIC_TRACKS"), 4.0, "two rings and two shuttles")
	assert_gt(_n("TRAFFIC_CARS"), 20.0)
	assert_gt(_n("TRAFFIC_POINTS"), 5000.0)
	assert_eq(_n("TRAFFIC_OFF_GROUND"), 0.0, "every line lies on the deck, a ramp or the ground at its foot")
	assert_eq(_n("TRAFFIC_BLOCKED"), 0.0, "and through nothing")
	assert_gte(_n("TRAFFIC_SPEEDERS"), 5.0, "speeders on the road round you")
	assert_lte(_n("TRAFFIC_SPEEDERS"), _n("TRAFFIC_MAX"), "never more than its budget")
	assert_gte(_n("TRAFFIC_MOVED"), _n("TRAFFIC_KEPT") * 0.8, "and they drive")
	assert_eq(_n("TRAFFIC_OFF_HEIGHT"), 0.0, "hovering over the road")
	assert_eq(_n("TRAFFIC_TICKING"), 0.0, "carried, not ticked")
	assert_eq(_n("TRAFFIC_RIDEABLE"), 0.0)
	assert_gte(_n("TRAFFIC_LOOKS"), 3.0, "different models and paints")
	assert_gt(_n("TRAFFIC_CLOSEST_M"), 3.0, "never in one place")
	assert_gt(_n("TRAFFIC_PASSES"), 0.0, "they pass each other")
	assert_eq(_n("TRAFFIC_WRECKS"), 1.0, "shot to bits")
	assert_eq(t.get("TRAFFIC_WRECK_OFF_ROAD"), "true", "its car is off the road")
	assert_gt(_n("TRAFFIC_NEAREST_TO_YOU_M"), 2.2, "they go round you standing in the lane")
	assert_eq(_n("TRAFFIC_FORCED"), 0.0, "and nobody is waved through")
	assert_eq(_n("TRAFFIC_AFTER_LEAVING"), 0.0, "let go when you leave")
	assert_gt(_n("TRAFFIC_FREES"), 4.0)
	assert_lt(_n("FRAME_TRAFFIC_MS"), 50.0, "inside the frame budget")
	assert_lt(_n("FRAME_TRAFFIC_BUILD_MS"), 60.0, "no hitch while they are built (one a tick)")


func test_a_traffic_speeder_can_be_hijacked() -> void:
	# Issue #1101.
	assert_eq(t.get("HIJACK_NODE"), "true")
	assert_eq(t.get("HIJACK_SEEN"), "scenery", "[E] by a moving traffic speeder offers the hop")
	assert_eq(t.get("HIJACK_STARTED"), "true")
	assert_eq(t.get("HIJACK_RIDING"), "true", "you ride a speeder at the end of it")
	assert_eq(t.get("HIJACK_SAME_LOOK"), "true", "of that model and paint")
	assert_gt(_n("HIJACK_SPEED"), 1.0, "still moving")
	assert_eq(t.get("HIJACK_CAR_OFF_ROAD"), "true", "its car is off the road")
	assert_eq(_n("HIJACK_CARS_OUT"), 1.0, "one car fewer")
	assert_eq(t.get("HIJACK_DRIVER"), "true", "its driver is on the ground beside it")
	assert_string_starts_with(str(t.get("HIJACK_DRIVER_PROFILE")), "red_local_driver", "one of the red locals")
	assert_eq(t.get("HIJACK_STOLEN"), "true", "and the speeder is stolen")
	assert_ne(t.get("HIJACK_SECOND_WHILE_RIDING"), "scenery", "a second hop while riding is refused")


func test_a_parked_speeder_can_be_taken_and_its_owner_comes_out() -> void:
	assert_gt(_n("HIJACK_PARKED_NEAR"), 0.0)
	assert_eq(t.get("HIJACK_PARKED_STARTED"), "true")
	assert_eq(t.get("HIJACK_PARKED_RIDING"), "true")
	assert_eq(_n("HIJACK_PARKED_SLOT_GONE"), 1.0, "its slot stays empty")
	assert_eq(_n("HIJACK_OWNER_OUT"), 1.0, "its owner comes out")


func test_heat_a_seen_theft_brings_the_city_s_guards() -> void:
	# Issue #1102.
	assert_eq(t.get("HEAT_NODE"), "true")
	assert_eq(t.get("HEAT_UNSEEN"), "1/0/0", "stolen on the deck with nobody watching: no chase")
	assert_eq(t.get("HEAT_UNSEEN_HOT"), "false")
	assert_eq(t.get("HEAT_GARRISON"), "true")
	assert_eq(t.get("HEAT_SEEN"), "true", "stolen in front of a guard: seen")
	assert_eq(t.get("HEAT_HOT"), "true", "and hot")
	assert_eq(t.get("HEAT_ALARM"), "true", "the alarm is up")
	assert_eq(_n("HEAT_CHASES"), 1.0, "one chase")
	assert_gte(_n("HEAT_ESCAPES"), 1.0, "a kilometre off, they give up")
	assert_gte(_n("HEAT_SPOTS"), 1.0, "back past a guard on it: spotted")
	assert_eq(t.get("HEAT_ALARM_AGAIN"), "true")
	assert_eq(t.get("HEAT_COOLED"), "true", "a respray cools it")
	assert_eq(_n("HEAT_SPOTS_AFTER_RESPRAY"), 0.0, "and the same ride past the guard does nothing")
