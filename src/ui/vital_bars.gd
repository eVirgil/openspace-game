class_name VitalBars
extends Control
## The footer's bars: health, stamina and jetpack fuel, each a row of thin ticks
## in its own colour (health green, stamina blue, fuel yellow). At or under `low`
## every lit tick of that bar turns red. RetroHud gives it the readings; it only
## draws. Numbers and colours: content/look/ui.json "vitals".

const FONT_SIZE := 19
const LABELS := { "hp": "HP", "sta": "STA", "fuel": "FUEL" }
const LABEL_GAP := 8.0            ## px between a bar's name and its ticks
const BAR_GAP := 26.0             ## px between one bar and the next

var rows: Array = []              ## [{ key, frac, text }], left to right
var _sig := ""                    ## what is drawn now: lit ticks, low or not, the text


static func cfg() -> Dictionary:
	return RetroUI.ui().get("vitals", {})


static func ticks(key: String) -> int:
	return maxi(int(cfg().get("ticks", {}).get(key, 20)), 1)


## How many of `key`'s ticks are lit at `frac`: any reading above nothing keeps one.
static func lit(key: String, frac: float) -> int:
	var n := ticks(key)
	return clampi(ceili(clampf(frac, 0.0, 1.0) * n - 0.001), 0, n)


static func is_low(frac: float) -> bool:
	return frac <= float(cfg().get("low", 0.25))


## The colour of `key`'s lit ticks at `frac`: its own, or the low colour.
static func tick_color(key: String, frac: float) -> Color:
	var c: Dictionary = cfg().get("colors", {})
	return Color(str(c.get("low" if is_low(frac) else key, "#ffffff")))


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, 24)


## The readings to draw; redraws only when one changed.
func show_rows(next: Array) -> void:
	var sig := ""
	for r in next:
		sig += "%s:%d:%s:%s|" % [r.key, lit(str(r.key), float(r.frac)), is_low(float(r.frac)), r.get("text", "")]
	rows = next
	if sig != _sig:
		_sig = sig
		queue_redraw()


func _draw() -> void:
	var c := cfg()
	var tw := float(c.get("tick_w", 3))
	var gap := float(c.get("gap", 2))
	var th := float(c.get("tick_h", 16))
	var dim := float(c.get("empty", 0.2))
	var font := RetroUI.font("Bold")
	var mid := size.y * 0.5
	var base := mid + font.get_ascent(FONT_SIZE) * 0.5 - font.get_descent(FONT_SIZE) * 0.5
	var x := 0.0
	var pts := PackedVector2Array()       # every tick in one batch (render rules)
	var cols := PackedColorArray()
	for r in rows:
		var key := str(r.key)
		var frac := float(r.frac)
		var col := tick_color(key, frac)
		var ink := col if is_low(frac) else RetroUI.accent
		var name_text := str(LABELS.get(key, key.to_upper()))
		draw_string(font, Vector2(x, base), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)
		x += font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + LABEL_GAP
		var n := ticks(key)
		var on := lit(key, frac)
		var off := Color(col, dim)
		for i in n:
			var y0 := mid - th * 0.5
			var tc := col if i < on else off
			for p in [Vector2(x, y0), Vector2(x + tw, y0), Vector2(x + tw, y0 + th),
					Vector2(x, y0), Vector2(x + tw, y0 + th), Vector2(x, y0 + th)]:
				pts.append(p)
				cols.append(tc)
			x += tw + gap
		var t := str(r.get("text", ""))
		if t != "":
			x += LABEL_GAP - gap
			draw_string(font, Vector2(x, base), t, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)
			x += font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		x += BAR_GAP
	CockpitDash.tris(self, pts, cols)
