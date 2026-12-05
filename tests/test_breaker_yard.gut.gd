extends GutTest
## Issue #1015: AZ-406's salvage dome is the Remnant work prison's breaker yard. A
## big piece of hull lies face down, torn open toward the gate, with decks inside;
## a tall scaffold at its open side has a ladder you climb to the top and bridges
## onto the decks; grey inmates work high up, some cutting with sparks; yard guards
## stand on the field front's posts.

const BreakerYard := preload("res://src/systems/planets/breaker_yard.gd")
const Layout := preload("res://src/systems/planets/breaker_yard_layout.gd")
const Ladders := preload("res://src/systems/world/ladders.gd")
const TownLayoutScript := preload("res://src/systems/world/town_layout.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const PID := "scatter_field"
const INMATES := ["field_inmate", "field_inmate_tall", "field_inmate_stocky"]

var _field: Dictionary
var _dome: Dictionary


func before_all() -> void:
	_field = PlanetGen.build(PID)
	for w in _field.town.station.domes:
		if str(w.id) == "salvage":
			_dome = w


func after_each() -> void:
	Ladders.clear()


func _boxes(draw: String) -> Array:
	return (_field.town.boxes as Array).filter(func(b): return str(b.get("zone", "")) == "dome_salvage" and str(b.get("draw", "")) == draw)


func _yard() -> BreakerYard:
	var cv: Array = _dome.center
	var gv: Array = _dome.gate
	return BreakerYard.new(_dome.hull, Vector3(float(cv[0]), 0.0, float(cv[2])), Vector2(float(gv[0]), float(gv[1])))


## A floor box of the yard (or the dome's own floor at 0) whose top is at y under (x, z).
func _floor_under(p: Vector3, tol := 0.15) -> Dictionary:
	for b in _field.town.boxes:
		if str(b.get("zone", "")) != "dome_salvage" or str(b.kind) != "floor":
			continue
		var mn: Array = b.min
		var mx: Array = b.max
		if absf(float(mx[1]) - p.y) < tol and p.x >= float(mn[0]) - 0.05 and p.x <= float(mx[0]) + 0.05 \
				and p.z >= float(mn[2]) - 0.05 and p.z <= float(mx[2]) + 0.05:
			return b
	return {}


static func _touch(a: Dictionary, b: Dictionary) -> bool:
	return float(a.min[0]) <= float(b.max[0]) + 0.05 and float(b.min[0]) <= float(a.max[0]) + 0.05 \
		and float(a.min[2]) <= float(b.max[2]) + 0.05 and float(b.min[2]) <= float(a.max[2]) + 0.05


func test_the_field_town_passes_its_layout_checks() -> void:
	var t := TownLayoutScript.new()
	t.load_from_dict(_field.town)
	assert_eq(t.validate(), [], "the dock town builds (TownDemo never builds a town that fails these)")


func test_the_hull_lies_open_with_walkable_decks_reached_from_the_scaffold() -> void:
	assert_false(_dome.is_empty(), "the field's port has its salvage dome")
	assert_true(_dome.has("hull"), "it carries its breaker yard's hull")
	assert_eq(_boxes("wreck").size(), 0, "the old closed hull tube is gone")
	var decks := _boxes("deck")
	var bridges := _boxes("bridge")
	var scaffold := _boxes("scaffold")
	var heights := {}
	for d in decks:
		assert_eq(str(d.kind), "floor", "%s is a floor you walk" % d.id)
		heights[snappedf(float(d.max[1]), 0.1)] = true
	assert_eq(heights.keys().size(), 4, "decks at four heights inside the hull")
	for y in heights:
		var reached := false
		for br in bridges:
			if absf(float(br.max[1]) - float(y)) > 0.1:
				continue
			var to_deck := decks.any(func(d): return absf(float(d.max[1]) - float(y)) < 0.1 and _touch(br, d))
			var to_scaffold := scaffold.any(func(s): return absf(float(s.max[1]) - float(y)) < 0.1 and _touch(br, s))
			reached = reached or (to_deck and to_scaffold)
		assert_true(reached, "a bridge from the scaffold reaches the deck at %s m" % y)
	assert_gte(_boxes("hull_wall").size(), 4, "the plating behind the decks stops you walking into it")


func test_a_ladder_climbs_the_scaffold_to_the_top_and_is_registered() -> void:
	var lay := Layout.layout(_dome.hull)
	var top := float(lay.top)
	assert_gte(top, 25.0, "the scaffold is very high")
	var yard := _yard()
	var anchor := Node3D.new()
	add_child_autofree(anchor)
	var specs := yard.ladder_specs()
	for s in specs:
		Ladders.add(anchor, s)
	assert_eq(Ladders.count(), specs.size(), "every ladder is in the registry")
	var long := false
	var reach := {}
	for s in specs:
		var w := Ladders.world_of(s, anchor.global_transform)
		var foot: Vector3 = w.foot
		assert_false(Ladders.near(foot + Vector3(0, 0.5, 0), 1.0).is_empty(), "the ladder at %s is found at its foot" % foot)
		var stand := Ladders.stand_at(w, 0.0)
		assert_true(foot.y < 0.05 or not _floor_under(Vector3(stand.x, foot.y, stand.z)).is_empty(),
			"you stand on a floor at the foot of the ladder at %s" % foot)
		var out := Ladders.exit_at(w)
		assert_false(_floor_under(out).is_empty(), "the ladder from %s m lets you off onto a floor at %s m" % [foot.y, out.y])
		reach[snappedf(out.y, 0.1)] = true
		if foot.y < 0.05 and absf(out.y - top) < 0.1:
			long = true
	assert_true(long, "one ladder goes from the floor straight to the top")
	for y in (lay.ladders as Array).map(func(l): return snappedf(float(l.foot.y) + float(l.h), 0.1)):
		assert_true(reach.has(y), "level %s m is reached by a ladder" % y)


func test_inmates_work_high_up_some_cutting() -> void:
	var high := 0
	var seen := {}
	for m in _field.town.markers:
		var who := str(m.get("soldier", ""))
		if not who in INMATES:
			continue
		var p := Vector3(float(m.pos[0]), float(m.pos[1]), float(m.pos[2]))
		if p.distance_to(Vector3(float(_dome.center[0]), p.y, float(_dome.center[2]))) > float(_dome.radius):
			continue
		seen[who] = true
		if p.y > 20.0:
			high += 1
			assert_false(_floor_under(p).is_empty(), "%s stands on a deck or the scaffold, %s m up" % [m.id, p.y])
	assert_gte(high, 3, "inmates more than 20 m up")
	assert_eq(seen.size(), 3, "all three inmate bodies work the yard")
	var cutters: Array = (_field.town.markers as Array).filter(func(m): return bool(m.get("profile", {}).get("welds", false)))
	assert_gte(cutters.size(), 3, "inmates cutting the hull")
	var up := cutters.filter(func(m): return float(m.pos[1]) > 5.0)
	assert_gte(up.size(), 3, "cutting up on the decks")
	# A cutter as TownDemo makes one: the profile with the marker's laid over it.
	var m: Dictionary = cutters[0]
	var soldier: Dictionary = CoreContent.shared().get_soldier(str(m.soldier)).duplicate(true)
	soldier.merge(m.profile, true)
	var n := NpcBody.new()
	n.setup(soldier, Vector3.ZERO, 0.0, LookMaterials.new())
	add_child_autofree(n)
	assert_not_null(n.welder, "%s holds a plasma welder" % m.id)
	assert_not_null(n.weld_fx, "with sparks on its nozzle")
	assert_eq(str(n.weld_fx.get_parent().name), "Nozzle", "the sparks come off the torch's tip")
	n._tick_weld(0.0, Vector3(0, 0, 500))
	assert_false(n.weld_fx.on, "the sparks are off when you're far away")
	n._tick_weld(0.0, Vector3(0, 1.5, 3))
	assert_true(n.weld_fx.on, "and fly when you're near")
	n.command.crouch = true
	n._tick_weld(0.0, Vector3(0, 1.5, 3))
	assert_false(n.weld_fx.on, "and stop when they crouch at an alarm")
	var plain := NpcBody.new()
	plain.setup(CoreContent.shared().get_soldier("field_inmate"), Vector3.ZERO, 0.0, LookMaterials.new())
	add_child_autofree(plain)
	assert_null(plain.welder, "the other inmates have their hands free")


func test_the_hull_is_drawn_gnarly_and_stays_a_modest_mesh() -> void:
	var yard := _yard()
	yard.build()
	for b in _boxes("scrap"):
		yard.add_scrap(Vector3(float(b.min[0]), float(b.min[1]), float(b.min[2])),
			Vector3(float(b.max[0]), float(b.max[1]), float(b.max[2])), str(b.get("style", "")))
	assert_gt(yard.plates, 60, "plated round the arch")
	assert_gt(yard.ribs, 6, "ribs where plates are gone")
	assert_gt(yard.hanging, 5, "plates hanging off the decks")
	var kinds := {}
	for b in _boxes("scrap"):
		kinds[str(b.style)] = true
	assert_eq(kinds.keys().size(), 3, "cut plates on pallets, scrap bins and carts")
	assert_eq(yard.props, _boxes("scrap").size(), "every prop is drawn")
	assert_lt(yard.vertex_count(), 200000, "the yard stays a modest mesh (render rule 3)")
	var root := Node3D.new()
	add_child_autofree(root)
	var made := yard.commit(root, LookMaterials.new())
	assert_lte(made, 12, "one mesh per material")


func test_yard_guards_stand_on_the_field_fronts_posts() -> void:
	var posts: Array = Territory.barracks_posts("field")
	var mine := 0
	var up := 0
	for m in _field.town.markers:
		if str(m.get("role", "")) != "trooper_post" or not str(m.id).begins_with("field_trooper_salvage"):
			continue
		mine += 1
		assert_true(posts.has(str(m.id)), "%s changes hands with the field's barracks" % m.id)
		assert_ne(Territory.barracks_local(str(m.id), "field"), "", "the locals' guards take %s after the takeover" % m.id)
		if float(m.pos[1]) > 1.0:
			up += 1
			assert_false(_floor_under(Vector3(float(m.pos[0]), float(m.pos[1]), float(m.pos[2]))).is_empty(), "%s stands on the scaffold" % m.id)
	assert_eq(mine, 3, "guard posts in the yard")
	assert_gte(up, 2, "guards up the scaffold")
