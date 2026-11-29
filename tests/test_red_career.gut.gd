extends GutTest
## Issue #901: the red port's fixer and her career (bar_board.json careers.red_broker).
## Drops first, hits once three drops are done, heists once two hits are done, and
## last the dark ring station's vault, which pays out the cruiser's boarding codes
## (flag red_cruiser_codes). Every rung is paid by the red port's fence. The home
## system's drops, contracts and heists stay where they were.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const CAREER := "red_broker"
const DROPS := ["j_red_drop_hills", "j_red_drop_tide", "j_red_drop_field"]
const HIT := "j_red_hit"
const HEIST := "j_red_heist"
const RING := "j_red_heist_station"
const RED_JOBS := ["j_red_drop_hills", "j_red_drop_tide", "j_red_drop_field", "j_red_hit", "j_red_heist", "j_red_heist_station"]

var content


func before_each() -> void:
	GameFlow.reset()
	WorldState.reset()
	WorldState.mode = WorldState.FREEPLAY
	WorldState.story = { "chapter": "free", "told": true }
	content = CoreContent.new()
	content.load_from()
	_at("port_red")


func after_each() -> void:
	WorldState.reset()
	GameFlow.reset()


func _at(planet: String) -> void:
	GameFlow.planet_id = planet


func _ids() -> Array:
	return WorldState.open_jobs("stranger").map(func(j): return str(j.get("id", "")))


func _offered(id: String) -> Dictionary:
	for j in WorldState.open_jobs("stranger"):
		if str(j.get("id", "")) == id:
			return j
	return {}


## Take drop job `id` in the red port, fly to where it lies, pick it up, fly back
## and sell it all to the red port's fence. Returns the credits it paid.
func _run(id: String) -> int:
	_at("port_red")
	assert_true(WorldState.accept_job(id), "took " + id)
	var drop := WorldState.smuggle_drop()
	assert_false(drop.is_empty(), "a drop is out")
	_at({ "port_red_town": "port_red", "port_tide_town": "port_tide", "scatter_field_town": "scatter_field" }[str(drop.location)])
	assert_true(WorldState.inventory.pick_up(drop))
	_at("port_red")
	assert_true(WorldState.fence_run_open("port_red_town"), "the red port's fence takes the goods")
	var fence: Dictionary = content.get_vendor("red_port_fence")
	var item: Dictionary = content.get_item(str(drop.item))
	var paid := 0
	for i in int(drop.count):
		paid += WorldState.inventory.sell(str(drop.item), item, fence)
	WorldState.credits += paid
	WorldState.on_contraband_sold()
	return paid


func _rungs_done(drops: int, hits := 0, heists := 0) -> void:
	for i in drops:
		WorldState.bump("career_%s_0" % CAREER)
	for i in hits:
		WorldState.bump("career_%s_1" % CAREER)
	for i in heists:
		WorldState.bump("career_%s_2" % CAREER)


func _room(id: String) -> RemnantOutposts:
	var ro := RemnantOutposts.new()
	autofree(ro)
	var b := { "id": "block", "size": [10, 5.5, 7], "position": [0, 0, 0], "room": {} }
	ro.outposts = [{ "id": id, "label": Story.outpost_label(id), "xf": Transform3D.IDENTITY,
		"room": { "b": b, "lift": 0.0, "stand": OutpostRoom.stand(b) } }]
	return ro


func test_only_the_drops_at_first_and_only_from_the_fixer() -> void:
	var ids := _ids()
	for d in DROPS:
		assert_true(ids.has(d), d + " is offered in the red port")
	for id in [HIT, HEIST, RING]:
		assert_false(ids.has(id), id + " is shut until the rung below is done")
	for home in ["j_smuggle_run", "j_bounty", "j_heist"]:
		assert_false(ids.has(home), home + " is the home system's")
	var fixer := NpcBrain.new(null, "res://content/core/npcs/red_broker_card.json")
	assert_true(fixer.my_jobs("stranger").any(func(j): return str(j.id) == "j_red_drop_tide"), "the fixer offers her drops")
	var oda := NpcBrain.new(null, "res://content/core/npcs/cantina_owner_card.json")
	assert_false(oda.my_jobs("stranger").any(func(j): return RED_JOBS.has(str(j.id))), "the barkeep offers none of them")
	_at("port_tide")
	assert_false(_ids().any(func(i): return RED_JOBS.has(i)), "not on the tide world's board")


func test_a_tide_drop_is_found_on_the_pontoon_and_paid_in_the_red_port() -> void:
	var j := _offered("j_red_drop_tide")
	assert_false(str(j.text).contains("%"), "the text is filled in")
	assert_gt(int(j.pays), 0, "it says what the red fence pays")
	assert_true(WorldState.accept_job("j_red_drop_tide"))
	var drop := WorldState.smuggle_drop()
	assert_eq(str(drop.location), "port_tide_town", "it lies on the tide world")
	assert_eq(str(WorldState.smuggle.get("sell_at", "")), "port_red_town", "and sells in the red port")
	assert_true(Objective.current().get("text", "").contains("the tide port"), "the pointer says where to fly")
	_at("port_tide")
	assert_true(WorldState.inventory.pick_up(drop))
	assert_false(WorldState.fence_run_open("port_tide_town"), "the tide port's fence is not the one")
	_at("port_red")
	var before := WorldState.credits
	WorldState.smuggle.out = true
	assert_true(WorldState.fence_run_open("port_red_town"))
	var fence: Dictionary = content.get_vendor("red_port_fence")
	var item: Dictionary = content.get_item(str(drop.item))
	for i in int(drop.count):
		WorldState.credits += WorldState.inventory.sell(str(drop.item), item, fence)
	WorldState.on_contraband_sold()
	assert_gt(WorldState.credits - before, 0, "paid")
	assert_eq(WorldState.career_done(CAREER, 0), 1, "one drop on the first rung")


func test_three_drops_open_the_hits() -> void:
	var paid := 0
	for d in DROPS:
		assert_false(WorldState.career_rung_open(CAREER, 1), "hits shut before the third drop")
		paid += _run(d)
	assert_true(paid >= 300, "drops pay a few hundred (%d)" % paid)
	assert_true(WorldState.career_rung_open(CAREER, 1), "three drops: the hits open")
	assert_false(WorldState.career_rung_open(CAREER, 2), "the heists are still shut")
	assert_true(_ids().has(HIT), "a hit is offered")


func test_a_hit_at_the_tide_reef_is_paid_in_the_red_port() -> void:
	_rungs_done(3)
	var j := _offered(HIT)
	assert_false(j.is_empty(), "the hit is offered")
	assert_true(str(j.text).contains(Story.outpost_label("remnant_outpost_tide_reef")), "the first is at the tide port's reef")
	assert_true(str(j.text).contains("fence by my bar"), "in the fixer's words")
	var pay := int(j.pays)
	assert_between(pay, 900, 1400, "about a thousand")
	assert_true(WorldState.accept_job(HIT))
	assert_eq(str(WorldState.bounty_target().outpost), "remnant_outpost_tide_reef")
	assert_eq(WorldState.bounty_town(), "port_red_town", "the red port's fence pays it")
	WorldState.on_bounty_killed()
	assert_true(WorldState.bounty_pays_at(content.get_vendor("red_port_fence")))
	assert_false(WorldState.bounty_pays_at(content.get_vendor("fence")), "not the home fence")
	var before := WorldState.credits
	assert_eq(WorldState.collect_bounty(), pay)
	assert_eq(WorldState.credits - before, pay)
	assert_eq(WorldState.career_done(CAREER, 1), 1)
	var next := _offered(HIT)
	assert_false(next.is_empty(), "another name")
	assert_false(str(next.text).contains(Story.outpost_label("remnant_outpost_tide_reef")), "never the same outpost twice running")


func test_two_hits_open_the_heists_and_a_vault_pays_with_the_bonus() -> void:
	_rungs_done(3, 1)
	assert_false(WorldState.career_rung_open(CAREER, 2))
	_rungs_done(0, 1)
	assert_true(WorldState.career_rung_open(CAREER, 2), "two hits: the heists open")
	var j := _offered(HEIST)
	assert_false(j.is_empty(), "a heist is offered")
	assert_false(_ids().has(RING), "the ring station waits for a vault")
	assert_true(WorldState.accept_job(HEIST))
	var id := Heist.target()
	assert_true(id.begins_with("remnant_outpost_red_") or id.begins_with("remnant_outpost_tide_"), "a red system outpost (%s)" % id)
	var ro := _room(id)
	var at := ro.console_point(ro.outposts[0])
	var state := ""
	for i in 51:
		state = ro.hack_step(0.1, true, at)
	assert_eq(state, "started")
	for i in 599:
		state = ro.hack_step(0.1, false, at)
	assert_eq(state, "running")
	assert_eq(ro.hack_step(0.2, false, at), "done", "breached")
	WorldState.inventory.pick_up(Heist.stash_entry())
	_at("port_tide")
	assert_false(Heist.collectable("fence"), "only the red port's fence pays it")
	_at("port_red")
	assert_true(Heist.collectable("fence"))
	var each := Inventory.sell_price(WorldState._item("refined_quantonium"), WorldState._fence("port_red_town"))
	var before := WorldState.credits
	var p := Heist.collect("fence")
	assert_eq(int(p.gross), 15 * each, "the red fence's price for the flasks")
	assert_eq(WorldState.credits - before, 15 * each - int(p.cut) + 1500, "less the crew's cut, plus the fixer's bonus")
	assert_true(WorldState.credits - before >= 2000, "a few thousand")
	assert_true(WorldState.career_rung_open(CAREER, 3), "one vault: the ring station opens")
	assert_true(_ids().has(RING))


func test_the_ring_station_vault_pays_the_boarding_codes_once() -> void:
	_rungs_done(3, 2, 1)
	var j := _offered(RING)
	assert_false(j.is_empty())
	assert_false(str(j.text).contains("%"))
	assert_true(WorldState.accept_job(RING))
	assert_eq(Heist.target(), "station_dark_station", "the dark ring station's Remnant deck")
	assert_true(Heist.on_hacked("station_dark_station", Story.outpost_label("station_dark_station")), "its vault breached")
	WorldState.inventory.pick_up(Heist.stash_entry())
	assert_false(WorldState.has_flag("red_cruiser_codes"))
	var before := WorldState.credits
	Heist.collect("fence")
	assert_true(WorldState.credits - before >= 5000, "the big one (%d)" % (WorldState.credits - before))
	assert_true(WorldState.has_flag("red_cruiser_codes"), "the boarding codes")
	assert_false(_ids().has(RING), "once only")
	assert_true(_ids().has(HEIST), "the plain vaults go on")


func test_rungs_are_saved_with_the_world() -> void:
	_rungs_done(3, 1)
	var saved := WorldState.to_save()
	WorldState.reset()
	assert_false(WorldState.career_rung_open(CAREER, 1))
	WorldState.from_save(saved)
	assert_true(WorldState.career_rung_open(CAREER, 1), "hits still open after a load")
	assert_eq(WorldState.career_done(CAREER, 1), 1)


func test_the_home_board_is_untouched() -> void:
	_rungs_done(3, 2, 1)
	_at("")
	var ids := _ids()
	assert_false(ids.any(func(i): return RED_JOBS.has(i)), "no red job on a home board")
	assert_true(ids.has("j_smuggle_run"), "the home drop still runs")
	assert_true(ids.has("j_heist"), "and the home heist")
	assert_true(WorldState.accept_job("j_smuggle_run"))
	assert_eq(str(WorldState.smuggle.get("sell_at", "")), "port_town", "sold at the home fence")


## In the scene: the dark ring station over the red port builds its Remnant deck
## with a vault in the control room, and the career's last heist breaches it there.
func test_the_ring_station_vault_stands_in_its_control_room() -> void:
	_rungs_done(3, 2, 1)
	assert_true(WorldState.accept_job(RING))
	GameFlow.reset()
	GameFlow.resumed = true
	GameFlow.planet_id = "port_red"
	GameFlow.change_scene = func(_p: String) -> void: pass
	var t = preload("res://scenes/town_demo.gd").new()
	t.use_look = false
	t.npc_brains = false
	add_child_autofree(t)
	var s = null
	for i in 120:
		for st in t.stations:
			if str(st.id) == "dark_station":
				s = st
		if s != null:
			break
		await wait_physics_frames(1)
	assert_not_null(s, "the dark station is built")
	if s == null or s.remnant == null:
		return
	var v: StationVault = s.remnant.vault
	assert_not_null(v, "its deck has a vault")
	assert_eq(v.place(), "station_dark_station")
	var at := v.stand_point()
	assert_true(at.is_finite(), "in the control room")
	assert_eq(v.step(0.1, false, at + Vector3(30, 0, 0)), "", "out of reach from the corridor")
	assert_eq(v.step(0.1, false, at, false), "no_welder")
	var state := ""
	for i in 51:
		state = v.step(0.1, true, at)
	assert_eq(state, "started", "the breach starts at the vault")
