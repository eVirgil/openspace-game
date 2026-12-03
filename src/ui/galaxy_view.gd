class_name GalaxyView
extends Control
## Issue #942: the galaxy, seen from above. A spiral of faint stars round a bright
## core, and every star system (types.json space.systems) as a marked star on its
## arm, coloured by its sun, where its own "galaxy_at" puts it. Two uses:
##
##   the Map page's level above a system's chart (DevSettingsPanel): wheel out on
##       the chart to come here, click a system or wheel in on it to open its chart
##       (the wheel zooms in on it first, till ENTER_ZOOM: one continuous map)
##   the warp drive's picker (WarpDrive.open_picker): click a system to jump there,
##       or step through them with the arrow keys and Enter (the drive's keys)
##
## Your system is ringed (you are here); the other LAN players show by the system
## they are in. Hovering a system names its planets. In the picker a dashed line
## runs from your system to the one picked (`selected`), and only the systems you
## can warp to (`pickable`) answer a click.
##
## The spiral is one triangle array (render rules: a draw_colored_polygon per star
## would cost far more), built from types.json space.galaxy once. Drag pans, the
## wheel zooms.

signal system_clicked(id: String)
signal zoomed_in(id: String)             ## wheel in over a system zoomed in to ENTER_ZOOM (the Map page opens its chart)

const ZOOM_MIN := 1.0
const ZOOM_MAX := 12.0
const ZOOM_STEP := 1.25
const ENTER_ZOOM := 4.0                  ## zoomed in this far, the wheel in on a system opens its chart (and the wheel out of a chart lands here)
const MARGIN := 24.0
const HIT := 14.0                        ## px round a system's dot a click still counts
const DRAG := 4.0

var systems: Array = []                  ## entries(): [{ id, label, color, at (galaxy units) }]
var here := ""                           ## the system you are in
var pickable: Array = []                 ## the systems a click picks; empty = every one
var selected := ""                       ## the system picked so far (the picker's arrows, the dashed line)
var route := false                       ## draw the dashed line from `here` to `selected`
var others: Dictionary = {}              ## LAN: system id -> [names of the players in it]
var pan := Vector2.ZERO                  ## galaxy units at the view's centre
var zoom := 1.0
var hover := ""
var hold_until := 0                      ## msec: the wheel does nothing till then (just arrived from another level)

var _press := Vector2.INF
var _dragged := false
var _planets: Dictionary = {}            ## system id -> its planets' names (the hover line), filled on first hover

static var _field: Dictionary = {}       ## the spiral's stars, built once: { pts, cols, size }


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(220, 220)
	systems = entries()


func _process(_dt: float) -> void:
	if is_visible_in_tree() and (route or here != ""):
		queue_redraw()            # the rings pulse


static func cfg() -> Dictionary:
	return PlanetGen.space_cfg().get("galaxy", {})


## A point on spiral arm `arm`, `t` of the way from the core (0) to the rim (1),
## `off` across it (outward +), in galaxy units (the rim is 1 from the centre).
static func arm_point(arm: int, t: float, off := 0.0) -> Vector2:
	var c := cfg()
	var arms := maxi(int(c.get("arms", 2)), 1)
	var core_r := float(c.get("core_r", 0.1))
	var a := TAU * float(arm) / arms + t * float(c.get("turns", 0.95)) * TAU
	var dir := Vector2(cos(a), sin(a))
	return dir * (core_r + t * (1.0 - core_r) + off)


## Where system `sys` sits on the galaxy (its "galaxy_at"), galaxy units. A system
## with no galaxy_at sits at the core.
static func spot(sys: String) -> Vector2:
	var at = PlanetGen.systems().get(sys, {}).get("galaxy_at", {})
	if not (at is Dictionary) or (at as Dictionary).is_empty():
		return Vector2.ZERO
	return arm_point(int(at.get("arm", 0)), float(at.get("t", 0.5)), float(at.get("off", 0.0)))


## Every star system, each at its spot, coloured by its sun.
static func entries() -> Array:
	var out: Array = []
	for sys in PlanetGen.system_ids():
		var s: Dictionary = PlanetGen.systems()[sys]
		out.append({ "id": str(sys), "label": PlanetGen.system_label(str(sys)),
			"color": Color(str(s.get("star", {}).get("color", "#ffffff"))), "at": spot(str(sys)) })
	return out


## The spiral's stars (galaxy units), built once from space.galaxy.
static func field() -> Dictionary:
	if not _field.is_empty():
		return _field
	var c := cfg()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(c.get("seed", 942))
	var arms := maxi(int(c.get("arms", 2)), 1)
	var spread := float(c.get("spread", 0.055))
	var core_r := float(c.get("core_r", 0.1))
	var core := Color(str(c.get("core", "#fff0d0")))
	var arm_col := Color(str(c.get("arm", "#a9c2ff")))
	var dust := Color(str(c.get("dust", "#5d6fa8")))
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var sizes := PackedFloat32Array()
	for i in int(c.get("stars", 1600)):
		var t := pow(rng.randf(), 0.85)
		var off := rng.randfn(0.0, spread * (0.45 + t))
		var p := arm_point(i % arms, t, off) + Vector2(rng.randfn(0.0, spread * 0.4), rng.randfn(0.0, spread * 0.4))
		var col := core.lerp(arm_col, smoothstep(0.0, 0.45, t))
		if rng.randf() < 0.3:
			col = dust             # the faint haze along the arm
			col.a = rng.randf_range(0.10, 0.22)
			sizes.append(rng.randf_range(2.6, 4.2))
		else:
			col.a = rng.randf_range(0.5, 1.0) * (1.0 - 0.35 * t)
			sizes.append(rng.randf_range(0.8, 1.6))
		pts.append(p)
		cols.append(col)
	for i in int(c.get("core_stars", 500)):
		var p := Vector2(rng.randfn(0.0, core_r * 0.75), rng.randfn(0.0, core_r * 0.75))
		var col := core
		col.a = rng.randf_range(0.4, 1.0)
		pts.append(p)
		cols.append(col)
		sizes.append(rng.randf_range(0.8, 1.4))
	_field = { "pts": pts, "cols": cols, "size": sizes }
	return _field


# ------------------------------------------------------------------ the frame

func scale_px() -> float:
	return maxf(minf(size.x, size.y) * 0.5 - MARGIN, 10.0) * zoom


func tilt() -> float:
	return float(cfg().get("tilt", 0.82))


## Screen position of a point in galaxy units.
func project(g: Vector2) -> Vector2:
	return size * 0.5 + (Vector2(g.x, g.y * tilt()) - pan) * scale_px()


func unproject(s: Vector2) -> Vector2:
	var v := pan + (s - size * 0.5) / scale_px()
	return Vector2(v.x, v.y / maxf(tilt(), 0.01))


## The whole galaxy, nothing moved.
func reset() -> void:
	zoom = 1.0
	pan = Vector2.ZERO
	queue_redraw()


## Centre on system `sys` (zoomed in a little, so its neighbours part).
func focus(sys: String, z := 3.0) -> void:
	var g := spot(sys)
	zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	pan = Vector2(g.x, g.y * tilt())
	queue_redraw()


func set_zoom(z: float, about := Vector2.INF) -> void:
	var at := about if about != Vector2.INF else size * 0.5
	var before := pan + (at - size * 0.5) / scale_px()
	zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	pan += before - (pan + (at - size * 0.5) / scale_px())
	queue_redraw()


## The system under screen point `s`, or "".
func system_at(s: Vector2) -> String:
	var best := ""
	var best_d := HIT
	for e in systems:
		var d := s.distance_to(project(e.at))
		if d < best_d:
			best_d = d
			best = str(e.id)
	return best


func can_pick(sys: String) -> bool:
	return sys != "" and (pickable.is_empty() or pickable.has(sys))


## A click on system `sys` (the mouse, or a test): says so when it can be picked.
func click(sys: String) -> bool:
	if not can_pick(sys):
		return false
	selected = sys
	system_clicked.emit(sys)
	queue_redraw()
	return true


## The picker's arrow keys: the next (or previous) pickable system, by where it
## sits round the galaxy.
func step(dir: int) -> String:
	var list: Array = []
	for e in systems:
		if can_pick(str(e.id)):
			list.append(str(e.id))
	if list.is_empty():
		return ""
	var i := list.find(selected)
	selected = str(list[posmod(i + dir, list.size())]) if i >= 0 else str(list[0])
	queue_redraw()
	return selected


## The system the wheel in heads for from screen point `at`: the one under it,
## else (zoomed in as far as ENTER_ZOOM) the one centred, else the nearest to it.
func zoom_target(at: Vector2) -> String:
	var over := system_at(at)
	if over != "":
		return over
	var from := size * 0.5 if zoom >= ENTER_ZOOM - 0.001 else at
	var best := ""
	var best_d := INF
	for e in systems:
		var d := from.distance_to(project(e.at))
		if d < best_d:
			best_d = d
			best = str(e.id)
	return best


## The wheel in: on the Map page, one layer down, smoothly. Each step zooms in on
## a system (zoom_target) and slides it toward the middle, so it is centred just
## as the zoom reaches ENTER_ZOOM; the step after opens its chart (`zoomed_in`).
## In the warp picker (nothing listening) it just zooms in about the mouse.
func zoom_in(at: Vector2) -> void:
	var sys := zoom_target(at)
	if sys == "" or zoomed_in.get_connections().size() == 0:
		set_zoom(zoom * ZOOM_STEP, at)
		return
	if zoom >= ENTER_ZOOM - 0.001:
		zoomed_in.emit(sys)
		return
	var steps := maxf(ceilf(log(ENTER_ZOOM / zoom) / log(ZOOM_STEP) - 0.001), 1.0)
	var g := spot(sys)
	set_zoom(minf(zoom * ZOOM_STEP, ENTER_ZOOM), project(g))
	pan = pan.lerp(Vector2(g.x, g.y * tilt()), 1.0 / steps)
	queue_redraw()


## The wheel out: a step out, sliding back toward the whole galaxy so it is
## centred just as it all shows. The top level: no further.
func zoom_out(at: Vector2) -> void:
	var steps := maxf(ceilf(log(zoom / ZOOM_MIN) / log(ZOOM_STEP) - 0.001), 1.0)
	set_zoom(zoom / ZOOM_STEP, at)
	pan = pan.lerp(Vector2.ZERO, 1.0 / steps)
	queue_redraw()


# ------------------------------------------------------------------ input

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if Time.get_ticks_msec() >= hold_until:
				zoom_in(mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if Time.get_ticks_msec() >= hold_until:
				zoom_out(mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press = mb.position
				_dragged = false
			else:
				if not _dragged and _press != Vector2.INF:
					click(system_at(mb.position))
				_press = Vector2.INF
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _press != Vector2.INF and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
			if _dragged or mm.position.distance_to(_press) > DRAG:
				_dragged = true
				pan -= mm.relative / scale_px()
		var h := system_at(mm.position)
		if h != hover:
			hover = h
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_pick(h) else Control.CURSOR_ARROW
		queue_redraw()
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and hover != "":
		hover = ""
		queue_redraw()


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	var c := cfg()
	draw_rect(Rect2(Vector2.ZERO, size), Color(str(c.get("space", "#05060b"))))
	_draw_field(c)
	var t := GlobeView.pulse()
	var font := get_theme_default_font()
	var by_id := {}
	for e in systems:
		by_id[str(e.id)] = e
	if route and by_id.has(here) and by_id.has(selected) and selected != here:
		_dashed(project(by_id[here].at), project(by_id[selected].at), Color(1, 1, 1, 0.55))
	var you := Color(str(GlobeMap.look().get("player", {}).get("color", "#4dff88")))
	var goal := Color(str(GlobeMap.look().get("goal", {}).get("color", "#ffd84a")))
	var sys_px := float(c.get("system_px", 6.0))
	var taken: Array = []                 # the label boxes so far: none lands on another
	for e in systems:
		var at := project(e.at)
		var col: Color = e.color
		var id := str(e.id)
		draw_circle(at, sys_px * 2.6, Color(col, 0.16))
		draw_circle(at, sys_px, col)
		draw_arc(at, sys_px, 0.0, TAU, 24, Color(0, 0, 0, 0.8), 1.0, true)
		if id == here:
			draw_arc(at, sys_px + 7.0 + 3.0 * t, 0.0, TAU, 40, Color(you, 0.5 + 0.4 * t), 2.0, true)
		if id == selected and id != here:
			draw_arc(at, sys_px + 6.0 + 8.0 * (1.0 - t), 0.0, TAU, 40, Color(goal, 0.3 + 0.6 * t), 2.0, true)
		if id == hover:
			draw_arc(at, sys_px + 4.0, 0.0, TAU, 32, Color(1, 1, 1, 0.9), 1.5, true)
		if font == null:
			continue
		var title := GlobeMap.line("galaxy_here") % str(e.label) if id == here else str(e.label)
		var lc := Color.WHITE if id == hover or id == selected else Color(str(SystemView.look().get("label", "#e8dcc0")))
		var lines: Array = [[title, 14, lc]]
		var names: Array = others.get(id, [])
		if not names.is_empty():
			var nc := NetSession.mark_color()
			draw_circle(at + Vector2(sys_px + 6.0, -sys_px - 4.0), 4.0, nc)
			lines.append([GlobeMap.line("galaxy_friends") % ", ".join(names), 12, nc])
		if id == hover:
			lines.append([planets_line(id), 12, Color(col.lightened(0.3), 0.95)])
		_label_block(at, sys_px, lines, font, taken)


## The hover line: how many planets system `sys` has, and their names.
func planets_line(sys: String) -> String:
	if not _planets.has(sys):
		var names: Array = []
		for b in GlobeMap.system(sys):
			names.append(str(b.label))
		_planets[sys] = names
	var n: Array = _planets[sys]
	return GlobeMap.line("galaxy_planets") % [n.size(), ", ".join(n)]


## The spiral: every star a small square, all in one triangle array, the core's
## glow under them.
func _draw_field(c: Dictionary) -> void:
	var core := Color(str(c.get("core", "#fff0d0")))
	var mid := project(Vector2.ZERO)
	var cr := float(c.get("core_r", 0.1)) * scale_px()
	for k in 10:                       # the core's glow, soft edged: many faint discs
		draw_circle(mid, cr * lerpf(2.8, 0.25, k / 9.0), Color(core, 0.035 + 0.01 * k))
	var f := field()
	var src: PackedVector2Array = f.pts
	var cols: PackedColorArray = f.cols
	var sizes: PackedFloat32Array = f.size
	var px := float(c.get("star_px", 1.6)) * sqrt(zoom)
	var view := Rect2(Vector2.ZERO, size).grow(4.0)
	var pts := PackedVector2Array()
	var out_cols := PackedColorArray()
	for i in src.size():
		var s := project(src[i])
		if not view.has_point(s):
			continue
		var h := px * sizes[i] * 0.5
		var a := s + Vector2(-h, -h)
		var b := s + Vector2(h, -h)
		var cc := s + Vector2(h, h)
		var d := s + Vector2(-h, h)
		pts.append_array([a, b, cc, a, cc, d])
		var col := cols[i]
		for j in 6:
			out_cols.append(col)
	if not pts.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array(), pts, out_cols)


## A system's lines beside its dot (to the right, or the left near the right
## edge), moved down past any label already drawn so two neighbours never overlap.
func _label_block(at: Vector2, r: float, lines: Array, font: Font, taken: Array) -> void:
	var w := 0.0
	var h := 0.0
	for l in lines:
		w = maxf(w, font.get_string_size(str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(l[1])).x)
		h += float(l[1]) + 4.0
	var x := at.x + r + 10.0
	if x + w > size.x - 4.0:
		x = at.x - r - 10.0 - w
	var box := Rect2(Vector2(x, at.y - 8.0), Vector2(w, h))
	for i in 8:
		var hit := false
		for t in taken:
			if (t as Rect2).grow(2.0).intersects(box):
				box.position.y = (t as Rect2).end.y + 3.0
				hit = true
		if not hit:
			break
	taken.append(box)
	var y := box.position.y
	for l in lines:
		var fs := int(l[1])
		y += fs
		var p := Vector2(box.position.x, y)
		draw_string_outline(font, p, str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.9))
		draw_string(font, p, str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, l[2])
		y += 4.0
	if box.position.y > at.y + 2.0:        # pushed down: a fine line back to its star
		draw_line(at + Vector2(r + 2.0, 0), Vector2(box.position.x - 2.0, box.position.y + 6.0), Color(1, 1, 1, 0.35), 1.0, true)


func _dashed(a: Vector2, b: Vector2, col: Color) -> void:
	var dist := a.distance_to(b)
	var n := maxi(int(dist / 8.0), 1)
	for k in n:
		if k % 2 == 0:
			draw_line(a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), col, 1.5, true)


func _text(at: Vector2, s: String, font: Font, fs: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := Vector2(clampf(at.x - w * 0.5, 4.0, maxf(size.x - w - 4.0, 4.0)), clampf(at.y, fs + 2.0, maxf(size.y - 4.0, fs + 2.0)))
	draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.9))
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
