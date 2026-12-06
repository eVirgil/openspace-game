class_name CantinaDressing
extends Node3D
## Visual dressing for the cantina (M12): a back bar with shelves and bottles, the
## framed card deck, taps on the counter, stools, and warm hanging lamps. Visual
## only: no collision, so the M9 walk routes and validation are untouched.
## Issue #55: the room was too dark (six small lamps in a 31 x 27 m hall), so the
## hanging lamps reach further and a soft warm fill hangs under the roof. Indoor
## lights: on day and night, not driven by the time of day. Every
## position is derived from the bar_counter and cantina wall boxes in the town data.
##
## Issue #47: every drink the player pays for, the Cantina Owner sets a bottle on
## the counter (CantinaOwnerNPC.serve), each a different colour from the last.
## They line up along the counter; after SERVED_MAX the oldest goes.

const SERVED_COLORS := ["#c98a3a", "#3f8f8a", "#7a2a26", "#e0b040", "#6b6f78", "#5f9a4e", "#8a4fa0", "#d8c49a"]
const SERVED_MAX := 12
const SERVED_GAP := 0.2

const RingWall := preload("res://src/systems/world/ring_wall.gd")

var mats: LookMaterials
const LAMP_ENERGY := 3.2
const FILL_ENERGY := 1.1
const STAGE_ENERGY := 3.0           ## issue #1016: the stage's light in a dimmed cantina

var fills: Array[OmniLight3D] = []   ## issue #55: the room's fill lights
var served: Array = []               ## bottles on the counter, oldest first
var served_count := 0                ## every bottle ever set down (picks the next slot)
var _colors_given := 0
var counter_min := Vector3.ZERO
var counter_max := Vector3.ZERO
var shelf_x := 0.0
var serve_z := 0.0                   ## where she stands along the counter; the row starts beside her


## Issue #392: the bar's own frame. Everything here is built with the customers
## on +x and the owner on -x, the counter running along z; a counter whose
## "front" is another way ("-z": the moon rave's long bar) is the same bar turned,
## pivoting on its middle. "+x" (or none: every other cantina) is the scene's own frame.
static func bar_frame(counter: Dictionary) -> Transform3D:
	var front := str(counter.get("front", "+x"))
	if front == "+x" or counter.is_empty():
		# The room's middle is the town's own line unless the counter says otherwise ("room_z").
		return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, float(counter.get("room_z", 0.0))))
	var yaw: float = { "-x": PI, "+z": -PI * 0.5, "-z": PI * 0.5 }.get(front, 0.0)
	var c := Vector3((float(counter.min[0]) + float(counter.max[0])) * 0.5, 0.0, (float(counter.min[2]) + float(counter.max[2])) * 0.5)
	return Transform3D(Basis(Vector3.UP, yaw), c)


## The counter's corners in its bar frame (min, max).
static func local_counter(counter: Dictionary) -> Array:
	var inv := bar_frame(counter).affine_inverse()
	var a: Vector3 = inv * Vector3(float(counter.min[0]), float(counter.min[1]), float(counter.min[2]))
	var b: Vector3 = inv * Vector3(float(counter.max[0]), float(counter.max[1]), float(counter.max[2]))
	return [a.min(b), a.max(b)]


func dress(town, materials: LookMaterials) -> void:
	name = "CantinaDressing"
	mats = materials
	var counter: Dictionary = town.get_box("bar_counter")
	var wall_w: Dictionary = town.get_box("cantina_wall_w")
	if counter.is_empty():
		return
	transform = bar_frame(counter)
	var lc := local_counter(counter)
	var cmin: Vector3 = lc[0]
	var cmax: Vector3 = lc[1]
	if counter.has("arc"):
		counter_min = cmin
		counter_max = cmax
		_dress_arc(town, counter)
		return
	# Issue #261: with no building (the moon's dome rave) the back bar stands on
	# its own behind her, on a panel of its own.
	var back_x := float(wall_w.max[0]) + 0.05 if not wall_w.is_empty() else cmin.x - 3.4
	# Issue #237: in a round room the back bar stands against the curve behind her.
	var body: Dictionary = town.get_box("cantina_body")
	if not body.is_empty():
		var info := RingWall.info(body)
		var dz := 6.5 + absf((cmin.z + cmax.z) * 0.5 - float(info.c.z))
		back_x = float(info.c.x) - sqrt(maxf(float(info.ri) * float(info.ri) - dz * dz, 0.0)) + 0.05
	counter_min = cmin
	counter_max = cmax
	shelf_x = back_x + 0.2
	var wood := mats.flat(Color("#5a3a24"), 0.7)
	var dark_wood := mats.flat(Color("#3a2618"), 0.75)
	var brass := mats.flat(Color("#b08e50"), 0.35, 0.8)
	var top := mats.flat(Color("#2e2620"), 0.35, 0.2)
	# Counter top slab and a brass foot rail on the customer side.
	LookMeshKit.mi(self, LookMeshKit.box(Vector3(cmax.x - cmin.x + 0.2, 0.06, cmax.z - cmin.z + 0.2)), top, Vector3((cmin.x + cmax.x) * 0.5, cmax.y + 0.03, 0.0))
	LookMeshKit.mi(self, LookMeshKit.cyl(0.03, 0.03, cmax.z - cmin.z, 10), brass, Vector3(cmax.x + 0.25, 0.2, 0.0), Basis.from_euler(Vector3(PI * 0.5, 0, 0)))
	# Back bar: three shelves of bottles against the west wall.
	var shelf_z := 6.5
	for i in 3:
		var y := 1.2 + i * 0.55
		LookMeshKit.mi(self, LookMeshKit.box(Vector3(0.4, 0.05, shelf_z * 2.0)), dark_wood, Vector3(back_x + 0.2, y, 0.0))
		var rng := RandomNumberGenerator.new()
		rng.seed = 11 + i
		var z := -shelf_z + 0.25
		while z < shelf_z - 0.2:
			var h := rng.randf_range(0.22, 0.38)
			var col: Color = [Color("#7fb07a"), Color("#c98a3a"), Color("#6a2a24"), Color("#c9b896"), Color("#4a6a8a"), Color("#e0a050")][rng.randi() % 6]
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(col.r, col.g, col.b, 0.75)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.15
			glass.emission_enabled = true
			glass.emission = col
			glass.emission_energy_multiplier = 0.25
			var at := Vector3(back_x + 0.2 + rng.randf_range(-0.08, 0.08), y + 0.025 + h * 0.5, z)
			var br := rng.randf_range(0.035, 0.055)   # drawn after the spot, as before
			LookMeshKit.mi(self, LookMeshKit.cyl(br, br, h, 10), glass, at)
			LookMeshKit.mi(self, LookMeshKit.cyl(0.015, 0.015, 0.1, 10), glass, Vector3(back_x + 0.2, y + 0.025 + h + 0.05, z))
			z += rng.randf_range(0.14, 0.3)
	# Back bar cabinet under the shelves.
	LookMeshKit.mi(self, LookMeshKit.box(Vector3(0.7, 1.0, shelf_z * 2.0)), wood, Vector3(back_x + 0.35, 0.5, 0.0))
	if wall_w.is_empty():
		LookMeshKit.mi(self, LookMeshKit.box(Vector3(0.16, 3.8, shelf_z * 2.0 + 0.6)), dark_wood, Vector3(back_x - 0.08, 1.9, 0.0))       # its own back panel (the rave's, and the round room's curve behind it)
	# The framed card deck: her famous cursed deck.
	LookMeshKit.mi(self, LookMeshKit.box(Vector3(0.04, 0.5, 0.8)), brass, Vector3(back_x + 0.03, 2.95, 0.0))
	LookMeshKit.mi(self, LookMeshKit.box(Vector3(0.02, 0.42, 0.72)), mats.flat(Color("#1c1816"), 0.9), Vector3(back_x + 0.06, 2.95, 0.0))
	for k in 4:
		LookMeshKit.mi(self, LookMeshKit.box(Vector3(0.01, 0.16, 0.11)), mats.flat(Color("#e8dcc0"), 0.8), Vector3(back_x + 0.075, 2.95 + (k % 2) * 0.06 - 0.03, -0.24 + k * 0.16))
	# Taps on the counter.
	for z in [-1.5, -1.1, -0.7]:
		LookMeshKit.mi(self, LookMeshKit.cyl(0.025, 0.025, 0.34, 10), brass, Vector3(cmin.x + 0.4, cmax.y + 0.2, z))
		LookMeshKit.mi(self, LookMeshKit.box(Vector3(0.05, 0.1, 0.03)), dark_wood, Vector3(cmin.x + 0.4, cmax.y + 0.4, z))
	# Stools on the customer side (no collision); along a long bar, all the way along it.
	var stools: Array = [-3.6, -2.4, -1.2, 1.2, 2.4, 3.6, 4.8, -4.8]
	if cmax.z - cmin.z > 10.6:
		stools = []
		var sz := cmin.z + 0.6
		while sz < cmax.z - 0.5:
			stools.append(sz)
			sz += 1.2
	for z in stools:
		var sx := cmax.x + 0.75
		LookMeshKit.mi(self, LookMeshKit.cyl(0.03, 0.03, 0.76, 10), brass, Vector3(sx, 0.38, z))
		LookMeshKit.mi(self, LookMeshKit.cyl(0.2, 0.2, 0.07, 10), mats.flat(Color("#6a2a24"), 0.8), Vector3(sx, 0.78, z))
	# Warm hanging lamps over the counter and the room, on cords from the ceiling.
	var roof: Dictionary = town.get_box("cantina_roof")
	var ceiling := float(roof.min[1]) if not roof.is_empty() else 4.2     # issue #261: the rave's canopy over the bar
	# Issue #261: a club can turn the house lights down ("club": { "dim" }); issue
	# #1016: or the cantina its own ("cantina": { "dim" }), the three over the
	# counter then only half as far down, so the bar stays a bright spot.
	var dim := house_dim(town)
	var own_dim := (town.data.get("cantina", {}) as Dictionary).has("dim")
	var lamp_glow := mats.glow(Color("#ffb060"))
	lamp_glow.emission_energy_multiplier = 3.0
	var lamps := [Vector3(cmin.x + 0.5, 3.3, -4.0), Vector3(cmin.x + 0.5, 3.3, 0.0), Vector3(cmin.x + 0.5, 3.3, 3.5)]
	var over_bar := lamps.size()
	for id in ["cantina_table_1", "cantina_table_2", "cantina_table_3"]:
		var t: Dictionary = town.get_box(id)
		if not t.is_empty():
			lamps.append(transform.affine_inverse() * Vector3((float(t.min[0]) + float(t.max[0])) * 0.5, 3.6, (float(t.min[2]) + float(t.max[2])) * 0.5))
	for li in lamps.size():
		var p: Vector3 = lamps[li]
		LookMeshKit.mi(self, LookMeshKit.cyl(0.008, 0.008, ceiling - p.y, 10), brass, Vector3(p.x, (p.y + ceiling) * 0.5, p.z))
		LookMeshKit.mi(self, LookMeshKit.cyl(0.22, 0.22, 0.18, 10), mats.flat(Color("#2a2420"), 0.6, 0.5), p)
		var bulb := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.07
		s.height = 0.14
		bulb.mesh = s
		bulb.material_override = lamp_glow
		bulb.position = p + Vector3(0, -0.1, 0)
		add_child(bulb)
		var l := OmniLight3D.new()
		l.light_color = Color("#ffb070")
		l.light_energy = LAMP_ENERGY * (lerpf(dim, 1.0, 0.5) if own_dim and li < over_bar else dim)
		l.omni_range = 10.0
		l.omni_attenuation = 1.0
		l.shadow_enabled = false
		l.position = p + Vector3(0, -0.25, 0)
		add_child(l)
	_add_fill(town, back_x, ceiling, dim)
	if own_dim:
		_stage_light(town)


# ------------------------------------------------------------------ the curved bar

## Issue #392: the moon rave's bar at the back of the dome (TownGen._dome_bar):
## the counter bowed toward the room in pieces, its curve on bar_counter's "arc".
## A top along the whole curve, a brass foot rail and stools along its front, and
## the back bar (cabinet, three shelves of bottles, a panel and the framed deck)
## curved along the dome's wall behind her. Batched: one mesh a material (the
## bottles one a colour). The taps stand on the straight middle, where she is.
func _dress_arc(town, counter: Dictionary) -> void:
	var a: Dictionary = counter.arc
	var arc := { "c": TownGen._v2(a.c), "r": float(a.r), "back": TownGen._v2(a.back) }
	var half := deg_to_rad(float(a.half_deg))
	var hd := float(a.get("depth", 1.2)) * 0.5
	var top_y := counter_max.y
	var world := Node3D.new()        # its children in the scene's space
	world.name = "CurvedBar"
	world.transform = transform.affine_inverse()
	add_child(world)
	var wood := mats.flat(Color("#5a3a24"), 0.7)
	var dark_wood := mats.flat(Color("#3a2618"), 0.75)
	var brass := mats.flat(Color("#b08e50"), 0.35, 0.8)
	var top := mats.flat(Color("#2e2620"), 0.35, 0.2)
	var steps := 32
	var bar_pts := func(out: float, extra := 0.0) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in steps + 1:
			pts.append(TownGen.bar_point(arc, lerpf(-half - extra, half + extra, float(i) / steps), out))
		return pts
	# The top, a hand past the counter all round.
	LookMeshKit.mi(world, band_mesh(bar_pts.call(hd + 0.1, 0.004), bar_pts.call(-hd - 0.1, 0.004), top_y, top_y + 0.06), top, Vector3.ZERO)
	# Foot rail and stools along the front.
	var rail := PrimBatch.new()
	var rail_pts: PackedVector2Array = bar_pts.call(hd + 0.25)
	for i in rail_pts.size() - 1:
		rail.add(LookMeshKit.cyl(0.03, 0.03, rail_pts[i].distance_to(rail_pts[i + 1]) + 0.02, 8), _along(rail_pts[i], rail_pts[i + 1], 0.2))
	var poles := PrimBatch.new()
	var seats := PrimBatch.new()
	var r_stool := float(arc.r) + hd + 0.75
	var n_stools := int(2.0 * half * r_stool / 1.2)
	for i in n_stools:
		var p := TownGen.bar_point(arc, lerpf(-half, half, (i + 0.5) / n_stools), hd + 0.75)
		poles.add(LookMeshKit.cyl(0.03, 0.03, 0.76, 10), Transform3D(Basis.IDENTITY, Vector3(p.x, 0.38, p.y)))
		seats.add(LookMeshKit.cyl(0.2, 0.2, 0.07, 10), Transform3D(Basis.IDENTITY, Vector3(p.x, 0.78, p.y)))
	LookMeshKit.mi(world, rail.commit(), brass, Vector3.ZERO)
	LookMeshKit.mi(world, poles.commit(), brass, Vector3.ZERO)
	LookMeshKit.mi(world, seats.commit(), mats.flat(Color("#6a2a24"), 0.8), Vector3.ZERO)
	# The back bar, along the wall behind her.
	var w: Array = a.get("wall", [])
	if w.size() >= 3:
		var wc := Vector2(float(w[0]), float(w[1]))
		var rb := float(w[2])
		var mid := TownGen.bar_point(arc, 0.0, 0.0)
		var d0 := (mid - wc).normalized()
		var r0 := Vector2(d0.y, -d0.x)
		var bh := asin(clampf(float(a.get("back_span", 8.0)) / rb, 0.0, 1.0))
		var wall_pts := func(rr: float) -> PackedVector2Array:
			var pts := PackedVector2Array()
			for i in steps + 1:
				var t := lerpf(-bh, bh, float(i) / steps)
				pts.append(wc + d0 * rr * cos(t) + r0 * rr * sin(t))
			return pts
		LookMeshKit.mi(world, band_mesh(wall_pts.call(rb), wall_pts.call(rb + 0.16), 0.0, 3.8), dark_wood, Vector3.ZERO)     # its panel
		LookMeshKit.mi(world, band_mesh(wall_pts.call(rb - 0.7), wall_pts.call(rb), 0.0, 1.0), wood, Vector3.ZERO)          # the cabinet
		var shelves := PrimBatch.new()
		var glass: Dictionary = {}       # colour -> PrimBatch
		var cols := [Color("#7fb07a"), Color("#c98a3a"), Color("#6a2a24"), Color("#c9b896"), Color("#4a6a8a"), Color("#e0a050")]
		for k in 3:
			var y := 1.2 + k * 0.55
			LookMeshKit.mi(world, band_mesh(wall_pts.call(rb - 0.4), wall_pts.call(rb), y - 0.025, y + 0.025), dark_wood, Vector3.ZERO)
			var rng := RandomNumberGenerator.new()
			rng.seed = 11 + k
			var arc_len := 2.0 * bh * (rb - 0.2)
			var u := 0.25
			while u < arc_len - 0.2:
				var t := lerpf(-bh, bh, u / arc_len)
				var hb := rng.randf_range(0.22, 0.38)
				var ci := rng.randi() % cols.size()
				var rr := rb - 0.2 + rng.randf_range(-0.08, 0.08)
				var p := wc + d0 * rr * cos(t) + r0 * rr * sin(t)
				var br := rng.randf_range(0.035, 0.055)
				if not glass.has(ci):
					glass[ci] = PrimBatch.new()
				(glass[ci] as PrimBatch).add(LookMeshKit.cyl(br, br, hb, 10), Transform3D(Basis.IDENTITY, Vector3(p.x, y + 0.025 + hb * 0.5, p.y)))
				(glass[ci] as PrimBatch).add(LookMeshKit.cyl(0.015, 0.015, 0.1, 10), Transform3D(Basis.IDENTITY, Vector3(p.x, y + 0.025 + hb + 0.05, p.y)))
				u += rng.randf_range(0.14, 0.3)
		for ci in glass:
			var col: Color = cols[ci]
			var g := StandardMaterial3D.new()
			g.albedo_color = Color(col.r, col.g, col.b, 0.75)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.roughness = 0.15
			g.emission_enabled = true
			g.emission = col
			g.emission_energy_multiplier = 0.25
			LookMeshKit.mi(world, (glass[ci] as PrimBatch).commit(), g, Vector3.ZERO)
		# The framed card deck, her famous cursed deck, on the panel in the middle.
		var dp := wc + d0 * (rb - 0.03)
		var face := Basis(Vector3.UP, atan2(-d0.x, -d0.y))      # +z out to the room
		LookMeshKit.mi(world, LookMeshKit.box(Vector3(0.8, 0.5, 0.04)), brass, Vector3(dp.x, 2.95, dp.y), face)
		var dq := wc + d0 * (rb - 0.06)
		LookMeshKit.mi(world, LookMeshKit.box(Vector3(0.72, 0.42, 0.02)), mats.flat(Color("#1c1816"), 0.9), Vector3(dq.x, 2.95, dq.y), face)
		for k in 4:
			var cq := Vector3(dq.x, 2.95 + (k % 2) * 0.06 - 0.03, dq.y) + face.z * 0.015 + face.x * (-0.24 + k * 0.16)
			LookMeshKit.mi(world, LookMeshKit.box(Vector3(0.11, 0.16, 0.01)), mats.flat(Color("#e8dcc0"), 0.8), cq, face)
	# Taps on the straight middle (the bar's own frame, as every bar's).
	for z in [-1.5, -1.1, -0.7]:
		LookMeshKit.mi(self, LookMeshKit.cyl(0.025, 0.025, 0.34, 10), brass, Vector3(counter_min.x + 0.4, top_y + 0.2, z))
		LookMeshKit.mi(self, LookMeshKit.box(Vector3(0.05, 0.1, 0.03)), dark_wood, Vector3(counter_min.x + 0.4, top_y + 0.4, z))
	# Warm lamps over her side of the counter, hung from the canopy.
	var ceiling := 4.2
	var dim := house_dim(town)
	var lamp_glow := mats.glow(Color("#ffb060"))
	lamp_glow.emission_energy_multiplier = 3.0
	for u in [-0.6, 0.0, 0.6]:
		var q := TownGen.bar_point(arc, half * u, -hd - 0.5)
		var p := Vector3(q.x, 3.3, q.y)
		LookMeshKit.mi(world, LookMeshKit.cyl(0.008, 0.008, ceiling - p.y, 10), brass, Vector3(p.x, (p.y + ceiling) * 0.5, p.z))
		LookMeshKit.mi(world, LookMeshKit.cyl(0.22, 0.22, 0.18, 10), mats.flat(Color("#2a2420"), 0.6, 0.5), p)
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.07
		sm.height = 0.14
		bulb.mesh = sm
		bulb.material_override = lamp_glow
		bulb.position = p + Vector3(0, -0.1, 0)
		world.add_child(bulb)
		var l := OmniLight3D.new()
		l.light_color = Color("#ffb070")
		l.light_energy = LAMP_ENERGY * dim
		l.omni_range = 10.0
		l.omni_attenuation = 1.0
		l.shadow_enabled = false
		l.position = p + Vector3(0, -0.25, 0)
		world.add_child(l)


## A rod lying from `a` to `b` (floor points), `y` up: an upright cylinder turned onto its side.
static func _along(a: Vector2, b: Vector2, y: float) -> Transform3D:
	var d := Vector3(b.x - a.x, 0, b.y - a.y).normalized()
	var x := Vector3.UP.cross(d).normalized()
	return Transform3D(Basis(x, d, x.cross(d)), Vector3((a.x + b.x) * 0.5, y, (a.y + b.y) * 0.5))


## A slab between two lines on the floor drawn side by side (`front` and `back`,
## as many points each), from `y0` to `y1`: its top, bottom, both long sides and
## both ends. The curved bar's top, panel, cabinet and shelves, and the rave's
## canopy over it. Built from its own numbers (render rule 5).
static func band_mesh(front: PackedVector2Array, back: PackedVector2Array, y0: float, y1: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var uv := PackedVector2Array()
	var quad := func(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3) -> void:
		# Two triangles, wound so `n` is their front (clockwise seen from n's side).
		for t in [[p0, p1, p2], [p0, p2, p3]]:
			var a: Vector3 = t[0]
			var b: Vector3 = t[1]
			var c: Vector3 = t[2]
			if (b - a).cross(c - a).dot(n) > 0.0:
				var sw := b
				b = c
				c = sw
			for q in [a, b, c]:
				v.append(q)
				nm.append(n)
				uv.append(Vector2(q.x + q.y * 0.3, q.z + q.y * 0.3) * 0.5)
	var n := mini(front.size(), back.size())
	for i in n - 1:
		var f0 := front[i]
		var f1 := front[i + 1]
		var b0 := back[i]
		var b1 := back[i + 1]
		quad.call(Vector3(f0.x, y1, f0.y), Vector3(f1.x, y1, f1.y), Vector3(b1.x, y1, b1.y), Vector3(b0.x, y1, b0.y), Vector3.UP)
		quad.call(Vector3(f0.x, y0, f0.y), Vector3(f1.x, y0, f1.y), Vector3(b1.x, y0, b1.y), Vector3(b0.x, y0, b0.y), Vector3.DOWN)
		var out := Vector2(f1.y - f0.y, f0.x - f1.x).normalized()        # across the front line, away from the back one
		if out.dot(f0 - b0) < 0.0:
			out = -out
		quad.call(Vector3(f0.x, y0, f0.y), Vector3(f1.x, y0, f1.y), Vector3(f1.x, y1, f1.y), Vector3(f0.x, y1, f0.y), Vector3(out.x, 0, out.y))
		quad.call(Vector3(b0.x, y0, b0.y), Vector3(b1.x, y0, b1.y), Vector3(b1.x, y1, b1.y), Vector3(b0.x, y1, b0.y), Vector3(-out.x, 0, -out.y))
	for e in [[0, 1], [n - 1, n - 2]]:
		var f := front[e[0]]
		var b := back[e[0]]
		var nx := front[e[0]] - front[e[1]]
		var en := Vector3(nx.x, 0, nx.y).normalized()
		quad.call(Vector3(f.x, y0, f.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(f.x, y1, f.y), en)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Soft warm light from under the roof over the four quarters of the room, so the
## corners and tables read without lifting the bar's pools of light.
## How far the house lights are turned down (1 = as built): the cantina's own
## ("cantina": { "dim" }, issue #1016), else the club's (issue #261).
static func house_dim(town) -> float:
	var club: Dictionary = town.data.get("club", {})
	return float((town.data.get("cantina", {}) as Dictionary).get("dim", club.get("dim", 1.0)))


## Issue #1016: in a cantina with its house lights down, one warm-pink light over
## the stage so its dancer is the brightest thing in the dark room. One light, no
## fixture: the stage's own spot, in place of the house light it lost.
func _stage_light(town) -> void:
	var st: Dictionary = town.get_box("cantina_stage")
	if st.is_empty():
		return
	var c := Vector3((float(st.min[0]) + float(st.max[0])) * 0.5, float(st.max[1]) + 3.4, (float(st.min[2]) + float(st.max[2])) * 0.5)
	var l := OmniLight3D.new()
	l.name = "StageLight"
	l.light_color = Color("#ff7ad0")
	l.light_energy = STAGE_ENERGY
	l.omni_range = 6.5
	l.omni_attenuation = 1.2
	l.shadow_enabled = false
	l.position = transform.affine_inverse() * c
	add_child(l)


func _add_fill(town, west_x: float, ceiling: float, dim := 1.0) -> void:
	var east: Dictionary = town.get_box("cantina_wall_e_s")
	var north: Dictionary = town.get_box("cantina_wall_n")
	var south: Dictionary = town.get_box("cantina_wall_s")
	var x0 := west_x
	var x1 := 0.0
	var z0 := 0.0
	var z1 := 0.0
	var body: Dictionary = town.get_box("cantina_body")
	if not body.is_empty():
		# Issue #237: the round room's quarters are those of the square inside it.
		var info := RingWall.info(body)
		var h := float(info.ri) * 0.75
		x0 = float(info.c.x) - h
		x1 = float(info.c.x) + h
		z0 = float(info.c.z) - h
		z1 = float(info.c.z) + h
	elif east.is_empty() or north.is_empty() or south.is_empty():
		return
	else:
		x1 = float(east.min[0])
		z0 = float(south.max[2])
		z1 = float(north.min[2])
	for fx in [0.25, 0.75]:
		for fz in [0.25, 0.75]:
			var l := OmniLight3D.new()
			l.name = "CantinaFill"
			l.light_color = Color("#ffc890")
			l.light_energy = FILL_ENERGY * dim
			l.omni_range = maxf(x1 - x0, z1 - z0) * 0.6
			l.omni_attenuation = 0.8
			l.shadow_enabled = false
			l.position = Vector3(lerpf(x0, x1, fx), ceiling - 1.5, lerpf(z0, z1, fz))
			add_child(l)
			fills.append(l)


# ------------------------------------------------------------------ served bottles

## The colour for the next bottle she fetches: round the palette, so two in a row
## never match (even when two drinks are ordered back to back).
func take_color() -> Color:
	var c := Color(SERVED_COLORS[_colors_given % SERVED_COLORS.size()])
	_colors_given += 1
	return c


## A bottle (body and neck), origin at its base, in `color`.
func make_bottle(color: Color) -> Node3D:
	return bottle_mesh(color)


## The same bottle for anyone (issue #261: the club crowd holds one).
static func bottle_mesh(color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "ServedBottle"
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(color.r, color.g, color.b, 0.82)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.12
	glass.emission_enabled = true
	glass.emission = color
	glass.emission_energy_multiplier = 0.35
	for part in [[0.05, 0.24, 0.12], [0.017, 0.09, 0.285]]:
		var m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = part[0]
		c.bottom_radius = part[0]
		c.height = part[1]
		c.radial_segments = 10
		m.mesh = c
		m.material_override = glass
		m.position = Vector3(0, part[2], 0)
		root.add_child(m)
	root.set_meta("color", color)
	return root


## Where bottle number `i` stands: on her side of the counter top, in a row
## starting just beside her (the taps are on her other side), within reach.
## In the scene's space (counter_min / max and serve_z are in the bar's frame).
func slot(i: int) -> Vector3:
	var z := serve_z + 0.25 + (i % SERVED_MAX) * SERVED_GAP
	var local := Vector3(counter_min.x + 0.45, counter_max.y + 0.06, minf(z, counter_max.z - 0.2))
	return global_transform * local if is_inside_tree() else transform * local


## Issue #392: she stands at `at` (the scene's space): the next bottles go beside her.
func serve_at(at: Vector3) -> void:
	serve_z = (transform.affine_inverse() * at).z


## Put `bottle` down on the next free spot; the oldest goes once the row is full.
## Returns where it stands.
func set_down(bottle: Node3D) -> Vector3:
	if served.size() >= SERVED_MAX:
		var old: Node3D = served.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var at := slot(served_count)
	if bottle.get_parent() != self:
		if bottle.get_parent() != null:
			bottle.get_parent().remove_child(bottle)
		add_child(bottle)
	bottle.global_position = at
	bottle.rotation = Vector3.ZERO
	served.append(bottle)
	served_count += 1
	return at
