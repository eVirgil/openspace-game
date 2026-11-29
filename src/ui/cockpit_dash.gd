class_name CockpitDash
extends Control
## The cockpit's dash and its instruments (issue #181), painted flat. CockpitView
## keeps one in a SubViewport and draws it back in perspective, leaning away from
## you, so this draws in "panel" space: the screen's own coordinates (`screen`),
## with the panel running `margin` px past each side (the far edge is wider than
## the screen before the perspective pulls it in) and the texture starting at
## panel row `top`, drawn `scale_by` times finer.
##
## The dash itself is modelled (CockpitView.dash_mesh); this paints what sits on
## it: recessed plates for the instruments, each in a bevelled bezel under glass
## that catches the light. The dials are analog, lit from inside by small LEDs
## round their rims in the player's HUD colour (RetroUI.accent), and the needles,
## bars and the compass's mark are that colour too; the attitude ball is a paper
## card lit from behind, its wings mark a fixed orange. The instruments:
##   throttle lever and bar | airspeed | altimeter | attitude ball | climb | compass |
##   hull, shield and boost meters, and one lamp for the Shift ability.
##
## `lights` are the sun and any bolts going by (CockpitView.gather_lights): each
## glints on the dials' glass, where its reflection would fall.

const PLATE := Color(0.08, 0.08, 0.085, 0.85)
const DASH_RIM := Color(0.36, 0.34, 0.31, 1.0)
const BEZEL := Color(0.16, 0.16, 0.17, 1.0)
const BEZEL_LIT := Color(0.62, 0.61, 0.58, 0.9)
const BEZEL_SHADE := Color(0.02, 0.02, 0.02, 0.9)
const GLARE_SOFT := Color(1, 1, 1, 0.07)
const GLARE_BAND := Color(1, 1, 1, 0.045)
const GLARE_GLINT := Color(1, 1, 1, 0.4)
const LIGHT := Vector2(-0.7071, -0.7071)   ## where the canopy's light comes from on screen (upper left)
const FACE := Color(0.03, 0.03, 0.035, 1.0)
const PAPER_SKY := Color(0.42, 0.6, 0.76, 1.0)    ## the attitude card's sky, printed on thin paper
const PAPER_EARTH := Color(0.66, 0.46, 0.28, 1.0)   ## and its ground
const INK := Color(0.13, 0.11, 0.1, 0.85)          ## what the card's lines are printed in
const TICK := Color(0.85, 0.82, 0.75)
const WING := Color(1.0, 0.7, 0.2)                 ## the attitude ball's fixed wings mark (not the HUD colour)
const LED_GLOW := 0.13             ## how strongly a dial's edge LEDs light its face, 0..1
const LAMP_ON := Color(1.0, 0.62, 0.15, 1.0)
const LAMP_OFF := Color(0.22, 0.16, 0.1, 1.0)
const DASH_EDGE := 0.76            ## dash top at the sides, share of the screen height (before the lean)
const DASH_MID := 0.71             ## and in the middle (it rises toward the gunsight)
const CLIMB_RANGE := 50.0          ## m/s at the climb dial's stops
const ATT_DEG := 45.0              ## pitch that moves the attitude ball's horizon one radius
const LEAN := 35.0                 ## degrees the panel's face leans back from upright, for the glints
const EYE := Vector3(0.0, 0.42, 0.91)   ## from the dash toward your eye, in the camera's frame

var values: Dictionary = {}
var vessel_name := ""
var lights: Array = []              ## each { dir: Vector3 toward it, camera frame; color; power 0..1 }
var screen := Vector2(1920, 1080)
var margin := 0.0
var top := 0.0
var scale_by := 1.0                 ## texture pixels per panel pixel


func _ready() -> void:
	name = "Dash"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _v(key: String, fallback: float = 0.0) -> float:
	return float(values.get(key, fallback))


func _draw() -> void:
	draw_set_transform(Vector2(margin, -top) * scale_by, 0.0, Vector2(scale_by, scale_by))
	_draw_dash(screen)
	_draw_instruments(screen)


## The dash's top edge at x (a gentle arch, higher in the middle, flat past the
## screen's edges).
static func dash_top(vp: Vector2, x: float) -> float:
	var u := clampf((x / maxf(vp.x, 1.0)) * 2.0 - 1.0, -1.0, 1.0)
	return vp.y * lerpf(DASH_MID, DASH_EDGE, u * u)


## Where light from `to_light` (a unit vector toward it, in the camera's frame:
## x right, y up, -z ahead) glints on a domed glass set in the leaning panel: x, y
## its offset from the glass's middle as a share of the radius (y down the screen),
## and z how strongly, 0..1. The dome's curve reaches about 65 degrees off the
## panel's face, so a light well ahead and above still glints on its far edge; one
## below the dash or dead ahead does not.
static func glint(to_light: Vector3) -> Vector3:
	var lean := deg_to_rad(LEAN)
	var normal := Vector3(0.0, sin(lean), cos(lean))
	var h := (to_light.normalized() + EYE.normalized()).normalized()
	return Vector3(h.x, -h.dot(Vector3(0.0, cos(lean), -sin(lean))), smoothstep(0.42, 0.8, h.dot(normal)))


## Filled shapes go out as one triangle list each (tris), never through
## draw_polygon or draw_colored_polygon: those cost about 0.3 ms a call here (each
## is triangulated and gets its own buffer), and one paint of the dash made several
## hundred of them, a quarter of a second every paint while the cockpit view was up
## (issue #637).
static func tris(ci: CanvasItem, pts: PackedVector2Array, cols: PackedColorArray) -> void:
	if pts.size() >= 3:
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), PackedInt32Array(), pts, cols)


## A convex polygon in one colour, as a fan from its first point.
static func fill(ci: CanvasItem, poly: PackedVector2Array, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(1, poly.size() - 1):
		pts.append(poly[0])
		pts.append(poly[i])
		pts.append(poly[i + 1])
	tris(ci, pts, PackedColorArray([col]))


## A soft round light: `col` in the middle fading to nothing at radius r.
static func halo(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if col.a <= 0.003 or r < 1.0:
		return
	var clear := Color(col, 0.0)
	var n := 24
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in n:
		pts.append(c)
		pts.append(c + Vector2.from_angle(TAU * float(i) / float(n)) * r)
		pts.append(c + Vector2.from_angle(TAU * float(i + 1) / float(n)) * r)
		cols.append(col)
		cols.append(clear)
		cols.append(clear)
	tris(ci, pts, cols)


## The dash's body is modelled (CockpitView.dash_mesh, in a dark shade of the
## hull's skin, lit by the real lights); painted over it is only a row of rivets
## under its edge.
func _draw_dash(vp: Vector2) -> void:
	for i in 15:
		var x := vp.x * (float(i) + 1.0) / 16.0
		_rivet(Vector2(x, dash_top(vp, x) + 11.0), 2.5)


func _rivet(c: Vector2, r: float) -> void:
	draw_circle(c, r + 1.0, Color(0, 0, 0, 0.5))
	draw_circle(c, r, Color(0.42, 0.42, 0.43))
	draw_circle(c + LIGHT * r * 0.35, r * 0.4, Color(0.85, 0.85, 0.82, 0.8))


## A recessed plate the instruments sit in: darker than the dash, its top lip in
## shadow and its bottom lip catching the light, a screw in each corner.
func _plate(r: Rect2) -> void:
	draw_rect(r, PLATE)
	draw_line(r.position, Vector2(r.end.x, r.position.y), Color(0, 0, 0, 0.8), 2.0)
	draw_line(r.position, Vector2(r.position.x, r.end.y), Color(0, 0, 0, 0.6), 1.5)
	draw_line(Vector2(r.position.x, r.end.y), r.end, Color(0.7, 0.69, 0.66, 0.5), 1.5)
	draw_line(Vector2(r.end.x, r.position.y), r.end, Color(0.7, 0.69, 0.66, 0.35), 1.0)
	for corner in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var p: Vector2 = corner
		_rivet(p + (r.get_center() - p).sign() * 7.0, 2.0)


func _draw_instruments(vp: Vector2) -> void:
	var font := RetroUI.font()
	var fs := RetroUI.size("flight_gauge", 17)
	var row := lerpf(vp.y * DASH_EDGE, vp.y, 0.5) + 4.0
	var r := minf(vp.y * 0.072, vp.x * 0.048)
	var max_spd := maxf(1.0, _v("max_speed", 300.0))
	var plate_top := row - r * 1.5
	var plate_bottom := minf(vp.y - 4.0, row + r + fs + 10.0)
	_plate(Rect2(vp.x * 0.09, plate_top, vp.x * 0.06, plate_bottom - plate_top))
	_plate(Rect2(vp.x * 0.165, plate_top, vp.x * 0.67, plate_bottom - plate_top))
	_plate(Rect2(vp.x * 0.848, plate_top, vp.x * 0.124, plate_bottom - plate_top))
	# Throttle: a two-sided lever in a slot, with a ticked bar beside it.
	_throttle(Vector2(vp.x * 0.12, row), r * 1.5, vp.x * 0.03, _v("throttle"), font, fs)
	_dial(Vector2(vp.x * 0.22, row), r, _v("speed") / max_spd, 10,
		"SPD", "%d" % int(_v("speed")), font, fs)
	_altimeter(Vector2(vp.x * 0.335, row), r, _v("altitude"), font, fs)
	_attitude(Vector2(vp.x * 0.5, row - r * 0.1), r * 1.25, _v("pitch"), _v("roll"))
	_dial(Vector2(vp.x * 0.665, row), r, (_v("climb") + CLIMB_RANGE) / (CLIMB_RANGE * 2.0), 10,
		"CLIMB", "%+d" % int(_v("climb")), font, fs)
	_compass(Vector2(vp.x * 0.78, row), r, _v("heading"), font, fs)
	# Right panel: hull, shield, boost meter, the ability lamp.
	var px := vp.x * 0.86
	var pw := vp.x * 0.1
	var py := row - r
	var hf := _v("hull") / maxf(1.0, _v("hull_max", 1.0))
	_bar_h(Vector2(px, py), pw, hf, "HULL", str(int(_v("hull"))), FlightSimHud.meter_color("hull", hf), font, fs)
	if _v("shield_max") > 0.0:
		var sf := _v("shield") / _v("shield_max")
		_bar_h(Vector2(px, py + fs + 14), pw, sf, "SHIELD", str(int(_v("shield"))),
			FlightSimHud.meter_color("shield", sf), font, fs)
	_bar_h(Vector2(px, py + (fs + 14) * 2.0), pw, _v("boost"), "BOOST", "%d%%" % int(round(_v("boost") * 100.0)),
		FlightSimHud.meter_color("boost", 1.0), font, fs)
	var on := bool(values.get("ability_on", false))
	var lamp := Vector2(px + 12.0, py + (fs + 14) * 3.0 + 14.0)
	_lamp(lamp, 9.0, on)
	draw_string(font, lamp + Vector2(18, fs * 0.35), str(values.get("ability", "boost")).to_upper(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 4, LAMP_ON if on else Color(0.6, 0.55, 0.5, 0.9))
	# The ship's name on a little plate over the instruments (the yoke's hub hides
	# the bottom of the dash).
	if vessel_name != "":
		var tw := font.get_string_size(vessel_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 5).x + 24.0
		var tag := Rect2(vp.x * 0.5 - tw * 0.5, plate_top - fs - 8.0, tw, fs + 2.0)
		_plate(tag)
		draw_string(font, Vector2(tag.position.x, tag.end.y - 5.0), vessel_name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER,
			tw, fs - 5, Color(0.72, 0.68, 0.6, 0.9))


## A round dial: 270 degrees of scale from bottom left through the top to bottom
## right, `ticks` divisions, the needle at `frac` (0..1) of the way round.
func _dial(c: Vector2, r: float, frac: float, ticks: int, label: String, readout: String, font: Font, fs: int) -> void:
	_face(c, r)
	var start := deg_to_rad(135.0)
	var sweep := deg_to_rad(270.0)
	for i in ticks + 1:
		var a := start + sweep * float(i) / float(ticks)
		var d := Vector2.from_angle(a)
		draw_line(c + d * r * 0.78, c + d * r * 0.92, tick_color(), 1.5)
	_needle(c, r * 0.8, start + sweep * clampf(frac, 0.0, 1.0))
	_dial_text(c, r, label, readout, font, fs)
	_glass(c, r)


## An altimeter: one turn of the needle per 1000 m, the full height in figures.
func _altimeter(c: Vector2, r: float, alt: float, font: Font, fs: int) -> void:
	_face(c, r)
	for i in 10:
		var d := Vector2.from_angle(-PI * 0.5 + TAU * float(i) / 10.0)
		draw_line(c + d * r * 0.78, c + d * r * 0.92, tick_color(), 1.5)
	_needle(c, r * 0.8, -PI * 0.5 + TAU * fposmod(alt, 1000.0) / 1000.0)
	_dial_text(c, r, "ALT", "%d" % int(alt), font, fs)
	_glass(c, r)


## The attitude ball: sky over ground, the horizon dropping as the nose comes up and
## turning against the roll, a fixed wings mark in the middle.
func _attitude(c: Vector2, r: float, pitch: float, roll: float) -> void:
	_bezel(c, r)
	draw_circle(c, r, PAPER_SKY)
	var h := horizon(r, pitch, roll)
	var ground := clip_half_plane(circle_points(r, 48), h.normal, h.offset)
	if ground.size() >= 3:
		for i in ground.size():
			ground.set(i, ground[i] + c)
		fill(self, ground, PAPER_EARTH)
	_paper(c, r)
	if absf(h.offset) < r:
		var half := sqrt(r * r - h.offset * h.offset)
		var mid: Vector2 = c + h.normal * h.offset
		var along: Vector2 = h.normal.orthogonal()
		draw_line(mid - along * half, mid + along * half, INK, 2.0, true)
	# Pitch marks every 10 degrees either side of the horizon.
	for k in [-20.0, -10.0, 10.0, 20.0]:
		var o: float = h.offset - k * r / ATT_DEG
		if absf(o) < r * 0.85:
			var mid2: Vector2 = c + h.normal * o
			var w := r * (0.18 if absf(k) < 15.0 else 0.3)
			draw_line(mid2 - h.normal.orthogonal() * w, mid2 + h.normal.orthogonal() * w, Color(INK, 0.6), 1.0, true)
	draw_arc(c, r, 0.0, TAU, 48, Color(0.05, 0.05, 0.05), 3.0)
	var wing := WING
	draw_line(c + Vector2(-r * 0.5, 0), c + Vector2(-r * 0.15, 0), Color(0, 0, 0, 0.5), 5.0)
	draw_line(c + Vector2(r * 0.15, 0), c + Vector2(r * 0.5, 0), Color(0, 0, 0, 0.5), 5.0)
	draw_line(c + Vector2(-r * 0.5, 0), c + Vector2(-r * 0.15, 0), wing, 3.0)
	draw_line(c + Vector2(r * 0.15, 0), c + Vector2(r * 0.5, 0), wing, 3.0)
	draw_circle(c, 3.0, wing)
	_glass(c, r)


## The card is thin paper with a lamp behind it: brightest in the middle, where
## the lamp shows through, its fibres mottling the light, falling off to a shadow
## at the rim.
func _paper(c: Vector2, r: float) -> void:
	halo(self, c, r * 0.95, Color(1.0, 0.95, 0.84, 0.22))
	for i in 140:
		var at := c + Vector2.from_angle(TAU * _hash(i, 1)) * r * 0.95 * sqrt(_hash(i, 2))
		var d := Vector2.from_angle(TAU * _hash(i, 3)) * r * (0.02 + 0.05 * _hash(i, 4))
		var light := _hash(i, 5) > 0.5
		draw_line(at - d, at + d, Color(1, 0.97, 0.9, 0.09) if light else Color(0.25, 0.18, 0.1, 0.07), 1.0, true)
	_ring(c, r * 0.6, r, Color(0, 0, 0, 0.0), Color(0.1, 0.06, 0.03, 0.42))


## Where the attitude ball's horizon is: ground is every point p (from the ball's
## centre) with p.dot(normal) >= offset. Nose up pushes it down (offset grows);
## rolling right turns it the other way on screen.
static func horizon(r: float, pitch: float, roll: float) -> Dictionary:
	return {
		"normal": Vector2(0, 1).rotated(-deg_to_rad(roll)),
		"offset": clampf(pitch / ATT_DEG, -1.5, 1.5) * r,
	}


static func circle_points(r: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(Vector2.from_angle(TAU * float(i) / float(n)) * r)
	return out


## The part of a convex polygon where p.dot(n) >= d (one Sutherland-Hodgman pass).
static func clip_half_plane(poly: PackedVector2Array, n: Vector2, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := poly.size()
	for i in count:
		var a := poly[i]
		var b := poly[(i + 1) % count]
		var da := a.dot(n) - d
		var db := b.dot(n) - d
		if da >= 0.0:
			out.append(a)
		if (da >= 0.0) != (db >= 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out


## A compass card that turns under a fixed mark at the top.
func _compass(c: Vector2, r: float, heading: float, font: Font, fs: int) -> void:
	_face(c, r)
	for i in 12:
		var deg := i * 30
		var a := deg_to_rad(float(deg) - heading) - PI * 0.5
		var d := Vector2.from_angle(a)
		draw_line(c + d * r * 0.82, c + d * r * 0.94, tick_color(), 1.5)
		if deg % 90 == 0:
			var p := c + d * r * 0.6
			draw_string(font, p + Vector2(-12, fs * 0.3), FlightSimHud.compass_label(deg), HORIZONTAL_ALIGNMENT_CENTER,
				24, fs - 4, RetroUI.accent if deg == 0 else Color(0.9, 0.87, 0.8))
	fill(self, PackedVector2Array([c + Vector2(0, -r * 0.98), c + Vector2(-6, -r * 0.8), c + Vector2(6, -r * 0.8)]), RetroUI.accent)
	draw_string(font, c + Vector2(-r, r + fs + 2.0), "HDG %03d" % posmod(int(round(heading)), 360),
		HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs - 4, Color(0.75, 0.72, 0.66))
	_glass(c, r)


func _face(c: Vector2, r: float) -> void:
	_bezel(c, r)
	draw_circle(c, r, FACE)
	_leds(c, r)


## The LEDs hidden under a dial's bezel: a soft wash of the HUD colour in from the
## rim, brighter in pools where each one sits, fading out before the middle.
func _leds(c: Vector2, r: float) -> void:
	var led := RetroUI.accent
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	_ring_into(pts, cols, c, r * 0.72, r * 0.98, Color(led, 0.0), Color(led, LED_GLOW * 0.5))
	for a in [-150.0, -30.0, 90.0]:
		var at := c + Vector2.from_angle(deg_to_rad(a)) * r * 0.9
		var pool := circle_points(r * 0.32, 24)
		var inside := PackedVector2Array()
		var tint := PackedColorArray()
		inside.append(at)
		tint.append(Color(led.lightened(0.3), LED_GLOW))
		for q in pool:
			var p := at + q
			if p.distance_to(c) > r * 0.97:
				p = c + (p - c).normalized() * r * 0.97
			inside.append(p)
			tint.append(Color(led, 0.0))
		for i in pool.size():
			var j := (i + 1) % pool.size() + 1
			for k in [0, i + 1, j]:
				pts.append(inside[k])
				cols.append(tint[k])
	tris(self, pts, cols)


## A ring from radius r0 to r1 round c, shaded c0 on the inside to c1 on the outside.
func _ring(c: Vector2, r0: float, r1: float, c0: Color, c1: Color) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	_ring_into(pts, cols, c, r0, r1, c0, c1)
	tris(self, pts, cols)


static func _ring_into(pts: PackedVector2Array, cols: PackedColorArray, c: Vector2, r0: float, r1: float, c0: Color, c1: Color) -> void:
	var n := 48
	for i in n:
		var a := Vector2.from_angle(TAU * float(i) / n)
		var b := Vector2.from_angle(TAU * float(i + 1) / n)
		for q in [[a * r0, c0], [b * r0, c0], [b * r1, c1], [a * r0, c0], [b * r1, c1], [a * r1, c1]]:
			pts.append(c + (q[0] as Vector2))
			cols.append(q[1])


## A steady pseudo-random 0..1 for (i, k), so the card's fibres do not crawl.
static func _hash(i: int, k: int) -> float:
	return fposmod(sin(float(i) * 12.9898 + float(k) * 78.233) * 43758.5453, 1.0)


## A dial's markings, printed in pale ink and lit by its LEDs.
static func tick_color() -> Color:
	return TICK.lerp(RetroUI.accent.lightened(0.45), 0.3)


## A turned metal ring round a face: lit on the side toward the light, in shadow
## on the other.
func _bezel(c: Vector2, r: float) -> void:
	var w := maxf(4.0, r * 0.08)
	draw_circle(c, r + w + 1.0, Color(0, 0, 0, 0.6))
	draw_circle(c, r + w, BEZEL)
	var lit := LIGHT.angle()
	draw_arc(c, r + w * 0.55, lit - 1.1, lit + 1.1, 24, BEZEL_LIT, w * 0.5, true)
	draw_arc(c, r + w * 0.55, lit + PI - 1.1, lit + PI + 1.1, 24, BEZEL_SHADE, w * 0.5, true)


## Glass over a round face: a dark lip where it meets the bezel, a soft sheen over
## the side toward the light, a fainter streak across the middle, and a hard glint
## where the light catches the curve; then the sun's and any bolts' glints.
func _glass(c: Vector2, r: float) -> void:
	draw_arc(c, r - 1.5, 0.0, TAU, 48, Color(0, 0, 0, 0.5), 3.0, true)
	var disc := circle_points(r * 0.97, 40)
	_fill_at(clip_half_plane(disc, LIGHT, r * 0.3), c, GLARE_SOFT)
	_fill_at(clip_half_plane(clip_half_plane(disc, LIGHT, -r * 0.18), -LIGHT, r * 0.04), c, GLARE_BAND)
	var lit := LIGHT.angle()
	draw_arc(c, r * 0.86, lit - 0.45, lit + 0.3, 16, GLARE_GLINT, maxf(1.5, r * 0.03), true)
	draw_circle(c + LIGHT.rotated(0.45) * r * 0.66, maxf(1.5, r * 0.035), Color(1, 1, 1, 0.5))
	_glints(c, r)


## Each light's reflection in a round glass: a soft bloom, a hot point, and away
## from the middle a short streak bent round the dome.
func _glints(c: Vector2, r: float) -> void:
	for l in lights:
		var g := glint(l.dir)
		var a: float = float(l.power) * g.z
		if a <= 0.01:
			continue
		var col: Color = (l.color as Color).lerp(Color.WHITE, 0.5)
		var off := Vector2(g.x, g.y) * r * 0.85
		if off.length() > r * 0.85:
			off = off.normalized() * r * 0.85
		halo(self, c + off, r * 0.55, Color(col, a * 0.35))
		if off.length() > r * 0.2:
			draw_arc(c, off.length(), off.angle() - 0.32, off.angle() + 0.32, 12, Color(col, a * 0.55), maxf(1.5, r * 0.04), true)
		draw_circle(c + off, maxf(1.5, r * 0.055), Color(col, minf(1.0, a)))


## Glass over a flat window (the bars): a sheen on its top half and a bright top
## lip, which the lights brighten and tint.
func _glass_rect(r: Rect2) -> void:
	draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.45)), Color(1, 1, 1, 0.08))
	draw_line(r.position + Vector2(1, 1), Vector2(r.end.x - 1, r.position.y + 1), Color(1, 1, 1, 0.3), 1.0)
	for l in lights:
		var a: float = float(l.power) * glint(l.dir).z
		if a > 0.01:
			var col: Color = (l.color as Color).lerp(Color.WHITE, 0.5)
			draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.45)), Color(col, a * 0.12))
			draw_line(r.position + Vector2(1, 1), Vector2(r.end.x - 1, r.position.y + 1), Color(col, a * 0.5), 1.0)


func _fill_at(poly: PackedVector2Array, at: Vector2, col: Color) -> void:
	if poly.size() < 3:
		return
	for i in poly.size():
		poly.set(i, poly[i] + at)
	fill(self, poly, col)


func _needle(c: Vector2, length: float, angle: float) -> void:
	var d := Vector2.from_angle(angle)
	draw_line(c - d * length * 0.15, c + d * length, RetroUI.accent, 3.0)
	draw_circle(c, 4.0, Color(0.6, 0.58, 0.55))


func _dial_text(c: Vector2, r: float, label: String, readout: String, font: Font, fs: int) -> void:
	draw_string(font, c + Vector2(-r, r * 0.45), readout, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs - 3, Color(0.95, 0.92, 0.85))
	draw_string(font, c + Vector2(-r, r + fs + 2.0), label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs - 4, Color(0.75, 0.72, 0.66))


## The throttle: a lever sliding up a slot (idle at the bottom, full at the top), its
## grip a bar across the slot that sticks out on both sides, a ticked bar built
## into the dash beside it, the reading above and the name under. `half` is half the
## plate's width, which sizes the parts.
func _throttle(c: Vector2, h: float, half: float, frac: float, font: Font, fs: int) -> void:
	var f := clampf(frac, 0.0, 1.0)
	var grip_w := half * 0.78
	var cx := c.x - half * 0.24
	var slot := Rect2(Vector2(cx - 4.0, c.y - h * 0.5), Vector2(8.0, h))
	draw_rect(slot, FACE)
	draw_rect(slot, DASH_RIM, false, 1.5)
	for i in 11:                                   # a notch every 10% down both sides of the slot
		var y := slot.end.y - h * float(i) / 10.0
		var notch := 5.0 if i % 5 == 0 else 3.0
		draw_line(Vector2(slot.position.x - notch - 1.0, y), Vector2(slot.position.x - 1.0, y), tick_color(), 1.0)
		draw_line(Vector2(slot.end.x + 1.0, y), Vector2(slot.end.x + notch + 1.0, y), tick_color(), 1.0)
	# The lever's grip: a shadow on the dash, a metal bar lit from the top, a light line
	# in the HUD colour across it.
	var gy := slot.end.y - h * f
	var grip := Rect2(Vector2(cx - grip_w * 0.5, gy - 7.0), Vector2(grip_w, 14.0))
	draw_rect(Rect2(grip.position + Vector2(2, 4), grip.size), Color(0, 0, 0, 0.55))
	draw_rect(grip, BEZEL)
	draw_line(grip.position + Vector2(1, 1), Vector2(grip.end.x - 1, grip.position.y + 1), BEZEL_LIT, 2.0)
	draw_line(Vector2(grip.position.x + 1, grip.end.y - 1), grip.end - Vector2(1, 1), BEZEL_SHADE, 2.0)
	draw_line(Vector2(grip.position.x + 4, gy), Vector2(grip.end.x - 4, gy), RetroUI.accent, 2.0)
	draw_rect(grip, DASH_RIM, false, 1.0)
	# The bar beside it.
	var bar := Rect2(Vector2(c.x + half * 0.55 - maxf(4.0, half * 0.1), c.y - h * 0.5), Vector2(maxf(8.0, half * 0.2), h))
	draw_rect(bar, FACE)
	FlightSimHud.tick_bar(self, bar, f, RetroUI.accent, true, 20)
	_glass_rect(bar)
	draw_rect(bar, DASH_RIM, false, 1.0)
	var ink := Color(0.75, 0.72, 0.66)
	draw_string(font, Vector2(c.x - half, slot.position.y - 8.0), "%d%%" % int(round(f * 100.0)),
		HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, fs - 3, Color(0.95, 0.92, 0.85))
	draw_string(font, Vector2(c.x - half, slot.end.y + fs + 4.0), "THROTTLE", HORIZONTAL_ALIGNMENT_CENTER,
		half * 2.0, fs - 6, ink)


## A ticked bar like the HUD's (FlightSimHud.tick_bar), set in the dash under glass:
## its name on the left of the line above, its reading on the right.
func _bar_h(top_left: Vector2, w: float, frac: float, label: String, reading: String, col: Color, font: Font, fs: int) -> void:
	var ink := Color(0.75, 0.72, 0.66)
	draw_string(font, top_left + Vector2(0, fs - 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 4, ink)
	draw_string(font, top_left + Vector2(0, fs - 5), reading, HORIZONTAL_ALIGNMENT_RIGHT, w, fs - 4, col)
	var r := Rect2(top_left + Vector2(0, fs - 2), Vector2(w, 9))
	draw_rect(r, FACE)
	FlightSimHud.tick_bar(self, r, frac, col, false, FlightSimHud.METER_TICKS)
	_glass_rect(r)
	draw_rect(r, DASH_RIM, false, 1.0)


## The Shift ability's lamp: lit (with a glow) while it runs, dark when not.
func _lamp(c: Vector2, r: float, on: bool) -> void:
	_bezel(c, r)
	if on:
		draw_circle(c, r * 2.2, Color(LAMP_ON.r, LAMP_ON.g, LAMP_ON.b, 0.18))
		draw_circle(c, r, LAMP_ON)
		draw_circle(c - Vector2(r, r) * 0.3, r * 0.35, Color(1, 0.95, 0.8, 0.9))
	else:
		draw_circle(c, r, LAMP_OFF)
