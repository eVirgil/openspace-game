extends GutTest
## The plasma welder fixes a wrecked ship, but a ship is a bigger job: its
## WeldSpot is held for Welder.ship_weld_s, longer than the weld_s a speeder or a
## droid takes. PlayerWelder reads the time off the spot (WeldSpot.hold_s).


class FakeDemo extends Node3D:
	var _player: Node3D
	var player_kit = null
	var gear = null


var demo: FakeDemo
var welder: PlayerWelder
var welded := 0


func before_each() -> void:
	WorldState.reset()
	WorldState.inventory.add(Welder.ITEM)
	Welder.hold_override = 1
	welded = 0
	demo = FakeDemo.new()
	add_child_autofree(demo)
	demo._player = Node3D.new()
	demo.add_child(demo._player)
	welder = PlayerWelder.new()
	welder.setup(demo)
	welder.set_physics_process(false)
	demo.add_child(welder)


func after_each() -> void:
	Welder.hold_override = -1


func _spot(seconds := -1.0) -> WeldSpot:
	var s := WeldSpot.make(func(): return welded == 0, func(): return "it", func(): welded += 1)
	s.weld_s = seconds
	demo.add_child(s)
	s.position = Vector3(1, 0, 0)
	return s


## Ticks `secs` of holding E; true if a weld finished on the way.
func _hold(secs: float) -> bool:
	var dt := 0.05
	var t := 0.0
	var done := false
	while t < secs - 0.0001:
		if welder.tick(dt) == "welded":
			done = true
		t += dt
	return done


func test_a_ship_takes_longer_than_anything_else() -> void:
	assert_gt(Welder.ship_weld_s(), Welder.weld_s(), "ship welds are the longer job")
	assert_eq(Welder.ship_weld_s(), 6.0, "plasma_welder.json ship_weld_s")


func test_a_plain_spot_welds_in_weld_s() -> void:
	var s := _spot()
	assert_eq(s.hold_s(), Welder.weld_s())
	assert_true(_hold(Welder.weld_s() + 0.1), "welded after weld_s")
	assert_eq(welded, 1)


func test_a_ship_spot_is_not_done_at_weld_s() -> void:
	var s := _spot(Welder.ship_weld_s())
	assert_eq(s.hold_s(), Welder.ship_weld_s())
	assert_false(_hold(Welder.weld_s() + 0.1), "still welding when a speeder would be done")
	assert_eq(welded, 0)
	assert_true(_hold(Welder.ship_weld_s() - Welder.weld_s()), "done once ship_weld_s is held")
	assert_eq(welded, 1)


func test_the_prompt_says_the_ship_time() -> void:
	_spot(Welder.ship_weld_s())
	Welder.hold_override = 0
	welder.tick(0.05)
	assert_string_contains(welder.prompt_text(), "(6 s)")


func test_the_pit_pad_ship_spot_uses_ship_weld_s() -> void:
	var src := FileAccess.get_file_as_string("res://src/systems/flight/ship_pilot.gd")
	assert_string_contains(src, "spot.weld_s = Welder.ship_weld_s()")
