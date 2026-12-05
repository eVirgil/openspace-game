extends GutTest
## Issue #1016: AZ-406's dock, the guards' side. The main dome's cantina is dark,
## with a dancer on its stage and two working the room between the tables, off-duty
## guards round the tables, outside the guard bunks and in the barracks dome, and
## squid-cyborg patrons drinking with them.

const TownLayoutScript := preload("res://src/systems/world/town_layout.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const PID := "scatter_field"

var _field: Dictionary
var _town


func before_all() -> void:
	_field = PlanetGen.build(PID)
	_town = TownLayoutScript.new()
	_town.load_from_dict(_field.town)


func _zone(id: String) -> Dictionary:
	for z in _field.town.zones:
		if str(z.id) == id:
			return z
	return {}


static func _in(z: Dictionary, p: Array, pad := 0.0) -> bool:
	return float(p[0]) >= float(z.min[0]) - pad and float(p[0]) <= float(z.max[0]) + pad \
		and float(p[2]) >= float(z.min[1]) - pad and float(p[2]) <= float(z.max[1]) + pad


func _markers(soldier: String) -> Array:
	return (_field.town.markers as Array).filter(func(m): return str(m.get("soldier", "")) == soldier)


func test_the_town_passes_its_layout_checks() -> void:
	assert_eq(_town.validate(), [], "the dock town builds (TownDemo never builds a town that fails these)")


func test_the_cantina_is_dark_and_its_homes_are_guard_bunks() -> void:
	var dim := float(_field.town.get("cantina", {}).get("dim", 1.0))
	assert_lt(dim, 1.0, "the cantina's house lights are turned down")
	assert_true((_field.town.get("club", {}) as Dictionary).is_empty(), "not a club: the main dome itself is not darkened, nor a band set up")
	assert_lt(CantinaDressing.house_dim(_town), 1.0, "and the cantina's dressing reads it")
	var bunks := (_field.town.boxes as Array).filter(func(b): return str(b.get("zone", "")) == "cantina_homes")
	assert_eq(bunks.size(), 4, "the four homes beside the cantina stay where they are")
	for b in bunks:
		assert_eq(str(b.get("look", "")), "bunkhouse", "%s is a guard bunk" % b.id)
	var numbers := bunks.map(func(b): return str(b.get("number", "")))
	assert_has(numbers, "21", "numbered as guard bunks, apart from the inmates' (the stencil draws digits)")


func test_a_dancer_on_the_stage_and_two_working_the_room() -> void:
	var stage: Dictionary = _town.get_box("cantina_stage")
	var on_stage := _markers("field_dancer_stage")
	assert_eq(on_stage.size(), 1, "one dancer on the stage")
	var p: Array = on_stage[0].pos
	assert_almost_eq(float(p[1]), float(stage.max[1]), 0.01, "standing on top of it")
	assert_true(float(p[0]) > float(stage.min[0]) and float(p[0]) < float(stage.max[0]) and float(p[2]) > float(stage.min[2]) and float(p[2]) < float(stage.max[2]),
		"in the middle of the stage")
	var cantina := _zone("cantina")
	var room := _markers("field_dancer_room")
	assert_eq(room.size(), 2, "two dancers working the room")
	var starts := {}
	for m in room:
		assert_true(m.has("patrol"), "%s walks a route" % m.id)
		var r: Dictionary = _town.get_route(str(m.patrol))
		var pts: Array = r.get("points", [])
		var faces: Array = r.get("faces", [])
		assert_gte(pts.size(), 3, "a loop of stops")
		assert_eq(faces.size(), pts.size(), "a spot to turn to at each stop")
		for i in pts.size():
			assert_true(_in(cantina, [pts[i][0], 0, pts[i][1]]), "stop %d is in the cantina" % i)
			assert_false((faces[i] as Array).is_empty(), "stop %d is beside someone to chat to" % i)
		starts[str(pts[0])] = true
	assert_eq(starts.size(), 2, "the two start at different stops")
	assert_eq(str(room[1].get("profile", {}).get("archetype", "")), "field_dancer_rose", "the second in another variation")


func test_dancers_are_variations_of_the_rave_dancers() -> void:
	var looks: Dictionary = CoreContent.read_json("res://content/look/characters.json").archetypes
	var seen := {}
	for id in ["field_dancer_violet", "field_dancer_jade", "field_dancer_rose"]:
		var a: Dictionary = looks.get(id, {})
		assert_eq(str(a.get("base", "")), "player_smuggler", "%s is written out on the player like the Rave Dancer" % id)
		assert_eq(a.model.parts.torso, [], "her body worn whole")
		assert_true(a.get("model", {}).has("tint"), "%s in another colour" % id)
		var pair := "%s/%s" % [a.model.parts.head[0], a.model.parts.body[0]]
		assert_false(seen.has(pair), "%s mixes the heads and bodies differently" % id)
		seen[pair] = true
	var cc = CoreContent.shared()
	assert_true(bool(cc.get_soldier("field_dancer_stage").get("ambient", false)), "the stage dancer dances where she stands")
	var walker: Dictionary = cc.get_soldier("field_dancer_room")
	assert_false(bool(walker.get("ambient", true)), "a room dancer is one of the town's locals, so her loop is walked")
	assert_gt(float(walker.walk_speed), 0.0, "and walks")
	assert_eq(str(walker.get("dance_style", "")), "", "rather than dancing on the spot")


func test_a_paused_walker_turns_to_the_one_she_chats_to() -> void:
	var b := GuardBrain.new(CoreContent.shared().get_soldier("field_dancer_room"), 7)
	var a := Vector3(0, 0, 0)
	var stop := Vector3(4, 0, 0)
	var patron := Vector3(4, 0, 2)
	b.patrol_points = [a, stop]
	b.patrol_faces = [Vector3.INF, patron]
	b.pos = stop
	b._patrol_i = 1
	b._patrol(0.016)
	assert_gt(b._pause_left, 0.0, "she stops there")
	b._patrol(0.016)
	var to_face: Vector3 = (b.face - stop).normalized()
	assert_gt(to_face.dot((patron - stop).normalized()), 0.95, "turned to the patron beside the stop")


func test_off_duty_guards_hang_out_between_the_main_dome_and_the_barracks() -> void:
	var guards := _markers("field_off_duty")
	var posts: Array = Territory.barracks_posts("field")
	var cantina := _zone("cantina")
	var barracks := _zone("dome_barracks")
	var main_r := float((_field.town.bounds.max[0] - _field.town.bounds.min[0]) * 0.5)
	var where := { "cantina": 0, "main": 0, "barracks": 0 }
	for m in guards:
		assert_eq(str(m.role), "trooper_post", "%s holds a post" % m.id)
		assert_true(posts.has(str(m.id)), "%s changes hands with the field's barracks" % m.id)
		assert_ne(Territory.barracks_local(str(m.id), "field"), "", "the locals' guards take %s after the takeover" % m.id)
		if _in(cantina, m.pos):
			where.cantina += 1
		elif _in(barracks, m.pos):
			where.barracks += 1
		elif Vector2(float(m.pos[0]), float(m.pos[2])).length() < main_r:
			where.main += 1
	assert_gte(guards.size(), 8, "lots of off-duty guards")
	assert_gte(where.cantina, 4, "round the cantina's tables")
	assert_gte(where.main, 2, "outside in the main dome")
	assert_gte(where.barracks, 2, "in the barracks dome")


func test_squid_cyborg_patrons_drink_with_them() -> void:
	var squids := _markers("squid_patron")
	var cantina := _zone("cantina")
	var barracks := _zone("dome_barracks")
	var inside := squids.filter(func(m): return _in(cantina, m.pos))
	assert_gte(inside.size(), 2, "squid-cyborg patrons in the cantina")
	assert_gte(squids.filter(func(m): return _in(barracks, m.pos)).size(), 1, "and in the guards' quarters")
	var kinds := {}
	for m in inside:
		kinds[str(m.get("profile", {}).get("archetype", ""))] = true
	assert_gte(kinds.size(), 2, "in the barge bosses' different casts")
	var cc = CoreContent.shared()
	assert_eq(str(cc.get_soldier("squid_patron").archetype).substr(0, 10), "suite_boss", "the barge duke's model")
	assert_false(bool(cc.get_soldier("squid_patron").get("drinks", true)), "no bottle in those small hands")
	# One as TownDemo makes it: the marker's cast over the profile.
	var soldier: Dictionary = cc.get_soldier("squid_patron").duplicate(true)
	soldier.merge(inside[1].profile, true)
	var n := NpcBody.new()
	n.setup(soldier, Vector3.ZERO, 0.0, LookMaterials.new())
	add_child_autofree(n)
	assert_eq(str(n.profile.archetype), str(inside[1].profile.archetype), "dressed in the marker's cast")


func test_inside_the_dark_cantina_the_ambient_goes_down_too() -> void:
	var env := LookEnvironment.new()
	add_child_autofree(env)
	var lit := env.ambient_now()
	env.set_room_dim(0.3)
	assert_almost_eq(env.ambient_now(), lit * 0.3, 0.0001, "standing in the dark room turns the ambient fill down")
	env.set_room_dim(1.0)
	assert_almost_eq(env.ambient_now(), lit, 0.0001, "and back up outside")
	var room := Rect2(-64.5, -26.0, 56.0, 52.0)
	assert_eq(AsteroidWorld._out_of(room, Vector2(-15.0, 0.0)), Vector2(-8.5, 0.0),
		"the dome's flood lamp over the dark cantina's door moves out to the square, not through its roof")
