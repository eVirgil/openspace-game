class_name SystemView
extends Control
## The F11 Map page's system view: every planet you can get to, seen from above
## (map -z up, as the globe's port faces you), each where it really hangs
## (GlobeMap.system: one frame for them all, the home planet's), drawn its true
## size against the distances, with a faint orbit round the planet it is near.
## Issue #576: centred on the sun (a drawn disc, "sun" in the look's "system"),
## the planets' orbits round it and each moon's round its planet.
## Every Remnant cruiser too, over its planet: a small badge (the ship side on,
## GlobeView.draw_cruiser_badge) coloured by who holds it, set just clear of its
## planet's disc with a fine line to where it really is when the chart is too
## small to part them. You show as on the globe (a green
## triangle pointing the way you look), wherever you are: on a planet, in its
## sky or out between them; the other LAN players as blue dots.
##
## Hover names a planet (its kind, and how far it is from you); a click opens its
## own map (`body_clicked`); a cruiser's hover names the ship, the planet it is
## over and who holds it, and a click opens its side view ("cruiser:<planet>").
## Every space station the same way (its own badge: GlobeView.draw_station_badge),
## a click opening its side view ("station:<planet>").
## The planet or cruiser the waypoint leads to has the waypoint's ring. Drag moves the chart, the wheel or the + / -
## buttons zoom; issue #942: the wheel out once the whole system shows goes up to
## the galaxy (`zoomed_out`), and the wheel in on a planet, once it is big on
## screen (ENTER_FRAC of the globe's ball), goes down to its globe (`zoomed_in`):
## one map from a rock on the ground out to the galaxy, no buttons between.
## Colours: content/look/map.json "system".

signal body_clicked(id: String)
signal zoomed_out                        ## issue #942: the wheel out with the whole system shown (up to the galaxy)
signal zoomed_in(id: String)             ## the wheel in on a planet big enough on screen (down to its globe)

const ZOOM_MIN := 1.0
const ZOOM_MAX := 40.0
const ZOOM_STEP := 1.25
const BUTTON_STEP := 2.0
const ENTER_FRAC := 1.0                  ## a planet's disc this much of the globe's ball: the wheel in opens its globe (1: the same size there, no jump)
const HIT := 8.0                         ## px past a planet's disc a click still counts
const DRAG := 4.0
const MARGIN := 34.0                     ## px kept clear round the fitted chart (the names under the edge planets)
const CRUISER_R := 9.0                   ## a cruiser badge's size (GlobeView.draw_cruiser_badge)
const CRUISER_GAP := 6.0                 ## px between a planet's disc (and ring) and its cruiser's badge

var bodies: Array = []                  ## GlobeMap.system
var cruisers: Array = []                ## [{ id: "cruiser:<planet>", planet, pos (system frame), label, status, color }]
var stations: Array = []                ## [{ id: "station:<planet>", planet, pos (system frame), label, status, color }]
var sun := Vector3.INF                  ## issue #576: the sun (system frame), INF = none
var sun_name := ""                      ## the shown system's sun (what a planet is "near"), "" = this system's
var sun_color := Color(0, 0, 0, 0)      ## the shown system's star colour; clear = the look's (the home sun's)
var player := Vector3.INF               ## you (system frame), INF = not known
var heading := Vector2.ZERO             ## the way you look, (x, z) in the system frame (ZERO = none)
var others: Array = []                  ## LAN: the other players, [{ id, pos (system frame), name }]
var goal := ""                          ## the planet id the waypoint leads to, "cruiser:<planet>", or ""
var here := ""                          ## the planet whose scene you are in
var pan := Vector2.ZERO                 ## the chart's (x, z) at the view's centre, metres
var zoom := 1.0
var hover := ""                         ## the body under the mouse ("cruiser:<planet>" too), "" = none
var hold_until := 0                     ## msec: the wheel does nothing till then (just arrived from another level)

var _press := Vector2.INF
var _dragged := false
var _stars: PackedVector3Array = PackedVector3Array()   ## (x, y) 0..1 across the view, z brightness


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(220, 220)
	var zb := VBoxContainer.new()
	zb.position = Vector2(8, 8)
	zb.add_theme_constant_override("separation", 4)
	add_child(zb)
	for z in [["+", BUTTON_STEP], ["-", 1.0 / BUTTON_STEP]]:
		var b := Button.new()
		b.name = "ZoomIn" if z[0] == "+" else "ZoomOut"
		b.text = z[0]
		b.custom_minimum_size = Vector2(28, 28)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): zoom_out() if z[0] == "-" else zoom_in(size * 0.5, BUTTON_STEP))
		zb.add_child(b)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in int(look().get("stars", 160)):
		_stars.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(0.25, 1.0)))


func _process(_dt: float) -> void:
	if is_visible_in_tree() and (player != Vector3.INF or goal != "" or not others.is_empty()):
		queue_redraw()


static func look() -> Dictionary:
	return GlobeMap.look().get("system", {})


# ------------------------------------------------------------------ the frame

## The box (x, z) every planet (with its ring) and the cruisers fit in.
func extents() -> Rect2:
	var box := Rect2()
	var first := true
	for b in bodies:
		var c := Vector2((b.centre as Vector3).x, (b.centre as Vector3).z)
		var r := float(b.radius) * maxf(1.0, float((b.ring as Dictionary).get("outer", 1.0)))
		var bb := Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2.0)
		box = bb if first else box.merge(bb)
		first = false
	for c in cruisers + stations:
		box = box.expand(Vector2((c.pos as Vector3).x, (c.pos as Vector3).z))
	if sun.is_finite():
		# Issue #576: the same either side of the sun, so the sun is the chart's centre.
		var c := Vector2(sun.x, sun.z)
		var half := (box.position - c).abs().max((box.end - c).abs())
		box = Rect2(c - half, half * 2.0)
	return box


## The chart's centre with nothing moved: the middle of extents().
func home_pan() -> Vector2:
	return extents().get_center()


## Pixels per metre.
func scale_px() -> float:
	var e := extents()
	var half := maxf(maxf(e.size.x, e.size.y) * 0.5, 1.0)
	return maxf(minf(size.x, size.y) * 0.5 - MARGIN, 10.0) / half * zoom


## Screen position of a point in the system frame (seen from above).
func project(p: Vector3) -> Vector2:
	return size * 0.5 + (Vector2(p.x, p.z) - pan) * scale_px()


## The chart's (x, z) under a screen point.
func unproject(s: Vector2) -> Vector2:
	return pan + (s - size * 0.5) / scale_px()


## A planet's disc on screen (px): its true size, never smaller than min_px.
func disc_px(b: Dictionary) -> float:
	return maxf(float(b.radius) * scale_px(), float(look().get("min_px", 5.0)))


## Back to the whole system: nothing moved, nothing zoomed.
func reset() -> void:
	zoom = 1.0
	pan = home_pan()
	queue_redraw()


## Centre the chart on a point (system frame).
func focus(p: Vector3) -> void:
	pan = Vector2(p.x, p.z)
	queue_redraw()


## The planet `id` on this chart ({} = not on it).
func body(id: String) -> Dictionary:
	for b in bodies:
		if str(b.id) == id:
			return b
	return {}


## The disc (px) at which the wheel in on a planet opens its globe: ENTER_FRAC of
## the ball the globe draws at its widest (GlobeView.scale_px at zoom 1).
func enter_px() -> float:
	return (minf(size.x, size.y) * 0.5 - 10.0) * ENTER_FRAC


## The deepest zoom: ZOOM_MAX, or deeper when the smallest planet needs it to
## grow to enter_px() (so the wheel in always reaches every globe at its size).
func zoom_max() -> float:
	var per_zoom := scale_px() / zoom
	var z := ZOOM_MAX
	for b in bodies:
		z = maxf(z, enter_px() / maxf(float(b.radius) * per_zoom, 0.001) * 1.02)
	return z


## A planet's disc as its true size alone (no min_px), px.
func true_px(b: Dictionary) -> float:
	return float(b.radius) * scale_px()


## Centre on planet `id`, zoomed in till its disc is enter_px() across (the chart
## the wheel out from its globe lands on: one more wheel in goes back down).
func focus_body(id: String) -> void:
	var b := body(id)
	if b.is_empty():
		return
	var per_zoom := scale_px() / zoom
	zoom = clampf(enter_px() / maxf(float(b.radius) * per_zoom, 0.001), ZOOM_MIN, zoom_max())
	pan = unproject(body_px(b))
	queue_redraw()


## The planet the wheel in heads for from screen point `at`: the one under it
## (a badge's planet for a cruiser's or a station's), else the one framed in the
## middle at its globe's size, else the nearest to it. {} = no planets.
func zoom_target(at: Vector2) -> Dictionary:
	var id := body_at(at)
	if id.begins_with("cruiser:") or id.begins_with("station:"):
		id = id.get_slice(":", 1)
	var b := body(id)
	if not b.is_empty():
		return b
	var mid := size * 0.5
	var best := {}
	var best_d := INF
	for p in bodies:
		var c := body_px(p)
		if c.distance_to(mid) < 2.0 and true_px(p) >= enter_px() * 0.999:
			return p
		var d := at.distance_to(c) - disc_px(p)
		if d < best_d:
			best_d = d
			best = p
	return best


## The wheel in over screen point `at`: one layer down, smoothly. It heads for a
## planet (zoom_target): each step zooms in on it and slides it toward the middle,
## so it is centred just as its disc reaches the globe's ball (enter_px); the step
## after that opens its globe (`zoomed_in`), the same size there. No dead ends.
func zoom_in(at: Vector2, step := ZOOM_STEP) -> void:
	var b := zoom_target(at)
	if b.is_empty() or zoomed_in.get_connections().size() == 0:
		set_zoom(zoom * step, at)
		return
	var tp := true_px(b)
	if tp >= enter_px() * 0.999 or zoom >= zoom_max() - 0.001:
		zoomed_in.emit(str(b.id))
		return
	var need := enter_px() / maxf(tp, 0.001)          # how much more zoom it takes
	_zoom_towards(minf(zoom * step, zoom * need), zoom * need, unproject(body_px(b)))


## Zoom out a step (sliding back toward the whole system, so it is centred just
## as it all shows), or, with the whole system already shown, up to the galaxy.
func zoom_out(step := BUTTON_STEP, _about := Vector2.INF) -> void:
	if zoom <= ZOOM_MIN + 0.001:
		zoomed_out.emit()
		return
	_zoom_towards(maxf(zoom / step, ZOOM_MIN), ZOOM_MIN, home_pan())


## Zoom to `z` on the way to the framing (zoom `end_z`, pan `end_pan`), about the
## one screen point that stays put the whole way there: each notch a plain zoom,
## nothing sliding sideways, and the last one lands exactly on that framing.
func _zoom_towards(z: float, end_z: float, end_pan: Vector2) -> void:
	var base := scale_px() / zoom
	var k := 1.0 / (base * end_z) - 1.0 / (base * zoom)
	if absf(k) < 1e-9:
		set_zoom(z)
	else:
		set_zoom(z, size * 0.5 + (pan - end_pan) / k)
	if is_equal_approx(z, end_z):
		pan = end_pan
	queue_redraw()


func set_zoom(z: float, about := Vector2.INF) -> void:
	var at := about if about != Vector2.INF else size * 0.5
	var before := unproject(at)
	zoom = clampf(z, ZOOM_MIN, zoom_max())
	pan += before - unproject(at)            # the point under the mouse stays put
	queue_redraw()


# ------------------------------------------------------------------ beside

## The bigger planet `b` hangs straight over seen from above (the red system's
## field over Mathinilyra), so the chart draws it beside that one: {} = none.
func host_of(b: Dictionary) -> Dictionary:
	var c := Vector2((b.centre as Vector3).x, (b.centre as Vector3).z)
	for p in bodies:
		if str(p.id) == str(b.id) or float(p.radius) <= float(b.radius):
			continue
		var pc := Vector2((p.centre as Vector3).x, (p.centre as Vector3).z)
		if c.distance_to(pc) < float(p.radius) * _ring_k(p) + float(b.radius):
			return p
	return {}


func _ring_k(b: Dictionary) -> float:
	return maxf(1.0, float((b.get("ring", {}) as Dictionary).get("outer", 1.0)))


## Where planet `b`'s disc is drawn (px): where it really is, or, over a bigger
## one (host_of), beside it (map.json system "beside"), clear of its disc.
func body_px(b: Dictionary) -> Vector2:
	var host := host_of(b)
	if host.is_empty():
		return project(b.centre)
	var bl: Dictionary = look().get("beside", {})
	var dir := beside_dir(b)
	var off_m := float(host.radius) * _ring_k(host) + float(b.radius) + float(bl.get("gap_m", 900.0))
	var off_px := maxf(off_m * scale_px(), disc_px(host) * _ring_k(host) + disc_px(b) + float(bl.get("gap_px", 10.0)))
	return project(host.centre) + dir * off_px


## Which way from its host a planet drawn beside one sits (screen, unit).
func beside_dir(b: Dictionary) -> Vector2:
	var deg = b.get("beside_deg", null)
	var a := deg_to_rad(float(deg if deg != null else look().get("beside", {}).get("deg", -45.0)))
	return Vector2(cos(a), sin(a))


## Screen position of a point in the system frame, moved with the planet it is
## in when that planet is drawn beside another (you in the field, a badge over it).
func chart_point(p: Vector3) -> Vector2:
	for b in bodies:
		if (b.centre as Vector3).distance_to(p) > float(b.radius) * 1.8:
			continue
		if host_of(b).is_empty():
			continue
		return project(p) - project(b.centre) + body_px(b)
	return project(p)


## The body under screen point `s` (a planet's id, or a cruiser's
## "cruiser:<planet>"), or "". A cruiser's badge is drawn over the planets, so
## it wins where they overlap.
func body_at(s: Vector2) -> String:
	for c in cruisers + stations:
		var half := badge_half(c) + Vector2.ONE * 3.0
		if Rect2(cruiser_at(c) - half, half * 2.0).has_point(s):
			return str(c.id)
	var best := ""
	var best_d := INF
	for b in bodies:
		var d := s.distance_to(body_px(b)) - disc_px(b)
		if d < HIT and d < best_d:
			best_d = d
			best = str(b.id)
	return best


## Half a cruiser's or a station's badge, px.
func badge_half(c: Dictionary) -> Vector2:
	if str(c.get("id", "")).begins_with("station:"):
		return GlobeView.station_badge_half(CRUISER_R)
	return GlobeView.cruiser_badge_half(CRUISER_R)


## Where a cruiser's (or a station's) badge is drawn: where it really is, or
## pushed straight out from its planet's centre till it clears the disc (and ring)
## when the chart is too small to part them.
func cruiser_at(c: Dictionary) -> Vector2:
	var real := chart_point(c.pos)
	for b in bodies:
		if str(b.id) != str(c.planet):
			continue
		var centre := body_px(b)
		var clear := disc_px(b) * maxf(1.0, float((b.ring as Dictionary).get("outer", 1.0))) \
			+ badge_half(c).x + CRUISER_GAP
		var off := real - centre
		if off.length() >= clear:
			return real
		var d := off.normalized() if off.length() > 0.5 else Vector2.RIGHT
		return centre + d * clear
	return real


# ------------------------------------------------------------------ input

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if Time.get_ticks_msec() >= hold_until:
				zoom_in(mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if Time.get_ticks_msec() >= hold_until:
				zoom_out(ZOOM_STEP, mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press = mb.position
				_dragged = false
			else:
				if not _dragged and _press != Vector2.INF:
					var id := body_at(mb.position)
					if id != "":
						body_clicked.emit(id)
				_press = Vector2.INF
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _press != Vector2.INF and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
			if _dragged or mm.position.distance_to(_press) > DRAG:
				_dragged = true
				pan -= mm.relative / scale_px()
		var h := body_at(mm.position)
		if h != hover:
			hover = h
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_ARROW
		queue_redraw()
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and hover != "":
		hover = ""
		queue_redraw()
	elif what == NOTIFICATION_RESIZED and zoom == 1.0:
		pan = home_pan()


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	var lk := look()
	draw_rect(Rect2(Vector2.ZERO, size), Color(str(lk.get("space", "#07070b"))))
	var sa := float(lk.get("star_alpha", 0.35))
	for st in _stars:
		draw_rect(Rect2(Vector2(st.x * size.x, st.y * size.y), Vector2.ONE * (1.0 + float(st.z > 0.9))), Color(1, 1, 1, sa * st.z))
	var ink := GlobeView.ink_color()
	var font := get_theme_default_font()
	_draw_orbits(Color(ink, float(lk.get("orbit_alpha", 0.2))))
	if sun.is_finite():
		var sl: Dictionary = lk.get("sun", {})
		var sr := float(sl.get("radius_px", 9.0))
		var sc := sun_color if sun_color.a > 0.0 else Color(str(sl.get("color", "#ffd88a")))
		draw_circle(project(sun), sr * 1.9, Color(sc, float(sl.get("glow_alpha", 0.18))))
		draw_circle(project(sun), sr, sc)
	var t := GlobeView.pulse()
	var goal_col := Color(str(GlobeMap.look().get("goal", {}).get("color", "#ffd84a")))
	for b in bodies:
		var at := body_px(b)
		var r := disc_px(b)
		if not Rect2(Vector2.ZERO, size).grow(r * 3.0).has_point(at):
			continue
		_draw_body(at, r, b, ink)
		if str(b.id) == goal:
			draw_arc(at, r + 6.0 + 8.0 * (1.0 - t), 0.0, TAU, 48, Color(goal_col, 0.3 + 0.6 * t), 2.0, true)
		if str(b.id) == hover:
			draw_arc(at, r + 4.0, 0.0, TAU, 48, Color(ink, 0.9), 1.5, true)
		var above := beside_dir(b).y < 0.0 and not host_of(b).is_empty()   # beside its host and above it: its name on top, off the host
		_draw_name(at + Vector2(0, -r - 24.0 if above else r + 15.0), b, font, str(b.id) == hover)
	for c in cruisers + stations:
		_draw_cruiser(c, t, goal_col, ink, font)
	for o in others:
		var at := chart_point(o.pos)
		var col := NetSession.mark_color()
		draw_circle(at, 5.0, col)
		draw_arc(at, 5.0, 0.0, TAU, 24, Color(0, 0, 0, 0.9), 1.5, true)
		if font != null:
			draw_string_outline(font, at + Vector2(10, 5), str(o.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color.BLACK)
			draw_string(font, at + Vector2(10, 5), str(o.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
	if player != Vector3.INF:
		_draw_player(chart_point(player), t)


## A cruiser's or a station's badge (lit while hovered), the waypoint's ring when it leads
## there, a fine line to where it really is when pushed clear of its planet, and,
## hovered, its name and a line saying where it is and who holds it.
func _draw_cruiser(c: Dictionary, t: float, goal_col: Color, ink: Color, font: Font) -> void:
	var at := cruiser_at(c)
	var real := chart_point(c.pos)
	if not Rect2(Vector2.ZERO, size).grow(40.0).has_point(at):
		return
	var col: Color = c.get("color", Color("#e0573a"))
	var hot := str(c.id) == hover
	var half := badge_half(c)
	if at.distance_to(real) > 1.0:
		draw_line(real, at - (at - real).normalized() * half.x, Color(col, 0.55), 1.0, true)
		draw_circle(real, 1.5, Color(col, 0.8))
	if str(c.id) == goal:
		draw_arc(at, half.x + 5.0 + 8.0 * (1.0 - t), 0.0, TAU, 40, Color(goal_col, 0.3 + 0.6 * t), 2.0, true)
	if str(c.id).begins_with("station:"):
		GlobeView.draw_station_badge(self, at, col.lightened(0.3) if hot else col, CRUISER_R)
	else:
		GlobeView.draw_cruiser_badge(self, at, col.lightened(0.3) if hot else col, CRUISER_R)
	if hot:
		draw_rect(Rect2(at - half, half * 2.0).grow(3.0), Color(ink, 0.9), false, 1.0)
		if font != null:
			_tag(at + Vector2(0, -half.y - 25.0), str(c.get("label", "")), font, 13, Color(0.96, 0.92, 0.84))
			_tag(at + Vector2(0, -half.y - 6.0), str(c.get("status", "")), font, 11, Color(col.lightened(0.25), 0.95))


## A faint circle round the planet each one is near, through it (seen from above).
func _draw_orbits(col: Color) -> void:
	for b in bodies:
		var near := str(b.get("near", ""))
		if near == "" or not host_of(b).is_empty():     # drawn beside its host: its orbit is the host's
			continue
		if near == (sun_name if sun_name != "" else PlanetGen.sun_id()):
			if sun.is_finite():
				_orbit(project(sun), project(sun).distance_to(body_px(b)), col)
			continue
		for p in bodies:
			if str(p.id) == near:
				var c := body_px(p)
				_orbit(c, c.distance_to(body_px(b)), col)


## A dashed circle (every other stroke) of r px round c.
func _orbit(c: Vector2, r: float, col: Color) -> void:
	var n := clampi(int(r * 0.25), 48, 256)
	for k in n:
		if k % 2 == 0:
			draw_arc(c, r, TAU * k / n, TAU * (k + 1) / n, 3, col, 1.0, true)


## A planet: its disc in its colour, lit from the top left, its rim in its dark
## colour (the lava moon's glows), the ringed giant's bands and ring.
func _draw_body(at: Vector2, r: float, b: Dictionary, ink: Color) -> void:
	if not (b.get("field", {}) as Dictionary).is_empty():
		_draw_field(at, r, b)
		return
	var col: Color = b.color
	var dark: Color = b.dark
	var ring: Dictionary = b.get("ring", {})
	var tilt := float(look().get("ring_tilt", 0.32))
	var ring_pts := func(k: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 49:
			var a := TAU * i / 48.0
			pts.append(at + Vector2(cos(a) * r * k, sin(a) * r * k * tilt).rotated(-0.35))
		return pts
	var ring_col := Color(str(ring.get("color", "#e8d6c0"))) if not ring.is_empty() else Color.WHITE
	var ring_ks: Array = []
	if not ring.is_empty():
		var inner := float(ring.get("inner", 1.4))
		var outer := float(ring.get("outer", 2.4))
		for i in 4:
			ring_ks.append(lerpf(inner, outer, i / 3.0))
		for k in ring_ks:                      # the back half, behind the ball
			var pts: PackedVector2Array = ring_pts.call(k)
			draw_polyline(pts.slice(24, 49), Color(ring_col, 0.55), 1.5, true)
	draw_circle(at, r + 1.5, Color(0, 0, 0, 0.8))
	draw_circle(at, r, col)
	if float(b.get("bands", 0.0)) > 0.0 and r > 6.0:
		var n := mini(int(b.bands * 0.5), int(r / 3.0))
		for i in n:
			var y := -r + (i + 0.5) * 2.0 * r / n
			var w := sqrt(maxf(r * r - y * y, 0.0))
			if i % 2 == 0:
				draw_line(at + Vector2(-w, y), at + Vector2(w, y), Color(dark, 0.22), 2.0 * r / n * 0.6)
	draw_circle(at + Vector2(-0.28, -0.28) * r, r * 0.55, Color(col.lightened(0.35), float(look().get("highlight", 0.28))))
	draw_arc(at, r - 0.75, PI * 0.05, PI * 1.05, 48, Color(0, 0, 0, 0.35), maxf(r * 0.35, 1.5), true)   # the night side, lower right
	draw_arc(at, r, 0.0, TAU, 64, Color(dark, 0.9), 1.5, true)
	if not ring.is_empty():
		for k in ring_ks:                      # the front half, over it
			var pts: PackedVector2Array = ring_pts.call(k)
			draw_polyline(pts.slice(0, 25), Color(ring_col, 0.75), 1.5, true)


## An asteroid field: a faint haze, its spiral arms of rocks round its dock (the
## very rocks its scene lays out once big enough and laid out, FieldRocks; else
## a few rocks an arm along the same spirals), all in one triangle array.
func _draw_field(at: Vector2, r: float, b: Dictionary) -> void:
	var fl: Dictionary = look().get("field", {})
	var sc: Dictionary = b.field
	var rock: Color = b.color
	var dark: Color = b.dark
	draw_circle(at, r, Color(Color(str(fl.get("haze", "#a27c64"))), float(fl.get("haze_alpha", 0.1))))
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var id := str(b.id)
	var real: Array = []
	if r >= float(fl.get("real_px", 60.0)):
		FieldRocks.prepare(id)                    # on a worker; drawn once it is laid out
		if FieldRocks.is_ready(id):
			real = FieldRocks.cached(id).get("rocks", [])
	var view := Rect2(Vector2.ZERO, size).grow(4.0)
	if not real.is_empty():
		var k := r / float(b.radius)              # metres to px (the scene's xz is the chart's)
		for rk in real:
			var c: Vector3 = rk.c
			var p := at + Vector2(c.x, c.z) * k
			if not view.has_point(p):
				continue
			var shade := clampf(0.5 + c.y / 400.0, 0.15, 1.0)
			_rock(pts, cols, p, maxf(float(rk.r) * k, 1.0), dark.lerp(rock.lightened(0.15), shade), hash(rk.get("id", "")))
	else:
		var arms := maxi(int(sc.get("arms", 3)), 1)
		var growth := maxf(float(sc.get("growth", 0.3063)), 0.05)
		var from := float(fl.get("glyph_from", 0.12))
		var n := int(fl.get("glyph_dots", 9))
		var span := log(1.0 / from) / growth       # radians from the dock to the rim
		for k in arms:
			var th0 := deg_to_rad(float(sc.get("start_deg", 0.0))) + TAU * k / arms
			for i in n:
				var f := float(i + 1) / n
				var th := th0 + span * f
				var d := from * exp(growth * (th - th0)) * 0.92
				var p := at + Vector2(cos(th), sin(th)) * d * r
				_rock(pts, cols, p, maxf(r * (0.035 + 0.05 * f), 1.2), dark.lerp(rock.lightened(0.15), 0.4 + 0.6 * f), k * 31 + i)
	if not pts.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array(), pts, cols)
	draw_circle(at, clampf(r * 0.03, 2.0, 6.0), Color(str(fl.get("dock", "#c9a227"))))


## One rock: a lumpy pentagon of radius `rad` px at `p`, turned by `salt`.
static func _rock(pts: PackedVector2Array, cols: PackedColorArray, p: Vector2, rad: float, col: Color, salt: int) -> void:
	var turn := float(salt % 628) * 0.01
	var ring: Array = []
	for j in 5:
		var a := turn + TAU * j / 5.0
		ring.append(p + Vector2(cos(a), sin(a)) * rad * (0.75 + 0.25 * float((salt >> j) & 1)))
	for j in 3:
		pts.append_array([ring[0], ring[j + 1], ring[j + 2]])
		for q in 3:
			cols.append(col)


## A planet's name under it, its kind under that; hovered: how far it is from you.
func _draw_name(at: Vector2, b: Dictionary, font: Font, hot: bool) -> void:
	if font == null:
		return
	var lk := look()
	var col := Color(str(lk.get("label", "#e8dcc0")))
	var title := str(b.label)
	if str(b.id) == here:
		title = GlobeMap.line("system_here") % title
	_text(at, title, font, 14, col if not hot else Color.WHITE)
	var sub := str(b.get("kind", ""))
	if hot and player != Vector3.INF and str(b.id) != here:
		var d := maxf(player.distance_to(b.centre) - float(b.radius), 0.0) / 1000.0
		sub = GlobeMap.line("system_away") % [sub, d]
	if sub != "":
		_text(at + Vector2(0, 15), sub, font, 12, Color(col, float(lk.get("kind_alpha", 0.6))))


func _text(at: Vector2, s: String, font: Font, fs: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := Vector2(clampf(at.x - w * 0.5, 4.0, maxf(size.x - w - 4.0, 4.0)), at.y)
	draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.9))
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _tag(at: Vector2, s: String, font: Font, fs: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := Vector2(clampf(at.x - w * 0.5, 4.0, maxf(size.x - w - 4.0, 4.0)), maxf(at.y, fs + 4.0))
	draw_rect(Rect2(p + Vector2(-4, -fs - 1), Vector2(w + 8, fs + 7)), Color(0, 0, 0, 0.7))
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## You: the globe's green triangle, pointing the way you look.
func _draw_player(at: Vector2, t: float) -> void:
	var col := Color(str(GlobeMap.look().get("player", {}).get("color", "#4dff88")))
	draw_circle(at, 12.0 + 4.0 * t, Color(col, 0.12 + 0.12 * t))
	draw_arc(at, 12.0 + 4.0 * t, 0.0, TAU, 32, Color(col, 0.5 + 0.4 * t), 1.5, true)
	var fwd := heading.normalized() if heading.length() > 0.001 else Vector2.UP
	var side := Vector2(-fwd.y, fwd.x)
	var r := 8.0 + 1.5 * t
	var pts := PackedVector2Array([at + fwd * r * 1.45, at - fwd * r * 0.75 + side * r * 0.7, at - fwd * r * 0.75 - side * r * 0.7])
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0, 0.9), 1.5, true)
