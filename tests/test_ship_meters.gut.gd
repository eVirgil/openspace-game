extends GutTest
## The ship's meters (chase HUD and cockpit dash) wear the footer's ticked bars:
## hull green, shield blue, boost yellow, hull and shield red when nearly gone.


func test_colours_follow_the_footers() -> void:
	var c: Dictionary = VitalBars.cfg().get("colors", {})
	assert_eq(FlightSimHud.meter_color("hull", 1.0), Color(str(c.hp)), "hull is green")
	assert_eq(FlightSimHud.meter_color("shield", 1.0), Color(str(c.sta)), "shield is blue")
	assert_eq(FlightSimHud.meter_color("boost", 1.0), Color(str(c.fuel)), "boost is yellow")


func test_low_hull_and_shield_turn_red_but_boost_stays_yellow() -> void:
	var low := Color(str(VitalBars.cfg().get("colors", {}).low))
	assert_eq(FlightSimHud.meter_color("hull", 0.1), low)
	assert_eq(FlightSimHud.meter_color("shield", 0.1), low)
	assert_ne(FlightSimHud.meter_color("boost", 0.0), low, "an empty boost is not an alarm")


func test_lit_ticks() -> void:
	assert_eq(FlightSimHud.lit_ticks(0.0, 24), 0)
	assert_eq(FlightSimHud.lit_ticks(0.01, 24), 1, "anything above nothing keeps one")
	assert_eq(FlightSimHud.lit_ticks(0.5, 24), 12)
	assert_eq(FlightSimHud.lit_ticks(1.0, 24), 24)
	assert_eq(FlightSimHud.lit_ticks(3.0, 24), 24, "clamped")
