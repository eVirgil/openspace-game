class_name TownClutter
extends RefCounted
## Issue #944: the goods-and-clutter set for a town's lanes and stalls, so the lanes
## are not bare walls. Any town style can turn it on: the town kit's "clutter"
## block (content/core/planets/town_kit.json, off by default) with a planet's own
## over it (port_red.json, its town_kit and its settlements block).
##
## Every house gets a doorstep at its door and, now and then, a few goods beside it
## (jars, crates, barrels, a planter) and a lamp over the door; two houses close
## enough across a lane get a washing line between them; every stall gets a hanging
## sign at its end and goods stacked behind its counter, where its keeper works.
##
## Visual only: nothing here has a collider or changes the town data, and a piece
## goes down only where it is clear of every building, counter and person in the
## layout. Boxes and cylinders through the building kit (`kit.put`), a handful of
## shared materials, so a town's clutter batches into a few meshes (render rules 1
## to 3). Seeded from the layout, so a town is dressed the same every time.

const KIT_PATH := "res://content/core/planets/town_kit.json"

var kit                         ## TownBuildings (or SettleKit): meshes, materials, batching
var cfg: Dictionary             ## the clutter block, the planet's over the kit's
var counts := {}                ## kind -> pieces placed (tests, review)
var _rng := RandomNumberGenerator.new()
var _blocked: Array = []        ## Rect2 (x, z) a piece may not touch
var _cloths: Array = []
var _cloth_mesh: Mesh
var _terracotta: Material
var _stone: Material
var _green: Material
var _sign: Material


## The town kit's clutter block with `over` laid on it, key by key.
static func settings(over: Dictionary = {}) -> Dictionary:
	var f := FileAccess.open(KIT_PATH, FileAccess.READ)
	var d := {}
	if f != null:
		var j = JSON.parse_string(f.get_as_text())
		if j is Dictionary:
			d = ((j as Dictionary).get("clutter", {}) as Dictionary).duplicate(true)
	for k in over:
		d[k] = over[k]
	return d


static func wanted(over: Dictionary = {}) -> bool:
	return bool(settings(over).get("on", false))


func _init(building_kit, over: Dictionary = {}, seed: int = 944) -> void:
	kit = building_kit
	cfg = settings(over)
	_rng.seed = seed
	var mats: LookMaterials = kit.mats
	_terracotta = mats.flat(Dressing.list("market", "terracotta", "#a8603a")[0], 0.9)
	_stone = mats.flat(Dressing.c("market", "stone", "#9a8a72"), 0.95)
	_green = mats.flat(Dressing.c("market", "herb", "#6b7a3a"), 0.9)
	_sign = mats.flat(Dressing.c("market", "sign", "#d8c08e"), 0.85)
	for c in Dressing.list("market", "cloths", "#a8322a"):
		_cloths.append(mats.cloth(c))
	_cloth_mesh = LookMeshKit.cloth(0.5, 0.7, 0.03, 2, 2)


## Dress a town from its layout: `boxes` and `markers` as the layout holds them,
## in the frame the kit is drawing in.
func dress(boxes: Array, markers: Array = []) -> void:
	_blocked = []
	var homes: Array = []
	var stalls: Array = []
	var backs := {}
	for b in boxes:
		var lk := str(b.get("look", ""))
		if str(b.get("kind", "")) in ["floor", "ring"]:
			continue                            # a round wall's box is its whole disc; nothing goes near it
		_blocked.append(_rect(b))
		if lk.begins_with("hut_") or lk.begins_with("tower_"):
			homes.append(b)
		elif lk == "stall":
			stalls.append(b)
		elif lk == "stall_back":
			backs[str(b.id)] = b
	for m in markers:
		var p: Array = m.get("pos", [0, 0, 0])
		_blocked.append(Rect2(float(p[0]) - 0.6, float(p[2]) - 0.6, 1.2, 1.2))
	homes.sort_custom(func(a, b): return str(a.id) < str(b.id))
	stalls.sort_custom(func(a, b): return str(a.id) < str(b.id))
	for h in homes:
		_doorstep(h)
	_washing(homes)
	for s in stalls:
		_stall(s, backs.get(str(s.id) + "_back", {}))


# ---------------------------------------------------------------- houses

## The doorstep, and now and then goods by the door and a lamp over it.
func _doorstep(b: Dictionary) -> void:
	var r := _rect(b)
	var face := str(b.get("face", "+z"))
	var out := _out(face)
	var side := Vector2(-out.y, out.x)           # along the wall
	var half_out := absf(out.x) * r.size.x * 0.5 + absf(out.y) * r.size.y * 0.5
	var half_side := absf(side.x) * r.size.x * 0.5 + absf(side.y) * r.size.y * 0.5
	var door := r.get_center() + out * half_out
	var yaw := atan2(out.x, out.y)
	var basis := Basis(Vector3.UP, yaw)
	var step := door + out * 0.4
	var ext := Vector2(absf(side.x) * 0.8 + absf(out.x) * 0.4, absf(side.y) * 0.8 + absf(out.y) * 0.4)
	if _put_if_clear(Rect2(step - ext, ext * 2.0), b):
		kit.put(kit.box(1.6, 0.14, 0.8), _stone, Transform3D(basis, Vector3(step.x, 0.07, step.y)))
		_count("doorstep")
	if _rng.randf() < float(cfg.get("lamp_odds", 0.35)):
		var at := door + out * 0.12
		kit.put(kit.box(0.22, 0.3, 0.22), kit.window_glow, Transform3D(basis, Vector3(at.x, 2.5, at.y)))
		kit.put(kit.box(0.08, 0.08, 0.3), kit.metal, Transform3D(basis, Vector3(at.x, 2.72, at.y) - Vector3(out.x, 0, out.y) * 0.1))
		_count("lamp")
	if _rng.randf() >= float(cfg.get("goods_odds", 0.6)):
		return
	var n := _rng.randi_range(1, 3)
	for k in n:
		var s: float = (1.0 if k % 2 == 0 else -1.0) * (half_side - 0.5 - 0.7 * floorf(k / 2.0))
		var at := door + side * s + out * 0.55
		if not _put_if_clear(Rect2(at - Vector2(0.45, 0.45), Vector2(0.9, 0.9)), b):
			continue
		_good(Vector3(at.x, 0.0, at.y), yaw + _rng.randf_range(-0.4, 0.4))


## One of the goods a house keeps by its door: a jar, a crate, a barrel or a planter.
func _good(at: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	match _rng.randi_range(0, 3):
		0:
			kit.put(kit.cyl(0.16, 0.26, 0.62, 10), _terracotta, Transform3D(basis, at + Vector3(0, 0.31, 0)))
			_count("jar")
		1:
			var wood: Material = kit.crate_woods[_rng.randi_range(0, kit.crate_woods.size() - 1)]
			kit.put(kit.box(0.6, 0.5, 0.6), wood, Transform3D(basis, at + Vector3(0, 0.25, 0)))
			if _rng.randf() < 0.5:
				kit.put(kit.box(0.45, 0.4, 0.45), wood, Transform3D(Basis(Vector3.UP, yaw + 0.5), at + Vector3(0, 0.7, 0)))
			_count("crate")
		2:
			kit.put(kit.cyl(0.3, 0.3, 0.8, 12), kit.crate_woods[0], Transform3D(basis, at + Vector3(0, 0.4, 0)))
			kit.put(kit.cyl(0.31, 0.31, 0.06, 12), kit.metal, Transform3D(basis, at + Vector3(0, 0.62, 0)))
			_count("barrel")
		_:
			kit.put(kit.box(0.7, 0.4, 0.4), _terracotta, Transform3D(basis, at + Vector3(0, 0.2, 0)))
			kit.put(kit.ball(0.3, 0.42, false, 8), _green, Transform3D(basis, at + Vector3(0, 0.55, 0)))
			_count("planter")


## Washing lines across the lanes: two houses 2.5 to `washing_reach` m apart, a
## line between their walls at head height and a few cloths hung on it.
func _washing(homes: Array) -> void:
	var reach := float(cfg.get("washing_reach", 7.0))
	var odds := float(cfg.get("washing_odds", 0.3))
	var used := {}
	for i in homes.size():
		if used.has(i):
			continue
		for j in range(i + 1, homes.size()):
			if used.has(j):
				continue
			var a := _rect(homes[i])
			var c := _rect(homes[j])
			var gap := _gap(a, c)
			if gap < 2.5 or gap > reach or _rng.randf() > odds:
				continue
			var y := minf(minf(float(homes[i].max[1]), float(homes[j].max[1])) - 0.6, 2.8)
			if y < 2.2:
				continue
			var pa := _edge(a, c.get_center())
			var pb := _edge(c, a.get_center())
			var mid := (pa + pb) * 0.5
			var d := pb - pa
			var yaw := atan2(-d.y, d.x)
			kit.put(kit.box(d.length(), 0.025, 0.025), kit.metal, Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, y, mid.y)))
			var n := clampi(int(d.length() / 1.1), 1, 5)
			for k in n:
				var t := (float(k) + 0.5) / float(n)
				var p := pa + d * t
				kit.put(_cloth_mesh, _cloths[(i + k) % _cloths.size()],
					Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, y - 0.36, p.y)))
			_count("washing")
			used[i] = true
			used[j] = true
			break


# ---------------------------------------------------------------- stalls

## A stall's hanging sign at its end, on the customers' side, and goods stacked
## behind its counter at both ends, where its keeper works.
func _stall(b: Dictionary, back: Dictionary) -> void:
	var r := _rect(b)
	var face := str(b.get("face", "+z"))
	var out := _out(face)
	var along := Vector2(-out.y, out.x)
	var half_len := absf(along.x) * r.size.x * 0.5 + absf(along.y) * r.size.y * 0.5
	var half_dep := absf(out.x) * r.size.x * 0.5 + absf(out.y) * r.size.y * 0.5
	var c := r.get_center()
	var yaw := atan2(out.x, out.y)
	var basis := Basis(Vector3.UP, yaw)
	# The sign: a post at one of the counter's ends (the other if that one is taken),
	# an arm toward the aisle, a board on it.
	var first := 1.0 if _rng.randf() < 0.5 else -1.0
	for end in [first, -first]:
		var post: Vector2 = c + along * float(end) * (half_len + 0.25)
		if not _put_if_clear(Rect2(post - Vector2(0.2, 0.2), Vector2(0.4, 0.4)), b):
			continue
		kit.put(kit.cyl(0.05, 0.06, 2.6, 6), kit.metal, Transform3D(Basis.IDENTITY, Vector3(post.x, 1.3, post.y)))
		var arm := post + out * 0.4
		kit.put(kit.box(0.05, 0.05, 0.9), kit.metal, Transform3D(basis, Vector3(arm.x, 2.55, arm.y)))
		var board := post + out * 0.55
		kit.put(kit.box(0.7, 0.45, 0.05), _sign, Transform3D(basis, Vector3(board.x, 2.2, board.y)))
		kit.put(kit.box(0.5, 0.25, 0.06), _cloths[_rng.randi_range(0, _cloths.size() - 1)],
			Transform3D(basis, Vector3(board.x, 2.2, board.y)))
		_count("sign")
		break
	# Goods behind the counter, at its ends (the keeper stands in the middle).
	var behind := 1.2
	if not back.is_empty():
		var br := _rect(back)
		behind = maxf(absf((br.get_center() - c).dot(out)) - 0.3, 0.8) * 0.6
	for s in [-1.0, 1.0]:
		var at: Vector2 = c - out * (half_dep + behind) + along * float(s) * (half_len - 0.45)
		var spot := Rect2(at - Vector2(0.35, 0.35), Vector2(0.7, 0.7))
		var clear := true
		for q in _blocked:
			if spot.intersects(q as Rect2) and q != r and (back.is_empty() or q != _rect(back)):
				clear = false
				break
		if not clear:
			continue
		var wood: Material = kit.crate_woods[_rng.randi_range(0, kit.crate_woods.size() - 1)]
		kit.put(kit.box(0.55, 0.45, 0.55), wood, Transform3D(Basis(Vector3.UP, yaw + _rng.randf_range(-0.3, 0.3)),
			Vector3(at.x, 0.225, at.y)))
		kit.put(kit.cyl(0.13, 0.2, 0.5, 8), _terracotta, Transform3D(Basis.IDENTITY, Vector3(at.x, 0.7, at.y)))
		_count("stall_goods")


# ---------------------------------------------------------------- helpers

func _put_if_clear(spot: Rect2, own: Dictionary) -> bool:
	var mine := _rect(own)
	for q in _blocked:
		var qr := q as Rect2
		if qr == mine:
			continue
		if spot.intersects(qr):
			return false
	_blocked.append(spot)
	return true


func _count(kind: String) -> void:
	counts[kind] = int(counts.get(kind, 0)) + 1


static func _rect(b: Dictionary) -> Rect2:
	return Rect2(float(b.min[0]), float(b.min[2]), float(b.max[0]) - float(b.min[0]), float(b.max[2]) - float(b.min[2]))


## The way a box's door (or a stall's customers) faces, in x/z.
static func _out(face: String) -> Vector2:
	match face:
		"+x":
			return Vector2(1, 0)
		"-x":
			return Vector2(-1, 0)
		"-z":
			return Vector2(0, -1)
	return Vector2(0, 1)


static func _gap(a: Rect2, b: Rect2) -> float:
	var dx := maxf(maxf(a.position.x - b.end.x, b.position.x - a.end.x), 0.0)
	var dz := maxf(maxf(a.position.y - b.end.y, b.position.y - a.end.y), 0.0)
	return sqrt(dx * dx + dz * dz)


## The point on `r`'s outline nearest `toward`.
static func _edge(r: Rect2, toward: Vector2) -> Vector2:
	return Vector2(clampf(toward.x, r.position.x, r.end.x), clampf(toward.y, r.position.y, r.end.y))
