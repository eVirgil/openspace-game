extends GutTest
## Issue #914: in a LAN host's game the native packs and the planet's beast go by
## the nearest player, not only the host. A fake NetLink holds a guest's body (as
## RemotePlayer: a peer_id, downed(), and hits sent on by apply_damage_from), the
## way test_lan_ship_hud_map fakes the town's bodies; the host's own player stands
## far off. Not a two-process loopback: the host's half, which is where the packs
## and the beast run.

const TownDemo := preload("res://scenes/town_demo.gd")
const DT := 1.0 / 60.0


class FakeLink extends Node:
	var bodies := {}
	var ship_bodies := {}
	var roster := {}


## A guest's body in the host's game, as RemotePlayer shows NPCs one.
class FakeGuest extends Node3D:
	var peer_id := 7
	var player_name := "Pal"
	var down := false
	var hits := 0
	var damage := 0.0

	func downed() -> bool:
		return down

	func armed() -> bool:
		return true

	func crouched() -> bool:
		return false

	func apply_damage_from(amount: float, _shooter: Node) -> void:
		hits += 1
		damage += amount


class FakePlayer extends CharacterBody3D:
	var is_downed := false


var _role := ""
var _link: Node


func before_each() -> void:
	WorldState.reset()
	_role = NetSession.role
	_link = NetSession.link


func after_each() -> void:
	NetSession.role = _role
	NetSession.link = _link
	WorldState.reset()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _host_with_guest(at: Vector3) -> FakeGuest:
	var link := FakeLink.new()
	add_child_autofree(link)
	var g := FakeGuest.new()
	add_child_autofree(g)
	g.global_position = at
	link.bodies[g.peer_id] = g
	link.roster[g.peer_id] = { "name": g.player_name }
	NetSession.link = link
	NetSession.role = NetSession.HOST
	return g


func _town() -> Node:
	var t = TownDemo.new()
	t.use_look = false
	t.npc_brains = false
	add_child_autofree(t)
	return t


func _pack(nat, friendly: bool) -> Dictionary:
	return nat.packs.filter(func(p): return bool(p.rec.friendly) == friendly)[0]


## Off its camp and on its way, a pack's leader, a guest 20 m from it, and the host
## well past far_lod_m: [pack, leader, guest, host's spot].
func _scene(nat, friendly: bool) -> Array:
	var p: Dictionary = _pack(nat, friendly)
	p.state = "travel"
	var lead: NpcBody = nat.leader(p)
	var up: Vector3 = nat.up_at(lead.global_position)
	var side := NativeSteer._side(up)
	var g := _host_with_guest(nat._on_ground(lead.global_position + side * 20.0))
	var host: Vector3 = lead.global_position - side * (float(nat.people.pack.get("far_lod_m", 90.0)) + 200.0)
	for m in p.members:
		m.erase("far_n")                     # from the frames before the test took over
	nat._gather_guests()
	return [p, lead, g, host]


## One of the director's ticks by hand (its own physics is off): its clock too, which
## paces the steering round rocks.
func _tick(nat, p: Dictionary, host: Vector3) -> void:
	nat._clock += DT
	nat._tick_pack(p, DT, host)


func test_the_guests_here_are_gathered_on_the_host_only() -> void:
	var t = _town()
	await wait_physics_frames(3)
	var nat = t.natives
	nat.set_physics_process(false)
	var g := _host_with_guest(Vector3(5, 0, 5))
	nat._gather_guests()
	assert_eq(nat._guests, [g], "the host's game sees the guest's body")
	g.down = true
	nat._gather_guests()
	assert_eq(nat._guests.size(), 0, "a downed guest is nobody to notice")
	g.down = false
	NetSession.role = NetSession.GUEST
	nat._gather_guests()
	assert_eq(nat._guests.size(), 0, "a guest's game runs no packs of its own")


func test_a_hostile_pack_turns_on_a_guest_and_hits_their_body() -> void:
	var t = _town()
	await wait_physics_frames(3)
	var nat = t.natives
	nat.set_physics_process(false)
	var s := _scene(nat, false)
	var p: Dictionary = s[0]
	var lead: NpcBody = s[1]
	var g: FakeGuest = s[2]
	var host: Vector3 = s[3]
	var hp0 := float(t._player.health.hp)
	nat._tick_pack(p, DT, host)
	assert_eq(str(p.state), "attack", "20 m from the guest, the host far off: the horn")
	assert_eq(p.target, g, "they are after the guest")
	var lod := float(nat.people.pack.get("far_lod_m", 90.0))
	for m in nat.alive(p):
		if (m.npc as NpcBody).global_position.distance_to(g.global_position) < lod:
			assert_false(m.has("far_n"), "members near the guest are not on the far tick")
	var d0 := lead.global_position.distance_to(g.global_position)
	for i in 900:
		_tick(nat, p, host)
		if g.hits > 0:
			break
	assert_lt(lead.global_position.distance_to(g.global_position), d0 - 10.0, "they close on the guest (off the host's collider: slid)")
	assert_gt(g.hits, 0, "a blow lands on the guest's body")
	assert_eq(float(t._player.health.hp), hp0, "not on the far-off host")


func test_a_friendly_pack_greets_a_guest() -> void:
	var t = _town()
	await wait_physics_frames(3)
	var nat = t.natives
	nat.set_physics_process(false)
	var s := _scene(nat, true)
	var p: Dictionary = s[0]
	var lead: NpcBody = s[1]
	var g: FakeGuest = s[2]
	var host: Vector3 = s[3]
	nat._tick_pack(p, DT, host)
	assert_eq(str(p.state), "greet", "the guest is in greet range")
	assert_eq(p.target, g)
	assert_eq(lead.action, "gesture_wave", "the leader waves")
	for i in 900:
		_tick(nat, p, host)
	assert_lt(lead.global_position.distance_to(g.global_position), 4.5, "the leader comes over to the guest")


func test_with_no_guest_the_host_is_the_target() -> void:
	var t = _town()
	await wait_physics_frames(3)
	var nat = t.natives
	nat.set_physics_process(false)
	var p: Dictionary = _pack(nat, false)
	p.state = "travel"
	var lead: NpcBody = nat.leader(p)
	var near: Vector3 = lead.global_position + NativeSteer._side(nat.up_at(lead.global_position)) * 20.0
	nat._gather_guests()
	nat._tick_pack(p, DT, near)
	assert_eq(str(p.state), "attack")
	assert_eq(p.target, t._player, "alone, it is you as ever")


# ---------------------------------------------------------------- the beast

func _beast() -> Array:
	var you := FakePlayer.new()
	add_child_autofree(you)
	var b := PlanetBeast.new()
	autofree(b)
	b.cfg = PlanetBeast.defaults()
	b.player = you
	return [b, you]


func test_a_guests_hit_sets_the_beast_on_them() -> void:
	var bb := _beast()
	var b: PlanetBeast = bb[0]
	var g := _host_with_guest(Vector3(30, 0, 0))
	b._hurt(10.0, false, g)
	assert_true(b.chasing, "a guest's hit sets it chasing (it chased nobody for it before)")
	assert_eq(b.quarry(Vector3.ZERO), g)
	b._chase(Vector3.ZERO)
	assert_true(b.chasing, "after the guest")


func test_the_beast_chases_the_nearest_who_hurt_it() -> void:
	var bb := _beast()
	var b: PlanetBeast = bb[0]
	var you: FakePlayer = bb[1]
	you.global_position = Vector3(200, 0, 0)
	var g := _host_with_guest(Vector3(40, 0, 0))
	b._hurt(10.0, true)
	assert_eq(b.quarry(Vector3.ZERO), you, "only you hurt it: you")
	b._hurt(10.0, false, g)
	assert_eq(b.quarry(Vector3.ZERO), g, "the guest is nearer")
	g.down = true
	assert_eq(b.quarry(Vector3.ZERO), you, "the guest down: back to you")
	assert_false(b.chasers.has(g), "and the guest is dropped")
	you.is_downed = true
	b._chase(Vector3.ZERO)
	assert_false(b.chasing, "everyone down: it calms")


func test_the_beast_gives_up_by_the_chased_ones_distance() -> void:
	var bb := _beast()
	var b: PlanetBeast = bb[0]
	var you: FakePlayer = bb[1]
	you.global_position = Vector3(5, 0, 0)          # the host right beside it, but never hurt it
	var give_up := float(b.cfg.get("chase_give_up_m", 1000.0))
	var g := _host_with_guest(Vector3(give_up + 50.0, 0, 0))
	b._hurt(10.0, false, g)
	b._chase(Vector3.ZERO)
	assert_false(b.chasing, "the guest who hurt it is past chase_give_up_m: it gives up")


func test_a_hit_from_nobody_known_chases_nobody() -> void:
	var bb := _beast()
	var b: PlanetBeast = bb[0]
	_host_with_guest(Vector3(30, 0, 0))
	b._hurt(10.0, false, null)
	assert_false(b.chasing, "a stray hit only hurts")
	assert_lt(b.hp, b.max_hp)
