extends GutTest
## LAN friendly fire: your ship's seekers lock on another player's flying ship.
## MissileLock.pick chooses what the lock is on (the fight's target, the
## interceptor, or a friend's ship: whichever the nose is on); in space the friends
## are Dogfight.friends (NetFight sets them) and a locked seeker homes on one through
## ProjectileField's aims. Shown to the others, a seeker locked on a player names
## them (NetFight.lan_target): on their screen it homes on their own ship and counts
## for their seeker warning (Dogfight.TEAM_LAN). In the sky, the picture of a locked
## seeker bursts on its ship and hurts nothing (Bolt.picture).

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Dogfight := preload("res://src/systems/flight/dogfight.gd")
const MissileLock := preload("res://src/systems/flight/missile_lock.gd")
const ProjectileField := preload("res://src/systems/flight/projectile_field.gd")
const NetFight := preload("res://src/systems/net/net_fight.gd")
const NetLink := preload("res://src/systems/net/net_link.gd")
const BoltScene := preload("res://scenes/entities/bolt.tscn")


class Target extends Node3D:
	var taken := 0.0

	func apply_damage(amount: float) -> void:
		taken += amount


var content


func before_each() -> void:
	content = CoreScript.new()
	content.load_from()


func _c(id: int, pos: Vector3) -> Dictionary:
	return { "id": id, "pos": pos }


func test_pick_takes_what_the_nose_is_on() -> void:
	var fwd := Vector3.FORWARD
	var cands := [_c(1, Vector3(60, 0, -100)), _c(2, Vector3(5, 0, -100))]
	assert_eq(MissileLock.pick(-1, Vector3.ZERO, fwd, cands, 20.0, 1000.0, 1), 2,
		"the friend nearer the nose takes it from the fight's target")
	assert_eq(MissileLock.pick(-1, Vector3.ZERO, fwd, [_c(1, Vector3(300, 0, -100))], 20.0, 1000.0, 1), 1,
		"nothing in the cone: the target, as without friends (the lock bleeds off on it)")
	assert_eq(MissileLock.pick(-1, Vector3.ZERO, fwd, [_c(2, Vector3(0, 0, -2000))], 20.0, 1000.0, -1), -1,
		"out of range: no lock")


func test_pick_holds_what_it_has_while_it_stays_in_the_cone() -> void:
	var cands := [_c(1, Vector3(1, 0, -100)), _c(2, Vector3(15, 0, -100))]
	assert_eq(MissileLock.pick(2, Vector3.ZERO, Vector3.FORWARD, cands, 20.0, 1000.0, 1), 2,
		"a second one passing nearer the nose does not snatch the lock")


func test_a_seeker_homes_on_an_aim_it_never_hits() -> void:
	var pf = ProjectileField.new()
	pf.add({ "kind": "missile", "origin": Vector3.ZERO, "velocity": Vector3(0, 0, -200), "homing": true,
		"turn_rate": 3.0, "target_id": Dogfight.FRIEND_ID0 }, 1, "player")
	var hits: Array = pf.step(0.1, [], { Dogfight.FRIEND_ID0: Vector3(100, 0, 0) })
	assert_true(hits.is_empty(), "an aim is not a ship of the fight: NetFight lands that hit")
	assert_gt((pf.items[0].vel as Vector3).x, 1.0, "it turns toward the friend's ship")


func _fight():
	var df = Dogfight.new(content, "orbital_skirmish", 3)
	df.start()
	return df


## The friend's ship 250 m off your nose, kept there as you fly.
func _friend_ahead(df) -> void:
	var me: Dictionary = df.get_ship(df.player_id)
	df.set_friends([{ "peer": 7, "position": me.flight.position + me.flight.forward() * 250.0, "radius": 4.0 }])


func test_your_seekers_lock_on_a_friends_ship_in_space() -> void:
	var df = _fight()
	var me: Dictionary = df.get_ship(df.player_id)
	for i in int(me.lock.lock_time * 60.0) + 30:
		_friend_ahead(df)
		df.step(1.0 / 60.0)
	var fid: int = df.friend_id(7)
	assert_gte(fid, Dogfight.FRIEND_ID0)
	assert_eq(int(me.lock.target_id), fid, "the lock is on the friend's ship")
	assert_true(me.lock.is_locked(), "held there long enough: locked")
	assert_eq(df.player_lock_peer(), 7, "the HUD rings their box")
	df.projectiles.items.clear()
	df.set_player_command(0, 0, 0, 0.6, false, false, true)
	_friend_ahead(df)
	df.step(1.0 / 60.0)
	var seeker: Dictionary = {}
	for p in df.projectiles.items:
		if str(p.kind) == "missile":
			seeker = p
	assert_false(seeker.is_empty(), "a seeker went")
	assert_true(bool(seeker.get("homing", false)))
	assert_eq(int(seeker.get("target_id", -1)), fid, "after the friend's ship")


func test_without_friends_the_lock_is_the_fights_target() -> void:
	var df = _fight()
	df.step(1.0 / 60.0)
	var me: Dictionary = df.get_ship(df.player_id)
	assert_eq(int(me.lock.target_id), int(me.target_id), "as before: the lock builds on the target")
	assert_eq(df.player_lock_peer(), 0)


func test_a_seeker_locked_on_a_player_names_them() -> void:
	assert_eq(NetFight.lan_peer(NetFight.lan_target(1)), 1, "the host")
	assert_eq(NetFight.lan_peer(NetFight.lan_target(123456789)), 123456789)
	assert_eq(NetFight.lan_peer(-1), 0, "-1 is no target")
	assert_eq(NetFight.lan_peer(4), 0, "a ship of the fight")


func test_your_seeker_on_a_friend_is_sent_naming_them() -> void:
	var df = _fight()
	_friend_ahead(df)
	var nf = NetFight.new()
	add_child_autofree(nf)
	var fight := { "df": df, "net_copy": false, "net_ids": {}, "net_sent": 0 }
	df.projectiles.add({ "kind": "missile", "origin": Vector3.ZERO, "velocity": Vector3(0, 0, -200),
		"homing": true, "target_id": df.friend_id(7) }, df.player_id, "player")
	var rows: Array = nf._new_shots(fight)
	assert_eq(rows.size(), 1)
	assert_eq(int(rows[0][6]), NetFight.lan_target(7), "the target is player 7's ship")


func test_a_friends_seeker_on_you_homes_and_sounds_the_warning() -> void:
	var df = _fight()
	df.step(1.0 / 60.0)
	var nf = NetFight.new()
	add_child_autofree(nf)
	var fight := { "df": df, "net_copy": false, "net_ids": {}, "net_sent": 0 }
	var me_id: int = nf._mp().get_unique_id()
	var before: int = int(df.seekers_on_player().missiles)
	nf._add_ghost(fight, ["missile", "player", Vector3(0, 0, -400), Vector3(0, 0, 200), 900.0, 2.0,
		NetFight.lan_target(me_id)])
	var g: Dictionary = df.projectiles.items.back()
	assert_true(bool(g.homing), "it homes")
	assert_eq(int(g.target_id), df.player_id, "on your own ship")
	assert_eq(str(g.team), Dogfight.TEAM_LAN, "as an enemy's")
	assert_eq(int(df.seekers_on_player().missiles), before + 1, "your seeker warning counts it")
	nf._add_ghost(fight, ["missile", "player", Vector3(0, 0, -400), Vector3(0, 0, 200), 900.0, 2.0,
		NetFight.lan_target(me_id + 5)])
	assert_false(bool(df.projectiles.items.back().homing), "after a player not here: it flies straight")


func test_a_seeker_picture_bursts_and_hurts_nothing() -> void:
	var t := Target.new()
	add_child_autofree(t)
	var b = BoltScene.instantiate()
	b.damage = 40.0
	b.picture = true
	add_child_autofree(b)
	b.apply_to(t)
	assert_false(b._alive, "it bursts")
	assert_eq(t.taken, 0.0, "a picture: what it hit is the shooter's game's to say")


func test_seekers_on_counts_the_pictures_after_your_ship() -> void:
	var link = NetLink.new()
	autofree(link)
	var hull := Node3D.new()
	add_child_autofree(hull)
	var other := Node3D.new()
	add_child_autofree(other)
	for seek in [hull, hull, other]:
		var b = BoltScene.instantiate()
		add_child_autofree(b)
		b.seek = seek
		link._seekers_in.append(b)
	assert_eq(link.seekers_on(hull), 2)
	link._seekers_in[0].seek = null
	assert_eq(link.seekers_on(hull), 1, "one that lost its ship no longer counts")
