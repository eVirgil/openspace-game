class_name PlanetOwner
extends RefCounted
## Issue #75: the cantina owner of a generated planet, a new iteration of Oda.
## Oda's own card (content/core/npcs/cantina_owner_card.json: her voice, drinks,
## actions, canned lines) with:
##
##   - a last name from the name generator: the last word of a person_drift name
##     the name book gives this planet's owner (so it never changes, and nothing
##     else gets it)
##   - the planet's and the town's names (and the kind of planet) in her prompt
##   - her own card id, cantina_owner_<planet id>: her own brain, relationship,
##     save entry and transcripts; nothing is shared with the port's Oda or any
##     other planet's
##   - no secrets of the port's, and rules that point at this town's landmarks
##
## Texts: content/core/npcs/planet_owner.json.

const TEMPLATE := "res://content/core/npcs/cantina_owner_card.json"
const CFG := "res://content/core/npcs/planet_owner.json"


static func card_id(planet_id: String) -> String:
	return "cantina_owner_" + planet_id


## True for a planet whose town is a space station (its config's station_town).
static func is_station(planet: Dictionary) -> bool:
	return (planet.get("cfg", {}) as Dictionary).has("station_town") or str(planet.get("town", {}).get("kind", "")) == "station"


## True for a town of domes round a landing pit (the moons'), where the club fills
## the main dome; the others are walled towns with a cantina on the street.
static func is_domed(planet: Dictionary) -> bool:
	var st = planet.get("town", {}).get("station", {})
	return st is Dictionary and (st as Dictionary).has("domes")


## Issue #939: the kinds of work her board has in her own town (WorldState.job_town),
## in the board's order: the smuggling run of her town, a contract where her
## planet has Remnant outposts of its own and no fixer works the town (a career's
## town), the supply run where her front runs its own clock, the field's jobs.
## What her card says she gives, so she never talks up work that is not there.
static func work_kinds(planet: Dictionary) -> Array:
	var pid := str(planet.get("id", ""))
	var town := str(planet.get("town_id", ""))
	var front := Territory.front_for_planet(pid)
	var own_outposts := front != Territory.HOME and not Territory.outposts(front).is_empty()
	var out: Array = []
	for j in WorldState.board():
		var kind := str(j.get("kind", ""))
		if out.has(kind) or WorldState.job_town(j, town) != town or not _gives(j):
			continue
		var ok := false
		match kind:
			"smuggle", "field":
				ok = true
			"bounty":
				ok = not j.has("outposts") and own_outposts and not WorldState.career_town(town)
			"supply":
				ok = own_outposts and Territory.clocked_by_barracks(front)
		if ok:
			out.append(kind)
	return out


## Oda's jobs (the board's default giver), as each planet's Oda gives them.
static func _gives(j: Dictionary) -> bool:
	var g = j.get("giver", "cantina_owner")
	return (g if g is Array else [g]).has("cantina_owner")


## Her card, ready for NpcBrain.
static func card(planet: Dictionary, book: NameBook = null) -> Dictionary:
	var b := book if book != null else WorldState.names
	var cfg := TownGen._read(CFG).duplicate(true)
	# A station's cantina (the ringed giant's: its town is the station) has its
	# own words: what she runs, the landmarks, the work. Laid over the moons'.
	if is_station(planet):
		cfg.merge(cfg.get("station", {}), true)
	elif not is_domed(planet):
		cfg.merge(cfg.get("walled", {}), true)     # issue #939: a walled town's cantina, not a club dome
	var c := TownGen._read(TEMPLATE).duplicate(true)
	var pid := str(planet.get("id", "planet"))
	var first := str(cfg.get("first_name", "Oda"))
	var surname := surname_for(pid, b, str(cfg.get("name_kind", "person_drift")))
	var full := first + " " + surname
	b.reserve(full, "npc:" + card_id(pid))
	var world: Dictionary = planet.get("world", {})
	var ctx := {
		"name": full, "first": first, "surname": surname,
		"planet": PlanetGen.display_name(planet, b),
		"town": NameHooks.town(world, b),
		"kind": str(planet.get("type_cfg", {}).get("label", "planet")),
	}
	ctx["a_kind"] = ("an " if "aeiou".contains(str(ctx.kind).left(1).to_lower()) else "a ") + str(ctx.kind)
	ctx["kind_note"] = str(cfg.get("kind_notes", {}).get(str(ctx.kind), ""))
	if str(ctx.town) == "":
		ctx.town = "the town"
	# Issue #939: the work she talks up is the work on her board, and no other.
	var kinds := work_kinds(planet)
	var words: Dictionary = cfg.get("work", {})
	var key := "_career" if kinds.is_empty() and WorldState.career_town(str(planet.get("town_id", ""))) else ("_none" if kinds.is_empty() else "")
	var says: Array = kinds.map(func(k): return fill(str(words.get(k, {}).get("say", k)), ctx))
	var offers: Array = kinds.map(func(k): return str(words.get(k, {}).get("offer", k)))
	var wctx := ctx.duplicate()
	wctx["work"] = _join(says, "and")
	wctx["work_offer"] = _join(offers, "or")
	ctx["work_line"] = fill(str(cfg.get("work_line" + key, "")), wctx)
	ctx["work_rule"] = fill(str(cfg.get("work_rule" + key, "")), wctx)
	c["id"] = card_id(pid)
	c["voice_role"] = "planet_owner"   # issue #164: a woman's voice of her own, by planet
	c["name"] = full
	c["note"] = "Generated (issue #75) by src/systems/planets/planet_owner.gd for planet %s." % pid
	for k in ["identity", "backstory", "people"]:
		c[k] = fill(str(cfg.get(k, c.get(k, ""))), ctx)
	var rules: Array = []
	for r in c.get("rules", []):
		var keep := true
		for w in cfg.get("rules_drop", []):
			if str(r).contains(str(w)):
				keep = false
		if keep:
			rules.append(str(r))
	for r in cfg.get("rules_add", []):
		rules.insert(rules.size() - 1, fill(str(r), ctx))
	c["rules"] = rules
	c["secrets"] = []               # the port's secrets are the port's
	c["mood_rules"] = []
	c["hints"] = []                 # the port's hints point at the port's barracks
	# Her own THE TOWN, and none of the port's town flags or weather in her briefing.
	c["world_text"] = { "town": fill(str(cfg.get("town", "")), ctx).strip_edges(), "flags": {}, "time": {} }
	# Her lines where the port's would be wrong here (sand on the floor, the gate).
	var canned: Dictionary = c.get("canned", {})
	for k in cfg.get("canned", {}):
		canned[k] = (cfg.canned[k] as Array).map(func(l): return fill(str(l), ctx))
	c["canned"] = canned
	if cfg.get("greetings") is Dictionary:
		var g: Dictionary = {}
		for tier in cfg.greetings:
			g[tier] = (cfg.greetings[tier] as Array).map(func(l): return fill(str(l), ctx))
		c["greetings"] = g
	var acts: Array = (c.get("actions", []) as Array).filter(func(x): return not (cfg.get("actions_drop", []) as Array).has(x))
	if not acts.has("offer_job"):
		acts.append("offer_job")
	c["actions"] = acts
	return c


## Her last name: the last word of the person_drift name the book gives her
## (generated once per planet, the same every time after).
static func surname_for(planet_id: String, book: NameBook, kind: String = "person_drift") -> String:
	var n := book.name_for(kind, "surname:" + card_id(planet_id))
	var words := n.replace("\"", "").split(" ", false)
	return words[words.size() - 1] if words.size() > 0 else "Vell"


## "a, b and c".
static func _join(parts: Array, last: String) -> String:
	if parts.size() <= 1:
		return "".join(parts)
	return ", ".join(parts.slice(0, parts.size() - 1)) + " " + last + " " + str(parts[-1])


static func fill(text: String, ctx: Dictionary) -> String:
	for k in ctx:
		text = text.replace("{" + str(k) + "}", str(ctx[k]))
	return text
