extends RefCounted
## The palace at the head of a town's main street (the kit's "palace" block; the
## red port's Crown): a walk-in building of two floors, as town data like every
## other block, so the validator, the colliders and the navmesh take it as they
## take a house. TownPalaceLook draws it in the casa style over these boxes.
##
## Its plan, from the back wall (west) to the front (east, the street), `depth`
## by `width`:
##
##   the hall      in the middle, two floors high: the holo map of the city on a
##                 round dais, two flights of stairs up its side walls to a
##                 gallery across its back, a balcony inside over its door;
##   the wings     one each side, a floor high, two rooms each (a cross wall and
##                 a doorway), open to the hall through two arches;
##   the loggia    across the front, behind a row of columns: the hall's door
##                 and a door into each wing;
##   upstairs      each wing's roof is a terrace behind a parapet, reached from
##                 the gallery through a doorway; the loggia's roof is the front
##                 balcony over the forecourt, and a doorway from it leads onto
##                 the hall's inside balcony.
##
## Boxes are "palace_*" in zone "palace". A wall under a floor is "under_roof"
## (the navmesh keeps the floor over it walkable). The court (the kit's
## `palace.court`: a soldier and the looks dealt in turn) walks loops on the
## ground floor and stands at the holo, on the gallery, the balcony and a terrace.

const TAGS := { 1.0: "n", -1.0: "s" }


## Builds the palace with its back wall at x `x0`, centred on the street (z 0),
## into `gen` (a TownGen). Returns { x0, end, z0, z1 } like TownGen._cantina.
static func stamp(gen, x0: float, pk: Dictionary) -> Dictionary:
	var d := float(pk.get("depth", 40.0))
	var w := float(pk.get("width", 60.0))
	var t := float(pk.get("wall", 0.6))
	var h1 := float(pk.get("storey", 4.5))
	var slab := float(pk.get("slab", 0.3))
	var h2 := float(pk.get("hall_height", 9.5))
	var par := float(pk.get("parapet", 1.0))
	var hh := float(pk.get("hall_half", 10.0))
	var lg := float(pk.get("loggia", 6.0))
	var col := float(pk.get("column", 0.8))
	var hw := w * 0.5
	var xf := d - lg                 # the loggia's back: the front wall's outside face
	var under := { "under_roof": true }
	# One box, in the palace's own metres (x from the back wall, z across).
	var put := func(id: String, kind: String, a: Vector3, b: Vector3, extra: Dictionary = {}) -> void:
		gen._layout_box("palace_" + id, "palace", kind,
			[snappedf(x0 + minf(a.x, b.x), 0.01), snappedf(minf(a.y, b.y), 0.01), snappedf(minf(a.z, b.z), 0.01)],
			[snappedf(x0 + maxf(a.x, b.x), 0.01), snappedf(maxf(a.y, b.y), 0.01), snappedf(maxf(a.z, b.z), 0.01)], extra)

	# ---- the outside walls: the hall's to its roof, the wings' to their parapets
	put.call("back_hall", "wall", Vector3(0, 0, -hh), Vector3(t, h2, hh))
	var sd: Array = pk.get("side_door", [22.0, 25.0])       # the north wall's door (toward the cantina)
	var door_h := float(pk.get("door_height", 3.2))
	for sg: float in [1.0, -1.0]:
		var n := str(TAGS[sg])
		put.call("back_" + n, "wall", Vector3(0, 0, sg * hh), Vector3(t, h1 + par, sg * hw))
		if sg > 0.0 and sd.size() == 2:
			put.call("side_n_w", "wall", Vector3(t, 0, hw - t), Vector3(float(sd[0]), h1 + par, hw))
			put.call("side_n_e", "wall", Vector3(float(sd[1]), 0, hw - t), Vector3(d, h1 + par, hw))
			put.call("side_n_lintel", "overhead", Vector3(float(sd[0]), door_h, hw - t), Vector3(float(sd[1]), h1 + par, hw))
		else:
			put.call("side_" + n, "wall", Vector3(t, 0, sg * (hw - t)), Vector3(d, h1 + par, sg * hw))

	# ---- the hall's side walls: two arches to the wing below, a doorway to the terrace above
	var arches: Array = pk.get("arches", [[19.0, 23.0], [27.0, 31.0]])
	var arch_h := float(pk.get("arch_height", 3.4))
	var up: Array = pk.get("upper_door", [2.0, 5.0])
	var up_h := float(pk.get("upper_door_height", 2.7))
	for sg: float in [1.0, -1.0]:
		var n := str(TAGS[sg])
		var za := sg * (hh - t)
		var zb := sg * hh
		var at := t
		var k := 1
		for a in arches:
			put.call("hall_%s_%d" % [n, k], "wall", Vector3(at, 0, za), Vector3(float(a[0]), h1, zb), under)
			put.call("hall_%s_arch_%d" % [n, k], "overhead", Vector3(float(a[0]), arch_h, za), Vector3(float(a[1]), h1, zb))
			at = float(a[1])
			k += 1
		put.call("hall_%s_%d" % [n, k], "wall", Vector3(at, 0, za), Vector3(xf - t, h1, zb), under)
		put.call("hall_%s_up_w" % n, "wall", Vector3(t, h1, za), Vector3(float(up[0]), h2, zb))
		put.call("hall_%s_up_e" % n, "wall", Vector3(float(up[1]), h1, za), Vector3(xf - t, h2, zb))
		put.call("hall_%s_up_lintel" % n, "overhead", Vector3(float(up[0]), h1 + up_h, za), Vector3(float(up[1]), h2, zb))

	# ---- the hall's front wall: the great door, the balcony door over it
	var gd := float(pk.get("door_half", 2.5))
	var gd_h := float(pk.get("great_door_height", 3.6))
	var bd := float(pk.get("balcony_door_half", 1.5))
	for sg: float in [1.0, -1.0]:
		var n := str(TAGS[sg])
		put.call("front_hall_" + n, "wall", Vector3(xf - t, 0, sg * gd), Vector3(xf, h1, sg * hh), under)
		put.call("front_hall_up_" + n, "wall", Vector3(xf - t, h1, sg * bd), Vector3(xf, h2, sg * hh))
	put.call("door_lintel", "overhead", Vector3(xf - t, gd_h, -gd), Vector3(xf, h1, gd))
	put.call("balcony_door_lintel", "overhead", Vector3(xf - t, h1 + up_h, -bd), Vector3(xf, h2, bd))

	# ---- the wings: a front wall with a door off the loggia, a cross wall with a doorway
	var wd: Array = pk.get("wing_door", [18.0, 21.0])       # across (z), both walls
	var cross := float(pk.get("cross_wall", 17.0))
	var low := h1 - slab                                    # these stand under the terrace's slab
	for sg: float in [1.0, -1.0]:
		var n := str(TAGS[sg])
		for wall in [["front", xf - t, xf], ["cross", cross - t * 0.5, cross + t * 0.5]]:
			var xa := float(wall[1])
			var xb := float(wall[2])
			put.call("wing_%s_%s_a" % [n, wall[0]], "wall", Vector3(xa, 0, sg * hh), Vector3(xb, low, sg * float(wd[0])), under)
			put.call("wing_%s_%s_b" % [n, wall[0]], "wall", Vector3(xa, 0, sg * float(wd[1])), Vector3(xb, low, sg * (hw - t)), under)
			put.call("wing_%s_%s_lintel" % [n, wall[0]], "overhead", Vector3(xa, door_h, sg * float(wd[0])), Vector3(xb, low, sg * float(wd[1])))

	# ---- the loggia: columns, the beam over them, the balcony's parapet on the beam
	var bay := float(pk.get("bay", 6.0))
	var col_h := float(pk.get("column_height", 3.6))
	var zc := bay * 0.5
	var ci := 1
	while zc + col * 0.5 < hw - t:
		for sg: float in [1.0, -1.0]:
			put.call("column_%s_%d" % [TAGS[sg], ci], "solid", Vector3(d - col, 0, sg * (zc - col * 0.5)), Vector3(d, col_h, sg * (zc + col * 0.5)), under)
		zc += bay
		ci += 1
	put.call("arcade_beam", "overhead", Vector3(d - col, col_h, -(hw - t)), Vector3(d, h1, hw - t))
	put.call("balcony_parapet", "wall", Vector3(d - 0.5, h1, -(hw - t)), Vector3(d, h1 + par, hw - t))

	# ---- the floors upstairs
	var gal := float(pk.get("gallery", 6.0))
	var inb := float(pk.get("inner_balcony", 3.0))
	var rail := float(pk.get("rail", 0.2))
	# A flight's run: no shorter than storey x TownNav's cell_size / agent_max_climb
	# (11.25 m for 4.5 m), or the navmesh bakes it as islands and nobody paths up it.
	var st: Dictionary = pk.get("stair", {})
	var st_w := float(st.get("width", 2.5))
	var st_run := float(st.get("run", 12.0))
	var zi := hh - t                                        # the hall's inside half width
	put.call("gallery", "floor", Vector3(t, low, -zi), Vector3(gal, h1, zi))
	put.call("gallery_rail", "wall", Vector3(gal - rail, h1, -(zi - st_w)), Vector3(gal, h1 + par, zi - st_w))
	put.call("inner_balcony", "floor", Vector3(xf - t - inb, low, -zi), Vector3(xf - t, h1, zi))
	put.call("inner_rail", "wall", Vector3(xf - t - inb, h1, -zi), Vector3(xf - t - inb + rail, h1 + par, zi))
	put.call("balcony", "floor", Vector3(xf, low, -(hw - t)), Vector3(d - col, h1, hw - t))
	for sg: float in [1.0, -1.0]:
		var n := str(TAGS[sg])
		put.call("terrace_" + n, "floor", Vector3(t, low, sg * hh), Vector3(xf, h1, sg * (hw - t)))
		# The stairs: a flight up the side wall to the gallery, a stepped wall down its open side.
		put.call("stair_" + n, "ramp", Vector3(gal, 0, sg * (zi - st_w)), Vector3(gal + st_run, h1, sg * zi), { "rise_toward": "-x" })
		# (The flight is solid to the floor: its back, under the gallery, is walled off.)
		put.call("stair_%s_back" % n, "wall", Vector3(gal - rail, 0, sg * (zi - st_w)), Vector3(gal, low, sg * zi), under)
		var steps := 3
		for i in steps:
			var xa := gal + st_run * i / steps
			var xb := gal + st_run * (i + 1) / steps
			put.call("stair_%s_wall_%d" % [n, i + 1], "wall", Vector3(xa, 0, sg * (zi - st_w - rail)), Vector3(xb, h1 * (steps - i) / steps + par, sg * (zi - st_w)))

	# ---- the holo map's dais, and a table a room
	var holo: Dictionary = pk.get("holo", {})
	var hx := float(holo.get("at", 22.0))
	var hr := float(holo.get("r", 3.0))
	put.call("holo", "cover", Vector3(hx - hr, 0, -hr), Vector3(hx + hr, float(holo.get("h", 0.5)), hr), { "shape": "round" })
	var n_t := 1
	for tb in pk.get("tables", []):
		var a: Array = tb.min
		var b: Array = tb.max
		var extra := { "table": str(tb.get("as", "table")) }
		if str(tb.get("shape", "")) == "round":
			extra["shape"] = "round"
		put.call("table_%d" % n_t, "cover", Vector3(float(a[0]), 0, float(a[1])), Vector3(float(b[0]), float(tb.get("h", 0.85)), float(b[1])), extra)
		n_t += 1

	_court(gen, x0, pk, { "d": d, "hx": hx, "hr": hr, "h1": h1, "gal": gal, "xf": xf, "wd": wd, "arches": arches, "hh": hh, "hw": hw, "t": t })
	gen._core.append(Rect2(x0, -hw, d, w))
	gen._zones.append({ "id": "palace", "min": [x0, -hw], "max": [x0 + d, hw] })
	return { "x0": x0, "end": x0 + d, "z0": -hw, "z1": hw }


## The court: walkers on loops through the ground floor, the rest standing where
## there is something to look at. Each is the court's soldier in the next look.
static func _court(gen, x0: float, pk: Dictionary, g: Dictionary) -> void:
	var court: Dictionary = pk.get("court", {})
	if court.is_empty():
		return
	var soldier := str(court.get("soldier", "local_resident"))
	var looks: Array = court.get("looks", [])
	var count := [0]
	var who := func(id: String, pos: Vector3, face: Vector3, route: Array = []) -> void:
		var mk := { "id": id, "pos": [snappedf(x0 + pos.x, 0.01), pos.y, snappedf(pos.z, 0.01)], "role": "ambient", "soldier": soldier,
			"face": [snappedf(x0 + face.x, 0.01), face.y, snappedf(face.z, 0.01)] }
		if not looks.is_empty():
			mk["profile"] = { "archetype": str(looks[count[0] % looks.size()]) }
		count[0] += 1
		if not route.is_empty():
			var pts: Array = []
			for p in route:
				pts.append([snappedf(x0 + float(p[0]), 0.01), snappedf(float(p[1]), 0.01)])
			gen._routes.append({ "id": "walk_" + id, "points": pts })
			mk["patrol"] = "walk_" + id
		gen._markers.append(mk)
	var hx := float(g.hx)
	var out := float(g.hr) + 2.6            # the loop round the holo
	var a2: Array = (g.arches as Array)[-1]
	var a1: Array = (g.arches as Array)[0]
	var ax2 := (float(a2[0]) + float(a2[1])) * 0.5
	var ax1 := (float(a1[0]) + float(a1[1])) * 0.5
	var dz := (float(g.wd[0]) + float(g.wd[1])) * 0.5       # the wing doors' middle
	var lx := float(g.xf) + (float(g.d) - float(g.xf)) * 0.5
	var walkers := int(court.get("walkers", 4))
	var loops := [
		# round the holo
		[[hx - out, -out], [hx + out - 0.4, -out], [hx + out - 0.4, out], [hx - out, out], [hx - out, -out]],
		# the hall, a wing's front room, the loggia and back in by the great door (north, then south the other way)
		[[ax2, 5.0], [ax2, dz], [lx, dz], [lx, 0.0], [ax2, 0.0], [ax2, 5.0]],
		[[ax2, -5.0], [ax2, 0.0], [lx, 0.0], [lx, -dz], [ax2, -dz], [ax2, -5.0]],
		# the hall and the north wing's two rooms
		[[ax1, 7.5], [ax1, dz], [6.0, dz], [6.0, 14.0], [12.0, 14.0], [12.0, dz], [ax1, dz], [ax1, 7.5]],
		[[ax1, -7.5], [ax1, -dz], [6.0, -dz], [6.0, -14.0], [12.0, -14.0], [12.0, -dz], [ax1, -dz], [ax1, -7.5]],
	]
	for i in mini(walkers, loops.size()):
		var r: Array = loops[i]
		who.call("palace_court_%d" % (i + 1), Vector3(float(r[0][0]), 0, float(r[0][1])), Vector3(float(r[1][0]), 0, float(r[1][1])), r)
	var h1 := float(g.h1)
	var stand := [
		[Vector3(hx - 1.4, 0, -float(g.hr) - 0.75), Vector3(hx, 0, 0)],                 # at the holo
		[Vector3(hx + 0.6, 0, float(g.hr) + 0.9), Vector3(hx, 0, 0)],
		[Vector3(float(g.gal) - 1.5, h1, 0.0), Vector3(hx, h1, 0)],                     # on the gallery, over the holo
		[Vector3(float(g.d) - 2.4, h1, 6.0), Vector3(float(g.d) + 30.0, h1, 6.0)],      # on the front balcony, over the forecourt
		[Vector3(20.0, h1, (float(g.hh) + float(g.hw)) * 0.5 + 3.0), Vector3(20.0, h1, float(g.hw) + 30.0)],   # on the north terrace
		[Vector3(float(g.d) - 2.4, h1, -9.0), Vector3(float(g.d) + 30.0, h1, -14.0)],
	]
	var n := int(court.get("standing", 5))
	for i in mini(n, stand.size()):
		who.call("palace_court_s%d" % (i + 1), stand[i][0], stand[i][1])
	# Out front: a turn along the palace's face, clear of the stalls.
	var fore := int(court.get("forecourt", 2))
	for i in fore:
		var xa := float(g.d) + 3.2 + i * 2.6
		var zr := float(g.hw) - 6.0 - i * 5.0
		var sgn := 1.0 if i % 2 == 0 else -1.0
		var r := [[xa, -sgn * zr], [xa, sgn * zr], [xa + 1.6, sgn * zr], [xa + 1.6, -sgn * zr], [xa, -sgn * zr]]
		who.call("palace_court_f%d" % (i + 1), Vector3(xa, 0, -sgn * zr), Vector3(xa, 0, sgn * zr), r)
