class_name Objective
extends RefCounted
## What to do next, and where (the HUD's objective pointer), and every job you
## have on (the job log on I). Pure and static, like Story: it only reads
## WorldState and the content, and never rolls a job or moves the story on.
##
## Most urgent first: a bounty to collect, a bounty to hunt, contraband to sell,
## a drop to find, supplies for the locals (issue #187), then what the story's
## chapter wants (home planet only), then (issue #327) a cruiser of this planet
## that is not the story's and not yet taken: its bay, then its general.
##
## A target is a word the town scene turns into a place (ObjectiveHud.where):
## npc:<marker>, marker:<marker>, drop:<marker>, range, remote, pad, outpost:<location
## id>, cruiser, droid_post, and the F11 map's map:<x>,<z> and planet:<id>.
## Issue #251: the drop's target is a spot near it (within WorldState.DROP_NEAR,
## its area's marker until the drop is placed), not the exact spot: the last few
## metres are still a search. The general's run takes its goods to him, not the fence.
##
## Every line: content/core/story/main.json "objectives".

const VENDOR_DIR := "res://content/core/vendors"

static var _vendors: Array = []


static func cfg() -> Dictionary:
	return Story.data().get("objectives", {})


static func line(key: String) -> String:
	return str(cfg().get(key, ""))


static func home() -> bool:
	return GameFlow.current_planet_id() == PlanetGen.home_id()


## Most urgent first, for when the player has not picked one in the Ledger.
const AUTO := ["bounty", "heist", "field", "smuggle", "supply", "story", "cruiser"]     ## issue #310: a heist on before the drops


## { text, target, key } for the pointer, or {} when there is nothing to point at.
## Issue #201: an optional quest whose waypoint the player switched on comes first,
## and before it a waypoint set on the F11 map (GlobeMap; only one is ever on).
## Then the job the player made the waypoint in the Ledger (pin), then the most
## urgent (AUTO). `key` names the job log entry it is ("map" for the F11 map's).
## Nothing at all while the opening landing is still to play out (WorldState.opening_due:
## the autopilot bringing the ship down, until E gets you out).
## Issue #611: set by a race while you race it: { text, target: "race:<course>:<gate>", key }.
static var race: Dictionary = {}
## Issue #1104: a street event's runner while you chase them: { text, target: "street:thief", key }.
static var street: Dictionary = {}
## Issue #711: metres from the player to the bounty's outpost while its officer is
## out there (RemnantOutposts sets it each tick; INF otherwise). Within the bounty
## data's mark_near_m the pointer moves from the outpost to the officer.
static var bounty_dist := INF
## Issue #902: set by a cruiser's boss fight while its boss's shield is up:
## { text, target: "cruiser:bank", key } (the nearest bank still to cut), {} otherwise.
static var boss: Dictionary = {}


static func current() -> Dictionary:
	if WorldState.opening_due():
		return {}                         # the opening landing's shots: no quest line, no waypoint till you get out
	if not race.is_empty():
		return race                       # issue #611: racing, the pointer is the next gate
	if not street.is_empty():
		return street                     # issue #1104: a thief to run down, here and now
	var mark := GlobeMap.waypoint()
	if not mark.is_empty():
		mark["key"] = "map"
		return mark
	var quest := Quests.waypoint()
	if not quest.is_empty():
		return quest
	if WorldState.objective_pin != "":
		var mine := of(WorldState.objective_pin)
		if str(mine.get("target", "")) == "":
			var far := away(WorldState.objective_pin)     # on another planet: lead there first
			if not far.is_empty():
				return far
		if not mine.is_empty():
			return mine
		WorldState.objective_pin = ""     # done or gone: back to the most urgent
	for k in AUTO:
		var o := of(k)
		if not o.is_empty():
			return o
	return {}


## One job's { text, target, key }, or {} when it is not on (here): "bounty",
## "heist" (issue #310), "smuggle", "supply", "story" or "job:<board id>" (a board
## job with a "target").
static func of(key: String) -> Dictionary:
	var o := {}
	match key:
		"bounty":
			o = _bounty()
		"heist":
			o = Heist.objective()
		"smuggle":
			o = _smuggle()
		"supply":
			var to := Territory.supply_out()
			if to != "" and Territory.front_of(to) == Territory.here():     # issue #886: a skimmer's, on the giant
				o = { "text": Territory.line("objective") % Story.outpost_label(to), "target": "outpost:" + to }
		"story":
			o = chapter_objective() if home() else {}
		"cruiser":
			o = other_cruiser()
		"field":
			# Issue #880: the asteroid field's job on (FieldWorld), where it says.
			if not FieldWorld.goal.is_empty() and FieldWorld.goal.get("at", Vector3.INF) != Vector3.INF:
				o = { "text": str(FieldWorld.goal.text), "target": "field" }
		_:
			if key.begins_with("job:"):
				o = _job(key.substr(4))
	if not o.is_empty():
		o["key"] = key
	return o


## Whether the Ledger can make `key` the waypoint: it is on, and somewhere here,
## or on another planet (the pointer leads to that planet first: away()).
static func can_pin(key: String) -> bool:
	return str(of(key).get("target", "")) != "" or not away(key).is_empty()


## Make job `key` the waypoint (the F11 map's and any quest's go: one pointer at a
## time), or, when it already is, hand the pointer back to the most urgent.
static func pin(key: String) -> bool:
	if WorldState.objective_pin == key and GlobeMap.waypoint().is_empty() and Quests.waypoint().is_empty():
		WorldState.objective_pin = ""
		return false
	if not can_pin(key):
		return false
	WorldState.objective_pin = key
	GlobeMap.clear_waypoint()
	for k in WorldState.quests:
		WorldState.quests[k].waypoint = false
	return true


## The key of the entry the pointer is on now ("" = nothing).
static func current_key() -> String:
	return str(current().get("key", ""))


static func _bounty() -> Dictionary:
	var b := WorldState.bounty
	var here := WorldState.bounty_town() == WorldState.current_town_id()   # its outposts and its fence are on this planet
	if WorldState.bounty_collectable() and here:
		var fence := fence_marker(true)
		return { "text": line("collect") % str(b.name), "target": "marker:" + fence if fence != "" else "" }
	if WorldState.bounty_collectable() and b.has("job"):
		# Issue #901: a career's hit is paid in its giver's town.
		return { "text": line("collect_fly") % [WorldState.town_label(WorldState.bounty_town()), str(b.name)], "target": "" }
	if not WorldState.bounty_target().is_empty():
		var where := Story.outpost_label(str(b.outpost))
		if b.has("job") and not Territory.is_station(str(b.outpost)) \
				and str(Territory.front(Territory.front_of(str(b.outpost))).get("planet", "")) == GameFlow.current_planet_id():
			here = true                    # issue #901: a career's hit on this planet's outposts, taken elsewhere
		elif b.has("job"):
			return { "text": line("hunt_fly") % [str(b.name), where], "target": "" }
		if not here:
			return { "text": line("hunt_away") % [str(b.name), where], "target": "" }
		var close := bounty_dist <= float(Story.bounty_cfg().get("mark_near_m", 200.0))
		return { "text": line("hunt") % [str(b.name), where], "target": "npc:bounty" if close else "outpost:" + str(b.outpost) }
	return {}


static func _smuggle() -> Dictionary:
	if WorldState.carrying_contraband() and not Heist.holding():     # a heist's flasks are the heist's
		if for_general():
			return { "text": line("general_bring"), "target": "npc:general" }
		var sell := WorldState.sold_at(WorldState.smuggle)
		if WorldState.smuggle.has("sell_at") and sell != WorldState.current_town_id():
			# Issue #901: a career's drop is sold back in its giver's town, not here.
			return { "text": line("sell_fly") % WorldState.town_label(sell), "target": "" }
		var fence := fence_marker()
		return { "text": line("sell"), "target": "marker:" + fence if fence != "" else "" }
	var drop := WorldState.smuggle_drop()
	if not drop.is_empty() and str(drop.location) == WorldState.current_town_id():
		var hint := str(WorldState.smuggle.get("hint", ""))
		return { "text": run_line("drop") % hint, "target": "drop:" + str(drop.marker) }
	if not drop.is_empty() and str(WorldState.smuggle.get("place", "")) != "":
		# Issue #901: the drop lies in another town of the system: fly there first.
		return { "text": line("drop_fly") % [str(WorldState.smuggle.place), str(WorldState.smuggle.get("hint", ""))], "target": "" }
	return {}


## A board job taken and not done that names a place ("target"; home planet only).
static func _job(id: String) -> Dictionary:
	if str(WorldState.jobs_taken.get(id, "")) != "active" or not home():
		return {}
	var j := WorldState.job(id)
	var target := str(j.get("target", ""))
	if target == "":
		return {}
	return { "text": str(j.get("objective", j.get("title", id))), "target": target }


## What the story's chapter wants: its own objective once its teller has told
## it, before that "go and talk to them" (the first chapter points at Oda
## from the start: T-89 only says where she is).
## Issue #303: on the dark master's oath, clearing the barracks comes before Oda.
static func chapter_objective() -> Dictionary:
	var c := Story.chapter_cfg()
	if c.is_empty():
		return {}
	var mine: Dictionary = cfg().get("chapters", {}).get(str(c.id), {})
	if str(c.id) == "debrief" and DarkPact.joined() and DarkPact.oath_open():
		mine = cfg().get("chapters", {}).get(DarkPact.QUEST, mine)
		return { "text": DarkPact.fill(str(mine.get("text", ""))), "target": str(mine.get("target", "")) }
	var told := bool(WorldState.story.get("told", false)) or str(c.get("teller", "")) != "cantina_owner"
	var step := Story.current_step(c) if told else {}
	if not step.is_empty():
		return { "text": Story.fill_step(str(step.get("text", ""))), "target": str(step.get("target", "")) }
	var o: Dictionary = mine if told and not mine.is_empty() else cfg().get("teller", {})
	return { "text": str(o.get("text", "")), "target": str(o.get("target", "")) } if str(o.get("text", "")) != "" else {}


## Issue #327: a cruiser here that is not the home one (the belt cruiser by the
## ringed giant's station) and not taken: land in its bay, then (once you have
## walked aboard) kill its general. {} on the home planet, where the story points
## at the home cruiser, and anywhere without one.
static func other_cruiser() -> Dictionary:
	if home():
		return {}
	var world: Dictionary = GameFlow.planet().get("world", {})
	for lm in CruiserHull.landmarks(world):
		var cid := CruiserHull.config_id(lm)
		var c := CruiserHull.data_for(cid)
		if cid == CruiserHull.HOME_ID or c.is_empty() or WorldState.has_flag(str(c.get("flag", ""))):
			continue
		var lines: Dictionary = c.get("lines", {})
		if WorldState.has_flag(str(c.get("id", cid)) + "_boarded"):
			if not boss.is_empty():
				return { "text": str(boss.get("text", "")), "target": str(boss.get("target", "")) }
			return { "text": str(lines.get("objective_general", "%s")) % Story.cruiser_general_name(c), "target": "cruiser:general" }
		# Issue #902: a bay shut without its boarding codes says where to get them.
		var need := str(c.get("dock", {}).get("requires", ""))
		if need != "" and not WorldState.has_flag(need) and not WorldState.has_flag(str(c.get("id", cid)) + "_bay_broken") \
				and str(lines.get("objective_codes", "")) != "":
			return { "text": str(lines.get("objective_codes", "")), "target": str(c.get("dock", {}).get("codes_at", "")) }
		return { "text": str(lines.get("objective_bay", "")), "target": "cruiser:bay" }
	return {}


## Issue #251: the run on is the general's and he is there to take its goods
## (dead or away, the fence still buys them).
static func for_general() -> bool:
	return WorldState.smuggle_to() == "general" and home() and GeneralPost.station() != ""


## A smuggling-run line, in the general's words ("general_<key>") while his run is on.
static func run_line(key: String) -> String:
	return line("general_" + key) if WorldState.smuggle_to() == "general" and cfg().has("general_" + key) else away_line(key)


## A smuggling-run line for a run off the port ("away_<key>": a moon's or the
## station's, with no gate to slip past), else the port's.
static func away_line(key: String) -> String:
	return line("away_" + key) if str(WorldState.smuggle.get("location", "port_town")) != "port_town" and cfg().has("away_" + key) else line(key)


## The marker of the stall that buys contraband in this town (or `town`; with
## `bounties`, the one that pays bounties), or "".
static func fence_marker(bounties: bool = false, town: String = "") -> String:
	var here := town if town != "" else WorldState.current_town_id()
	for v in vendors():
		if str(v.get("location", "")) != here or not "contraband" in v.get("buys", []):
			continue
		if bounties and not bool(v.get("bounties", false)):
			continue
		return str(v.get("marker", ""))
	return ""


static func vendors() -> Array:
	if _vendors.is_empty():
		var da := DirAccess.open(VENDOR_DIR)
		if da != null:
			for f in da.get_files():
				if f.ends_with(".json"):
					var fa := FileAccess.open(VENDOR_DIR + "/" + f, FileAccess.READ)
					var d = JSON.parse_string(fa.get_as_text()) if fa != null else null
					if d is Dictionary:
						_vendors.append(d)
	return _vendors


# ------------------------------------------------------------------ the job log

## The job log, one entry per thing on: [{ title, text, key }], the story first.
## `key` is what of() and pin() take ("" = nothing to point at). Always at least
## one entry (log_none when nothing is on). Your ships and gear upgrades are not
## jobs: the Ledger lists them with what you carry.
static func log_entries() -> Array:
	var out: Array = []
	if home():
		var c := Story.chapter_cfg()
		var say := str(c.get("remind", ""))
		if str(c.get("id", "")) == "debrief" and DarkPact.joined() and DarkPact.oath_open():
			say = str(chapter_objective().get("text", ""))
		if say == "":
			say = str(chapter_objective().get("text", ""))
		var title := line("log_story")
		if str(c.get("title", "")) != "":
			title += ": " + str(c.title).to_upper()
		if not Story.steps(c).is_empty() and bool(WorldState.story.get("told", false)):
			say = step_list(c)
		if say != "":
			out.append({ "title": title, "text": say, "key": "story" })
	var heist := Heist.log_entry()
	if not heist.is_empty():
		out.append(heist)
	var drop := WorldState.smuggle_drop()
	if WorldState.carrying_contraband() and not Heist.holding():
		out.append({ "title": run_line("log_smuggle"), "text": line("general_log_carry") if for_general() else away_line("log_carry"), "key": "smuggle" })
	elif not drop.is_empty():
		out.append({ "title": run_line("log_smuggle"), "key": "smuggle",
			"text": run_line("log_drop") % [WorldState.smuggle_goods_text(), str(WorldState.smuggle.get("hint", ""))] })
	var b := WorldState.bounty
	if not WorldState.bounty_target().is_empty():
		out.append({ "title": line("log_bounty"), "key": "bounty",
			"text": line("log_hunt") % [str(b.name), Story.outpost_label(str(b.outpost)), int(b.pay), str(b.crime)] })
	elif WorldState.bounty_collectable():
		out.append({ "title": line("log_bounty"), "text": line("log_collect") % [str(b.name), int(b.pay)], "key": "bounty" })
	for id in WorldState.jobs_taken:
		if WorldState.jobs_taken[id] == "active":
			var j := WorldState.job(str(id))
			var kind := str(j.get("kind", ""))
			out.append({ "title": str(j.get("title", id)).to_upper(), "text": str(j.get("text", "")),
				"key": kind if kind in ["smuggle", "bounty", "supply"] else "job:" + str(id) })
	if out.is_empty():
		out.append({ "title": "", "text": line("log_none"), "key": "" })
	return out


## A chapter's steps, one a line, the done ones ticked.
static func step_list(c: Dictionary) -> String:
	var rows: Array = []
	for s in Story.steps(c):
		rows.append(line("step_done" if Story.step_done(c, s) else "step_open") + Story.fill_step(str(s.get("text", ""))))
	return "\n".join(rows)


## "Runs sold: 3    Bounties paid: 1"
static func tally() -> String:
	return line("log_tally") % [WorldState.count("smuggle_sold"), WorldState.count("bounties_paid")]


# ------------------------------------------------------------------ elsewhere

static var _town_planets: Dictionary = {}    ## town id -> its planet id ("" = none)
static var _crew_planets: Dictionary = {}    ## race crew id -> the planet it races on


## Where job `key` is (a job log key, "quest:<id>", or "map": the F11 map's
## waypoint): { planet, place }, the planet it is on and the target word for the
## place there ("" = that planet's port). {} when it is not on, or nowhere known.
## Pure, like the rest: the Ledger's "Show on map" and the pointer to another
## planet (away()) read it.
static func site(key: String) -> Dictionary:
	var here := GameFlow.current_planet_id()
	var planet := ""
	var place := ""
	match key:
		"map":
			var w := WorldState.map_waypoint
			if w.is_empty():
				return {}
			planet = str(w.get("planet", here))
			place = str(w.get("target", ""))
			if place.begins_with("planet:"):
				planet = place.get_slice(":", 1)
				place = ""
		"bounty":
			var b := WorldState.bounty
			if WorldState.bounty_collectable():
				var town := WorldState.bounty_town()
				planet = planet_of_town(town)
				var fence := fence_marker(true, town)
				place = "marker:" + fence if fence != "" else ""
			elif not WorldState.bounty_target().is_empty():
				planet = planet_of_outpost(str(b.outpost))
				place = "outpost:" + str(b.outpost)
		"smuggle":
			if WorldState.carrying_contraband() and not Heist.holding():
				if WorldState.smuggle_to() == "general":
					planet = PlanetGen.home_id()
					place = "npc:general"
				else:
					var town := WorldState.sold_at(WorldState.smuggle)
					planet = planet_of_town(town)
					var fence := fence_marker(false, town)
					place = "marker:" + fence if fence != "" else ""
			else:
				var drop := WorldState.smuggle_drop()
				if not drop.is_empty():
					planet = planet_of_town(str(drop.location))
					place = "drop:" + str(drop.marker)
		"heist":
			if Heist.on():
				if Heist.holding():
					var town := Heist.fence_town()
					planet = planet_of_town(town)
					if not WorldState.heist.has("fence") and Heist.pays_to() == "general":
						place = "npc:general"
					else:
						var fence := fence_marker(true, town)
						place = "marker:" + fence if fence != "" else ""
				else:
					planet = planet_of_outpost(Heist.target())
					place = "outpost:" + Heist.target()
		"supply":
			var to := Territory.supply_out()
			if to != "":
				planet = planet_of_outpost(to)
				place = "outpost:" + to
		"story":
			planet = PlanetGen.home_id()
			place = str(chapter_objective().get("target", ""))
		"cruiser", "field":
			if not of(key).is_empty():
				planet = here
				place = str(of(key).get("target", ""))
		_:
			if key.begins_with("job:"):
				var id := key.substr(4)
				if str(WorldState.jobs_taken.get(id, "")) == "active":
					planet = PlanetGen.home_id()
					place = str(WorldState.job(id).get("target", ""))
			elif key.begins_with("quest:"):
				var id := key.substr(6)
				if Quests.state(id) != "open":
					return {}
				var q := Quests.cfg(id)
				place = str(q.get("target", ""))
				planet = str(q.get("planet", "")) if str(q.get("planet", "")) != "" else planet_of_target(place)
	if planet == "":
		return {}
	return { "planet": planet, "place": place }


## The pointer for job `key` while it is on another planet than this one:
## { text, target: "planet:<id>", key, planet, place } ("Contract, on Red Port";
## the planet's system too when it is another's). {} when it is here, not on, or
## nowhere known.
static func away(key: String) -> Dictionary:
	var s := site(key)
	if s.is_empty() or str(s.planet) == GameFlow.current_planet_id():
		return {}
	var p := str(s.planet)
	var name := GlobeMap.planet_name(p)
	var sys := PlanetGen.system_of(p)
	var text := line("pin_away") % [label_of(key), name]
	if sys != PlanetGen.current_system():
		text = line("pin_away_system") % [label_of(key), name, PlanetGen.system_label(sys)]
	return { "text": text, "target": "planet:" + p, "key": key, "planet": p, "place": str(s.place) }


## What job `key` is called on the pointer: its job log title (a quest's title),
## in ordinary case ("Contract", "Story: The Fence").
static func label_of(key: String) -> String:
	var t := ""
	if key.begins_with("quest:"):
		t = str(Quests.cfg(key.substr(6)).get("title", ""))
	else:
		for e in log_entries():
			if str(e.get("key", "")) == key:
				t = str(e.get("title", ""))
				break
	if t == "":
		return key.capitalize()
	return t.capitalize() if t == t.to_upper() else t


## The planet town `town` is on (a planet's "town", else "<planet>_town"), or "".
static func planet_of_town(town: String) -> String:
	if town == "":
		return ""
	if not _town_planets.has(town):
		var found := ""
		var cc = PlanetGen._content()
		for id in cc.planets:
			if town_of_planet(str(id), cc) == town:
				found = str(id)
				break
		_town_planets[town] = found
	return _town_planets[town]


## Planet `id`'s town id (as PlanetGen.build names it).
static func town_of_planet(id: String, cc = null) -> String:
	if cc == null:
		cc = PlanetGen._content()
	var cfg: Dictionary = cc.planets.get(id, {})
	var t := str(cfg.get("town", ""))
	return t if t != "" else id + "_town"


## The planet outpost `id` (or a station deck, or a barracks) is on: its front's
## planet, the home planet for the port's.
static func planet_of_outpost(id: String) -> String:
	if id == "":
		return ""
	var p := str(Territory.front(Territory.front_of(id)).get("planet", ""))
	return p if p != "" else PlanetGen.home_id()


## The planet a quest's target word points into: an outpost's, a race crew's (its
## course's world), else the home planet (the story's quests are all its town's).
static func planet_of_target(target: String) -> String:
	if target == "":
		return ""
	var kind := target.get_slice(":", 0)
	var id := target.get_slice(":", 1)
	if kind == "outpost":
		return planet_of_outpost(id)
	if kind == "crew":
		if not _crew_planets.has(id):     # the crew and course files: read once
			var w := str(RaceCourse.load_course(str(RaceCrew.load_crew(id).get("course", ""))).get("world", ""))
			var cc = PlanetGen._content()
			var found := w if cc.planets.has(w) else ""
			for pid in cc.planets:
				if found == "" and str(cc.planets[pid].get("world", "")) == w:
					found = str(pid)
			_crew_planets[id] = found if found != "" else PlanetGen.home_id()
		return _crew_planets[id]
	return PlanetGen.home_id()
