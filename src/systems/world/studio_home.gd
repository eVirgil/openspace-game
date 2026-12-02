class_name StudioHome
extends RefCounted
## The station's homes studio (issue #315), as a room any building can have
## (issue #918: the ranch's house). One long room from the door to the back: a
## lounge just inside the door (rug, couch facing the door, low table, lamp, a
## wall screen and shelves), a kitchen half way (counter, cooktop, sink,
## cupboards, a fridge, a table and two stools), a partition with a doorway lit
## along its top, and the bedroom at the back (bed with its head toward the door,
## nightstand and lamp, wardrobe, a plant in the corner), light panels in the
## ceiling. No lights: glowing materials only.
##
## Pure layout in the room's frame: x from the door (r0) to the back (r1), y up
## from the floor, z across. The caller hands in how it draws and with what:
##   part(mesh, mat, pos, solid)   one part in its current frame (solid: a collider)
##   finish(name) -> Material      "trim", "wall", "console", "hull", "screen"
##   glow(color) -> Material       a fixed glow
##   dc(name, fallback) -> Color   a palette colour ("hotplate", "bedding", ...)
##   half_w(x) -> float            half the room's width x in from the door
## StationFill draws its wedge-shaped rooms with it; RanchHouse a square one.

var kit                                ## TownBuildings (box, cyl, ball; window_glow, door_glow)
var mats: LookMaterials
var part: Callable
var finish: Callable
var glow: Callable
var dc: Callable
var half_w: Callable
var fabrics: Array = []


func _p(mesh: Mesh, mat: Material, pos: Vector3, solid := false) -> void:
	part.call(mesh, mat, pos, solid)


func _m(name: String) -> Material:
	return finish.call(name)


func _hw(x: float) -> float:
	return float(half_w.call(x))


## The studio from `r0` (inside the door) to `r1` (the back wall), the ceiling's
## light panels at `ceil_y`. `k` picks its fabrics and which side the kitchen is
## on; `fc` places the rooms ("lounge_at", "kitchen_at": shares of the depth;
## "partition_from_window", "bed_from_window": metres from the back).
func dress(r0: float, r1: float, ceil_y: float, k: int, fc: Dictionary) -> void:
	var depth := r1 - r0
	var fabric: Color = fabrics[k % fabrics.size()]
	var accent: Color = fabrics[(k + 3) % fabrics.size()]
	var cloth := mats.cloth(fabric)
	var trim := _m("trim")
	var wall := _m("wall")
	var flip := 1.0 if k % 2 == 0 else -1.0                  # which wall the kitchen is on
	# The lounge, just inside the door: a rug, a couch facing the door, a low table, a lamp.
	var lr := r0 + depth * float(fc.get("lounge_at", 0.22))
	var lw := minf(_hw(lr), 3.0)
	_p(kit.box(3.4, 0.02, lw * 1.5), mats.cloth(accent.darkened(0.35)), Vector3(lr, 0.01, 0))
	_p(kit.box(0.9, 0.45, 2.2), cloth, Vector3(lr + 1.0, 0.225, 0), true)
	_p(kit.box(0.25, 0.55, 2.2), cloth, Vector3(lr + 1.42, 0.72, 0))
	for s: float in [-1.0, 1.0]:
		_p(kit.box(0.9, 0.62, 0.2), cloth, Vector3(lr + 1.0, 0.31, s * 1.2))
	_p(kit.box(0.6, 0.38, 1.1), trim, Vector3(lr - 0.35, 0.19, 0), true)
	lamp(Vector3(lr + 1.2, 0, flip * minf(1.7, lw)), kit.window_glow)
	_p(kit.box(1.6, 0.05, 0.5), kit.window_glow, Vector3(lr, ceil_y, 0))
	# The kitchen half way: a counter along one wall, its top, a cooktop, a sink,
	# cupboards over it, a fridge at its end; a table and two stools.
	var kr := r0 + depth * float(fc.get("kitchen_at", 0.45))
	var kw := _hw(kr)
	var z := flip * (kw - 0.35)
	_p(kit.box(3.6, 0.9, 0.65), wall, Vector3(kr, 0.45, z), true)
	_p(kit.box(3.7, 0.05, 0.7), trim, Vector3(kr, 0.925, z))
	_p(kit.box(0.6, 0.012, 0.42), glow.call(dc.call("hotplate", "#ff6a2a")), Vector3(kr - 0.9, 0.955, z))
	_p(kit.box(0.5, 0.02, 0.4), _m("console"), Vector3(kr + 0.8, 0.955, z))
	_p(kit.box(3.6, 0.7, 0.4), wall, Vector3(kr, 1.95, flip * (kw - 0.22)))
	_p(kit.box(0.8, 2.0, 0.7), _m("hull"), Vector3(kr + 2.3, 1.0, z), true)
	_p(kit.box(0.04, 0.6, 0.5), kit.door_glow, Vector3(kr + 1.88, 1.4, z))
	var tz := -flip * minf(1.0, kw * 0.4)
	_p(kit.box(1.0, 0.06, 1.0), trim, Vector3(kr, 0.75, tz))
	_p(kit.cyl(0.08, 0.08, 0.72, 6), trim, Vector3(kr, 0.36, tz), true)
	for s: float in [-1.0, 1.0]:
		_p(kit.cyl(0.2, 0.2, 0.45, 8), cloth, Vector3(kr + s * 0.75, 0.225, tz))
	_p(kit.box(1.6, 0.05, 0.5), kit.window_glow, Vector3(kr, ceil_y, 0))
	# A wall screen over the lounge and shelves by it, on the wall across from the kitchen.
	var sw := _hw(lr + 1.0)
	_p(kit.box(1.8, 1.0, 0.06), _m("screen"), Vector3(lr - 0.2, 1.8, -flip * (sw - 0.05)))
	for q in 3:
		_p(kit.box(1.4, 0.05, 0.35), trim, Vector3(lr + 3.2, 0.9 + q * 0.55, -flip * (_hw(lr + 3.2) - 0.2)))
		_p(kit.box(0.3, 0.25, 0.25), mats.cloth(fabrics[(k + q) % fabrics.size()]), Vector3(lr + 3.0 + q * 0.2, 1.05 + q * 0.55, -flip * (_hw(lr + 3.2) - 0.25)))
	# A partition across the room with a doorway, between the living space and the
	# bedroom, lit along its top.
	var pr := r1 - float(fc.get("partition_from_window", 13.0))
	var pw := _hw(pr) + 0.15
	var gap := 0.9                                           # half the doorway
	var seg := (pw - gap) * 0.5
	for s: float in [-1.0, 1.0]:
		_p(kit.box(0.18, 3.0, pw - gap), wall, Vector3(pr, 1.5, s * (gap + seg)), true)
		_p(kit.box(0.22, 0.06, pw - gap), kit.door_glow, Vector3(pr, 3.03, s * (gap + seg)))
	# The bed by the window, its head toward the door, a nightstand and its lamp.
	var br := r1 - float(fc.get("bed_from_window", 5.5))
	_p(kit.box(1.4, 2.2, 0.6), wall, Vector3(br - 2.4, 1.1, flip * (_hw(br - 2.4) - 0.3)), true)
	_p(kit.box(0.04, 1.9, 0.02), trim, Vector3(br - 2.4, 1.1, flip * (_hw(br - 2.4) - 0.61)))
	_p(kit.box(2.2, 0.35, 1.7), trim, Vector3(br, 0.175, 0), true)
	_p(kit.box(2.0, 0.22, 1.6), mats.cloth(dc.call("bedding", "#d9d4c8")), Vector3(br, 0.46, 0))
	_p(kit.box(1.25, 0.07, 1.64), cloth, Vector3(br + 0.35, 0.6, 0))
	_p(kit.box(0.42, 0.12, 1.2), mats.cloth(dc.call("pillow_pale", "#ece6d8")), Vector3(br - 0.72, 0.62, 0))
	_p(kit.box(0.12, 0.95, 1.8), wall, Vector3(br - 1.12, 0.6, 0))
	_p(kit.box(0.45, 0.5, 0.45), trim, Vector3(br - 0.85, 0.25, -flip * 1.25))
	_p(kit.ball(0.12, 0.2, false, 8), kit.window_glow, Vector3(br - 0.85, 0.6, -flip * 1.25))
	_p(kit.box(1.6, 0.05, 0.5), kit.window_glow, Vector3(br, ceil_y, 0))
	# A plant in the window's corner.
	var plant_z := _hw(r1 - 1.2) - 0.5
	_p(kit.cyl(0.26, 0.2, 0.5, 8), _m("hull"), Vector3(r1 - 1.2, 0.25, flip * plant_z), true)
	_p(kit.ball(0.5, 0.8, false, 8), mats.flat(dc.call("plant", "#3f6b34"), 0.8), Vector3(r1 - 1.2, 0.9, flip * plant_z))


## The furniture dress() puts down, as colliders: one box round each piece you
## would walk into, the whole of it (the couch with its back and arms, the table
## with its top, the bed with its headboard), [{ size, center }] in the room's
## frame, center the middle of the box's foot. Rugs, lamps, stools, shelves and
## the cupboards over the counter are left out. The same numbers as dress();
## `hw` is its half_w (half the room's width x in from the door).
static func furniture(r0: float, r1: float, k: int, fc: Dictionary, hw: Callable) -> Array:
	var depth := r1 - r0
	var flip := 1.0 if k % 2 == 0 else -1.0
	var out: Array = []
	var add := func(size: Vector3, at: Vector3) -> void:
		out.append({ "size": size, "center": at })
	var lr := r0 + depth * float(fc.get("lounge_at", 0.22))
	add.call(Vector3(1.0, 1.0, 2.6), Vector3(lr + 1.05, 0, 0))                 # the couch, seat to back, arm to arm
	add.call(Vector3(0.6, 0.38, 1.1), Vector3(lr - 0.35, 0, 0))                # its low table
	var kr := r0 + depth * float(fc.get("kitchen_at", 0.45))
	var kw := float(hw.call(kr))
	var z := flip * (kw - 0.35)
	add.call(Vector3(3.7, 0.95, 0.7), Vector3(kr, 0, z))                       # the counter and its top
	add.call(Vector3(0.8, 2.0, 0.7), Vector3(kr + 2.3, 0, z))                  # the fridge
	add.call(Vector3(1.0, 0.78, 1.0), Vector3(kr, 0, -flip * minf(1.0, kw * 0.4)))   # the table, top and all
	var pr := r1 - float(fc.get("partition_from_window", 13.0))
	var pw := float(hw.call(pr)) + 0.15
	var gap := 0.9
	var seg := (pw - gap) * 0.5
	for s: float in [-1.0, 1.0]:
		add.call(Vector3(0.18, 3.0, pw - gap), Vector3(pr, 0, s * (gap + seg)))
	var br := r1 - float(fc.get("bed_from_window", 5.5))
	add.call(Vector3(1.4, 2.2, 0.6), Vector3(br - 2.4, 0, flip * (float(hw.call(br - 2.4)) - 0.3)))   # the wardrobe
	add.call(Vector3(2.28, 0.6, 1.8), Vector3(br - 0.04, 0, 0))                # the bed
	add.call(Vector3(0.12, 1.08, 1.8), Vector3(br - 1.12, 0, 0))               # its headboard
	add.call(Vector3(0.45, 0.5, 0.45), Vector3(br - 0.85, 0, -flip * 1.25))    # the nightstand
	add.call(Vector3(0.52, 0.5, 0.52), Vector3(r1 - 1.2, 0, flip * (float(hw.call(r1 - 1.2)) - 0.5)))   # the plant's pot
	return out


## Where the bed's middle is (the room's frame), and the side you wake on: a
## step past the nightstand's other side, in the aisle by the bed.
static func bed_at(r1: float, fc: Dictionary) -> Vector3:
	return Vector3(r1 - float(fc.get("bed_from_window", 5.5)), 0.0, 0.0)


static func bed_side(r1: float, fc: Dictionary, k: int, half: float) -> Vector3:
	var flip := 1.0 if k % 2 == 0 else -1.0
	var br := r1 - float(fc.get("bed_from_window", 5.5))
	# The nightstand is on -flip; the wardrobe's wall is +flip but nearer the door.
	return Vector3(br + 0.2, 0.0, -flip * minf(half - 0.5, 1.6))


## A floor lamp: a thin post and a glowing shade.
func lamp(at: Vector3, glow_mat: Material) -> void:
	_p(kit.cyl(0.03, 0.03, 1.4, 6), _m("trim"), at + Vector3(0, 0.7, 0))
	_p(kit.cyl(0.14, 0.2, 0.25, 8), glow_mat, at + Vector3(0, 1.5, 0))
