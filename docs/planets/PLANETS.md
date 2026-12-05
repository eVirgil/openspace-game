# Planets (issue #45)

A planet is **one small JSON file**. The planet generator turns it into a town of
the size you ask for, a world of the type you ask for, in the style you ask for,
hanging in another planet's sky so you can fly there. No new code.

## Make a new planet (the whole job)

1. Write `content/core/planets/<id>.json`:

   ```json
   {
     "id": "frost_reach",
     "name": "Frost Reach",
     "type": "snow",
     "town_size": 18,
     "style": "pale blue glossy ceramic with gold trim",
     "near": "port_desert",
     "at": [-12000, 6000, 4000]
   }
   ```

2. Add `"frost_reach"` to `"planets"` in `content/core/manifest.json`.
3. Run `./scripts/ci.sh`. `tests/test_planets.gut.gd` builds every planet in the
   manifest and validates its town.

That is it. Take off from the port, climb into space, and Frost Reach is in the sky
where `at` puts it. Fly into it to land there.

### The fields

| Field | What it does |
|---|---|
| `id` | Lower case, underscores. Also the key its name is saved under. |
| `name` | The planet's name. Leave it `""` and the name generator makes one (unique in the game). |
| `type` | `sand`, `snow`, `red_desert` (biome planets: the town sits on dunes); `water`, `lava`, `gas` (element planets), `asteroid` (a station on a rock ball) and `lava_moon` (the same station on a ball of lava rock, issue #272). Element towns float on a platform; an asteroid or lava moon town sits on top of its rock, under a glass dome. |
| `town_size` | 1 to 100. 50 is the port's scale, 100 is 5x its area, and 1 is just a cantina (with its stage), one Remnant guard at its door, a merchant in front of the cantina, three locals walking the street, and a landing bay. |
| `style` | How the town looks: `desert` (the port's own), `metallic`, `snowy`, `pastel`, or plain words like `red matte metal`. See below. Default: the type's own. |
| `seed` | Optional. A different number lays the same size of town out differently. |
| `near` / `at` | The planet it orbits, and where, in metres from that planet's port: `[east, up, south]`. `near` may be `sun` (issue #576): `at` is then from the sun's centre (the home planet's own `near: sun` and `at` place the sun). The return trip is automatic. `home_at` overrides where `near` appears from here. |
| `town_name` | Optional. The town's name; otherwise generated. |
| `cantina_owner` | Optional. `{ "card": "npcs/<file>.json", "look": "<archetype>" }`: who runs the cantina (their AI card) and how they look. With no `card`, a generated planet gets its own Oda (see below). The port's is Oda Vell. |
| `encounter` | Optional. The space fight when you climb out of this planet's atmosphere (`"orbital_skirmish"`), or `""` for a quiet sky. Default: the landing pad's. |
| `features` | The port only: `training_range`, `speeders`, `landforms`, `pickups`. |
| `town` / `world` | The port only: use a hand-built town and world instead of generated ones. |
| `system` | Optional (issue #874). The star system it is in (`types.json` `space.systems`). Default: the system of the sun or planet it is `near`, so a moon needs none. Another system never hangs in this one's sky. |
| `sphere_radius` | Optional (issue #874), a `terrain` type only: the generated dune world is a whole ball of this many metres, like the home world's own world file. |
| `town_layout` | With `town`: the saved layout the town is built to (`content/core/towns/<id>.json`, issue #237), e.g. `port_square` (size 50). The town keeps its id (`port_town`) whatever layout it has; `town_size` should match the layout's `size`. F11 > World > Town builds the home town to another layout for the rest of the run. |

## Star systems and the warp drive (issue #874)

Planets belong to star systems (`types.json` `space.systems`): each has its own
sun (a name planets can be `near`, placed at `sun_at` in its own frame), its main
planet (`main`: where a warp drops you, and whose ball frames open space's sky),
a `label` and a star colour for the picker. Systems never share a scene: open
space is the current system's (`PlanetGen.current_system`: the planet you are on,
or in open space `WorldState.system`, saved), and only its planets hang there.

The warp drive is T-89's 10,000 cr upgrade (`t89.json` `"warp"`, an `unlock`
upgrade: `ShipUpgrades.unlocked`). In open space only, seated and flying, hold
`K` (`flight_warp`) for `space.warp.hold_s` and pick a system; the warp runs on
its own for at least `min_s` while the next system's main planet is built (the
flames lengthen, the sky's stars rush out from dead ahead and the field of view
kicks: nothing new is drawn), then you are in that system's open space, outside
its main planet's bubble by `arrive_m` on its sunward side, nose on it
(`WarpDrive.arrival`). A save made out there loads at that main planet. A third
system is planet files with `"system"` (or a `near` on its sun) and a line in
`space.systems`.

## The red desert world (issue #875)

The red world is being rebuilt as the Red Heights, a mountain city round the
port. The layout and the plan are in
[`red_heights/PLAN.md`](red_heights/PLAN.md). Until it lands, this section
describes the world as it is.

`port_red.json` is the red system's main world, and the planet to copy for a
world built from the home world's parts with its own changes laid over them:

- `town_kit`: keys laid over `town_kit.json` for this planet's town only (more
  towers with `tower_share`, taller ones in `towers`).
- `locals`: `{ "local_resident": "red_local_resident", ... }` swaps the town's
  people for other soldier profiles (`red_local_*`: the `red_local` look).
- `landforms`: keys laid over `content/look/desert_landforms.json`
  (`DesertLandforms.load_for`). `planet_mountains: []` clears the home world's
  mountains; `mountain_clusters` packs `count` peaks within `spread_deg` of each
  `[lat, lon]` middle, `gap_m` of open ground between two feet (a speeder's
  valley); `course_mountains` entries with `path_ll` are tunnel ranges along a
  `[lat, lon]` line, three variant-3 peaks 140 m apart so their roofs meet.
  Cluster peaks keep off the tunnel lines.
- Outposts are a `territory.json` front (`"red"`) with `remnant_outpost_red_*`
  location files and a landmark each in `world.landmarks` (a level pad).

`scenes/red_world_trace.gd` and `tests/test_red_world.gut.gd` check it.


### Its ring station and cruiser (issue #876)

A ring station hangs 1000 m over the port city, 450 m east of the town's middle so
a ship climbing out of the pit passes beside it (`dark_station` landmark,
`content/core/stations/dark_station.json`): the home ring station built again in
darker metal with its own room colours (`docs/station/STATION_FILL.md`). It is
under the cloud deck, so you see it from the street and fly up to it in the air;
over solid ground a fall out of its bay lands you. Its Remnant deck and top floor
are one Territory place, `station_dark_station`, on no front: kill them all and the
locals have it for good. A Remnant star cruiser (`red_cruiser`,
`content/core/cruiser/red_cruiser.json`) holds 3000 m up, 2.6 km west, in view as
you arrive on the warp; flying for it brings its escort instead of the planet's
skirmish, and killing its general sets only `red_cruiser_taken` and pays its own
reward.

### Its mountain towns (issue #877)

Seven places stand on flat-topped peaks of their own in the mountain country
(`settlements` in `port_red.json`). Each place is one entry: `kind`, `lat`/`lon`,
`palette` and `folk`, and a `butte` for its peak's size.

- **`town`** is the town generator with no landing bay (`bay: "none"`), the place's
  `kit` laid over the shared one: the Pilgrims' Rest (a lift, the storyteller of #878) and
  Sootwell (the mining town: a big cantina with a dancer, a lit road up).
- **`ring`** is a few ranch houses round a yard inside one round wall: Highfold.
- **`ledge`** is a hamlet on a low shelf: a shrine, a watch tower, a stall and a
  few homes. Tarn, Scree, Kiln and Wren Ledge.
- **The way up** is `lift: true` (a glass tube from the sand to a bridge onto the
  town's apron; the station elevator's car, `settlements.lift`) or `ramp: true` (a
  lit road that curls once round the peak at a speeder's grade,
  `settlements.ramp`). Ledges are low enough to land on.
- **The people** are the place's own folk (`pilgrim_*`, `highfold_*`, `soot_*`
  soldiers and archetypes in `content/look/characters.json`), walking their own
  strolls; `trade` picks each kind's stall keeper, and every cantina has its
  barkeep.
- **Looks** are in `content/look/settlements.json`: the palettes (walls, roofs,
  paving, cloth, fire), the glass, the lift and the lamps.

A place builds when its peak comes in sight and its folk sleep past `wake_m`; each
has its pin on the map (`GlobeMap.settlement_pins`). `scenes/mountain_towns_trace.gd`,
`tests/test_mountain_towns_trace.gut.gd` and `tests/test_mountain_towns.gut.gd`
check it.

### Its roads and races (issue #882)

Seven lit roads join every town to the port (`roads` in `port_red.json`). A road
is `{ id, from, to, via }`: `from` and `to` are `"port"` or a place id, and `via`
is `"tunnel:<id>"` (a `course_mountains` range: the road runs its whole centre
line, carried `lead_m` past both portals) or `[lat, lon]` corners. Between those
the road runs straight along the ground.

- **Where it meets a town:** the place's way in (the lift door, the foot of the
  road up, a ledge's foot), with `approach_m` of straight road in front of it. At
  the port it starts `port_out_m` past the town's walls, pointing at its far end.
- **The three ranges in the way** (`red_tunnel_port`, `_west`, `_east`) carry the
  roads through them, as the home world's speeder tunnels do.
- **Nothing on it:** a road's clear circles keep the small rocks off it (never a
  peak), the mountain clusters keep `peak_keep_m` off its legs, and the landforms
  keep a town's reach `approach_m` wider.
- **The look** is in `content/look/roads.json`: a packed-dirt strip a little over
  the sand (it changes no ground), and a lamp every `lamp_m`, sides taking turns,
  none inside a tunnel. The lamps are two MultiMeshes a road, posts and glowing
  heads with one shared glow and no real light, each drawn out to its own range.

Three race crews have their camps near the outer edges of the mountain country,
each by its own course (`content/core/racing/courses/{scorch_loop,ember_run,
dust_mile}.json`, gates placed by `ll`), and each course runs one of the three
other tunnels. They are a ladder of their own: Scorch races anyone, then Ember,
then Dust. A camp is a `location` landmark dressed like the home world's racers'
outpost. `scenes/roads_races_trace.gd`, `tests/test_roads_races_trace.gut.gd` and
`tests/test_roads.gut.gd` check it.

### Its folklore and its worm (issue #878)

The red world is haunted. Its beast is Dool'rey Kah, a worm (the `beast` block in
`port_red.json`), and every town tells its own tales of it.

- **The worm** is the beast with `kind: "worm"`: the beetle's segments and eyes
  with no legs, mandibles or antennae, about twice the segments (28), each a ball
  with a band, a round head and a maw of turning cone teeth in two rings
  (`maw.rings`, lip knobs round them). `undulate` rolls its body in and out of the
  sand, and it rears its head when it chases (`rear_chase`). Touching it kills,
  shooting it makes it follow, as with the beetle. It lives on the open dunes
  (`home`, past 90 degrees of longitude from the mountain country, its `leash_m`
  well clear of every town and road).
- **What people say** is the block's `what`, `lore` and `lore_slain` (every AI
  character is briefed with them, `PlanetBeast.brief`) and `locals_say`, keyed by
  each place's `folk`: the pilgrims, Sootwell's miners, Highfold's ranchers and
  the port each mutter their own ghosts and curses (`PlanetBeast.lore`).
- **The storyteller**, Grandfather Ossel, sits in the far corner of the Pilgrims'
  Rest cantina, clear of the bar's trade reach (the place's `storyteller` block:
  a soldier, a card and a reach). He is an AI character on the town's talk host,
  `content/core/npcs/storyteller_card.json`, and with AI characters off his card's
  `lore_topics` (the worm, ghosts, curses) are his menu and his answers.

`scenes/folklore_trace.gd` and `tests/test_folklore_trace.gut.gd` check it.

## The tide world: a round sea (issue #879)

`port_tide.json` is the red system's second world, a sea all the way round with no
land. Copy it for any water world you can ride.

- **The type is `water_ball`:** the water type made a real ball (`ground: "ball"`,
  `deck: true`, `surface.kind: "water"`). `PlanetTerrain.for_planet` gives it an
  `OceanSphere` (`src/systems/planets/ocean_sphere.gd`): the deck sits on the
  ball's radius and the still sea lies `depth` (2.5 m) under it all the way round.
  It is drawn by `sea.gdshader` (rollers, chop, crest foam, foam where the water
  laps a pad).
- **The sea holds things up.** The terrain collider is the still sea, so a ship
  can set down on it. A speeder's hover model rides it through `height_above`,
  with the swell (`swell_m`, `swell_s`) lifting and settling it on open water.
  Nothing built on it moves with the swell.
- **On foot it drowns you.** `PlatformWorld` checks `OceanSphere.in_sea` (open
  water, within `drown_m` of the surface) instead of the platform's fall height,
  so it works anywhere on the ball. You fade out with the type's `fall_text` and
  wake by the landing bay.
- **The town** is a generated deck town in the `villa` style (the ranch's
  Lydian Casa: casa stone or cream stucco, quoins, terracotta barrel-tile gable
  roofs, round windows; `src/systems/world/town_villa.gd`, the numbers in
  `content/look/town_styles.json` "roofs") with a `town_kit` of stepped huts and
  tall blocks packed close. It has
  no glass wall (`enclosure_height` 0).
- **The speeder pad** (`speeder_pad`): a pontoon out front of the gate at the
  deck's level, `length` by `width` metres, its ramp down to the sea all round
  (`PlanetGen.add_speeder_pad`, `PlanetTerrain.speeder_pad_site`). Five
  `speeder_spot` markers on it are where your own speeders wait, and with
  `loaner` the town's own speeder waits further out, free to ride.
- **The outposts:** five Remnant outposts (`remnant_outpost_tide_*`) stand on
  pontoons 1.5 m out of the sea, 1.2 to 4.2 km out. Any `location` landmark on a
  sea ball gets one (`PlanetTerrain.outpost_flat_sites`). They are the Territory
  front `tide` in `content/core/story/territory.json`.
- **The trip:** 30 to 50 seconds from the red world in the courier
  (`space.trips.bands`).

`scenes/sea_trace.gd` and `tests/test_sea_trace.gut.gd` check it: a speeder
crosses a kilometre of sea to the nearest outpost and back, and a person in the
water drowns and wakes at the bay.

## The asteroid field: rocks with no ground (issue #880)

`scatter_field.json` is the red system's third place, a field of rocks round a
dock town, with no ground and open space's dark sky. Copy it for any field, belt
or debris cloud you walk and fly through.

- **The type is `field`:** `ground: "ball"`, `deck: true`, `surface.kind:
  "field"`. `PlanetTerrain.for_planet` gives it a `FieldSphere`
  (`src/systems/planets/field_sphere.gd`): the gas ball's shape with nothing
  drawn and nothing deadly, its surface far below and out of play
  (`PlanetTerrain.no_mesh`). Up is straight up out to `flat_radius`.
- **The rocks** are the planet's `field` landmark (`src/systems/world/field_rocks.gd`):
  the dock rock under the deck, the rocks under each outpost, chains of path
  rocks out to each outpost, wreck pad and the stranded pilot's rock (`path_radius`,
  `gap`), a `scatter` of more in a box, and `small` rocks you only see, tumbling.
  All of them are copies of a few shared meshes, so a few hundred cost little.
  Every big rock has a convex collider (ships bump, land on and crash into them)
  and is a gravity body of the ball (`PlanetSphere.add_gravity_body`).
- **On foot** (`src/systems/world/field_world.gd`): low gravity (`gravity`, 4),
  the jetpack refuels in the air (`jet_recharge`), and a jump rises `jump_m`
  (3 m, the same push as at home). Your feet stick to the rock under you and you
  fall toward the nearest rock in `reach`; in the air, the rock you left counts
  `leap_m` further off (`PlanetSphere.body_bias`), so a run and a jump from the
  side facing the next rock carries you onto it. Clear of every rock for
  `drift_s`, or `drift_m` below the deck, and your ship reels you back.
- **The wrecks:** three walkable wrecked cruisers among the rocks (`wrecks`),
  posed like the belt's (`BeltWrecks`, `StarcruiserWreck.VARIANT_KEYS`).
- **The outposts:** four skimmer outposts (`station` landmarks) on the biggest
  rocks, about a kilometre out, the Territory front `field` in
  `content/core/story/territory.json`.
- **The jobs** on the dock's bar board (`content/core/board/bar_board.json`,
  `planet: "scatter_field"`): Salvage run (power cells in a wreck to your
  ship), Lost crate, Stranded pilot (on a clock of air, then fly them home) and
  Clear the rock (take one of the outposts). `WorldState.open_jobs` shows them
  only here.
- **From space** it is a cloud of rocks, not a ball (`SpaceTravel._field_body`,
  `body.rocks`).
- **The trip:** 12 to 25 seconds from the red world in the courier.

`scenes/field_trace.gd` and `tests/test_field_trace.gut.gd` check it: a run and
a jump off one rock lands on the next, your ship reels you back, a ship lands on,
bumps and crashes into rocks, all four outposts are taken and the salvage run
pays.

## Planet types

The types are defined in `content/core/planets/types.json`, and each one sets the
following:

- **ground:** `terrain` puts the town on the seamless dunes, recoloured by `sand`
  and `rock`. `platform` floats it on a deck closed underneath. `ball` (the
  asteroid, issue #99) makes the planet a real ball like the home planet: rock all
  the way round, gravity toward its centre, flown and walked all the way round
  (`src/systems/planets/asteroid_sphere.gd`, drawn by `PlanetTerrain` in
  `moon_rock.gdshader`).
- **surface (platforms and balls):** what lies below the deck (sea, lava, cloud
  decks), or the ball itself: its radius, how far the town's flat ground reaches,
  rock colours (`look`), three sizes of crater, the swell and roughness, and the
  boulders round the station.
- **landing_bay:** `pit` puts the port's own round landing pit outside the gate
  instead of bays inside the walls (the asteroid).
- **enclosed** and **station (balls):** a sealed station (see below): its wall
  height, gate and hallway width, the dome's height, and the pit liner's height.
- **space.handoff (balls):** how close to its surface (metres) its own scene takes
  over from its parent's in mid-flight, with no fade (see "One map" below).
- **sky:** colours laid over every time of day, so the clock and F11 still work.
  The asteroid's sky is grey.
- **atmosphere:** where space begins. It is 700 m on the asteroid and 4 km on the
  port.
- **body:** how the planet looks from a neighbour's sky.
- **arrival:** where a ship arriving from space appears.
- **town_naming:** the name grammar for its towns. A station gets "Grit Hold", not
  "Dustwell".
- **fall_text:** what you are told when you go over the edge.

On a platform, a **glass enclosure** rises from the town walls. It is solid to people
and ships and open above, so ships can lift straight out. The gate stays open, with
a translucent **energy shield** across it that you walk straight through. Go over
the edge of the deck and you die, then wake up by the landing bay.

On the asteroid (issue #99) the station is **sealed**: the locals cannot breathe
outside. A **round wall** goes round the whole town, with a **glass dome** springing
from its top, solid to people and ships. The **gate** is a gap in the wall on the
main street, closed by a transparent **energy shield** you walk through. Beyond it
a **covered hallway** runs out to the landing pit. It has wide windows for walls,
glowing strips and lamps along its ceiling, and a roof. It goes in through a
**door in the pit's liner**: the pit's round wall carried up 13 m above the rock.
Then it runs down over the pit's ramp and opens onto the pit floor through a
**round energy shield**. An **energy shield over the top of the pit** lets ships
fly in and out. The rock outside is ground all the way round the ball, strewn with
blocky boulders near the station. You can only get out onto it by flying.

**Walking the planet:** on every planet except water, lava and gas worlds, you can
walk out of the town and keep going: the dunes on biome planets, the rock on an
asteroid.

**One map (issue #99).** Every planet's scene is the same space, shifted so its
own port is the origin. There is no turn, so the sun and the stars agree in all
of them. A planet's port sits on top of its ball, so a neighbour's port is at its
`at` plus its radius straight up.
- **From the home planet,** the asteroid is drawn as its real ball, in its own
  rock, with its station on top: the same shapes its scene builds, only coarse.
- **Flying to it,** come within `space.handoff` metres of its surface and its
  scene takes over on the spot. The ship carries on exactly where it was, with the
  same heading, speed and throttle and the same time of day. Nothing fades.
- **Leaving it,** climb more than that far off it (plus 300 m) and the home
  planet's scene takes over the same way.
- **Only the detail changes:** the near rock, the collider and the town come in
  as you arrive.

A new type is a new entry in `types.json`, with no code change, as long as its
ground is `terrain`, `platform` or `ball` and its surface is one of `water`,
`lava`, `gas` or `rock` (a `ball` of `gas` is a gas giant with a deck town: see
the ringed giant below).

**A type can build on another (issue #272).** Give it `"base": "asteroid"` and
only what differs: dictionaries merge key by key (so `surface.look` replaces the
rock colours and keeps the craters), anything else replaces. The lava moon is
written that way.

## The Remnant cruiser: in this sky, not a planet (issue #193)

The cruiser is not a planet. It belongs to the home planet's map, like the wreck
in the desert: a landmark of the home world (`kind: "cruiser"` in
`content/core/worlds/port_desert.json`, with `at` on the map, `altitude` and
`yaw_deg`), so it lives in the home town scene and nothing loads or fades on the
way to it. A planet's scene is a town on a ball; a space fight ends at a handoff;
and Oda's job is a fight on the way up you can run from straight into the bay.

- **Where:** 7 km up over a point 6.5 km east along the ground, past the curve:
  hidden from the port, plain to see from space.
- **Level with the port:** its decks are square to world up, not to the ground
  below it, and its own gravity (`PlanetSphere.gravity_zones`) makes world up the
  up aboard, so everything that walks, sees and paths works as it does in town.
- **Its shapes** are `src/systems/world/cruiser_hull.gd` (boxes in its own frame:
  solid to ships through WorldGround, to feet through WorldScenery's landmark
  colliders); **its look, ships, crew and general** are
  `src/systems/world/remnant_cruiser.gd`; **everything else** (pads, docking,
  crew, droids, reward, lines) is `content/core/cruiser/remnant_cruiser.json`.
- **Z** within `dock.radius` of it docks you in its bay (ShipPilot.dock).
- `scenes/cruiser_trace.gd` docks, walks every deck and ramp, wakes the crew and
  kills the general, headless; `tools/review/cruiser_shot.gd` renders stills (a
  sheet is in `docs/cruiser/issue_193_cruiser.jpg`).

## Native peoples and wild animals (issue #96)

A planet's native packs and wild animals come from the planet generator too. A
type's `natives` block gives every generated planet of that type a people of its
own, plus its animals; a planet's own `natives` block (the home planet's dune
people) replaces it, and `false` means none. See `docs/natives/NATIVES.md`.
Issue #875: a planet's `natives` holding `"generate": {...}` keeps the type's
generated people and lays those keys over the type's block; `"arc_deg": [a, b]`
keeps the packs on that side of the town (map angle `atan2(z, x)`).

## What every generated planet has (issue #75)

- **Merchants in front of the cantina:** every merchant's stall is in the square
  outside the cantina door, both sides of the street. Stalls nobody keeps go to
  the market.
- **Locals walking the street:** at least three, who fight back like every local
  if you hurt one (`roamers` in `town_kit.json`), on top of the residents.
- **A stage in the cantina,** against the side wall, off the path to the bar.
- **Its own Oda:** with no `card` set, the cantina owner is a new iteration of Oda,
  built by `src/systems/planets/planet_owner.gd` from Oda's card and
  `content/core/npcs/planet_owner.json`:
  - Her last name comes from the name generator, and is the same every time.
  - The planet's and the town's names are in her prompt.
  - She has her own card id (`cantina_owner_<planet id>`). That gives her her own
    brain, her own relationship with you, her own save entry and her own
    transcripts. Nothing is shared with the port's Oda.
- **Local smuggling:** each planet's board offers only the smuggling run that
  belongs to its town. The station's Oda lines up drops on the rock outside the
  sealed station, and the merchant in front of its cantina buys them; the port's
  run stays in the port. Add a `kind: "smuggle"` job whose `location` is the
  planet's `town_id`, plus a `pickups/<town_id>.json` file for its drop areas.
- **Contracts, always:** off the home planet, the contract on a Remnant officer
  is open without waiting on the port's story. The outposts are still the port's,
  so that job takes you back there.
- **Z lands you:** flying near your bay (within `bay_land_radius` in
  `launch_pads.json`, 4 km, below space), on any planet including home, press **Z**.
  The ship flies itself over the bay and lands on its own pad. Press Z again to
  take back control, or C to land where you are.

## Town styles

A style is one line, parsed by `src/systems/planets/town_style.gd`:

- **A preset:** `desert` (the port's own look), `metallic` (brushed steel, cyan
  trim), `snowy` (white walls under snow, ice trim, snow drifts instead of sand),
  or `pastel` (every building a different soft colour).
- **Or plain words:**
  - A **colour** (`red`, `teal`, `gold`, `ivory`...) sets the walls.
  - A **second colour**, or one after `with` / `trim` / `accent`, sets the trims
    and painted bands.
  - A **shade** before a colour changes it: `pale`, `light`, `dark`, `deep`,
    `bright`, `dusty`, `faded`, `pastel`.
  - A **finish** sets the shine: `matte`, `satin`, `glossy`, `polished`,
    `brushed`, `weathered`, `rusty`, `clean`, `frosted`.
  - A **material** sets what the walls are: `metal`, `steel`, `chrome`,
    `plaster`, `stone`, `concrete`, `ceramic`, `adobe`.
  - Examples: `red matte metal`, `pale blue glossy ceramic with gold trim`,
    `snowy dark steel`.

The words live in `content/look/town_styles.json`, so adding a colour or a finish
is one line. Unknown words are ignored, and the tests list them so typos show up.
The style restyles every material the town's look is made of (walls, paving,
metal trim, props and awnings) through `LookMaterials`, so no building had to
change.

## How it works

- `PlanetGen` (`src/systems/planets/planet_gen.gd`) turns a config into a town, a
  world, a style, a sky and a list of neighbours. It is pure and cached.
- `TownGen` (`town_gen.gd`) lays out a town of any size, using the port's own box
  and marker conventions. The cantina's ids, the pad's `ship` box and the gate
  markers mean the decor, the bar, the guards, the locals and the ship all work
  unchanged. Every size from 1 to 100 passes the town validator (V1 to V8). Its
  numbers are in `content/core/planets/town_kit.json`.
- `PlatformWorld` (`platform_world.gd`) builds the deck, keel, glass, shield,
  sea, lava or clouds, and handles falling off. `AsteroidWorld`
  (`asteroid_world.gd`) is its asteroid version: the rock ball (one height
  function shared by the collider, the look and the ships' ground), the boulders,
  the dome and the fall off its side.
- `SpaceTravel` (`space_travel.gd`) draws the neighbours in the sky, labels them
  with their distance, and starts the trip: a seamless handoff for a planet with
  `space.handoff`, otherwise a fade when you fly into it.
- `GameFlow.travel()` reloads the same town scene as the other planet. A planet
  is data, not a scene, so you arrive flying the same ship above its bay.
- The town scene (`scenes/town_demo.gd`) asks `GameFlow.planet()` what to build.
  The home planet is `port_desert` (`types.json` `home`).

## Arriving without a freeze (issue #121)

A handoff (flying from one ball's space into another's, no fade) switches the
whole scene in mid-flight. The new scene no longer builds everything on its
first frame:

- **The build is a plan.** `TownDemo.build_plan()` lists every build step by
  name (boxes, terrain, look, decor, the player, the ship, each marker and NPC,
  the bar, the gear, the natives, the HUD...), in the same order as always, from
  the same planet config and export flags. Nothing in it names a planet: it is
  the same plan for any planet `PlanetGen` makes.
- **A normal arrival** (boot, landing, a fade, lookdev, every trace that starts
  on the ground) runs every step on its first frame, in that order, exactly as
  before.
- **A handoff** (`GameFlow.arrival.mode == "handoff"`) runs only the *shell* on
  its first frame: the town's boxes, the planet's ball with a coarse far mesh,
  the station or platform, the sky at the carried hour, the decor and
  landforms, the player and camera, the pads, the ship (pilot, space travel,
  HUD) and the altitude detail. The ship is placed once from what the old
  scene carried (position, heading, speed, throttle) and flies on with live
  controls.
- **The rest is staged.** `StagedBuild` (`src/systems/flow/staged_build.gd`)
  runs the remaining steps in order, a few each frame, while a frame has spent
  under `stage_budget_ms` (5 ms by default) on them. A step always runs to the
  end, so the people are one step each. Steps that wait on a worker thread
  (`terrain_town_ground`, `terrain_far`) are polls: asked once a frame until
  they are done. `staged.done`, `staged.history` (ms per step) and
  `staged.worst_frame_ms` are there for traces and tests; `finished` fires at
  the end. A step that fails stops the build there; a scene freed part way
  simply stops.
- **The ball's terrain.** `PlanetTerrain.build_staged()` puts the whole ball up
  at once as a coarse far mesh (16 cells a chunk instead of 64, so there is
  never a hole), and works out the full-detail chunks and the town's collider
  on worker threads. `refine_far_step()` swaps the fine chunks into the same
  meshes a few a frame. The near ground comes from the ship's own request
  (`prefetch`), and the mid ring from the camera, through the usual one job per
  layer. Settled, it is the same terrain a normal build makes.
- **The other ball in the sky** (`SpaceTravel`) is built coarse first the same
  way during a handoff, and refines itself.
- **People built while you are high up stay hidden.** `AltitudeDetail.add_group`
  hides a node at once if its group is held off at the current height.
- **Town checks happen once.** `TownCheck` remembers that a town passed the
  layout checks (most of a second for the port), and `SpaceTravel` checks each
  neighbour's town on a worker thread while you fly.
- **Turning it off:** `staged_handoff = false` on the town scene builds a
  handoff all at once, as before.

What is still slow: a few single steps take a long time on their own, because
one procedural character costs tens to hundreds of milliseconds to build (the
player's body, the cantina owner, the port's outpost guards and native packs).
See `KNOWN_ISSUES.md`.

## The ringed giant: the sky painting, made real

`content/core/planets/ringed_giant.json` is the gas giant that hung painted in
the port's sky (`planet_*` in `content/look/time_of_day.json`). It is a
`gas_ball`: a real ball, like the asteroid, that you fly round, with gravity
toward its centre and "up" turning with it. A `gas_ball` town floats on a deck on
top (`deck: true`: the platform worlds' deck, keel, glass enclosure, gate shield
and landing bays); the ringed giant's own town is the space station instead (see
below).

- **The clouds are the ball.** `GasSphere` (`src/systems/planets/gas_sphere.gd`)
  puts smooth cloud tops `surface.depth` metres below the deck's level all the
  way round, drawn by `PlanetTerrain` in `gas_giant.gdshader`. Nothing there holds
  you up: a ship more than `surface.lethal_depth` below the ball's radius is lost,
  at any speed (`WorldGround.lethal_at`, checked in `AtmoFlight.step`: a crash, so
  it is towed back to its bay). Fall off the deck and you die on the way down,
  as on any platform.
- **No fade.** As with Grit Station, within `space.handoff` of the clouds its
  own scene takes over in mid-flight, and climbing back out hands you to the
  port's.
- **Where the painting was.** `at` is the painting's direction from the port
  (azimuth 26, elevation 17), 30 km out. Its radius is 3.5 km, so it looks as big
  as the painting did. It is really smaller than the home planet, so the flight
  is short.
- **`body` in a planet's config** overrides its type's look from space. The
  giant's sets the painting's colours, `bands` (any value above 0 draws the
  banded ball) and `ring` (`inner`/`outer` in planet radii, `color`, `normal`;
  `gas_ring.gdshader`, not solid). Seen from another planet both fade into the
  daylight sky the way the painting did. The giant's own scene draws the same
  ring (`TownDemo._dress_gas_ring`).
- **`body.relief`** (the home planet's): its dunes baked flat into a print, a
  cubemap of the ground's normal and height (`assets/planets/port_desert_relief.png`,
  written by `tools/planets/bake_relief.gd` from `PlanetSphere`'s own dunes).
  Seen from the moon it is a smooth ball with that print in `sand.gdshader`
  instead of a lumpy faceted rock. `relief_tilt` steepens the slopes so they
  read from kilometres off; `relief_crest` lightens crests. Re-bake when the
  dunes change.
- **`body.paint`** (the moons'): the whole moon baked as paint on a smooth
  ball, for anywhere past `space.real_ball_within` (6 km). Two cubemaps:
  `<id>_paint.png` (colour, and in alpha how much glows: lava, the station's
  lamps) and `<id>_relief.png` (the ground's normals, so craters catch the sun),
  both written by `tools/planets/bake_moon_paint.gd` from the moon's own
  `AsteroidSphere`, its rock colours and lava, with the station's domes, tunnels
  and landing pit and the outposts (`landmarks`) painted flat on top. Drawn by
  `painted_ball.gdshader`. Fly within 6 km and it swaps for the real coarse ball
  and station; fly 1.5 km past that again and it swaps back. Re-bake when a
  moon's rock, station or outposts change:
  `godot --headless --path . -s res://tools/planets/bake_moon_paint.gd -- ids=grit_station,cinder_station`.
- **`replaces_sky_painting: true`** turns the painted giant off on the planet
  itself and on any planet whose sky it hangs in (`PlanetGen.sky_painting`).
  Grit Station keeps its painting.
- **The port's ground camera** sees far enough to show every planet whole
  (`TownDemo.sky_reach`).
- **Quiet sky** (`encounter: ""`): a space fight's flight does not check the
  clouds yet.
- **The space station is its town** (`content/core/stations/orbital_station.json`,
  PR #501). Its `"kind": "station"` landmark hangs it 200 m over the top of the
  ball, and `"station_town"` names that landmark as the planet's town:
  `StationHull.town_for` makes a town of only the station's bay (your ship's pad
  on the dock pad, `player_spawn` beside it), so a save loaded here starts you in
  the bay, a crashed ship is towed to the dock pad, and there is no deck. Fly in
  and press Z to dock. Any planet can do the same with any station landmark.

## The test planet: Grit Station

`content/core/planets/grit_station.json` is the planet the issue asks for:

- An asteroid with a size-1 town, in `metallic`, 12 km from the port and 5 km up.
- The rock is a real ball 3 km across (radius 1500 m), cratered all the way
  round. The sealed station is on top, with the port's landing pit at the end of
  its hallway.
- Its cantina is run by its own Oda, with a generated last name (issue #75; until
  then it was Ilka Vell, on a card of her own).
- She wears Oda's model re-tinted steel-blue with cyan goggles (archetype
  `cantina_owner_station` in `content/look/characters.json`).
- Two more domes off the landing pit (`"domes"`: `[{ id, side, fill }]`, sides
  `+z`, `-z` or `+x`), each as big as the first at the end of its own tunnel:
  `fill: "barracks"` (the Remnant's metal barracks) and `fill: "homes"` (the gray
  homes). What fills them is `content/core/planets/town_kit.json` `"domes"`. Any
  sealed station with a pit can take the same block.
- Five Remnant outposts on the rock (its `"landmarks"`, location files
  `remnant_outpost_moon_*`). Who holds them and the barracks is Territory's
  `"fronts"` `"moon"` (`content/core/story/territory.json`): the port's rules, no quest.
  The lava moon (`cinder_station.json`) has the same `"domes"` and five outposts
  of its own (`remnant_outpost_lava_*`, front `"lava_moon"`). On a ball with lava an
  outpost's pad is raised over it (`PlanetTerrain.outpost_flat_sites`). Another
  planet to take is one more `"fronts"` block plus its landmarks.

`scenes/planets_trace.gd` flies the whole trip in CI. It takes off and flies to
the station, whose scene takes over in mid-flight with no fade. It drops under
the station's edge of space, presses Z and is landed in the pit, then walks:
- out of the ring through the gate's shield;
- down the hallway (its windows hold) and through its round shield into the pit;
- on the rock, and on the far side of the ball.
It finds the dome solid, and flies home the same way.

Review stills: `./tools/planets/shoot_planets.sh scenes=grit_station,port_desert`.
A sheet is in `docs/planets/issue_99_station.jpg`.

## The lava moon: Cinder Station (issue #272)

`content/core/planets/cinder_station.json` is the second ball: the moon's station
on a ball of lava rock (type `lava_moon`, built on `asteroid`).

- **Where:** opposite the moon in the port's sky and further out, 16.7 km from
  the port (the moon is 12.3). That is about as far as a planet can hang: the
  port draws 20 km (4 x the home ball's radius), so further out the ball's far
  side would be cut off.
- **The rock:** dark basalt, less broad swell and taller bumps (`swell` 0.8,
  `bumps` 4), so the ground breaks into rock islands.
- **The lava:** `surface.lava`. `cover` (0.35) is the share of the open ground
  under the lava; `AsteroidSphere.lava_level()` turns it into a height by
  sampling the whole ball once, so the lava follows the rock whatever its numbers
  are. Nothing within `keep_clear` metres of the port (the station, its hallway,
  the pit). Drawn by `lava_rock.gdshader`: below the level the ground is lifted
  flat and flows and glows; the rock just above it catches its light.
- **It kills:** stepping in it (`AsteroidSphere.in_lava`, the same height and
  keep-clear the shader uses) fades out with the type's `fall_text` and wakes you
  in the landing pit, the platform's fall (`AsteroidWorld`).
- **Heat shimmer:** `surface.haze`. A patch of hot air a little above the lava
  round the camera, only below `max_altitude` (30 m) and never over the station
  (`LavaHaze`, `lava_haze.gdshader`).
- **From space and from the port** it is drawn in the same lava rock: a dark ball
  with glowing crater lakes.
- Not yet: the issue's three domes, outposts, red nomads and lava squids.

A sheet (moon left, lava moon right) is in `docs/planets/issue_272_lava_moon.jpg`.
