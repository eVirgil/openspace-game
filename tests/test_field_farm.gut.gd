extends GutTest
## Issue #1014: AZ-406's garden dome is the Remnant work prison's farm. Grey
## inmates (three bodies, one look) walk and work it, its beds carry crops, an
## irrigation header runs along its terraces with water tanks at their ends and
## harvest carts and crates about, its homes are numbered bunkhouses, and its yard
## guards stand on the field front's posts (Remnant now, the locals' after).

const FarmDressing := preload("res://src/systems/planets/farm_dressing.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const TownBuildings := preload("res://src/systems/world/town_buildings.gd")
const PID := "scatter_field"
const INMATES := ["field_inmate", "field_inmate_tall", "field_inmate_stocky"]

var _field: Dictionary
var _garden: Dictionary


func before_all() -> void:
	_field = PlanetGen.build(PID)
	for w in _field.town.station.domes:
		if str(w.id) == "garden":
			_garden = w


func _in_garden(pos: Array) -> bool:
	var c := Vector2(float(_garden.center[0]), float(_garden.center[2]))
	return Vector2(float(pos[0]), float(pos[2])).distance_to(c) < float(_garden.radius)


func _boxes(draw: String) -> Array:
	return (_field.town.boxes as Array).filter(func(b): return str(b.get("zone", "")) == "dome_garden" and str(b.get("draw", "")) == draw)


static func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func test_the_garden_is_worked_by_grey_inmates_not_locals() -> void:
	assert_false(_garden.is_empty(), "the field's port has its garden dome")
	var seen := {}
	var inmates := 0
	for m in _field.town.markers:
		if str(m.get("role", "")) != "ambient" or not _in_garden(m.pos):
			continue
		var who := str(m.get("soldier", ""))
		assert_ne(who, "local_resident", "%s in the garden is an inmate, not a local" % m.id)
		if who in INMATES:
			inmates += 1
			seen[who] = true
	assert_gte(inmates, 12, "the farm is worked by a crowd of inmates")
	var up := 0
	for m in _field.town.markers:
		if str(m.get("soldier", "")) in INMATES and float(m.pos[1]) >= 1.5:
			up += 1
	assert_gte(up, 10, "inmates up on the terraces start on them, not under the slabs")
	assert_eq(seen.size(), 3, "all three inmate bodies are in it")


func test_inmates_are_grey_locals_who_never_fight() -> void:
	var cc: CoreContent = CoreContent.shared()
	var looks: Dictionary = CoreContent.read_json("res://content/look/characters.json").get("archetypes", {})
	var heights := {}
	for id in INMATES:
		var p: Dictionary = cc.get_soldier(id)
		assert_false(p.is_empty(), "%s is on the manifest" % id)
		assert_eq(str(p.get("faction", "")), "locals", "%s is run by the town's locals" % id)
		assert_true(bool(p.get("noncombat", false)), "%s never fights" % id)
		assert_false(bool(p.get("sidearm", true)), "%s has no pistol" % id)
		assert_eq(str(p.get("pass_talk", "")), "inmate", "%s mutters the inmates' lines" % id)
		var look: Dictionary = looks.get(str(p.archetype), {})
		assert_eq(str(look.get("base", "")), "local", "%s wears the villager's clothes" % id)
		for piece in look.model.parts.torso:
			assert_true(str(piece).contains("grey") or str(piece).contains("ash"), "%s's torso %s is grey" % [id, piece])
		heights[snappedf(float(look.get("height", 0.0)), 0.01)] = true
	assert_eq(heights.size(), 3, "three heights of inmate")
	var lines: Array = CoreContent.read_json("res://content/core/dialogue/locals_lines.json").get("pass_talk", {}).get("inmate", [])
	assert_gte(lines.size(), 5, "the inmates have lines to mutter")


func test_every_bed_has_crops_and_the_terraces_are_plumbed() -> void:
	var farm: Dictionary = _garden.get("farm", {})
	assert_false(farm.is_empty(), "the garden's station block carries its farm numbers")
	var f := FarmDressing.new(farm)
	var beds := _boxes("bed")
	assert_eq(beds.size(), 8, "eight hydro beds")
	for b in beds:
		var n := f.add_bed(_v(b.min), _v(b.max), str(b.get("crop", "low")), str(b.id))
		assert_gt(n, 40, "%s (%s) is planted" % [b.id, b.get("crop", "")])
	var kinds := {}
	for b in beds:
		kinds[str(b.get("crop", ""))] = true
	assert_eq(kinds.keys().size(), 2, "leafy rows and trellised vines")
	var ramps: Array = []
	for b in _field.town.boxes:
		if str(b.get("zone", "")) == "dome_garden" and str(b.kind) == "ramp":
			ramps.append([_v(b.min), _v(b.max)])
	var terraces := _boxes("terrace")
	assert_eq(terraces.size(), 4, "every terrace carries a pipe")
	for b in terraces:
		f.add_terrace(_v(b.min), _v(b.max), str(b.get("face", "")), ramps)
	assert_gt(f.pipe_m, 300.0, "irrigation header along the terraces")
	for b in _boxes("tank"):
		f.add_tank(_v(b.min), _v(b.max))
	for b in _boxes("harvest"):
		f.add_harvest(_v(b.min), _v(b.max), str(b.get("style", "")), str(b.id))
	assert_eq(f.tanks, 8, "a water tank at each terrace's ends")
	assert_gt(f.carts, 1, "harvest carts")
	assert_gt(f.crates, 1, "harvest crates")
	assert_lt(f.vertex_count(), 400000, "the whole farm stays a modest mesh (render rule 3)")
	var root := Node3D.new()
	add_child_autofree(root)
	assert_eq(f.commit(root, LookMaterials.new()), 8, "one mesh per material")


func test_the_homes_are_numbered_bunkhouses() -> void:
	var homes := (_field.town.boxes as Array).filter(func(b): return str(b.get("zone", "")) == "dome_garden" and b.has("look"))
	assert_eq(homes.size(), 6, "six bunkhouses")
	for b in homes:
		assert_eq(str(b.look), "bunkhouse", "%s is a bunkhouse" % b.id)
	var kit := TownBuildings.new(LookMaterials.new(), null)
	for b in homes:
		assert_true(kit.build(b), "the kit draws %s" % b.id)
	assert_eq(int(kit.built.get("bunkhouse", 0)), 6, "drawn as bunkhouses")
	var root := Node3D.new()
	add_child_autofree(root)
	assert_gt(kit.flush(root), 0, "batched into meshes")


func test_yard_guards_stand_on_the_field_fronts_posts() -> void:
	var posts: Array = Territory.barracks_posts("field")
	var mine: Array = []
	for m in _field.town.markers:
		if str(m.get("role", "")) == "trooper_post" and _in_garden(m.pos):
			mine.append(str(m.id))
			assert_true(posts.has(str(m.id)), "%s changes hands with the field's barracks" % m.id)
			assert_gt(float(m.pos[1]), 1.0, "%s stands up on a terrace" % m.id)
	assert_gte(mine.size(), 3, "guard posts over the farm")
	for id in mine:
		assert_ne(Territory.barracks_local(id, "field"), "", "the locals' guards take %s after the takeover" % id)
