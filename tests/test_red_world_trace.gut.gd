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


## Issue #1103: street events.
func test_a_walker_walks_up_with_a_grudge() -> void:
	assert_eq(t.get("STREET_NODE"), "true", "Heights made the street events")
	assert_gte(_n("STREET_NEAR"), 2.0, "walkers near enough for one")
	assert_eq(t.get("STREET_NONE_IN_GAP"), "true", "none before the first gap is up")
	assert_eq(t.get("STREET_NONE_RIDING"), "true", "none while you ride")
	assert_eq(t.get("STREET_NONE_FLYING"), "true", "or fly")
	assert_eq(t.get("STREET_CAST"), "true", "one of the walkers already there is cast")
	assert_eq(t.get("STREET_CAST_LEFT_STROLL"), "true", "they leave their stroll")
	assert_eq(t.get("STREET_TALK_OPEN"), "true", "they walk up and the talk opens, no [E]")
	assert_lt(_n("STREET_TALK_M"), 3.0, "face to face")
	assert_eq(t.get("STREET_REASON"), "true", "a reason, from data")


func test_paying_ends_it_and_pushing_back_starts_one_fight() -> void:
	assert_eq(t.get("STREET_PAID"), "true", "pay takes pay_cr (40 of 100)")
	assert_eq(t.get("STREET_ENDED"), "true", "and ends it")
	assert_eq(t.get("STREET_BACK_TO_STROLL"), "true", "they go back to their stroll")
	assert_eq(t.get("STREET_NONE_AFTER_IN_GAP"), "true", "nothing again inside gap_s")
	assert_eq(t.get("STREET_PUSH_OPEN"), "true")
	assert_eq(t.get("STREET_PUSHED"), "true")
	assert_eq(_n("STREET_HOSTILE"), 1.0, "exactly one hostile")
	assert_eq(t.get("STREET_HOSTILE_IS_CAST"), "true", "and it is the one you pushed")
	assert_eq(t.get("STREET_FOLK_CALM"), "true", "the street does not join in")
	assert_eq(t.get("STREET_ENDED_LOG"), "grudge/pay,grudge/push")
	assert_eq(t.get("STREET_WALKED_OFF"), "true", "walking off mid-talk is pushing back")


## Issue #1104: the thief.
func test_a_thief_runs_the_streets() -> void:
	assert_eq(t.get("THIEF_RUNNING"), "true", "the victim walks up and the thief runs")
	assert_eq(t.get("THIEF_CAST"), "true", "victim and thief are two walkers already there")
	assert_gt(_n("THIEF_CORNERS"), 10.0, "the streets as a graph")
	assert_eq(t.get("THIEF_POINTER"), "true", "the waypoint is on them")
	assert_eq(t.get("THIEF_ON_MINIMAP"), "true", "an enemy (red dot) on the minimap while they run")
	assert_gt(_n("THIEF_RAN_M"), 15.0, "they run")
	assert_gt(_n("THIEF_TRAIL"), 5.0)
	assert_eq(_n("THIEF_OFF_STREET"), 0.0, "never off the street plan")


func test_hit_them_and_bring_it_back() -> void:
	assert_eq(t.get("THIEF_GAVE_UP"), "true", "hit, they give up")
	assert_eq(_n("THIEF_DROPS"), 1.0, "the goods drop once")
	assert_eq(t.get("THIEF_OFF_MINIMAP_AFTER"), "true", "no longer an enemy once they give up")
	assert_eq(t.get("THIEF_BACK_AMONG_LOCALS"), "true", "a thief who gave up is a local again")
	assert_eq(t.get("THIEF_PICKED_UP"), "true")
	assert_eq(t.get("THIEF_CARD"), "true", "back at the victim, the card")
	assert_eq(t.get("THIEF_GIVEN"), "true")
	assert_eq(_n("THIEF_REWARD_CR"), 40.0, "the reward (the goods themselves gone back)")
	assert_eq(_n("THIEF_STANDING_UP"), 2.0)
	assert_eq(t.get("THIEF_GOODS_GONE"), "true")


func test_keep_it_or_let_them_go() -> void:
	assert_eq(t.get("THIEF_KEEP_RUNNING"), "true")
	assert_eq(t.get("THIEF_KEPT"), "true", "walking off with it is keeping it")
	assert_eq(_n("THIEF_STANDING_DOWN"), -3.0)
	assert_gt(_n("THIEF_SHUT_S"), 500.0, "the market will not deal with you for a while")
	assert_eq(t.get("THIEF_STALL_SHUT"), "true")
	assert_eq(t.get("THIEF_AWAY_RUNNING"), "true")
	assert_eq(t.get("THIEF_GOT_AWAY"), "true", "past got_away_m they are gone")
	assert_eq(t.get("THIEF_ENDED"), "true")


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


## Issue #1105: the stolen speeder.
func test_a_stolen_speeder_in_the_traffic() -> void:
	assert_eq(t.get("STOLEN_RUNNING"), "true", "the owner walks up and it is on the road")
	assert_eq(t.get("STOLEN_MARKED"), "true", "one car wears its model and paint, quicker")
	assert_eq(t.get("STOLEN_SLOT_EMPTY"), "true", "gone from outside their door")
	assert_eq(t.get("STOLEN_POINTER"), "true", "the waypoint")
	assert_eq(t.get("STOLEN_DRAWN"), "true")
	assert_eq(t.get("STOLEN_LOOK"), "true")
	assert_eq(t.get("STOLEN_ON_MAP"), "true", "an enemy speeder on the map and minimap")
	assert_eq(t.get("STOLEN_POINTER_ON_IT"), "true", "the waypoint is on it")


func test_take_it_back_and_ride_it_home() -> void:
	assert_eq(t.get("STOLEN_SEEN_FROM_SPEEDER"), "true", "[E] from your own speeder alongside")
	assert_eq(t.get("STOLEN_HOP"), "true")
	assert_eq(t.get("STOLEN_RIDING"), "true")
	assert_eq(t.get("STOLEN_RIDING_LOOK"), "true", "that model and paint")
	assert_eq(t.get("STOLEN_THIEF_THROWN"), "true", "the thief is on the deck")
	assert_eq(t.get("STOLEN_NOT_A_THEFT"), "true", "taking it back is not stealing it")
	assert_eq(t.get("STOLEN_POINTER_HOME"), "true", "the waypoint goes to the owner's door")
	assert_eq(t.get("STOLEN_BACK"), "true", "ridden to the door")
	assert_eq(_n("STOLEN_REWARD_CR"), 120.0)
	assert_eq(_n("STOLEN_STANDING_UP"), 3.0)
	assert_eq(t.get("STOLEN_PARKED_AGAIN"), "true", "it stands in its slot again")
	assert_eq(t.get("STOLEN_ENDED"), "true")


func test_wreck_it_or_let_it_go() -> void:
	assert_eq(t.get("STOLEN_WRECKED"), "true", "shot to bits: unpaid")
	assert_eq(t.get("STOLEN_GOT_AWAY"), "true", "left alone, off the road at the limit")
	assert_eq(t.get("STOLEN_CAR_LOOK_BACK"), "true", "the car is its own again")
