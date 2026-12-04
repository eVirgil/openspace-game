extends RefCounted
## Issue #1015: the breaker yard's layout (BreakerYard draws it): the floors you
## walk, the walls you can't walk through and the ladders, worked out from the
## fill's "hull" block in the dome's own frame (a toward the gate, b across, y up).
## Pure numbers, so TownGen can lay the town boxes without loading any drawing.

## How thick each floor's slab is drawn and collides (m).
const THICK := { "deck": 0.4, "bridge": 0.25, "scaffold": 0.2 }
## How far a deck stops short of the plating: the wall behind it stands where the
## arch is at head height (so you never walk into the plates as they curve in).
const HEAD := 1.8
## How close you have to be for the cutters' sparks to run (m), unless the fill says.
const SPARK_M := 40.0


## The arch's numbers: a0 a1 (a1 the open side, toward the gate), b0 b1 along it,
## its height, middle and half-width.
static func arch(h: Dictionary) -> Dictionary:
	var at: Array = h.at
	var a0 := float(at[0])
	var a1 := float(at[1])
	return { "a0": a0, "a1": a1, "b0": float(at[2]), "b1": float(at[3]), "h": float(h.get("height", 30.0)),
		"ac": (a0 + a1) * 0.5, "ha": (a1 - a0) * 0.5, "plate": float(h.get("plate", 0.7)) }


## The inside of the arch's back (its plating's inner face) at height y.
static func back_at(h: Dictionary, y: float) -> float:
	var r := arch(h)
	var t := clampf(y / float(r.h), 0.0, 1.0)
	return float(r.ac) - float(r.ha) * sqrt(1.0 - t * t) + float(r.plate) + 0.1


## The hole in scaffold level `i` the ladder up from the level below comes through:
## at the back (toward the hull), at alternate ends so you cross each level.
static func scaffold_hole(s: Dictionary, i: int) -> Dictionary:
	var at: Array = s.at
	var b0 := float(at[2])
	var b1 := float(at[3])
	var hb := Vector2(b0 + 0.4, b0 + 1.6) if i % 2 == 0 else Vector2(b1 - 1.6, b1 - 0.4)
	return { "a0": float(at[0]) + 0.6, "a1": float(at[0]) + 2.0, "b0": hb.x, "b1": hb.y }


## What the yard's walkers, colliders and ladders are, in the dome's frame:
##   floors   [{ a0, a1, b0, b1, y, draw }]  decks, bridges and scaffold levels (top at y)
##   walls    [{ a0, a1, b0, b1, y0, y1 }]   the plating behind each deck, the arch's
##            foot and the bulkhead end: solid, drawn by the plates
##   ladders  [{ foot: Vector3, fwd: Vector3, h }]  climbed facing fwd, out onto the
##            floor h above the foot
##   top      the scaffold's top level
static func layout(h: Dictionary) -> Dictionary:
	var r := arch(h)
	var floors: Array = []
	var walls: Array = []
	var ladders: Array = []
	for d in h.get("decks", []):
		var y := float(d[0])
		var back := back_at(h, y + HEAD)
		floors.append({ "a0": back, "a1": float(d[1]), "b0": float(d[2]), "b1": float(d[3]), "y": y, "draw": "deck" })
		walls.append({ "a0": back - 0.6, "a1": back, "b0": float(d[2]), "b1": float(d[3]), "y0": y, "y1": y + 2.4 })
	for br in h.get("bridges", []):
		floors.append({ "a0": minf(float(br[1]), float(br[2])), "a1": maxf(float(br[1]), float(br[2])),
			"b0": float(br[3]), "b1": float(br[4]), "y": float(br[0]), "draw": "bridge" })
	# The arch's foot along its back and the bulkhead at the closed end.
	var open_b1 := str(h.get("open_end", "b1")) == "b1"
	var closed := float(r.b0) if open_b1 else float(r.b1)
	walls.append({ "a0": float(r.a0), "a1": float(r.a0) + 1.2, "b0": closed + 0.4 if open_b1 else float(r.b0),
		"b1": float(r.b1) if open_b1 else closed - 0.4, "y0": 0.0, "y1": 5.0 })
	walls.append({ "a0": float(r.a0), "a1": float(r.a1), "b0": closed - 0.4, "b1": closed + 0.4, "y0": 0.0, "y1": float(r.h) })
	var top := 0.0
	var s: Dictionary = h.get("scaffold", {})
	if not s.is_empty():
		var at: Array = s.at
		var sa0 := float(at[0])
		var sa1 := float(at[1])
		var sb0 := float(at[2])
		var sb1 := float(at[3])
		var prev := 0.0
		var levels: Array = s.get("levels", [])
		for i in levels.size():
			var lv := float(levels[i])
			var hole := scaffold_hole(s, i)
			for p in _around(sa0, sa1, sb0, sb1, hole):
				floors.append({ "a0": p[0], "a1": p[1], "b0": p[2], "b1": p[3], "y": lv, "draw": "scaffold" })
			# Up from the level below through this level's hole, onto it past the hole's far side.
			ladders.append({ "foot": Vector3(float(hole.a1) - 0.25, prev, (float(hole.b0) + float(hole.b1)) * 0.5),
				"fwd": Vector3(1, 0, 0), "h": lv - prev })
			prev = lv
		top = prev
		# The long one: up the front from the floor, facing the hull, onto the top level.
		ladders.append({ "foot": Vector3(sa1 + 0.25, 0.0, float(s.get("ladder_b", 1.0))), "fwd": Vector3(-1, 0, 0), "h": top, "long": true })
	return { "floors": floors, "walls": walls, "ladders": ladders, "top": top }


## A level a0..a1 x b0..b1 with `hole` cut from it, as up to four floors.
static func _around(a0: float, a1: float, b0: float, b1: float, hole: Dictionary) -> Array:
	var ha0 := float(hole.a0)
	var ha1 := float(hole.a1)
	var hb0 := float(hole.b0)
	var hb1 := float(hole.b1)
	var out: Array = []
	for p in [[a0, a1, b0, hb0], [a0, a1, hb1, b1], [a0, ha0, hb0, hb1], [ha1, a1, hb0, hb1]]:
		if float(p[1]) - float(p[0]) > 0.05 and float(p[3]) - float(p[2]) > 0.05:
			out.append(p)
	return out
