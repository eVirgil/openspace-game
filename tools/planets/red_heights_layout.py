#!/usr/bin/env python3
"""The red world's new mountain city, "the Red Heights": a layout, not the game.

Writes, in docs/planets/red_heights/:
  layout.json   every city centre, terrace, tower, peak, village, homestead, the
                skyway, its merge ramps, the valley roads, front ramps and bridges,
                in map metres round the port and in [lat, lon] for port_red.json;
  layout.svg    the top-down map;
  section.svg   a slice through a city centre: the levels, the skyway, a merge
                ramp, blocks whose upper floors open onto the next street up.
Deterministic: same seed, same layout. Plain Python, no packages.

    python3 tools/planets/red_heights_layout.py

Map frame (PlanetSphere): the port at (0, 0); x east, z south (north is -z); a
point's distance from the port is its distance along the ground (azimuthal
equidistant), so lat = 90 - d / (R * pi / 180) and lon = atan2(x, -z).
The plan it serves is docs/planets/red_heights/PLAN.md.
"""
import json
import math
import os
import random

R = 4000.0                         # port_red sphere_radius
M_PER_DEG = R * math.pi / 180.0    # ~69.8 m of ground a degree
SEED = 1101
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "docs", "planets", "red_heights")

# ---------------------------------------------------------------- levels
# The city is built in street levels LEVEL_M apart (five floors of 4 m): a block
# that stands on one level's street opens its 6th storey onto the next one up.
LEVEL_M = 20.0
LEVELS = {0: "the valley floor", 1: "the low streets", 2: "the mid terraces",
          3: "the skyway", 4: "the crown streets", 5: "the high terraces"}
SKYWAY_LEVEL = 3                   # the skyway runs level at 60 m the whole way round
PORT_LEVEL = 4                     # the port's streets and pit: 80 m over the valley floor

# ---------------------------------------------------------------- roads
SKY_HALF = 8.0          # skyway: a 16 m deck, two lanes each way
RAMP_HALF = 4.5         # merge ramp: one 9 m lane
RAMP_GRADE = 0.08       # a level (20 m) in 250 m of ramp
VALLEY_HALF = 6.0       # valley road: 12 m, on the ground
KEEP = 14.0             # m from any road's edge to a free peak's foot
DISTRICT_R = 1500.0     # the Heights end here on the mountain side...
DUNE_R = 620.0          # ...and here on the dune side (natives route from 700 m)
DUNE_ARC = (118, 242)   # bearings of the open dune side

# ---------------------------------------------------------------- the city centres
# Each centre is a knot of mountains terraced from its own lowest level up to its
# highest: rings of streets cut into the rock LEVEL_M apart, blocks between them
# that span two levels, footbridges across the gaps, lifts and stairs. The skyway
# runs through every centre at level 3 (60 m) and merge ramps lead off it to the
# streets above and below. `look`: stone (the port's dark red stone as it is now)
# or noir (the same stone under metal panels, pipes and neon: rugged, lived in).
CENTRES = [
    {"id": "crown", "name": "the Crown", "at": (0, 0), "r": 370, "version": "terrace_crown", "gate": True,
     "levels": [0, 5], "look": "stone", "noir_below_m": 41.0,
     "towers_m": [120, 260], "towers": 14, "noir_below": 2, "shelf_towers": 16, "shelf_towers_m": [110, 190],
     "note": "The port city: the landing pit and the bays on the level-4 crown streets, the tallest towers on the planet round them, and the Underways (levels 0 to 2) beneath it in noir."},
    {"id": "foundry", "name": "Sootwell Foundry", "at": (-58, 640), "r": 256, "place": "sootwell", "version": "terrace_city", "gate_on": "north_west_road", "levels": [0, 4], "look": "noir", "district": "works", "quarter": True,
     "towers_m": [130, 240], "towers": 8, "more_towers": 6,
     "note": "The old mining town grown into the city's works: metal-clad blocks, pipe bridges, stacks and neon over the bars. The dancer's bar is here."},
    {"id": "old_town", "name": "the Pilgrims' Rest", "at": (0, 880), "r": 256, "place": "pilgrims_rest", "version": "terrace_city", "levels": [1, 5], "look": "stone", "quarter": True,
     "towers_m": [70, 130], "towers": 4, "more_towers": 3,
     "note": "The old town, highest of the centres: stone terraces, stairs and shrines, no neon. The storyteller's cantina."},
    {"id": "lantern", "name": "Lantern Market", "at": (58, 640), "r": 256, "version": "terrace_city", "levels": [0, 4], "look": "noir", "district": "market",
     "towers_m": [140, 260], "towers": 9, "more_towers": 6,
     "note": "The market: stacked stalls on every level, signs and lanterns, neon strips along the terrace edges, the busiest footbridges."},
]

# The skyway: one closed loop, level all the way, through the middle of every
# centre and round the Crown's south face (where the dunes road leaves).
SKYWAY_WAY = [(180, 400), (225, 395), (272, 410), (-78, 470), (-58, 640), (-30, 800), (0, 880),
              (30, 800), (58, 640), (78, 470), (88, 410), (135, 395)]

# Merge ramps: at each centre, an off ramp and an on ramp, to the level named.
# An off ramp peels away from the deck's edge, runs beside it, then drops or
# climbs away; an on ramp the same backwards, merging into the lane.
MERGES = [
    {"centre": "crown", "at_way": 0, "to_level": 4, "side": "in"},     # up to the port streets (south)
    {"centre": "crown", "at_way": 2, "to_level": 4, "side": "in"},     # (west)
    {"centre": "crown", "at_way": 10, "to_level": 4, "side": "in"},    # (east)
    {"centre": "crown", "at_way": 1, "to_level": 0, "side": "out"},    # down to the valley roads
    {"centre": "crown", "at_way": 11, "to_level": 0, "side": "out"},
    {"centre": "foundry", "at_way": 4, "to_level": 1, "side": "out"},
    {"centre": "foundry", "at_way": 3, "to_level": 0, "side": "out"},
    {"centre": "old_town", "at_way": 6, "to_level": 4, "side": "out"},
    {"centre": "old_town", "at_way": 5, "to_level": 0, "side": "out"},
    {"centre": "lantern", "at_way": 8, "to_level": 1, "side": "out"},
    {"centre": "lantern", "at_way": 9, "to_level": 0, "side": "out"},
]

# Valley roads (level 0, on the ground): from the skyway's ground merges out to
# the villages and outposts, and the dunes road. Bearing/distance corners.
VALLEY = [
    {"id": "dunes_road", "label": "the Dunes road", "way": [(180, 420), (180, 900), (176, 1600)]},
    {"id": "west_road", "label": "the West road", "way": [(-90, 410), (-100, 560), (-98, 760), (-100, 1150), (-96, 1480)]},
    {"id": "east_road", "label": "the East road", "way": [(90, 410), (100, 560), (98, 760), (100, 1150), (96, 1480)]},
    {"id": "north_west_road", "label": "the Scree road", "way": [(-28, 410), (-24, 667), (-30, 905), (-37, 1100), (-30, 1450)]},
    {"id": "north_east_road", "label": "the Highfold road", "way": [(28, 410), (24, 667), (30, 905), (37, 1100), (30, 1450)]},
    {"id": "tunnel_road", "label": "the Tunnel road", "way": [(-37, 1100), (-22, 1210), (-10, 1330), (-6, 1750)],
     "note": "off the Scree road, on north to the race country"},
    {"id": "south_west_road", "label": "the Dunewatch road", "way": [(-125, 420), (-140, 640)]},
    {"id": "south_east_road", "label": "the Brazier road", "way": [(125, 420), (140, 640)]},
    {"id": "soot_link", "label": "the Soot road", "way": [(-58, 410), (-58, 384)]},
    {"id": "lantern_link", "label": "the Lantern road", "way": [(58, 410), (58, 384)]},
    {"id": "pilgrim_link", "label": "the Pilgrim road", "way": [(0, 410), (0, 624)]},
]

# Villages and outposts close round the city, each on a peak (or a knot of them)
# of its own, its front gate toward its road and a front ramp up to it.
VILLAGES = [
    # Issue #1111: `dress`: the village's rock wears the city as a centre's does
    # (blocks on its shelves, the shanty at its foot), in `look`; `quarter`: rows
    # of homes on its top round the village too.
    {"id": "highfold", "place": "highfold", "name": "Highfold", "kind": "ring", "folk": "highfold", "at": (36, 1240), "road": "north_east_road", "cls": "L",
     "ramp": True, "dress": {"look": "stone", "quarter": True}},
    {"id": "scree", "place": "ledge_west", "name": "Scree Hold", "kind": "town", "size": 14, "folk": "highfold", "at": (-42, 1180), "road": "north_west_road", "cls": "L",
     "dress": {"look": "stone", "quarter": True}},
    {"id": "tarn", "place": "ledge_north", "name": "Tarn", "kind": "ledge", "folk": "pilgrim", "at": (-14, 1430), "road": "tunnel_road", "cls": "M",
     "dress": {"look": "stone"}},
    {"id": "ashcombe", "name": "Ashcombe", "kind": "ledge", "folk": "soot", "at": (12, 1380), "road": "tunnel_road", "cls": "M"},
    {"id": "redstair", "name": "Redstair", "kind": "multi", "parts": 2, "folk": "highfold", "at": (-88, 1020), "road": "west_road", "cls": "L"},
    {"id": "gallow", "name": "Gallow Ring", "kind": "ring", "folk": "highfold", "at": (-110, 1320), "road": "west_road", "cls": "L"},
    {"id": "kiln", "place": "ledge_south_east", "name": "Kiln Stair", "kind": "multi", "parts": 3, "folk": "soot", "at": (86, 1020), "road": "east_road", "cls": "M",
     "dress": {"look": "noir", "district": "works"}},
    {"id": "cinder", "name": "Cinderhook", "kind": "ledge", "folk": "soot", "at": (110, 1320), "road": "east_road", "cls": "M"},
    {"id": "wren", "place": "ledge_south_west", "name": "Wren", "kind": "ledge", "folk": "pilgrim", "at": (-80, 1350), "road": "west_road", "cls": "M",
     "dress": {"look": "stone"}},
    {"id": "dunewatch", "name": "Dunewatch", "kind": "ledge", "folk": "pilgrim", "at": (-142, 720), "road": "south_west_road", "cls": "M"},
    {"id": "brazier", "name": "Brazier", "kind": "ledge", "folk": "soot", "at": (142, 720), "road": "south_east_road", "cls": "M"},
    # Issue #1111: an outpost stands in a village, on that village's rock top
    # (`on`: the village's id here; `top_at`: where on the top, metres in the
    # rock's own frame, +x its gate's side; `top_m`: that rock's height in the
    # game; `top_r`: its yard's reach, which the village's homes and paving keep
    # off). Its pad below is still drawn for (the layout's random numbers are
    # spent in the same order), an empty clearing now.
    {"id": "spur_outpost", "place": "remnant_outpost_red_spur", "name": "Outpost Scree", "kind": "outpost", "folk": "remnant", "at": (-62, 1250), "road": "west_road", "cls": "pad",
     "on": "scree", "top_at": (-3.7, -42.0), "top_m": 98.8, "top_r": 20.0,
     "note": "remnant_outpost_red_spur moved in from 2.2 km, then onto Scree Ledge's top (issue #1111)"},
    {"id": "gorge_outpost", "place": "remnant_outpost_red_gorge", "name": "Outpost Highfold", "kind": "outpost", "folk": "remnant", "at": (62, 1250), "road": "east_road", "cls": "pad",
     "on": "highfold", "top_at": (-4.8, -54.8), "top_m": 98.8, "top_r": 20.0,
     "note": "remnant_outpost_red_gorge moved in from 5.6 km, then onto Highfold's top (issue #1111)"},
]

# Size classes of free peak: foot radius, height, flat-top radius.
CLASSES = {
    "S": {"r": (30, 50), "h": (24, 50), "top": (8, 14)},     # a spur: one house or none
    "M": {"r": (55, 80), "h": (50, 90), "top": (16, 26)},    # a hamlet's peak
    "L": {"r": (85, 125), "h": (90, 150), "top": (34, 60)},  # a village's peak or a bare giant
    "T": {"r": (45, 65), "h": (140, 200), "top": (6, 10)},   # a tooth: a tall spire, no town
}
HOMESTEAD_SHARE = 0.7
# Spots no peak's foot comes near: (x, z, m). The dark station's spot over the port.
KEEP_OUT = [(450.0, 0.0, 64.0)]
RAMP_ROOM = 34.0        # a village's lit road: 16 m out from the foot, 10 m wide, and a kerb's room

# The mountains that stand for each class (content/look/desert_landforms.json
# mountain_sets.heights), and their real foot, height and flat top, written by
# tools/planets/heights_variants.gd. A peak is packed by its real foot.
with open(os.path.join(OUT, "variants.json")) as _f:
    VARIANTS = json.load(_f)
PICK = {"S": ["spur_stack", "spur_knob", "spur_fang"], "M": ["mid_steps", "mid_fin", "mid_table"],
        "L": ["giant_crown", "giant_wall", "giant_gate"], "T": ["tooth_needle", "tooth_horn", "tooth_king"]}
VILLAGE_PICK = {"L": "mesa_village", "M": "mid_table"}
GAME_OUT = os.path.join(os.path.dirname(__file__), "..", "..", "content", "core", "heights", "port_red.json")

NEON_PINK = "#ff3fa4"
NEON_CYAN = "#3ff0ff"


def polar(bearing_deg, d):
    b = math.radians(bearing_deg)
    return (d * math.sin(b), -d * math.cos(b))


def latlon(x, z):
    d = math.hypot(x, z)
    return [round(90.0 - d / M_PER_DEG, 3), round(math.degrees(math.atan2(x, -z)), 3) if d > 0 else 0.0]


def seg_dist(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    L2 = dx * dx + dz * dz
    t = 0.0 if L2 == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / L2))
    return math.hypot(p[0] - (a[0] + t * dx), p[1] - (a[1] + t * dz))


def poly_dist(p, pts):
    return min(seg_dist(p, pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def catmull(points, closed, per=14):
    """A smooth line through the points (Catmull-Rom), `per` samples a span."""
    n = len(points)
    out = []
    spans = n if closed else n - 1
    for i in range(spans):
        p0 = points[(i - 1) % n] if closed or i > 0 else points[0]
        p1 = points[i]
        p2 = points[(i + 1) % n]
        p3 = points[(i + 2) % n] if closed or i + 2 < n else points[-1]
        for k in range(per):
            t = k / per
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    out.append(points[0] if closed else points[-1])
    return out


def length(pts):
    return sum(math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]) for i in range(len(pts) - 1))


def nearest_index(pts, q):
    return min(range(len(pts)), key=lambda i: math.hypot(pts[i][0] - q[0], pts[i][1] - q[1]))


HELIX_R = 38.0          # a merge ramp's spiral: radius to its lane's middle
HELIX_GRADE = 0.09      # ~21 m a turn: about a level a turn


def merge_ramp(sky, way_pt, centre_xy, side, to_level):
    """An off ramp and an on ramp at a skyway point. Each peels off the deck's
    edge over a taper (a lane pulling out beside the deck, the way a highway exit
    does), runs beside it a little, then turns away into a spiral that climbs or
    drops a level a turn to its street (the stacked spiral interchanges of a
    mountain city). The on ramp is the same backwards: up the spiral, along
    beside the deck, and merging in. Returns two { kind, pts, levels, helix }."""
    i = nearest_index(sky, way_pt)
    taper, beside = 90.0, 50.0
    out = []
    for direction in (+1, -1):
        pts, lv = [], []
        j = i
        travelled = 0.0
        sgn = 1
        tx = tz = nx = nz = 0.0
        while travelled < taper + beside:
            k = (j + direction) % (len(sky) - 1)
            a, b = sky[j], sky[k]
            seg = math.hypot(b[0] - a[0], b[1] - a[1])
            tx, tz = (b[0] - a[0]) / seg, (b[1] - a[1]) / seg
            nx, nz = -tz, tx
            to_c = (centre_xy[0] - a[0]) * nx + (centre_xy[1] - a[1]) * nz
            sgn = (1 if to_c > 0 else -1) * (1 if side == "in" else -1)
            off = (SKY_HALF + RAMP_HALF + 1.0) * min(1.0, travelled / taper) ** 0.5
            pts.append((a[0] + nx * off * sgn, a[1] + nz * off * sgn))
            lv.append(float(SKYWAY_LEVEL))
            travelled += seg
            j = k
        # the spiral: tangent to the lane where it leaves, turning away from the deck
        ex, ez = pts[-1]
        cx, cz = ex + nx * sgn * HELIX_R, ez + nz * sgn * HELIX_R
        a0 = math.atan2(ez - cz, ex - cx)
        rise = (to_level - SKYWAY_LEVEL) * LEVEL_M
        turns = abs(rise) / (math.tau * HELIX_R * HELIX_GRADE)
        # which way round keeps it moving forward (along t) as it leaves
        cross = (ex - cx) * tz - (ez - cz) * tx
        spin = 1 if cross < 0 else -1
        n = max(8, int(turns * 36))
        for q in range(1, n + 1):
            ang = a0 + spin * math.tau * turns * q / n
            pts.append((cx + HELIX_R * math.cos(ang), cz + HELIX_R * math.sin(ang)))
            lv.append(SKYWAY_LEVEL + (to_level - SKYWAY_LEVEL) * q / n)
        out.append({"kind": "off" if direction > 0 else "on", "pts": pts, "levels": lv,
                    "helix": {"x": round(cx, 1), "z": round(cz, 1), "r": HELIX_R, "turns": round(turns, 2)}})
    return out


# ---------------------------------------------------------------- the skyway in the game
# The loop as the game builds it (the first plan's ran through the middle of
# every centre, which would be 1.5 km of tunnel): level at the port's own height
# on the ball, which is 60 m over the valley floor at the Crown's foot. Round
# the Crown outside its foot (and outside the port's road down), through both
# pinches where the Foundry's and Lantern's rocks stand 16 m off it, then north
# between those two up to the old town's foot and back.
SKY_GAME = {
    "ring_r": 410.0,                   # round the Crown, from the port's middle
    "ring_to": 228.4,                  # degrees (0 east, 90 south): the ring runs from 180 - this round by the south to this
    "bend_r": 80.0,                    # the bend from the ring's end into the leg north (and its mirror)
    # The west half of the way north, from the bend's end to the turn in front of
    # the old town (x = 0); the east half is its mirror.
    "north": [(-243, -430), (-236, -490), (-185, -560), (-95, -598), (0, -586)],
    "piece_m": 12.0,
    "alt_m": 0.0,
    # Merge ramps: a lane beside the deck for lane_m, then a spiral down to the
    # valley floor and a straight run out. `at`: where on the loop the spiral
    # leaves; `dir` 1 with the loop's own direction or -1 against it; `side` 1
    # left of the loop's direction or -1 right; `turns` of the spiral.
    "ramps": [
        {"id": "west", "label": "the West ramp", "at": ("ring", 170.0), "dir": 1, "side": 1, "turns": 2.32},
        {"id": "east", "label": "the East ramp", "at": ("ring", 10.0), "dir": -1, "side": 1, "turns": 2.32},
        {"id": "north", "label": "the Market ramp", "at": (243.0, -432.0), "dir": -1, "side": -1, "turns": 2.05},
    ],
    "lane_m": 42.0, "run_m": 30.0, "helix_r": 38.0, "helix_step_deg": 10.0,
}


def resample(pts, step, closed):
    """The line again in pieces of about `step` m (even ones, so a closed line closes)."""
    total = length(pts)
    n = max(3, round(total / step))
    d = total / n
    out, acc, want = [pts[0]], 0.0, d
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        seg = math.hypot(b[0] - a[0], b[1] - a[1])
        while want <= acc + seg + 1e-9 and len(out) < n:
            t = (want - acc) / seg
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
            want += d
        acc += seg
    if not closed:
        out.append(pts[-1])
    return out


def game_skyway():
    """{ pts (the loop, closed: the last piece runs back to the first point),
    ramps: [{ id, label, side, lane: [first piece, last piece], pts: [x, z, t] (t
    0 at the deck's height to 1 on the ground), helix: { x, z, r, turns } }] }."""
    g = SKY_GAME
    a1 = g["ring_to"]
    k = round((2 * a1 - 180.0) / 10.0)
    way = [ring(g["ring_r"], 180.0 - a1 + (2 * a1 - 180.0) * i / k) for i in range(k + 1)]
    # the bend: left off the ring's end until it heads north
    ar = math.radians(a1)
    th0 = math.atan2(math.cos(ar), -math.sin(ar))
    turn = th0 + math.pi / 2
    cx = way[-1][0] + math.sin(th0) * g["bend_r"]
    cz = way[-1][1] - math.cos(th0) * g["bend_r"]
    west = []
    for i in range(1, 5):
        th = th0 - turn * i / 4
        west.append((cx - math.sin(th) * g["bend_r"], cz + math.cos(th) * g["bend_r"]))
    west += list(g["north"])
    way += west + [(-x, z) for x, z in reversed(west[:-1])]
    loop = resample(catmull(way, True, 10), g["piece_m"], True)
    n = len(loop)
    ramps = []
    for rc in g["ramps"]:
        at = ring(g["ring_r"], rc["at"][1]) if rc["at"][0] == "ring" else rc["at"]
        i1 = nearest_index(loop, at)
        d = rc["dir"]
        off = SKY_HALF + RAMP_HALF
        # the lane: beside the deck, back from where the spiral leaves
        k = max(2, round(g["lane_m"] / g["piece_m"]))
        idx = [(i1 - d * j) % n for j in range(k, -1, -1)]
        pts = []
        tx = tz = nx = nz = 0.0
        for j in idx:
            a, b = loop[(j - 1) % n], loop[(j + 1) % n]
            seg = math.hypot(b[0] - a[0], b[1] - a[1])
            tx, tz = (b[0] - a[0]) / seg * d, (b[1] - a[1]) / seg * d      # the way this lane's traffic leaves
            nx, nz = tz * d * rc["side"], -tx * d * rc["side"]              # left of the loop's direction, times side
            pts.append([loop[j][0] + nx * off, loop[j][1] + nz * off, 0.0])
        # the spiral: tangent to the lane where it ends, turning away from the deck
        ex, ez = pts[-1][0], pts[-1][1]
        R = g["helix_r"]
        cx, cz = ex + nx * R, ez + nz * R
        ang0 = math.atan2(ez - cz, ex - cx)
        spin = 1.0 if (ex - cx) * tz - (ez - cz) * tx > 0 else -1.0
        steps = max(8, round(rc["turns"] * 360.0 / g["helix_step_deg"]))
        run = g["run_m"]
        total = math.tau * R * rc["turns"] + run
        for q in range(1, steps + 1):
            ang = ang0 + spin * math.tau * rc["turns"] * q / steps
            pts.append([cx + R * math.cos(ang), cz + R * math.sin(ang), (math.tau * R * rc["turns"] * q / steps) / total])
        ang = ang0 + spin * math.tau * rc["turns"]
        hx, hz = -math.sin(ang) * spin, math.cos(ang) * spin
        m = max(2, round(run / 7.5))
        for q in range(1, m + 1):
            pts.append([pts[steps + k][0] + hx * run * q / m, pts[steps + k][1] + hz * run * q / m,
                        (math.tau * R * rc["turns"] + run * q / m) / total])
        # the deck's pieces beside the lane (piece i runs from point i to i + 1)
        first = idx[0] if d > 0 else idx[-1]
        ramps.append({"id": rc["id"], "label": rc["label"], "side": rc["side"], "lane": [first, (first + k - 1) % n],
                      "pts": [[round(x, 1), round(z, 1), round(t, 4)] for x, z, t in pts],
                      "helix": {"x": round(cx, 1), "z": round(cz, 1), "r": R, "turns": rc["turns"]},
                      "heading": [round(hx, 3), round(hz, 3)]})
    return {"pts": loop, "ramps": ramps}


def main():
    rng = random.Random(SEED)

    sky_way = [polar(b, d) for b, d in SKYWAY_WAY]
    sky = catmull(sky_way, True)
    centres = {c["id"]: c for c in CENTRES}

    ramps = []
    for m in MERGES:
        c = centres[m["centre"]]
        for r in merge_ramp(sky, sky_way[m["at_way"]], polar(*c["at"]), m["side"], m["to_level"]):
            r.update({"centre": m["centre"], "to_level": m["to_level"]})
            ramps.append(r)

    valley = []
    for v in VALLEY:
        pts = catmull([polar(b, d) for b, d in v["way"]], False, 8)
        valley.append({"id": v["id"], "label": v["label"], "pts": pts, "note": v.get("note", "")})

    # A valley road keeps off every centre's rock (the links end at its foot).
    for v in valley:
        for c in CENTRES:
            cx, cz = polar(*c["at"])
            gap = poly_dist((cx, cz), v["pts"]) - c["r"] - VALLEY_HALF
            if gap < KEEP and not v["id"].endswith("_link"):
                print("%s runs %.0f m from %s's rock" % (v["id"], gap, c["id"]))

    lanes = [(sky, SKY_HALF)] + [(r["pts"], RAMP_HALF) for r in ramps] + [(v["pts"], VALLEY_HALF) for v in valley]
    peaks = []

    def clear_of_lanes(p, r):
        for pts, half in lanes:
            if poly_dist(p, pts) < r + half + KEEP:
                return False
        return True

    def fits(p, r, gap, group):
        for kx, kz, kr in KEEP_OUT:
            if math.hypot(p[0] - kx, p[1] - kz) < r + kr:
                return False
        for c in CENTRES:
            cx, cz = polar(*c["at"])
            if math.hypot(p[0] - cx, p[1] - cz) < c["r"] + r + 3.0:
                return False          # a centre's rock keeps its shelves clear
        for q in peaks:
            same = q["group"] == group or "filler" in (q["group"], group)
            g = gap if (same and q["use"] not in ("village", "tooth")) else max(gap, 4.0)
            if math.hypot(p[0] - q["x"], p[1] - q["z"]) < r + q["r"] + g:
                return False
        return clear_of_lanes(p, r)

    def pick(cls, use="bare"):
        ver = VILLAGE_PICK[cls] if use == "village" else rng.choice(PICK[cls])
        return ver, VARIANTS[ver]["foot"]

    def peak(p, cls, group, use, ver):
        v = VARIANTS[ver]
        return {"id": "pk_%03d" % len(peaks), "x": round(p[0], 1), "z": round(p[1], 1),
                "r": v["foot"], "h": v["height"], "top": v["top"], "cls": cls, "group": group, "use": use,
                "version": ver}

    # 1. each centre's terraces: rings of street cut into its knot of rock, one a
    #    level, the lowest widest; blocks stand between rings and span two levels.
    terraces, towers = [], []
    for c in CENTRES:
        cx, cz = polar(*c["at"])
        lo, hi = c["levels"]
        nlev = hi - lo + 1
        for k, lev in enumerate(range(lo, hi + 1)):
            rr = c["r"] * (1.0 - 0.72 * k / max(1, nlev - 1))
            look = "noir" if (c["look"] == "noir" or lev <= c.get("noir_below", -1)) else "stone"
            terraces.append({"centre": c["id"], "level": lev, "y_m": lev * LEVEL_M, "r": round(rr, 1),
                             "x": round(cx, 1), "z": round(cz, 1), "look": look})
        for _t in range(c["towers"]):
            for _ in range(60):
                a = rng.uniform(0, math.tau)
                d = c["r"] * math.sqrt(rng.uniform(0.04, 0.7))
                p = (cx + d * math.cos(a), cz + d * math.sin(a))
                if c["id"] == "crown" and abs(p[0]) < 60 and abs(p[1]) < 60:
                    continue          # the landing pit's sky stays open
                if poly_dist(p, sky) < SKY_HALF + 10:
                    continue
                if all(math.hypot(p[0] - q["x"], p[1] - q["z"]) > 26 for q in towers):
                    towers.append({"centre": c["id"], "x": round(p[0], 1), "z": round(p[1], 1),
                                   "h": round(rng.uniform(*c["towers_m"])), "w": round(rng.uniform(12, 22)),
                                   "look": c["look"] if c["id"] != "crown" else rng.choice(["stone", "stone", "noir"])})
                    break

    # The Crown's towers stand on its shelves, round the port and clear of it: the
    # port town is the rock's whole top, and ships come down to it. Their own
    # generator, in place of the ones drawn above (which stay drawn, so no peak
    # moves). Kept off the gate's side (+x), where the port's road comes in.
    for c in CENTRES:
        if "shelf_towers" not in c:
            continue
        cx, cz = polar(*c["at"])
        towers[:] = [t for t in towers if t["centre"] != c["id"]]
        top, foot = VARIANTS[c["version"]]["top"], VARIANTS[c["version"]]["foot"]
        srng = random.Random(SEED * 57)
        for _t in range(c["shelf_towers"]):
            for _ in range(80):
                a = srng.uniform(0, math.tau)
                d = srng.uniform(top + 22, foot - 30)
                p = (cx + d * math.cos(a), cz + d * math.sin(a))
                if p[0] > cx and abs(p[1] - cz) < 40:
                    continue
                if all(math.hypot(p[0] - q["x"], p[1] - q["z"]) > 44 for q in towers):
                    towers.append({"centre": c["id"], "x": round(p[0], 1), "z": round(p[1], 1),
                                   "h": round(srng.uniform(*c["shelf_towers_m"])), "w": round(srng.uniform(12, 20)),
                                   "look": "noir" if d > top + 60 else "stone"})
                    break

    # More towers for a centre, off a generator of their own so adding one never
    # moves a peak (the main generator packs the mountains after this).
    for ci, c in enumerate(CENTRES):
        cx, cz = polar(*c["at"])
        trng = random.Random(SEED * 31 + ci)
        for _t in range(c.get("more_towers", 0)):
            for _ in range(80):
                a = trng.uniform(0, math.tau)
                d = c["r"] * math.sqrt(trng.uniform(0.1, 0.8))
                p = (cx + d * math.cos(a), cz + d * math.sin(a))
                if poly_dist(p, sky) < SKY_HALF + 10:
                    continue
                if all(math.hypot(p[0] - q["x"], p[1] - q["z"]) > 30 for q in towers):
                    towers.append({"centre": c["id"], "x": round(p[0], 1), "z": round(p[1], 1),
                                   "h": round(trng.uniform(*c["towers_m"])), "w": round(trng.uniform(11, 20)),
                                   "look": c["look"]})
                    break

    # 2. teeth: tall spires between the centres, so the city looks out between giants.
    for b, d in ((0, 1262), (-158, 545), (-12, 520), (12, 520), (-112, 640), (112, 640), (150, 520), (-28, 1180), (28, 1180)):
        for _ in range(60):
            p = polar(b + rng.uniform(-5, 5), d + rng.uniform(-40, 40))
            ver, r = pick("T")
            if (b, d) in ((0, 1262), (-158, 545)):
                ver, r = "tooth_king", VARIANTS["tooth_king"]["foot"]     # the two tallest: north of the old town, and the dune side
            if fits(p, r, 4, "teeth"):
                peaks.append(peak(p, "T", "teeth", "tooth", ver))
                break

    # 3. villages and outposts: each on its own peak (a pad for an outpost), then
    #    its front ramp: a slip road off its road and switchbacks up its face.
    places, fronts = [], []
    road_by = {v["id"]: v for v in valley}
    for v in VILLAGES:
        mid = polar(*v["at"])
        lead = None
        for t in range(300):
            j = 0 if t == 0 else min(100, t * 2)
            p = (mid[0] + rng.uniform(-j, j), mid[1] + rng.uniform(-j, j))
            if v["cls"] == "pad":
                if fits(p, 62, 6, v["id"]):       # the outpost's clear circle (its landmark's `clear`)
                    lead = {"id": "pad_" + v["id"], "x": round(p[0], 1), "z": round(p[1], 1), "r": 62.0, "h": 0.0,
                            "top": 40.0, "cls": "pad", "group": v["id"], "use": "village"}
                    break
                continue
            cls = v["cls"]
            ver, r = pick(cls, "village")
            if fits(p, r, 6, v["id"]):
                lead = peak(p, cls, v["id"], "village", ver)
                break
        if lead is None:
            print("no room for", v["id"])
            continue
        peaks.append(lead)
        if v.get("ramp"):
            # its lit road curls up round its foot (port_red.json settlements.ramp): room for it
            KEEP_OUT.append((lead["x"], lead["z"], lead["r"] + RAMP_ROOM))
        rd = road_by[v["road"]]["pts"]
        q = rd[nearest_index(rd, (lead["x"], lead["z"]))]
        dd = math.hypot(q[0] - lead["x"], q[1] - lead["z"])
        ux, uz = (q[0] - lead["x"]) / dd, (q[1] - lead["z"]) / dd
        gate = (lead["x"] + ux * lead["top"], lead["z"] + uz * lead["top"])
        foot = (lead["x"] + ux * (lead["r"] + 6), lead["z"] + uz * (lead["r"] + 6))
        face = 1.3 * lead["r"]
        legs = 0 if lead["h"] == 0 else max(1, math.ceil(lead["h"] / (0.15 * face)))
        fronts.append({"place": v["id"], "road": v["road"], "junction": [round(q[0], 1), round(q[1], 1)],
                       "foot": [round(foot[0], 1), round(foot[1], 1)], "gate": [round(gate[0], 1), round(gate[1], 1)],
                       "rise_m": lead["h"], "legs": legs, "leg_m": round(face), "facing": [round(ux, 3), round(uz, 3)]})
        lanes.append(([q, gate], 4.0))
        places.append({"id": v["id"], "place": v.get("place", ""), "name": v["name"], "kind": v["kind"], "folk": v["folk"], "size": v.get("size"),
                       "peaks": [lead["id"]], "road": v["road"], "note": v.get("note", "")})

    # 4. each village's knot: more rock packed round its peak, feet run together;
    #    a multi-peak village takes its other parts from the biggest of these.
    for pl in places:
        lead = next(p for p in peaks if p["id"] == pl["peaks"][0])
        want = {"multi": 9, "town": 8, "ring": 8, "ledge": 6, "outpost": 3}[pl["kind"]]
        parts = next((v.get("parts", 1) for v in VILLAGES if v["id"] == pl["id"]), 1)
        made, tries = 0, 0
        while made < want and tries < 3000:
            tries += 1
            a = rng.uniform(0, math.tau)
            d = lead["r"] + rng.uniform(10, 150)
            p = (lead["x"] + d * math.cos(a), lead["z"] + d * math.sin(a))
            cls = "L" if tries < 400 else ("M" if tries < 1200 else "S")
            part = pl["kind"] == "multi" and len(pl["peaks"]) < parts and cls in ("M", "L")
            ver, r = pick(cls, "village" if part else "bare")
            if fits(p, r, -0.4 * r + rng.uniform(0, 6), pl["id"]):
                pk = peak(p, cls, pl["id"], "village" if part else "bare", ver)
                if part:
                    pl["peaks"].append(pk["id"])
                peaks.append(pk)
                made += 1

    # 5. filler: the rest of the Heights packed with peaks, biggest first, rock
    #    running into rock in ridges; a speeder threads what gaps are left.
    for cls, n, gap in (("L", 9000, (-0.4, -0.1)), ("M", 16000, (-0.35, -0.05)), ("S", 30000, (-0.1, 0.2))):
        for _ in range(n):
            a = rng.uniform(0, math.tau)
            d = math.sqrt(rng.uniform((300 / DISTRICT_R) ** 2, 1.0)) * DISTRICT_R
            p = (d * math.sin(a), -d * math.cos(a))
            b = math.degrees(a) % 360
            if DUNE_ARC[0] < b < DUNE_ARC[1] and d > DUNE_R:
                continue
            ver, r = pick(cls)
            if fits(p, r, rng.uniform(*gap) * r, "filler"):
                peaks.append(peak(p, cls, "filler", "bare", ver))

    # 6. homesteads: one house, a shrine, a lookout, a well-house or a neon shack
    #    on most spare small and mid tops, a footpath down, no road.
    homesteads = []
    kinds = ["house", "house", "house", "shrine", "lookout", "well_house", "neon_shack", "house"]
    for pk in peaks:
        if pk["use"] == "bare" and pk["cls"] in ("S", "M") and rng.random() < HOMESTEAD_SHARE:
            pk["use"] = "homestead"
            homesteads.append({"peak": pk["id"], "kind": rng.choice(kinds)})

    # 7. bridges between tops in one knot whose feet run together, as a tree.
    bridges = []
    groups = {}
    for p in peaks:
        if p["use"] in ("village", "homestead") and p["group"] not in ("filler", "teeth"):
            groups.setdefault(p["group"], []).append(p)
    for mp in groups.values():
        edges = sorted(((math.hypot(a["x"] - b["x"], a["z"] - b["z"]), a, b)
                        for i, a in enumerate(mp) for b in mp[i + 1:]
                        if math.hypot(a["x"] - b["x"], a["z"] - b["z"]) - a["r"] - b["r"] < 6), key=lambda e: e[0])
        root = {p["id"]: p["id"] for p in mp}

        def find(k):
            while root[k] != k:
                k = root[k]
            return k
        for d, a, b in edges:
            if find(a["id"]) != find(b["id"]):
                root[find(a["id"])] = find(b["id"])
                bridges.append({"from": a["id"], "to": b["id"], "kind": "bridge" if abs(a["h"] - b["h"]) < 25 else "ramp",
                                "span_m": round(d - a["top"] - b["top"], 1)})

    # No peak in the port's road or on the Underway (both hug the Crown's north
    # half): taken out here, after everything is drawn, so no other peak moves.
    foot_r, _fa = crown_road_foot()
    gone = {p["id"] for p in peaks if p["z"] < 30.0
            and math.hypot(p["x"], p["z"]) - p["r"] < foot_r + CROWN_ROAD["width_m"] * 0.5 + 6.0}
    # Nor between a centre and the valley road its gate turns to (the Foundry's).
    for c in CENTRES:
        if c.get("gate_on"):
            at = polar(*c["at"])
            on = next(v["pts"] for v in valley if v["id"] == c["gate_on"])
            turn = on[nearest_index(on, at)]
            gone |= {p["id"] for p in peaks if math.hypot(p["x"] - at[0], p["z"] - at[1]) > 5.0
                     and seg_dist((p["x"], p["z"]), turn, at) < p["r"] + VALLEY_HALF + 6.0}
    # Nor in the skyway: a peak tall enough to reach the deck where the deck
    # passes over its foot, and any peak in a merge ramp's spiral or its run out.
    gsky = game_skyway()
    loop_closed = gsky["pts"] + [gsky["pts"][0]]
    in_sky = {p["id"] for p in peaks if p["h"] >= 40.0 and poly_dist((p["x"], p["z"]), loop_closed) < p["r"] + SKY_HALF + 2.0}
    for r in gsky["ramps"]:
        line = [(q[0], q[1]) for q in r["pts"]]
        in_sky |= {p["id"] for p in peaks if poly_dist((p["x"], p["z"]), line) < p["r"] + RAMP_HALF + 3.0}
    gone |= in_sky
    # Nor where a village's front ramp stands in the game: its two lanes of
    # switchbacks out past its foot, to one side of its gate.
    in_front = set()
    for fr in fronts:
        lead = next(p for p in peaks if p["id"] == next(pl for pl in places if pl["id"] == fr["place"])["peaks"][0])
        box = front_stack(next(v for v in VILLAGES if v["id"] == fr["place"]).get("place", ""), lead, fr["facing"])
        if box is None:
            continue
        fr["stack"] = [[round(q[0], 1), round(q[1], 1)] for q in box["corners"]]
        fr["legs"], fr["leg_m"] = box["legs"], round(box["leg"], 1)
        for p in peaks:
            if p["id"] == lead["id"]:
                continue
            lx = (p["x"] - lead["x"]) * box["ux"][0] + (p["z"] - lead["z"]) * box["ux"][1]
            lz = (p["x"] - lead["x"]) * box["uz"][0] + (p["z"] - lead["z"]) * box["uz"][1]
            dx = max(box["x"][0] - lx, lx - box["x"][1], 0.0)
            dz = max(box["z"][0] - lz, lz - box["z"][1], 0.0)
            if math.hypot(dx, dz) < p["r"] + 2.0:
                in_front.add(p["id"])
    gone |= in_front
    print("front ramps: peaks out of their way: %s" % sorted(in_front))
    print("skyway: %d pieces, %.2f km; peaks out of its way: %s" % (len(gsky["pts"]), length(loop_closed) / 1000, sorted(in_sky)))
    tight = (1e9, None)
    for i in range(len(gsky["pts"])):
        a, b, c = gsky["pts"][i - 1], gsky["pts"][i], gsky["pts"][(i + 1) % len(gsky["pts"])]
        h1, h2 = math.atan2(b[1] - a[1], b[0] - a[0]), math.atan2(c[1] - b[1], c[0] - b[0])
        turn = abs((h2 - h1 + math.pi) % math.tau - math.pi)
        if turn > 1e-6:
            tight = min(tight, (math.hypot(c[0] - b[0], c[1] - b[1]) / turn, (round(b[0]), round(b[1]))))
    print("  its tightest bend: %.0f m radius at %s" % tight)
    for c in CENTRES:
        at = polar(*c["at"])
        print("  %.0f m from %s's middle (its foot %d m)" % (poly_dist(at, loop_closed), c["id"], c["r"]))
    for r in gsky["ramps"]:
        line = [(q[0], q[1]) for q in r["pts"]]
        low = [(q[0], q[1]) for q in r["pts"] if q[2] > 0.9]
        near = min((poly_dist((p["x"], p["z"]), line) - p["r"], p["id"]) for p in peaks if p["id"] not in gone)
        road = min((min(poly_dist(q, v["pts"]) for q in low), v["id"]) for v in valley)
        cen = min((math.hypot(r["helix"]["x"] - polar(*c["at"])[0], r["helix"]["z"] - polar(*c["at"])[1]) - c["r"] - r["helix"]["r"] - RAMP_HALF, c["id"]) for c in CENTRES)
        print("  ramp %s: foot (%.0f, %.0f) heading %s, %.0f m long; nearest peak %s %.0f m, centre %s %.0f m, its foot is %.0f m from %s" % (
            r["id"], line[-1][0], line[-1][1], r["heading"], length(line), near[1], near[0], cen[1], cen[0], road[0], road[1]))
    assert not any(q in gone for pl in places for q in pl["peaks"]), gone
    peaks[:] = [p for p in peaks if p["id"] not in gone]
    homesteads[:] = [h for h in homesteads if h["peak"] not in gone]
    bridges[:] = [b for b in bridges if b["from"] not in gone and b["to"] not in gone]
    for p in peaks:
        p["ll"] = latlon(p["x"], p["z"])
    counts = {}
    for p in peaks:
        counts[p["cls"]] = counts.get(p["cls"], 0) + 1
    stats = {"centres": len(CENTRES), "towers": len(towers), "tallest_tower_m": max(t["h"] for t in towers),
             "peaks": len(peaks), "by_class": counts, "villages_and_outposts": len(places),
             "homesteads": len(homesteads), "bridges": len(bridges), "skyway_km": round(length(loop_closed) / 1000, 2),
             "merge_ramps": len(gsky["ramps"]), "valley_road_km": round(sum(length(v["pts"]) for v in valley) / 1000, 2),
             "farthest_village_m": round(max(math.hypot(*polar(*v["at"])) for v in VILLAGES))}

    def pts_out(pts):
        return [[round(x, 1), round(z, 1)] for x, z in pts]

    layout = {
        "note": "The Red Heights layout (docs/planets/red_heights/PLAN.md), written by tools/planets/red_heights_layout.py. Map metres round the port (x east, z south); ll is [lat, lon] for port_red.json; levels are level_m apart over the valley floor.",
        "seed": SEED, "sphere_radius": R, "level_m": LEVEL_M, "levels": LEVELS,
        "skyway": {"level": SKYWAY_LEVEL, "y_m": SKYWAY_LEVEL * LEVEL_M, "width_m": SKY_HALF * 2, "pts": pts_out(loop_closed)},
        "merge_ramps": [{"id": r["id"], "label": r["label"], "to_level": 0, "width_m": RAMP_HALF * 2, "side": r["side"],
                         "lane": r["lane"], "pts": r["pts"], "helix": r["helix"]} for r in gsky["ramps"]],
        "valley_roads": [{"id": v["id"], "label": v["label"], "width_m": VALLEY_HALF * 2, "pts": pts_out(v["pts"]), "note": v["note"]} for v in valley],
        "centres": CENTRES, "terraces": terraces, "towers": towers,
        "places": places, "front_ramps": fronts, "bridges": bridges, "homesteads": homesteads,
        "classes": CLASSES, "stats": stats, "peaks": peaks,
    }
    write_game(layout, byid={p["id"]: p for p in peaks})
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "layout.json"), "w") as f:
        json.dump(layout, f, indent=1)
    byid = {p["id"]: p for p in peaks}
    with open(os.path.join(OUT, "layout.svg"), "w") as f:
        f.write(map_svg(layout, byid))
    with open(os.path.join(OUT, "section.svg"), "w") as f:
        f.write(section_svg())
    print(json.dumps(stats, indent=1))


# ---------------------------------------------------------------- the game's data
# The roads the game lays today (port_red.json `roads`), each along a valley road
# of the layout as far as its place's junction.
GAME_ROADS = [
    {"id": "underway_nw", "label": "the Underway", "from": "port", "to": "crown_nw", "ring": "west_from_foot"},
    {"id": "underway_west", "label": "the Underway", "from": "crown_nw", "to": "crown_w", "ring": [-124.0, -174.0]},
    {"id": "underway_ne", "label": "the Underway", "from": "port", "to": "crown_ne", "ring": "east_from_foot"},
    {"id": "underway_east", "label": "the Underway", "from": "crown_ne", "to": "crown_e", "ring": [-56.0, -6.0]},
    {"id": "pilgrim_road", "label": "the Pilgrim road", "from": "port", "to": "pilgrims_rest", "along": "pilgrim_link",
     "whole": True, "skip": 2},
    {"id": "north_west_road", "label": "the North-west road", "from": "crown_nw", "to": "soot_turn", "along": "north_west_road",
     "to_turn": "foundry"},
    {"id": "soot_road", "label": "the Soot road", "from": "soot_turn", "to": "sootwell", "along": None},
    {"id": "scree_road", "label": "the Scree road", "from": "soot_turn", "to": "ledge_west", "along": "north_west_road",
     "from_turn": "foundry"},
    {"id": "tarn_road", "label": "the Tarn road", "from": "ledge_west", "to": "ledge_north", "along": "tunnel_road",
     "start_on": "north_west_road"},
    {"id": "highfold_road", "label": "the Highfold road", "from": "crown_ne", "to": "highfold", "along": "north_east_road"},
    {"id": "wren_road", "label": "the Wren road", "from": "crown_w", "to": "ledge_south_west", "along": "west_road"},
    {"id": "kiln_road", "label": "the Kiln road", "from": "crown_e", "to": "ledge_south_east", "along": "east_road"},
]


GAME_NOTE = ("The Red Heights as the game reads them (docs/planets/red_heights/PLAN.md). Written by "
             "tools/planets/red_heights_layout.py: change the layout there and run it again, do not edit this by hand. "
             "peaks: [latitude, longitude, a mountain of content/look/desert_landforms.json mountain_sets.heights, id], "
             "added to the planet's mountains (DesertLandforms.load_for). centres: the city centres the Heights node "
             "dresses with the city pieces (content/look/heights_city.json): rock (the mountain it stands on: a place's "
             "butte or a peak here), look, district (a noir centre's own character: heights_city.json districts), towers ([m east, m south of its middle, its top's height, width, look]). "
             "places, outposts and roads: what content/core/planets/port_red.json must say (a place's [lat, lon] and its "
             "butte's version, a landmark's map spot, a road's corners).")


SKY_NOTE = ("The skyway (heights.gd): one closed loop of deck, width_m wide, level as a speeder feels it all the way: "
            "alt_m over the ball where it is alt_at_m from the port (60 m over the valley floor at the Crown's foot). pts: [m east, m south] of the port, a "
            "piece from each to the next and from the last back to the first. ramps: a merge ramp each, ramp_width_m "
            "wide: a lane beside the deck's pieces lane[0] to lane[1] on `side` (1 left of the loop's direction, -1 "
            "right), then a spiral (helix: its middle, radius and turns) down to the ground and a run out; its pts "
            "are [m east, m south, how far down: 0 the deck, 1 the ground]. slip: where the port's road down passes "
            "the deck's height beside it the two are joined for len_m.")
SKY_SLIP = {"centre": "crown", "len_m": 18.0}


def write_game(L, byid):
    """content/core/heights/port_red.json: what the game reads (DesertLandforms,
    the Heights node) and what port_red.json's places, roads and landmarks must
    match (tests/test_red_heights.gut.gd)."""
    held = {}                     # lead peak id -> the place that stands on it today
    places, outposts, tops = {}, {}, {}
    for pl in L["places"]:
        lead = byid[pl["peaks"][0]]
        if not pl["place"]:
            continue
        if pl["kind"] == "outpost":
            v = next(v for v in VILLAGES if v["id"] == pl["id"])
            if v.get("on"):
                # On its village's top: the rock's +x is toward the village's
                # turn off its road, and a point `top_m` up maps a little nearer
                # the rock's middle (the ball is round). Its door (+x) faces the
                # village.
                host = next(p for p in L["places"] if p["id"] == v["on"])
                hl = byid[host["peaks"][0]]
                jn = next(f for f in L["front_ramps"] if f["place"] == host["id"])["junction"]
                ux, uz = jn[0] - hl["x"], jn[1] - hl["z"]
                ul = math.hypot(ux, uz)
                ux, uz = ux / ul, uz / ul
                k = R / (R + v["top_m"])
                ox, oz = v["top_at"]
                dx, dz = k * (ux * ox - uz * oz), k * (uz * ox + ux * oz)
                outposts[pl["place"]] = [round(hl["x"] + dx, 1), round(hl["z"] + dz, 1)]
                tops[pl["place"]] = {"place": host["place"], "yaw_deg": round(math.degrees(math.atan2(dz, -dx)), 1)}
            else:
                outposts[pl["place"]] = [lead["x"], lead["z"]]
            continue
        held[lead["id"]] = pl["place"]
        fr = next(f for f in L["front_ramps"] if f["place"] == pl["id"])
        places[pl["place"]] = {"ll": lead["ll"], "version": lead["version"], "face": latlon(*fr["junction"]),
                               "layout": pl["id"]}
    peaks = [[p["ll"][0], p["ll"][1], p["version"], p["id"]] for p in L["peaks"]
             if p["cls"] != "pad" and p["id"] not in held]
    centres = []
    valley = {v["id"]: v["pts"] for v in L["valley_roads"]}
    turns = {}                    # a centre's turn off its valley road: where its gate faces
    for c in L["centres"]:
        if "version" not in c:
            continue
        cx, cz = polar(*c["at"])
        ll = latlon(cx, cz)
        rock = "butte_" + c["place"] if c.get("place") else "centre_" + c["id"]
        extra = {k: c[k] for k in ("gate", "noir_below_m", "district") if k in c}
        if c["id"] == "crown":
            extra["road"] = CROWN_ROAD
            extra["quarter"] = CROWN_QUARTER
            # From the port's streets the plateau hides what stands low round it.
            extra["hide_low"] = {"note": "While the eye is within within_m of the middle and less than under_m over the top's "
                                         "ground, what stands with its top more than top_below_m under that ground is not drawn.",
                                 "within_m": CROWN["rim_m"] - 40.0, "under_m": 8.0, "top_below_m": 12.0}
        if c.get("place") and c.get("quarter"):
            extra["quarter"] = TOP_QUARTER
        if c.get("place"):
            # Its gate and lift on the port's side, or where its valley road passes
            # (the Foundry: the Crown's foot is 16 m off its port side).
            face = [90.0, 0.0]
            if c.get("gate_on"):
                on = valley[c["gate_on"]]
                turns[c["id"]] = on[nearest_index(on, (cx, cz))]
                face = latlon(*turns[c["id"]])
            places[c["place"]] = {"ll": ll, "version": c["version"], "face": face, "layout": c["id"]}
        else:
            peaks.append([ll[0], ll[1], c["version"], rock])
        centres.append({"id": c["id"], "name": c["name"], "rock": rock, "look": c["look"], **extra,
                        "towers": [[round(t["x"] - cx, 1), round(t["z"] - cz, 1), t["h"], t["w"], t["look"]]
                                   for t in L["towers"] if t["centre"] == c["id"]]})
    # Issue #1111: the villages' rocks dressed as the centres' are.
    hoods = []
    for v in VILLAGES:
        d = v.get("dress")
        if not d or not v.get("place"):
            continue
        h = {"id": v["id"], "name": v["name"], "rock": "butte_" + v["place"], "look": d["look"]}
        if d.get("district"):
            h["district"] = d["district"]
        if d.get("quarter"):
            h["quarter"] = {k: q for k, q in TOP_QUARTER.items() if k != "note"}   # (the note is on the centres')
        yards = [[o["top_at"][0], o["top_at"][1], o["top_r"]] for o in VILLAGES if o.get("on") == v["id"]]
        if yards:
            h["yards"] = yards
        h["towers"] = []
        hoods.append(h)
    roads = []
    lead_of = {pl["place"]: byid[pl["peaks"][0]] for pl in L["places"] if pl["place"]}
    foot_r, foot_a = crown_road_foot()
    junctions = {k: latlon(*ring(UNDERWAY_R, a)) for k, a in JUNCTIONS.items()}
    for k, q in turns.items():
        junctions["soot_turn" if k == "foundry" else k + "_turn"] = latlon(*q)
    for r in GAME_ROADS:
        via = []
        if r.get("ring") == "west_from_foot":
            # on from the road's foot, easing in to the Underway's line
            a1 = JUNCTIONS[r["to"]]
            n = max(2, round((foot_a - a1) / 6.0))
            way = [ring(foot_r + (UNDERWAY_R - foot_r) * i / n, foot_a + (a1 - foot_a) * i / n) for i in range(1, n)]
            via = [latlon(*q) for q in way]
        elif r.get("ring") == "east_from_foot":
            # back along the road's inner side, inside its piers
            a1 = JUNCTIONS[r["to"]]
            a = foot_a
            way = []
            while a < a1 - 3.0:
                way.append(ring(UNDERWAY_R, a))
                a += 6.0
            via = [latlon(*q) for q in way]
        elif r.get("ring"):
            a, a1 = r["ring"]
            step = 6.0 if a1 > a else -6.0
            way = []
            while (a - a1) * step <= 0:
                way.append(ring(UNDERWAY_R, a))
                a += step
            via = [latlon(*q) for q in way]
        elif r["along"]:
            pts = valley[r["along"]]
            if r.get("whole"):
                way = pts[r.get("skip", 0):]
            else:
                j0 = 0
                if r.get("from_turn"):
                    j0 = nearest_index(pts, turns[r["from_turn"]]) + 1
                if r.get("to_turn"):
                    j = nearest_index(pts, turns[r["to_turn"]]) - 1
                else:
                    j = nearest_index(pts, (lead_of[r["to"]]["x"], lead_of[r["to"]]["z"]))
                # (a road off the Underway starts where its valley road does, 33 m out)
                way = [pts[i] for i in list(range(j0, j, 2)) + [j]] if j >= j0 else []
            if r.get("start_on"):
                # from its own place's junction along that road to where this one leaves it
                on = valley[r["start_on"]]
                a = nearest_index(on, (lead_of[r["from"]]["x"], lead_of[r["from"]]["z"]))
                b2 = nearest_index(on, pts[0])
                step = 1 if b2 >= a else -1
                way = [on[i] for i in range(a, b2, step)] + way
            via = [latlon(*q) for q in way]
        roads.append({"id": r["id"], "label": r["label"], "from": r["from"], "to": r["to"], "via": via})

    def row(o):
        return json.dumps(o, ensure_ascii=False)
    out = ["{",
           '  "note": ' + json.dumps(GAME_NOTE) + ",",
           '  "pads": ' + row(PADS) + ",",
           '  "crown": ' + row(CROWN) + ",",
           '  "peaks": [']
    out += ["    " + row(p) + ("," if i < len(peaks) - 1 else "") for i, p in enumerate(peaks)]
    out += ["  ],", '  "centres": [']
    out += ["    " + row(c) + ("," if i < len(centres) - 1 else "") for i, c in enumerate(centres)]
    out += ["  ],", '  "villages_note": ' + json.dumps(HOODS_NOTE) + ",", '  "villages": [']
    out += ["    " + row(c) + ("," if i < len(hoods) - 1 else "") for i, c in enumerate(hoods)]
    sk = L["skyway"]
    skyway = {"note": SKY_NOTE, "alt_m": SKY_GAME["alt_m"], "alt_at_m": SKY_GAME["ring_r"], "width_m": sk["width_m"], "ramp_width_m": RAMP_HALF * 2,
              "slip": SKY_SLIP, "pts": sk["pts"][:-1],
              "ramps": [{k: r[k] for k in ("id", "label", "side", "lane", "helix", "pts")} for r in L["merge_ramps"]]}
    out += ["  ],", '  "places": ' + row(places) + ",", '  "outposts": ' + row(outposts) + ",", '  "outpost_tops": ' + row(tops) + ",",
            '  "skyway": ' + row(skyway) + ",",
            '  "junctions": ' + row(junctions) + ",", '  "roads": [']
    out += ["    " + row(r) + ("," if i < len(roads) - 1 else "") for i, r in enumerate(roads)]
    out += ["  ]", "}", ""]
    os.makedirs(os.path.dirname(GAME_OUT), exist_ok=True)
    with open(GAME_OUT, "w") as f:
        f.write("\n".join(out))
    apply_planet(places, outposts, roads, junctions, tops)


# The ground under packed peaks (DesertLandforms.mountain_flat_sites): a round,
# level pad a peak, the loose peaks' pads mixed by weight so the valley floors
# between feet a few metres apart are smooth. A firm pad's margin covers a
# town's road up (16 m out, 10 m wide).
PADS = {"note": "Packed peaks stand on round, level pads that mix where they meet (PlanetSphere's soft pads); "
                "a town's or centre's rock keeps a firm one for its lift and road, a centre's wide enough "
                "(centre_margin_m) for the shanty belt round its foot.",
        "level": True, "margin_m": 30.0, "blend_m": 50.0, "firm_blend_m": 110.0,
        "centre_margin_m": 54.0}


# The port's road down and the Underway (the road round the Crown's foot that
# the valley roads leave from). The road is the mountain towns' lit road
# (HillRamp): out past the rock's foot, down from the gate's bridge on the east,
# round the north side to the valley floor. The Underway hugs the Crown's foot
# inside that road's piers: the Foundry's and Lantern's rocks stand only 16 m
# off the Crown's, so there is no room further out.
CROWN_ROAD = {"note": "The port's lit road down to the valley floor (HillRamp, as a mountain town's road up): out_m "
                      "past the rock's foot, width_m wide, grade (rise over run), from outside the port's gate (from_m "
                      "from its middle, lift_m over the ground) over a bridge to the curl. The valley's roads leave "
                      "hub_m on from its foot. pier: a pier's size [along, across], one under every pier_every-th "
                      "piece and every bridge_pier_m under the bridge, none within pier_road_keep_m of a valley road.",
              "width_m": 12.0, "out_m": 16.0, "grade": 0.125, "segment_m": 9.0, "lamp_m": 18.0, "kerb_h": 0.8,
              "from_m": 200.0, "lift_m": 0.05, "hub_m": 26.0, "pier": [2.6, 3.8], "pier_every": 3, "bridge_pier_m": 30.0,
              "pier_road_keep_m": 9.0}
CROWN_RISE = 80.8                 # the port's floor over the rock's foot (the rock's height and its seat)
UNDERWAY_R = 377.0                # the Underway's middle, from the port
JUNCTIONS = {"crown_nw": -118.0, "crown_w": -180.0, "crown_ne": -62.0, "crown_e": 0.0}   # where on it (degrees: 0 east, -90 north)


def ring(r, a):
    a = math.radians(a)
    return (r * math.cos(a), r * math.sin(a))


def front_stack(place, lead, facing):
    """Where a village's front ramp stands in the game (HillRamp.front, from
    port_red.json's settlements.front and the place's "front": true, "left" or
    "right"): its box in the peak's own frame (+x toward the gate, +z to the
    left as you come up to it), the frame's axes on the map, the box's corners
    there, and its legs. None for a place with no front ramp."""
    with open(PLANET) as f:
        st = json.load(f)["settlements"]
    pl = next((q for q in st["places"] if q["id"] == place), None)
    if pl is None or not pl.get("front"):
        return None
    c = st["front"]
    side = {"left": 1, "right": -1}.get(pl["front"], 0)
    lift = bool(pl.get("lift"))
    w, tr, g = c["width_m"], c["turn_m"], c["grade"]
    near = c["clear_m"] + tr + w * 0.5
    off = c["side_m"] if side and lift else 0.0
    fixed = (2.0 * near - w * 2.0 - off) if side else -w
    legs, leg, best = 2, c["leg_min_m"], 1e9
    for k in range(2, 24, 2):
        l = (lead["h"] / g - fixed) / (k if side else k - 1)
        if l < c["leg_min_m"]:
            break
        if abs(l - c["leg_m"]) < best:
            best, legs, leg = abs(l - c["leg_m"]), k, l
    # The rock's foot here is its widest; the lanes start out_m past where it
    # really reaches on the gate's side, a little nearer: room for both.
    x0, x1 = lead["r"] - 16.0, lead["r"] + c["out_m"] + 2.0 * w + 2.0 * tr + 12.0
    if side:
        z0, z1 = -w * 0.5, near + leg + tr + w * 0.5 + 4.0
        if side < 0:
            z0, z1 = -z1, -z0
    else:
        z0, z1 = -(leg * 0.5 + tr + w * 0.5 + 4.0), leg * 0.5 + tr + w * 0.5 + 4.0
    ux = (facing[0], facing[1])
    uz = (-facing[1], facing[0])
    corners = [(lead["x"] + ux[0] * a + uz[0] * b, lead["z"] + ux[1] * a + uz[1] * b)
               for a, b in ((x0, z0), (x1, z0), (x1, z1), (x0, z1))]
    return {"x": (x0, x1), "z": (z0, z1), "ux": ux, "uz": uz, "corners": corners, "legs": legs, "leg": leg}


def crown_road_foot():
    """(the road's middle radius, the angle its foot stands at) as HillRamp plans it."""
    r = VARIANTS["terrace_crown"]["foot"] + CROWN_ROAD["out_m"] + CROWN_ROAD["width_m"] * 0.5
    return r, -math.degrees(CROWN_RISE / CROWN_ROAD["grade"] / r)


# The Crown: the port stays where it is and the valley floor drops round it
# (DesertLandforms.crown_of, PlanetSphere.set_crown). rim_m must hold the town's
# floor (its far corners are 213 m out); the fall has to end a far-ground cell
# (25 m) inside the rock's top, which is 262 m and more from the middle.
CROWN = {"note": "The port's plateau on its rock (PlanetSphere's crown): the town's floor is level out to rim_m, "
                 "the ground then falls over fall_m, inside the rock's top (the rock hides it), to the rock's foot, "
                 "which is level out to pad_margin_m past it and eases into the open ground over pad_blend_m. "
                 "drop_m lowers the open ground so it meets that foot. under_m: the top outside the town is paved (the "
                 "quarter), and the sand lies this far under that paving, as under the town's own. The rock is `rock`, "
                 "a `version` with a seat.",
         "rock": "centre_crown", "version": "terrace_crown", "rim_m": 218.0, "fall_m": 6.0, "under_m": 0.12,
         "pad_margin_m": 54.0, "pad_blend_m": 110.0, "drop_m": 66.0}


# The Crown's top outside the port's wall: the port's small homes, in rings of
# lanes on one paving from the wall to the rim (HeightsCity.quarter; its sizes
# are look numbers, content/look/heights_city.json `quarter`).
CROWN_QUARTER = {"note": "The quarter round the port's wall on the Crown's top (Heights.quarter_of, HeightsCity.quarter; "
                         "sizes in content/look/heights_city.json `quarter`): the port's small homes, in rings of lanes "
                         "from the wall to the rim, an avenue out from every gate in the wall. apron_keep: metres along "
                         "the wall from the main gate's middle [from, to] of the apron that stay clear (the gate's "
                         "street, the speeder seller's post). pave_apron: the apron is paved as a forecourt "
                         "(heights_city.json floors.forecourt), where the town itself leaves it as sand.",
                 "apron_keep": [-22.0, 64.0], "pave_apron": True}

# A mountain town's own top (issue #1111): the same rows of homes and streets
# round the town, from its floor to the rock's rim, so the town is the middle of
# a neighbourhood and not a camp on a bare plateau.
TOP_QUARTER = {"note": "The quarter round a mountain town on its own rock's top (Heights.quarter_on_top, "
                       "HeightsCity.quarter; sizes in content/look/heights_city.json `quarter`): rows of homes and "
                       "lanes from the town's floor to the rim, an avenue out from every gate. lift_m: the paving "
                       "over the rock's top (the town's own paving is at the same level). way_half_m: the way from "
                       "the main gate to the rim stays clear this far each side of the gate's line (the lift's deck, "
                       "the road's bridge).",
               "lift_m": 0.02, "way_half_m": 8.0}


HOODS_NOTE = ("A village's rock dressed as a centre's is (issue #1111; the Heights node reads these after `centres`): "
              "blocks on its shelves and the shanty at its foot in `look`, no towers. `quarter`: rows of homes and "
              "streets on its top round the village. `yards`: [m along the rock's +x, m along its +z, reach] of an "
              "outpost's yard on that top, which the homes and the paving keep off.")


PLANET = os.path.join(os.path.dirname(__file__), "..", "..", "content", "core", "planets", "port_red.json")


def apply_planet(places, outposts, roads, junctions, tops=None):
    """port_red.json kept in step: each place's lat, lon and butte, the two
    outposts' spots and the road list. Edits the text in place (the file is
    hand formatted), nothing else in it."""
    import re
    with open(PLANET) as f:
        t = f.read()

    def sub(start, pat, new, within):
        nonlocal t
        m = re.compile(pat).search(t, start)
        assert m and m.start() - start < within, pat
        t = t[:m.start()] + new + t[m.end():]

    at_places = t.index('"places"')
    for pid, info in places.items():
        k = t.index('"id": "%s"' % pid, at_places)
        sub(k, r'"lat": -?[0-9.]+', '"lat": %s' % info["ll"][0], 400)
        sub(k, r'"lon": -?[0-9.]+', '"lon": %s' % info["ll"][1], 400)
        sub(k, r'"butte": \{[^}]*\}', '"butte": { "version": "%s", "face": %s }' % (info["version"], json.dumps(info["face"])), 6000)
    at_marks = t.index('"landmarks"')
    for lid, (x, z) in outposts.items():
        k = t.index('"id": "%s"' % lid, at_marks)
        sub(k, r'"at": \[\s*-?[0-9.]+,\s*0,\s*-?[0-9.]+\s*\]', '"at": [\n        %s,\n        0,\n        %s\n      ]' % (x, z), 300)
        top = (tops or {}).get(lid)
        if top:
            # In a village, on its rock's top: turned to it, `top_of` it, and no
            # `clear` (that would keep the village's own rock off it).
            sub(k, r'"yaw_deg": -?[0-9.]+', '"yaw_deg": %s' % top["yaw_deg"], 400)
            end = t.index("}", k)
            block = t[k:end]
            block = re.sub(r',\s*"clear": [0-9.]+', "", block)
            block = re.sub(r',\s*"top_of": "[^"]*"', "", block)
            block = block.replace('"yaw_deg": %s' % top["yaw_deg"], '"yaw_deg": %s,\n      "top_of": "%s"' % (top["yaw_deg"], top["place"]), 1)
            t = t[:k] + block + t[end:]
    a = t.index('"roads": [', t.index('"roads": {'))
    # the junctions line just before the road list (written fresh each time)
    line = '"junctions": %s,\n    ' % json.dumps(junctions)
    k = t.rfind('"junctions": {', t.index('"roads": {'), a)
    if k >= 0:
        t = t[:k] + t[a:]
        a = k
    t = t[:a] + line + t[a:]
    a += len(line)
    b = t.index("\n    ]", a)
    rows = ['      { "id": %s, "label": %s, "from": %s, "to": %s, "via": %s }'
            % tuple(json.dumps(r[k]) for k in ("id", "label", "from", "to", "via")) for r in roads]
    t = t[:a] + '"roads": [\n' + ",\n".join(rows) + t[b:]
    json.loads(t)
    with open(PLANET, "w") as f:
        f.write(t)


# ---------------------------------------------------------------- the map
def map_svg(L, byid):
    S = 0.40
    W, H = 1400, 1300
    ox, oz = W / 2, 860

    def P(x, z):
        return (ox + x * S, oz + z * S)

    def poly(pts):
        return " ".join("%.1f,%.1f" % P(x, z) for x, z in pts)
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Helvetica, Arial, sans-serif">' % (W, H, W, H)]
    o.append('<defs><filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2.5" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter></defs>')
    o.append('<rect width="100%" height="100%" fill="#efd6b2"/>')
    o.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="#e2b98e"/>' % (ox, oz, DISTRICT_R * S))
    RR = DISTRICT_R + 300
    o.append('<path d="M %.1f %.1f L %.1f %.1f A %.1f %.1f 0 0 1 %.1f %.1f Z" fill="#efd6b2"/>' % (
        ox, oz, *P(*polar(DUNE_ARC[0], RR)), RR * S, RR * S, *P(*polar(DUNE_ARC[1], RR))))
    o.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="#e2b98e"/>' % (ox, oz, DUNE_R * S))
    for d in (500, 1000, 1500):
        o.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="none" stroke="#8a5a3a" stroke-opacity="0.3" stroke-dasharray="4 6"/>' % (ox, oz, d * S))
        o.append('<text x="%.1f" y="%.1f" font-size="11" fill="#8a5a3a">%d m</text>' % (ox + 4, oz + d * S - 4, d))
    for v in L["valley_roads"]:
        o.append('<polyline points="%s" fill="none" stroke="#6b4a36" stroke-width="%.1f" stroke-linejoin="round" stroke-linecap="round"/>' % (poly(v["pts"]), 12 * S + 2))
        o.append('<polyline points="%s" fill="none" stroke="#c9a67c" stroke-width="0.8" stroke-dasharray="3 5"/>' % poly(v["pts"]))
    # The Underway round the Crown's north foot, and the port's road down over
    # it: the bridge out of the east gate, then the curl to the valley floor.
    foot_r, foot_a = crown_road_foot()
    under = [ring(UNDERWAY_R, a) for a in range(-180, 1, 4)]
    o.append('<polyline points="%s" fill="none" stroke="#6b4a36" stroke-width="%.1f" stroke-linecap="round"/>' % (poly(under), 8 * S + 1.5))
    down = [(CROWN_ROAD["from_m"], 0.0)] + [ring(foot_r, foot_a * i / 30.0) for i in range(31)]
    hub = ring(foot_r, foot_a)
    down.append((hub[0] - CROWN_ROAD["hub_m"], hub[1]))
    way_svg = '<polyline points="%s" fill="none" stroke="#ffd28a" stroke-width="%.1f" stroke-linejoin="round"/>' % (poly(down), CROWN_ROAD["width_m"] * S + 1.0)
    col = {"T": "#5a2016", "L": "#7b3420", "M": "#9a4a2c", "S": "#b8663e"}
    for p in sorted(L["peaks"], key=lambda q: q["h"]):
        x, y = P(p["x"], p["z"])
        if p["cls"] == "pad":
            o.append('<rect x="%.1f" y="%.1f" width="28" height="28" fill="#9aa0a6" stroke="#2b2f33"/>' % (x - 14, y - 14))
            o.append('<text x="%.1f" y="%.1f" font-size="10" text-anchor="middle" fill="#2b2f33">R</text>' % (x, y + 4))
            continue
        o.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s" stroke="#3b140c" stroke-width="0.7"/>' % (x, y, p["r"] * S, col[p["cls"]]))
        if p["use"] == "village":
            o.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="#f2e2c4" stroke="#3b140c" stroke-width="0.8"/>' % (x, y, p["top"] * S))
        elif p["use"] == "homestead":
            o.append('<rect x="%.1f" y="%.1f" width="4.5" height="4.5" fill="#f6ead2" stroke="#3b140c" stroke-width="0.5"/>' % (x - 2.2, y - 2.2))
        elif p["use"] == "tooth":
            o.append('<circle cx="%.1f" cy="%.1f" r="2" fill="#ffd9a0"/>' % (x, y))
    for b in L["bridges"]:
        a, c = byid[b["from"]], byid[b["to"]]
        o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#2a6fdb" stroke-width="2.2"%s/>' % (
            *P(a["x"], a["z"]), *P(c["x"], c["z"]), "" if b["kind"] == "bridge" else ' stroke-dasharray="3 3"'))
    for s in L["front_ramps"]:
        o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#ff8a1e" stroke-width="3"/>' % (*P(*s["junction"]), *P(*s["foot"])))
        if s.get("stack"):
            # In the game: where its two lanes of switchbacks stand.
            o.append('<polygon points="%s" fill="#ff8a1e" fill-opacity="0.35" stroke="#ff8a1e" stroke-width="1.5"/>' % " ".join(
                "%.1f,%.1f" % P(*q) for q in s["stack"]))
            continue
        if s["legs"]:
            fx, fz = s["foot"]
            gx, gz = s["gate"]
            ux, uz = s["facing"]
            px, pz = -uz, ux
            amp = s["leg_m"] * 0.33
            zz = []
            for i in range(s["legs"] + 1):
                t = i / s["legs"]
                sd = 0 if i in (0, s["legs"]) else (amp if i % 2 else -amp)
                zz.append((fx + (gx - fx) * t + px * sd, fz + (gz - fz) * t + pz * sd))
            o.append('<polyline points="%s" fill="none" stroke="#ff8a1e" stroke-width="2.2" stroke-linejoin="round"/>' % poly(zz))
        o.append('<circle cx="%.1f" cy="%.1f" r="3" fill="#ff8a1e" stroke="#3b140c" stroke-width="0.7"/>' % P(*s["gate"]))
    lvcol = ["#8c4a2e", "#a05a36", "#b46e44", "#c88656", "#dca06c", "#ecbd8c"]
    for t in sorted(L["terraces"], key=lambda q: q["level"]):
        x, y = P(t["x"], t["z"])
        o.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s" stroke="#2a1008" stroke-width="0.9"/>' % (x, y, t["r"] * S, lvcol[t["level"]]))
        if t["look"] == "noir":
            o.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="none" stroke="%s" stroke-width="1.4" stroke-dasharray="7 4" filter="url(#glow)"/>' % (
                x, y, t["r"] * S - 2, NEON_PINK if t["level"] % 2 else NEON_CYAN))
    rng = random.Random(7)
    for c in L["centres"]:
        cx, cz = polar(*c["at"])
        for _ in range(int(c["r"] * 0.9)):
            a = rng.uniform(0, math.tau)
            d = c["r"] * math.sqrt(rng.uniform(0.02, 0.95))
            x, y = P(cx + d * math.cos(a), cz + d * math.sin(a))
            w = rng.uniform(2.5, 5.5)
            o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#3b1a10" opacity="0.55" transform="rotate(%.0f %.1f %.1f)"/>' % (
                x - w / 2, y - w / 2, w, w * rng.uniform(0.6, 1.4), math.degrees(a), x, y))
    for t in L["towers"]:
        x, y = P(t["x"], t["z"])
        w = max(5, t["w"] * S)
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" stroke="%s" stroke-width="1"/>' % (
            x - w / 2, y - w / 2, w, w, "#1c1c22" if t["look"] == "noir" else "#4a1e12", NEON_CYAN if t["look"] == "noir" else "#f2e2c4"))
    o.append('<rect x="%.1f" y="%.1f" width="44" height="44" fill="#d9c2a0" stroke="#2a1008" stroke-dasharray="3 2"/>' % (ox - 22, oz - 22))
    o.append('<text x="%.1f" y="%.1f" font-size="9" text-anchor="middle" fill="#2a1008">PIT</text>' % (ox, oz + 3))
    for r in L["merge_ramps"]:
        up = r["to_level"] > SKYWAY_LEVEL
        line = [(q[0], q[1]) for q in r["pts"]]
        o.append('<polyline points="%s" fill="none" stroke="#2a1d18" stroke-width="%.1f" stroke-linecap="round"/>' % (poly(line), 9 * S + 2))
        o.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="1.3"/>' % (poly(line), "#7fe0a0" if up else "#ffb04a"))
    sk = L["skyway"]["pts"]
    o.append('<polyline points="%s" fill="none" stroke="#141014" stroke-width="%.1f" stroke-linejoin="round"/>' % (poly(sk), 16 * S + 4))
    o.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="1.2" stroke-dasharray="2 4" filter="url(#glow)"/>' % (poly(sk), NEON_CYAN))
    acc = 0.0
    for i in range(len(sk) - 1):
        acc += math.hypot(sk[i + 1][0] - sk[i][0], sk[i + 1][1] - sk[i][1])
        if acc > 45:
            acc = 0
            o.append('<circle cx="%.1f" cy="%.1f" r="1.4" fill="#f3d27a"/>' % P(*sk[i]))
    for c in L["centres"]:
        x, y = P(*polar(*c["at"]))
        o.append('<text x="%.1f" y="%.1f" font-size="15" font-weight="bold" text-anchor="middle" fill="#fff4e0" stroke="#1e0d08" stroke-width="3.5" paint-order="stroke">%s</text>' % (x, y - c["r"] * S - 6, c["name"].upper()))
        o.append('<text x="%.1f" y="%.1f" font-size="10" text-anchor="middle" fill="#fff4e0" stroke="#1e0d08" stroke-width="3" paint-order="stroke">levels %d to %d · %s</text>' % (
            x, y - c["r"] * S + 7, c["levels"][0], c["levels"][1], c["look"]))
    for pl in L["places"]:
        p = byid[pl["peaks"][0]]
        x, y = P(p["x"], p["z"])
        o.append('<text x="%.1f" y="%.1f" font-size="12" font-weight="bold" text-anchor="middle" fill="#1e0d08" stroke="#f6ead2" stroke-width="3" paint-order="stroke">%s</text>' % (x, y - p["r"] * S - 4, pl["name"]))
    for v in L["valley_roads"]:
        x, z = v["pts"][-1]
        o.append('<text x="%.1f" y="%.1f" font-size="10" font-style="italic" text-anchor="middle" fill="#3a2a22">%s</text>' % (*P(x * 1.03, z * 1.03 + (12 if z > 0 else -4)), v["label"]))
    o.append(way_svg)
    x, y = P(*ring(foot_r + 40, foot_a * 0.45))
    o.append('<text x="%.1f" y="%.1f" font-size="10" font-style="italic" fill="#3a2a22" stroke="#f6ead2" stroke-width="2.5" paint-order="stroke">the port\'s road down</text>' % (x, y))
    x, y = P(*polar(-128, 470))
    o.append('<text x="%.1f" y="%.1f" font-size="13" font-weight="bold" font-style="italic" fill="%s" stroke="#141014" stroke-width="3" paint-order="stroke">THE SKYWAY · one level, 60 m</text>' % (x - 150, y, NEON_CYAN))
    o.append('<text x="%.1f" y="%.1f" font-size="20" font-style="italic" text-anchor="middle" fill="#8a5a3a">open red dunes: natives, the barge, the worm</text>' % (ox, oz + 380))
    lx, ly = 22, 28
    st = L["stats"]
    o.append('<text x="%d" y="%d" font-size="22" font-weight="bold" fill="#1e0d08">The Red Heights: layout draft 2</text>' % (lx, ly))
    o.append('<text x="%d" y="%d" font-size="12" fill="#1e0d08">%d city centres · %d towers (tallest %d m) · %d villages and outposts within %.1f km · %d homesteads · %d peaks</text>' % (
        lx, ly + 20, st["centres"], st["towers"], st["tallest_tower_m"], st["villages_and_outposts"], st["farthest_village_m"] / 1000, st["homesteads"], st["peaks"]))
    o.append('<text x="%d" y="%d" font-size="12" fill="#1e0d08">skyway %.1f km, level all the way · %d merge ramps · %.1f km of valley road</text>' % (
        lx, ly + 36, st["skyway_km"], st["merge_ramps"], st["valley_road_km"]))
    rows = [
        ('<rect x="%d" y="%d" width="18" height="7" fill="#141014"/><line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="%s" stroke-dasharray="2 3"/>', "skyway: one loop, a 16 m deck on piers 60 m over the valley floor", lambda y: (lx, y - 7, lx, y - 3.5, lx + 18, y - 3.5, NEON_CYAN)),
        ('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#ffb04a" stroke-width="3"/>', "merge ramp: a lane beside the deck, a spiral down to a valley road", lambda y: (lx, y - 4, lx + 18, y - 4)),
        ('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#6b4a36" stroke-width="6"/>', "valley road on the ground (level 0)", lambda y: (lx, y - 4, lx + 18, y - 4)),
        ('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#ff8a1e" stroke-width="3"/>', "front ramp: slip road + switchbacks to a village's gate", lambda y: (lx, y - 4, lx + 18, y - 4)),
        ('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#2a6fdb" stroke-width="3"/>', "bridge top to top (dashed: ramp down)", lambda y: (lx, y - 4, lx + 18, y - 4)),
        ('<circle cx="%d" cy="%d" r="7" fill="#ecbd8c" stroke="#2a1008"/>', "city terraces, one ring a level (darker = lower)", lambda y: (lx + 9, y - 4)),
        ('<circle cx="%d" cy="%d" r="7" fill="#a05a36" stroke="%s" stroke-dasharray="4 2"/>', "noir: metal panels, pipes, neon", lambda y: (lx + 9, y - 4, NEON_PINK)),
        ('<rect x="%d" y="%d" width="10" height="10" fill="#1c1c22" stroke="%s"/>', "tower, 40 to 260 m (noir / stone)", lambda y: (lx + 4, y - 9, NEON_CYAN)),
        ('<circle cx="%d" cy="%d" r="7" fill="#7b3420" stroke="#3b140c"/>', "peak (darker = taller); cream top = village", lambda y: (lx + 9, y - 4)),
        ('<rect x="%d" y="%d" width="6" height="6" fill="#f6ead2" stroke="#3b140c"/>', "homestead: one house, shrine, lookout or neon shack", lambda y: (lx + 6, y - 7)),
        ('<rect x="%d" y="%d" width="12" height="12" fill="#9aa0a6" stroke="#2b2f33"/>', "Remnant outpost pad", lambda y: (lx + 3, y - 10)),
    ]
    y = ly + 64
    for tpl, text, args in rows:
        o.append(tpl % args(y))
        o.append('<text x="%d" y="%d" font-size="12" fill="#1e0d08">%s</text>' % (lx + 26, y, text))
        y += 19
    o.append('<text x="%d" y="%d" font-size="12" fill="#1e0d08">N is up · rings every 500 m</text>' % (lx, y + 4))
    o.append('</svg>')
    return "\n".join(o)


# ---------------------------------------------------------------- the section
def section_svg():
    """A slice through a city centre: rock terraced into streets LEVEL_M apart,
    blocks that stand on one street and open their upper floor onto the next,
    footbridges, a lift, the skyway at level 3 crossing a valley between towers
    with a merge ramp dropping off it, noir low down, stone above."""
    W, H = 1400, 760
    S = 2.0
    gx, gy = 40, 640

    def X(m):
        return gx + m * S

    def Y(m):
        return gy - m * S * 1.6    # heights drawn 1.6x so the levels read
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Helvetica, Arial, sans-serif">' % (W, H, W, H)]
    o.append('<defs><filter id="g" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>'
             '<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2a1420"/><stop offset="1" stop-color="#c46a3a"/></linearGradient>'
             '<pattern id="panel" width="8" height="10" patternUnits="userSpaceOnUse"><rect width="8" height="10" fill="#3a3d44"/><rect x="0.5" y="0.5" width="7" height="9" fill="none" stroke="#5c616b" stroke-width="0.8"/></pattern></defs>')
    o.append('<rect width="100%" height="100%" fill="url(#sky)"/>')
    for lv in range(0, 6):
        y = Y(lv * LEVEL_M)
        o.append('<line x1="0" y1="%.1f" x2="%d" y2="%.1f" stroke="#ffe8c8" stroke-opacity="0.18" stroke-dasharray="4 6"/>' % (y, W, y))
        o.append('<text x="%d" y="%.1f" font-size="12" fill="#ffe8c8" opacity="0.85">L%d · %d m · %s</text>' % (W - 250, y - 4, lv, lv * LEVEL_M, LEVELS[lv]))
    rockA = [(0, 0), (0, 20), (40, 20), (52, 40), (96, 40), (110, 60), (150, 60), (160, 80), (210, 80), (222, 100), (250, 100),
             (262, 80), (282, 60), (300, 40), (316, 20), (330, 0)]
    rockB = [(420, 0), (436, 20), (470, 20), (480, 40), (520, 40), (532, 60), (575, 60), (590, 80), (650, 80), (650, 0)]
    for rk in (rockA, rockB):
        o.append('<polygon points="%s" fill="#6a2a1a" stroke="#2a1008" stroke-width="1.5"/>' % " ".join("%.1f,%.1f" % (X(a), Y(b)) for a, b in rk))
        for i in range(len(rk) - 1):
            (a, b), (c, d) = rk[i], rk[i + 1]
            if b == d and b > 0:
                o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#e0b48a" stroke-width="3"/>' % (X(a), Y(b), X(c), Y(d)))
    o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#c9a67c" stroke-width="4"/>' % (X(0), Y(0), X(650), Y(0)))
    # blocks: (x0, width, level of the street it stands on + 1, floors, look);
    # a block of more than 5 floors opens its 6th storey onto the next street up.
    blocks = [(6, 30, 1, 9, "noir"), (44, 26, 2, 8, "noir"), (100, 34, 3, 9, "stone"), (152, 30, 4, 7, "stone"),
              (214, 30, 5, 4, "stone"), (264, 18, 4, 10, "stone"), (288, 12, 3, 9, "noir"), (304, 10, 2, 10, "noir"),
              (440, 28, 1, 10, "noir"), (484, 34, 2, 9, "noir"), (536, 36, 3, 9, "stone"), (596, 40, 4, 6, "stone")]
    for x0, w, lv, fl, look in blocks:
        y0 = (lv - 1) * LEVEL_M
        y1 = y0 + fl * 4.0
        fill = "url(#panel)" if look == "noir" else "#8e4a30"
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" stroke="#1a0a06" stroke-width="1.2"/>' % (X(x0), Y(y1), w * S, (y1 - y0) * S * 1.6, fill))
        for f in range(1, fl):
            fy = Y(y0 + f * 4.0)
            o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#1a0a06" stroke-opacity="0.35"/>' % (X(x0), fy, X(x0 + w), fy))
            for k in range(int(w // 6)):
                if (f * 7 + k * 3 + x0) % 5 != 0:
                    o.append('<rect x="%.1f" y="%.1f" width="5" height="4" fill="%s" opacity="0.85"/>' % (X(x0 + 2 + k * 6), fy - 9, "#ffcf7a" if look == "stone" else "#9ff6ff"))
        if look == "noir":
            o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="2.5" filter="url(#g)"/>' % (
                X(x0), Y(y0 + 8.5), X(x0 + w), Y(y0 + 8.5), NEON_PINK if x0 % 2 else NEON_CYAN))
            o.append('<rect x="%.1f" y="%.1f" width="10" height="26" fill="none" stroke="%s" stroke-width="2" filter="url(#g)"/>' % (X(x0 + w) - 8, Y(y0 + 30), NEON_PINK))
        if fl > 5:
            o.append('<rect x="%.1f" y="%.1f" width="8" height="12" fill="#ffe08a" stroke="#1a0a06"/>' % (X(x0 + w) - 4, Y(y0 + 20 + 3.5)))
        o.append('<rect x="%.1f" y="%.1f" width="8" height="12" fill="#ffe08a" stroke="#1a0a06"/>' % (X(x0) + 2, Y(y0 + 3.5)))
    tx, tw, ty0, th = 236, 14, 80, 150
    top = max(10, Y(ty0 + th))
    o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#4a1e12" stroke="#1a0a06" stroke-width="1.5"/>' % (X(tx), top, tw * S, Y(ty0) - top))
    o.append('<text x="%.1f" y="104" font-size="11" fill="#ffe8c8" text-anchor="middle">a tower runs on up: 120 to 260 m</text>' % X(tx + 7))
    for a, b, yy in ((36, 44, 52), (70, 100, 60), (182, 214, 92), (298, 304, 46)):
        o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#ffe8c8" stroke-width="2.4"/>' % (X(a), Y(yy), X(b), Y(yy)))
    o.append('<rect x="%.1f" y="%.1f" width="10" height="%.1f" fill="#9fd8ff" fill-opacity="0.35" stroke="#cfefff"/>' % (X(92), Y(100), Y(20) - Y(100)))
    o.append('<text x="%.1f" y="%.1f" font-size="11" fill="#cfefff" text-anchor="middle">lift</text>' % (X(94), Y(102)))
    deck = 3 * LEVEL_M
    o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="9" fill="#141014"/>' % (X(300), Y(deck), (440 - 300) * S))
    for px in range(316, 440, 30):
        o.append('<rect x="%.1f" y="%.1f" width="7" height="%.1f" fill="#2a2228" stroke="#141014"/>' % (X(px), Y(deck) + 9, Y(0) - Y(deck) - 9))
    o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="2" stroke-dasharray="3 5" filter="url(#g)"/>' % (X(300), Y(deck) - 1, X(440), Y(deck) - 1, NEON_CYAN))
    o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="9" fill="#141014" opacity="0.85"/>' % (X(240), Y(deck), 60 * S))
    o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="9" fill="#141014" opacity="0.85"/>' % (X(440), Y(deck), 40 * S))
    o.append('<text x="%.1f" y="%.1f" font-size="13" font-weight="bold" fill="%s" text-anchor="middle" stroke="#141014" stroke-width="3" paint-order="stroke">THE SKYWAY · level 3 · the same 60 m in every centre</text>' % (X(370), Y(deck) - 10, NEON_CYAN))
    ramp = [(360, deck), (380, deck - 2), (400, deck - 10), (420, deck - 24), (436, 20)]
    o.append('<polyline points="%s" fill="none" stroke="#ffb04a" stroke-width="4"/>' % " ".join("%.1f,%.1f" % (X(a), Y(b) + 12) for a, b in ramp))
    o.append('<text x="%.1f" y="%.1f" font-size="11" fill="#ffd9a0">merge ramp: peels off beside the deck and drops away</text>' % (X(330), Y(deck) + 60))
    o.append('<text x="%.1f" y="%.1f" font-size="11" fill="#2a1008">valley road · level 0</text>' % (X(340), Y(0) + 16))
    o.append('<text x="24" y="30" font-size="20" font-weight="bold" fill="#ffe8c8">A city centre in section: the levels</text>')
    o.append('<text x="24" y="50" font-size="12" fill="#ffe8c8">Streets are cut into the rock every 20 m (five 4 m floors). A block stands on one street and its 6th storey door (yellow, right side) opens onto the next street up.</text>')
    o.append('<text x="24" y="66" font-size="12" fill="#ffe8c8">Footbridges (cream) cross between blocks at any level; lifts and stairs climb the shelves. Lower levels and the works are noir: metal panels, pipes, neon. The upper town is the stone we have.</text>')
    o.append('<text x="24" y="82" font-size="12" fill="#ffe8c8">Heights drawn 1.6x so the levels read.</text>')
    o.append('</svg>')
    return "\n".join(o)


if __name__ == "__main__":
    main()
