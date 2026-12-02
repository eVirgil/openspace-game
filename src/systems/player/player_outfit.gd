class_name PlayerOutfit
extends RefCounted
## Issue #48: the outfit the player picked in the character builder (F11,
## Character), kept per save (SaveSlots.outfit_path: a story and a free roam
## save each have their own) and worn by PlayerAvatar.
##
## An outfit is CharacterKit's: { part: "<piece>" or "<piece>:<colour>" }, e.g.
## { "head": "player", "torso": "guard:gunmetal", "legs": "player:rust" }.
##
## What can be picked comes from the player's kit model (characters.json,
## player_smuggler.model, "pieces": true): every mesh "<piece>_<part>" in its scene
## is a piece of that part, and every texture beside the "colors" pattern is a
## colour of it: "<piece>_<part>_<colour>" when the part has its own texture (the
## player's head), else "<piece>_<colour>". No colour is the piece's own texture.
##
## Issue #200: a story save is locked to the smuggler. Only the archetype's own
## pieces (its model's "parts") can be worn there, plus the pieces of the outfits
## bought from the garment merchant (issue #910); the colours stay free.
##
## A piece in the model's "locked" ({ piece: item id, or a list of them }) can not
## be worn until the player has had that item (the guard's armour: the quantonium
## armour, in any of its colours). Then every part and colour of it is open, for
## good (a flag), even once the item is sold. Issue #996: in a story save too, on
## top of the smuggler's own pieces.
##
## Issue #910: the garment merchant (content/core/vendors/garment_merchant.json)
## sells whole outfits. One bought is the player's for good (OWNED_FLAG), and in
## a story save its pieces open too, every colour of them: the smuggler's own
## pieces plus the owned outfits' are what a story save can wear. Never the
## guard's: the merchant does not sell them, so they stay the armour's.
##
## Issue #996: armour with an "outfit" dresses you in it once when it goes on
## (GearController). What you wore before is kept beside the outfit file
## (save_before) and goes back on when the armour comes off, if you still wear
## the armour's look.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")

const ARCHETYPE := "player_smuggler"
const PARTS := ["head", "torso", "legs"]
const UNLOCK_FLAG := "outfit_unlocked_%s"   ## WorldState flag: a locked piece the player has opened
const OWNED_FLAG := "outfit_owned_%s"       ## issue #910: WorldState flag: an outfit bought from the garment merchant
const GARMENT_VENDOR := "garment_merchant"  ## issue #910: whose "outfits" these are
const OWN_CLOTHES := "smuggler"             ## issue #910: your own clothes in the outfit lists (always yours, {} = the archetype's)
static var save_path := ""         ## "" = the save being played's (SaveSlots); tests point this elsewhere
static var _catalog: Dictionary = {}


## { part: { piece: [colour, ...] } }, the archetype's own pieces first.
static func catalog() -> Dictionary:
	if not _catalog.is_empty():
		return _catalog
	var model := _model()
	var scene_path := str(model.get("scene", ""))
	if not bool(model.get("pieces", false)) or not ResourceLoader.exists(scene_path):
		return {}
	var scene: Node = (load(scene_path) as PackedScene).instantiate()
	var pattern := str(model.get("colors", ""))
	var files := ResourceLoader.list_directory(pattern.get_base_dir()) if pattern.contains("%s") else PackedStringArray()
	var all_pieces := {}
	for part in PARTS:
		for mi in scene.find_children("*_" + part, "MeshInstance3D", true, false):
			all_pieces[String(mi.name).trim_suffix("_" + part)] = true
	for part in PARTS:
		var names: Array = []
		for choice in model.get("parts", {}).get(part, []):
			names.append(split(str(choice))[0])
		for mi in scene.find_children("*_" + part, "MeshInstance3D", true, false):
			var piece := String(mi.name).trim_suffix("_" + part)
			if not names.has(piece):
				names.append(piece)
		var pieces := {}
		for piece in names:
			if scene.find_child("%s_%s" % [piece, part], true, false) != null:
				pieces[piece] = _colors(files, pattern.get_file(), piece, part, all_pieces)
		_catalog[part] = pieces
	scene.free()
	return _catalog


## What can be picked in this save: the catalog without the pieces still locked,
## or in a story save only the archetype's own pieces, the owned outfits' ones and
## (issue #996) the locked pieces opened. `locks` false leaves the
## locks out (another player's outfit, heard over the network: theirs to open).
static func pickable(locks := true) -> Dictionary:
	if not WorldState.story_mode() and not locks:
		return catalog()
	var model := _model()
	var own: Dictionary = model.get("parts", {})
	var bought := _owned_pieces() if WorldState.story_mode() else {}
	var locked: Dictionary = model.get("locked", {})
	var out := {}
	for part in catalog():
		var names: Array = (own.get(part, []) as Array).map(func(c): return split(str(c))[0])
		names += bought.get(part, [])
		var pieces := {}
		for piece in catalog()[part]:
			var ok := unlocked(piece, model)
			if WorldState.story_mode():
				ok = names.has(piece) or (locked.has(piece) and ok)
			if ok:
				pieces[piece] = catalog()[part][piece]
		out[part] = pieces
	return out


# ------------------------------------------------------------------ the garment merchant (issue #910)

## The outfits the garment merchant sells: [{ id, name, price, outfit }].
static func shop_outfits() -> Array:
	return CoreContent.shared().get_vendor(GARMENT_VENDOR).get("outfits", [])


static func shop_outfit(id: String) -> Dictionary:
	for o in shop_outfits():
		if str(o.get("id", "")) == id:
			return o
	return {}


## Your own clothes, as an outfit entry: free, always owned, the archetype's look.
static func own_clothes() -> Dictionary:
	var name := str(CoreContent.shared().get_vendor(GARMENT_VENDOR).get("own_clothes", "Your own clothes"))
	return { "id": OWN_CLOTHES, "name": name, "price": 0, "outfit": {} }


static func owned(id: String) -> bool:
	return id == OWN_CLOTHES or WorldState.has_flag(OWNED_FLAG % id)


## What you can change into: your own clothes first, then every outfit bought, in
## the merchant's order. The settings' Outfits row and his Change page.
static func owned_outfits() -> Array:
	var out: Array = [own_clothes()]
	for o in shop_outfits():
		if owned(str(o.get("id", ""))):
			out.append(o)
	return out


## The owned outfit `worn` is (an outfit as the avatar wears it, every part filled
## in), or "" when it is none of them as bought (colours changed in the builder).
static func worn_id(worn: Dictionary) -> String:
	var have := _filled(worn)
	for o in owned_outfits():
		if _filled(o.get("outfit", {})) == have:
			return str(o.id)
	return ""


## An outfit with every part named: a part left out is the archetype's own piece.
static func _filled(o: Dictionary) -> Dictionary:
	var out := {}
	var own: Dictionary = _model().get("parts", {})
	for part in PARTS:
		var dflt := str((own.get(part, [""]) as Array)[0]) if not (own.get(part, []) as Array).is_empty() else ""
		out[part] = str(o.get(part, dflt))
	return out


## Buy outfit `id` from the merchant: the credits go and it is yours for good.
## "bought", "owned" (already yours), "cant_afford" or "" (he does not sell it).
## The first one bought is the story's "outfit_bought" (the "Get new clothes" quest).
static func buy(id: String) -> String:
	var o := shop_outfit(id)
	if o.is_empty():
		return ""
	if owned(id):
		return "owned"
	var price := int(o.get("price", 0))
	if WorldState.credits < price:
		return "cant_afford"
	WorldState.credits -= price
	WorldState.set_flag(OWNED_FLAG % id)
	Story.event("outfit_bought")
	return "bought"


## Every piece of every owned outfit, by part: { part: [piece, ...] }.
static func _owned_pieces() -> Dictionary:
	var out := {}
	for o in shop_outfits():
		if not owned(str(o.get("id", ""))):
			continue
		var fit: Dictionary = o.get("outfit", {})
		for part in fit:
			var piece := str(split(str(fit[part]))[0])
			if piece == "guard":
				continue            # never the armour's pieces, whatever the file says
			if not out.has(part):
				out[part] = []
			if not (out[part] as Array).has(piece):
				out[part].append(piece)
	return out


## A piece can be worn in free roam: not locked, or its item had (now or before).
## Having the item opens it for good (UNLOCK_FLAG).
static func unlocked(piece: String, model: Dictionary = {}) -> bool:
	if model.is_empty():
		model = _model()
	var items := _openers(model, piece)
	if items.is_empty() or WorldState.has_flag(UNLOCK_FLAG % piece):
		return true
	if WorldState.inventory == null or not items.any(func(id): return WorldState.inventory.has(id)):
		return false
	WorldState.set_flag(UNLOCK_FLAG % piece)
	return true


## The items that open locked piece `piece`: its "locked" entry, one item id or a
## list of them (the guard's armour in every colour the fences sell). [] = not locked.
static func _openers(model: Dictionary, piece: String) -> Array:
	var v = model.get("locked", {}).get(piece, "")
	if v is Array:
		return (v as Array).map(func(id): return str(id))
	return [] if str(v) == "" else [str(v)]


## The items that would open the pieces still locked in this save.
static func locked_items() -> Array:
	var out: Array = []
	var model := _model()
	for piece in model.get("locked", {}):
		var openers := _openers(model, piece)    # the first names it (the desert armour)
		if not openers.is_empty() and not unlocked(piece, model) and not out.has(openers[0]):
			out.append(openers[0])
	return out


static func _model() -> Dictionary:
	return CoreContent.read_json(CharacterKit.PALETTES_PATH).get("archetypes", {}).get(ARCHETYPE, {}).get("model", {})


## The colours of a piece's part, from the texture file names (as _wear_outfit
## looks them up: the part's own texture first, else the piece's). Issue #910: a
## two-word colour ("local_worn_sand": the local's "worn_sand") counts too, unless
## its first word is a part ("cantina_owner_legs_teal"), makes another piece's name
## ("nomad_crest_teal" is the crest's) or it is a surface map ("..._orm").
static func _colors(files: PackedStringArray, file_pattern: String, piece: String, part: String, pieces: Dictionary = {}) -> Array:
	var head := file_pattern.get_slice("%s", 0)
	var tail := file_pattern.get_slice("%s", 1)
	var own: Array = []
	var shared: Array = []
	for f in files:
		if not (f.begins_with(head) and f.ends_with(tail)):
			continue
		var stem := f.trim_prefix(head).trim_suffix(tail)
		if stem.begins_with("%s_%s_" % [piece, part]):
			own.append(stem.trim_prefix("%s_%s_" % [piece, part]))
		elif stem.begins_with(piece + "_"):
			var rest := stem.trim_prefix(piece + "_")
			var first := rest.get_slice("_", 0)
			if not rest.contains("_") or not (PARTS.has(first) or pieces.has(piece + "_" + first) \
					or rest.ends_with("orm") or first == "paint"):
				shared.append(rest)
	var out := own if not own.is_empty() else shared
	out.sort()
	return out


## "<piece>:<colour>" -> [piece, colour]; no colour is "".
static func split(choice: String) -> Array:
	var pc := choice.split(":", true, 1)
	return [pc[0], pc[1] if pc.size() == 2 else ""]


static func choice(piece: String, colour: String) -> String:
	return piece if colour == "" else "%s:%s" % [piece, colour]


## Only the parts whose piece and colour can be picked (pickable); the rest are
## left out, so the kit gives them the archetype's default.
static func sanitize(outfit: Dictionary, locks := true) -> Dictionary:
	var cat := pickable(locks)
	var out := {}
	for part in PARTS:
		if not outfit.has(part):
			continue
		var pc := split(str(outfit[part]))
		var pieces: Dictionary = cat.get(part, {})
		if pieces.has(pc[0]) and (pc[1] == "" or (pieces[pc[0]] as Array).has(pc[1])):
			out[part] = choice(pc[0], pc[1])
	return out


static func path() -> String:
	return save_path if save_path != "" else SaveSlots.outfit_path()


## The saved outfit, or {} (the archetype's default) when there is none.
static func load_outfit() -> Dictionary:
	if not FileAccess.file_exists(path()):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path()))
	return sanitize(d) if d is Dictionary else {}


static func save_outfit(outfit: Dictionary) -> bool:
	var f := FileAccess.open(path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(sanitize(outfit), "  "))
	return true


# ------------------------------------------------------------------ under the armour (issue #996)

## Beside the outfit file: { armour, look, before } while armour put on dressed you,
## gone once it comes off.
static func before_path() -> String:
	return path().get_basename() + "_before_armour.json"


## Armour `armour` (its "outfit" `look`) went on over `before`.
static func save_before(armour: String, look: Dictionary, before: Dictionary) -> void:
	var f := FileAccess.open(before_path(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({ "armour": armour, "look": look, "before": sanitize(before) }, "  "))


## { armour, look, before }, or {} when no armour dressed you.
static func load_before() -> Dictionary:
	if not FileAccess.file_exists(before_path()):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(before_path()))
	return d if d is Dictionary else {}


static func clear_before() -> void:
	if FileAccess.file_exists(before_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(before_path()))


## Two outfits look the same once every part is filled in.
static func same(a: Dictionary, b: Dictionary) -> bool:
	return _filled(sanitize(a)) == _filled(sanitize(b))
