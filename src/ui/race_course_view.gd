class_name RaceCourseView
extends Control
## The course map on a rival racer's talk card, when they offer you a race: the
## ground round the course shaded so the dunes show (lit from the north-west),
## the rocks (boulders and mesas) dark, the course itself as a pale band along
## its legs, every checkpoint a bar across it (numbered; the start and finish
## line chequered), the course's ramps, and the suggested line
## (RaceCourse.suggested_line: round turns, not the straight legs) in yellow with
## arrows the way you drive it. On the grid, you (white) and the racers in the
## colours the minimap gives them during the race. North is up.
##
## Numbers and colours: content/look/ui.json "race_card" (the racers' colours
## are "minimap" racer_colors, so the card and the minimap agree). Render rules:
## the dune shading is one small texture, worked out once per course and kept;
## the rest is one triangle batch and a few labels, drawn when the card opens.

static var _shade_cache: Dictionary = {}   ## "course id@w x h" -> ImageTexture

var course: RaceCourse
var racers := 3                       ## how many racers line up with you
var _tilt_inv := Basis.IDENTITY
var _lo := Vector2.ZERO               ## the local box shown (m, x east, y south)
var _hi := Vector2.ONE
var _scale := 1.0                     ## px per m
var _off := Vector2.ZERO              ## px of local (0, 0)
var _feat: Dictionary = {}
var _line: PackedVector2Array         ## the suggested line, px
var _shade: Texture2D


static func cfg() -> Dictionary:
	return RetroUI.ui().get("race_card", {})


static func n(key: String, fallback: float) -> float:
	return float(cfg().get(key, fallback))


static func col(key: String, fallback: String) -> Color:
	return Color(str(cfg().get(key, fallback)))


## The racers' colours (the minimap's), in the crew file's order.
static func racer_colors() -> Array:
	var out: Array = []
	for c in Minimap.cfg().get("racer_colors", ["#4fc3ff", "#ff5fd2", "#7dff6a"]):
		out.append(Color(str(c)))
	return out


func _init() -> void:
	name = "RaceCourseView"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


## Show `race_course`, `width` px across and at most `max_h` tall; `racer_count`
## racers line up with you.
func setup(race_course: RaceCourse, width: float, racer_count: int = 3, max_h: float = INF) -> void:
	course = race_course
	racers = racer_count
	custom_minimum_size = Vector2(width, roundf(minf(width * n("aspect", 0.62), max_h)))
	size = custom_minimum_size
	_layout()
	queue_redraw()


## The course's ground frame (x east, y south: north up on the card) and the box
## round it that fits the card.
func _layout() -> void:
	if course == null or course.gates.is_empty():
		return
	var up := course._up(course.center)
	var sp := course.ground.sphere() if course.ground != null else null
	_tilt_inv = (sp.tilt_at(course.center) if sp != null else PlanetSphere.tilt_to(up)).inverse()
	var pts: Array = []
	for g in course.gates:
		pts.append(local(g.pos))
	var path := course.suggested_line()
	for p in path:
		pts.append(local(p))
	_lo = Vector2(INF, INF)
	_hi = -_lo
	for q: Vector2 in pts:
		_lo = _lo.min(q)
		_hi = _hi.max(q)
	var pad := maxf((_hi - _lo).length() * n("pad", 0.08), float(course.course.get("gate_width", 26.0)))
	_lo -= Vector2(pad, pad)
	_hi += Vector2(pad, pad)
	var box := size - Vector2(4, 4)
	var span := _hi - _lo
	_scale = minf(box.x / maxf(span.x, 1.0), box.y / maxf(span.y, 1.0))
	# Fill the card: widen the shown box to its shape.
	var show := box / _scale
	var mid := (_lo + _hi) * 0.5
	_lo = mid - show * 0.5
	_hi = mid + show * 0.5
	_off = Vector2(2, 2) - _lo * _scale
	_line = PackedVector2Array()
	for p in path:
		_line.append(to_px(local(p)))
	_feat = course.features(maxf(show.x, show.y) * 0.75)
	_shade = _shade_tex()


## A world point in the course's ground frame (m: x east, y south).
func local(p: Vector3) -> Vector2:
	var r := _tilt_inv * (p - course.center)
	return Vector2(r.x, r.z)


func to_px(q: Vector2) -> Vector2:
	return q * _scale + _off


## The ground's height at `q` (local m), for the dune shading.
func _height(q: Vector2) -> float:
	var w := course.center + _tilt_inv.inverse() * Vector3(q.x, 0.0, q.y)
	var s := course.to_world_near(w)
	var sp := course.ground.sphere() if course.ground != null else null
	if sp != null:
		return (s - sp.center).length() - sp.radius
	return s.y


## The dune shading: heights on a small grid, lit from the north-west, sand
## coloured, darker in the hollows. Once per course and card size.
func _shade_tex() -> Texture2D:
	var gw := int(n("shade_px", 72.0))
	var gh := maxi(8, int(round(gw * size.y / maxf(size.x, 1.0))))
	var key := "%s@%dx%d" % [course.id, gw, gh]
	if _shade_cache.has(key):
		return _shade_cache[key]
	var hs := PackedFloat32Array()
	hs.resize(gw * gh)
	var lo := INF
	var hi := -INF
	for j in gh:
		for i in gw:
			var q := _lo + (_hi - _lo) * Vector2((i + 0.5) / gw, (j + 0.5) / gh)
			var h := _height(q)
			hs[j * gw + i] = h
			lo = minf(lo, h)
			hi = maxf(hi, h)
	var cell := (_hi.x - _lo.x) / gw
	var relief := n("relief", 2.5)
	var dark := col("sand_dark", "#5a4026")
	var light := col("sand_light", "#e8c890")
	var img := Image.create(gw, gh, false, Image.FORMAT_RGB8)
	for j in gh:
		for i in gw:
			var hx := hs[j * gw + mini(i + 1, gw - 1)] - hs[j * gw + maxi(i - 1, 0)]
			var hy := hs[mini(j + 1, gh - 1) * gw + i] - hs[maxi(j - 1, 0) * gw + i]
			var nrm := Vector3(-hx * relief / (2.0 * cell), 1.0, -hy * relief / (2.0 * cell)).normalized()
			var lit := clampf(nrm.dot(Vector3(-0.6, 0.75, -0.6).normalized()), 0.0, 1.0)
			var tall := (hs[j * gw + i] - lo) / maxf(hi - lo, 0.5)
			var c := dark.lerp(light, clampf(lit * 0.75 + tall * 0.25, 0.0, 1.0))
			img.set_pixel(i, j, c)
	var tex := ImageTexture.create_from_image(img)
	_shade_cache[key] = tex
	return tex


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if course == null or _line.size() < 3:
		return
	var r := Rect2(Vector2.ZERO, size)
	if _shade != null:
		draw_texture_rect(_shade, Rect2(Vector2(2, 2), size - Vector2(4, 4)), false, Color(1, 1, 1, n("shade_alpha", 0.85)))
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var rock := col("rock", "#2a1c12")
	for b in _feat.get("columns", []):
		_disc(pts, cols, to_px(local(b.pos)), maxf(float(b.r) * _scale, 2.5), rock)
	for b in _feat.get("boulders", []):
		_disc(pts, cols, to_px(local(b.pos)), maxf(float(b.r) * _scale, 1.4), Color(rock, 0.85))
	# The course: a pale band along its legs, gate_width wide.
	var band := maxf(float(course.course.get("gate_width", 26.0)) * _scale, 4.0)
	var band_col := col("band", "#f2e2b066")
	var gp: Array = []
	for g in course.gates:
		gp.append(to_px(local(g.pos)))
	for i in gp.size():
		_seg(pts, cols, gp[i], gp[(i + 1) % gp.size()], band, band_col)
		_disc(pts, cols, gp[i], band * 0.5, band_col)
	# The suggested line, under-stroked dark so it reads on light sand.
	var yellow := col("line", "#ffd23f")
	var lw := n("line_px", 2.5)
	for i in _line.size():
		_seg(pts, cols, _line[i], _line[(i + 1) % _line.size()], lw + 2.0, Color(0, 0, 0, 0.55))
	for i in _line.size():
		_seg(pts, cols, _line[i], _line[(i + 1) % _line.size()], lw, yellow)
	# Arrows along it, the way you drive.
	var every := n("arrow_px", 70.0)
	var run := every * 0.5
	for i in _line.size():
		var a: Vector2 = _line[i]
		var b: Vector2 = _line[(i + 1) % _line.size()]
		var d := a.distance_to(b)
		while run <= d and d > 0.01:
			var at := a.lerp(b, run / d)
			var f := (b - a) / d
			var s := f.orthogonal() * 4.0
			for v in [at + f * 5.0, at - f * 3.0 + s, at - f * 3.0 - s]:
				pts.append(v)
				cols.append(yellow.lightened(0.4))
			run += every
		run -= d
	# The ramps: a triangle pointing up the slope.
	var amber := col("ramp", "#e0a050")
	for rp in _feat.get("ramps", []):
		var at := to_px(local(rp.pos))
		var f := (to_px(local((rp.pos as Vector3) + (rp.fwd as Vector3) * 10.0)) - at).normalized()
		var s := f.orthogonal() * 4.0
		for v in [at + f * 6.0, at - f * 4.0 + s, at - f * 4.0 - s]:
			pts.append(v)
			cols.append(amber)
	# The checkpoints: a bar across, antennas at its ends; the line chequered.
	var gate_col := col("gate", "#ffffff")
	for i in course.gates.size():
		var g: Dictionary = course.gates[i]
		var a := to_px(local((g.pos as Vector3) - (g.right as Vector3) * float(g.half)))
		var b := to_px(local((g.pos as Vector3) + (g.right as Vector3) * float(g.half)))
		if i == 0:
			var k := 6
			for c in k:
				_seg(pts, cols, a.lerp(b, float(c) / k), a.lerp(b, float(c + 1) / k), 4.0,
					Color.WHITE if c % 2 == 0 else Color.BLACK)
		else:
			_seg(pts, cols, a, b, 2.0, gate_col)
		_disc(pts, cols, a, 2.2, amber)
		_disc(pts, cols, b, 2.2, amber)
	# The grid: you in white at slot 0, the racers in their minimap colours.
	var rc := racer_colors()
	for s in mini(racers + 1, course.grid_slots()):
		var at := to_px(local(course.grid_slot(s).pos))
		_disc(pts, cols, at, 3.2, Color(0, 0, 0, 0.8))
		_disc(pts, cols, at, 2.4, Color.WHITE if s == 0 else rc[(s - 1) % rc.size()])
	# The frame.
	var frame := Color(RetroUI.accent, 0.8)
	for e in [[r.position, Vector2(r.end.x, 0)], [Vector2(r.end.x, 0), r.end], [r.end, Vector2(0, r.end.y)], [Vector2(0, r.end.y), r.position]]:
		_seg(pts, cols, e[0], e[1], 2.0, frame)
	CockpitDash.tris(self, pts, cols)
	_labels()


## The checkpoint numbers, N and the scale bar.
func _labels() -> void:
	var font := get_theme_default_font()
	var fs := int(n("font_px", 11.0))
	var ink := Color(1, 1, 1, 0.95)
	var shadow := Color(0, 0, 0, 0.85)
	for i in range(1, course.gates.size()):
		var g: Dictionary = course.gates[i]
		var at := to_px(local((g.pos as Vector3) + (g.right as Vector3) * (float(g.half) + 4.0 / _scale + 6.0 / _scale)))
		_text(font, at + Vector2(-3, 4), str(i), fs, ink, shadow)
	var g0: Dictionary = course.gates[0]
	_text(font, to_px(local((g0.pos as Vector3) + (g0.right as Vector3) * (float(g0.half) + 10.0 / _scale))) + Vector2(-3, 4),
		str(cfg().get("start_word", "S/F")), fs, ink, shadow)
	_text(font, Vector2(size.x - 16, 16), "N", fs + 2, ink, shadow)
	var bar_m := _nice(size.x * 0.25 / _scale)
	var bar := bar_m * _scale
	var y := size.y - 10.0
	draw_line(Vector2(10, y), Vector2(10 + bar, y), shadow, 4.0)
	draw_line(Vector2(10, y), Vector2(10 + bar, y), ink, 2.0)
	_text(font, Vector2(14 + bar, y + 4), ("%d m" % int(bar_m)) if bar_m < 1000.0 else ("%g km" % (bar_m / 1000.0)), fs, ink, shadow)


func _text(font: Font, at: Vector2, s: String, fs: int, ink: Color, shadow: Color) -> void:
	draw_string(font, at + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shadow)
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


## A round number of metres near `m` (1, 2 or 5 times a power of ten).
static func _nice(m: float) -> float:
	var p := pow(10.0, floor(log(maxf(m, 1.0)) / log(10.0)))
	for k in [5.0, 2.0, 1.0]:
		if k * p <= m:
			return k * p
	return p


static func _seg(pts: PackedVector2Array, cols: PackedColorArray, a: Vector2, b: Vector2, w: float, c: Color) -> void:
	var d := b - a
	if d.length_squared() < 0.0001:
		return
	var s := d.normalized().orthogonal() * (w * 0.5)
	for v in [a - s, a + s, b + s, a - s, b + s, b - s]:
		pts.append(v)
		cols.append(c)


static func _disc(pts: PackedVector2Array, cols: PackedColorArray, at: Vector2, r: float, c: Color) -> void:
	var segs := 10
	for i in segs:
		pts.append(at)
		pts.append(at + Vector2.from_angle(TAU * i / segs) * r)
		pts.append(at + Vector2.from_angle(TAU * (i + 1) / segs) * r)
		for _j in 3:
			cols.append(c)
