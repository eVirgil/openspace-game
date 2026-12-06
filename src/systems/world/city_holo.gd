extends Node3D
## The holo map of the city, floating over the dais in the palace's hall: the Red
## Heights as they stand round the port, in light. Every mountain of the Heights
## (the planet's heights file: its `peaks`, and the rocks its `places` stand on)
## is a stepped cone where it really is, north up and east to the east as on the
## ground (the map is turned to the world, the gate's side is the gate's side);
## the city centres' towers stand on theirs in another colour, each centre named;
## the skyway is a bright loop over the valleys; the Crown's wall is a lit
## outline on its rock, with a pin where you are standing: the palace.
##
## Sizes: `extent_m` of ground fits a disc `map_r` metres across the dais; heights
## are stretched (`vertical`) so the rocks read. Colours and numbers: the palace's
## "holo" block (the planet's town_kit.palace.holo).
##
## Render rules: three meshes (the rocks, the city, the pin), each one surface in
## the cruiser's holo shader, made once a session a heights file and kept; four
## labels. TownPalaceLook makes it when you come near and hides it when you leave.

const SHADER := preload("res://src/systems/look/shaders/holo.gdshader")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const LANDFORMS := "res://content/look/desert_landforms.json"
const DEFAULTS := {
	"extent_m": 1500.0, "map_r": 2.7, "lift": 0.18, "vertical": 1.9, "skyway_m": 60.0, "tower_min_w": 0.03,
	"rock": "#3fd8ff", "city": "#ffb44a", "way": "#d6f8ff", "pin": "#ff5a3c", "grid": "#2aa8d8",
}

static var _kept := {}            ## "file|radius|spec" -> { rock: ArrayMesh, city: ArrayMesh }

var _pin: Node3D
var _sweep: MeshInstance3D
var _t := 0.0
var _r := 1.0


## Where the map's data is: the planet's heights file and its ball's radius, from
## the scene `node` is in (the town demo's `planet`). {} with none.
static func source_of(node: Node) -> Dictionary:
	var n := node
	while n != null:
		var p = n.get("planet")
		if p is Dictionary and not (p as Dictionary).is_empty():
			var cfg: Dictionary = (p as Dictionary).get("cfg", {})
			var file := str((cfg.get("heights", {}) as Dictionary).get("file", ""))
			var radius := float(cfg.get("sphere_radius", 0.0))
			return { "file": file, "radius": radius } if file != "" and radius > 0.0 else {}
		n = n.get_parent()
	return {}


## What is on the map, in metres [east, south] of the port: { mountains: [{ at,
## r, top_r, h, steps, centre }], towers: [{ at, y0, y1, w }], names: [{ at, h,
## text }], skyway: PackedVector2Array }. Pure: the test reads it.
static func plan(heights: Dictionary, variants: Array, sphere_radius: float, extent: float) -> Dictionary:
	var sp := PlanetSphere.new(sphere_radius)
	var by_id := {}
	for vd in variants:
		by_id[str(vd.get("id", ""))] = vd
	var out := { "mountains": [], "towers": [], "names": [], "skyway": PackedVector2Array() }
	var rocks := {}                # rock id -> its mountain
	var add := func(id: String, ll: Array, kind: String) -> void:
		var vd: Dictionary = by_id.get(kind, {})
		if vd.is_empty():
			return
		var at := sp.map_from_lat_lon(float(ll[0]), float(ll[1]))
		if at.length() > extent:
			return
		var rise: Array = vd.get("rise", [8.0, 8.0])
		var tiers := int(vd.get("tiers", 4))
		var m := { "at": at, "r": float(vd.get("radius", 40.0)), "top_r": float(vd.get("top_radius", 8.0)),
			"h": float(vd.get("first_rise", 8.0)) + (tiers - 1) * (float(rise[0]) + float(rise[1])) * 0.5,
			"steps": clampi(int(ceil(tiers / 3.5)), 1, 4), "centre": false }
		rocks[id] = m
		(out.mountains as Array).append(m)
	for p in heights.get("peaks", []):
		add.call(str(p[3]), [p[0], p[1]], str(p[2]))
	var places: Dictionary = heights.get("places", {})
	for id in places:
		add.call("butte_" + str(id), places[id].get("ll", [90.0, 0.0]), str(places[id].get("version", "")))
	for c in heights.get("centres", []):
		var m: Dictionary = rocks.get(str(c.get("rock", "")), {})
		if m.is_empty():
			continue
		m["centre"] = true
		var top := float(m.h)
		for t in c.get("towers", []):
			var y1 := float(t[2])
			(out.towers as Array).append({ "at": (m.at as Vector2) + Vector2(float(t[0]), float(t[1])), "y0": y1 * 0.45, "y1": y1, "w": float(t[3]) })
			top = maxf(top, y1)
		(out.names as Array).append({ "at": m.at, "h": top, "text": str(c.get("name", "")) })
	var way := PackedVector2Array()
	for p in (heights.get("skyway", {}) as Dictionary).get("pts", []):
		way.append(Vector2(float(p[0]), float(p[1])))
	out["skyway"] = way
	return out


## The map for `town` (its bounds are the Crown's wall, its palace the pin), or
## null with nothing to show. `src`: source_of's answer.
static func make(town, spec_in: Dictionary, src: Dictionary) -> Node3D:
	if src.is_empty():
		return null
	var spec := DEFAULTS.duplicate()
	for k in spec_in:
		spec[k] = spec_in[k]
	var extent := float(spec.extent_m)
	var k := float(spec.map_r) / extent
	var vy := k * float(spec.vertical)
	var key := "%s|%s|%s|%s" % [src.file, src.radius, k, vy]
	if not _kept.has(key):
		var heights: Dictionary = CoreContent.read_json(str(src.file))
		var variants: Array = (CoreContent.read_json(LANDFORMS).get("mountain_sets", {}) as Dictionary).get("heights", {}).get("variants", [])
		if heights.is_empty() or variants.is_empty():
			return null
		_kept[key] = _meshes(plan(heights, variants, float(src.radius), extent), spec, k, vy)
	var kept: Dictionary = _kept[key]
	var holo = new()
	holo.name = "CityHolo"
	holo._r = float(spec.map_r)
	var lift := float(spec.lift)
	var rock := MeshInstance3D.new()
	rock.name = "Rocks"
	rock.mesh = kept.rock
	rock.material_override = _mat(Color(str(spec.rock)), 1.5, 0.12, 0.9, 1.0)
	rock.position.y = lift
	holo.add_child(rock)
	var city := MeshInstance3D.new()
	city.name = "City"
	city.mesh = kept.city
	city.material_override = _mat(Color(str(spec.city)), 2.2, 0.55, 0.5, 0.0)
	city.position.y = lift
	holo.add_child(city)
	# The base: rings of range on the dais, and one that sweeps out again and again.
	var grid := MeshInstance3D.new()
	grid.name = "Grid"
	grid.mesh = kept.grid
	grid.material_override = _mat(Color(str(spec.grid)), 1.0, 0.5, 0.0, 0.0)
	grid.position.y = lift * 0.5
	holo.add_child(grid)
	holo._sweep = MeshInstance3D.new()
	holo._sweep.name = "Sweep"
	holo._sweep.mesh = kept.sweep
	holo._sweep.material_override = _mat(Color(str(spec.way)), 1.2, 0.6, 0.0, 0.0)
	holo._sweep.position.y = lift * 0.5 + 0.01
	holo.add_child(holo._sweep)
	# The Crown: its wall's outline on its rock, and the pin on the palace.
	var crown_y := lift + float(kept.crown_h) * vy + 0.01
	var b: Dictionary = town.data.get("bounds", {}) if town != null else {}
	if not b.is_empty():
		var wall := MeshInstance3D.new()
		wall.name = "Wall"
		wall.mesh = _outline(Vector2(float(b.min[0]), float(b.min[1])) * k, Vector2(float(b.max[0]), float(b.max[1])) * k, 0.012, 0.03)
		wall.material_override = _mat(Color(str(spec.way)), 2.0, 0.8, 0.0, 0.0)
		wall.position.y = crown_y
		holo.add_child(wall)
	var pal: Dictionary = town.data.get("palace", {}) if town != null else {}
	var here := Vector2(float(pal.get("x0", 0.0)) + float(pal.get("depth", 0.0)) * 0.5, 0.0) * k
	holo._pin = Node3D.new()
	holo._pin.name = "Pin"
	holo._pin.position = Vector3(here.x, crown_y, here.y)
	holo.add_child(holo._pin)
	var pin_mat := _mat(Color(str(spec.pin)), 3.0, 1.0, 0.4, 0.0)
	var stalk := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.012, 0.5, 0.012)
	stalk.mesh = sm
	stalk.material_override = pin_mat
	stalk.position.y = 0.25
	holo._pin.add_child(stalk)
	var bead := MeshInstance3D.new()
	bead.name = "Bead"
	var bm := SphereMesh.new()
	bm.radius = 0.045
	bm.height = 0.09
	bm.radial_segments = 10
	bm.rings = 5
	bead.mesh = bm
	bead.material_override = pin_mat
	bead.position.y = 0.52
	holo._pin.add_child(bead)
	for nm in kept.names:
		if str(nm.text) == "":
			continue
		var label := Label3D.new()
		label.text = str(nm.text)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.shaded = false
		label.font_size = 36
		label.outline_size = 6
		label.pixel_size = 0.0042
		label.modulate = Color(str(spec.way))
		label.outline_modulate = Color(0.0, 0.08, 0.12, 0.7)
		label.position = Vector3((nm.at as Vector2).x * k, lift + float(nm.h) * vy + 0.12, (nm.at as Vector2).y * k)
		holo.add_child(label)
	return holo


func _process(dt: float) -> void:
	_t += dt
	if _pin != null:
		var s := 1.0 + 0.35 * sin(_t * 3.2)
		(_pin.get_node("Bead") as Node3D).scale = Vector3.ONE * s
	if _sweep != null:
		var f := fmod(_t / 5.0, 1.0)
		_sweep.scale = Vector3(f, 1.0, f) * _r
		_sweep.visible = f > 0.03


# ------------------------------------------------------------------ meshes

static func _mat(col: Color, energy: float, fill: float, rim: float, bands: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("fill", fill)
	m.set_shader_parameter("rim", rim)
	m.set_shader_parameter("grid", 0.0)
	m.set_shader_parameter("land", 0.0)
	m.set_shader_parameter("sea", 0.0)
	m.set_shader_parameter("bands", bands)
	return m


## The plan as meshes at the map's size: { rock, city, grid, sweep, names, crown_h }.
static func _meshes(pl: Dictionary, spec: Dictionary, k: float, vy: float) -> Dictionary:
	var rv := PackedVector3Array()
	var rn := PackedVector3Array()
	var crown_h := 0.0
	for m in pl.mountains:
		var at: Vector2 = m.at
		if at.length() < 1.0:
			crown_h = float(m.h)
		_stepped(rv, rn, Vector3(at.x * k, 0, at.y * k), float(m.r) * k, float(m.top_r) * k, float(m.h) * vy, int(m.steps),
			10 if float(m.r) > 150.0 else 7)
	var cv := PackedVector3Array()
	var cn := PackedVector3Array()
	var min_w := float(spec.tower_min_w)
	for t in pl.towers:
		var at: Vector2 = t.at
		var w := maxf(min_w, float(t.w) * k)
		_box(cv, cn, Vector3(at.x * k, (float(t.y0) + float(t.y1)) * 0.5 * vy, at.y * k), Vector3(w, (float(t.y1) - float(t.y0)) * vy, w))
	var way: PackedVector2Array = pl.skyway
	var sy := float(spec.skyway_m) * vy
	for i in way.size():
		var a := way[i] * k
		var b := way[(i + 1) % way.size()] * k
		var d := b - a
		if d.length() < 0.0001:
			continue
		var side := Vector2(-d.y, d.x).normalized() * 0.008
		_quad(cv, cn, Vector3(a.x - side.x, sy, a.y - side.y), Vector3(b.x - side.x, sy, b.y - side.y),
			Vector3(b.x + side.x, sy, b.y + side.y), Vector3(a.x + side.x, sy, a.y + side.y), Vector3.UP)
	var gv := PackedVector3Array()
	var gn := PackedVector3Array()
	var map_r := float(spec.map_r)
	for f: float in [1.0 / 3.0, 2.0 / 3.0, 1.0]:
		_ring(gv, gn, map_r * f - 0.008, map_r * f + 0.008, 48)
	for i in 8:
		var dir := Vector2.from_angle(TAU * i / 8.0)
		var side := Vector2(-dir.y, dir.x) * 0.004
		var a := dir * map_r * 0.12
		var b := dir * map_r
		_quad(gv, gn, Vector3(a.x - side.x, 0, a.y - side.y), Vector3(b.x - side.x, 0, b.y - side.y),
			Vector3(b.x + side.x, 0, b.y + side.y), Vector3(a.x + side.x, 0, a.y + side.y), Vector3.UP)
	var sv := PackedVector3Array()
	var sn := PackedVector3Array()
	_ring(sv, sn, 0.985, 1.0, 48)
	return { "rock": _commit(rv, rn), "city": _commit(cv, cn), "grid": _commit(gv, gn), "sweep": _commit(sv, sn),
		"names": pl.names, "crown_h": crown_h }


static func _commit(v: PackedVector3Array, n: PackedVector3Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if v.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _quad(v: PackedVector3Array, n: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, nrm: Vector3) -> void:
	for p in [a, b, c, a, c, d]:
		v.append(p)
		n.append(nrm)


## A mountain: `steps` drums one on the next, from radius `r0` at the foot to
## `r1` at the top, `h` high: each drum's side and the shelf round the next.
static func _stepped(v: PackedVector3Array, n: PackedVector3Array, c: Vector3, r0: float, r1: float, h: float, steps: int, sides: int) -> void:
	for s in steps:
		var ra := lerpf(r0, r1, float(s) / steps)
		var rb := lerpf(r0, r1, (float(s) + 0.6) / steps)          # the drum leans in a little
		var rc := lerpf(r0, r1, float(s + 1) / steps) if s < steps - 1 else 0.0
		var y0 := c.y + h * s / steps
		var y1 := c.y + h * (s + 1) / steps
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var out := (d0 + d1).normalized()
			_quad(v, n, c + d0 * ra + Vector3(0, y0 - c.y, 0), c + d1 * ra + Vector3(0, y0 - c.y, 0),
				c + d1 * rb + Vector3(0, y1 - c.y, 0), c + d0 * rb + Vector3(0, y1 - c.y, 0), out)
			_quad(v, n, c + d0 * rb + Vector3(0, y1 - c.y, 0), c + d1 * rb + Vector3(0, y1 - c.y, 0),
				c + d1 * rc + Vector3(0, y1 - c.y, 0), c + d0 * rc + Vector3(0, y1 - c.y, 0), Vector3.UP)


static func _box(v: PackedVector3Array, n: PackedVector3Array, c: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var nrm := Vector3.ZERO
			nrm[ax] = sg
			var u := Vector3.ZERO
			var w := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			w[(ax + 2) % 3] = h[(ax + 2) % 3]
			var o := c + nrm * h[ax]
			_quad(v, n, o - u - w, o + u - w, o + u + w, o - u + w, nrm)


## A flat ring on the ground (y 0), `r0` to `r1`.
static func _ring(v: PackedVector3Array, n: PackedVector3Array, r0: float, r1: float, seg: int) -> void:
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		_quad(v, n, d0 * r0, d1 * r0, d1 * r1, d0 * r1, Vector3.UP)


## A rectangle's outline standing `h` high: four thin walls.
static func _outline(a: Vector2, b: Vector2, t: float, h: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := (a + b) * 0.5
	var s := (b - a).abs()
	_box(v, n, Vector3(c.x, h * 0.5, a.y), Vector3(s.x, h, t))
	_box(v, n, Vector3(c.x, h * 0.5, b.y), Vector3(s.x, h, t))
	_box(v, n, Vector3(a.x, h * 0.5, c.y), Vector3(t, h, s.y))
	_box(v, n, Vector3(b.x, h * 0.5, c.y), Vector3(t, h, s.y))
	return _commit(v, n)
