extends RefCounted
## Finds faces that share a plane (docs/RENDER_RULES.md rule 7b): two boxes'
## faces that point the same way, lie on the same plane and overlap. The
## renderer can not tell which is in front there, so the two flash as the
## camera moves. Faces that meet back to back (a kerb standing on its slab) or
## only share an edge are fine.
##
## boxes: [[Transform3D middle, Vector3 size, name, finish?]], all in one frame
## (Settlements.way_boxes, a place's piers, TownBuildings.audit). Returns
## [{ a, b, area (m2), at (Vector3), normal, same, covered }], one for each pair
## of faces. `covered`: a third box lies on the two, back to back, over the
## whole overlap (a shack's own roof sheet on its top), so neither is seen.
## `same`: both boxes gave a finish and it is the same one. The kit's finishes
## are painted by position, so two faces of one finish on one plane look the
## same and do not flash; two of different finishes do. `seen(hits, up)` keeps
## the ones a player sees: different finishes, not covered, not an underside.
## `tol`: how far apart two planes are still "the same" (m); `min_area`: an
## overlap smaller than this is a shared edge, not a shared face.

static func find(boxes: Array, tol := 0.003, min_area := 0.05, cell := 8.0) -> Array:
	var n := boxes.size()
	var bounds: Array = []
	var grid := {}
	for i in n:
		var b: Array = boxes[i]
		var xf: Transform3D = b[0]
		var half: Vector3 = (b[1] as Vector3).abs() * 0.5
		var e := Vector3(
			absf(xf.basis.x.x) * half.x + absf(xf.basis.y.x) * half.y + absf(xf.basis.z.x) * half.z,
			absf(xf.basis.x.y) * half.x + absf(xf.basis.y.y) * half.y + absf(xf.basis.z.y) * half.z,
			absf(xf.basis.x.z) * half.x + absf(xf.basis.y.z) * half.y + absf(xf.basis.z.z) * half.z)
		var box := AABB(xf.origin - e, e * 2.0).grow(tol)
		bounds.append(box)
		# (By cell on the ground plan: a tall thing is in few cells.)
		for cx in range(floori(box.position.x / cell), floori(box.end.x / cell) + 1):
			for cz in range(floori(box.position.z / cell), floori(box.end.z / cell) + 1):
				var k := Vector2i(cx, cz)
				if not grid.has(k):
					grid[k] = []                # (a plain Array: a cast packed array is a copy)
				(grid[k] as Array).append(i)
	var out: Array = []
	var seen := {}
	for k in grid:
		var ids: Array = grid[k]
		for a in ids.size():
			for b in range(a + 1, ids.size()):
				var i: int = ids[a]
				var j: int = ids[b]
				if not (bounds[i] as AABB).intersects(bounds[j]):
					continue
				var key := i * n + j
				if seen.has(key):
					continue
				seen[key] = true
				_pair(boxes[i], boxes[j], tol, min_area, out)
	for h in out:
		var at: Vector3 = h.at
		h["covered"] = _covered(h, boxes, bounds, grid.get(Vector2i(floori(at.x / cell), floori(at.z / cell)), []), tol)
		h.erase("pts")
	return out


## Whether another box's face lies on the hit's plane the other way up and over
## all of the overlap.
static func _covered(h: Dictionary, boxes: Array, bounds: Array, ids: Array, tol: float) -> bool:
	var n: Vector3 = h.normal
	var at: Vector3 = h.at
	for i: int in ids:
		if not (bounds[i] as AABB).has_point(at):
			continue
		for f in _faces(boxes[i]):
			if (f.n as Vector3).dot(n) > -0.99996 or absf(((f.c as Vector3) - at).dot(n)) > tol:
				continue
			var inside := true
			for q: Vector3 in h.pts:
				var d := q - (f.c as Vector3)
				if absf(d.dot(f.u)) > float(f.hu) + tol or absf(d.dot(f.v)) > float(f.hv) + tol:
					inside = false
					break
			if inside:
				return true
	return false


static func _faces(b: Array) -> Array:
	var xf: Transform3D = b[0]
	var half: Vector3 = (b[1] as Vector3).abs() * 0.5
	var out: Array = []
	for a in 3:
		var u: Vector3 = xf.basis[(a + 1) % 3].normalized()
		var v: Vector3 = xf.basis[(a + 2) % 3].normalized()
		for sgn in [-1.0, 1.0]:
			var nrm: Vector3 = xf.basis[a].normalized() * sgn
			out.append({ "n": nrm, "c": xf.origin + nrm * half[a], "u": u, "v": v, "hu": half[(a + 1) % 3], "hv": half[(a + 2) % 3] })
	return out


static func _pair(a: Array, b: Array, tol: float, min_area: float, out: Array) -> void:
	for fa in _faces(a):
		for fb in _faces(b):
			if (fa.n as Vector3).dot(fb.n) < 0.99996:        # within half a degree
				continue
			if absf(((fb.c as Vector3) - (fa.c as Vector3)).dot(fa.n)) > tol + (float(fb.hu) + float(fb.hv)) * 0.01:
				continue
			# b's face in a's face's own two directions
			var pa := PackedVector2Array([Vector2(-fa.hu, -fa.hv), Vector2(fa.hu, -fa.hv), Vector2(fa.hu, fa.hv), Vector2(-fa.hu, fa.hv)])
			var pb := PackedVector2Array()
			for k in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				var q: Vector3 = (fb.c as Vector3) + (fb.u as Vector3) * float(fb.hu) * float(k[0]) + (fb.v as Vector3) * float(fb.hv) * float(k[1]) - (fa.c as Vector3)
				pb.append(Vector2(q.dot(fa.u), q.dot(fa.v)))
			if Geometry2D.is_polygon_clockwise(pb):
				pb.reverse()
			for poly in Geometry2D.intersect_polygons(pa, pb):
				var area := 0.0
				var mid := Vector2.ZERO
				var apart := 0.0
				var pts: Array = []
				for k in poly.size():
					var p0: Vector2 = poly[k]
					var p1: Vector2 = poly[(k + 1) % poly.size()]
					area += p0.x * p1.y - p1.x * p0.y
					mid += p0
					var w: Vector3 = (fa.c as Vector3) + (fa.u as Vector3) * p0.x + (fa.v as Vector3) * p0.y
					pts.append(w)
					apart = maxf(apart, absf((w - (fb.c as Vector3)).dot(fb.n)))
				area = absf(area) * 0.5
				if area < min_area or apart > tol:
					continue
				mid /= float(poly.size())
				out.append({ "a": a[2], "b": b[2], "area": area, "normal": fa.n, "pts": pts, "same": a.size() > 3 and b.size() > 3 and a[3] == b[3],
					"at": (fa.c as Vector3) + (fa.u as Vector3) * mid.x + (fa.v as Vector3) * mid.y })


## The hits that show: two finishes, nothing lying over them, and not faces
## that point down (`up`: the place's up), which lie on what they stand on.
static func seen(hits: Array, up := Vector3.UP) -> Array:
	return hits.filter(func(h): return not bool(h.same) and not bool(h.covered) and (h.normal as Vector3).dot(up) > -0.7)
