extends GutTest
## The seeker launcher's shot bursts like the grenade it loaded: where it lands it
## does the grenade's blast (Blast, grenade.json's numbers) on everything in the
## radius, the one who fired it too, and leaves what is outside it alone.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const PlayerBody := preload("res://src/systems/player/character_body.gd")
const CameraRigNode := preload("res://src/systems/camera/camera_rig_node.gd")
const BoltScene := preload("res://scenes/entities/bolt.tscn")

const BLAST_KEYS := ["blast_radius", "blast_damage", "vehicle_damage", "player_damage"]

var grenade: Dictionary
var launcher: Dictionary
var content


func before_each() -> void:
	WorldState.reset()
	grenade = CoreScript.read_json(Grenade.CFG_PATH)
	launcher = CoreScript.read_json("res://content/core/weapons/seeker_launcher.json")
	content = CoreScript.new()
	content.load_from()


func after_each() -> void:
	WorldState.reset()


func _trooper(at: Vector3) -> NpcBody:
	var n := NpcBody.new()
	n.setup(content.get_soldier("gate_guard"), at, 0.0, null)
	add_child_autofree(n)
	return n


## A flat height-map ground, as the planet's and the town's (one result per
## triangle under Jolt: what crowded the old 32-result splash out).
func _sand(root: Node3D) -> void:
	var ground := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = 65
	hm.map_depth = 65
	var heights := PackedFloat32Array()
	heights.resize(65 * 65)
	heights.fill(0.0)
	hm.map_data = heights
	col.shape = hm
	ground.add_child(col)
	root.add_child(ground)


func test_the_launcher_points_at_the_grenades_blast() -> void:
	assert_eq(str(launcher.get("blast", "")), "grenade", "the blast is the grenade's, by name")
	assert_false(launcher.has("splash_radius") or launcher.has("splash_damage"), "with no numbers of its own to drift")


func test_a_fired_seeker_carries_the_grenades_blast() -> void:
	var p := PlayerBody.new()
	add_child_autofree(p)
	var bolts := Node3D.new()
	add_child_autofree(bolts)
	var rig := CameraRigNode.new()
	add_child_autofree(rig)
	var pw: PlayerWeapons = PlayerKit.attach(p, rig, bolts, LookMaterials.new()).weapons
	WorldState.inventory.add("grenade", 1)
	var b = pw.fire_seeker()
	assert_not_null(b, "one grenade, one seeker")
	for k in BLAST_KEYS:
		assert_eq(float(b.blast.get(k, -1.0)), float(grenade[k]), "%s is the grenade's" % k)
	b.queue_free()


func test_a_seeker_on_the_sand_blasts_what_is_round_it() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	_sand(root)
	var near := _trooper(Vector3(2, 0, 0))
	var far := _trooper(Vector3(float(grenade.blast_radius) + 6.0, 0, 0))
	var you: CharacterBody3D = PlayerBody.new()
	root.add_child(you)
	you.global_position = Vector3(-2, 0, 1)
	var speeder := SpeederNode.new()
	speeder.setup(null, null, {}, false)
	root.add_child(speeder)
	speeder.global_position = Vector3(0, 0.6, -3)
	await wait_physics_frames(3)
	var hp_before: int = you.health.hp
	var b = BoltScene.instantiate()
	b.shooter = you
	b.blast = grenade
	b.blast_size = float(launcher.blast_size)
	var hurt := []
	b.on_splash.connect(func(t): hurt.append(t))
	root.add_child(b)
	b.global_position = Vector3(0, 0.3, 0)
	b.apply_to(null)                      # it lands on the ground: nothing hit directly
	assert_true(near.dead, "the trooper 2 m from where it landed is dead")
	assert_false(far.dead, "the one outside the grenade's radius is not")
	assert_eq(far.hits_taken, 0, "and was not touched")
	assert_false(speeder.model.alive(), "the speeder beside it is destroyed")
	assert_eq(hp_before - int(you.health.hp), int(grenade.player_damage), "whoever fired it takes the grenade's player damage")
	assert_true(hurt.has(near) and hurt.has(speeder), "and it reports what the blast hurt")


func test_another_players_seeker_is_only_a_picture() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	_sand(root)
	var near := _trooper(Vector3(2, 0, 0))
	await wait_physics_frames(3)
	var b = BoltScene.instantiate()
	b.blast = grenade
	b.picture = true
	root.add_child(b)
	b.global_position = Vector3(0, 0.3, 0)
	b.apply_to(null)
	assert_false(near.dead, "their game says what it hurt, not this one")
