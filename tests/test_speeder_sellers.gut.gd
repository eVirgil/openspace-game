extends GutTest
## Issue #940: only the home port's speeder seller is Skrugs. Every other planet
## with speeders gets a seller of its own: a one-word name from the name engine,
## keyed to the planet (never "Skrugs", not the same on two planets), a card
## reworded for their town, and a post standing at a real spot in that town
## (not on top of the home layout's origin, inside the town's buildings).

const TownDemo := preload("res://scenes/town_demo.gd")

var _sellers: Dictionary = {}     ## planet ("" = home) -> the seller's name
var _posts: Dictionary = {}       ## planet -> { origin, overlaps }


func before_all() -> void:
	WorldState.reset()
	for p in ["", "port_red", "port_tide"]:
		var t = await _town(p)
		var sp = t.speeder_post
		if sp == null:
			continue
		_sellers[p] = str(sp.card.get("name", ""))
		_posts[p] = { "origin": sp.origin, "overlaps": _overlaps(t, sp) }
		t.queue_free()
		await wait_physics_frames(2)


func after_all() -> void:
	GameFlow.reset()
	WorldState.reset()


func _town(planet: String) -> Node:
	GameFlow.reset()
	GameFlow.resumed = true
	GameFlow.planet_id = planet
	GameFlow.change_scene = func(_p: String) -> void: pass
	var t = TownDemo.new()
	t.use_look = false
	t.npc_brains = false
	add_child(t)
	for i in 300:
		if t.speeder_post != null and t.speeder_post.is_physics_processing():
			break
		await wait_physics_frames(1)
	return t


## The town's own walls and buildings the post's footprint sits in (it should sit
## in none: an open spot in the town).
func _overlaps(t, sp) -> Array:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for k in sp.points:
		var w: Vector3 = sp.world_point(k)
		lo = Vector2(minf(lo.x, w.x), minf(lo.y, w.z))
		hi = Vector2(maxf(hi.x, w.x), maxf(hi.y, w.z))
	var out := []
	for b in t.town.boxes():
		if not ["solid", "wall"].has(str(b.get("kind", ""))):
			continue
		if float(b.max[1]) - float(b.min[1]) < 1.0:
			continue
		if float(b.max[0]) > lo.x and float(b.min[0]) < hi.x and float(b.max[2]) > lo.y and float(b.min[2]) < hi.y:
			out.append(str(b.id))
	return out


func test_only_the_home_port_has_skrugs() -> void:
	assert_eq(_sellers.get("", ""), "Skrugs", "the home port's speeder seller is Skrugs")
	for p in ["port_red", "port_tide"]:
		var n := str(_sellers.get(p, ""))
		assert_ne(n, "", "%s has a speeder seller with a name" % p)
		assert_ne(n.to_lower(), "skrugs", "%s's seller is not Skrugs" % p)
		assert_false(n.contains(" "), "%s's seller has a one-word name (%s)" % [p, n])
	assert_ne(_sellers.get("port_red", "a"), _sellers.get("port_tide", "b"), "two planets, two sellers")


func test_each_post_stands_in_its_own_town() -> void:
	for p in ["port_red", "port_tide"]:
		var post: Dictionary = _posts.get(p, {})
		assert_false(post.is_empty(), "%s builds a speeder post" % p)
		if post.is_empty():
			continue
		assert_gt((post.origin as Vector3).length(), 20.0, "%s's post is not on the home layout's origin" % p)
		assert_eq(post.overlaps, [], "%s's post stands clear of the town's walls and buildings" % p)


func test_other_cards_only_know_skrugs_at_home() -> void:
	GameFlow.reset()
	GameFlow.planet_id = "port_red"
	var away := NpcBrain.new(null, "res://content/core/npcs/t89_card.json")
	assert_false(str(away.card.get("people", "")).contains("Skrugs"), "T-89 on the red port does not send you to Skrugs")
	assert_false(str(away.builder.world_text.get("town", "")).contains("Skrugs"), "nor does the town he knows")
	GameFlow.reset()
	var home := NpcBrain.new(null, "res://content/core/npcs/t89_card.json")
	assert_true(str(home.card.get("people", "")).contains("Skrugs"), "at home he still knows Skrugs")
