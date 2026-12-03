class_name GlobeView
extends Control
## The F11 Map page's globe: the planet as a ball seen from space, with a small
## icon at every place that stays put (GlobeMap.pins), you (a green triangle
## pointing the way the camera looks) and the waypoint, both pulsing. The
## waypoint flashes the pin it is at, or, out where no pin is (a drop in the
## desert, a marked spot), shows as its own marker. No people that move, but the
## other LAN players (`others`), on foot or in their ship (straight down on the
## ground under it, even out in space): a blue dot each, named; a click on one
## makes them the waypoint. Vehicles are pins too (GlobeMap.vehicle_pins: yours
## and the enemy's ships and speeders, a "ship" or "speeder" shape), put where
## they are now each time the page moves them; one as the waypoint is followed.
##
## Drag turns it, the wheel or the + / - buttons in its top left zoom; past the
## whole ball the wheel out goes on up to the star system (`zoomed_out`: one map
## from a rock on the ground out to the galaxy). Zoomed in, a
## place opens into what is in it (`details`): the town's and every location's
## buildings as their footprints from above, and its stops as icons with their
## names (the port's pin hides once the town shows, a ranch's stands show once the
## ranch does). Mountains, spires and boulders (`marks`) show as rock icons, the
## small ones only zoomed in. Hover names a pin; a click sets the
## waypoint there (`pin_clicked`), a click on bare ground drops a marked spot
## (`spot_clicked`). Every icon is a silhouette (MapIcons, content/look/map_icons.json)
## in its role's colour (content/look/map.json), all drawn in one batch a paint.
## `fit` zooms to a place (the page opens on the town that way when you are in it).
##
## No icon covers another (_layout, map.json "declutter"): each paint lays them
## out in order of how much they matter, and one that would land on another is
## nudged a little aside, or left off until you zoom in far enough for it.
##
## Under the grid, faintly, the ground itself (`ground`, a GlobeTerrain bake of the
## ball's own heights): dunes, craters and mesas where they really are, lit from the
## top left. Until the bake is done the ball is the plain "sea" colour.
##
## Orthographic: a place's direction from the planet's centre (map coordinates,
## GlobeMap.dir) is turned by the view (yaw about the screen's vertical, then
## pitch) and drawn where it lands; the half facing away is not drawn.

signal pin_clicked(pin: Dictionary)
signal spot_clicked(map: Vector2)
signal zoomed_out                        ## the wheel out with the whole ball shown (up to the star system)

const ZOOM_MIN := 1.0
const ZOOM_MAX := 48.0
const ZOOM_STEP := 1.25
const BUTTON_STEP := 2.0                 ## how far one press of the + / - buttons zooms
const ZOOM_SNAP_PX := 80.0               ## the wheel in this near a place (px) heads into it (zoom_place)
const HIT := 11.0                        ## px: how near a click has to land on a pin
const DRAG := 4.0                        ## px: further than this and a press is a drag, not a click
const PITCH_MAX := 1.45
## Turns the map's frame (the port at +Y) so the port faces the viewer and map -z is up.
const FACE := Basis(Vector3.RIGHT, PI / 2.0)
const GroundShader := preload("res://src/systems/look/shaders/globe_ground.gdshader")
const MapIcons := preload("res://src/ui/map_icons.gd")
const MAX_PX_PER_M := 6.0                ## the deepest zoom: a metre this many pixels

var pins: Array = []:                   ## GlobeMap.pins
	set(v):
		pins = v
		_layout_key = []
var shapes: Array = []                  ## GlobeMap.station_shapes: a sealed station's domes, pit and tunnels
var radius_m := 5000.0                  ## the planet's radius (m)
var town_zoom := 14.0                   ## zoom past which the town's stops show instead of the port (no `details` town)
var details: Array = []                 ## GlobeMap.town_details + place_details: footprints that show zoomed in
var marks: Array = []:                  ## GlobeMap.terrain_marks: mountains, spires, boulders
	set(v):
		marks = v
		_mark_dirs = PackedVector3Array()
var _mark_dirs := PackedVector3Array()  ## each mark's direction from the centre (made on the first paint)
var _fit_to := {}                       ## the last fit, kept until you zoom or drag: { map, extent, fill, min_px }
var _fit_size := Vector2.ZERO           ## the size it was last fitted at (a resize fits again)
var selected := ""                      ## the waypoint's pin id ("" = none)
var yaw := 0.0
var pitch := 0.0
var zoom := 1.0
var hold_until := 0                     ## msec: the wheel does nothing till then (just arrived from another level)
var hover := -1                         ## index into pins under the mouse, -1 = none
var spot := Vector2.INF                 ## a marked spot's map position (drawn as a ring)
var player := Vector2.INF               ## where you are (map x, z), INF = not on this planet
var heading := Vector2.ZERO             ## the way you look, a map-space direction (ZERO = none)
var goal_pin := ""                      ## the pin the F11 map's waypoint is on (it flashes), "" = none
var others: Array = []                  ## LAN: the other players, on foot or in a ship, [{ id, map (x, z), name }]
var goal := Vector2.INF                 ## where the pointer is otherwise (map x, z): the nearest pin
										## showing within its arrive distance flashes, else its own marker
var ground: GlobeTerrain = null         ## the ball's ground, drawn under the grid once baked
var terrain: Dictionary = {}            ## how the ground is tinted (GlobeMap.terrain_look), {} = map.json's "terrain"

var _ground_layer: Control              ## draws `ground` behind this control's own lines and pins

var _placed := {}                       ## pin index -> where its icon is drawn (_layout); not in it = left off this paint
var _placed_marks: Array = []           ## [[mark index, at, r]]: the rock icons drawn (_layout)
var _taken := {}                        ## the layout's grid: Vector2i cell -> [[centre, r]] of the icons laid out
var _layout_key: Array = []             ## what the layout was made for (the view, the waypoint, you): [] = make it again

const CELL := 24.0                      ## px: the layout grid's cells
## The order icons claim their room in (lower first), after you, the other
## players, the waypoint's pin and the goal marker: the vehicles, then the places
## out in the world, then a town's or a ranch's stops, then the rock.
const PLACE_ORDER := ["port", "station", "home_ranch", "remnant_outpost", "village", "outpost", "barge", "droid_merchant_outpost",
	"mechanic", "speeder_stall", "post", "race", "wreck", "camp", "bay", "barracks", "homes", "dome", "speeders"]
const STOP_ORDER := ["cantina", "cantina_owner", "barracks", "ship_dealer", "droids", "food", "gear", "fence", "garment", "keeper", "free_stall"]

var _press := Vector2.INF
var _dragged := false


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(220, 220)
	_ground_layer = Control.new()
	_ground_layer.name = "Ground"
	_ground_layer.show_behind_parent = true
	_ground_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground_layer.visible = false
	_ground_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = GroundShader
	_ground_layer.material = mat
	_ground_layer.draw.connect(func(): _ground_layer.draw_rect(Rect2(Vector2.ZERO, _ground_layer.size), Color.WHITE))
	add_child(_ground_layer)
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


## Pulse while the page shows: you and the waypoint. Finish the ground's bake.
func _process(_dt: float) -> void:
	if GlobeTerrain.busy():
		GlobeTerrain.poll_all()
		if ground != null and ground.texture != null and not _ground_layer.visible:
			queue_redraw()
	if is_visible_in_tree() and (player != Vector2.INF or goal_pin != "" or goal != Vector2.INF or not others.is_empty()):
		queue_redraw()


func _exit_tree() -> void:
	GlobeTerrain.finish_all()


## 0..1..0 about once a second.
static func pulse() -> float:
	return 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 1.1)


func view() -> Basis:
	return Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, yaw) * FACE


## Pixels per unit of the ball's radius.
func scale_px() -> float:
	return (minf(size.x, size.y) * 0.5 - 10.0) * zoom


## Screen position of map (x, z) and whether it faces the viewer: Vector3(x, y, facing).
func project(map: Vector2) -> Vector3:
	var v := view() * GlobeMap.dir(map, radius_m)
	var p := size * 0.5 + Vector2(v.x, -v.y) * scale_px()
	return Vector3(p.x, p.y, v.z)


## The map (x, z) under a screen point, or INF off the ball.
func unproject(p: Vector2) -> Vector2:
	var q := (p - size * 0.5) / scale_px()
	var r2 := q.length_squared()
	if r2 > 1.0:
		return Vector2.INF
	var v := Vector3(q.x, -q.y, sqrt(1.0 - r2))
	return GlobeMap.dir_map(view().inverse() * v, radius_m)


## Turn the globe so map (x, z) faces the viewer.
func focus(map: Vector2) -> void:
	var d := FACE * GlobeMap.dir(map, radius_m)
	yaw = -atan2(d.x, d.z)
	pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -PITCH_MAX, PITCH_MAX)
	queue_redraw()


## Which pins show at this zoom: the port's stops only once the town shows (its
## footprints big enough on screen, else past town_zoom), the port's own pin only
## until then; a ranch's stands once that ranch shows.
func shown(pin: Dictionary) -> bool:
	if bool(pin.get("town", false)):
		return town_open()
	if str(pin.get("kind", "")) == "port":
		return not town_open()
	if pin.has("detail"):
		return place_open(_place_by_id(str(pin.detail)))
	return true


## Pixels per metre on the ground at this zoom.
func px_per_m() -> float:
	return scale_px() / maxf(radius_m, 1.0)


## Whether the town's stops show: it is big enough on screen to tell them apart.
func town_open() -> bool:
	var t := _place_by_id("town")
	return place_open(t) if not t.is_empty() else zoom >= town_zoom


## Whether a place (a `details` entry) is big enough on screen for its stops
## (map.json "details" stops_px; `key` "show_px" for its footprints).
func place_open(place: Dictionary, key := "stops_px") -> bool:
	if place.is_empty():
		return false
	var d: Dictionary = GlobeMap.look().get("details", {})
	return float(place.extent) * 2.0 * px_per_m() >= float(d.get(key, 230.0 if key == "stops_px" else 60.0))


func _place_by_id(id: String) -> Dictionary:
	for p in details:
		if str(p.get("id", "")) == id:
			return p
	return {}


## The deepest zoom: a metre MAX_PX_PER_M pixels, and never shallower than ZOOM_MAX.
func zoom_max() -> float:
	var base := maxf(minf(size.x, size.y) * 0.5 - 10.0, 1.0)
	return maxf(ZOOM_MAX, MAX_PX_PER_M * radius_m / base)


## Zoom so a place `extent_m` either side of map (x, z) fills `fill` of the view
## (and is at least `min_px` across, so its stops show), and turn to it. Before the
## control has a size, done on its first paint; done again if it is resized before
## you zoom or drag it yourself.
func fit(map: Vector2, extent_m: float, fill := 0.75, min_px := 0.0) -> void:
	_fit_to = { "map": map, "extent": extent_m, "fill": fill, "min_px": min_px }
	if size.x < 2.0 or size.y < 2.0:
		return
	_fit_size = size
	var base := maxf(minf(size.x, size.y) * 0.5 - 10.0, 1.0)
	var ext := maxf(extent_m, 1.0)
	var z := minf(size.x, size.y) * 0.5 * fill * radius_m / (ext * base)
	z = maxf(z, min_px * radius_m / (2.0 * ext * base))
	zoom = clampf(z, ZOOM_MIN, zoom_max())
	focus(map)


## The pin index nearest screen point `p` (within HIT px), or -1.
## Once laid out, only the icons drawn count, where they are drawn.
func pin_at(p: Vector2) -> int:
	var best := -1
	var best_d := HIT
	var laid := not _layout_key.is_empty()
	for i in pins.size():
		var at: Vector2
		if laid:
			if not _placed.has(i):
				continue
			at = _placed[i]
		else:
			if not shown(pins[i]):
				continue
			var s := project(pins[i].map)
			if s.z <= 0.0:
				continue
			at = Vector2(s.x, s.y)
		var d := p.distance_to(at)
		if d < best_d:
			best_d = d
			best = i
	return best


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if Time.get_ticks_msec() >= hold_until:
				zoom_in(mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if Time.get_ticks_msec() >= hold_until:
				zoom_out(ZOOM_STEP)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press = mb.position
				_dragged = false
			else:
				if not _dragged and _press != Vector2.INF:
					click(mb.position)
				_press = Vector2.INF
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _press != Vector2.INF and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
			if _dragged or mm.position.distance_to(_press) > DRAG:
				_dragged = true
				_fit_to = {}
				yaw += mm.relative.x / scale_px()
				pitch = clampf(pitch + mm.relative.y / scale_px(), -PITCH_MAX, PITCH_MAX)
		var h := pin_at(mm.position)
		if h != hover:
			hover = h
		queue_redraw()
		accept_event()


## The place (a `details` entry: the town, a ranch...) the wheel in at screen
## point `at` heads for: the nearest facing one within reach of it (zoom_snap_px,
## or the place's own size on screen), {} = none (off the ball too).
func zoom_place(at: Vector2) -> Dictionary:
	if unproject(at) == Vector2.INF:
		return {}
	var best := {}
	var best_d := INF
	for place in details:
		var s := project(place.center)
		if s.z <= 0.0:
			continue
		var d := at.distance_to(Vector2(s.x, s.y))
		if d < maxf(ZOOM_SNAP_PX, float(place.extent) * px_per_m() * 1.2) and d < best_d:
			best_d = d
			best = place
	return best


## The zoom at which a place's stops show (place_open), never past zoom_max().
func open_zoom(place: Dictionary) -> float:
	var d: Dictionary = GlobeMap.look().get("details", {})
	var base := maxf(minf(size.x, size.y) * 0.5 - 10.0, 1.0)
	var z := float(d.get("stops_px", 230.0)) * radius_m / (2.0 * maxf(float(place.extent), 1.0) * base)
	return clampf(z, ZOOM_MIN, zoom_max())


## The wheel in at screen point `at`: down into the town (or whatever place it
## points at, zoom_place), each step zooming in and turning the ball a share of the
## way to it, so it is in the middle just as its stops show; past that, or with no
## place near, zoom in about the mouse (the ground under it stays under it).
func zoom_in(at: Vector2, step := ZOOM_STEP) -> void:
	var place := zoom_place(at)
	if not place.is_empty():
		var z_open := open_zoom(place)
		if zoom < z_open * 0.999:
			var steps := maxf(ceilf(log(z_open / zoom) / log(step) - 0.001), 1.0)
			var mid_map := unproject(size * 0.5)
			set_zoom(minf(zoom * step, z_open))
			if mid_map != Vector2.INF:
				var d := GlobeMap.dir(mid_map, radius_m).slerp(GlobeMap.dir(place.center, radius_m), 1.0 / steps)
				focus(GlobeMap.dir_map(d, radius_m))
			else:
				focus(place.center)
			return
	var z := clampf(zoom * step, ZOOM_MIN, zoom_max())
	var mid := size * 0.5
	var to := unproject(mid + (at - mid) * (1.0 - zoom / z))
	set_zoom(z)
	if to != Vector2.INF:
		focus(to)


## Zoom out a step, or, with the whole ball already shown, up to the star system.
func zoom_out(step := BUTTON_STEP) -> void:
	if zoom <= ZOOM_MIN + 0.001 and zoomed_out.get_connections().size() > 0:
		zoomed_out.emit()
	else:
		set_zoom(zoom / step)


func set_zoom(z: float) -> void:
	_fit_to = {}
	zoom = clampf(z, ZOOM_MIN, zoom_max())
	queue_redraw()


## A click at screen point `p`: another player or a pin sets the waypoint, bare
## ground marks a spot.
func click(p: Vector2) -> void:
	for o in others:
		var s := project(o.map)
		if s.z > 0.0 and p.distance_to(Vector2(s.x, s.y)) < HIT:
			pin_clicked.emit({ "id": "player_%d" % int(o.id), "kind": "player", "label": str(o.name),
				"target": "player:%d" % int(o.id), "map": o.map, "arrive": NetSession.n("waypoint_arrive_m", 10.0) })
			return
	var i := pin_at(p)
	if i >= 0:
		pin_clicked.emit(pins[i])
		return
	var m := unproject(p)
	if m != Vector2.INF:
		spot_clicked.emit(m)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and hover != -1:
		hover = -1
		queue_redraw()


# ------------------------------------------------------------------ drawing

## The globe's own lines (map.json "ink"; null = the player's HUD colour).
static func ink_color() -> Color:
	var c = GlobeMap.look().get("ink", null)
	return Color(str(c)) if c != null else RetroUI.accent


func _draw() -> void:
	if not _fit_to.is_empty() and _fit_size != size and size.x >= 2.0 and size.y >= 2.0:
		fit(_fit_to.map, float(_fit_to.extent), float(_fit_to.fill), float(_fit_to.min_px))
	var lk := GlobeMap.look()
	var c := size * 0.5
	var r := scale_px()
	var ink := ink_color()
	if not _draw_ground(lk):
		draw_circle(c, r, Color(str(lk.get("sea", "#141009"))))
	_draw_grid(Color(ink, float(lk.get("grid_alpha", 0.14))))
	draw_arc(c, r, 0.0, TAU, 128, Color(ink, float(lk.get("rim_alpha", 0.85))), 1.5, true)
	_draw_station(lk.get("station", {}), ink)
	var batch := MapIcons.Batch.new()
	_draw_details(batch, lk.get("details", {}))
	batch.flush(self)
	var font := get_theme_default_font()
	var fs := 13
	var flash := goal_pin_now()
	var pin_r := float(lk.get("pin_size", 6.0))
	var sp: Array = lk.get("details", {}).get("stop_px", [3.5, 7.0])
	var stop_r := clampf(px_per_m() * float(lk.get("details", {}).get("stop_scale", 3.5)), float(sp[0]), float(sp[1]))
	_layout(flash, pin_r, stop_r)
	_draw_leaders(pin_r, stop_r)
	_draw_marks(batch)
	var named_stops: Array = []         # [at, pin] of the town's and ranches' stops showing, for their names
	var rides: Array = []               # [at, pin, flashing, hot] of the vehicles, drawn over the rest
	for i in pins.size():
		if not _placed.has(i):
			continue
		var pin: Dictionary = pins[i]
		var at: Vector2 = _placed[i]
		if vehicle_icon(pin) != "":
			rides.append([at, pin, i == flash, i == hover])
			continue
		_draw_hold(at, pin, font)
		var stop := bool(pin.get("town", false)) or pin.has("detail")
		var pr := stop_r if stop else pin_r
		if i == flash:
			_draw_flash(batch, at, pin, pr)
		else:
			_draw_pin(batch, at, pin, i == hover, pr)
		if (bool(pin.get("town", false)) or pin.has("detail")) and i != hover:
			named_stops.append([at, pin])
	batch.flush(self)
	for v in rides:
		_draw_vehicle(v[0], v[1], v[2], v[3])
	_draw_stop_names(named_stops, font, lk.get("details", {}))
	var mark := goal if goal != Vector2.INF and flash < 0 else (spot if selected == "spot" else Vector2.INF)
	if mark != Vector2.INF:
		var s := project(mark)
		if s.z > 0.0:
			_draw_goal(Vector2(s.x, s.y))
	for o in others:
		var s := project(o.map)
		if s.z > 0.0:
			_draw_other(Vector2(s.x, s.y), str(o.name), font)
	if player != Vector2.INF:
		var s := project(player)
		if s.z > 0.0:
			_draw_player(Vector2(s.x, s.y))
	# the hovered (else the waypoint's) pin's name, on a dark tag over it
	var named := hover
	if named < 0:
		for i in pins.size():
			if (i == flash or str(pins[i].id) == selected) and _placed.has(i):
				named = i
	if named >= 0 and font != null and _placed.has(named):
		var s: Vector2 = _placed[named]
		if Rect2(Vector2.ZERO, size).grow(16.0).has_point(s):
			var text := str(pins[named].label)
			if str(pins[named].get("status", "")) != "":
				text += " - " + str(pins[named].status)
			if str(pins[named].kind) == "station":
				text += "  ·  " + GlobeMap.line("station_open")
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var lift := 24.0 if str(pins[named].kind) == "station" else 14.0     # over the station's badge
			var at := Vector2(clampf(s.x - w * 0.5, 4.0, size.x - w - 4.0), maxf(s.y - lift, fs + 4.0))
			draw_rect(Rect2(at + Vector2(-4, -fs - 1), Vector2(w + 8, fs + 7)), Color(0, 0, 0, 0.7))
			draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.96, 0.92, 0.84))


## A sealed station's outline (shapes): each dome and the pit a faint disc with a
## rim, each tunnel a band between them. Only once a dome is big enough to see.
func _draw_station(sk: Dictionary, ink: Color) -> void:
	if shapes.is_empty():
		return
	var px_per_m := scale_px() / radius_m
	var fill := Color(ink, float(sk.get("fill", 0.08)))
	var edge := Color(ink, float(sk.get("line", 0.7)))
	for sh in shapes:
		if str(sh.kind) == "tunnel":
			var a := project(sh.a)
			var b := project(sh.b)
			if a.z > 0.0 and b.z > 0.0:
				draw_line(Vector2(a.x, a.y), Vector2(b.x, b.y), edge, maxf(1.5, float(sh.w) * px_per_m), true)
			continue
		if float(sh.r) * 2.0 * px_per_m < float(sk.get("min_px", 6.0)):
			continue
		var pts := PackedVector2Array()
		for k in 25:
			var a := TAU * k / 24.0
			var s := project((sh.map as Vector2) + Vector2(cos(a), sin(a)) * float(sh.r))
			if s.z <= 0.0:
				pts.clear()
				break
			pts.append(Vector2(s.x, s.y))
		if pts.size() < 3:
			continue
		draw_colored_polygon(pts, fill)
		draw_polyline(pts, edge, 1.5 if str(sh.kind) == "dome" else 1.0, true)


## The baked ground on the ball, under everything else; false while there is none.
func _draw_ground(lk: Dictionary) -> bool:
	var ready := ground != null and ground.texture != null
	_ground_layer.visible = ready
	if not ready:
		return false
	var t: Dictionary = terrain if not terrain.is_empty() else lk.get("terrain", {})
	var mat := _ground_layer.material as ShaderMaterial
	mat.set_shader_parameter("ground", ground.texture)
	mat.set_shader_parameter("centre", size * 0.5)
	mat.set_shader_parameter("radius_px", scale_px())
	mat.set_shader_parameter("view", view())
	mat.set_shader_parameter("slope_max", GlobeTerrain.SLOPE)
	mat.set_shader_parameter("relief", float(t.get("relief", 4.0)))
	mat.set_shader_parameter("shade", float(t.get("shade", 0.06)))
	mat.set_shader_parameter("texel_px", scale_px() * TAU / ground.size.x)
	var fade: Array = t.get("fade_px", [4.0, 12.0])
	mat.set_shader_parameter("fade_px", Vector2(float(fade[0]), float(fade[1])))
	for k in ["low", "high", "rock"]:
		mat.set_shader_parameter(k, Color(str(t.get(k, lk.get("sea", "#141009")))))
	return true


## Latitude and longitude lines every 30 degrees round the globe's own axis.
func _draw_grid(col: Color) -> void:
	var v := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, yaw)
	var c := size * 0.5
	var r := scale_px()
	var lines: Array = []
	for lat_i in range(-2, 3):
		var lat := deg_to_rad(lat_i * 30.0)
		var ring: Array = []
		for k in 73:
			var lon := TAU * k / 72.0
			ring.append(Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon)))
		lines.append(ring)
	for lon_i in 12:
		var lon := deg_to_rad(lon_i * 30.0)
		var arc: Array = []
		for k in 37:
			var lat := -PI / 2.0 + PI * k / 36.0
			arc.append(Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon)))
		lines.append(arc)
	for pts in lines:
		var run := PackedVector2Array()
		for u in pts:
			var w: Vector3 = v * u
			if w.z > 0.0:
				run.append(c + Vector2(w.x, -w.y) * r)
			elif run.size() > 0:
				if run.size() > 1:
					draw_polyline(run, col, 1.0, true)
				run = PackedVector2Array()
		if run.size() > 1:
			draw_polyline(run, col, 1.0, true)


func _draw_pin(batch, at: Vector2, pin: Dictionary, hot: bool, r: float) -> void:
	var lk := GlobeMap.look()
	var p := pin_look(pin)
	var size_px := r * (1.3 if hot else 1.0)
	if str(pin.get("kind", "")) == "station":
		size_px *= 1.7                       # a badge you click into, not a dot
	var col := Color(str(p.get("color", "#f2e2b0")))
	if hot:
		col = col.lightened(0.25)
	shape_into(batch, self, at, str(p.get("shape", "circle")), col, size_px)


## Every place big enough on screen: its buildings' footprints, flat from above
## (one affine map from the place's map metres to the screen, made from where its
## middle lands: a place is small beside the ball), and its walls as lines.
func _draw_details(batch, d: Dictionary) -> void:
	if details.is_empty():
		return
	var ppm := px_per_m()
	var show := float(d.get("show_px", 60.0))
	var view_rect := Rect2(Vector2.ZERO, size)
	var walls: Array = []
	for place in details:
		var ext := float(place.extent)
		if ext * 2.0 * ppm < show:
			continue
		var c3 := project(place.center)
		if c3.z <= 0.05:
			continue
		var c := Vector2(c3.x, c3.y)
		if not view_rect.grow(ext * ppm * 1.5).has_point(c):
			continue
		var xf := _affine(place.center, ext, c)
		batch.tris_colored(xf * (place.tris as PackedVector2Array), place.cols)
		for w in place.walls:
			walls.append(xf * (w as PackedVector2Array))
	if walls.is_empty():
		return
	batch.flush(self)
	var col := Color(str(d.get("wall", "#c8b48a")))
	var wpx := float(d.get("wall_px", 2.0))
	for w in walls:
		draw_polyline(w, Color(0, 0, 0, 0.6), wpx + 2.0, true)
		draw_polyline(w, col, wpx, true)


## The screen transform for map points near `centre` (which lands at `c`): the
## projection's own slope there, measured `step` metres either way.
func _affine(centre: Vector2, step: float, c: Vector2) -> Transform2D:
	var px := project(centre + Vector2(step, 0.0))
	var pz := project(centre + Vector2(0.0, step))
	var ax := (Vector2(px.x, px.y) - c) / step
	var az := (Vector2(pz.x, pz.y) - c) / step
	return Transform2D(ax, az, c - ax * centre.x - az * centre.y)


## Mountains (always, sized by how wide they are on screen), spires and boulders
## (only zoomed in), as rock icons: those _layout found room for.
func _draw_marks(batch) -> void:
	if _placed_marks.is_empty():
		return
	var looks: Dictionary = GlobeMap.look().get("pins", {})
	var cols := {}
	for k in ["mountain", "spire", "boulder"]:
		cols[k] = Color(str(pin_look({ "kind": k }).get("color", "#a88a68")))
	for pm in _placed_marks:
		var kind := str(marks[int(pm[0])].kind)
		MapIcons.add(batch, str(looks.get(kind, {}).get("shape", kind)), pm[1], float(pm[2]), cols.get(kind, cols.boulder))


## Every rock icon on screen at this zoom: [[mark index, at, r]], the mountains
## first (biggest first), then the spires, then the boulders.
func _mark_spots() -> Array:
	var out: Array = []
	if marks.is_empty():
		return out
	if _mark_dirs.size() != marks.size():
		_mark_dirs = PackedVector3Array()
		for m in marks:
			_mark_dirs.append(GlobeMap.dir(m.map, radius_m))
	var t: Dictionary = GlobeMap.look().get("terrain_marks", {})
	var ppm := px_per_m()
	var sc := scale_px()
	var half := size * 0.5
	var vb := view()
	var view_rect := Rect2(Vector2.ZERO, size).grow(12.0)
	var mpx: Array = t.get("mountain_px", [6.0, 16.0])
	var show_spire := ppm >= float(t.get("spire_px_per_m", 0.12))
	var show_boulder := ppm >= float(t.get("boulder_px_per_m", 0.35))
	var order := { "mountain": 0, "spire": 1 }
	for i in marks.size():
		var m: Dictionary = marks[i]
		var kind := str(m.kind)
		var r: float
		match kind:
			"mountain":
				r = clampf(float(m.size) * ppm * 0.6, float(mpx[0]), float(mpx[1]))
			"spire":
				if not show_spire:
					continue
				r = float(t.get("spire_px", 5.0))
			_:
				if not show_boulder:
					continue
				r = float(t.get("boulder_px", 3.5)) * clampf(float(m.size) * 0.5, 1.0, 2.0)
		var v := vb * _mark_dirs[i]
		if v.z <= 0.0:
			continue
		var at := half + Vector2(v.x, -v.y) * sc
		if not view_rect.has_point(at):
			continue
		out.append([i, at, r, int(order.get(kind, 2))])
	out.sort_custom(func(a, b): return a[3] < b[3] if a[3] != b[3] else (a[2] > b[2] if a[2] != b[2] else a[0] < b[0]))
	return out


# ------------------------------------------------------------------ layout

## Lay every icon out for this paint so that none covers another (map.json
## "declutter"). You, the other players and the goal marker stay exactly where
## they are; the waypoint's pin is never left off. The rest claim room in order (PLACE_ORDER,
## STOP_ORDER): each where it really is if that is free, else nudged up to
## `shift` times its own size away from what it hit, else left off this paint
## (a town's stop shows again once you zoom in and there is room). Rock is never
## moved, only left off. Made again only when the view, the pins or the
## waypoint change.
func _layout(flash: int, pin_r: float, stop_r: float) -> void:
	var key := [yaw, pitch, zoom, size, flash, player, goal, spot, selected, others.size(), marks.size(), details.size()]
	if key == _layout_key:
		return
	_layout_key = key
	_placed = {}
	_placed_marks = []
	_taken = {}
	var dc: Dictionary = GlobeMap.look().get("declutter", {})
	var gap := float(dc.get("gap_px", 2.0))
	var shifts: Dictionary = dc.get("shift", {})
	var view_rect := Rect2(Vector2.ZERO, size).grow(10.0)
	# what never moves: you, the other players, the goal marker
	var fixed: Array = []
	if player != Vector2.INF:
		fixed.append([player, float(dc.get("player_px", 12.0))])
	for o in others:
		fixed.append([o.map, 8.0])
	var mark := goal if goal != Vector2.INF and flash < 0 else (spot if selected == "spot" else Vector2.INF)
	if mark != Vector2.INF:
		fixed.append([mark, 8.0])
	for f in fixed:
		var s := project(f[0])
		if s.z > 0.0:
			_take(Vector2(s.x, s.y), float(f[1]))
	var items: Array = []               # [rank, index, at, r, shift]
	for i in pins.size():
		var pin: Dictionary = pins[i]
		if not shown(pin):
			continue
		var s := project(pin.map)
		if s.z <= 0.0:
			continue
		var at := Vector2(s.x, s.y)
		if not view_rect.has_point(at):
			continue
		var r := icon_radius(pin, pin_r, stop_r)
		if i == flash:              # never left off: nudged off you if it can be, else where it is
			var to := _room(at, r + gap, r * 3.0)
			_placed[i] = to if to != Vector2.INF else at
			_take(_placed[i], r)
			continue
		var group := _group(pin)
		items.append([_rank(pin, group), i, at, r, float(shifts.get(group, 2.0))])
	items.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for it in items:
		var r: float = it[3]
		var at := _room(it[2], r + gap, r * float(it[4]))
		if at != Vector2.INF:
			_placed[it[1]] = at
			_take(at, r)
	for m in _mark_spots():
		var r: float = m[2]
		if _free(m[1], r * 0.85 + gap):
			_placed_marks.append([m[0], m[1], r])
			_take(m[1], r * 0.85)


## How far from its middle a pin's icon reaches on screen (px), its hold ring
## included.
func icon_radius(pin: Dictionary, pin_r: float, stop_r: float) -> float:
	var lk := GlobeMap.look()
	if vehicle_icon(pin) != "":
		return float(lk.get("vehicle_px", 26.0)) * 0.45
	var stop := bool(pin.get("town", false)) or pin.has("detail")
	var r := (stop_r if stop else pin_r) * float(lk.get("icon_scale", 1.3)) * 1.05
	if str(pin.get("kind", "")) == "station":
		r *= 1.7
	if float(pin.get("hold", -1.0)) >= 0.0:
		r = maxf(r, float(lk.get("owners", {}).get("ring_px", 11.0)) + 2.5)
	return r


## Which of map.json's declutter "shift" groups a pin is in: "vehicle", "place"
## (out in the world) or "stop" (a town's or a ranch's).
static func _group(pin: Dictionary) -> String:
	if bool(pin.get("vehicle", false)):
		return "vehicle"
	if bool(pin.get("town", false)) or pin.has("detail"):
		return "stop"
	return "place"


static func _rank(pin: Dictionary, group: String) -> int:
	var k := str(pin.get("kind", ""))
	match group:
		"vehicle":
			return 100
		"place":
			var i := PLACE_ORDER.find(k)
			return 200 + (i if i >= 0 else 90)
	var j := STOP_ORDER.find(k)
	return 400 + (j if j >= 0 else 90)


## Where an icon `r` px round (its gap included) wanted at `at` goes: there if it
## is free, else the nearest free spot up to `shift` px away, tried first straight
## away from what it hit; INF if none (or off the globe's side of the screen).
func _room(at: Vector2, r: float, shift: float) -> Vector2:
	var hit := _hit(at, r)
	if hit == Vector2.INF:
		return at
	if shift < 1.0:
		return Vector2.INF
	var away := at - hit
	var a0 := away.angle() if away.length_squared() > 0.01 else -PI / 2.0
	var step := maxf(r * 0.5, 3.0)
	var bounds := Rect2(Vector2.ZERO, size).grow(4.0)
	var d := step
	while d <= shift + 0.01:
		for k in 12:
			var turn := (k + 1) / 2 * (PI / 6.0) * (1.0 if k % 2 == 1 else -1.0)
			var p := at + Vector2.from_angle(a0 + turn) * d
			if bounds.has_point(p) and _hit(p, r) == Vector2.INF:
				return p
		d += step
	return Vector2.INF


func _free(at: Vector2, r: float) -> bool:
	return _hit(at, r) == Vector2.INF


## The middle of an icon laid out already that a circle `r` px round at `at`
## would touch, or INF.
func _hit(at: Vector2, r: float) -> Vector2:
	var c0 := Vector2i(floori((at.x - r) / CELL), floori((at.y - r) / CELL))
	var c1 := Vector2i(floori((at.x + r) / CELL), floori((at.y + r) / CELL))
	for cx in range(c0.x, c1.x + 1):
		for cy in range(c0.y, c1.y + 1):
			for c in _taken.get(Vector2i(cx, cy), []):
				var rr: float = r + float(c[1])
				if at.distance_squared_to(c[0]) < rr * rr:
					return c[0]
	return Vector2.INF


## Whether a laid-out icon (other than one in the middle at `own`) touches `box`.
func _covers(box: Rect2, own: Vector2) -> bool:
	var c0 := Vector2i(floori(box.position.x / CELL), floori(box.position.y / CELL))
	var c1 := Vector2i(floori(box.end.x / CELL), floori(box.end.y / CELL))
	for cx in range(c0.x, c1.x + 1):
		for cy in range(c0.y, c1.y + 1):
			for c in _taken.get(Vector2i(cx, cy), []):
				var ctr: Vector2 = c[0]
				if ctr.distance_squared_to(own) < 0.25:
					continue
				var near := Vector2(clampf(ctr.x, box.position.x, box.end.x), clampf(ctr.y, box.position.y, box.end.y))
				if near.distance_squared_to(ctr) < float(c[1]) * float(c[1]):
					return true
	return false


func _take(at: Vector2, r: float) -> void:
	var c0 := Vector2i(floori((at.x - r) / CELL), floori((at.y - r) / CELL))
	var c1 := Vector2i(floori((at.x + r) / CELL), floori((at.y + r) / CELL))
	for cx in range(c0.x, c1.x + 1):
		for cy in range(c0.y, c1.y + 1):
			var cell := Vector2i(cx, cy)
			if not _taken.has(cell):
				_taken[cell] = []
			(_taken[cell] as Array).append([at, r])


## A faint line from each icon that was nudged aside back to where its place
## really is.
func _draw_leaders(pin_r: float, stop_r: float) -> void:
	var col := Color(ink_color(), float(GlobeMap.look().get("declutter", {}).get("leader_alpha", 0.45)))
	for i in _placed:
		var at: Vector2 = _placed[i]
		var s := project(pins[i].map)
		var real := Vector2(s.x, s.y)
		var r := icon_radius(pins[i], pin_r, stop_r)
		if at.distance_to(real) > r * 0.7:
			draw_line(real, at + (real - at).normalized() * r * 0.8, col, 1.0, true)
			draw_circle(real, 1.5, col)


## The names of the town's (and a ranch's) stops under their icons, once a metre
## is big enough on screen, skipping any that would overlap one already drawn
## (the cantina, its owner and the barracks first).
func _draw_stop_names(stops: Array, font: Font, d: Dictionary) -> void:
	if stops.is_empty() or font == null or px_per_m() < float(d.get("label_px_per_m", 1.1)):
		return
	var first := STOP_ORDER
	stops.sort_custom(func(a, b):
		var ia := first.find(str(a[1].kind))
		var ib := first.find(str(b[1].kind))
		return (ia if ia >= 0 else 99) < (ib if ib >= 0 else 99))
	var fs := 11
	var taken: Array = []
	var sp: Array = d.get("stop_px", [3.5, 7.0])
	var gap := clampf(px_per_m() * float(d.get("stop_scale", 3.5)), float(sp[0]), float(sp[1])) * float(GlobeMap.look().get("icon_scale", 1.4)) + 1.0
	for s in stops:
		var at: Vector2 = s[0]
		var text := str(s[1].label)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var box := Rect2(at + Vector2(-w * 0.5 - 2.0, gap), Vector2(w + 4.0, fs + 3.0))
		var clash := false
		for r in taken:
			if (r as Rect2).intersects(box):
				clash = true
				break
		if clash or not Rect2(Vector2.ZERO, size).encloses(box) or _covers(box, at):
			continue
		taken.append(box)
		var p := Vector2(box.position.x + 2.0, box.position.y + fs)
		draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.85))
		draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.96, 0.92, 0.84))


## A held outpost's clock: a ring that drains clockwise from the top as the
## locals' hold runs down (or, issue #425, the Remnant's once the cruiser has
## fallen), and "Resupply needed" under it once they run short.
func _draw_hold(at: Vector2, pin: Dictionary, font: Font) -> void:
	var frac := float(pin.get("hold", -1.0))
	if frac < 0.0:
		return
	var ow: Dictionary = GlobeMap.look().get("owners", {})
	var col := Color(str(pin_look(pin).get("color", "#5fd35f")))
	var r := float(ow.get("ring_px", 11.0))
	draw_arc(at, r, 0.0, TAU, 32, Color(0, 0, 0, 0.6), 4.0, true)
	draw_arc(at, r, 0.0, TAU, 32, Color(col, float(ow.get("ring_back_alpha", 0.25))), 2.0, true)
	if frac > 0.0:
		draw_arc(at, r, -PI / 2.0, -PI / 2.0 + TAU * frac, maxi(4, int(32 * frac)), Color(col, float(ow.get("ring_alpha", 0.9))), 2.0, true)
	if bool(pin.get("short", false)) and font != null:
		var fs := 11
		var text := GlobeMap.line("resupply")
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p := Vector2(at.x - w * 0.5, at.y + r + fs + 2.0)
		draw_rect(Rect2(p + Vector2(-3, -fs), Vector2(w + 6, fs + 4)), Color(0, 0, 0, 0.65))
		draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## A pin's look (content/look/map.json): its kind's shape and colour, recoloured
## when the locals hold the place (green, or yellow-green while their supplies run
## short), or the Remnant run short there (issue #425: orange).
static func pin_look(pin: Dictionary) -> Dictionary:
	var lk := GlobeMap.look()
	var key := str(pin.kind)
	if key == "camp" and bool(pin.get("hostile", false)):
		key = "camp_hostile"
	var p: Dictionary = _base_look(key)
	if str(pin.get("owner", "")) == Territory.LOCALS:
		p = p.duplicate()
		p["color"] = lk.get("owners", {}).get("short" if bool(pin.get("short", false)) else "locals", p.get("color", "#f2e2b0"))
	elif str(pin.get("owner", "")) == Territory.REMNANT and bool(pin.get("short", false)):
		p = p.duplicate()
		p["color"] = lk.get("owners", {}).get("remnant_short", p.get("color", "#f2e2b0"))
	return p


static var _looks := {}


## A kind's look with its colour filled in from its role (map.json "roles"), once.
static func _base_look(key: String) -> Dictionary:
	if _looks.has(key):
		return _looks[key]
	var lk := GlobeMap.look()
	var p: Dictionary = (lk.get("pins", {}).get(key, {}) as Dictionary).duplicate()
	if not p.has("color"):
		p["color"] = str(lk.get("roles", {}).get(str(p.get("role", "")), "#f2e2b0"))
	_looks[key] = p
	return p


## The index of the pin the waypoint is at, at this zoom (-1 = none): the F11
## map's own pin, else the nearest pin showing within its arrive distance of goal,
## or close enough on screen to read as the same place (a stall in the port, zoomed out).
func goal_pin_now() -> int:
	var best := -1
	var best_d := INF
	var g := project(goal) if goal != Vector2.INF else Vector3.ZERO
	for i in pins.size():
		if not shown(pins[i]):
			continue
		if goal_pin != "":
			if str(pins[i].id) == goal_pin:
				return i
			continue
		if goal == Vector2.INF:
			return -1
		var d: float = (pins[i].map as Vector2).distance_to(goal)
		var sp := project(pins[i].map)
		var near := Vector2(sp.x, sp.y).distance_to(Vector2(g.x, g.y)) <= HIT
		if (d <= float(pins[i].get("arrive", 30.0)) or near) and d < best_d:
			best_d = d
			best = i
	return best


## The waypoint's pin: flashing between its colour and white, a ring going out.
func _draw_flash(batch, at: Vector2, pin: Dictionary, r: float) -> void:
	var lk := GlobeMap.look()
	var t := pulse()
	var gl: Dictionary = lk.get("goal", {})
	var col := Color(str(gl.get("color", "#ffd84a")))
	draw_arc(at, 11.0 + 9.0 * (1.0 - t), 0.0, TAU, 32, Color(col, 0.25 + 0.6 * t), 2.0, true)
	var p := pin_look(pin)
	var base := Color(str(p.get("color", "#f2e2b0")))
	shape_into(batch, self, at, str(p.get("shape", "circle")), base.lerp(Color.WHITE, t * 0.7), r * (1.15 + 0.2 * t))


## A vehicle's silhouette (vehicle_icon): in its kind's colour, brighter hovered,
## flashing white with the waypoint's ring going out when it is the waypoint.
func _draw_vehicle(at: Vector2, pin: Dictionary, flashing: bool, hot: bool) -> void:
	var lk := GlobeMap.look()
	var col := Color(str(pin_look(pin).get("color", "#7fe0d0")))
	var w := float(lk.get("vehicle_px", 26.0)) * (1.2 if hot else 1.0)
	if flashing:
		var t := pulse()
		var gc := Color(str(lk.get("goal", {}).get("color", "#ffd84a")))
		draw_arc(at, w * 0.6 + 9.0 * (1.0 - t), 0.0, TAU, 32, Color(gc, 0.25 + 0.6 * t), 2.0, true)
		col = col.lerp(Color.WHITE, t * 0.7)
	elif hot:
		col = col.lightened(0.25)
	draw_icon(self, at, vehicle_icon(pin), col, w)


## The silhouette a pin is drawn with, "" for none: a vehicle's own ship or vehicle
## file "icon", else its kind's (map.json pins), only for the vehicles.
static func vehicle_icon(pin: Dictionary) -> String:
	if not bool(pin.get("vehicle", false)):
		return ""
	var path := str(pin.get("icon", ""))
	return path if path != "" else str(pin_look(pin).get("icon", ""))


static var _icon_tex := {}


## A white silhouette (assets/ui/vehicle_icons) `w` px across at its widest,
## centred on `at`, tinted `col` over a dark edge (four offset copies).
static func draw_icon(ci: CanvasItem, at: Vector2, path: String, col: Color, w: float) -> void:
	if not _icon_tex.has(path):
		_icon_tex[path] = load(path) if path != "" and ResourceLoader.exists(path) else null
	var tex: Texture2D = _icon_tex[path]
	if tex == null:
		draw_shape(ci, at, "circle", col, w * 0.3)
		return
	var ts := tex.get_size()
	var sz := ts * (w / maxf(ts.x, ts.y))
	var rect := Rect2(at - sz * 0.5, sz)
	var edge := Color(0, 0, 0, 0.85)
	for o in [Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(0, -1.5), Vector2(0, 1.5)]:
		ci.draw_texture_rect(tex, Rect2(rect.position + o, sz), false, edge)
	ci.draw_texture_rect(tex, rect, false, col)


## The waypoint out where no pin is: its own marker (a pin standing on the spot)
## with a ring going out round its foot.
func _draw_goal(at: Vector2) -> void:
	var t := pulse()
	var col := Color(str(GlobeMap.look().get("goal", {}).get("color", "#ffd84a")))
	draw_arc(at, 4.0 + 10.0 * (1.0 - t), 0.0, TAU, 32, Color(col, 0.2 + 0.7 * t), 2.0, true)
	draw_shape(self, at, "goal", col.lerp(Color.WHITE, t * 0.5), 7.0)


## You: a green triangle pointing the way you look, breathing, with a soft ring.
func _draw_player(at: Vector2) -> void:
	var t := pulse()
	var col := Color(str(GlobeMap.look().get("player", {}).get("color", "#4dff88")))
	draw_circle(at, 12.0 + 4.0 * t, Color(col, 0.12 + 0.12 * t))
	draw_arc(at, 12.0 + 4.0 * t, 0.0, TAU, 32, Color(col, 0.5 + 0.4 * t), 1.5, true)
	var fwd := Vector2.UP
	if heading != Vector2.ZERO:
		var a := project(player)
		var b := project(player + heading.normalized() * 20.0)
		var d := Vector2(b.x - a.x, b.y - a.y)
		if d.length() > 0.001:
			fwd = d.normalized()
	var side := Vector2(-fwd.y, fwd.x)
	var r := 8.0 + 1.5 * t
	var pts := PackedVector2Array([at + fwd * r * 1.45, at - fwd * r * 0.75 + side * r * 0.7, at - fwd * r * 0.75 - side * r * 0.7])
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0, 0.9), 1.5, true)


## Another LAN player: a person in their colour with a soft pulsing ring, their
## name beside it.
func _draw_other(at: Vector2, nm: String, font: Font) -> void:
	var t := pulse()
	var col := NetSession.mark_color()
	draw_arc(at, 10.0 + 3.0 * t, 0.0, TAU, 32, Color(col, 0.4 + 0.4 * t), 1.5, true)
	draw_shape(self, at, str(GlobeMap.look().get("pins", {}).get("other_player", {}).get("shape", "person")), col, 6.0)
	if font != null:
		draw_string_outline(font, at + Vector2(12, 5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color.BLACK)
		draw_string(font, at + Vector2(12, 5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)


## A pin's icon into `batch` (sent with the rest), or, for the few drawn marks
## that are not silhouettes (ring, goal, planet, cruiser...), straight onto `ci`.
static func shape_into(batch, ci: CanvasItem, at: Vector2, shape: String, col: Color, r: float) -> void:
	if MapIcons.has(shape):
		MapIcons.add(batch, shape, at, r * float(GlobeMap.look().get("icon_scale", 1.3)), col)
	else:
		draw_shape(ci, at, shape, col, r)


## A pin's shape on any canvas item (the legend draws with it too): its icon
## (MapIcons) at `r` times map.json's icon_scale, or one of the drawn marks.
static func draw_shape(ci: CanvasItem, at: Vector2, shape: String, col: Color, r: float) -> void:
	if MapIcons.draw(ci, shape, at, r * float(GlobeMap.look().get("icon_scale", 1.3)), col):
		return
	var edge := Color(0, 0, 0, 0.85)
	var pts := PackedVector2Array()
	match shape:
		"triangle":
			pts = PackedVector2Array([at + Vector2(0, -r * 1.15), at + Vector2(r, r * 0.8), at + Vector2(-r, r * 0.8)])
		"square":
			var h := r * 0.8
			pts = PackedVector2Array([at + Vector2(-h, -h), at + Vector2(h, -h), at + Vector2(h, h), at + Vector2(-h, h)])
		"diamond":
			pts = PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
		"star":
			for k in 10:
				var a := -PI / 2.0 + PI * k / 5.0
				pts.append(at + Vector2(cos(a), sin(a)) * (r * 1.3 if k % 2 == 0 else r * 0.55))
		"cross":
			var h := r * 0.75
			ci.draw_line(at + Vector2(-h, -h), at + Vector2(h, h), edge, 4.5, true)
			ci.draw_line(at + Vector2(h, -h), at + Vector2(-h, h), edge, 4.5, true)
			ci.draw_line(at + Vector2(-h, -h), at + Vector2(h, h), col, 2.5, true)
			ci.draw_line(at + Vector2(h, -h), at + Vector2(-h, h), col, 2.5, true)
			return
		"goal":
			# a map pin standing on the spot: a head over a point, a dark eye in it
			var head := at + Vector2(0, -r * 1.7)
			var hp := PackedVector2Array()
			for k in 17:
				var a := PI * 0.15 + (TAU - PI * 0.3) * k / 16.0 + PI / 2.0
				hp.append(head + Vector2(cos(a), sin(a)) * r * 0.85)
			hp.append(at)
			ci.draw_colored_polygon(hp, col)
			ci.draw_polyline(hp + PackedVector2Array([hp[0]]), edge, 1.4, true)
			ci.draw_circle(head, r * 0.32, edge)
			return
		"you":
			pts = PackedVector2Array([at + Vector2(0, -r * 1.45), at + Vector2(r * 0.7, r * 0.75), at + Vector2(-r * 0.7, r * 0.75)])
		"ring":
			ci.draw_arc(at, r, 0.0, TAU, 24, edge, 4.0, true)
			ci.draw_arc(at, r, 0.0, TAU, 24, col, 2.0, true)
			return
		"planet":
			# a ball with a tilted ring round it: the ring's back half behind, front half over
			var ring := PackedVector2Array()
			for k in 33:
				var a := TAU * k / 32.0
				ring.append(at + Vector2(cos(a) * r * 1.5, sin(a) * r * 0.45).rotated(-0.35))
			ci.draw_polyline(ring.slice(16, 33), edge, 3.5, true)
			ci.draw_polyline(ring.slice(16, 33), col, 1.5, true)
			ci.draw_circle(at, r * 0.8 + 1.0, edge)
			ci.draw_circle(at, r * 0.8, col)
			ci.draw_polyline(ring.slice(0, 17), edge, 3.5, true)
			ci.draw_polyline(ring.slice(0, 17), col, 1.5, true)
			return
		"cruiser":
			draw_cruiser_badge(ci, at, col, r)
			return
		"station":
			draw_station_badge(ci, at, col, r)
			return
		_:
			ci.draw_circle(at, r * 0.85 + 1.0, edge)
			ci.draw_circle(at, r * 0.85, col)
			return
	ci.draw_colored_polygon(pts, col)
	ci.draw_polyline(pts + PackedVector2Array([pts[0]]), edge, 1.2, true)


## Half the size of a cruiser badge drawn at `r` (px): for hit tests and layout.
static func cruiser_badge_half(r: float) -> Vector2:
	return Vector2(r * 1.9, r * 1.15)


## The cruiser's icon: a small dark frame in `col` with the ship side on inside it
## (bow right, the bridge tower near the stern, the drives glowing), so it reads as
## a ship you can click, never as a pointer like your own triangle.
static func draw_cruiser_badge(ci: CanvasItem, at: Vector2, col: Color, r: float) -> void:
	var half := cruiser_badge_half(r)
	var box := Rect2(at - half, half * 2.0)
	ci.draw_rect(box.grow(1.0), Color(0, 0, 0, 0.85))
	ci.draw_rect(box, Color(0.04, 0.045, 0.06, 0.92))
	ci.draw_rect(box, col, false, 1.5)
	var o := at + Vector2(r * 0.12, r * 0.05)
	var hull := PackedVector2Array()
	for p in [Vector2(1.55, 0.18), Vector2(0.55, -0.2), Vector2(-0.25, -0.2), Vector2(-0.4, -0.72),
			Vector2(-0.95, -0.72), Vector2(-1.05, -0.2), Vector2(-1.4, -0.24), Vector2(-1.4, 0.42),
			Vector2(-1.05, 0.58), Vector2(0.85, 0.5)]:
		hull.append(o + p * r)
	ci.draw_colored_polygon(hull, col)
	ci.draw_line(o + Vector2(-1.0, 0.16) * r, o + Vector2(0.9, 0.16) * r, Color(0, 0, 0, 0.45), maxf(r * 0.12, 1.0))
	var glow := Color(0.62, 0.86, 1.0)
	ci.draw_circle(o + Vector2(-1.52, -0.02) * r, maxf(r * 0.14, 1.0), glow)
	ci.draw_circle(o + Vector2(-1.52, 0.26) * r, maxf(r * 0.14, 1.0), glow)


## Half the size of a station badge drawn at `r` (px): for hit tests and layout.
static func station_badge_half(r: float) -> Vector2:
	return Vector2(r * 1.6, r * 1.3)


## A space station's icon: the same dark frame as the cruiser's, with the station
## side on inside it (the bay's dome on the left, a tunnel to the main tower's
## stacked floors, the top one the widest, and a shorter second tower), so it
## reads as somewhere you can click into.
static func draw_station_badge(ci: CanvasItem, at: Vector2, col: Color, r: float) -> void:
	var half := station_badge_half(r)
	var box := Rect2(at - half, half * 2.0)
	ci.draw_rect(box.grow(1.0), Color(0, 0, 0, 0.85))
	ci.draw_rect(box, Color(0.04, 0.045, 0.06, 0.92))
	ci.draw_rect(box, col, false, 1.5)
	var th := maxf(r * 0.16, 1.0)
	var deck := at.y + r * 0.62
	# The bay: a low dome on the deck line.
	ci.draw_arc(Vector2(at.x - r * 1.05, deck), r * 0.42, PI, TAU, 10, col, maxf(r * 0.14, 1.0), true)
	# The tunnel from the bay to the main tower, and on to the second.
	ci.draw_line(Vector2(at.x - r * 0.65, deck - th * 0.5), Vector2(at.x + r * 1.1, deck - th * 0.5), col, th)
	# The main tower: floors widening upward, round its elevator shaft.
	var mx := at.x - r * 0.05
	ci.draw_line(Vector2(mx, deck), Vector2(mx, at.y - r * 0.95), Color(col, 0.7), maxf(r * 0.08, 1.0))
	for k in 4:
		var w := r * (0.38 + 0.11 * k)
		var y := deck - r * 0.5 * k
		ci.draw_rect(Rect2(mx - w, y - th * 1.6, w * 2.0, th * 1.6), col)
	# The second tower: shorter, narrower.
	var sx := at.x + r * 1.0
	for k in 3:
		var w := r * (0.24 + 0.06 * k)
		var y := deck - r * 0.5 * k
		ci.draw_rect(Rect2(sx - w, y - th * 1.4, w * 2.0, th * 1.4), Color(col, 0.85))
	ci.draw_circle(Vector2(mx, at.y - r * 0.95), maxf(r * 0.12, 1.0), Color(0.62, 0.86, 1.0))
