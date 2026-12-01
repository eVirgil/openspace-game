extends GutTest
## Issue #939: every job is for the planet you are on. One gate on the board
## (WorldState.job_town: a job belongs to a town, and open_jobs only offers the
## jobs of the town you stand in), targets on the planet's own outposts, and each
## planet's cantina owner talks only about the work on her own board.

const EAST := "station_skimmer_east"          ## the belt's skimmer (the station city's front)
## Every planet with a cantina of its own (the home port's is Oda Vell's card).
const PLANETS := ["grit_station", "cinder_station", "ringed_giant", "port_red", "port_tide", "scatter_field"]


func before_each() -> void:
	WorldState.new_game(WorldState.FREEPLAY)
	GameFlow.reset()


func after_each() -> void:
	WorldState._board = []                    # reload the board (a test adds a job to it)
	GameFlow.reset()


func after_all() -> void:
	WorldState.reset()


func _owner(pid: String) -> NpcBrain:
	return NpcBrain.new(null, PlanetOwner.card(PlanetGen.build(pid)))


## The planet a place (an outpost, a station place, a town) is on.
func _planet_of_place(id: String) -> String:
	if id.ends_with("_town") or id == "port_town":
		for p in PLANETS:
			if str(PlanetGen.build(p).get("town_id", "")) == id:
				return p
		return PlanetGen.home_id() if id == "port_town" else "?" + id
	var f := Territory.front_of(id)
	var pl := str(Territory.front(f).get("planet", ""))
	return pl if pl != "" else PlanetGen.home_id()


## The planet job `j` (as the board offers it) sends you to.
func _target_planet(j: Dictionary) -> String:
	match str(j.get("kind", "")):
		"smuggle":
			return _planet_of_place(str(j.get("location", "")))
		"bounty":
			return _planet_of_place(str(WorldState.bounty.get("outpost", "")))
		"supply":
			return _planet_of_place(Territory.supply_target())
		"heist":
			return _planet_of_place(Heist.offer_outpost(j))
		"field":
			return str(j.get("planet", ""))
	return GameFlow.current_planet_id()


func test_every_owner_offers_only_her_own_planets_work() -> void:
	for pid in PLANETS:
		GameFlow.planet_id = pid
		var here := WorldState.current_town_id()
		for j in _owner(pid).my_jobs("confidant"):
			assert_eq(WorldState.job_town(j), here, "%s's owner offers %s: a job of her own town" % [pid, j.id])
			assert_eq(_target_planet(j), pid, "%s's owner offers %s: its target is on %s" % [pid, j.id, pid])


func test_the_tide_owner_never_sends_you_off_her_planet() -> void:
	GameFlow.planet_id = "port_tide"
	for i in 5:                               # a fresh bounty each time
		WorldState.bounty = {}
		for j in _owner("port_tide").my_jobs("confidant"):
			assert_eq(_target_planet(j), "port_tide", "asked for work, she offers %s on her own sea" % j.id)


## The leak the issue names: a new job kind with no filter of its own.
func test_a_new_kind_of_job_is_local_without_its_own_filter() -> void:
	WorldState.board().append({ "id": "j_test_courier", "kind": "courier", "location": "port_town",
		"title": "A parcel", "text": "Take this parcel across the port.", "requires": {} })
	GameFlow.planet_id = "port_tide"
	assert_false(_owner("port_tide").my_jobs("confidant").any(func(j): return str(j.id) == "j_test_courier"),
		"the port's courier job is not on the tide owner's board")
	GameFlow.planet_id = ""
	assert_true(WorldState.open_jobs("confidant").any(func(j): return str(j.id) == "j_test_courier"),
		"it is on the port's own board")


func test_the_supply_run_never_points_at_another_planets_outpost() -> void:
	var far := "remnant_outpost_far"
	# Issue #941 (the chain): an outpost is taken only once its barracks fall, and the
	# locals' hold runs down only while the Remnant hold them, so hold both the way a
	# save from before the chain does (test_territory's _old_hold).
	for id in [far, EAST]:
		WorldState.control[id] = { "owner": Territory.LOCALS, "hold": Territory.n("hold_s", 900.0) }
	Territory._sync_flags()
	Territory.tick(Territory.n("hold_s", 900.0) - Territory.n("supply_warn_s", 420.0) + 1.0)
	assert_true(Quests.toggle_waypoint(Territory.quest_id(far)), "pointed at the desert outpost's resupply")
	GameFlow.planet_id = "ringed_giant"
	assert_eq(Territory.supply_target(), EAST, "the station city's run is still the belt's skimmer")


## Her card talks up only the kinds of work her board has.
func test_each_owner_talks_only_about_work_on_her_board() -> void:
	var words := { "smuggle": "smuggling run", "bounty": "contract" }
	for pid in PLANETS:
		GameFlow.planet_id = pid
		var card := PlanetOwner.card(PlanetGen.build(pid))
		var talk := (str(card.get("identity", "")) + " " + str(card.get("people", "")) + " " + " ".join(card.get("rules", []))).to_lower()
		var kinds := {}
		for j in _owner(pid).my_jobs("confidant"):
			kinds[str(j.get("kind", ""))] = true
		for k in words:
			if talk.contains(words[k]):
				assert_true(kinds.has(k), "%s's owner talks about %s work, and it is on her board" % [pid, k])
		assert_false(str(card.get("people", "")).to_lower().contains("send"),
			"%s's owner does not send anyone off to the desert port's Oda" % pid)


func test_the_tide_owners_town_is_the_tide_town() -> void:
	GameFlow.planet_id = "port_tide"
	var town := str(PlanetOwner.card(PlanetGen.build("port_tide")).get("world_text", {}).get("town", "")).to_lower()
	assert_false(town.contains("no air"), "the tide town is open to the sea air")
	assert_false(town.contains("dome"), "it has no domes")
	assert_true(town.contains("sea") or town.contains("water"), "it stands on the sea")
