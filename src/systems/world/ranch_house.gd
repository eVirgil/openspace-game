class_name RanchHouse
extends RefCounted
## The ranch's home (issue #918): a house you walk into. Its box (the location
## palette's "home") is a room (OutpostRoom.shell: walls, a roof, a doorway in
## its +x face that ships and speeders still hit round), and inside is the
## station's homes studio (StudioHome): a lounge by the door, a kitchen, a
## partition and the bedroom at the back. The floors are the station's room
## finishes (carpet, tile, velvet...: the station shader, cruiser_metal, already
## compiled on the home planet for the cruiser overhead), one per room from the
## palette's "floors"; the furniture is the studio's own.
##
## Pure layout in the house's frame (the piece's: x out through the door, the
## middle of its floor at the origin); dress() queues the parts on the ranch's
## building kit like any other house. Render rules: boxes merged by the kit, no
## lights (the studio's glowing panels), colliders only on what you walk into.

const SHADER := preload("res://src/systems/look/shaders/cruiser_metal.gdshader")
const STUDIO_K := 0                     ## the studio's fabric pick and kitchen side

static var _finish_mats: Dictionary = {}   ## "<finish>/<tint>" -> ShaderMaterial, shared by every house
static var _glows: Dictionary = {}


static func wall_of(kc: Dictionary) -> float:
	return float(kc.get("room", {}).get("wall", OutpostRoom.WALL))


## The room's frame in the house's: x in from the door's inside face, z across.
static func studio_xf(size: Vector3, kc: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), Vector3(size.x * 0.5 - wall_of(kc), 0, 0))


## How deep the room is inside.
static func depth(size: Vector3, kc: Dictionary) -> float:
	return size.x - 2.0 * wall_of(kc)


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
static func door_out(size: Vector3) -> Vector3:
	return Vector3(size.x * 0.5 + 1.0, 0, 0)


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


static func _glow(mats: LookMaterials, c: Color) -> Material:
	var key := c.to_html()
	if not _glows.has(key):
		var m := mats.glow(c)
		m.emission_energy_multiplier = 2.0
		_glows[key] = m
	return _glows[key]


## Queue the house's outside on `kit` at `at` (its frame in the kit's parent):
## the shell in `plaster` with its cap, the doorway's frame and a window down each
## side; the door's light while `lived` (bought). dress_inside() is the rest.
static func dress(kit, mats: LookMaterials, at: Transform3D, size: Vector3, kc: Dictionary,
		plaster: Material, cap: Material, lived: bool) -> void:
	var b := { "id": "home", "size": [size.x, size.y, size.z], "position": [0, 0, 0], "room": kc.get("room", {}) }
	kit._xf = at
	for part in OutpostRoom.shell(b):
		var s := WorldGround._v3(part.size)
		var p := WorldGround._v3(part.position)
		var under := 0.4 if p.y < 0.01 else 0.0              # its foot a little under the sand
		kit.part(kit.box(s.x, s.y + under, s.z), plaster, p + Vector3(0, (s.y - under) * 0.5, 0))
	kit.part(kit.box(size.x + 0.3, 0.22, size.z + 0.3), cap, Vector3(0, size.y + 0.11, 0))
	var dh := OutpostRoom.door_height(b)
	var dw := OutpostRoom.door_width(b)
	for side: float in [-1.0, 1.0]:
		kit.part(kit.box(0.42, dh + 0.2, 0.16), kit.trim, Vector3(size.x * 0.5 + 0.06, (dh + 0.2) * 0.5, side * (dw * 0.5 + 0.08)))
	kit.part(kit.box(0.42, 0.16, dw + 0.48), kit.trim, Vector3(size.x * 0.5 + 0.06, dh + 0.16, 0))
	if lived:
		kit.part(kit.box(0.06, 0.07, dw * 0.7), kit.door_glow, Vector3(size.x * 0.5 + 0.28, dh + 0.3, 0))
	for side: float in [-1.0, 1.0]:
		for x: float in [-size.x * 0.25, size.x * 0.22]:
			var fr := Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3(x, 1.7, side * size.z * 0.5))
			kit.window(fr, 1.4, 0.7)


## Queue the inside on `kit` (the caller flushes it on its own, drawn only from
## close by: render rule 6): the room floors, the panelled walls, the ceiling and,
## `lived`, the studio's furniture and lit panels. A wrecked house is bare plaster.
static func dress_inside(kit, mats: LookMaterials, at: Transform3D, size: Vector3, kc: Dictionary,
		plaster: Material, lived: bool) -> void:
	var w := wall_of(kc)
	# The floors, one finish a room: the lounge and the kitchen to the partition,
	# the bedroom behind it (the studio's own spacing).
	var noise: Texture2D = mats.noise if "noise" in mats else null
	var d := depth(size, kc)
	var fc: Dictionary = kc.get("studio", {})
	var floors: Dictionary = kc.get("floors", {})
	var pr := d - float(fc.get("partition_from_window", 5.8))
	var kr := d * float(fc.get("kitchen_at", 0.36))
	var cut := kr - 2.0
	var hz := size.z * 0.5 - w
	var sx := studio_xf(size, kc)
	kit._xf = at * sx
	var rooms := [["lounge", 0.0, cut], ["kitchen", cut, pr], ["bedroom", pr, d]]
	for r in rooms:
		var f: Array = floors.get(str(r[0]), ["carpet", "#7a5b46"])
		var mat: Material = finish(str(f[0]), Color(str(f[1])), noise)
		var x0 := float(r[1])
		var x1 := float(r[2])
		kit.part(kit.box(x1 - x0, 0.04, hz * 2.0), mat, Vector3((x0 + x1) * 0.5, 0.02, 0))
	# The walls inside lined in the station's panelling, and the ceiling.
	var top := size.y - w
	var lining: Material = finish("veneer", Color("#b89878"), noise) if lived else plaster
	kit.part(kit.box(0.04, top, hz * 2.0), lining, Vector3(d - 0.02, top * 0.5, 0))
	for side: float in [-1.0, 1.0]:
		kit.part(kit.box(d, top, 0.04), lining, Vector3(d * 0.5, top * 0.5, side * (hz - 0.02)))
	kit.part(kit.box(d, 0.04, hz * 2.0), finish("wall", Color("#d8d2c6"), noise), Vector3(d * 0.5, top - 0.02, 0))
	if not lived:
		return
	var studio := StudioHome.new()
	studio.kit = kit
	studio.mats = mats
	studio.part = func(mesh: Mesh, mat: Material, pos: Vector3, solid: bool) -> void:
		if solid:
			kit.solid_part(mesh, mat, pos)
		else:
			kit.part(mesh, mat, pos)
	studio.finish = func(name: String) -> Material: return finish(name, Color.WHITE, noise)
	studio.glow = func(c: Color) -> Material: return _glow(mats, c)
	studio.dc = func(name: String, fallback: String) -> Color: return Dressing.c("station_fill", name, fallback)
	studio.fabrics = Dressing.list("station_fill", "fabrics", "#2f5d8a")
	var half := half_in(size, kc)
	studio.half_w = func(_x: float) -> float: return half
	studio.dress(0.0, d, top - 0.06, STUDIO_K, fc)
