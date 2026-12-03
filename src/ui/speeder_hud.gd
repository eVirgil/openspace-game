class_name SpeederHud
extends Control
## The speeder's head-up display, drawn the way the ship's chase-view HUD is
## (FlightSimHud), in place of the old text block in the top left:
##   - top left: the speeder's name, the speed boxed with what it is doing
##     (airborne, lifter on, crashed) beside it, then hull, boost (or drift), the Grav Lifter and the
##     deflector as the ship's ticked bars, each named with its reading;
##   - bottom right, over the footer: the race gear you carry, a row of dots each,
##     seekers blue and mines red, a dot faded once it is used (none fitted: no row);
##   - along the bottom, between the minimap and the gear: the controls, packed onto
##     as many lines as the window needs so none runs off the edge.
## Colours and sizes: content/look/ui.json "speeder_hud". No logic: SpeederNode
## hands it `values` (show_values) and it redraws when they change.

const FOOTER := 40.0               ## the 80s HUD's footer strip (RetroHud._strip)
const PIP_SEGMENTS := 10           ## sides of a gear dot
const OUTLINE := 4                 ## px of dark outline round the text

var values: Dictionary = {}
var _sig := 0


func _ready() -> void:
	name = "SpeederHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


static func cfg() -> Dictionary:
	return RetroUI.ui().get("speeder_hud", {})


static func _n(key: String, fallback: float) -> float:
	return float(cfg().get(key, fallback))


static func gear_color(kind: String) -> Color:
	return Color(str(cfg().get("colors", {}).get(kind, "#3fa9ff" if kind == "seekers" else "#ff3b30")))


## values: name, state (a line under it, or ""), warn (the state in the warning
## colour), kmh, hull, hull_max, ability ("BOOST" | "DRIFT"), boost (0..1),
## ability_on, lifter / deflect ({ frac, text } or absent: not fitted), gear
## (SpeederGear.hud_rows()), hints (the controls, one "[key] what" each).
func show_values(v: Dictionary) -> void:
	var sig := v.hash()
	if sig == _sig:
		return
	_sig = sig
	values = v
	if is_visible_in_tree():
		queue_redraw()


func _v(key: String, fallback: float = 0.0) -> float:
	return float(values.get(key, fallback))


func _draw() -> void:
	if values.is_empty():
		return
	var vp := get_viewport_rect().size
	var font := RetroUI.font()
	var fs := RetroUI.size("flight_gauge", 17)
	_draw_readout(font, fs)
	var gear_w := _draw_gear(vp, font, fs)
	_draw_hints(vp, gear_w, font)


## A line of HUD text with a dark outline under it, so it reads on bright sand
## as well as on the sky (the old labels' outline).
func _text(font: Font, at: Vector2, text: String, align: HorizontalAlignment, w: float, fs: int, col: Color) -> void:
	draw_string_outline(font, at, text, align, w, fs, OUTLINE, Color(0, 0, 0, 0.85))
	draw_string(font, at, text, align, w, fs, col)


## The top-left block: name, state, speed and the bars.
func _draw_readout(font: Font, fs: int) -> void:
	var ink := FlightSimHud.ink()
	var at := Vector2(18.0, 54.0 + fs)
	_text(font, at, str(values.get("name", "SPEEDER")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	at.y += 12.0
	# The speed, boxed as the ship's tapes box theirs, centred both ways by the
	# font's own metrics; its unit beside it at the bottom.
	var big := fs + 8
	var box := Rect2(Vector2(at.x, at.y), Vector2(92.0, big + 10.0))
	draw_rect(box, Color(0, 0, 0, 0.55))
	draw_rect(box, ink, false, 1.5)
	var kmh := str(int(round(_v("kmh"))))
	var kw := font.get_string_size(kmh, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var base := box.get_center().y + (font.get_ascent(big) - font.get_descent(big)) * 0.5
	_text(font, Vector2(box.get_center().x - kw * 0.5, base), kmh, HORIZONTAL_ALIGNMENT_LEFT, -1, big, ink)
	var side_x := box.end.x + 8.0
	_text(font, Vector2(side_x, box.end.y - 3.0), "KM/H", HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 3, FlightSimHud.ink(0.7))
	# What it is doing (airborne, lifter on, crashed) pops up beside the speed,
	# above the unit, so it never pushes the bars down when it comes and goes.
	var state := str(values.get("state", ""))
	if state != "":
		var col := FlightHud.WARN if bool(values.get("warn", false)) else FlightSimHud.ink(0.7)
		_text(font, Vector2(side_x, box.position.y + font.get_ascent(fs - 2) - 1.0), state, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, col)
	at.y = box.end.y + 10.0
	var w := _n("bar_w", 200.0)
	var row := fs + 26.0
	var hull_max := maxf(1.0, _v("hull_max", 1.0))
	var hf := _v("hull") / hull_max
	_hbar(at, w, hf, "HULL", "%d / %d" % [int(_v("hull")), int(hull_max)], FlightSimHud.meter_color("hull", hf), font, fs)
	at.y += row
	_hbar(at, w, _v("boost"), str(values.get("ability", "BOOST")), "%d%%" % int(round(_v("boost") * 100.0)),
		FlightSimHud.meter_color("boost", 1.0), font, fs, bool(values.get("ability_on", false)))
	at.y += row
	var lift = values.get("lifter")
	if lift is Dictionary:
		_hbar(at, w, float(lift.frac), "LIFTER", str(lift.text), VitalBars.tick_color("throttle", 1.0), font, fs, bool(lift.get("on", false)))
		at.y += row
	var dfl = values.get("deflect")
	if dfl is Dictionary:
		_hbar(at, w, float(dfl.frac), "DEFLECT", str(dfl.text), FlightSimHud.meter_color("shield", 1.0), font, fs)


## A ticked bar with its name on the left of the line above it and its reading on
## the right (FlightSimHud._hbar's look); `lit` brightens the name.
func _hbar(top_left: Vector2, w: float, frac: float, label: String, reading: String, col: Color,
		font: Font, fs: int, lit: bool = false) -> void:
	_text(font, top_left + Vector2(0, fs - 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 3,
		FlightSimHud.ink(1.0) if lit else FlightSimHud.ink(0.85))
	_text(font, top_left + Vector2(0, fs - 4), reading, HORIZONTAL_ALIGNMENT_RIGHT, w, fs - 3, col)
	var r := Rect2(top_left + Vector2(0, fs), Vector2(w, 12))
	draw_rect(r.grow(1.0), Color(0, 0, 0, 0.35))
	FlightSimHud.tick_bar(self, r, frac, col, false, FlightSimHud.METER_TICKS)


## The gear rows, bottom right over the footer, the last row lowest: the name and
## its key, then a dot for each one the rack holds. Returns the block's width (0:
## nothing fitted) so the controls line keeps clear of it.
func _draw_gear(vp: Vector2, font: Font, fs: int) -> float:
	var rows: Array = values.get("gear", [])
	if rows.is_empty():
		return 0.0
	var r := _n("pip_r", 6.0)
	var step := r * 2.0 + _n("pip_gap", 6.0)
	var right := vp.x - 18.0
	var y := vp.y - FOOTER - 14.0 - r
	var widest := 0.0
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var spent := _n("spent", 0.22)
	for i in range(rows.size() - 1, -1, -1):
		var row: Dictionary = rows[i]
		var n := int(row.get("max", 0))
		var have := int(row.get("have", 0))
		var col := gear_color(str(row.get("kind", "")))
		var dots_w := step * float(n) - _n("pip_gap", 6.0)
		for k in n:
			var c := Vector2(right - dots_w + r + step * float(k), y)
			_pip(pts, cols, c, r + 1.5, Color(0, 0, 0, 0.6))
			_pip(pts, cols, c, r, col if k < have else Color(col, spent))
		var label := "%s [%s]" % [str(row.get("label", "")), str(row.get("key", ""))]
		var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2).x
		_text(font, Vector2(right - dots_w - 12.0 - lw, y + (fs - 2) * 0.35), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, FlightSimHud.ink(0.9 if have > 0 else 0.5))
		widest = maxf(widest, dots_w + 12.0 + lw)
		y -= maxf(step, fs + 8.0)
	CockpitDash.tris(self, pts, cols)
	return widest + 18.0


## One gear dot as a fan of triangles, added to the batch.
static func _pip(pts: PackedVector2Array, cols: PackedColorArray, c: Vector2, r: float, col: Color) -> void:
	for s in PIP_SEGMENTS:
		var a0 := TAU * float(s) / PIP_SEGMENTS
		var a1 := TAU * float(s + 1) / PIP_SEGMENTS
		pts.append(c)
		pts.append(c + Vector2(cos(a0), sin(a0)) * r)
		pts.append(c + Vector2(cos(a1), sin(a1)) * r)
		for _k in 3:
			cols.append(col)


## The controls, centred along the bottom over the footer, kept clear of the
## minimap on the left and the gear on the right (the same margin both sides, so
## the line stays centred), wrapped between hints, never inside one.
func _draw_hints(vp: Vector2, gear_w: float, font: Font) -> void:
	var hints: Array = values.get("hints", [])
	if hints.is_empty():
		return
	var fs := int(_n("hint_size", 15.0))
	var side := maxf(Minimap.width_reserved(), gear_w) + 8.0
	var room := vp.x - side * 2.0
	var lines := pack_hints(hints, font, fs, room)
	var lh := float(fs) + 4.0
	var y := vp.y - FOOTER - 10.0 - lh * float(lines.size() - 1)
	for line in lines:
		var lw := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := (vp.x - lw) * 0.5
		_text(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.95, 0.92, 0.85, 0.95))
		y += lh


## `hints` packed greedily onto lines no wider than `room` px at `fs`, three
## spaces between hints; a hint is never split, so one wider than the room gets a
## line of its own.
static func pack_hints(hints: Array, font: Font, fs: int, room: float) -> Array:
	var lines: Array = []
	var cur := ""
	for h in hints:
		var t := str(h)
		var next := t if cur == "" else cur + "   " + t
		if cur != "" and font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			lines.append(cur)
			cur = t
		else:
			cur = next
	if cur != "":
		lines.append(cur)
	return lines
