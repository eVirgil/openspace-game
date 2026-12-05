extends GutTest
## Issue #877: the mountain towns, from the headless trace
## (scenes/mountain_towns_trace.gd, real physics, the real town scene on the red
## world): all seven places stand on their peaks with their folk and their
## stalls, the glass lift carries you from the sand to the top and you can walk
## off its bridge into the town, the road up Highfold's peak is ground and a
## clear way the whole climb, a speeder rides every village's front ramp from
## the valley road to its gate, the town costs no more frame than the street, and
## the Red Heights' city stands on its centre rocks (docs/planets/red_heights).

const Reader := preload("res://tests/trace_reader.gd")
var t: Dictionary


func before_all() -> void:
	t = Reader.read("res://test_results/mountain_towns_trace.txt")


func _n(k: String) -> float:
	return float(t.get(k, "-1"))


func test_trace_exists() -> void:
	assert_false(t.is_empty(), "run scenes/mountain_towns_trace.gd first (test_all.sh does)")


func test_every_place_stands_with_its_folk() -> void:
	assert_eq(t.get("PLACE"), "port_red")
	assert_eq(_n("PLACES"), 7.0, "three towns and four ledge hamlets")
	assert_eq(_n("PLACES_BUILT"), 7.0)
	assert_gt(_n("PEOPLE"), 40.0, "people up there")
	assert_eq(_n("FOLKS"), 7.0, "each place's own director")
	assert_gt(_n("FOLKS_WALKERS"), 10.0, "residents walk their strolls")
	assert_gte(_n("VENDORS"), 10.0, "a keeper at every stall and a barkeep at each cantina")
	assert_eq(_n("VENDORS_GIVEN"), _n("VENDORS"), "and they trade")


func test_the_lift_goes_from_the_sand_to_the_top() -> void:
	assert_eq(_n("LIFTS"), 6.0, "the Pilgrims' Rest, Sootwell and the four ledge hamlets")
	assert_gt(_n("LIFT_CLIMB_M"), 80.0, "up a city rock: a real climb")
	assert_eq(t.get("LIFT_AT_TOP"), "true")
	assert_eq(_n("LIFT_RIDES"), 1.0, "with the player on it")
	assert_lt(absf(_n("LIFT_PLAYER_DY")), 0.3, "standing on its car at the top")
	assert_eq(t.get("LIFT_ON_FLOOR"), "true")
	assert_lt(_n("LIFT_SECONDS"), 25.0)


func test_off_the_bridge_and_in_at_the_gate() -> void:
	assert_eq(t.get("TOP_BRIDGE_ON_FLOOR"), "true")
	assert_lt(absf(_n("TOP_BRIDGE_DY")), 0.3, "the bridge is level with the top")
	assert_eq(t.get("TOP_GATE_ON_FLOOR"), "true")
	assert_lt(absf(_n("TOP_GATE_HEIGHT")), 0.3, "the town's floor is the ship's ground too")


func test_the_road_up_is_ground_and_clear_the_whole_way() -> void:
	assert_gt(_n("ROAD_POINTS"), 100.0)
	assert_gt(_n("ROAD_CLIMB_M"), 80.0)
	assert_gt(_n("ROAD_LEN_M"), 600.0, "a long climb up its switchbacks")
	assert_eq(_n("ROAD_BAD_GROUND"), 0.0, "a speeder's ground the whole way")
	assert_eq(_n("ROAD_BLOCKED"), 0.0, "nothing in a speeder's way")
	assert_eq(_n("ROAD_BAD_COLLIDER"), 0.0, "and something to walk on")
	assert_lt(_n("ROAD_END_TO_GATE_M"), 6.0, "it runs into the town's gate")
	assert_lt(absf(_n("ROAD_START_SAND_DY")), 0.3, "it starts on the sand")


func test_every_front_ramp_is_ground_and_a_speeder_rides_it_up() -> void:
	# The Red Heights, phase 6: Highfold's and the four hamlets' switchbacks.
	assert_eq(_n("FRONTS"), 5.0)
	assert_gt(_n("FRONT_LEGS"), 20.0)
	assert_lt(_n("FRONT_STEEPEST"), 0.151, "never steeper than the grade")
	assert_eq(_n("FRONT_BAD_GROUND"), 0.0, "a speeder's ground from the landing to the top")
	assert_eq(_n("FRONT_BLOCKED"), 0.0, "no pier, kerb or rock in the way")
	assert_eq(_n("FRONT_BAD_COLLIDER"), 0.0, "and something to walk on")
	assert_lt(_n("FRONT_END_TO_GATE_M"), 10.0, "each lands at its town's gate (beside the lift's bridge)")
	assert_eq(_n("FRONT_RIDES_DONE"), 5.0, "a speeder gets up every one from the valley road")
	assert_eq(_n("FRONT_RIDE_HP_LOST"), 0.0, "without a scratch")
	assert_eq(_n("FRONT_RIDE_STUCK"), 0.0, "and never held up against a kerb")
	assert_lt(_n("FRONT_RIDE_OFF_M"), 3.3, "inside the kerbs up every leg")
	assert_lt(_n("FRONT_RIDE_BEND_OFF_M"), 9.0, "and on the landing round every hairpin")
	assert_lt(_n("FRONT_RIDE_LONGEST_S"), 180.0)


func test_the_town_costs_no_more_than_the_street() -> void:
	assert_lt(_n("FRAME_TOWN_MS"), maxf(_n("FRAME_STREET_MS") * 1.5, 25.0))
	assert_lt(_n("FRAME_TOWN_MS"), 50.0, "the frame budget")


func test_the_city_stands_on_its_centre_rocks() -> void:
	assert_eq(t.get("HEIGHTS"), "true", "the red world has its Heights")
	assert_eq(_n("HEIGHTS_CENTRES"), 4.0, "the Crown, the foundry, the old town and Lantern")
	assert_gt(_n("HEIGHTS_BOXES"), 3000.0, "every block, tower section and shack is the ship's ground")
	assert_gt(_n("HEIGHTS_SHACKS"), 2000.0, "a shanty belt round each centre's foot")
	assert_eq(_n("HEIGHTS_WEDGES"), 24.0, "six wedges a centre")
	assert_gt(_n("HEIGHTS_SHAPES"), 700.0)
	assert_lte(_n("HEIGHTS_WORST_BODY"), 48.0, "colliders in small bodies (render rules)")


func test_a_city_roof_is_ground_and_the_lift_s_side_is_open() -> void:
	assert_eq(t.get("HEIGHTS_ROOF_FOUND"), "true")
	assert_lt(absf(_n("HEIGHTS_ROOF_GROUND_DY")), 0.3, "the ship's ground knows the roof")
	assert_eq(t.get("HEIGHTS_ROOF_ON_FLOOR"), "true", "and it is solid underfoot")
	assert_lt(absf(_n("HEIGHTS_ROOF_PLAYER_DY")), 0.3)
	assert_eq(_n("HEIGHTS_GATE_BLOCKED"), 0.0, "nothing of the city in the lift's shaft or over its bridge")
	assert_lt(_n("FRAME_HEIGHTS_MS"), maxf(_n("FRAME_STREET_MS") * 1.5, 25.0))


func test_the_port_s_road_runs_down_the_crown() -> void:
	assert_eq(t.get("CROWN_WAY"), "true", "the Crown has the port's road down")
	assert_gt(_n("CROWN_WAY_POINTS"), 300.0)
	assert_gt(_n("CROWN_WAY_DROP_M"), 75.0, "from the port's ground to the valley floor")
	assert_gt(_n("CROWN_FOOT_UNDER_PORT_M"), 75.0)
	assert_eq(_n("CROWN_WAY_BAD_GROUND"), 0.0, "a speeder's ground the whole way")
	assert_eq(_n("CROWN_WAY_BLOCKED"), 0.0, "nothing of the city in a speeder's way")
	assert_eq(_n("CROWN_WAY_BAD_COLLIDER"), 0.0, "and something to walk on")
	assert_lte(_n("CROWN_WAY_WORST_BODY"), 48.0, "its colliders in small bodies (render rules)")


## The Red Heights' skyway: a level loop a speeder rides, with merge ramps.
func test_the_skyway_is_a_speeder_s_ground_with_merge_ramps() -> void:
	assert_eq(t.get("SKYWAY"), "true", "the red world has its skyway")
	assert_gt(_n("SKYWAY_KM"), 2.5, "a loop round the Crown and north between the centres")
	assert_gt(_n("SKYWAY_POINTS"), 1000.0)
	assert_gt(_n("SKYWAY_OVER_GROUND_M"), 50.0, "high over the valley floor")
	assert_eq(_n("SKYWAY_BAD_GROUND"), 0.0, "the deck is a speeder's ground the whole way round")
	assert_lt(_n("SKYWAY_WORST_DH"), 0.1, "and level: no step between its pieces")
	assert_eq(_n("SKYWAY_BLOCKED"), 0.0, "nothing of the city, no pier and no peak in the deck")
	assert_eq(_n("SKYWAY_BAD_COLLIDER"), 0.0, "and something to walk on")
	assert_eq(_n("SKYWAY_RAMPS"), 3.0, "the West, East and Market ramps")
	assert_gt(_n("SKYWAY_RAMP_POINTS"), 600.0)
	assert_eq(_n("SKYWAY_RAMP_BAD_GROUND"), 0.0, "a ramp is ground from its lane to its foot")
	assert_eq(_n("SKYWAY_RAMP_BLOCKED"), 0.0, "with nothing in a speeder's way")
	assert_eq(_n("SKYWAY_RAMP_BAD_COLLIDER"), 0.0)
	assert_lte(_n("SKYWAY_WORST_BODY"), 48.0, "its colliders in small bodies (render rules)")
	assert_lt(_n("SKYWAY_MESHES"), 7.0, "a mesh a material (render rules)")
	assert_eq(_n("SKYWAY_LIGHTS"), 0.0, "its strips are glows, never lights")


func test_the_port_s_road_slips_onto_the_skyway() -> void:
	assert_eq(t.get("SKYWAY_SLIP"), "true", "the road down joins the deck where it passes its height")
	assert_lt(_n("SKYWAY_SLIP_WORST_STEP_M"), 0.3, "no step from the road across to the deck")
	assert_eq(_n("SKYWAY_SLIP_BLOCKED"), 0.0, "and no kerb or lamp in the gap")


func test_a_speeder_rides_up_a_ramp_round_the_loop_and_down_another() -> void:
	assert_ne(t.get("SKYWAY_DRIVE_DOWN", ""), "", "a ramp leaves the way the loop is ridden")
	assert_gt(_n("SKYWAY_DRIVE_KM"), 4.0, "two ramps and the whole loop")
	assert_eq(t.get("SKYWAY_DRIVE_DONE"), "true", "it gets to the foot of the second ramp")
	assert_eq(t.get("SKYWAY_DRIVE_ALIVE"), "true")
	assert_eq(_n("SKYWAY_DRIVE_HP_LOST"), 0.0, "without a scratch")
	assert_lt(_n("SKYWAY_DRIVE_DECK_OFF_M"), 4.0, "it holds the deck's middle")
	assert_lt(_n("SKYWAY_DRIVE_RAMP_OFF_M"), 3.5, "and a ramp's lane")
	assert_lt(_n("SKYWAY_DRIVE_UNDER_M"), 1.0, "and never drops off the road")
