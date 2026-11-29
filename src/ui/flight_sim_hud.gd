class_name FlightSimHud
extends Control
## The chase view's head-up display (issue #181), in place of the old text read-out
## in the top left. Drawn lines, the way a flight sim's HUD is:
##   - a pitch ladder round the reticle that rolls with the ship (a rung every 10
##     degrees, the horizon the long one, dashed below it),
##   - a heading tape along the top,
##   - a speed tape on the left and an altitude tape on the right, the value boxed
##     in the middle; ground clearance and climb rate under the altitude,
##   - throttle and the Shift ability's meter bottom left, hull and shield beside them,
##   - the ship's name and flight state in the top left corner.
## No logic: FlightHud hands it `values` (show_values) and redraws it.

const LADDER_STEP := 10            ## degrees between rungs
const PX_PER_DEG := 7.0            ## ladder spacing on screen
const LADDER_SPAN := 190.0         ## px above and below the centre the ladder shows
const HEADING_SPAN := 30.0         ## degrees either side of the nose on the tape
const HEADING_PX := 6.0            ## px per degree on the heading tape
const TAPE_H := 280.0
const SPEED_PX := 2.0              ## px per m/s on the speed tape
const ALT_PX := 0.12               ## px per metre on the altitude tape

var values: Dictionary = {}
var vessel_name := ""


func _ready() -> void:
	name = "SimHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The player's HUD colour (F11 > HUD) at alpha `a`.
static func ink(a: float = 0.95) -> Color:
	var c := RetroUI.accent
	c.a = a
	return c


func _v(key: String, fallback: float = 0.0) -> float:
	return float(values.get(key, fallback))


func _draw() -> void:
	var vp := get_viewport_rect().size
	var c := vp * 0.5
	var font := RetroUI.font()
	var fs := RetroUI.size("flight_gauge", 17)
	_draw_ladder(c, _v("pitch"), _v("roll"), font, fs)
	_draw_heading(Vector2(c.x, 30.0), _v("heading"), font, fs)
	var off := minf(vp.x * 0.3, 420.0)
	_draw_tape(Vector2(c.x - off, c.y), _v("speed"), 10.0, 5, SPEED_PX, false, "M/S", font, fs)
	_draw_tape(Vector2(c.x + off, c.y), _v("altitude"), 100.0, 5, ALT_PX, true, "ALT", font, fs)
	var below := Vector2(c.x + off + 6.0, c.y + TAPE_H * 0.5 + fs + 8.0)
	draw_string(font, below, "AGL %5d" % int(maxf(0.0, _v("agl"))), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, ink(0.8))
	draw_string(font, below + Vector2(0, fs + 2), "VS  %+5d" % int(_v("climb")), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, ink(0.8))
	_draw_bars(vp, font, fs)
	var top := Vector2(18.0, 54.0 + fs)
	if vessel_name != "":
		draw_string(font, top, vessel_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink())
		top.y += fs + 4.0
	draw_string(font, top, str(values.get("state", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, ink(0.7))


## The ladder in its own rolled frame: rung `a` sits (pitch - a) degrees below the
## centre, so the horizon drops as the nose comes up.
func _draw_ladder(c: Vector2, pitch: float, roll: float, font: Font, fs: int) -> void:
	draw_set_transform(c, -deg_to_rad(roll), Vector2.ONE)
	var col := ink(0.85)
	var first := int(ceil((pitch - LADDER_SPAN / PX_PER_DEG) / LADDER_STEP)) * LADDER_STEP
	var a := maxi(first, -90)
	while a <= 90:
		var y := (pitch - float(a)) * PX_PER_DEG
		if y < -LADDER_SPAN:
			break
		if a == 0:
			draw_line(Vector2(-230, y), Vector2(-46, y), col, 2.0)
			draw_line(Vector2(46, y), Vector2(230, y), col, 2.0)
		else:
			var tick := 8.0 if a > 0 else -8.0          # end ticks point at the horizon
			for side in [-1.0, 1.0]:
				var x0: float = 46.0 * side
				var x1: float = 128.0 * side
				if a > 0:
					draw_line(Vector2(x0, y), Vector2(x1, y), col, 1.5)
				else:
					draw_dashed_line(Vector2(x0, y), Vector2(x1, y), col, 1.5, 8.0)
				draw_line(Vector2(x1, y), Vector2(x1, y + tick), col, 1.5)
			var label := str(absi(a))
			draw_string(font, Vector2(136, y + fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 3, col)
			draw_string(font, Vector2(-136 - 40, y + fs * 0.35), label, HORIZONTAL_ALIGNMENT_RIGHT, 40, fs - 3, col)
		a += LADDER_STEP
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_heading(at: Vector2, heading: float, font: Font, fs: int) -> void:
	var col := ink(0.85)
	var half := HEADING_SPAN * HEADING_PX
	draw_line(at + Vector2(-half, 18), at + Vector2(half, 18), ink(0.5), 1.0)
	var d := int(floor((heading - HEADING_SPAN) / 5.0)) * 5
	while float(d) <= heading + HEADING_SPAN:
		var x := (float(d) - heading) * HEADING_PX
		if absf(x) <= half:
			var deg := posmod(d, 360)
			var major := deg % 10 == 0
			draw_line(at + Vector2(x, 18), at + Vector2(x, 18 - (10.0 if major else 5.0)), col, 1.5)
			if deg % 30 == 0:
				draw_string(font, at + Vector2(x - 20, 4), compass_label(deg), HORIZONTAL_ALIGNMENT_CENTER, 40, fs - 3, col)
		d += 5
	# The current heading, boxed under the tape, with a caret at it.
	var box := Rect2(at + Vector2(-30, 24), Vector2(60, fs + 6))
	draw_rect(box, Color(0, 0, 0, 0.5))
	draw_rect(box, col, false, 1.5)
	draw_string(font, box.position + Vector2(0, fs + 1), "%03d" % posmod(int(round(heading)), 360),
		HORIZONTAL_ALIGNMENT_CENTER, box.size.x, fs - 1, ink())
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, 19), at + Vector2(-5, 24), at + Vector2(5, 24)]), col)


## N, E, S, W at the quarters, else the heading in tens (03, 06, ...).
static func compass_label(deg: int) -> String:
	match posmod(deg, 360):
		0:
			return "N"
		90:
			return "E"
		180:
			return "S"
		270:
			return "W"
	return "%02d" % (posmod(deg, 360) / 10)


## A vertical tape: higher values up, a tick every `step`, a number every
## `label_every` ticks, the value boxed at the centre. `right` puts the ticks on its
## left edge (the altitude tape faces in toward the reticle, as the speed tape does).
func _draw_tape(c: Vector2, value: float, step: float, label_every: int, ppu: float, right: bool,
		caption: String, font: Font, fs: int) -> void:
	var col := ink(0.85)
	var half := TAPE_H * 0.5
	var dir := -1.0 if right else 1.0              # which way the ticks point (toward the centre)
	draw_line(c + Vector2(0, -half), c + Vector2(0, half), ink(0.5), 1.0)
	var lo := value - half / ppu
	var i := int(ceil(lo / step))
	while float(i) * step <= value + half / ppu:
		var v := float(i) * step
		i += 1
		if v < 0.0 and not right:
			continue                                  # no speed under zero
		var y := c.y - (v - value) * ppu
		var major := (i - 1) % label_every == 0
		draw_line(Vector2(c.x, y), Vector2(c.x + dir * (12.0 if major else 6.0), y), col, 1.5)
		if major and absf(y - c.y) > fs:
			var lx := c.x - 70.0 - 6.0 if not right else c.x + 6.0
			draw_string(font, Vector2(lx, y + fs * 0.35), str(int(v)),
				HORIZONTAL_ALIGNMENT_RIGHT if not right else HORIZONTAL_ALIGNMENT_LEFT, 70, fs - 3, col)
	var bw := 84.0
	var box := Rect2(Vector2(c.x - bw - 4.0 if not right else c.x + 4.0, c.y - fs * 0.5 - 4.0), Vector2(bw, fs + 8.0))
	draw_rect(box, Color(0, 0, 0, 0.55))
	draw_rect(box, ink(), false, 1.5)
	draw_string(font, box.position + Vector2(0, fs + 2.0), str(int(round(value))), HORIZONTAL_ALIGNMENT_CENTER, bw, fs, ink())
	var cap_x := c.x - 70.0 if not right else c.x
	draw_string(font, Vector2(cap_x, c.y - half - 8.0), caption, HORIZONTAL_ALIGNMENT_CENTER, 70, fs - 3, ink(0.7))


## The ship's meters are the footer's ticked bars (VitalBars), in the footer's colours:
## hull green, shield blue, boost yellow (content/look/ui.json "vitals": hp, sta,
## fuel), any of them red at or under its `low`. Throttle stays the HUD colour.
const METER_KEY := { "hull": "hp", "shield": "sta", "boost": "fuel" }
const METER_TICKS := 24


## The colour of the ship meter `meter` (hull, shield, boost) at `frac`. Hull and
## shield turn the low colour when nearly gone; boost is a fuel, so it stays yellow.
static func meter_color(meter: String, frac: float) -> Color:
	return VitalBars.tick_color(str(METER_KEY.get(meter, "hp")), 1.0 if meter == "boost" else frac)


## How many of `n` ticks are lit at `frac`: anything above nothing keeps one.
static func lit_ticks(frac: float, n: int) -> int:
	return clampi(ceili(clampf(frac, 0.0, 1.0) * n - 0.001), 0, n)


## A bar of separate ticks in rect `r`, filled from the left (or from the bottom when
## `vertical`), unlit ticks dim. One triangle batch, whatever the length.
static func tick_bar(ci: CanvasItem, r: Rect2, frac: float, col: Color, vertical: bool, n: int = METER_TICKS) -> void:
	var on := lit_ticks(frac, n)
	var dim := Color(col, float(VitalBars.cfg().get("empty", 0.2)))
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var step := (r.size.y if vertical else r.size.x) / float(n)
	var gap := clampf(step * 0.3, 1.0, 3.0)
	for i in n:
		var rr: Rect2
		if vertical:
			rr = Rect2(r.position.x, r.end.y - step * float(i + 1) + gap, r.size.x, step - gap)
		else:
			rr = Rect2(r.position.x + step * float(i), r.position.y, step - gap, r.size.y)
		var tc := col if i < on else dim
		for p in [rr.position, Vector2(rr.end.x, rr.position.y), rr.end,
				rr.position, rr.end, Vector2(rr.position.x, rr.end.y)]:
			pts.append(p)
			cols.append(tc)
	CockpitDash.tris(ci, pts, cols)


## Throttle and boost as upright bars, hull and shield as ticked ones beside them,
## every one named in full with its reading, clear of the footer under them.
func _draw_bars(vp: Vector2, font: Font, fs: int) -> void:
	var h := 120.0
	var base := Vector2(34.0, vp.y - 104.0)
	var on := bool(values.get("ability_on", false))
	var ab := str(values.get("ability", "boost")).to_upper()
	_vbar(base, h, _v("throttle"), "THROTTLE", "%d%%" % int(round(_v("throttle") * 100.0)), ink(0.9), false, font, fs)
	_vbar(base + Vector2(92, 0), h, _v("boost"), ab, "%d%%" % int(round(_v("boost") * 100.0)),
		meter_color("boost", 1.0), true, font, fs, on)
	var hx := base + Vector2(190, -h)
	var hull_max := maxf(1.0, _v("hull_max", 1.0))
	var hf := _v("hull") / hull_max
	_hbar(hx, 220.0, hf, "HULL", str(int(_v("hull"))), meter_color("hull", hf), font, fs)
	var smax := _v("shield_max")
	if smax > 0.0:
		var sf := _v("shield") / smax
		_hbar(hx + Vector2(0, fs + 30), 220.0, sf, "SHIELD", str(int(_v("shield"))), meter_color("shield", sf), font, fs)


## An upright bar with its name and reading under it. `ticked` draws it as ticks
## (boost); `lit` brightens the name while the ability runs.
func _vbar(bottom_left: Vector2, h: float, frac: float, label: String, reading: String, fill: Color,
		ticked: bool, font: Font, fs: int, lit: bool = false) -> void:
	var r := Rect2(bottom_left + Vector2(0, -h), Vector2(16, h))
	draw_rect(r, Color(0, 0, 0, 0.45))
	if ticked:
		tick_bar(self, r, frac, fill, true, 16)
	else:
		var f := h * clampf(frac, 0.0, 1.0)
		draw_rect(Rect2(bottom_left + Vector2(0, -f), Vector2(16, f)), fill)
		draw_rect(r, ink(0.6), false, 1.0)
	var mid := bottom_left.x + 8.0
	draw_string(font, Vector2(mid - 40.0, bottom_left.y + fs), label, HORIZONTAL_ALIGNMENT_CENTER, 80, fs - 4,
		ink(1.0) if lit else ink(0.8))
	draw_string(font, Vector2(mid - 40.0, bottom_left.y + fs * 2.0), reading, HORIZONTAL_ALIGNMENT_CENTER, 80, fs - 4, ink(0.65))


## A ticked bar with its name on the left of the line above it and its reading on
## the right.
func _hbar(top_left: Vector2, w: float, frac: float, label: String, reading: String, col: Color, font: Font, fs: int) -> void:
	draw_string(font, top_left + Vector2(0, fs - 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 3, ink(0.85))
	draw_string(font, top_left + Vector2(0, fs - 4), reading, HORIZONTAL_ALIGNMENT_RIGHT, w, fs - 3, col)
	var r := Rect2(top_left + Vector2(0, fs), Vector2(w, 12))
	tick_bar(self, r, frac, col, false, METER_TICKS)
