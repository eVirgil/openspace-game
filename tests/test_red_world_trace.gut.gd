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
