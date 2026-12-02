extends RefCounted
## The wares on every market counter, as shared pieces: a painted pot, a bowl, a
## woven basket, a heap of fruit, a bolt of patterned cloth, a folded cloth, a tin
## can or drum, a burlap sack of spice, a stack of bread. The town and ranch
## markets (TownMarket), the station's market floors (TownMarket.dress_at) and the
## station's booths (StationFill) all dress their counters with these, so a ware
## looks the same wherever it is sold.
##
## Each is a few boxes, cylinders and spheres through the building kit (batched,
## RENDER_RULES 1 and 3) in the wares' finishes (LookMaterials glazed / woven /
## tin / mottled / rug, drawn once by StallTextures in shader kinds already
## compiled, rules 2 and 4). Sizes snap to a few steps, so a row of pots shares a
## handful of meshes and draws as a few MultiMeshes, not one a pot.
## Positions are in the kit's current frame (`kit._xf`), on the surface they sit on.

const TownBuildings := preload("res://src/systems/world/town_buildings.gd")
const STEP := 0.03            ## m: radii snap to this
const TALL_STEP := 0.05       ## m: heights snap to this


## A painted pot: a round body `tall` high and a flared neck.
static func pot(kit: TownBuildings, at: Vector3, r: float, tall: float, color: Color) -> void:
	r = maxf(snappedf(r, STEP), STEP * 2.0)
	tall = maxf(snappedf(tall, TALL_STEP), TALL_STEP * 2.0)
	var m := kit.mats.glazed(color)
	kit.part(kit.ball(r, tall, false, 12), m, at + Vector3(0, tall * 0.5, 0))
	var neck := snappedf(maxf(0.06, tall * 0.18), 0.02)
	kit.part(kit.cyl(snappedf(r * 0.5, 0.01), snappedf(r * 0.4, 0.01), neck, 10), m, at + Vector3(0, tall - 0.015 + neck * 0.5, 0))


## A low round jar (a squat pot without a neck), `r` across the belly.
static func jar(kit: TownBuildings, at: Vector3, r: float, tall: float, color: Color) -> void:
	r = maxf(snappedf(r, STEP), STEP * 2.0)
	tall = maxf(snappedf(tall, TALL_STEP), TALL_STEP * 2.0)
	var m := kit.mats.glazed(color)
	kit.part(kit.ball(r, tall, false, 10), m, at + Vector3(0, tall * 0.5, 0))
	kit.part(kit.cyl(snappedf(r * 0.5, 0.01), snappedf(r * 0.5, 0.01), 0.03, 10), m, at + Vector3(0, tall - 0.005, 0))


## A shallow glazed bowl.
static func bowl(kit: TownBuildings, at: Vector3, color: Color) -> void:
	kit.part(kit.cyl(0.12, 0.08, 0.1, 10), kit.mats.glazed(color), at + Vector3(0, 0.05, 0))


## A woven basket, `r` across the top.
static func basket(kit: TownBuildings, at: Vector3, r: float, h: float = 0.14) -> void:
	kit.part(kit.cyl(r, r * 0.8, h, 14), kit.mats.woven(Dressing.c("market", "basket", "#9a7a4a")), at + Vector3(0, h * 0.5, 0))


## A heap of `n` round fruit (one in the middle, raised, the rest round it),
## `r` each, `spread` from the middle.
static func heap(kit: TownBuildings, at: Vector3, color: Color, r: float, n: int = 7, spread: float = 0.17) -> void:
	r = snappedf(r, 0.01)
	var m := kit.mats.mottled(color, 0.6)
	var mesh := kit.ball(r, r * 2.0, false, 8)
	for k in n:
		var a := TAU * k / maxf(n - 1, 1)
		var off := Vector3(cos(a), 0, sin(a)) * (0.0 if k == 0 else spread)
		kit.part(mesh, m, at + off + Vector3(0, (0.04 if k == 0 and n > 1 else 0.0), 0))


## A bolt of patterned cloth lying along the counter's depth (local X), its middle at `at`.
static func bolt(kit: TownBuildings, at: Vector3, r: float, length: float, color: Color) -> void:
	kit.part(kit.cyl(r, r, length, 10), kit.mats.rug(color), at, kit.AXIS_X)


## A folded cloth (a box of patterned cloth) sitting on `at`.
static func folded(kit: TownBuildings, at: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	kit.part(kit.box(size.x, size.y, size.z), kit.mats.rug(color), at + basis * Vector3(0, size.y * 0.5, 0), basis)


## A ribbed tin can.
static func can(kit: TownBuildings, at: Vector3, color: Color, r: float = 0.09, h: float = 0.38) -> void:
	kit.part(kit.cyl(r, r + 0.01, h, 10), kit.mats.tin(color), at + Vector3(0, h * 0.5, 0))


## A ribbed tin drum.
static func drum(kit: TownBuildings, at: Vector3, color: Color, r: float = 0.3, h: float = 0.55) -> void:
	kit.part(kit.cyl(r, r + 0.02, h, 14), kit.mats.tin(color, 0.5, 0.5), at + Vector3(0, h * 0.5, 0))


## A burlap sack, open, its spice level at the mouth.
static func sack(kit: TownBuildings, at: Vector3, fill: Color) -> void:
	var burlap := kit.mats.woven(LookMaterials.CLOTH_SAND, StallTextures.SACK_TILE)
	kit.part(kit.ball(0.22, 0.34, false, 12), burlap, at + Vector3(0, 0.15, 0))
	kit.part(kit.cyl(0.16, 0.16, 0.04, 12), kit.mats.mottled(fill, 1.0), at + Vector3(0, 0.3, 0))


## A stack of `n` flatbreads.
static func bread(kit: TownBuildings, at: Vector3, n: int = 4, jitter: Array = []) -> void:
	var m := kit.mats.mottled(Dressing.c("market", "bread", "#c99a5a"), 0.95)
	for k in n:
		var dx: float = float(jitter[k]) if k < jitter.size() else 0.0
		kit.part(kit.cyl(0.16, 0.16, 0.03, 12), m, at + Vector3(dx, 0.015 + k * 0.032, 0))
