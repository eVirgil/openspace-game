extends GutTest
## Issue #913: on the LAN host, a station's Remnant wake and stay awake for any
## player here, not only the host. A guest alone at a skimmer outpost on the ringed
## giant (the host's camera far off) wakes its deck in the host's game, and its
## troopers sleep by the nearest player, as the cruiser's crew and the outposts'
## guards do (NetSession.players_here, #912). The network itself is
## scripts/test_lan_world.sh's; here a fake NetLink holds the guest's body.

const TownDemo := preload("res://scenes/town_demo.gd")
const HOST := "ringed_giant"
const SKIMMER := "skimmer_east"


## What the host's town reads off NetLink each frame, and nothing sent.
class FakeLink extends Node:
	var bodies := {}
	var ship_bodies := {}
	var ride_bodies := {}
	var rides := {}
	var ships := {}
	var states := {}
	var roster := {}
	var my_id := 1


## A guest's body here (RemotePlayer's name, no more).
class Pal extends Node3D:
	var player_name := "Pal"


var _sphere_before: PlanetSphere
var _role := ""
var _link: Node


func before_each() -> void:
	WorldState.reset()
	_sphere_before = PlanetSphere.current
	_role = NetSession.role
	_link = NetSession.link


func after_each() -> void:
	NetSession.role = _role
	NetSession.link = _link
	PlanetSphere.current = _sphere_before
	GameFlow.reset()
	WorldState.reset()


func _host() -> Node:
	GameFlow.reset()
	GameFlow.resumed = true
	GameFlow.planet_id = HOST
	GameFlow.change_scene = func(_p: String) -> void: pass
	var t = TownDemo.new()
	t.use_look = false
	t.npc_brains = false
	add_child_autofree(t)
	return t


func _station(t, id: String):
	for i in 120:
		for s in t.stations:
			if str(s.id) == id:
				return s
		await wait_physics_frames(1)
	return null


## A guest (peer 7) standing at `at`, in the host's game.
func _guest(at: Vector3) -> Node3D:
	var link := FakeLink.new()
	add_child_autofree(link)
	var body := Pal.new()
	link.add_child(body)
	body.global_position = at
	link.bodies[7] = body
	link.roster[7] = { "name": "Pal" }
	NetSession.link = link
	NetSession.role = NetSession.HOST
	return body


## The host's camera, `m` metres straight up off the station: far past wake_within.
func _far_camera(s, m: float) -> Camera3D:
	var cam := Camera3D.new()
	add_child_autofree(cam)
	cam.global_position = s.frame.origin + s.frame.basis.y * m
	cam.make_current()
	return cam


func _built(s) -> void:
	for i in 300:
		await wait_physics_frames(1)
		if s.remnant.woke and s.remnant._queue.is_empty():
			break


func test_a_guest_alone_at_a_station_wakes_its_deck_in_the_hosts_game() -> void:
	var t = _host()
	var s = await _station(t, SKIMMER)
	assert_not_null(s, "the skimmer outpost is built")
	if s == null or s.remnant == null:
		return
	_far_camera(s, 5000.0)
	s.remnant.reset_people()
	await wait_physics_frames(5)
	assert_false(s.remnant.woke, "the host far off and no guest: the deck sleeps")
	assert_true(s.remnant.troopers.is_empty())
	var post: Dictionary = s.remnant.posts(s.hull)[0]
	var guest := _guest(s.to_world(post.at))
	await _built(s)
	assert_true(s.remnant.woke, "a guest at the deck wakes it in the host's game")
	assert_false(s.remnant.troopers.is_empty(), "its troopers are built")
	var near: Array = s.remnant.troopers.filter(func(g): return is_instance_valid(g) and g.global_position.distance_to(guest.global_position) <= 120.0)
	assert_false(near.is_empty(), "troopers stand near the guest")
	await wait_physics_frames(2)
	for g in near:
		assert_eq(g.process_mode, Node.PROCESS_MODE_INHERIT, "%s awake by the guest" % g.name)
	# The guest walks off (5 km up): every trooper sleeps, nobody is near.
	guest.global_position = s.frame.origin + s.frame.basis.y * 5000.0
	await wait_physics_frames(2)
	for g in s.remnant.troopers:
		if is_instance_valid(g) and not g.dead:
			assert_eq(g.process_mode, Node.PROCESS_MODE_DISABLED, "%s asleep with every player far off" % g.name)


func test_without_a_session_the_deck_goes_by_the_hosts_camera_alone() -> void:
	var t = _host()
	var s = await _station(t, SKIMMER)
	assert_not_null(s)
	if s == null or s.remnant == null:
		return
	_far_camera(s, 5000.0)
	s.remnant.reset_people()
	var body := Node3D.new()
	add_child_autofree(body)
	body.global_position = s.frame.origin       # a body at the deck that is no player
	NetSession.role = ""
	await wait_physics_frames(5)
	assert_false(s.remnant.woke, "only players count")
