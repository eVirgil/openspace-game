class_name HomeRanch
extends RefCounted
## The ranch you can buy (issues #917-#921). Pure and static, like Fleet and
## Territory: the rules and the numbers, no nodes. What is true lives in
## WorldState (saved with the world):
##   - WorldState flag OWNED: you bought it from T-52 (#917),
##   - WorldState.ranch: { tank, next_s } the refinery's (#919) and { layout } the
##     yard as T-52's plan left it (#920); no layout = the location file's.
##
## The place itself (walls, pieces, people, T-52) is RanchHomeSite, built by
## Ranches from what this says. Everything here is in the ranch's own frame: x
## toward the port, through the gate in the +x wall, y up, the yard's middle at
## the origin. A layout is { size, pieces: [{ id, kind, at: [x, z], turn }] }:
## each piece one entry of the location's "palette", turned a quarter turn at a
## time (turn 1 = 90 degrees round up, its +x to -z). The home piece also has its
## "style" (RanchHouse.styles(): bungalow, casa, noir). Data:
## content/core/locations/ranch_home.json.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const ID := "ranch_home"
const PATH := "res://content/core/locations/ranch_home.json"
const OWNED := "ranch_owned"           ## the WorldState flag: the ranch is yours
const GROUND_PREFIX := "ranch_home/"   ## its boxes' ids in the ship's ground (WorldGround)

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = CoreContent.read_json(PATH)
	return _cfg


static func yard() -> Dictionary:
	return cfg().get("yard", {})


static func palette() -> Dictionary:
	return cfg().get("palette", {})


static func kind_cfg(kind: String) -> Dictionary:
	return palette().get(kind, {})


static func is_npc(kind: String) -> bool:
	return bool(kind_cfg(kind).get("npc", false))


## The pieces every ranch keeps: moved and turned, never deleted.
static func kept(kind: String) -> bool:
	return (cfg().get("keep", []) as Array).has(kind)


## A kept piece you may have more of (its palette entry's "many"): every ranch
## keeps at least one, and T-52's plan adds as many more as the caps allow.
static func many(kind: String) -> bool:
	return bool(kind_cfg(kind).get("many", false))


## T-52's plan can put another of `kind` in the yard (not a kept one, unless many).
static func addable(kind: String) -> bool:
	return not kind_cfg(kind).is_empty() and (not kept(kind) or many(kind))


## Piece `id` of layout `l` may be deleted: not the last of a kind every ranch keeps.
static func deletable(l: Dictionary, id: String) -> bool:
	var p := piece(l, id)
	if p.is_empty():
		return false
	var k := str(p.get("kind", ""))
	return not kept(k) or (many(k) and pieces_of(l, k).size() > 1)


# ------------------------------------------------------------------ owning it (#917)

static func owned() -> bool:
	return WorldState.has_flag(OWNED)


static func price() -> int:
	return int(cfg().get("sale", {}).get("price", 30000))


## What buying it would leave you short (0 = you can).
static func missing() -> int:
	return maxi(0, price() - WorldState.credits)


## Buy it from T-52: the price paid and the flag set. False (nothing taken) when
## you own it already or are short.
static func buy() -> bool:
	if owned() or missing() > 0:
		return false
	WorldState.credits -= price()
	WorldState.set_flag(OWNED)
	state()["next_s"] = rate_s()
	WorldState.log_event("Someone bought the old ranch out past the port from T-52.", ID)
	return true


## WorldState.ranch, made the first time it is asked.
static func state() -> Dictionary:
	if not (WorldState.ranch is Dictionary):
		WorldState.ranch = {}
	return WorldState.ranch


# ------------------------------------------------------------------ the refinery (#919)

static func refinery_cfg() -> Dictionary:
	return cfg().get("refinery", {})


## Its tanks: [{ style, at: [x, z] }] in the piece's frame, the first the one the
## refinery node is (RanchYardLook.refinery); one core tank when none are set.
static func refinery_tanks() -> Array:
	var t: Array = refinery_cfg().get("tanks", [])
	return t if not t.is_empty() else [{ "style": str(refinery_cfg().get("style", "core")), "at": [0.0, 0.0] }]


## How high the steel floor under the tanks stands.
static func refinery_floor_h() -> float:
	return float(refinery_cfg().get("floor_h", 0.15))


## The middle of every tank of the layout's refinery, in the ranch's frame ([]
## with none): [E] empties it from within reach of any of them.
static func tank_spots(l: Dictionary = {}) -> Array:
	if l.is_empty():
		l = layout()
	var ps := pieces_of(l, "refinery")
	if ps.is_empty():
		return []
	var xf := piece_xf(ps[0])
	var out: Array = []
	for t in refinery_tanks():
		var a: Array = t.get("at", [0.0, 0.0])
		out.append(xf * Vector3(float(a[0]), 0.0, float(a[1])))
	return out


static func rate_s() -> float:
	return maxf(1.0, float(refinery_cfg().get("rate_s", 54.0)))


static func cap() -> int:
	return int(refinery_cfg().get("cap", 60))


static func item() -> String:
	return str(refinery_cfg().get("item", "refined_quantonium"))


static func tank() -> int:
	return int(state().get("tank", 0))


## How full it is, 0 to 1 (its glow).
static func fill() -> float:
	return clampf(float(tank()) / float(maxi(1, cap())), 0.0, 1.0)


## Seconds of play until the next unit (0 when full, or not yours).
static func next_in() -> float:
	if not owned() or tank() >= cap():
		return 0.0
	return float(state().get("next_s", rate_s()))


## Seconds of play until it is full.
static func to_full() -> float:
	if not owned() or tank() >= cap():
		return 0.0
	return next_in() + float(cap() - tank() - 1) * rate_s()


## `dt` seconds of play went by (WorldState.tick, on any planet): a unit every
## rate_s while you own it, until it is full; then it waits.
static func tick(dt: float) -> void:
	if dt <= 0.0 or not owned():
		return
	var s := state()
	var n := int(s.get("tank", 0))
	var c := cap()
	if n >= c:
		s["next_s"] = rate_s()
		return
	var left := float(s.get("next_s", rate_s())) - dt
	while left <= 0.0 and n < c:
		n += 1
		left += rate_s()
	s["tank"] = n
	s["next_s"] = left if n < c else rate_s()


## [E] at the tank: everything in it into your inventory. Returns how many.
static func empty_tank() -> int:
	var n := tank()
	if n <= 0:
		return 0
	WorldState.inventory.add(item(), n)
	state()["tank"] = 0
	state()["next_s"] = rate_s()
	WorldState.log_event("Someone emptied the ranch's refinery: %d units of quantonium." % n, ID)
	return n


# ------------------------------------------------------------------ the layout (#920)

static func half(size: float) -> float:
	return size * 0.5


static func size_min() -> float:
	return float(yard().get("min", 48))


static func size_max() -> float:
	return float(yard().get("max", 96))


static func gate_w() -> float:
	return float(yard().get("gate_w", 12.0))


static func wall_t() -> float:
	return float(yard().get("wall_t", 0.8))


## The yard a new world starts with (the location file's).
static func default_layout() -> Dictionary:
	return { "size": float(yard().get("size", 64)), "walls": str(yard().get("wall_style", "lookout")),
		"pieces": (cfg().get("layout", []) as Array).duplicate(true) }


## The yard as it is now: the plan's, else the default.
static func layout() -> Dictionary:
	var l = state().get("layout", null)
	if l is Dictionary and (l as Dictionary).get("pieces", null) is Array:
		return (l as Dictionary).duplicate(true)
	return default_layout()


## The plan was closed with Save: this is the yard now. False (nothing kept) when
## the plan breaks a rule (check()).
static func set_layout(l: Dictionary) -> bool:
	if not bool(check(l).ok):
		return false
	state()["layout"] = { "size": float(l.size), "walls": wall_style(l), "pieces": (l.pieces as Array).duplicate(true) }
	return true


## The walls' style in layout `l`: one of the home's styles (RanchHouse.styles()),
## the yard's "wall_style" when it names none (an older save) or one there is not.
static func wall_style(l: Dictionary) -> String:
	var s := str(l.get("walls", ""))
	if RanchHouse.styles().has(s):
		return s
	return str(yard().get("wall_style", "lookout"))


## The walls' style's name on T-52's plan.
static func wall_label(style: String) -> String:
	return str(yard().get("wall_styles", {}).get(style, style.capitalize()))


static func piece(l: Dictionary, id: String) -> Dictionary:
	for p in l.get("pieces", []):
		if str(p.get("id", "")) == id:
			return p
	return {}


static func pieces_of(l: Dictionary, kind: String) -> Array:
	return (l.get("pieces", []) as Array).filter(func(p): return str(p.get("kind", "")) == kind)


## A quarter-turned vector: `turn` quarter turns round up (turn 1: +x to -z).
static func turned(v: Vector3, turn: int) -> Vector3:
	match posmod(turn, 4):
		1:
			return Vector3(v.z, v.y, -v.x)
		2:
			return Vector3(-v.x, v.y, -v.z)
		3:
			return Vector3(-v.z, v.y, v.x)
	return v


## A side ("+x", "-z", ...) turned the same way.
static func turned_face(face: String, turn: int) -> String:
	var d := turned(Ranches._face_dir(face), turn)
	if absf(d.x) > absf(d.z):
		return "+x" if d.x > 0.0 else "-x"
	return "+z" if d.z > 0.0 else "-z"


## Piece `p`'s own frame in the ranch's: its middle on the sand, turned.
static func piece_xf(p: Dictionary) -> Transform3D:
	var at: Array = p.get("at", [0, 0])
	return Transform3D(Basis(Vector3.UP, float(posmod(int(p.get("turn", 0)), 4)) * PI * 0.5),
		Vector3(float(at[0]), 0.0, float(at[1])))


## Its box in its own frame ([deep x, high y, wide z]).
static func size_of(kind: String) -> Vector3:
	return WorldGround._v3(kind_cfg(kind).get("size", [1, 1, 1]))


## The ground it takes on the plan (x, z), turned: its "foot", else its box.
static func foot_of(p: Dictionary) -> Rect2:
	var kc := kind_cfg(str(p.get("kind", "")))
	var s := size_of(str(p.get("kind", "")))
	var f: Array = kc.get("foot", [s.x, s.z])
	var w := Vector2(float(f[0]), float(f[1]))
	if posmod(int(p.get("turn", 0)), 2) == 1:
		w = Vector2(w.y, w.x)
	var at: Array = p.get("at", [0, 0])
	return Rect2(Vector2(float(at[0]), float(at[1])) - w * 0.5, w)


## Inside the walls, where a piece may stand.
static func inner_rect(size: float) -> Rect2:
	var h := half(size) - wall_t() * 0.5 - float(yard().get("margin", 0.6))
	return Rect2(-h, -h, h * 2.0, h * 2.0)


## The clear way in from the gate.
static func gate_lane(size: float) -> Rect2:
	var lane := float(yard().get("lane", 8.0))
	var w := gate_w() + 2.0
	return Rect2(half(size) - lane, -w * 0.5, lane, w)


## Every rule a layout must keep: { ok, why, bad: [piece ids] } ("why" a key in
## T-52's labels: "size", "outside", "lane", "overlap", "cap_pieces", "cap_npcs",
## "keep", "max").
static func check(l: Dictionary) -> Dictionary:
	var size := float(l.get("size", 0))
	var y := yard()
	if size < size_min() - 0.01 or size > size_max() + 0.01:
		return { "ok": false, "why": "size", "bad": [] }
	var ps: Array = l.get("pieces", [])
	var caps: Dictionary = cfg().get("caps", {})
	var npcs := ps.filter(func(p): return is_npc(str(p.get("kind", ""))))
	if ps.size() - npcs.size() > int(caps.get("pieces", 40)):
		return { "ok": false, "why": "cap_pieces", "bad": [] }
	if npcs.size() > int(caps.get("npcs", 16)):
		return { "ok": false, "why": "cap_npcs", "bad": [] }
	for k in cfg().get("keep", []):
		var n := pieces_of(l, str(k)).size()
		if n < 1 or (n > 1 and not many(str(k))):
			return { "ok": false, "why": "keep", "bad": [] }
	var counts := {}
	for p in ps:
		var k := str(p.get("kind", ""))
		counts[k] = int(counts.get(k, 0)) + 1
		if kind_cfg(k).is_empty():
			return { "ok": false, "why": "kind", "bad": [str(p.get("id", ""))] }
		if kind_cfg(k).has("max") and int(counts[k]) > int(kind_cfg(k).max):
			return { "ok": false, "why": "max", "bad": [str(p.get("id", ""))] }
	var bad: Array = outside(l)
	if not bad.is_empty():
		return { "ok": false, "why": "outside", "bad": bad }
	bad = in_lane(l)
	if not bad.is_empty():
		return { "ok": false, "why": "lane", "bad": bad }
	bad = overlaps(l)
	if not bad.is_empty():
		return { "ok": false, "why": "overlap", "bad": bad }
	return { "ok": true, "why": "", "bad": [] }


## The pieces not wholly inside the walls.
static func outside(l: Dictionary) -> Array:
	var r := inner_rect(float(l.get("size", 64)))
	var out: Array = []
	for p in l.get("pieces", []):
		var f := foot_of(p)
		if not r.encloses(f):
			out.append(str(p.get("id", "")))
	return out


static func in_lane(l: Dictionary) -> Array:
	var r := gate_lane(float(l.get("size", 64)))
	var out: Array = []
	for p in l.get("pieces", []):
		if r.intersects(foot_of(p)):
			out.append(str(p.get("id", "")))
	return out


## The pieces standing on another (each pair's both).
static func overlaps(l: Dictionary) -> Array:
	var ps: Array = l.get("pieces", [])
	var out: Array = []
	for i in ps.size():
		var a := foot_of(ps[i])
		for j in range(i + 1, ps.size()):
			if a.intersects(foot_of(ps[j])):
				for id in [str(ps[i].get("id", "")), str(ps[j].get("id", ""))]:
					if not out.has(id):
						out.append(id)
	return out


## A new piece id for `kind`, not used in `l` yet.
static func new_id(l: Dictionary, kind: String) -> String:
	var n := 1
	while not piece(l, "%s_%d" % [kind, n]).is_empty():
		n += 1
	return "%s_%d" % [kind, n]


# ------------------------------------------------------------------ boxes

## The walls and the gate for a yard `size` a side: [{ id, look, size, position }]
## (position: the middle of its foot). `shut`: the wrecked ranch's gate is barred.
static func wall_boxes(size: float, shut: bool) -> Array:
	var h := half(size)
	var t := wall_t()
	var wh := float(yard().get("wall_h", 3.2))
	var g := gate_w() * 0.5
	var post := 1.6
	var side := h - g - post                 # each wall either side of the gate
	var out: Array = [
		_box("wall_n", "wall", Vector3(size + t, wh, t), Vector3(0, 0, -h)),
		_box("wall_s", "wall", Vector3(size + t, wh, t), Vector3(0, 0, h)),
		_box("wall_w", "wall", Vector3(t, wh, size), Vector3(-h, 0, 0)),
		_box("wall_e_n", "wall", Vector3(t, wh, side), Vector3(h, 0, -(g + post + side * 0.5))),
		_box("wall_e_s", "wall", Vector3(t, wh, side), Vector3(h, 0, g + post + side * 0.5)),
		_box("gate_n", "gate", Vector3(post, wh + 2.3, post), Vector3(h, 0, -(g + post * 0.5))),
		_box("gate_s", "gate", Vector3(post, wh + 2.3, post), Vector3(h, 0, g + post * 0.5)),
	]
	if shut:
		out.append(_box("gate_bar", "gate_bar", Vector3(0.5, wh - 0.2, g * 2.0), Vector3(h, 0, 0)))
	return out


static func _box(id: String, look: String, size: Vector3, pos: Vector3) -> Dictionary:
	return { "id": id, "look": look, "size": [size.x, size.y, size.z], "position": [pos.x, pos.y, pos.z] }


## Piece `p` as a building in the ranch's frame, the way a ranch village's file
## has them ({ id, look, size, position, face, kind, piece, room? }): its box
## turned (a quarter turn swaps x and z), its door side turned.
static func building(p: Dictionary) -> Dictionary:
	var kind := str(p.get("kind", ""))
	var kc := kind_cfg(kind)
	var s := size_of(kind)
	var turn := int(p.get("turn", 0))
	if posmod(turn, 2) == 1:
		s = Vector3(s.z, s.y, s.x)
	var at: Array = p.get("at", [0, 0])
	var b := { "id": str(p.get("id", "")), "kind": kind, "piece": str(p.get("id", "")), "turn": turn,
		"look": str(kc.get("look", "")), "size": [s.x, s.y, s.z], "position": [float(at[0]), 0.0, float(at[1])],
		"face": turned_face("+x", turn) }
	if kc.has("room"):
		b["room"] = kc.room
	return b


## The solid boxes piece `p` is made of, in the ranch's frame: [{ id, size:
## Vector3, center: Vector3 (the middle of its foot), nav }]. The home is a room:
## its walls and roof with a doorway, its door while it is shut, and its
## style's roof and porch (RanchHouse.solids, turned). The garage is three walls and a roof. People, the camp and
## the lamps are nothing a ship hits (the camp's crates are the site's).
static func solids(p: Dictionary, shut: bool) -> Array:
	var kind := str(p.get("kind", ""))
	var kc := kind_cfg(kind)
	if bool(kc.get("npc", false)):
		return []
	var s := size_of(kind)
	var xf := piece_xf(p)
	var turn := int(p.get("turn", 0))
	var local: Array = []
	match str(kc.get("look", "")):
		"home":
			local = RanchHouse.solids(str(p.id), s, kc, RanchHouse.style_of(p), shut)
		"garage":
			var w := 0.3
			local = [
				{ "id": str(p.id) + "_back", "size": Vector3(w, s.y, s.z), "center": Vector3(-s.x * 0.5 + w * 0.5, 0, 0), "nav": true },
				{ "id": str(p.id) + "_left", "size": Vector3(s.x, s.y, w), "center": Vector3(0, 0, -s.z * 0.5 + w * 0.5), "nav": true },
				{ "id": str(p.id) + "_right", "size": Vector3(s.x, s.y, w), "center": Vector3(0, 0, s.z * 0.5 - w * 0.5), "nav": true },
				{ "id": str(p.id) + "_roof", "size": Vector3(s.x, w, s.z), "center": Vector3(0, s.y - w, 0), "nav": false },
			]
		"pad":
			local = [{ "id": str(p.id), "size": s, "center": Vector3.ZERO, "nav": false }]
		"camp", "street_lamp", "banner":
			return []                 # the camp's seats have their own bodies
		"refinery":                   # its tanks have their own bodies: here, the floor they stand on
			local = [{ "id": str(p.id) + "_floor", "size": Vector3(s.x, refinery_floor_h(), s.z), "center": Vector3.ZERO, "nav": false }]
		"stall":
			local = [{ "id": str(p.id), "size": s, "center": Vector3.ZERO, "nav": true }]
		"droid_post":
			local = [
				{ "id": str(p.id) + "_hut", "size": Vector3(s.x * 0.62, s.y, s.z), "center": Vector3(-s.x * 0.19, 0, 0), "nav": true },
				{ "id": str(p.id) + "_counter", "size": Vector3(0.8, 1.0, 2.2), "center": Vector3(s.x * 0.5 - 0.4, 0, 0), "nav": true },
			]
		_:
			local = [{ "id": str(p.id), "size": s, "center": Vector3.ZERO, "nav": true }]
	var out: Array = []
	for l in local:
		var sz: Vector3 = l.size
		if posmod(turn, 2) == 1:
			sz = Vector3(sz.z, sz.y, sz.x)
		out.append({ "id": str(l.id), "size": sz, "center": xf * (l.center as Vector3), "nav": bool(l.nav) })
	return out


## The home's furniture colliders in the ranch's frame, [{ size (turned), center
## (the middle of its foot), basis (the piece's turn) }]: in the ranch's body
## only, never the ship's ground. Only for a house lived in.
static func home_inside_solids(l: Dictionary) -> Array:
	var out: Array = []
	for p in pieces_of(l, "home"):
		var xf := piece_xf(p)
		for b in RanchHouse.inside_solids(size_of("home"), kind_cfg("home"), RanchHouse.style_of(p)):
			out.append({ "size": b.size, "center": xf * (b.center as Vector3), "basis": xf.basis * (b.get("basis", Basis.IDENTITY) as Basis) })
	return out


## The house's doorway's middle at floor level (ranch frame) for home piece `p`.
static func home_door_local(p: Dictionary) -> Vector3:
	return piece_xf(p) * Vector3(RanchHouse.door_x(size_of("home"), kind_cfg("home")), 0, 0)


## Every solid box of the ranch for layout `l`: the walls, the gate (barred while
## `shut`) and each piece's. The ship's ground and the site's colliders.
static func all_solids(l: Dictionary, shut: bool) -> Array:
	var out: Array = []
	for b in wall_boxes(float(l.get("size", 64)), shut):
		out.append({ "id": str(b.id), "size": WorldGround._v3(b.size), "center": WorldGround._v3(b.position), "nav": true })
	for p in l.get("pieces", []):
		out.append_array(solids(p, shut))
	for b in cfg().get("outside", {}).get("buildings", []):
		if str(b.get("look", "")) != "street_lamp":
			out.append({ "id": str(b.id), "size": WorldGround._v3(b.size), "center": WorldGround._v3(b.position), "nav": true })
	return out


## The ranch's boxes into the ship's ground `ground`, in frame `xf` (the ranch's
## on the ball). Marked "own": the site builds their colliders, not WorldScenery
## (they change when the plan is closed). Any there before go first.
static func add_to_ground(ground: WorldGround, xf: Transform3D, l: Dictionary = {}, shut := true) -> void:
	remove_from_ground(ground)
	if l.is_empty():
		l = layout()
		shut = not owned()
	for b in all_solids(l, shut):
		var c: Vector3 = b.center
		var s: Vector3 = b.size
		ground.add_box(GROUND_PREFIX + str(b.id), "solid", Vector3(c.x - s.x * 0.5, c.y, c.z - s.z * 0.5),
			Vector3(c.x + s.x * 0.5, c.y + s.y, c.z + s.z * 0.5), "", false, xf)
		ground.boxes[-1]["own"] = true
	ground.invalidate_index()


static func remove_from_ground(ground: WorldGround) -> void:
	ground.boxes = ground.boxes.filter(func(b): return not str(b.id).begins_with(GROUND_PREFIX))
	ground.invalidate_index()


# ------------------------------------------------------------------ where things are

## The landmark in the home world ({} when it has none).
static func landmark() -> Dictionary:
	for lm in CoreContent.shared().world_for_town("port_town").get("landmarks", []):
		if str(lm.get("location", "")) == ID:
			return lm
	return {}


## The ranch's frame in the world on `ground` (its gate +x), or identity with no landmark.
static func frame(ground: WorldGround) -> Transform3D:
	if ground == null:
		return Transform3D.IDENTITY
	if ground.sphere() != null:
		return frame_on(ground.sphere())
	var lm := landmark()
	var at := WorldGround._v3(lm.get("at", [0, 0, 0]))
	return Transform3D(Basis(Vector3.UP, yaw()), Vector3(at.x, ground.terrain.height_at(at.x, at.z), at.z))


## The same on the planet's ball `sp` alone (before the ship's ground is built).
static func frame_on(sp: PlanetSphere) -> Transform3D:
	var lm := landmark()
	if lm.is_empty() or sp == null:
		return Transform3D.IDENTITY
	var at := WorldGround._v3(lm.get("at", [0, 0, 0]))
	var base := sp.surface_at(at.x, at.z)
	return Transform3D(PlanetSphere.tilt_to(sp.up_at(base)) * Basis(Vector3.UP, yaw()), base)


## The landmark's own yaw (radians).
static func yaw() -> float:
	return deg_to_rad(float(landmark().get("yaw_deg", 0.0)))


## A point in the ranch's frame, in the world, on the sand of `ground`
## (`local.y` metres up off it).
static func on_sand(ground: WorldGround, xf: Transform3D, local: Vector3) -> Vector3:
	if ground != null and ground.sphere() != null:
		return on_ball(ground.sphere(), xf, local)
	var p: Vector3 = xf * Vector3(local.x, 0.0, local.z)
	p.y = (ground.terrain.height_at(p.x, p.z) if ground != null else p.y) + local.y
	return p


static func on_ball(sp: PlanetSphere, xf: Transform3D, local: Vector3) -> Vector3:
	var p: Vector3 = xf * Vector3(local.x, 0.0, local.z)
	var dir := (p - sp.center).normalized()
	return sp.center + dir * (sp.radius + sp.elevation(dir) + local.y)


## Where T-52 stands (ranch frame): outside the gate, beside its south post.
static func t52_local(size: float) -> Vector3:
	var o: Array = cfg().get("outside", {}).get("t52", [3.2, 9.4])
	return Vector3(half(size) + float(o[0]), 0.0, float(o[1]))


## Where you stand when the plan closes (ranch frame): in front of T-52.
static func plan_exit_local(size: float) -> Vector3:
	return t52_local(size) + Vector3(2.2, 0.0, -1.2)


## Where you wake (ranch frame): beside the bed.
static func bed_side_local(l: Dictionary = {}) -> Vector3:
	if l.is_empty():
		l = layout()
	var homes := pieces_of(l, "home")
	if homes.is_empty():
		return Vector3.ZERO
	return piece_xf(homes[0]) * RanchHouse.bed_side(size_of("home"), kind_cfg("home"))


## The bed itself (ranch frame), for [E].
static func bed_local(l: Dictionary = {}) -> Vector3:
	if l.is_empty():
		l = layout()
	var homes := pieces_of(l, "home")
	if homes.is_empty():
		return Vector3.ZERO
	return piece_xf(homes[0]) * RanchHouse.bed_at(size_of("home"), kind_cfg("home"))


## The bed's frame (ranch frame): RanchHouse.bed_xf where the home stands.
static func bed_xf_local(l: Dictionary = {}) -> Transform3D:
	if l.is_empty():
		l = layout()
	var homes := pieces_of(l, "home")
	if homes.is_empty():
		return Transform3D.IDENTITY
	return piece_xf(homes[0]) * RanchHouse.bed_xf(size_of("home"), kind_cfg("home"))


## [middle (ranch frame), yaw (in the ranch's frame)] of the first piece of
## `kind` ([] when there is none): the pad, the garage, the refinery.
static func spot_local(kind: String, l: Dictionary = {}) -> Array:
	if l.is_empty():
		l = layout()
	var ps := pieces_of(l, kind)
	if ps.is_empty():
		return []
	var xf := piece_xf(ps[0])
	return [xf.origin, float(posmod(int(ps[0].get("turn", 0)), 4)) * PI * 0.5]


## A ranch-frame spot in the world: [position on the sand (`lift` metres up),
## yaw round the ground's up there]. `nose`: the turn from the piece's +x to the
## thing's -z (ships and speeders face -z: NOSE_OUT points them out of their
## piece's +x side, through the garage's mouth).
const NOSE_OUT := -PI * 0.5

static func world_spot(ground: WorldGround, local: Array, nose := NOSE_OUT, lift := 0.0) -> Array:
	if local.is_empty() or landmark().is_empty() or ground == null:
		return []
	var l: Vector3 = local[0]
	return [on_sand(ground, frame(ground), Vector3(l.x, lift, l.z)), yaw() + float(local[1]) + nose]


## Where you wake, in the world: beside the bed. INF when there is no ranch here.
static func wake_world(sp: PlanetSphere) -> Vector3:
	if sp == null or landmark().is_empty():
		return Vector3.INF
	return on_ball(sp, frame_on(sp), bed_side_local())


## How many landing pads the yard has: your first that many ships have one each.
static func pad_count(l: Dictionary = {}) -> int:
	return pieces_of(l if not l.is_empty() else layout(), "pad").size()


## A ship's spot on pad `i` (the layout's order): [foot on the pad's top, yaw]
## ([] with no ranch, or fewer pads).
static func pad_spot(ground: WorldGround, i := 0) -> Array:
	var ps := spots_local("pad")
	if i < 0 or i >= ps.size():
		return []
	return world_spot(ground, ps[i], NOSE_OUT, size_of("pad").y)


## [middle, yaw] (ranch frame, as spot_local) of every piece of `kind`, in the
## layout's order: the garages, the pads.
static func spots_local(kind: String, l: Dictionary = {}) -> Array:
	if l.is_empty():
		l = layout()
	var out: Array = []
	for p in pieces_of(l, kind):
		out.append([piece_xf(p).origin, float(posmod(int(p.get("turn", 0)), 4)) * PI * 0.5])
	return out


## How many garages the yard has: your first that many speeders wait in them.
static func garage_count(l: Dictionary = {}) -> int:
	return pieces_of(l if not l.is_empty() else layout(), "garage").size()


## Speeder `i`'s spot in garage `i` (the layout's order), its nose out of the
## mouth: [foot, yaw]. [] when the yard has fewer garages.
static func garage_spot(ground: WorldGround, i := 0) -> Array:
	var gs := spots_local("garage")
	if i < 0 or i >= gs.size():
		return []
	return world_spot(ground, gs[i], NOSE_OUT)


## The ranch is where the home planet's player wakes (owned, on the home planet).
static func wakes_here() -> bool:
	return owned() and GameFlow.current_planet_id() == PlanetGen.home_id() and not landmark().is_empty()


## How close to the ranch's middle (metres along the ground) Z lands you on its pad.
static func land_reach() -> float:
	return float(cfg().get("ship", {}).get("land_reach_m", 1200.0))


## Within `r` metres (along the ground) of the ranch's middle.
static func near(ground: WorldGround, p: Vector3, r: float) -> bool:
	if landmark().is_empty() or ground == null:
		return false
	var c := frame(ground).origin
	var u := ground.up_at(c)
	var d := p - c
	return (d - u * d.dot(u)).length() <= r
