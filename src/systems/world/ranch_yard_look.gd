class_name RanchYardLook
extends RefCounted
## The ranch's yard, one piece at a time (issue #993): the walls and the gate, and
## every piece of a layout (HomeRanch) as the real building, stall, camp or decor,
## through the ranch's building kit (Ranches.RanchKit). The yard in the world
## (RanchHomeSite._dress) and T-52's 3D miniature (RanchMiniature) both build
## with this, so the two can never drift apart.
##
## Parts go into the kit (and stalls into a list) until flush() puts them under a
## node: one mesh a material (render rule 1). The refinery is a node of its own
## (refinery()), the people are posed figures (figure()).

const TownMarket := preload("res://src/systems/world/town_market.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")

var kit                                ## Ranches.RanchKit
var mats: LookMaterials
var market                             ## TownMarket on the same kit
var lived := false                     ## yours (clean, lit, open) or the wreck
var wall: Material
var cap: Material
var banner: Material
var stalls: Array = []                 ## stall boxes waiting for flush()
var trades: Dictionary = {}            ## stall box id -> its trader's wares
var homes: Array = []                  ## [xf, size, cfg, style] of each home dressed: its inside is the caller's
var extras: Array = []                 ## nodes (the camp's fire light) added by flush()
## Each stall's place in the whole row (box id -> i), so a stall dressed alone has
## the colour it has in the yard. Empty: the row is dressed together (string lights too).
var stall_order: Dictionary = {}
var _looks: Dictionary = {}
static var _embers: Dictionary = {}    ## LookMaterials id -> the camp's embers: one material for every rebuild


func _init(p_mats: LookMaterials, env: LookEnvironment, look_cfg: Dictionary, p_lived: bool) -> void:
	mats = p_mats
	lived = p_lived
	kit = Ranches.RanchKit.new(mats, env)
	market = TownMarket.new(kit)
	_looks = CoreContent.read_json(ItemKit.LOOKS_PATH).get("stalls", {}).get("vendors", {})
	var dirt := 1.0e7 if not lived else -1.0e7               # the plaster shader's dirt: all over the wreck
	wall = mats.plaster(dirt, -1.0e7, LookMaterials.CLOTH_SAND, Color(str(look_cfg.get("wall", "#d6c09c"))))
	cap = mats.plaster(dirt, -1.0e7, LookMaterials.CLOTH_SAND, Color(str(look_cfg.get("cap", "#b89a72"))))
	banner = mats.canvas(Color(str(look_cfg.get("banner", LookMaterials.CLOTH_TEAL.to_html()))))


## The order the yard's stall row is dressed in: every stall box id (the yard's
## pieces and the market row outside), sorted, as TownMarket.dress sorts them.
static func stall_row(l: Dictionary, outside: Dictionary) -> Dictionary:
	var ids: Array = []
	for p in l.get("pieces", []):
		if str(HomeRanch.kind_cfg(str(p.get("kind", ""))).get("look", "")) in ["stall", "droid_post"]:
			ids.append("ranch_%s" % p.id)
	for b in outside.get("buildings", []):
		if str(b.get("look", "")) == "stall":
			ids.append("ranch_%s" % b.id)
	ids.sort()
	var out := {}
	for i in ids.size():
		out[ids[i]] = i
	return out


## The walls and the gate of a yard `size` a side (barred while it is not yours),
## in `style`: one of the home's styles (RanchHouse.styles()), in that house's
## own materials. "lookout" (and "") is the plaster wall the yard always had.
func walls(size: float, style := "") -> void:
	var st := _wall_set(style)
	for b in HomeRanch.wall_boxes(size, not lived):
		var s := WorldGround._v3(b.size)
		var c := WorldGround._v3(b.position)
		kit._xf = Transform3D.IDENTITY
		match str(b.look):
			"wall":
				_wall_run(c, s, st, float(st.cap_h), float(st.cap_out))
			"gate":
				_wall_run(c, s, st, float(st.get("gate_cap_h", float(st.cap_h) * 1.6)), float(st.cap_out) + 0.15, false)
				if lived:
					kit.part(kit.box(0.05, 2.4, s.z * 0.7), banner, c + Vector3(s.x * 0.5 + 0.04, s.y - 1.7, 0))
					kit.part(kit.box(0.25, 0.25, 0.25), kit.door_glow, c + Vector3(0, s.y + 0.48, 0))
			"gate_bar":
				# Planks nailed across the gap and a chain: shut since the last owner left.
				for k in 4:
					kit.part(kit.box(0.16, 0.3, s.z + 0.6), kit.crate_woods[k % kit.crate_woods.size()],
						c + Vector3(0.1, 0.5 + k * 0.7, 0), Basis(Vector3.RIGHT, 0.03 * (k - 1.5)))
				for side: float in [-1.0, 1.0]:
					kit.part(kit.box(0.12, s.y, 0.12), kit.metal, c + Vector3(0.2, s.y * 0.5, side * s.z * 0.25))


## A wall style's materials and numbers: the body and its cap always; a footing,
## posts along it and a glowing strip under the cap where the style has them.
func _wall_set(style: String) -> Dictionary:
	var st := { "body": wall, "cap": cap, "cap_h": 0.22, "cap_out": 0.25, "gate_cap_h": 0.35 }
	if style == "" or style == "lookout" or not RanchHouse.styles().has(style):
		return st
	var Looks := RanchHouse.Looks
	var h = Looks._h(kit, mats, HomeRanch.size_of("home"), HomeRanch.kind_cfg("home"), RanchHouse.look_of(style), lived)
	match style:
		"bungalow":
			# Planks in a steel frame, as the cabin: plank boards, a trim rail on top,
			# a steel post every few metres and a steel plinth.
			st.body = h.wood("plank_dark")
			st.cap = h.wood("trim")
			st.cap_h = 0.18
			st.cap_out = 0.18
			st.post = h.mats.painted(h.col("steel_dark"), 0.6, 0.5)
			st.post_every = 4.0
			st.post_out = 0.24
			st.foot = st.post
			st.foot_h = 0.45
		"casa":
			# Stone on a stucco footing, a terracotta cap.
			st.body = h.stone()
			st.cap = h.flat("terracotta", 0.8)
			st.cap_h = 0.26
			st.cap_out = 0.45
			st.foot = h.plaster("stucco")
			st.foot_h = 0.55
		"noir":
			# The station's hull plate, a trim band on top with a neon line under it
			# both sides, a trim pilaster every few metres.
			st.body = h.station("wall", "hull")
			st.cap = h.station("trim", "trim")
			st.cap_h = 0.24
			st.cap_out = 0.2
			st.post = st.cap
			st.post_every = 8.0
			st.post_out = 0.3
			st.glow = h.lit("neon_b", 3.0)
	return st


## One run of wall (or a gate post) at `c`, `s` its box: the body sunk 0.6 into
## the sand, the cap, and the style's footing, posts and glow.
func _wall_run(c: Vector3, s: Vector3, st: Dictionary, cap_h: float, cap_out: float, extras := true) -> void:
	kit.part(kit.box(s.x, s.y + 0.6, s.z), st.body, c + Vector3(0, (s.y - 0.6) * 0.5, 0))
	kit.part(kit.box(s.x + cap_out, cap_h, s.z + cap_out), st.cap, c + Vector3(0, s.y + cap_h * 0.5, 0))
	var along_x := s.x >= s.z
	var t := s.z if along_x else s.x
	var length := s.x if along_x else s.z
	if st.has("foot"):
		var fh := float(st.foot_h)
		var fs := Vector3(length + 0.16, fh + 0.3, t + 0.16) if along_x else Vector3(t + 0.16, fh + 0.3, length + 0.16)
		kit.part(kit.box(fs.x, fs.y, fs.z), st.foot, c + Vector3(0, (fh - 0.3) * 0.5, 0))
	if not extras:
		return
	if st.has("post"):
		var n := maxi(1, int(floor(length / float(st.post_every))))
		for i in n + 1:
			var u := -length * 0.5 + length * float(i) / float(n)
			var ps := Vector3(0.36, s.y + 0.42, t + float(st.post_out))      # sunk 0.3, its top 0.12 into the cap
			var off := Vector3(u, 0, 0) if along_x else Vector3(0, 0, u)
			kit.part(kit.box(ps.x if along_x else ps.z, ps.y, ps.z if along_x else ps.x), st.post,
				c + off + Vector3(0, (s.y - 0.18) * 0.5, 0))
	if st.has("glow"):
		for side: float in [-1.0, 1.0]:
			var off := Vector3(0, s.y - 0.35, side * (t * 0.5 + 0.03)) if along_x else Vector3(side * (t * 0.5 + 0.03), s.y - 0.35, 0)
			kit.part(kit.box(length if along_x else 0.04, 0.06, 0.04 if along_x else length), st.glow, c + off)


## Piece `p` of the layout, where it stands (its "at" and "turn"). People and the
## refinery are not parts (figure(), refinery()).
func piece(p: Dictionary) -> void:
	var k := str(p.get("kind", ""))
	var kc := HomeRanch.kind_cfg(k)
	if bool(kc.get("npc", false)):
		return
	var xf := HomeRanch.piece_xf(p)
	var s := HomeRanch.size_of(k)
	match str(kc.get("look", "")):
		"home":
			var style := RanchHouse.style_of(p)
			RanchHouse.dress(kit, mats, xf, s, kc, style, lived)     # the wreck's doorway boarded or locked
			homes.append([xf, s, kc, style])
		"garage":
			_garage(xf, s)
		"pad":
			_pad(xf, s)
		"camp":
			_camp(xf)
		"banner":
			_banner(xf, s)
		"boulder":
			kit._xf = xf
			kit.part(kit.ball(s.x * 0.5, s.y * 1.6, true, 10), mats.rock(-1.0e7), Vector3(0, -s.y * 0.3, 0))
		"refinery":
			pass                     # its own node (refinery())
		"stall", "droid_post":
			var bb := HomeRanch.building(p)
			var c := WorldGround._v3(bb.position)
			var f := HomeRanch.turned(Vector3(1, 0, 0), int(p.get("turn", 0)))
			if str(kc.look) == "droid_post":
				var hut := { "id": "ranch_%s_hut" % p.id, "look": "hut_round", "face": bb.face, "wall_mat": wall }
				var hs := Vector3(s.x * 0.62, s.y, s.z)
				var hc := c - f * (s.x * 0.19)
				var hw := HomeRanch.turned(hs, int(p.get("turn", 0))).abs()
				hut["min"] = [hc.x - hw.x * 0.5, 0, hc.z - hw.z * 0.5]
				hut["max"] = [hc.x + hw.x * 0.5, hs.y, hc.z + hw.z * 0.5]
				kit.build(hut)
				kit.antennas(Vector3(0, hs.y, 0), 4.0)
				c = c + f * (s.x * 0.5 - 0.4)
			var w := 2.6 if str(kc.look) == "stall" else 2.2
			var ext := HomeRanch.turned(Vector3(1.0, 1.0, w), int(p.get("turn", 0))).abs()
			var box := { "id": "ranch_%s" % p.id, "face": bb.face, "look": "stall",
				"min": [c.x - ext.x * 0.5, 0, c.z - ext.z * 0.5], "max": [c.x + ext.x * 0.5, 1.0, c.z + ext.z * 0.5] }
			stalls.append(box)
			if lived:
				add_trade(box.id, "droid_merchant" if bool(kc.get("droid", false)) else str(kc.get("vendor", "")))
		_:
			var bb := HomeRanch.building(p)
			var c := WorldGround._v3(bb.position)
			var bs := WorldGround._v3(bb.size)
			kit.build({ "id": "ranch_%s" % p.id, "face": bb.face, "look": str(kc.look), "wall_mat": wall,
				"min": [c.x - bs.x * 0.5, 0, c.z - bs.z * 0.5], "max": [c.x + bs.x * 0.5, bs.y, c.z + bs.z * 0.5] })


## Stall `box_id` shows `vendor`'s wares (a vendor id of ItemKit's stall looks).
func add_trade(box_id: String, vendor: String) -> void:
	var trade: Dictionary = _looks.get(vendor, {})
	if not trade.is_empty():
		trades[box_id] = trade


## Everything queued, under `parent` in `frame`: the stalls, one mesh a material,
## the extras. Returns the number of parts.
func flush(parent: Node3D, frame := Transform3D.IDENTITY) -> int:
	if stall_order.is_empty():
		market.dress(parent, stalls, {}, trades)
	else:
		for b in stalls:
			market.dress_one(parent, b, int(stall_order.get(str(b.id), 0)), trades.get(str(b.id), {}))
	stalls.clear()
	trades.clear()
	var n: int = kit.flush_merged(parent, frame)
	for e in extras:
		parent.add_child(e)
	extras.clear()
	return n


## The house's own door while it is yours: a panel in the style's finish (planks,
## or the station's panel), shut, at its front wall. The yard slides it open as you
## come (RanchHomeSite._tick_door). Its shut transform is in the meta "shut".
func door(xf: Transform3D, s: Vector3, kc: Dictionary, style: String) -> MeshInstance3D:
	var b := RanchHouse.room_b("home", s, kc)
	var w := OutpostRoom.wall(b)
	var dw := OutpostRoom.door_width(b)
	var dh := OutpostRoom.door_height(b)
	var d := MeshInstance3D.new()
	d.name = "HomeDoor"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.08, dh, dw)
	d.mesh = bm
	d.material_override = RanchHouse.door_mat(kit, mats, style)
	var shut := xf * Transform3D(Basis.IDENTITY, Vector3(RanchHouse.door_x(s, kc) - w - 0.1, dh * 0.5, 0))   # clear of the lining
	d.transform = shut
	d.set_meta("shut", shut)
	return d


## Skrugs's kind of garage: three walls you drive into and a roof, a work light
## under it, a lamp over the mouth, an oil stain and a parts rack.
func _garage(xf: Transform3D, s: Vector3) -> void:
	kit._xf = xf
	var w := 0.3
	kit.part(kit.box(w, s.y + 0.4, s.z), wall, Vector3(-s.x * 0.5 + w * 0.5, (s.y - 0.4) * 0.5, 0))
	for side: float in [-1.0, 1.0]:
		kit.part(kit.box(s.x, s.y + 0.4, w), wall, Vector3(0, (s.y - 0.4) * 0.5, side * (s.z * 0.5 - w * 0.5)))
	kit.part(kit.box(s.x + 0.5, w, s.z + 0.3), cap, Vector3(0.1, s.y - w * 0.5, 0))
	kit.part(kit.box(s.x - 0.6, 0.02, s.z - 1.0), mats.flat(Color("#3a332c"), 0.95), Vector3(0.2, 0.01, 0))
	if lived:
		kit.part(kit.box(s.x * 0.6, 0.05, 0.25), kit.window_glow, Vector3(0, s.y - w - 0.05, 0))
		kit.part(kit.box(0.2, 0.12, s.z * 0.5), kit.door_glow, Vector3(s.x * 0.5 + 0.2, s.y - 0.3, 0))
	kit.part(kit.box(0.5, 1.8, 1.6), kit.metal, Vector3(-s.x * 0.5 + 0.6, 0.9, s.z * 0.5 - 1.2))
	for k in 3:
		kit.part(kit.box(0.4, 0.04, 1.5), kit.trim, Vector3(-s.x * 0.5 + 0.6, 0.5 + k * 0.6, s.z * 0.5 - 1.2))


## The landing pad: a steel plate with a painted ring and a lamp at each corner.
func _pad(xf: Transform3D, s: Vector3) -> void:
	kit._xf = xf
	kit.part(kit.box(s.x, s.y + 0.3, s.z), mats.pad_metal(s.x * 0.5, 0.45 if lived else 0.9), Vector3(0, (s.y - 0.3) * 0.5, 0))
	kit.part(kit.box(s.x + 0.3, s.y * 0.6, 0.3), kit.trim, Vector3(0, s.y * 0.3, s.z * 0.5))
	kit.part(kit.box(s.x + 0.3, s.y * 0.6, 0.3), kit.trim, Vector3(0, s.y * 0.3, -s.z * 0.5))
	kit.part(kit.box(0.3, s.y * 0.6, s.z), kit.trim, Vector3(s.x * 0.5, s.y * 0.3, 0))
	kit.part(kit.box(0.3, s.y * 0.6, s.z), kit.trim, Vector3(-s.x * 0.5, s.y * 0.3, 0))
	var paint := mats.flat(Color("#e0b040") if lived else Color("#7a6a50"), 0.7)
	kit.part(kit.ring(s.x * 0.3, s.x * 0.34, s.y, s.y + 0.015, 32), paint, Vector3.ZERO)
	kit.part(kit.box(0.4, 0.015, s.z * 0.36), paint, Vector3(0, s.y + 0.008, 0))
	if not lived:
		return
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			kit.part(kit.box(0.3, 0.12, 0.3), kit.door_glow, Vector3(sx * (s.x * 0.5 - 0.4), s.y + 0.06, sz * (s.z * 0.5 - 0.4)))


## The campsite: a ring of stones with embers, crates round it to sit on (their
## colliders are in the yard's body) and the fire's light.
func _camp(xf: Transform3D) -> void:
	kit._xf = xf
	var stone := mats.flat(Color("#6f655b"), 0.95)
	kit.part(kit.ring(0.7, 1.05, -0.1, 0.35), stone, Vector3.ZERO)
	for i in 4:
		var a := TAU * (float(i) + 0.35) / 4.0
		kit.part(kit.box(0.7, 0.45, 0.6), kit.crate_woods[i % kit.crate_woods.size()],
			Vector3(cos(a), 0, sin(a)) * 2.6 + Vector3(0, 0.22, 0), Basis(Vector3.UP, a + 0.4))
	if not lived:
		kit.part(kit.cyl(0.6, 0.6, 0.08, 10), mats.flat(Color("#2a2522"), 0.95), Vector3(0, 0.05, 0))
		return
	var ember: StandardMaterial3D = _embers.get(mats.get_instance_id(), null)
	if ember == null:
		ember = mats.glow(Color("#ff7a2a"))
		ember.emission_energy_multiplier = 2.5
		_embers[mats.get_instance_id()] = ember
	kit.part(kit.cyl(0.65, 0.65, 0.12, 12), ember, Vector3(0, 0.08, 0))
	var light := OmniLight3D.new()
	light.name = "CampFire"
	light.light_color = Color("#ff9a4a")
	light.light_energy = 1.6
	light.omni_range = 9.0
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 120.0
	light.distance_fade_length = 30.0
	light.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 0))
	extras.append(light)


## A banner on a pole: the ranch's colours.
func _banner(xf: Transform3D, s: Vector3) -> void:
	kit._xf = xf
	kit.part(kit.cyl(0.06, 0.08, s.y, 8), kit.metal, Vector3(0, s.y * 0.5, 0))
	kit.part(kit.box(0.04, s.y * 0.45, s.z * 0.9), banner, Vector3(0.05, s.y * 0.68, s.z * 0.45))
	kit.part(kit.box(0.3, 0.1, 0.3), kit.trim, Vector3(0, 0.05, 0))


# ------------------------------------------------------------------ the refinery

## The refinery for piece `p`: its first tank (QuantoniumRefinery), where it
## stands on the piece's floor (HomeRanch.tank_spots). Not yet in the tree or
## built: the caller adds it, then build_refinery() adds the other tanks and the
## floor under them as its children.
static func refinery(p: Dictionary, label: String, host = null) -> QuantoniumRefinery:
	var q := QuantoniumRefinery.new()
	q.name = "RanchRefinery"
	q.host = host
	q.label = label
	q.invulnerable = true
	var tanks := HomeRanch.refinery_tanks()
	q.transform = HomeRanch.piece_xf(p) * Transform3D(Basis.IDENTITY, _tank_at(tanks[0]))
	q.set_meta("piece", p.duplicate(true))
	return q


## Build refinery `q` (in the tree) in the ranch's style: its own tank, then each
## other tank (a QuantoniumRefinery of its own style beside it, invulnerable,
## the cold ruin with it), then the steel floor they stand on (with mats).
static func build_refinery(q: QuantoniumRefinery, p_mats: LookMaterials, p_lived: bool) -> void:
	var w: Material = p_mats.plaster(-1.0e7, -1.0e7, LookMaterials.CLOTH_SAND, Color("#cbb594")) if p_mats != null else null
	var mark: Material = p_mats.flat(LookMaterials.CLOTH_TEAL, 0.6, 0.2) if p_mats != null else null
	var tanks := HomeRanch.refinery_tanks()
	var at0 := _tank_at(tanks[0])
	q.build(str(tanks[0].get("style", "core")), p_mats, w, mark, 0.6, "ranch_home")
	for i in range(1, tanks.size()):
		var t := QuantoniumRefinery.new()
		t.name = "Tank%d" % i
		t.host = q.host
		t.label = q.label
		t.invulnerable = true
		t.position = _tank_at(tanks[i]) - at0
		q.add_child(t)
		t.build(str(tanks[i].get("style", "globe")), p_mats, w, mark, 0.6, "ranch_home_%d" % i)
		if not p_lived:
			t.cold_ruin()
	if p_mats != null:
		var s := HomeRanch.size_of("refinery")
		var fh := HomeRanch.refinery_floor_h()
		var floor := MeshInstance3D.new()
		floor.name = "RefineryFloor"
		floor.mesh = LookMeshKit.box(Vector3(s.x, fh + 0.3, s.z))
		floor.material_override = p_mats.pad_metal(s.x * 0.5, 0.45 if p_lived else 0.9)
		floor.position = Vector3(-at0.x, (fh - 0.3) * 0.5 - at0.y, -at0.z)
		q.add_child(floor)
	if not p_lived:
		q.cold_ruin()


## Where tank entry `t` stands in its piece's frame: on the floor.
static func _tank_at(t: Dictionary) -> Vector3:
	var a: Array = t.get("at", [0.0, 0.0])
	return Vector3(float(a[0]), HomeRanch.refinery_floor_h(), float(a[1]))


## Every tank of refinery `q`: itself and the ones build_refinery() added.
static func tanks_of(q: QuantoniumRefinery) -> Array:
	var out: Array = [q]
	for c in q.get_children():
		if c is QuantoniumRefinery:
			out.append(c)
	return out


## The refinery's glow (QuantoniumRefinery.own_glow, { mat, light }) on all its
## tanks: the first tank's own material, shared by the others, so the fill shows
## on both; their lamps follow the first's.
static func own_glow(q: QuantoniumRefinery) -> Dictionary:
	var g := q.own_glow()
	var lights: Array = [g.get("light")] if g.get("light") != null else []
	for t in tanks_of(q).slice(1):
		(t as QuantoniumRefinery).share_glow(g.get("mat"))
		var l = (t as QuantoniumRefinery).own_glow().get("light")
		if l != null:
			lights.append(l)
	g["lights"] = lights
	return g


# ------------------------------------------------------------------ people

## A person piece's soldier profile (its look: archetype, outfit, look_scale).
static func profile_of(kind: String) -> Dictionary:
	return CoreContent.shared().get_soldier(str(HomeRanch.kind_cfg(kind).get("soldier", "ranch_local")))


## A person piece as a posed figure: the real look on the one skeleton, its own
## pose (the rancher shoulders a rifle), no brain. Facing the piece's +x, its feet
## on y = 0, at the origin (the caller places it).
static func figure(ck: CharacterKit, kind: String) -> Node3D:
	var prof := profile_of(kind)
	var body := ck.build(str(prof.get("archetype", "local")), "", prof.get("outfit", {}))
	if prof.has("look_scale"):
		body.scale *= float(prof.look_scale)
	var holder := Node3D.new()
	holder.name = "Figure"
	holder.add_child(body)
	body.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(body.scale), Vector3.ZERO)
	return holder
