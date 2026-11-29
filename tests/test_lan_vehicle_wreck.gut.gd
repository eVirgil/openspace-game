extends GutTest
## Issue #916: another LAN player's ship shot down (or crashed, or blown up parked)
## or their ridden speeder blowing up shows in your game: their game says so
## (NetLink.vehicle_wrecked) and yours plays the explosion where you see its copy,
## then drops the copy at once; their late position packets for it are not heard
## for wreck_quiet_s. Only the vehicle the others see of yours is sent. The network
## itself is scripts/test_lan.sh's (scenes/lan_trace.gd: the walker's ship is shot
## down and the host's game blows up its copy); here NetLink's own halves are called.

const NetLinkScript := preload("res://src/systems/net/net_link.gd")
const RemoteShip := preload("res://src/systems/net/remote_ship.gd")

const PAL := 7

var link: Node
var place: Node3D


func before_each() -> void:
	place = Node3D.new()
	add_child_autofree(place)
	link = NetLinkScript.new()
	link.with_bodies = false
	add_child_autofree(link)
	link.set_physics_process(false)
	link.roster[PAL] = { "name": "Pal", "outfit": {} }


func _here() -> String:
	return GameFlow.current_planet_id()


func _ship(at: Vector3) -> Node3D:
	var rs = RemoteShip.new()
	rs.setup(PAL, "Pal", "")
	place.add_child(rs)
	rs.hear("", at, Quaternion.IDENTITY, true)
	link.ship_bodies[PAL] = rs
	link.ships[PAL] = { "planet": _here(), "look": "", "pos": at, "rot": Quaternion.IDENTITY, "t": 0.0 }
	return rs


func _explosions() -> Array:
	return place.get_children().filter(func(c): return c.name.begins_with("Explosion"))


func test_a_friends_ship_shot_down_blows_up_where_you_see_it_and_goes() -> void:
	var rs := _ship(Vector3(4, 30, -12))
	assert_true(link.wrecked(PAL, "ship", _here()), "its copy was in sight: an explosion")
	assert_eq(link.wrecks_shown, 1, "one explosion")
	var booms := _explosions()
	assert_eq(booms.size(), 1, "the explosion is in the town, where the copy stood")
	assert_almost_eq((booms[0] as Node3D).global_position, Vector3(4, 30, -12), Vector3.ONE * 0.01,
		"at the ship's last spot")
	assert_false(link.ship_bodies.has(PAL), "the copy is dropped at once")
	assert_false(link.ships.has(PAL), "and its last packet with it")
	assert_true(rs.is_queued_for_deletion(), "the copy goes")


func test_a_late_packet_does_not_bring_the_wreck_back() -> void:
	_ship(Vector3(0, 20, 0))
	link.wrecked(PAL, "ship", _here())
	assert_true(link._quiet("ship", PAL), "their packets sent before it blew up are not heard")
	assert_false(link._quiet("speeder", PAL), "only for what blew up")
	link._wreck_quiet["ship:%d" % PAL] = 0.0
	assert_false(link._quiet("ship", PAL), "after wreck_quiet_s they are heard again (the ship towed home)")


func test_a_friends_speeder_blows_up_here_too() -> void:
	var sp := Node3D.new()                     # stands in for their RemoteSpeeder
	place.add_child(sp)
	sp.global_position = Vector3(10, 2, 3)
	link.ride_bodies[PAL] = sp
	link.rides[PAL] = { "planet": _here(), "pos": sp.global_position, "rot": Quaternion.IDENTITY, "look": "k", "t": 0.0 }
	assert_true(link.wrecked(PAL, "speeder", _here()))
	var booms := _explosions()
	assert_eq(booms.size(), 1)
	var lift := NetSession.n("wreck_lift_speeder", 0.6)
	assert_almost_eq((booms[0] as Node3D).global_position, Vector3(10, 2 + lift, 3), Vector3.ONE * 0.01,
		"a little up off its middle, as its own burst")
	assert_false(link.ride_bodies.has(PAL), "the copy goes")
	assert_false(link.rides.has(PAL))


func test_nothing_to_see_no_explosion() -> void:
	_ship(Vector3(0, 20, 0))
	assert_false(link.wrecked(PAL, "ship", "some_other_planet"), "blew up on another planet: nothing here")
	assert_eq(link.wrecks_shown, 0)
	assert_eq(_explosions().size(), 0)
	assert_false(link.ship_bodies.has(PAL), "a stale copy still goes")
	assert_false(link.wrecked(PAL, "speeder", _here()), "no copy of their speeder here: no explosion")
	assert_false(link.wrecked(99, "ship", _here()), "nobody on the roster: nothing")
	assert_eq(_explosions().size(), 0)


func test_only_the_vehicle_the_others_see_is_sent() -> void:
	var shown := Node3D.new()
	var other := Node3D.new()
	add_child_autofree(shown)
	add_child_autofree(other)
	link._ship_sent = shown.get_instance_id()
	link.ship_wrecked(other)
	assert_eq(link._ship_sent, shown.get_instance_id(), "a ship of yours they do not see: nothing to tell")
	link.ship_wrecked(shown)
	assert_eq(link._ship_sent, 0, "the one in your last ship packet: told once")
	link._ride_sent = shown.get_instance_id()
	link.ride_wrecked(other)
	assert_eq(link._ride_sent, shown.get_instance_id())
	link.ride_wrecked(shown)
	assert_eq(link._ride_sent, 0)


func test_wreck_numbers_are_data() -> void:
	for k in ["wreck_boom_ship", "wreck_boom_speeder", "wreck_lift_speeder", "wreck_quiet_s"]:
		assert_true(NetSession.cfg().has(k), "lan.json has %s" % k)
