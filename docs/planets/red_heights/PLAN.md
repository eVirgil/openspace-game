# The Red Heights: the red world's mountain city

> The red planet layout is not right. The mountains should have more variation
> and be closer, way closer. In a small region it's mostly dense mountains, tall
> and short, and cities and towns on pretty much all of them [...] it could just
> be a single house. The speeder ramps and roads should connect directly to the
> front of the towns and be more like a highway system [...] every town should
> be on a mountain or set of mountains, including the main port town. Tall
> mountains.
>
> It's like a big city like we have plus all the outposts and villages very
> close by, and the city center is much more dense. Think about Chongqing [...]
> walkways and terraces often sit at different levels between blocks. The 5th
> floor might be ground floor for the street next to it. There's a speeder road
> highway that is one level that goes between the different city centers [...]
> We might need to make some really tall buildings. Keep the design and
> aesthetic we have but add some of the cyber noir neons and metallic panels
> [...] The connections on the highways should be more like merge ramps.

This is the layout and the plan. The mountains are made (see "The mountain
set"); the build follows in the order under "Phases".

| | |
|---|---|
| ![map](layout.svg) | ![section](section.svg) |

- `layout.svg`: the map. `section.svg`: a city centre in section, showing the
  levels.
- `layout.json`: every peak, centre, terrace, tower, road, ramp, village,
  homestead and bridge, in map metres and in `[lat, lon]` for `port_red.json`.
- Made by `python3 tools/planets/red_heights_layout.py`. It is deterministic,
  so change the numbers at the top of the file and run it again.

## What is wrong today

| | Today | The Heights |
|---|---|---|
| Mountain country | 6 pockets, each 700 to 900 m across, 1.7 to 2.4 km apart | one district, 1.5 km round the port; feet touch and run into ridges |
| Peaks | ~70, all 100 to 130 m across the foot, ~60 m tall | ~200 in four sizes: spurs (24 to 50 m tall) to teeth (140 to 200 m) |
| Places | the port plus 7, 1.6 to 2.7 km out | 4 city centres, 13 villages and outposts within 1.4 km, ~80 homesteads |
| Port | on flat sand | on the Crown: its streets 80 m over the valley floor |
| Roads | dirt strips that meet a curl ramp's foot or a lift | one level skyway, merge ramps, valley roads, front ramps to the gates |

## The layout

### Levels

The city is built in street levels 20 m apart, five floors of 4 m. A block
stands on one street and its 6th storey opens onto the next street up the
slope. Footbridges cross between blocks at any level. Lifts and stairs climb
the shelves.

| Level | Height | What is there |
|---|---|---|
| L0 | 0 m | the valley floor: valley roads, the Underways, the works' yards |
| L1 | 20 m | the low streets |
| L2 | 40 m | the mid terraces |
| L3 | 60 m | **the skyway**, and the terraces it runs through |
| L4 | 80 m | the crown streets: the port's pit, bays and cantina |
| L5 | 100 m | the high terraces; towers run on up to 260 m |

### The four city centres

Each centre is a knot of mountains with streets cut into the rock, one ring a
level, the lowest ring widest. Towers stand on the rings.

| Centre | Where | Levels | Look | Towers | What it is |
|---|---|---|---|---|---|
| **the Crown** | the port (0, 0), 368 m | L0 to L4 | stone above, noir L0 to L2 | 16, 110 to 190 m | The port city. The pit and bays are on L4 and keep a clear sky over them. The Underways are underneath. |
| **Sootwell Foundry** | 640 m NW | L0 to L4 | noir | 8, 70 to 140 m | The old mining town, grown into the city's works: metal-clad blocks, pipe bridges, stacks. The dancer's bar. |
| **Lantern Market** | 640 m NE | L0 to L4 | noir | 9, 80 to 160 m | The market: stalls stacked on every level, neon along the terrace edges, the busiest footbridges. |
| **the Pilgrims' Rest** | 880 m N | L1 to L5 | stone | 4, 40 to 70 m | The old town, the highest centre: stone stairs and shrines, no neon. The storyteller. |

The centres are 300 to 400 m apart from edge to edge, close enough that they
read as one big city.

### The skyway and merge ramps

This is the first plan. The game's skyway (phase 5) is a shorter loop with
three ramps: see "The skyway" under "In the game" for what was built and why.

- **The skyway** is one closed loop, 3.7 km long. Its deck is 16 m wide and
  stays **level at L3 (60 m) the whole way round**. It runs on pillars over the
  valleys, along cuts in the mountains' shoulders and through the middle of every
  centre, between the towers. It also passes the Crown's south face, where the
  Dunes road leaves.
- **Merge ramps** (22, an off ramp and an on ramp at 11 points). An off ramp's
  lane pulls out beside the deck over 90 m, runs beside it, then turns away into
  a **spiral** that climbs or drops about one level a turn, 38 m across, to its
  street. An on ramp is the same backwards and merges into the lane. This is the
  stacked spiral interchange of a mountain city. There are no T junctions on the
  skyway.
- **Valley roads** (6 km, on the ground, L0) run from the bottom of the spirals
  out to the villages and outposts. They also carry the Dunes road and the
  Tunnel road, which goes through the port tunnel to the race country.
- **Front ramps.** Each village's slip road leaves its valley road and climbs its
  peak's front face in switchbacks at a 0.15 grade. It arrives square at the
  front gate, which faces the road. The gate sits on the road side, not on the
  far side of a curl.

### Villages, outposts and homesteads

- **13 villages and outposts, all within 1.4 km.** Highfold and Gallow Ring are
  rings. Scree Hold is a town. Redstair and Kiln Stair are multi-peak villages
  across 2 and 3 tops, joined by bridges. Tarn, Ashcombe, Wren, Cinderhook,
  Dunewatch and Brazier are ledges. The Remnant outposts Spur and Gorge move in
  from 2.2 and 5.6 km onto pads among the peaks.
- **Homesteads.** About 70% of the spare small and mid tops get one thing: a
  house, a shrine, a lookout, a well-house or a neon shack, with a footpath and
  no road.
- **Bridges.** Where two tops in one knot carry something and their feet run
  together, a speeder bridge joins them. Where the heights differ by more than
  25 m it is a ramp instead.
- **Teeth.** Nine bare spires, 140 to 200 m tall, stand between the centres, so
  the city looks out between giants.

### The look

Keep the dark red stone we have. Add a second look, **noir**, for the lower
levels and the rougher districts (the Foundry, the Market and the Crown's
Underways):

- metal panel cladding, as a finish of the metal shader we already compile
  (`cruiser_metal`);
- pipes, vents, cables, grilles and signs, as boxes from the building kit;
- neon strips along terrace edges and signs over doors, as cached glows from a
  short colour list in `content/look/` (pink, cyan, amber).

The old town and the upper Crown stay as they are.

### What stays and what goes

- **Stays:** the open dune half (natives, the party barge, the worm and the two
  dune outposts), the dark station over the port, the cruiser, the three race
  courses with their tunnels and the middle pockets round them, 5 to 6 km out
  (the race country), and the racers' camps.
- **Goes:** the north, west and east pockets and the red_tunnel_port, west and
  east ranges. The Heights replace them, and the Tunnel road takes over the port
  tunnel's job. The old road list goes too.
- **Moves:** every place and NPC keeps its folk, card and name, on a new peak
  (Sootwell and the Pilgrims' Rest become city centres).

## Phases

Each phase is one PR, and the game works after each one.

1. **Layout and plan.** This PR: the map, the section, `layout.json` and the
   tool that makes them.
2. **The mountain set.** Done: 14 mountains in the style we have (rugged,
   tiered), in `content/look/desert_landforms.json` under
   `mountain_sets.heights`. See "The mountain set" below.
   **The city pieces.** Done as a kit, not yet in the game: blocks, towers,
   footbridges, edge streets, the skyway deck and merge ramps, stone and noir.
   See "The city pieces" below. Phases 4, 5 and 7 place them.
3. **The Heights on the ground.** Done: see "In the game" below. The tool
   writes the peaks, the places, the two outposts and the valley roads into
   `content/core/heights/port_red.json` and `port_red.json`. The old pockets
   near the port go, the towns move onto named peaks, and three of the four
   centres stand in the game with the city on them (the Crown is phase 4).
4. **The Crown.** Done: see "The Crown" under "In the game". The port stays at
   y = 0 on an 80 m rock of its own and the valley floor drops round it, so no
   town coordinate moves. The city, 16 towers and a shanty stand on its shelves
   and at its foot, a lit road runs down from outside the port's gate to the
   valley floor, and the valley's roads leave from a road round its foot (the
   Underway). Still to come from the first plan for this phase: shelves as town
   floors with doors on two levels, and stairs and lifts between shelves.
5. **The skyway and merge ramps.** Done: see "The skyway" under "In the game".
   One level loop of deck 2.9 km long, 60 m over the valley floor, round the
   Crown and north between the Foundry and Lantern, on piers; three merge ramps
   that spiral down to the valley roads; and a slip from the port's road down
   onto the deck. A speeder rides all of it. Still to come from the first plan:
   the deck through the middle of a centre between its towers, ramps up to the
   shelf streets, and the loop out to the old town's far side.
6. **Valley roads and front ramps.** Done: see "Front ramps" under "In the
   game". The valley roads are the road kind the game has. Five places have a
   front ramp: switchbacks up the gate side of the rock, 10 m wide, to a bridge
   square into the gate, with the valley road running straight onto the bottom
   of it. Highfold's is its only way up (the curl is gone from the red world);
   the four hamlets keep their lift and get the ramp beside it. A speeder rides
   all five. Also in this PR: a sweep for surfaces that share a level and
   flash, and the rule against them (docs/RENDER_RULES.md, 7b). Still to come
   from the first plan: the slip roads to the ramps as their own pieces, and a
   front ramp on the two towns (they stand on the centres' rocks and keep the
   lift).
7. **Noir.** Done: see "Districts" under "In the game". The noir look was on
   the Foundry, Lantern Market and the Crown's lower shelves already, but the
   two districts looked the same. Each is now a **district**: noir with its
   own colours and its own pieces. Sootwell Foundry is the works (amber and
   furnace red, stacks, furnace mouths, pipe runs, pipe bridges). Lantern
   Market is the market (four neon colours, awnings, stalls, lantern strings
   and lines over the street, billboards, more footbridges). The Crown's
   lower shelves stay plain noir, and every noir block can have a wall vent.
   **The Crown's top.** Done: see "The Crown's top" under "In the game". The
   port keeps its wall, with eight more ways through it. Inside the wall stand
   only the fine houses (the ranch's casa and the tall blocks). The small
   homes moved outside: a quarter of 1,200 of them in tight rows round the
   wall, out to the rim, on one paving.
   **The Crown's bay.** Done: see "The Crown's bay" under "In the game". Two
   of the home port's Pit inside the wall, one each side of the main street,
   lined in metal, and T-88, who sells ships there. **The Crown's palace.** Done: see "The Crown's palace" under "In the
   game". The cantina at the head of the main street is gone. A casa palace
   you walk through stands there (a hall two floors high, a gallery, stairs,
   two roof terraces, balconies, a holo map of the city), squid cyborgs walk
   it, and the cantina stands beside it in the casa's stone with the home
   port's band. **City life.** Done for the Crown's top: see "City life on
   the Crown's top" under "In the game". People walk the streets of the
   quarter outside the wall, speeders of every model and paint are parked
   along them, and its squares hold seven little markets, two speeder
   sellers' lots and three tuners' benches. Still to come: the same on the
   other three centres, and speeders that drive the streets.
8. **Homesteads, multi-peak villages and bridges.** A homestead place kind (one
   piece from the settlement kit, 1 or 2 residents), villages over 2 or 3 tops,
   and top-to-top speeder bridges.
9. **Could have:** speeders moving on the skyway, crowds that follow the levels,
   and the city's signs naming the next exit.

## The mountain set

![line-up](mountains_lineup.jpg)

| | |
|---|---|
| ![spire](mountain_tooth_king.jpg) | ![giant](mountain_giant_crown.jpg) |
| ![gate](mountain_giant_gate.jpg) | ![mesa](mountain_mesa_village.jpg) |
| ![packed](mountains_packed.jpg) | ![skyline](mountains_skyline.jpg) |

| Size | Names | Height | Foot | For |
|---|---|---|---|---|
| spur | `spur_stack`, `spur_knob`, `spur_fang` | 27 to 52 m | 33 to 54 m | a homestead, or bare |
| mid | `mid_steps`, `mid_fin`, `mid_table` | 64 to 69 m | 72 to 87 m | a hamlet |
| giant | `giant_crown`, `giant_wall`, `giant_gate` | 120 to 131 m | 113 to 126 m | bare, or a village; the gate has a speeder tunnel |
| tooth | `tooth_needle`, `tooth_horn`, `tooth_king` | 174 to 230 m | 63 to 93 m | bare spires between the centres |
| mesa | `mesa_village` | 99 m | 117 m | a village: a flat top 58 m and more from the middle, a bench halfway up |
| terrace | `terrace_city`, `terrace_crown` | 100 m, 80 m | 256 m, 367 m | a city centre: a street every 20 m. The Crown's is wider, its top 181 m and more from the middle for the port |

Today's four mountains are 43 to 57 m tall with feet of 129 to 176 m.

- **New in the builder** (`rock_mountain.gd`), all off unless a version asks:
  cliff bands (a wide bench under a tall wall, so a tall peak is benches and
  cliffs and not even steps), rock arches, buttress and needle sizes to the
  peak's scale, and ramps to the first shelves only (above that it is a jetpack
  climb).
- **Any planet can use them, the home world too.** Name one where a version
  number goes: `[lat, lon, "giant_crown"]` in `planet_mountains`, or in a
  cluster's `versions`. The four numbered versions keep their numbers and their
  shapes.
- **Cost.** 5,300 to 21,100 triangles each drawn near (today's are 13,800 to
  21,100) and 1,700 to 5,600 far. The packed picture above draws every peak
  near with no far swap: 2.4 to 3.6 million triangles in 100 to 150 draws. On
  the ground the far swap and the build-by-sight rules bring that down. Phase 3
  measures it.

## In the game

![the foundry and its shanty](game_foundry_shanty.jpg)

| | |
|---|---|
| ![the foundry at dusk](game_foundry_shanty_dusk.jpg) | ![the Heights from above](game_heights_aerial.jpg) |
| ![the foundry](game_foundry.jpg) | ![the old town](game_old_town.jpg) |
| ![a shanty lane](game_shanty_lane.jpg) | ![the Pilgrim road](game_valley_road.jpg) |
| ![a street on the old town's second shelf](game_old_town_street.jpg) | |

Pictures from the real red world scene (`scenes/town_demo.gd` on `port_red`).

### The Crown

![the port's road down at dusk](game_crown_way_dusk.jpg)

| | |
|---|---|
| ![the Crown from the north](game_crown_aerial.jpg) | ![the road over Lantern's shanty](game_crown_viaduct.jpg) |
| ![the Underway](game_crown_underway.jpg) | ![the Underway at dusk](game_crown_underway_dusk.jpg) |
| ![the road down](game_crown_way.jpg) | ![the bridge from the port's gate](game_crown_bridge.jpg) |

- **The ground.** The port's floor is a plateau 218 m across at y = 0. Past
  its rim the ground falls 80.8 m in 6 m (inside the rock, so it is never
  seen) to a level valley floor that reaches 422 m out and eases into the
  ground round the neighbouring rocks over the next 110 m. The open ground of
  the whole district sits 66 m lower than before, so every rock near the Crown
  meets that floor (`PlanetSphere.set_crown`, numbers in the heights file's
  `crown` block). No town coordinate moved.
- **The rock** is `terrace_crown` with a `seat`: its top is held 0.8 m under
  the port's floor and its foot on the valley floor, so the port stands on it
  and the rock shows only from the rim down: three shelves at 20, 40 and 60 m,
  each at least 20 m wide.
- **The city on it.** Blocks on the three shelves and a row at the foot, stone
  above 41 m and noir under it, 16 towers on the shelves with tops 30 to 110 m
  over the port, and a shanty belt at the foot. The side toward the port's
  gate stays open.
- **The port's road down.** The lit road a mountain town has (`HillRamp`,
  Settlements' pieces), 12 m wide: a level bridge from outside the port's east
  gate out over the shelves, then a curl 650 m long down round the north-east
  of the rock at 1 in 8 to the valley floor due north. It stands on piers 27 m
  apart (none on a valley road), is a speeder's ground and solid from arrival,
  and its lamps are glows. Nothing of the city stands in it: blocks, towers
  and shacks keep out from under it where it is lower than their roofs, on
  the Crown and on Lantern, whose foot it passes 16 m from.
- **The Underway.** The Foundry's and Lantern's rocks stand 16 m from the
  Crown's foot, so the road round the Crown's north foot hugs the rock, inside
  the road down's piers. The valley's roads leave from junctions on it
  (`roads.junctions`, a new kind of road end), and the "port" end of a road is
  now the foot of the road down. Sootwell's lift turned to face its valley
  road. Three peaks that stood in the way are gone (177 left).
- **From the port's streets** the plateau hides the Crown's lower shelves and
  its shanty, so a wedge keeps what stands low as nodes of their own and they
  are not drawn while the eye is on the plateau (`hide_low`). The city's share
  of the port street's frame fell from 0.92 to 0.45 million triangles.
- **Cost, measured in the scene** with every wedge of all four centres built:
  2.1 to 7.6 million triangles and 2,000 to 7,000 draws a frame; the city's
  share is 0.34 to 2.2 million and 560 to 1,410 draws, shadows included. The
  port street itself is the heaviest view (7.6 million, of which the city is
  0.45).

### The Crown's top

![the Crown's top from the south](game_top_aerial.jpg)

| | |
|---|---|
| ![before: a bare plateau round the wall](game_top_before.jpg) | ![after: the quarter round the wall](game_top_after.jpg) |
| ![the street along the wall](game_top_wall_street.jpg) | ![an avenue to a new gate](game_top_avenue.jpg) |
| ![a doorway in the north wall](game_top_door.jpg) | ![the fine houses inside](game_top_inside.jpg) |

The top of the Crown was the walled port in the middle of a bare plateau. It
is now built over from the wall to the rim.

- **Inside the wall: the fine houses.** The red world's `town_kit` overrides
  the shared kit's huts: every hut look carries `"villa": "casa"`, so it is
  dressed as the ranch's casa (tile roof, plaster, `TownVilla`), on lots of
  12 m. With the tall blocks the port has, that is 78 casas and 51 blocks
  inside the wall. A look's `villa` is a new key of the town kit: one villa
  roof in a town of another style.
- **The wall keeps standing, with more ways through.** The kit's `wall` block
  takes a `gates` list: `{ side, at (0 to 1 along the side), width, kind }`,
  kind `gate` (a wide opening under a lintel), `door` (a doorway, lintel at
  `door_height`) or `gap` (open to the sky). The port has eight: three in the
  north wall, three in the south, two in the west, and the main gate in the
  east as before. Each cuts the side's wall box into pieces, adds a lintel
  box of kind `overhead` and a `gate_<side>_<n>` way point, and keeps the
  town's lots off a strip inside it, so a street runs in from each. A town
  with no `gates` builds the three plain walls it always did.
- **Outside the wall: the quarter.** The port's small homes, 1,200 of them
  (`HeightsCity.quarter`, numbers in `content/look/heights_city.json`
  `quarter`). Rows run round the wall, each a set distance from it: straight
  along a side, an arc round a corner. Rows stand back to back in pairs with
  a lane of 3 to 4 m between pairs and the doors on the lanes. A street 7 m
  wide runs along the wall, an avenue 7 m wide runs from every opening in the
  wall straight out to the rim, a walk runs along the rim, and the main gate's
  apron and the speeder seller's post stay clear. A home is the town's hut in
  a few boxes (flat roof behind a parapet, an upper storey at the back, a
  barrel roof, a round drum under a dome), four heights, the town's plaster
  and band colours, the town's door on a third of them. No towers on the top.
- **One paving, and it is the floor.** The quarter stands on one paved piece
  from the wall and the apron out to 2.2 m inside the rock's rim, level with
  the town's floor. The sand lies 12 cm under it, as it does under the town's
  own paving (`PlanetSphere.crown_under`, the crown block's `under_m`); before,
  the sand outside the wall rolled up to half a metre. What walks on the
  paving stands on the mesh itself (one shape); the ship's ground has it as
  162 boxes. The road down leaves from the paving.
- **Built like the rest of the city.** A wedge at a time, by sight; the far
  version is one box a home in the wedge's far meshes. Near, all six wedges
  are 333,000 triangles in 108 meshes (a mesh a material a wedge) and 1,900
  box colliders in bodies of 48; far, 14,500 triangles in 12 meshes. Only a
  home's body throws a shadow. Planning all 1,200 homes takes about 50 ms,
  spread over the wedges' steps.
- **Cost, measured in the scene.** Port views draw 1.5 to 2 million more
  triangles a frame with the quarter than without (the heaviest, looking at
  the south wall from inside: 9.7 to 11.6 million, shadows included). Timed
  with the quarter shown and then hidden in six views, a frame costs the same
  to within the noise (under 1 ms of 28).

### The Crown's bay

![the two pits from over the north wall](game_bay_aerial.jpg)

| | |
|---|---|
| ![in the north pit: your ship, T-88, the metal wall](game_bay_pit.jpg) | ![across the pit floor](game_bay_floor.jpg) |
| ![the ramp down from the main street](game_bay_ramp.jpg) | ![the tread plate round a rim](game_bay_rim.jpg) |

The port had seven ships parked on the paving beside the main street. Its
landing bay is now two of the home port's Pit.

- **Two pits, each the Pit's size.** 76 m across and 6 m deep, one north of
  the main street and one south of it, 14 m of street between their rims. The
  boxes are the home Pit's own (`content/core/towns/port_round.json`, its
  spaceport: floor, bowl, two ramps, four bays, crates), copied into the red
  world's `town_kit.pit`, plus one more ramp in each, up to the main street.
  `"landing_bay": "pits"` on the planet asks for them (`TownGen._pits`): the
  kit's pit north of the street, and its mirror south of it with ids ending
  `_b`. The north pit is the port's own: your ship's pad, the spare pad and
  where you wake. The other bays hold parked ships (six in all).
- **Lined in metal.** The kit's `pit.lining: "metal"`. A lined pit's wall is
  panelled metal with no sand drifted up it, and its floor, its ramps and the
  6 m of floor round its rim are the landing pads' tread plate, laid in 2 m
  plates (`TownDecor.material_for`, `_pit_plate_mat`). A pit with no lining
  is the plaster and paving it always was. The curb, the wall lights, the bay
  rings, the fuel pods and the loose clutter are the Pit's, dressed once a
  pit, with one light over each.
- **The ground is cut round them.** The town's one ground box becomes seven
  pieces that butt (`TownGen._cut_ground`), so nothing lies over a pit and no
  two floors share a plane. The lots keep off the pits, which take a fifth of
  the ground inside the wall: 47 casas and 32 tall blocks stand there now.
- **The rock is open under them.** The Crown's rock had a solid top 0.8 m
  under the port's floor. Its seat takes `open_top_m` (205 m): the top tier's
  top is a rim, open inside that radius, in the mesh, the collider and the
  ship's ground (`RockMountain._cap`, `height_at`, and no stand-in table for
  that tier). The sand hides the rim's inner edge and is dug out under each
  pit as under the home Pit's.
- **T-88.** The Crown's ship salesman, in the north pit where T-89 stands in
  the home Pit (`"salesman": { "npc": "t88" }` on the planet; his spot is the
  kit's `pit.markers`). `content/core/npcs/t88.json` is T-89's shop to the
  last number: the same ships and prices, buying back, the upgrades, the
  rebuild and the patch-up, the welder, the tutorial and the talk about the
  Remnant, run by the same code. His own: his name, his colours, his hello
  (`met_t88`), every word he says and his card (`t88_card.json`). His story
  is this planet's: he carried ore up this rock when it was one mining claim
  and a pad scraped flat on top, before there was a city, and before the
  families who owned the claims built the ring station over the port and
  moved up to it. The red world has no planet card to take lore from; his is
  written from this plan and the planet's own files.

### The Crown's palace

![the palace from over the forecourt](game_palace_face.jpg)

| | |
|---|---|
| ![the hall: the holo map, the stairs, the gallery](game_palace_hall.jpg) | ![the holo map of the city](game_palace_holo.jpg) |
| ![down the hall from the gallery](game_palace_gallery.jpg) | ![a roof terrace](game_palace_terrace.jpg) |
| ![the loggia](game_palace_loggia.jpg) | ![the great door](game_palace_door.jpg) |
| ![the cantina beside it](game_palace_cantina.jpg) | ![the band and the squid cyborgs](game_palace_band.jpg) |

![the Crown's west end from above: the cantina, the palace, the market](game_palace_aerial.jpg)

The Crown's cantina stood alone at the west end of the main street. A palace
stands there now, and the cantina is the next building north of it.

- **A palace you walk through.** 40 m deep and 60 m wide against the west
  wall, on the main street's line (`town_kit.palace` on the planet,
  `TownPalace.stamp`). Across the front, a loggia behind ten columns. Through
  the great door, a hall 20 m wide, 34 m long and 9.5 m high under a tile
  roof. Either side of the hall, a wing a floor high with two rooms, reached
  through arches from the hall, from the loggia and by a side door from the
  cantina's lane. At the back of the hall two flights of stairs climb to a
  gallery. From the gallery a door each side opens onto a roof terrace over
  a wing (33 m by 19 m, a pergola, a parapet all round). At the hall's
  front a balcony looks down inside, and through its door another runs the
  whole width of the front over the loggia, looking out on the forecourt.
- **It is town data, nothing else.** 75 boxes of the kinds the town has:
  walls, floors at 4.5 m, two ramps (the stairs: 12 m long, 21 degrees, the
  steepest the navmesh joins up at its cell and step sizes), overheads for
  the door heads and the arcade. So the validator checks it, every box is a
  collider, and the navmesh is baked over it like any building. Every edge
  with a drop has a rail or a parapet. The lots, the stalls and the street
  keep off it and off the 10 m forecourt before it.
- **The casa's parts.** `TownPalaceLook` draws each box at its own size in
  the casa's finishes (`TownVilla`: the hall in stone, the wings in stucco,
  tile floors, timber beams, the tile roof, quoins, copings, round windows,
  iron lanterns), with arch panels hung under every door head. 1,445 parts
  in 40 draws, 45,000 triangles, batched with the town's buildings. Eleven
  lights, no shadows, faded out by 67 m. No two finishes lie on one plane
  (the palace's own test measures every box part).
- **The holo map.** On a stone dais in the middle of the hall: the Heights
  for 1.5 km round the port at 1 to 550 (`CityHolo`). Every mountain in
  reach (166) in its tiers, the four centres with their towers in amber and
  their names over them, the skyway's loop, the Crown's wall and a pin that
  beats where you stand. It is read from the same files the world is built
  from (`content/core/heights/port_red.json` and the mountain set), so it is
  the city, not a drawing of one. 12,000 triangles in 7 draws on the game's
  holo shader, made when you come within 70 m and hidden when you leave.
- **The court.** Thirteen squid cyborgs (`squid_courtier`, the five suite
  casts): five walk loops through the hall, the wings and the loggia, two
  stand at the map, four stand upstairs (the gallery, the balconies, a
  terrace) and two walk the forecourt.
- **The cantina beside it.** 4 m north of the palace, its door on the
  forecourt's side with a 24 m yard before it. It is the cantina the port
  had, moved (`TownGen._cantina` takes where to stand), in the casa's stone
  and tile (`palace.style`; the town's own style stays the red rock). On
  its stage, the home port's band with their instruments
  (`cantina_band` on the planet) playing the home cantina's set
  (`"club": "dust_lounge"`). At its four tables, five squid cyborgs and four
  locals (`cantina_crowd`). The owner, the bar and the fixer are where they
  were in it.
- **What moved.** The two pits stand 18 m further east to make room, with
  everything in them. Inside the wall there are now 42 casas and 26 tall
  blocks.

### City life on the Crown's top

![a market on the wall street](game_life_market.jpg)

| | |
|---|---|
| ![the wall street](game_life_wall_street.jpg) | ![an avenue out from a gate](game_life_avenue.jpg) |
| ![a speeder seller's lot](game_life_lot.jpg) | ![a tuner's bench](game_life_bench.jpg) |
| ![a lane](game_life_lane.jpg) | ![the south wall street, a seller's lot ahead](game_life_south.jpg) |

The quarter outside the port's wall was 1,200 homes and nobody. It is lived
in now. All of it is data: the planet's `city_life` block, one entry a centre
(`content/core/planets/port_red.json`).

- **The streets are known, not drawn.** The quarter is rows of homes at set
  distances from the wall, so the same numbers say where its streets are
  (`src/systems/world/quarter_streets.gd`): the wall street, a lane after
  every pair of rows, an avenue out from every gate. 40 straight stretches,
  7.8 km of street. A test walks every metre of every stretch and finds no
  home on it.
- **People walking.** 259 slots along those streets, one every 18 m of the
  wall street and the avenues and every 36 m of a lane. A slot is one red
  local who strolls 35 to 80 m and back; a third of them turn up or down an
  avenue on the way. They are the planet's own people (`red_local_resident`,
  `_patron`, `_merchant`), on the one skeleton, run by one Townsfolk of their
  own, so hurt one and the street fights back. There is no navmesh up there:
  they walk straight between their points (NpcBody's free walk), a little off
  the street's middle line so two do not meet nose to nose.
- **Speeders on the streets.** 57 slots along the wall street (by the homes'
  doors, never across a gate or a square's front) and up the avenues (by a
  pair of rows' end walls, never across a lane's mouth). Each is a Sand-boxer,
  a hauler or a racer in one of its three paints, stock: nine looks in all.
  They are scenery: not rideable, not ticked.
- **Squares.** Twelve small squares stand where a pair of rows would, on
  every side of the wall, two of them three lanes out. Heights keeps the
  homes off them (1,136 homes now).
  - Seven **markets**: three or four of the town's stalls down the two sides
    of the square, a keeper behind each, two or three patrons with a bottle.
    Ten of the stalls trade (food, gear, clothes) through the port's own
    trade menu, like a mountain town's.
  - Two **speeder sellers' lots** (Sana Brask's by the main gate, Rhett
    Kolvane's under the south wall): the race crews' mechanic's stall with
    its lift pad, selling every model and fitting parts, three speeders out
    for show.
  - Three **tuners' benches** (Tibb Orlo, Merrow Dane, Yuna Vell): the same
    stall, parts only.
  Each has its own shop in `speeder_upgrades.json`, with its own words.
- **Built by distance, a thing a tick** (`quarter_life.gd`). A walker is
  built when you come within 85 m of its slot and let go past 125 m, at most
  18 at once; a speeder within 120 m, let go past 170 m, at most 12. Those
  distances are halved for a slot on another street than the one you stand
  in, where the homes hide it, so the people are spent where you can see
  them. Nobody is built within 25 m of you while the camera looks that way.
  A square is built once, when you first come within 170 m, a piece a tick;
  past 120 m its people sleep and are not drawn. The same slot is the same
  person with the same name every visit.
- **What it costs.** Measured in the rendered probe at 1280x720, the same
  seven views with city life and with it switched off: 1.0 to 3.3 million
  more triangles and 330 to 1,100 more draws a frame, and 1.5 to 4.2 ms more
  frame time (the wall street 30.5 to 34.0 ms, the market 28.4 to 32.2, the
  lane 31.9 to 36.1, a seller's lot 28.8 to 30.3). A person is 40 to 100
  thousand triangles a frame with their shadow and a parked speeder 20 to 70,
  which is why both have a cap (`max`). Arriving somewhere new, building
  adds 1 to 8 ms to the worst frame. Headless, the worst frame with the
  streets lived in is 5.4 ms. How full the streets are is three numbers
  (`every_m`, `share`, `max`).

### The Heights

- **The data.** `content/core/heights/port_red.json` is written by
  `tools/planets/red_heights_layout.py` (never by hand): 168 peaks by name,
  the four centres with their towers, where the seven places and two outposts
  stand, the roads and their junctions, and the skyway. The planet names it in a `heights` block.
  `DesertLandforms.load_for` adds the peaks to the planet's mountains, so they
  are drawn, solid and on the map the way every mountain is.
- **Sizes are real.** `tools/planets/heights_variants.gd` writes each mountain's
  true foot, height and top to `variants.json`; the layout packs by those.
- **Places.** The Pilgrims' Rest and Sootwell stand on the old town's and the
  foundry's rocks (100 m up, a lift each; the city is on the shelves below
  them). Highfold and Scree Hold are on 99 m mesas, the three other hamlets on
  69 m tables. Highfold and the four hamlets have a front ramp (see "Front
  ramps"). A place's rock turns its gate to its road (`face`).
- **Roads.** Twelve roads (four stretches of the Underway and eight valley
  roads off it), none through a tunnel. The three race courses
  and their tunnel ranges further out are untouched. The three road tunnels
  near the port are gone; the Tunnel road takes that over later.
- **The valley floor.** A peak flattens a pad of ground under itself. With
  feet a few metres apart the pads overlapped and the first one won, which
  left cliffs up to 15 m where two met. Packed peaks now stand on round, level
  pads that mix by weight where they meet (`PlanetSphere`: `soft`, `round`),
  so the floor between them is a slope. A rock that carries a town or a centre
  keeps a firm pad, flat in its own frame, wide enough for its lift, its road
  and the shanty. The home world's pads are unchanged.
- **The city** is `src/systems/world/heights.gd`. From arrival: every block,
  tower section and shack as a box in the ship's ground (6,300 of them), and
  each wedge's plain version. By sight (within 590 m of a wedge): its full
  version, then its shacks, then its colliders in bodies of 48, each a step of
  12 ms or less.
- **The shanty belt.** Round each centre's foot, 13 to 50 m out: about 1,100
  small shacks a centre in six rows, stacked up to five floors against the rock
  and one or two at the edge, each floor shoved off the one under it and often
  its own colour (painted plaster, scrap metal), sheet roofs, tanks, lit
  windows, a few neon signs in the noir centres. It keeps off the roads, the
  lift's side and the neighbouring rocks.
- **Towers.** 28 on the three outer centres, tops 70 to 260 m over the valley
  (the old town's stay low, the foundry's and Lantern's go high), and 16 on the
  Crown.
- **Cost, measured in the scene.** The whole red world draws 2.1 to 5.4 million
  triangles a frame in these pictures. The city's share is 0.23 to 1.4 million
  and 350 to 870 draws, shadows included; from the port it is 0.33 million.
- **Not yet:** stairs and lifts between shelves, people in the city streets
  and the shanty, the six new villages, homesteads.

### Districts

Phase 7. A centre's look is stone or noir; a noir centre can name a
**district**, and then it is noir with that district's numbers laid over it.

- **The data.** A centre in `content/core/heights/port_red.json` has
  `"district": "works"` or `"market"` (written by the layout tool). What a
  district is lives in the `districts` block of
  `content/look/heights_city.json`: its wall finishes, its neon list and the
  share and size of each of its pieces. `HeightsCity.look_of(style)` is noir
  with the district's keys over it, so a new district is a block of numbers.
- **The works (Sootwell Foundry).** Walls of plate and hull metal in soot
  browns; signs in amber, orange and furnace red, and fewer of them. On a
  block: a square stack on the roof with a lit band (three in ten blocks,
  12 to 30 m), a furnace mouth glowing at street level under a hood (a
  third), a duct along the roof (half), a wall vent (seven in ten), pipes
  and tanks on almost every roof. Along every shelf edge: two pipes on the
  rail. Between blocks where no footbridge crosses: a pipe bridge, three
  pipes in two hoops (66 a centre).
- **The market (Lantern Market).** Five wall finishes; signs in pink, cyan,
  yellow and green on nearly every block. On a block: a striped awning over
  the door side (three in four), a stall counter and crates under it, a
  string of lanterns along the front (seven in ten), a lit billboard on the
  taller ones. Over the street: lines of lanterns from the block to a pole
  at the rail, sagging in the middle (up to 24 m). Along the shelf edge: a
  stall every 7 m or so, a counter, a crate, a canopy and a lantern. Seven
  in ten more footbridges than plain noir (362 against 213 a centre).
- **Plain noir (the Crown under 41 m).** Unchanged but for the wall vents.
- **The shanty** follows its district: tanks and furnace-colour signs at the
  works, more signs in the market's colours at the market.
- **Built the way the city is.** Every piece is a box through the building
  kit, in the finishes and glows the city already uses: no new shader,
  texture, model or light, and a glow is a cached material from the
  district's list. From far a wedge keeps the pieces that read (stacks,
  furnace glows, billboards, pipe bridges as one box) and drops the rest.
  Stalls, awnings and lanterns are not solid.
- **Cost, a centre** (unit test, all six wedges near): plain noir 314,000
  triangles, the works 341,000 (+9%), the market 417,000 (+33%). Far: 34,700,
  37,300 and 38,300. The test holds the works under +25%, the market under
  +35% and both far versions under +15%.
- **Cost, in the scene** (13 views, the same views shot with both districts
  as plain noir): the city's share of a frame goes up 4 to 8% in the works
  (55,000 to 141,000 triangles, 9 to 31 draws) and 11 to 19% in the market
  (157,000 to 367,000 triangles, 91 to 159 draws). The whole frame is 2.9 to
  6.5 million triangles in these views with every wedge near.
- **No two faces on one plane.** The district test checks all three looks,
  near and far; the whole-world sweep stays at 0 pairs that show.

| | |
|---|---|
| ![the works at dusk](game_noir_works.jpg) | ![a works street](game_noir_works_street.jpg) |
| ![the market at dusk](game_noir_market.jpg) | ![a market street](game_noir_market_street.jpg) |
| ![lantern lines over a market lane](game_noir_market_lane.jpg) | ![a market shelf by day](game_noir_market_day.jpg) |

### The skyway

![on the skyway at dusk](game_skyway_deck_dusk.jpg)

| | |
|---|---|
| ![the loop from the north](game_skyway_aerial.jpg) | ![between the two teeth](game_skyway_teeth.jpg) |
| ![the West ramp at dusk](game_skyway_west_ramp_dusk.jpg) | ![a ramp's foot on the Wren road](game_skyway_ramp_foot.jpg) |
| ![the Market ramp at dusk](game_skyway_market_ramp_dusk.jpg) | ![where the port's road down slips on](game_skyway_slip.jpg) |
| ![the leg north](game_skyway_canyon.jpg) | ![the loop from the south](game_skyway_south.jpg) |

- **The route.** One closed loop, 2.93 km, in 244 pieces of 12 m: a ring 410 m
  from the port round the Crown's west, south and east (outside the port's
  road down, through the gap between the Crown and the Foundry and the one
  between the Crown and Lantern), an 80 m bend each side into a leg north
  between the Foundry and Lantern, and a turn in front of the old town. The
  tightest bend is 76 m. The first plan's loop ran through the middle of every
  centre; the rocks the game has stand 16 m apart with towers on every shelf,
  so the game's loop runs between them and round the Crown instead.
- **Level.** The deck is level as a speeder feels it: square to the ground's
  up the whole way round (the red world's up leans with the ball past 350 m
  from the port), so no piece climbs. It is 59 to 68 m over the ground under
  it and about 21 m under the port's floor.
- **The deck** is the road down's kind of pieces (`Settlements.way_up`,
  `way_parts`, `way_solids`): a 16 m slab with a kerb each side, a cyan glow
  strip on each kerb and a dash down the middle, on a pier about every 40 m
  (81 of them, 22 to 68 m tall, none on a valley road, none in a ramp, one on
  a centre's shelf where the deck passes over it). It is the ship's ground and
  solid from arrival; its meshes are one a material (5) and it has no lights.
- **Merge ramps** (three: the West ramp to the Wren road, the East ramp to the
  Kiln road, the Market ramp to the Highfold road). A 9 m lane runs beside the
  deck for 42 m with no kerb between them, then turns away into a spiral 38 m
  in radius, a little over two turns, down 64 to 67 m at about 1 in 9. The
  spiral stands on a square core with an arm under its lane every 33 m. From
  the point it reaches the ground a ramp lies on the ground with no kerbs and
  runs out 30 m along its valley road, so the road and the ramp are one
  surface there. Amber strips mark a ramp.
- **The slip.** The port's road down passes the deck's height beside it,
  north-east of the Crown. There the road's outer kerb and the deck's inner
  kerb are left out for 18 m and sloped pieces fill the 6 m between them, so
  traffic leaving the port turns onto the skyway halfway down.
- **Keeping clear.** Blocks, towers and shacks stay out from under the deck
  and the ramps where they would reach them, and off every pier and spiral.
  Three peaks that stood in the way are gone (174 left; 168 since the front
  ramps).
- **Checked by riding it.** `scenes/mountain_towns_trace.gd` drives a speeder
  up the West ramp from the Wren road, onto the deck, once round the whole
  loop and down the East ramp: 5.25 km in 253 s, never more than 1.0 m from
  the middle of its lane, no damage.
- **Build steps.** The city's steps tested every block and shack against every
  keep-out circle (450 on the Crown before the skyway, 656 with it), which
  made a few steps 80 to 180 ms. The circles are now looked up by cell
  (`City.keep_bins`); the steps are 10 to 25 ms headless (the very first still
  loads the building kit, about 90 ms, as it did), and the skyway's own are 2
  and 16 ms.
- **Cost, measured in the scene:** with every wedge of all four
  centres built, these views draw 2.2 to 5.3 million triangles and 1,800 to
  4,200 draws a frame; the skyway's share is 63,000 to 388,000 triangles,
  shadows included, in 5 meshes.
- **Not yet:** signs naming the exits, the deck through a centre's towers,
  ramps up to the shelf streets.

### Traffic on the skyway

![a speeder passing a hauler on the deck](game_traffic_pass.jpg)

![an overtake, from over the kerb](game_traffic_overtake.gif)

| | |
|---|---|
| ![one coming at you in the cruise lane](game_traffic_deck.jpg) | ![the deck from above](game_traffic_over.jpg) |
| ![the West ramp and the deck](game_traffic_ramp.jpg) | ![on the West ramp's spiral](game_traffic_spiral.jpg) |

The deck was built and empty. It carries traffic now: 50 speeders that
drive it for ever, all from one block (`skyway_traffic` on
`content/core/planets/port_red.json`).

- **Where they drive.** Four closed lines, so nothing ever arrives anywhere
  and stops. Two rings go round the whole deck, one each way (16 cars each).
  Two shuttles (9 cars each) go up one merge ramp, along the deck, down
  another, turn round at its foot and come back: West and East, West and
  Market. So every ramp has cars going up and down its spiral.
- **Keeping right.** Each half of the deck is two lanes: a cruise lane 5.4 m
  from the middle and a passing lane 2 m from it. A ramp is one lane each
  way, and what goes up keeps to the deck's side, so nothing coming off the
  deck crosses what is coming on.
- **How they drive** (`traffic_sim.gd`, pure numbers). Each car has its own
  pace (14 to 22 m/s, haulers slower, racers faster), slows for bends, the
  ramps (10 m/s) and the turn at a ramp's foot, and keeps a gap behind what
  is ahead. Coming onto the deck, or crossing its other half to reach a
  ramp, it waits for a gap; the one that has to cross waits in its own
  passing lane so the lane behind it keeps moving.
- **Passing.** Held up by something slower on plain deck, with the passing
  lane empty ahead and nothing faster coming up behind, a car pulls out,
  goes by and pulls back in. There is no passing within 150 m of a ramp.
  In 40 simulated minutes: 856 overtakes, no two cars ever overlapping, the
  longest wait for a gap 37 s, nobody stuck. The closest two got was 2.7 m,
  once, where one came on beside a slowing car (side by side in two lanes is
  3.4 m).
- **You on the road.** They brake for you and for a speeder you left in the
  lane, and on plain deck pull out round it. Shoot one to bits and its car
  is off the road for 90 s.
- **Speeders, not new models.** Each car is the planet's own Sand-boxer,
  hauler or racer in one of three paints, stock. They are carried along
  their line (`SpeederNode.carry`): no hover step, not rideable, nobody
  aboard to draw.
- **Built by distance** (`skyway_traffic.gd`). Far cars only move along
  their line, which costs nothing. Within 450 m of you they think (give way,
  pass); within 320 m a car gets its speeder, one built a tick, 14 at most,
  never within 60 m in front of the camera; past 380 m it is let go.
- **What it costs.** Measured in the rendered probe at 1280x720, seven views
  with traffic and with it switched off: 0.5 to 0.75 ms more a frame, 0.3 to
  0.6 million more triangles and 110 to 200 more draws, with 11 to 14
  speeders out. Headless, the worst frame with traffic round you is 4.3 ms
  and 5.8 ms while they are built.
- **How full it is.** A car about every 180 m each way, plus the shuttles.
  More than that and the ramps start to queue: at 66 cars the same test
  jammed. A fuller deck needs longer merge lanes, not bigger numbers.
- **Not yet:** traffic on the valley roads, the front ramps and the port's
  road down; riding or stealing one; drivers you can see.

### Front ramps

![Highfold's front ramp](game_front_highfold.jpg)

| | |
|---|---|
| ![Highfold's from the side](game_front_highfold_side.jpg) | ![where the valley road runs on](game_front_foot.jpg) |
| ![a landing, turning onto the next leg](game_front_landing.jpg) | ![down the stack from the top](game_front_turn.jpg) |
| ![the bridge into Highfold's gate](game_front_bridge.jpg) | ![Scree Ledge's, 12 legs](game_front_scree.jpg) |
| ![Tarn Ledge's, 8 legs beside its lift](game_front_tarn.jpg) | ![Tarn Ledge's bridge, the lift on the left](game_front_tarn_bridge.jpg) |

- **What it is.** Switchbacks up the gate side of a village's rock
  (`HillRamp.front`, numbers in the planet's `settlements.front`): a road 10 m
  wide between kerbs, legs of about 55 m climbing at 0.15, and at each end a
  level landing 30 m by 15 m where a speeder turns round onto the next leg.
  The top is a level run and a bridge square into the gate. The valley road
  runs straight onto a level landing at the bottom, with no kerb across it.
- **Where.** Highfold (99 m): 12 legs, to the left of its gate, and its only
  way up; the curl is gone from the red world. Scree Ledge (99 m): 12 legs.
  Tarn, Kiln and Wren Ledge (69 m): 8 legs each. The four hamlets keep the
  lift at the gate's line and the ramp stands to the right of it, its bridge
  landing 8.5 m off the lift's; nothing of the ramp reaches over the lift.
  The Pilgrims' Rest and Sootwell stand on the centres' rocks and keep the
  lift alone.
- **One slab a landing.** A hairpin is one level slab with a kerb round three
  sides and a short kerb in the gap between the two legs, not a fan of lapping
  pieces. The legs butt end to end. This came out of the flashing sweep below.
- **What holds it up.** A column in the gap between the lanes every 20 m with
  a beam under each leg, two arms under every landing, posts under the bridge.
  Six peaks that stood in the five stacks are gone (168 left).
- **In the game** it is the road down's kind of pieces (`Settlements.way_up`,
  `way_boxes`, `way_parts`, `way_solids`): the ship's ground from arrival,
  solid by sight in bodies of 48 shapes, drawn as one mesh a material, lamps
  that glow and cast no light.
- **Checked by riding it.** `scenes/mountain_towns_trace.gd` drives a speeder
  from the valley road up each of the five to its gate: 82 s up the 8 legs and 115 to 119 s up the 12, never more than
  1.5 m from the middle on a leg (4.7 m in a landing, where it cuts the turn),
  14 m/s at most, no damage, never stuck.
- **Cost, measured in the scene:** in these views the red world draws 1.0 to
  3.6 million triangles and 125 to 2,900 draws a frame; the way up's share is
  15,000 to 58,000 triangles in 13 to 40 draws, shadows included.
- **Not yet:** a front ramp on the two towns, traffic, signs at the foot.

### Surfaces on one level (RENDER_RULES 7b)

Two faces that lie on exactly one plane and overlap flash as the camera moves.
`tests/same_level.gd` finds every such pair among a thing's boxes, and
`TRACE_SAME_LEVEL=1` on `scenes/mountain_towns_trace.gd` runs it over
everything the red world builds from the building kit.

- **The roads.** The front ramps had 760 to 1,144 such pairs each (hairpin
  pieces fanned over each other, legs lapping at their ends) and the skyway
  1,151 (deck pieces lapping at every bend). Now none on the five ramps, the
  port's road down and the skyway: landings are one slab, pieces butt, and
  where the skyway's deck must lap round a bend every other piece lies 4 cm
  lower and 4 cm narrower. `tests/test_same_level.gut.gd` holds it there.
- **On a rock.** A deck lying on a rock's top (a ramp's bridge, a lift's deck)
  was level with the rock. It now stands 4 cm over it (`Settlements.PROUD`).
- **The city.** A shack's door lay in the plane of the window pane behind it,
  and a footbridge's ends in the plane of the roofs it lands on. The door is
  now deeper and prouder than a pane and a footbridge lies 3 cm over its roofs.
- **What shows.** The kit's finishes are painted by where a point is, so two
  faces of one finish on one plane look the same and do not flash; two
  different finishes do, unless something lies over them (a shack storey's
  top is under its own roof sheet, so two shacks' tops never show). Over the
  whole red world the sweep counted 1,429 pairs that could show. It now counts
  none (of 14,388 pairs on one plane, the rest being one finish, covered or
  undersides).
- **The last of them.** A far shack has no roof sheet, so each of the four far
  colours stands 4 cm taller than the last and two colours that lap never
  share a top. A town's paving stops 2 cm inside its floor's edge, where the
  outer wall's face stands. A footbridge's end posts stand 0.6 m in from its
  ends, clear of the walls the ends run into.
- **Solid is not drawn.** Pieces that butt leave a seam a ray or a ground
  lookup can fall through, so a road's solid shapes and its boxes in the
  ship's ground lap 3 cm over each joint (`Settlements.SEAM`).

### Paint (issues #1097, #1098)

Before on the left, after on the right.

![the Crown's top](game_paint_top.jpg)

![the wall street](game_paint_wall_street.jpg)

![an avenue](game_paint_avenue.jpg)

![a market street](game_paint_market_street.jpg)

![a works street](game_paint_works_street.jpg)

![the old town](game_paint_old_street.jpg)

![the Crown's stone shelves](game_paint_crown_stone.jpg)

![the skyway deck](game_paint_deck.jpg)

The city was the right shapes in one colour. Three things made it so, and none
was the list of colours:

- **The town's style washed every plaster.** The port's `red_rock` style pulls
  a plaster 82% of the way to red rock, so three beiges came out as one orange.
- **Every wall was all dirt.** The plaster darkens toward the ground it is
  told about, and the city told every building the port's floor. A block on a
  shelf 40 m under that was dirt colour from foot to roof.
- **The ship's panels ignore their colour.** The hull, wall, deck and trim
  finishes take their colour from the ship's own four tones, so the noir
  walls' colours in the data did nothing.

Now every floor and wall is a line in `content/look/heights_city.json`, read
by `HeightsCity.surface`: `[kind, colour, size]`, a kind being `plaster` (the
town's, washed), `paint` (the colour as written), `stone` (dressed blocks and
mortar), `flags` and `slabs` (stone floors), `paving`, `wood`, `enamel`, or any
of the station's finishes by name. One material a surface a centre, shared.

- **Floors** (`floors`): the lanes are small dark flags, the wall street wide
  pale ones, the avenues a third, the squares brick pavers; each district's
  shelf street is its own (tread plate in the works, teal tile in the market,
  flags on the stone shelves); roof plazas, footbridges, the road down. The
  street surfaces are thin slabs laid 2 to 5 cm over the terrace's paving
  (`HeightsCity.street_paint`), in the wedge's own meshes.
- **The skyway** is a dark deck plate between lighter kerbs, the ramps a
  second, browner tone, the piers panelled plate, and a dashed lane line each
  way between the cruise and the passing lane.
- **Homes** (`quarter.walls`): twelve walls (eight paints: lime white,
  ochre, terracotta, rose, grey-teal, sand, deep red, blue-grey; two in the
  town's plaster; two in stone blocks), the painted ones with a band at the
  foot or under the roof. A street takes five of the twelve
  (`per_street`) and the next street starts two along (`street_step`), so next
  door is a little different and three streets on is another neighbourhood.
  Doors and visors come in five paints (`quarter.doors`).
- **Walls meet their ground.** A home is told its own floor, in its rock's
  frame, so the dirt rises from its own paving on a tilted rock too. A shelf
  block has no ground told and no dirt.
- **Blocks in three parts:** a ground floor (`base`), the wall, a roof slab
  (`roof`), and the first ledge in the district's own metal (`accent`: brass
  in the market, hazard stripes in the works). Each district's wall list is
  ten. Stone blocks stand on a dressed-stone ground floor.
- **Far is near.** A far home or block takes the material its near one does.
- **Cost, measured** at 1280x720 in thirteen views, before and after: 8 to 24%
  more draws a frame (the wall street 6,387 to 6,966, the works street 1,596
  to 1,985), triangles within 2%, the frame's time unchanged (38.2 to 38.0 ms
  on the wall street, 29.9 to 30.0 on the works street). That is over the
  issues' 5 and 10%: each new colour in sight is a mesh a wedge, drawn again
  for each shadow split. Flat things (street slabs, roof slabs, ledges) cast
  no shadow. 119 materials for the whole city, held under 150 by
  `tests/test_heights_paint.gut.gd`.
- **Not yet:** the port's wall as masonry (the city plan, #1111, takes that
  wall down), hazard stripes on the merge lanes, dusk pictures.

### The city plan (issue #1111)

The places were the old walled towns set down on the city. The plan takes the
walls down and runs the city through them. First part, built:

- **No wall on the Crown.** `town_kit.wall.open` in `port_red.json`: TownGen
  skips the wall's boxes and the gates' lintels and keeps the floor, the
  apron and every way point (`gate`, `gate_*`, `desert_exit`), so the
  garrison, the quarter's avenues and the speeder post stand where they did.
- **A barracks compound** (`town_kit.barracks`): the hall, a second block
  across a drill yard, a watchtower on each corner with a trooper on top, six
  troopers drilling. A twin tower across the street at the gate
  (`gate_towers`). About twenty troopers (`counts.guards`).
- **The palace on display.** Two towers of its own at its front corners
  (`palace.towers`); nothing taller than 5 m stands between the gate's way
  point and its face (`tests/test_city_plan`).
- **A city centre's houses.** Tower houses on both sides of the main street
  (`towers_both_sides`), a taller tower in the list, lots 10 m apart.
- **Blocks round the port.** The quarter's first four rows are city blocks in
  the stone look, four to six storeys by the wall street and two or three
  behind (`quarter.tall_rows` in `heights_city.json`); a block is one
  collider and wears one of four walls (`tall_walls`), so the far quarter is
  a mesh a wall a wedge still.
- **No wall on the towns.** `settlements.open`: Sootwell and the Pilgrims'
  Rest lose their three walls, Highfold its ring.
- **People walk.** A ring's or a ledge's resident walks from their door to
  the fire, the square or the gate and back (`SettlementGen._walks`), as a
  town's stroll round their houses.
- **Rails and shacks.** A shelf's rail leaves a gap where a road's deck meets
  it and by a place's lift (`rail.gate_half_m`, `HeightsCity.rail_open`). A
  shack stands on the ground under its lowest corner and is left out where
  the ground falls more than `shanty.seat_m` across it; a foot-row block's
  base goes down to its ground.

![the Crown's port: before, and with no wall](plan_crown_no_wall.jpg)

Second part, built:

- **The towns' tops are neighbourhoods.** Sootwell's and the Pilgrims' Rest's
  centres have a `quarter` (`Heights.quarter_on_top`): the Crown's rows of
  homes, streets and paving round the town out to the rim, level with the
  town's floor; the lift's bridge starts at the rim (`paved_top`). Walkers and
  parked speeders in the town's folk (`city_life.foundry`, `city_life.old_town`).
- **Landing fields.** A square of kind `landing` (`city_life.*.squares`): pads
  along a field two rows deep, open, one ship parked (scenery, not a berth).
- **Outposts in villages.** Spur and Gorge stand on Scree Ledge's and
  Highfold's tops as "Outpost Scree Ledge" and "Outpost Highfold": one pin on
  the map, an outpost building and one refinery on a 17 m yard, no ship. A
  landmark's `top_of` names the place; its yard is a `near_only` terrain pad.
  They are off the heist and bounty lists (waves and speeders need open ground).
- **Villages dressed.** The heights file's `villages`: five village rocks wear
  blocks on their shelves and a shanty at their foot; Highfold's and Scree
  Ledge's tops have rows of homes round the village (`yards` keeps the outpost
  clear) with their folk walking.
- **The Crown's forecourt.** The gate's apron is paved (`quarter.pave_apron`,
  `floors.forecourt`) so the gate's street runs on into the quarter's; the
  palace's towers are 42 m.

| | |
|---|---|
| ![the Crown's forecourt](plan_crown_forecourt.jpg) | ![the gate's view](plan_crown_gate.jpg) |
| ![Sootwell's top](plan_sootwell_top.jpg) | ![the Pilgrims' Rest's top](plan_pilgrims_top.jpg) |
| ![Highfold](plan_highfold.jpg) | ![Scree Ledge](plan_scree.jpg) |

Left in each: before; right: now.

Not done: the barracks view measured slower on some runs (noisy here; the
physics tick with ~90 people awake is the likely cost), and the three small
ledges have no room for homes on top.

## The city pieces

![lantern at dusk](city_lantern_dusk.jpg)

| | |
|---|---|
| ![crown at dusk](city_crown_dusk.jpg) | ![crown, golden hour](city_crown_golden.jpg) |
| ![noir street](city_street_noir.jpg) | ![stone street](city_street_stone.jpg) |
| ![on the skyway](city_skyway_deck.jpg) | ![merge ramps](city_merge_ramp.jpg) |
| ![lantern, golden hour](city_lantern_golden.jpg) | |

`src/systems/world/heights_city.gd` builds them, every number in
`content/look/heights_city.json`. Every piece is boxes from the town building
kit (`town_buildings.gd`), merged to one mesh a material. No new model, shader
or texture.

- **Blocks** back onto the wall above their shelf, in a ring round every shelf
  and round the foot. Heights step by storey; a block one level tall has a
  paved roof plaza level with the next street up, so a roof is a street.
- **Footbridges** join neighbours at the lower roof, some with a second one two
  storeys down.
- **The edge street:** paving and a rail round every shelf. A wide shelf has a
  second, lower row facing it, with an alley behind.
- **Towers:** five profiles by turn (setbacks, a crown that overhangs, a taper,
  a twin with a bridge, a wide foot), lit window bays between ledge bands, a
  mast and a beacon. 30 to 150 m.
- **The skyway** is a 16 m deck at 60 m on piers, a glow strip on each kerb and
  lane dashes. **Merge ramps** leave level beside it, then spiral down to their
  street. Where the deck is inside rock it is left out (the game's skyway
  never is: it runs between the rocks).
- **Two looks.** Stone: the town's plaster and warm lamps. Noir: the cruiser's
  metal panel finishes, neon blade signs and strips in three colours, pipes and
  roof tanks. A centre can be stone above a level and noir below it (the Crown).
  A noir centre can be a district, the works or the market, with its own
  colours and pieces (see "Districts").
- **Cost.** A centre is built as six wedges, each with a full version and a
  plain one that stands in past 400 m (the same shapes, a lit strip a storey).
  Full: 283,000 to 498,000 triangles a centre. Plain: 31,000 to 80,000. In the
  pictures the city adds 0.4 to 1.8 million triangles and 300 to 750 draws a
  frame, shadows included. All four centres build in 0.7 s; in the game that is
  staged by sight (phase 4).
- **Not yet:** lifts and stairs between levels, doors that open, signs with
  words, people. (In the game and solid since phase 3.)

## Render budget (docs/RENDER_RULES.md)

The Heights put far more on screen than the red world does now, so every phase
measures draws and primitives in a probe from the Crown's streets, the skyway
and a village. GPU ms is noisy here, so it is not the measure.

- **Peaks:** about 200 peaks share about 12 meshes, with the far swap we have
  and colliders near only.
- **City centres:** built and peopled by sight, as the settlements are now. Far
  away, each centre is one merged mesh per material plus a window-glow MultiMesh.
- **Towers:** boxes before models. Lit windows are one glow material.
- **Skyway:** merged per stretch. Lamps and neon are glow, never real lights.
- **Homesteads:** merged per patch of ground, and not drawn far away.

## What can not change

Nothing here needs it. There is still one scene, the ball is still walkable all
the way round, and the town data format is still boxes, markers, routes and
zones, with heights where the dome kit already uses them. Looks go through
`LookMaterials`, names live in `content/core/`, there are no new shaders,
autoloads or plugins, and every name is our own.

## Open questions

1. Port at L4 (80 m) and skyway at L3 (60 m): are those heights right, or should
   the city be taller still?
2. Is it right to keep the race country 5 to 6 km out, with the Tunnel road
   leading to it?
3. Is Sootwell becoming the Foundry, and the Pilgrims' Rest staying the stone
   old town, the right split for the noir look?
4. Do the new village names (Ashcombe, Redstair, Gallow Ring, Cinderhook,
   Dunewatch, Brazier) work?
