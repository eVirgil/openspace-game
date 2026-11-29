class_name SpeederSeller
extends RefCounted
## Issue #940: the speeder seller of a planet. Skrugs is the home port's and nobody
## else's; every other planet with speeders gets one of their own, a new iteration
## of him, the way PlanetOwner makes each planet's Oda:
##
##   - a one-word name from the name generator (the config's name_kind), keyed to
##     the planet, so it never changes and nothing else gets it; never "Skrugs"
##     (reserved for him in content/core/names/config.json)
##   - Skrugs's own card (content/core/npcs/skrugs_card.json) with their name, the
##     planet's and the town's names, and these words in place of his
##     (content/core/npcs/speeder_seller.json)
##   - their own card id, speeder_seller_<planet id>: their own brain,
##     relationship, save entry and transcripts
##   - none of the port's hints (they point at the port's barracks)
##
## And off the home planet, other people's cards (T-89, the fence, the general)
## talk about this planet's seller, not about Skrugs by the back gate (localize).

const TEMPLATE := "res://content/core/npcs/skrugs_card.json"
const CFG := "res://content/core/npcs/speeder_seller.json"
const NAME_TRIES := 8

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = TownGen._read(CFG)
	return _cfg


static func card_id(planet_id: String) -> String:
	return "speeder_seller_" + planet_id


## True on the home planet ("" or its id): the speeder seller there is Skrugs.
static func is_home(planet_id: String) -> bool:
	return planet_id == "" or planet_id == PlanetGen.home_id()


## The seller's card for `planet` (PlanetGen.build): Skrugs's own card at home, a
## card of their own anywhere else.
static func card_for(planet: Dictionary, book: NameBook = null) -> Dictionary:
	var pid := str(planet.get("id", ""))
	if is_home(pid):
		return TownGen._read(TEMPLATE)
	return card(planet, book)


## Their one-word name: the first word of a name_kind name the book gives this
## planet's seller (generated once per game, the same every time after). Skips a
## name another thing holds, and Skrugs.
static func seller_name(planet_id: String, book: NameBook = null) -> String:
	var b := book if book != null else WorldState.names
	var kind := str(cfg().get("name_kind", "person_trader"))
	var key := "npc:" + card_id(planet_id)
	for i in NAME_TRIES:
		var try_key := "%s#%d" % [key, i]
		var n := b.name_for(kind, try_key).replace("\"", "").strip_edges()
		var words := n.split(" ", false)
		if words.is_empty():
			continue
		var one := str(words[0])
		if one.to_lower() == "skrugs" or one.length() < 3:
			continue
		if b.reserve(one, try_key):     # held under the key that made it: nothing else gets it
			return one
	return "Varro"


## Their card, ready for NpcBrain.
static func card(planet: Dictionary, book: NameBook = null) -> Dictionary:
	var b := book if book != null else WorldState.names
	var c: Dictionary = TownGen._read(TEMPLATE).duplicate(true)
	var pid := str(planet.get("id", "planet"))
	var nm := seller_name(pid, b)
	var ctx := context(planet, nm, b)
	var swaps: Dictionary = {}
	for k in cfg().get("replace", {}):
		swaps[str(k)] = PlanetOwner.fill(str(cfg().replace[k]), ctx)
	c = _swap(c, swaps)
	c["id"] = card_id(pid)
	c["name"] = nm
	c["note"] = "Generated (issue #940) by src/systems/planets/speeder_seller.gd for planet %s." % pid
	for k in ["identity", "backstory", "people"]:
		c[k] = PlanetOwner.fill(str(cfg().get(k, c.get(k, ""))), ctx)
	c["where"] = { "*": PlanetOwner.fill(str(cfg().get("where", "")), ctx) }
	var rules: Array = []
	for r in c.get("rules", []):
		var keep := true
		for w in cfg().get("rules_drop", []):
			if str(r).contains(str(w)):
				keep = false
		if keep:
			rules.append(str(r))
	for r in cfg().get("rules_add", []):
		rules.insert(maxi(rules.size() - 1, 0), PlanetOwner.fill(str(r), ctx))
	c["rules"] = rules
	c["hints"] = []                 # the port's hints point at the port's barracks
	c["secrets"] = []
	return c


## {name} {town} {planet} {kind} {a_kind} {owner} for `planet`.
static func context(planet: Dictionary, nm: String, book: NameBook) -> Dictionary:
	var pid := str(planet.get("id", "planet"))
	var world: Dictionary = planet.get("world", {})
	var oc := TownGen._read(PlanetOwner.CFG)
	var owner := str(oc.get("first_name", "Oda")) + " " + PlanetOwner.surname_for(pid, book, str(oc.get("name_kind", "person_drift")))
	var ctx := {
		"name": nm,
		"planet": PlanetGen.display_name(planet, book),
		"town": NameHooks.town(world, book),
		"kind": str(planet.get("type_cfg", {}).get("label", "planet")),
		"owner": owner,
	}
	ctx["a_kind"] = ("an " if "aeiou".contains(str(ctx.kind).left(1).to_lower()) else "a ") + str(ctx.kind)
	if str(ctx.town) == "":
		ctx.town = "the town"
	return ctx


## Every string in `v` with each phrase in `swaps` replaced (keys in order: put a
## longer phrase before the shorter one inside it).
static func _swap(v: Variant, swaps: Dictionary) -> Variant:
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = v[k] if str(k) == "note" else _swap(v[k], swaps)
		return d
	if v is Array:
		return (v as Array).map(func(x): return _swap(x, swaps))
	if v is String:
		var s: String = v
		for k in swaps:
			s = s.replace(k, swaps[k])
		return s
	return v


# ------------------------------------------------------------------ other people's cards

## A card someone else on `planet_id` talks from (T-89, the fence, the general):
## off the home planet, their "Skrugs: sells speeders by the back gate" becomes
## this planet's seller (or nothing, where it sells no speeders). Skrugs's and the
## sellers' own cards, and every card at home, come back as they are.
static func localize(c: Dictionary, planet_id: String) -> Dictionary:
	var id := str(c.get("id", ""))
	if is_home(planet_id) or id == "skrugs" or id.begins_with("speeder_seller") or not str(c.get("people", "")).contains("Skrugs: "):
		return c
	var people := str(c.people)
	var rx := RegEx.create_from_string("Skrugs: [^:]*?(?:\\.|;)(?:\\s+[^:]*?\\.)*?(?=\\s+[A-Z][A-Za-z0-9\\-\\. ]{0,24}: |$)")
	var m := rx.search(people)
	if m == null or not m.get_string().contains("by the back gate"):
		return c                     # someone talking about the home port's Skrugs (T-99): true anywhere
	var line := ""
	var planet := PlanetGen.build(planet_id)
	if (planet.get("features", []) as Array).has("speeders"):
		var b := WorldState.names
		line = PlanetOwner.fill(str(cfg().get("people_line", "")), context(planet, seller_name(planet_id, b), b))
	var out := c.duplicate()
	out["people"] = (people.substr(0, m.get_start()) + line + people.substr(m.get_end())).strip_edges().replace("  ", " ")
	return out


## The world briefing's town text off the home planet: without the home port's
## line about Skrugs's yard.
static func localize_briefing(text: Dictionary, planet_id: String) -> Dictionary:
	if is_home(planet_id) or not str(text.get("town", "")).contains("Skrugs"):
		return text
	var keep: PackedStringArray = []
	for s in RegEx.create_from_string("[^.]+\\.\\s*").search_all(str(text.town)):
		if not s.get_string().contains("Skrugs"):
			keep.append(s.get_string().strip_edges())
	var out := text.duplicate()
	out["town"] = " ".join(keep)
	return out
