class_name RanchHouse
extends RefCounted
## The ranch's home (issue #918): a house you walk into, in one of three styles
## T-52's plan picks (the layout's home piece carries its "style"): the Ranch
## Bungalow (a log cabin), the Lydian Casa (stone, terracotta, string lights) and
## the Noir Hab (the station's metal and neon). Every style has the same room:
##   - the piece's box (the location palette's "home"), less its "porch" in front
##     of the door: a deck, a patio or a landing, inside the piece's footprint,
##   - the room is OutpostRoom.shell (walls, a roof, a doorway in its +x face that
##     ships and speeders still hit round),
##   - inside, the station's homes studio (StudioHome): a lounge by the door, a
##     kitchen, a partition and the bedroom at the back. The floors, walls and the
##     furniture's finishes are the style's (content/look/ranch_homes.json).
##
## Pure layout in the house's frame (the piece's: x out through the door, the
## middle of its floor at the origin). Colliders are data, built with the look
## off too (render rule 9): solids() the room, the roof and what stands on the
## porch, in the ship's ground; inside_solids() the furniture, whole pieces
## (the couch with its back and arms, the table with its top), in the ranch's
## body only. Nothing drawn here collides. dress() queues the outside on the
## ranch's building kit (RanchHouseLooks, one function a style), dress_inside()
## the inside. Render rules: boxes merged by the kit, no lights (glowing
## materials), no new shaders (the planks, plaster, rock and station metal are
## all drawn on the home planet already).

const SHADER := preload("res://src/systems/look/shaders/cruiser_metal.gdshader")
const Looks := preload("res://src/systems/world/ranch_house_looks.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const LOOK_PATH := "res://content/look/ranch_homes.json"
const STUDIO_K := 0                     ## the studio's fabric pick and kitchen side

static var _finish_mats: Dictionary = {}   ## "<finish>/<tint>" -> ShaderMaterial, shared by every house
static var _glows: Dictionary = {}
static var _look: Dictionary = {}


# ------------------------------------------------------------------ styles

static func look() -> Dictionary:
	if _look.is_empty():
		_look = CoreContent.read_json(LOOK_PATH)
	return _look


## The styles T-52's plan offers, in order.
static func styles() -> Array:
	return (HomeRanch.kind_cfg("home").get("styles", {}) as Dictionary).keys()


## Home piece `p`'s style (the palette's default when it names none or one there
## is not).
static func style_of(p: Dictionary) -> String:
	var s := str(p.get("style", ""))
	if styles().has(s):
		return s
	return str(HomeRanch.kind_cfg("home").get("style", "bungalow"))


static func label_of(style: String) -> String:
	return str(HomeRanch.kind_cfg("home").get("styles", {}).get(style, {}).get("label", style))


## The style after `style` (T-52's plan's Style button).
static func next_style(style: String) -> String:
	var all := styles()
	if all.is_empty():
		return style
	return str(all[(all.find(style) + 1) % all.size()])


static func look_of(style: String) -> Dictionary:
	return look().get(style, look().get("bungalow", {}))


# ------------------------------------------------------------------ the room

static func wall_of(kc: Dictionary) -> float:
	return float(kc.get("room", {}).get("wall", OutpostRoom.WALL))


static func porch_of(kc: Dictionary) -> float:
	return float(kc.get("porch", 0.0))


## The doorway's outside face, x in the house's frame.
static func door_x(size: Vector3, kc: Dictionary) -> float:
	return size.x * 0.5 - porch_of(kc)


## The room's box: the piece's less the porch.
static func room_size(size: Vector3, kc: Dictionary) -> Vector3:
	return Vector3(size.x - porch_of(kc), size.y, size.z)


## The middle of the room's floor in the house's frame.
static func room_mid(size: Vector3, kc: Dictionary) -> Vector3:
	return Vector3(-porch_of(kc) * 0.5, 0, 0)


## The room as OutpostRoom's building ({ id, size, position, room }).
static func room_b(id: String, size: Vector3, kc: Dictionary) -> Dictionary:
	var rs := room_size(size, kc)
	var rm := room_mid(size, kc)
	return { "id": id, "size": [rs.x, rs.y, rs.z], "position": [rm.x, 0, rm.z], "room": kc.get("room", {}) }


## The room's frame in the house's: x in from the door's inside face, z across.
static func studio_xf(size: Vector3, kc: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), Vector3(door_x(size, kc) - wall_of(kc), 0, 0))


## How deep the room is inside.
static func depth(size: Vector3, kc: Dictionary) -> float:
	return room_size(size, kc).x - 2.0 * wall_of(kc)


## Half its width inside, less a hand's room off the wall.
static func half_in(size: Vector3, kc: Dictionary) -> float:
	return size.z * 0.5 - wall_of(kc) - 0.15


static func bed_at(size: Vector3, kc: Dictionary) -> Vector3:
	return studio_xf(size, kc) * StudioHome.bed_at(depth(size, kc), kc.get("studio", {}))


## The bed's own frame (the house's): its middle on the floor, x toward its foot
## (the back wall), y up, z across. BedPose and BedShot work in it.
static func bed_xf(size: Vector3, kc: Dictionary) -> Transform3D:
	return studio_xf(size, kc) * Transform3D(Basis.IDENTITY, StudioHome.bed_at(depth(size, kc), kc.get("studio", {})))


## Which side of the bed (its frame's z) the aisle is on: away from the wardrobe,
## where bed_side wakes you.
static func bed_aisle() -> float:
	return -1.0 if STUDIO_K % 2 == 0 else 1.0


## Where you wake: in the aisle beside the bed.
static func bed_side(size: Vector3, kc: Dictionary) -> Vector3:
	return studio_xf(size, kc) * StudioHome.bed_side(depth(size, kc), kc.get("studio", {}), STUDIO_K, half_in(size, kc))


## The doorway's middle at floor level, a step outside it (the house's frame).
static func door_out(size: Vector3, kc: Dictionary) -> Vector3:
	return Vector3(door_x(size, kc) + 1.0, 0, 0)


## The windows down the long walls: [middle on the outside face (house frame),
## outward side (+1 / -1 in z)], from the look's "windows".
static func windows(size: Vector3, kc: Dictionary) -> Array:
	var sx := studio_xf(size, kc)
	var out: Array = []
	for w in look().get("windows", []):
		var c: Vector3 = sx * Vector3(float(w[0]), 0, 0)
		var side := -signf(float(w[1]))            # the studio's +z is the house's -z
		out.append([Vector3(c.x, 0, side * size.z * 0.5), side])
	return out


# ------------------------------------------------------------------ colliders

## The house's solid boxes in its own frame: [{ id, size, center (the middle of
## its foot), nav }]. The room (its doorway shut while `shut`), and the style's
## roof and porch pieces (RanchHouseLooks.solids). The ship's ground and the
## ranch's body both take these.
static func solids(id: String, size: Vector3, kc: Dictionary, style: String, shut: bool) -> Array:
	var out: Array = []
	var b := room_b(id, size, kc)
	var stair := Looks.stair_of(Looks._h(null, null, size, kc, look_of(style), true))
	for part in OutpostRoom.shell(b):
		if not stair.is_empty() and str(part.id).ends_with("_roof"):
			continue
		out.append({ "id": str(part.id), "size": WorldGround._v3(part.size), "center": WorldGround._v3(part.position),
			"nav": bool(part.get("nav", true)) })
	if not stair.is_empty():               # the roof round the stairwell (the terrace you stand on)
		var h := Looks._h(null, null, size, kc, look_of(style), true)
		var k := 0
		for rp in Looks.roof_parts(h, stair):
			out.append({ "id": "%s_roof_%d" % [id, k], "size": rp[0], "center": rp[1], "nav": false })
			k += 1
	if shut:
		var w := OutpostRoom.wall(b)
		out.append({ "id": id + "_door", "size": Vector3(0.12, OutpostRoom.door_height(b), OutpostRoom.door_width(b)),
			"center": Vector3(door_x(size, kc) - w * 0.5, 0, 0), "nav": true })
	for s in Looks.solids(size, kc, style, look_of(style)):
		s["id"] = id + "_" + str(s.id)
		out.append(s)
	return out


## The furniture's colliders (the house's frame, [{ size, center, basis? }], the
## middle of each box's foot, turned by its basis): every piece you would walk
## into as one box round all of it, and the Lookout House's stair (its slabs
## tilted up the turn). Only while lived in (the wreck is bare).
static func inside_solids(size: Vector3, kc: Dictionary, style: String) -> Array:
	var sx := studio_xf(size, kc)
	var out: Array = []
	var half := half_in(size, kc)
	for f in StudioHome.furniture(0.0, depth(size, kc), STUDIO_K, kc.get("studio", {}), func(_x: float) -> float: return half):
		var sz: Vector3 = f.size
		out.append({ "size": Vector3(sz.x, sz.y, sz.z), "center": sx * (f.center as Vector3), "basis": sx.basis })
	for f in Looks.inside_solids(size, kc, style):
		out.append(f)
	return out


# ------------------------------------------------------------------ materials

## A station room finish in colour `tint` (no new shader: one ShaderMaterial a
## finish and colour, shared by every ranch house).
static func finish(name: String, tint: Color, noise: Texture2D) -> Material:
	var key := "%s/%s" % [name, tint.to_html()]
	if not _finish_mats.has(key):
		var sm := ShaderMaterial.new()
		sm.shader = SHADER
		sm.set_shader_parameter("finish", int(SpaceStation.FINISHES.get(name, 3)))
		sm.set_shader_parameter("tint", tint)
		sm.set_shader_parameter("room_n", 0.0)
		if noise != null:
			sm.set_shader_parameter("noise_tex", noise)
		_finish_mats[key] = sm
	return _finish_mats[key]


## A finish from the look ([kind, colour]): "wood" the stalls' planks, "plaster"
## the town's plaster, anything else a station room finish.
static func surface(mats: LookMaterials, spec: Array, lived := true) -> Material:
	var c := Color(str(spec[1]))
	if not lived:
		c = aged(c)
	var noise: Texture2D = mats.noise if "noise" in mats else null
	match str(spec[0]):
		"wood":
			return mats.wood(c)
		"plaster":
			return mats.plaster(-1.0e7, -1.0e7, LookMaterials.CLOTH_SAND, c)
	return finish(str(spec[0]), c, noise)


## A fixed glow (not on the lamp clock), one material a colour.
static func glow(mats: LookMaterials, c: Color, energy := 2.0) -> Material:
	var key := "%s/%s" % [c.to_html(), energy]
	if not _glows.has(key):
		var m := mats.glow(c)
		m.emission_energy_multiplier = energy
		_glows[key] = m
	return _glows[key]


## A colour weathered the way a house nobody lives in is.
static func aged(c: Color) -> Color:
	var a: Dictionary = look().get("aged", {})
	return c.lerp(Color(str(a.get("grey", "#6e6a64"))), float(a.get("lerp", 0.4))).darkened(float(a.get("dark", 0.25)))


## The sliding door's material (the house's own door, RanchHomeSite).
static func door_mat(kit, mats: LookMaterials, style: String) -> Material:
	var c: Dictionary = look_of(style).get("colors", {})
	if c.has("door"):
		return mats.wood(Color(str(c.door)))
	return kit.panel


# ------------------------------------------------------------------ drawing

## Queue the house's outside on `kit` at `at` (its frame in the kit's parent),
## in `style`: lit and kept while `lived` (bought), weathered and boarded up
## while not. dress_inside() is the rest.
static func dress(kit, mats: LookMaterials, at: Transform3D, size: Vector3, kc: Dictionary, style: String, lived: bool) -> void:
	kit._xf = at
	Looks.dress(kit, mats, size, kc, style, look_of(style), lived)


## Queue the inside on `kit` (the caller flushes it on its own, drawn only from
## close by: render rule 6): the room floors, the lined walls with the windows
## from inside, the ceiling and, `lived`, the studio's furniture in the style's
## finishes and the style's own touches. A wrecked house is bare and grey.
static func dress_inside(kit, mats: LookMaterials, at: Transform3D, size: Vector3, kc: Dictionary, style: String, lived: bool) -> void:
	var lk := look_of(style)
	var w := wall_of(kc)
	var noise: Texture2D = mats.noise if "noise" in mats else null
	var d := depth(size, kc)
	var fc: Dictionary = kc.get("studio", {})
	var floors: Dictionary = lk.get("floors", {})
	var pr := d - float(fc.get("partition_from_window", 5.8))
	var kr := d * float(fc.get("kitchen_at", 0.36))
	var cut := kr - 2.0
	var hz := size.z * 0.5 - w
	var sx := studio_xf(size, kc)
	kit._xf = at * sx
	# The floors, one finish a room: the lounge and the kitchen to the partition,
	# the bedroom behind it (the studio's own spacing).
	var rooms := [["lounge", 0.0, cut], ["kitchen", cut, pr], ["bedroom", pr, d]]
	for r in rooms:
		var f: Array = floors.get(str(r[0]), ["woodfloor", "#8a6440"])
		var x0 := float(r[1])
		var x1 := float(r[2])
		kit.part(kit.box(x1 - x0, 0.04, hz * 2.0), surface(mats, f, lived), Vector3((x0 + x1) * 0.5, 0.02, 0))
	# The walls inside lined, the ceiling, and the windows seen from in here.
	var top := size.y - w
	var lining := surface(mats, lk.get("lining", ["veneer", "#b89878"]), lived)
	kit.part(kit.box(0.04, top, hz * 2.0), lining, Vector3(d - 0.02, top * 0.5, 0))
	for side: float in [-1.0, 1.0]:
		kit.part(kit.box(d, top, 0.04), lining, Vector3(d * 0.5, top * 0.5, side * (hz - 0.02)))
	# The front wall's inside, either side of the doorway and over it.
	var b := room_b("home", size, kc)
	var dw := OutpostRoom.door_width(b)
	var dh := OutpostRoom.door_height(b)
	var jamb := hz - dw * 0.5
	for side: float in [-1.0, 1.0]:
		kit.part(kit.box(0.04, top, jamb), lining, Vector3(0.02, top * 0.5, side * (dw * 0.5 + jamb * 0.5)))
	kit.part(kit.box(0.04, top - dh, dw), lining, Vector3(0.02, dh + (top - dh) * 0.5, 0))
	if not lk.has("stair"):                # the Lookout House cuts its stairwell (RanchHouseLooks)
		kit.part(kit.box(d, 0.04, hz * 2.0), surface(mats, lk.get("ceiling", ["wall", "#d8d2c6"]), lived), Vector3(d * 0.5, top - 0.02, 0))
	kit._xf = at
	Looks.dress_inside(kit, mats, size, kc, style, lk, lived)
	if not lived:
		return
	kit._xf = at * sx
	var furn: Dictionary = lk.get("furniture", {})
	var studio := StudioHome.new()
	studio.kit = kit
	studio.mats = mats
	studio.part = func(mesh: Mesh, mat: Material, pos: Vector3, _solid: bool) -> void:
		kit.part(mesh, mat, pos)              # its colliders are inside_solids(), in the ranch's body
	studio.finish = func(name: String) -> Material:
		if furn.has(name):
			return surface(mats, furn[name])
		return finish(name, Color.WHITE, noise)
	studio.glow = func(c: Color) -> Material: return glow(mats, c)
	studio.dc = func(name: String, fallback: String) -> Color: return Dressing.c("station_fill", name, fallback)
	studio.fabrics = (lk.get("fabrics", []) as Array).map(func(c): return Color(str(c)))
	if studio.fabrics.is_empty():
		studio.fabrics = Dressing.list("station_fill", "fabrics", "#2f5d8a")
	var half := half_in(size, kc)
	studio.half_w = func(_x: float) -> float: return half
	studio.dress(0.0, d, top - 0.06, STUDIO_K, fc)
