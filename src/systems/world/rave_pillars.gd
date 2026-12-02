class_name RavePillars
extends Node3D
## The moon rave's light pillars (the kit's club_dome "pillars", boxes from
## TownGen._dome_pillars): four tall dark columns, each with three thin rings
## round it, that are the room's big lights. Dark most of the time; every
## `quiet_s` + `show_s` seconds a show: light falls down them from the top to the
## bottom, a segment at a time (`seg` metres, so it steps like a strobe), a
## bright head with a dimmer tail, in turn round the four in one of four
## patterns, a different one and different colours each time. A ring lights up
## as the head passes it, and a light rides the head so the colour washes the
## floor. Dark while the club is quiet (the DJ dead), on its props' rule.
##
## Render rules: the columns, seams, plinths and rings are one mesh a material
## (PrimBatch); each pillar adds a head, a tail, three ring edges and one light,
## and the head, tail and light are hidden while it is dark. No new shader.

const TRAIL := 3            ## segments in the tail above the head
const TRAIL_ENERGY := 2.2
const HEAD_ENERGY := 7.0
const RING_ENERGY := 6.0

var props: ClubProps
var t := 0.0
var quiet := 10.0
var show := 5.0
var seg := 0.8
var colors: Array = []
var pillars: Array = []     ## { base: Vector3, h, r, head, tail, head_mat, tail_mat, light, rings: [{ y, mat, glow }] }


## Build the pillars at `at` (scene points on the floor) from the kit's numbers `pk`.
func build(p_props: ClubProps, pk: Dictionary, at: Array) -> void:
	name = "RavePillars"
	props = p_props
	quiet = float(pk.get("quiet_s", 10.0))
	show = float(pk.get("show_s", 5.0))
	seg = maxf(0.2, float(pk.get("seg", 0.8)))
	colors = Dressing.list("club", "rave_pillars", "#ff2bd6", 1)
	var r := float(pk.get("r", 0.45))
	var h := float(pk.get("height", 20.0))
	var lip := float(pk.get("lip", 0.3))
	var ring_t := float(pk.get("ring_t", 0.12))
	var glass_mat := ClubTextures.brushed(Dressing.c("club", "pillar_glass", "#0e0e12"), 0.4)
	var metal_mat := ClubTextures.brushed(Dressing.c("club", "pillar_metal", "#2a2a30"), 0.85)
	var glass := PrimBatch.new()
	var metal := PrimBatch.new()
	var nseg := int(floor(h / seg))
	for base in at:
		var b: Vector3 = base
		glass.add(LookMeshKit.cyl(r, r, h, 20), Transform3D(Basis.IDENTITY, b + Vector3(0, h * 0.5, 0)))
		metal.add(LookMeshKit.cyl(r + 0.25, r + 0.3, 0.35, 20), Transform3D(Basis.IDENTITY, b + Vector3(0, 0.175, 0)))      # plinth
		metal.add(LookMeshKit.cyl(r + 0.08, r + 0.14, 0.3, 20), Transform3D(Basis.IDENTITY, b + Vector3(0, h + 0.15, 0)))   # cap
		for k in range(1, nseg):                                                                                               # seams between the lights
			metal.add(LookMeshKit.cyl(r + 0.02, r + 0.02, 0.04, 20), Transform3D(Basis.IDENTITY, b + Vector3(0, h - k * seg, 0)))
		var rings: Array = []
		for ry in pk.get("rings", []):
			var y := float(ry)
			metal.add(LookMeshKit.cyl(r + lip, r + lip, ring_t, 24), Transform3D(Basis.IDENTITY, b + Vector3(0, y, 0)))
			var rm := ClubTextures.glow(colors[0], 0.0)
			var edge := TorusMesh.new()
			edge.inner_radius = r + lip - 0.015
			edge.outer_radius = r + lip + 0.025
			edge.rings = 32
			edge.ring_segments = 6
			var em := LookMeshKit.mi(self, edge, rm, b + Vector3(0, y, 0))
			em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rings.append({ "y": y, "mat": rm, "glow": 0.0 })
		var head_mat := ClubTextures.glow(colors[0], HEAD_ENERGY)
		var tail_mat := ClubTextures.glow(colors[0], TRAIL_ENERGY)
		var head := LookMeshKit.mi(self, LookMeshKit.cyl(r + 0.012, r + 0.012, seg - 0.05, 20), head_mat, b)
		var tail := LookMeshKit.mi(self, LookMeshKit.cyl(r + 0.01, r + 0.01, 1.0, 20), tail_mat, b)
		for m in [head, tail]:
			(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(m as MeshInstance3D).visible = false
		var light := OmniLight3D.new()
		light.omni_range = 10.0
		light.omni_attenuation = 1.2
		light.light_energy = 3.0
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		pillars.append({ "base": b, "h": h, "r": r, "head": head, "tail": tail, "head_mat": head_mat, "tail_mat": tail_mat,
			"light": light, "rings": rings })
	LookMeshKit.mi(self, glass.commit(), glass_mat, Vector3.ZERO)
	LookMeshKit.mi(self, metal.commit(), metal_mat, Vector3.ZERO)


func _process(dt: float) -> void:
	if pillars.is_empty():
		return
	var live := props == null or props._live()
	if live:
		t += dt
	var cycle := quiet + show
	var phase := fposmod(t, cycle)
	var events: Array = _events(int(floor(t / cycle))) if live and phase >= quiet else []
	var s := phase - quiet
	for i in pillars.size():
		_light(pillars[i], i, events, s, dt)


## Pillar `i` at `s` seconds into the show: the head on the segment the latest
## fall over it has reached, the tail behind it, the ring it passes lit.
func _light(p: Dictionary, i: int, events: Array, s: float, dt: float) -> void:
	var fall: Array = []
	for e in events:
		if int(e[0]) == i and s >= float(e[1]) and s < float(e[1]) + float(e[2]) * (1.0 + float(TRAIL + 1) * seg / float(p.h)):
			fall = e
	var head := p.head as MeshInstance3D
	var tail := p.tail as MeshInstance3D
	var light := p.light as OmniLight3D
	var h := float(p.h)
	var nseg := int(floor(h / seg))
	var at := -1
	if not fall.is_empty():
		at = int(floor((s - float(fall[1])) / float(fall[2]) * h / seg))      # segments down from the top
		var col: Color = colors[int(fall[3]) % colors.size()]
		for m in [p.head_mat, p.tail_mat]:
			(m as StandardMaterial3D).emission = col
			(m as StandardMaterial3D).albedo_color = col.darkened(0.5)
		light.light_color = col
		for rg in p.rings:
			(rg.mat as StandardMaterial3D).emission = col
	var base: Vector3 = p.base
	var head_y := h - (at + 0.5) * seg
	head.visible = at >= 0 and at < nseg
	light.visible = head.visible
	if head.visible:
		head.position = base + Vector3(0, head_y, 0)
		light.position = base + Vector3(0, head_y, 0)
	# The tail: the segments above the head, inside the pillar.
	var top_seg := maxi(at - TRAIL, 0)
	var bottom_seg := mini(at, nseg)          # exclusive: the head's own
	tail.visible = at >= 0 and bottom_seg > top_seg
	if tail.visible:
		var y_top := h - top_seg * seg
		var y_bot := h - bottom_seg * seg
		tail.position = base + Vector3(0, (y_top + y_bot) * 0.5, 0)
		tail.scale = Vector3(1, y_top - y_bot, 1)
	for rg in p.rings:
		if head.visible and absf(head_y - float(rg.y)) < seg:
			rg.glow = 1.0
		else:
			rg.glow = maxf(0.0, float(rg.glow) - dt * 2.5)
		(rg.mat as StandardMaterial3D).emission_energy_multiplier = float(rg.glow) * RING_ENERGY


## The falls in show number `c`: [pillar, start s, seconds top to bottom, colour].
## Four patterns in turn, each a little different every time round (the colours
## move on). All are over inside the show.
func _events(c: int) -> Array:
	var out: Array = []
	var n := pillars.size()
	var col := c * 2
	match posmod(c, 4):
		0:      # one after another, round the four
			for i in n:
				out.append([i, i * 0.9, 1.6, col + i])
		1:      # all four together, twice, a colour each time
			for i in n:
				out.append([i, 0.0, 2.0, col])
				out.append([i, 2.6, 2.0, col + 1])
		2:      # the diagonal pairs, back and forth
			for k in 4:
				for i in [k % 2, k % 2 + 2]:
					if i < n:
						out.append([i, k * 1.1, 1.3, col + k % 2])
		3:      # a quick chase twice round
			for j in n * 2:
				out.append([j % n, j * 0.5, 1.0, col + j])
	return out
