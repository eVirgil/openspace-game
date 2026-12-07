extends Node3D
## Who and what is on the streets of a centre's quarter (the Crown's top outside
## the port's wall): the planet's `city_life` block for that centre, on the
## streets QuarterStreets plans from the quarter's own geometry.
##
##   - Walkers: locals strolling the wall street, the lanes and the avenues.
##     Each is a slot on a street; a slot's walker is built when you come within
##     in_m of it (never nearer than pop_m, so nobody appears in front of you)
##     and let go past out_m, at most `max` at once. The same slot is the same
##     person every time (its name key). They are NpcBodies run by one Townsfolk
##     of their own, walking straight between their points (no navmesh up
##     here: NpcBody.free_walk), so hurt one and the street fights back.
##   - Parked speeders: the three models in their paints, stock, left along the
##     wall street and up the avenues. Scenery (SpeederNode, not rideable, not
##     ticked), built and let go by distance like the walkers.
##   - Squares: small squares where a pair of rows of homes would stand
##     (Heights.quarter_of keeps the homes off them). A market is TownMarket's
##     stalls with a keeper each (a `vendor` trades at it, through the port's
##     GearController like a mountain town's) and a few patrons; a speeder
##     seller's lot and a tuner's bench are the race crews' mechanic's stall
##     (SpeederStall) with their own shop. A square is built once, when you
##     first come within square_in_m, a piece a tick; its people sleep far off.
##
## One thing is built a tick, never a street at once (docs/RENDER_RULES.md 8,
## 9b, 11). Heights makes this node once the top's paving stands (_terrace).

const Streets := preload("res://src/systems/world/quarter_streets.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const Market := preload("res://src/systems/world/town_market.gd")
const City := preload("res://src/systems/world/heights_city.gd")
const Decor := preload("res://src/systems/world/town_decor.gd")

var demo                               ## town_demo.gd
var ground: WorldGround
var heights                            ## the Heights node
var e: Dictionary = {}                 ## the centre (Heights.centres)
var cfg: Dictionary = {}               ## its `city_life` block
var plan: Dictionary = {}              ## QuarterStreets.plan
var place := ""                        ## "<centre>_quarter": the first half of every post here
var walkers: Dictionary = {}           ## slot id -> NpcBody
var gone: Dictionary = {}              ## slot id -> true: died this visit, not built again
var parked: Dictionary = {}            ## slot id -> SpeederNode
var built: Dictionary = {}             ## square id -> its root
var people: Array = []                 ## the squares' keepers and patrons (asleep far off)
var vendors: Array = []                ## { cfg, pos } as GearController.vendors; handed over as they come
var folk                               ## the Townsfolk that runs everyone here
var builds := 0                        ## bodies and speeders built (tests, probes)
var frees := 0                         ## bodies and speeders let go
var _stalls: Array = []
var _queue: Array = []
var _vendors_given := 0
var _wrapped := false
var _tick := 0
var shut_left := 0.0                    ## issue #1104: seconds the market's keepers will not deal with you
var shut_line := ""                     ## what they say meanwhile


func setup(town_demo, world_ground: WorldGround, heights_node, centre: Dictionary) -> void:
	demo = town_demo
	ground = world_ground
	heights = heights_node
	e = centre
	cfg = e.quarter.get("life", {})
	place = "%s_quarter" % str(e.id)
	name = "%sLife" % str(e.id).to_pascal_case()
	plan = e.streets if e.has("streets") else Streets.plan(e.quarter, int(e.seed), cfg, e.get("bins", e.get("keep", [])))


## The speeder mechanics' stalls built so far.
func stalls() -> Array:
	return _stalls.filter(func(s): return is_instance_valid(s))


## A point of the top in the world, `lift` over its paving.
func world(p: Vector2, lift := 0.05) -> Vector3:
	return _rock() * Vector3(p.x, float(e.quarter.y) + lift, p.y)


func _rock() -> Transform3D:
	return heights.to_global_xf(e.rock) if heights != null else (e.rock as Transform3D)


func _dir(d: Vector2) -> Vector3:
	return (_rock().basis * Vector3(d.x, 0.0, d.y)).normalized()


## How far `at` is for the eye, for building and letting go: its distance, or
## `hidden_x` times it when it is on another street than the one the eye stands
## in (a, b, w: its street's middle line and width), where the homes hide it.
## From over the roofs everything is seen.
func _reach(eye: Vector3, at: Vector3, slot: Dictionary, hidden_x: float) -> float:
	var d := eye.distance_to(at)
	var loc := _rock().affine_inverse() * eye
	if hidden_x <= 1.0 or loc.y - float(e.quarter.y) > 8.0:
		return d
	var a: Vector2 = slot.a
	var ab: Vector2 = (slot.b as Vector2) - a
	var p := Vector2(loc.x, loc.z)
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
	return d if p.distance_to(a + ab * t) < float(slot.w) * 0.5 + 2.0 else d * hidden_x


## Whether the camera is looking at `at` (so a thing built there would be seen to appear).
func _in_view(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam != null and cam.is_position_in_frustum(at)


func _eye() -> Vector3:
	return demo.sight_eye() if demo != null and demo.is_inside_tree() and demo.has_method("sight_eye") else Vector3.INF


func _physics_process(dt: float) -> void:
	shut_left = maxf(shut_left - dt, 0.0)
	if demo == null or plan.is_empty():
		return
	_give_vendors()
	if not _queue.is_empty():
		(_queue.pop_front() as Callable).call()
		return
	var eye := _eye()
	if eye == Vector3.INF:
		return
	_tick += 1
	match _tick % 4:
		0:
			_squares_step(eye)
		1:
			_walkers_step(eye)
		2:
			_parked_step(eye)
		3:
			_sleep_step(eye)


# ------------------------------------------------------------------ walkers

func _walkers_step(eye: Vector3) -> void:
	var wc: Dictionary = cfg.get("walkers", {})
	if wc.is_empty() or NetSession.active():
		return                        # a LAN game: the host runs everyone, and guests would not see these
	var out_m := float(wc.get("out_m", 130.0))
	var hidden_x := float(wc.get("hidden_x", 2.0))
	var let_go := 0
	for id in walkers.keys():
		var g = walkers[id]
		if not is_instance_valid(g):
			walkers.erase(id)
		elif g.dead:
			gone[id] = true           # it lies where it fell; nobody new takes the slot
			walkers.erase(id)
			_forget(g)
		elif let_go < 2 and not g.has_meta("street_event") and _reach(eye, g.global_position, g.get_meta("slot"), hidden_x) > out_m:   # (issue #1105: one in a street event waits)
			walkers.erase(id)
			_forget(g)
			g.queue_free()
			frees += 1
			let_go += 1
	if walkers.size() >= int(wc.get("max", 20)):
		return
	var in_m := float(wc.get("in_m", 85.0))
	var pop_m := float(wc.get("pop_m", 10.0))
	var pop_seen_m := float(wc.get("pop_seen_m", 50.0))
	var best := {}
	var best_d := in_m
	for slot in plan.walkers:
		if walkers.has(slot.id) or gone.has(slot.id):
			continue
		var at := world(slot.pts[0])
		var d := _reach(eye, at, slot, hidden_x)
		if d >= best_d or d < pop_m:
			continue
		# In front of the camera, only far off: nobody appears before your eyes.
		if eye.distance_to(at) < pop_seen_m and _in_view(at + Vector3.UP):
			continue
		best = slot
		best_d = d
	if not best.is_empty():
		_walker(best)


func _walker(slot: Dictionary) -> void:
	var pts: Array = (slot.pts as Array).map(func(p): return world(p))
	var d: Vector3 = pts[1] - pts[0]
	var post := "%s/%s" % [place, slot.id]
	var g: NpcBody = demo.make_soldier(str(slot.soldier), pts[0], atan2(d.x, d.z), post, "npc:" + post)
	builds += 1
	if g == null:
		gone[slot.id] = true
		return
	walkers[slot.id] = g
	g.set_meta("slot", slot)
	_join(g, pts)


## One of ours: the port's own Townsfolk leaves it be (the "ranch" mark, as a
## mountain town's people), ours runs it, and it walks straight (no navmesh).
func _join(g: NpcBody, pts: Array = []) -> void:
	g.set_meta("ranch", place)
	g.nav = null
	g.free_walk = true
	if not demo.npc_brains:
		return
	if folk == null or not is_instance_valid(folk):
		folk = demo.make_townsfolk("QuarterFolk_" + str(e.id), [], str(cfg.get("label", e.get("name", ""))))
	folk.add_member(g)
	if pts.size() >= 2 and folk.brains.has(g):
		folk.brains[g].patrol_points = pts


func _forget(g: NpcBody) -> void:
	if folk != null and is_instance_valid(folk):
		folk.remove_member(g)
	demo.locals.erase(g)


# ------------------------------------------------------------------ parked speeders

func _parked_step(eye: Vector3) -> void:
	var pc: Dictionary = cfg.get("parked", {})
	if pc.is_empty():
		return
	var out_m := float(pc.get("out_m", 210.0))
	var hidden_x := float(pc.get("hidden_x", 2.0))
	for id in parked.keys():
		var s = parked[id]
		if not is_instance_valid(s):
			parked.erase(id)
		elif _reach(eye, s.global_position, s.get_meta("slot"), hidden_x) > out_m:
			parked.erase(id)
			s.queue_free()
			frees += 1
			break
	if parked.size() >= int(pc.get("max", 12)):
		return
	var best := {}
	var best_d := float(pc.get("in_m", 150.0))
	for slot in plan.parked:
		if parked.has(slot.id) or gone.has(slot.id):
			continue
		var at := world(slot.at)
		var d := _reach(eye, at, slot, hidden_x)
		if d < best_d and not (eye.distance_to(at) < float(pc.get("pop_seen_m", 60.0)) and _in_view(at + Vector3.UP)):
			best = slot
			best_d = d
	if not best.is_empty():
		var s := _speeder(str(best.model), str(best.paint), world(best.at, 0.0), _dir(best.dir), "Parked_" + str(best.id))
		if s == null:
			gone[best.id] = true
		else:
			s.set_meta("slot", best)
			parked[best.id] = s


## Issue #1101: parked speeder `s` was hijacked (Hijack): its slot stays empty
## this visit. Gives where its owner comes out: the nearest door a walker's
## route starts from (or beside it, with no route near).
func take(s: SpeederNode) -> Vector3:
	var at := s.global_position
	for id in parked.keys():
		if parked[id] == s:
			gone[id] = true
			parked.erase(id)
			break
	var door := at
	var best := 45.0
	for slot in plan.get("walkers", []):
		var p := world((slot.pts as Array)[0])
		var d := p.distance_to(at)
		if d < best:
			best = d
			door = p
	s.queue_free()
	return door


## A speeder left standing: stock, in one of its paints, nobody's to ride. It
## never moves, so it is not ticked.
func _speeder(model: String, paint: String, at: Vector3, nose: Vector3, node_name: String, parent: Node = null) -> SpeederNode:
	var c := HoverModel.load_config(model)
	if c.is_empty():
		return null
	var s := SpeederNode.new()
	s.setup(demo, ground, c, false, paint)
	(parent if parent != null else self).add_child(s)
	s.name = node_name
	s.place(at, atan2(-nose.x, -nose.z))
	s.set_physics_process(false)
	builds += 1
	return s


# ------------------------------------------------------------------ squares

func _squares_step(eye: Vector3) -> void:
	var in_m := float(cfg.get("square_in_m", 170.0))
	for sq in plan.squares:
		if built.has(sq.id):
			continue
		# (A square can say its own `in_m`: a landing field is seen from the air.)
		if eye.distance_to(world((sq.at as Vector2) + (sq.out as Vector2) * float(sq.depth) * 0.5)) > float(sq.cfg.get("in_m", in_m)):
			continue
		var root := Node3D.new()
		root.name = "Square_" + str(sq.id)
		add_child(root)
		built[sq.id] = root
		if str(sq.kind) == "market":
			_market(sq, root)
		elif str(sq.kind) == "landing":
			_landing(sq, root)
		else:
			_queue.append(_stall.bind(sq, root))
		return


## A market's stalls down the two sides of its square, their counters to the
## middle, the way through it left open from the street to the lane behind.
func _market(sq: Dictionary, root: Node3D) -> void:
	var mk: Dictionary = cfg.get("market", {})
	var size: Array = mk.get("stall_size", [1.0, 1.1, 3.6])
	var sz := Vector3(float(size[0]), float(size[1]), float(size[2]))
	var out := _dir(sq.out)
	var along := _dir(sq.along)
	var o := world(sq.at, 0.0)
	var depth := float(sq.depth)
	var half := float(sq.width) * 0.5
	var list: Array = sq.cfg.get("stalls", [])
	var stalls: Array = []
	var trades := {}
	for i in list.size():
		var sgn := -1.0 if i % 2 == 0 else 1.0
		var u := depth * (0.3 if i < 2 else 0.72)
		var cust := along * -sgn                     # the counter's customer side: the square's middle
		var xf := Transform3D(Basis(cust, Vector3.UP, cust.cross(Vector3.UP)), o + out * u + along * sgn * (half - 3.2))
		var id := "%s_%d" % [sq.id, i + 1]
		stalls.append({ "id": id, "xf": xf, "size": sz })
		if (list[i] as Dictionary).has("wares"):
			trades[id] = { "wares": str(list[i].wares) }
	# What you bump into, with the look off too: the counters.
	var body := Kit._props_body()
	for st in stalls:
		body.add_child(Kit._box_shape([(st.xf as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, sz.y * 0.5, 0)), sz]))
	root.add_child(body)
	_queue.append(_market_look.bind(root, stalls, trades))
	for i in stalls.size():
		_queue.append(_keeper.bind(sq, stalls[i], list[i], sz, str(mk.get("keeper", "red_local_merchant"))))
	for i in int(sq.cfg.get("patrons", 0)):
		# Standing in the open middle, turned to a stall.
		var st: Dictionary = stalls[i % stalls.size()]
		var at: Vector3 = (st.xf as Transform3D) * Vector3(sz.x * 0.5 + 1.3, 0.05, (-0.8 if i % 2 == 0 else 0.9))
		_queue.append(_person.bind(str(mk.get("patron", "red_local_patron")), at, (st.xf as Transform3D).origin, "%s/%s_patron_%d" % [place, sq.id, i + 1]))


func _market_look(root: Node3D, stalls: Array, trades: Dictionary) -> void:
	if not demo.use_look or not is_instance_valid(root):
		return
	var kit := Kit.new(heights._mats(), heights._look())
	var market = Market.new(kit)
	market.dress_at(root, stalls, builds, trades)
	kit.flush_merged(root, Transform3D(Basis.IDENTITY, (stalls[0].xf as Transform3D).origin))
	_watch(root)


func _keeper(sq: Dictionary, st: Dictionary, entry: Dictionary, sz: Vector3, soldier: String) -> void:
	var xf: Transform3D = st.xf
	var post := "%s/%s" % [place, st.id]
	var g := _person(soldier, xf * Vector3(-sz.x * 0.5 - 0.7, 0.05, 0.0), xf * Vector3(3.0, 0.0, 0.0), post)
	var vid := str(entry.get("vendor", ""))
	if g == null or vid == "":
		return
	var v: Dictionary = demo._content().get_vendor(vid)
	if v.is_empty():
		return
	v = v.duplicate(true)
	v["marker"] = post
	vendors.append({ "cfg": v, "pos": xf * Vector3(0.0, sz.y, 0.0) })


## Someone who stands where they are put, turned to `face`.
func _person(soldier: String, at: Vector3, face: Vector3, post: String) -> NpcBody:
	var d := face - at
	var g: NpcBody = demo.make_soldier(soldier, at, atan2(d.x, d.z), post, "npc:" + post)
	builds += 1
	if g == null:
		return null
	people.append(g)
	_join(g)
	return g


## Issue #1111, a landing field: `pads` round pads along the square (the life
## block's `landing`: pad_radius_m, the rim's width, the lamps), open for
## whoever flies in, and the square's `ship` standing on pad `ship_pad` (a
## ShipKit look, scenery: it is not a berth; a box to bump into and a box in the
## ship's ground, so nobody sets down through it). Where the pads are:
## landing_spots.
func _landing(sq: Dictionary, root: Node3D) -> void:
	var lc: Dictionary = cfg.get("landing", {})
	var spots := landing_spots(sq)
	var r := float(lc.get("pad_radius_m", 7.5))
	_queue.append(_landing_look.bind(root, spots, r, lc))
	var ship_id := str(sq.cfg.get("ship", ""))
	var k := int(sq.cfg.get("ship_pad", 0))
	if ship_id != "" and k >= 0 and k < spots.size():
		_queue.append(_landing_ship.bind(sq, root, ship_id, spots[k], r))


## A landing field's pads' middles in the world, on the square's paving.
func landing_spots(sq: Dictionary) -> Array:
	return Streets.pads(sq).map(func(p): return world(p, 0.0))


## The pads: a rim disc and the pad's own on it (each 2 cm over the last: no
## two faces on one plane), and low lamps round each. One merged mesh.
func _landing_look(root: Node3D, spots: Array, r: float, lc: Dictionary) -> void:
	if not demo.use_look or not is_instance_valid(root) or spots.is_empty():
		return
	var mats: LookMaterials = heights._mats()
	var kit := Kit.new(mats, heights._look())
	var pad := City.floor_mat(mats, "pad")
	var rim := City.floor_mat(mats, "pad_rim")
	var head := mats.glow(Color(str(lc.get("lamp", "#ffd9a0"))))
	var up := _rock().basis.y.normalized()
	var b := _rock().basis.orthonormalized()
	var rw := float(lc.get("rim_m", 0.6))
	var lamps := maxi(int(lc.get("lamps", 6)), 0)
	var lh := float(lc.get("lamp_h_m", 0.7))
	var o: Vector3 = spots[0]
	for sp in spots:
		var c: Vector3 = sp                    # (parts in the world; the mesh's own origin is the first pad)
		kit.part(kit.cyl(r + rw, r + rw, 0.06, 40), rim, c + up * 0.05, b)    # the square's pavers top out at 0.05
		kit.part(kit.cyl(r, r, 0.06, 40), pad, c + up * 0.07, b)
		for i in lamps:
			var a := TAU * (float(i) + 0.5) / float(lamps)
			var at := c + b * Vector3(cos(a) * (r + rw + 0.5), 0.0, sin(a) * (r + rw + 0.5))
			kit.part(kit.box(0.22, lh, 0.22), rim, at + up * (lh * 0.5), b)
			kit.part(kit.box(0.34, 0.12, 0.34), head, at + up * (lh + 0.06), b)
	kit.flush_merged(root, Transform3D(Basis.IDENTITY, o))
	City.flat_shadows_off(root)
	_watch(root)


## The ship on its pad, nose to the street.
func _landing_ship(sq: Dictionary, root: Node3D, ship_id: String, at: Vector3, r: float) -> void:
	if not is_instance_valid(root):
		return
	var b := Basis(-_dir(sq.along), _rock().basis.y.normalized(), -_dir(sq.out)).orthonormalized()
	var half := Vector3(r * 0.7, 1.6, r * 0.7)
	if demo.use_look:
		var look_id := str(demo._content().get_ship(ship_id).get("look", ""))
		if look_id == "":
			return
		var ship: Node3D = ShipKit.new().build(look_id)
		ship.name = "Parked_" + str(sq.id)
		root.add_child(ship)
		# Measured upright at the origin, then stood on the pad.
		var a := Decor.visual_aabb(ship)
		ship.global_transform = Transform3D(b, at + b * Vector3(-a.get_center().x, 0.1 - a.position.y, -a.get_center().z))
		half = a.size * 0.5
		_watch(ship)
	builds += 1
	var body := Kit._props_body()
	var xf := Transform3D(b, at + b.y * (half.y + 0.1))
	body.add_child(Kit._box_shape([xf, half * 2.0 * Vector3(0.8, 1.0, 0.8)]))
	root.add_child(body)
	if ground != null:
		ground.add_box("%s/%s_ship" % [place, sq.id], "ship", -half, half, "", false, xf)
		ground.invalidate_index()


## A speeder mechanic's stall on its square, its counter to the street, the lift
## pad beside it; a seller's lot has its speeders for show either side.
func _stall(sq: Dictionary, root: Node3D) -> void:
	var out := _dir(sq.out)
	var cust := -out
	var side := cust.cross(Vector3.UP)                # the stall's own +z: its pad is that way
	var o := world(sq.at, 0.0)
	var y := o.y
	var depth := float(sq.depth)
	var mid := o + out * depth * 0.62
	var st := SpeederStall.new()
	st.setup(demo, ground, Transform3D(Basis(cust, Vector3.UP, side), mid - side * 3.5), str(sq.cfg.get("shop", "")),
		func(p: Vector3) -> Vector3: return Vector3(p.x, y, p.z))
	root.add_child(st)
	_stalls.append(st)
	if demo.has_method("_register_detail"):
		demo._register_detail()                   # its mechanic and its look, by distance like the race crews'
	var spots := [-9.0, -12.2, 10.6]
	var show: Array = sq.cfg.get("display", [])
	for i in mini(show.size(), spots.size()):
		_queue.append(_show.bind(root, str(show[i][0]), str(show[i][1]), mid + side * float(spots[i]) + cust * 1.5, cust, "%s_%d" % [sq.id, i + 1]))


func _show(root: Node3D, model: String, paint: String, at: Vector3, nose: Vector3, id: String) -> void:
	if is_instance_valid(root):
		_speeder(model, paint, at, nose, "Display_" + id, root)


func _watch(root: Node3D) -> void:
	var dd = demo.get("draw_distance")
	if dd != null and is_instance_valid(dd):
		dd.watch("outdoor", [root])


## The squares' people far off: asleep and not drawn.
func _sleep_step(eye: Vector3) -> void:
	var wake := float(cfg.get("wake_m", 200.0))
	for g in people:
		if is_instance_valid(g) and not g.dead:
			var far: bool = eye.distance_to(g.global_position) > wake
			g.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT
			g.visible = not far
	people = people.filter(func(g): return is_instance_valid(g))


# ------------------------------------------------------------------ trade

## Issue #1104: the market's keepers will not deal with you for `secs` (you
## kept what a thief took from one of theirs).
func shut(secs: float, line: String) -> void:
	shut_left = maxf(shut_left, secs)
	shut_line = line


## The stalls' vendors to the port's GearController as they are built, and its
## "is this stall open" asked of our own Townsfolk for our posts.
func _give_vendors() -> void:
	var gear = demo.get("gear")
	if gear == null or _vendors_given >= vendors.size():
		return
	for i in range(_vendors_given, vendors.size()):
		gear.vendors.append(vendors[i])
	_vendors_given = vendors.size()
	if _wrapped:
		return
	_wrapped = true
	var mine := place + "/"
	var was_open: Callable = gear.vendor_open
	var was_line: Callable = gear.closed_line
	gear.vendor_open = func(marker: String) -> bool:
		if marker.begins_with(mine):
			if shut_left > 0.0:
				return false
			return folk == null or not is_instance_valid(folk) or bool(folk.vendor_open(marker))
		return not was_open.is_valid() or bool(was_open.call(marker))
	gear.closed_line = func(marker: String) -> String:
		if marker.begins_with(mine):
			if shut_left > 0.0:
				return shut_line
			return str(folk.closed_line(marker)) if folk != null and is_instance_valid(folk) else ""
		return str(was_line.call(marker)) if was_line.is_valid() else ""
