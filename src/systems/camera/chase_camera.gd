extends RefCounted
## Flight camera math (M10). Pure, like the M1 camera rig: given the ship's
## transform each frame it returns where the camera should be. Three views, cycled
## with the same "toggle_view" action as on foot:
##   CHASE   -- behind and above the ship, lagging slightly so turns read on screen
##   COCKPIT -- at the pilot's eye, locked to the ship
##   CINE    -- the cinematic view (CinematicShots): a cut to a new spot round the
##              ship every few seconds, trailing it between cuts
## The node layer copies the result onto a Camera3D.

const CinematicShots := preload("res://src/systems/camera/cinematic_shots.gd")

enum Mode { CHASE, COCKPIT, CINE }

var mode := Mode.CHASE
var chase_back := 18.0      ## metres behind the ship
var chase_up := 5.0         ## metres above
var look_ahead := 60.0      ## the camera aims this far ahead of the nose
var stiffness := 7.0        ## higher = tighter follow
const COCKPIT_EYE := Vector3(0.0, 0.9, -1.2)   ## the pilot's eye when a look gives none
var cockpit_offset := COCKPIT_EYE   ## the pilot's eye in the ship's frame (fit_look sets it)
var xform := Transform3D.IDENTITY
var cine := CinematicShots.new()
var up := Vector3.UP        ## the ground's up, for the cinematic view (the owner sets it on a ball)
var _primed := false


func toggle_mode() -> void:
	set_mode((mode + 1) % Mode.size())


func set_mode(m: int) -> void:
	if mode == Mode.CINE:
		_primed = false     # out of cinematic is a cut, not a long swoop back
	mode = m
	cine.reset()


## The world moved `d` back under the camera (open space's floating origin): the
## camera moves with it, so its lag carries on with no swoop.
func shift(d: Vector3) -> void:
	xform.origin -= d
	cine.shift(d)


func is_cinematic() -> bool:
	return mode == Mode.CINE


func is_cockpit() -> bool:
	return mode == Mode.COCKPIT


## Size the chase offset to the ship (bigger ships sit further from the camera).
func fit_to(ship_length: float) -> void:
	chase_back = maxf(12.0, ship_length * 2.0)
	chase_up = maxf(3.5, ship_length * 0.55)
	cine.scale = chase_back * 0.5


## Fit both views to a ship's look (content/look/ships.json): the chase offset
## from its length, the pilot's eye from its "cockpit_eye" (model metres, times
## the look's "scale", so a scaled-up airframe keeps its eye at the glass).
func fit_look(look: Dictionary) -> void:
	fit_to(float(look.get("length", 9.0)))
	cockpit_offset = cockpit_eye(look)


## Where the pilot's eye sits in a ship of this look, in the ship's frame.
static func cockpit_eye(look: Dictionary) -> Vector3:
	var e: Variant = look.get("cockpit_eye", null)
	var eye := COCKPIT_EYE
	if e is Array and (e as Array).size() == 3:
		eye = Vector3(float(e[0]), float(e[1]), float(e[2]))
	return eye * float(look.get("scale", 1.0))


func desired(ship: Transform3D) -> Transform3D:
	var b := ship.basis.orthonormalized()
	if mode == Mode.COCKPIT:
		return Transform3D(b, ship * cockpit_offset)
	var pos := ship.origin + b.z * chase_back + b.y * chase_up
	var target := ship.origin - b.z * look_ahead
	return Transform3D(Basis.looking_at(target - pos, b.y), pos)


func update(dt: float, ship: Transform3D) -> Transform3D:
	if mode == Mode.CINE:
		xform = cine.update(dt, ship.origin, -ship.basis.z, up)
		return xform
	var want := desired(ship)
	if not _primed or mode == Mode.COCKPIT:
		xform = want
		_primed = true
		return xform
	var k := 1.0 - exp(-stiffness * dt)
	var q := xform.basis.get_rotation_quaternion().slerp(want.basis.get_rotation_quaternion(), k)
	xform = Transform3D(Basis(q), xform.origin.lerp(want.origin, k))
	return xform
