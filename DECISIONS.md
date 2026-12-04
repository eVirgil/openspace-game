# Decisions Log

Every significant technical choice, the alternative, and why. Newest on top.

## 2026-12-03 — The locals forget fast and hide from the guards' fights; an outpost mends standing

- **A face is remembered for 40 s, not 240, and only up close.** After you get
  away, a local restarts the fight only by *seeing* you within `remember_m`
  (15 m) inside `memory_s`, not by noticing you from anywhere in town. The
  locals' barracks guards keep the garrison's rules (300 s, as the Remnant).
- **The port joins only a fight you started.** `Garrison.cause` keeps why its
  alarm went up (a gate fight keeps the checkpoint's own reason) and
  `provoked()` is false for "you are wanted on sight" causes: `spotted`,
  `remembered`, `vehicle` and a hostile-band `ignored_warning`. From those the
  townsfolk hide (Scatter's crouch), not fight; hurt one and their own alarm
  goes up as ever. So a town you never shot up does not turn its market on you
  because one town's fight dragged the global `locals` standing into the
  hostile band; its barracks guards still do. Alternative: standing per town
  (a decaying grudge per town in WorldState). Held back: a save-format change
  for something this mostly fixes.
- **Taking an outpost is +30 with the side that gets it** (`outpost_taken` for
  the locals, new `outpost_retaken` for the Remnant in `Territory.guards_lost`),
  so clearing one is a way to mend things with either side. A clock running
  out pays nobody (`take(quiet)`, `retake` from the tick).

## 2026-12-03 — Riding a speeder into town is free; firing from it is not

- **A speeder in town is no offence by itself.** `Garrison.speeder_welcome` is
  now "would they come for you on foot?": it is welcome unless you are wanted on
  sight (the hostile band by day, or a shoot-on-sight garrison) or the alarm is
  up. The `speeder_ok_bands` list (wave only) is gone. So riding in costs no
  standing and sounds no alarm in the wave, papers and search bands; in the
  hostile band by day it is the "vehicle" alarm, as walking in would be the
  "spotted" one. The alternative, keeping the alarm but dropping its standing
  hit, would still have had the troopers shoot you for parking. The gate never
  asks a rider for papers (a smuggler can ride past a search; accepted).
  Ships lifting off in town and the outposts are unchanged.
- **The speeder's guns are a blaster.** Its lasers and seekers go through
  `PlayerWeapons.report_ride_shot`: `WorldState.on_player_fired` (in the street,
  the same standing hit and cooldown as on foot) and a "shot" noise guards hear.
  NPC drivers' shots are their own. Mines are like grenades: no street-shot
  hit, but what their blast hurts counts.
- **A hit from your ride is your hit.** `DroidController.by_player_or_ride`
  counts the hull of the speeder or ship you are in as you, so the locals
  (`Townsfolk`) raise the alarm and take the kill's standing for laser hits and
  seeker or mine splash, as the garrison (`_is_player`) already did.

## 2026-12-02 — Speeder chasers take the town's paths; a speeder in town is fine in good standing

- **NPC drivers borrow the walking nav mesh.** `SpeederBrain.route` is a
  callable its owner may set; `SpeederNode.nav_route` is the one every owner
  hands over (the gate chase, the heist's wave speeder and getaway chaser, bounty
  runners, called speeders): `TownNav.path` while one end is within
  `route_on_mesh_m` of a baked mesh (any planet's town, an outpost's yard, the
  far side's regions), nothing on open sand. PURSUE, PARK, HARASS and FLEE drive
  its corners only while the straight line to the
  goal is blocked for the speeder's body (`WorldGround.hit`), and the next few
  corners are pushed out to where a speeder fits, since the mesh is baked for
  people (0.5 m) and hugs walls. A second, speeder-sized bake on its own map was
  the alternative: a second bake per town and a second map for one chaser. The
  brain stays pure (no nav calls of its own). Racers never set a route: their
  tracks are their own (RaceCourse), and every new behaviour in the brain is
  behind `route.is_valid()`, so they drive exactly as before.
- **Riding into town is no offence in the "wave" band.** `Garrison.speeder_welcome`:
  your standing with that garrison's side is in its checkpoint's
  `speeder_ok_bands`, the alarm is down and they do not shoot on sight. Then
  neither the garrison nor its troopers count your speeder as hostile. Each
  garrison judges by its own side, so the Remnant can mind while the locals wave.
  Ships lifting off in town and outposts are unchanged.

## 2026-12-02 — The moon raves: a curved bar at the back, light pillars for lamps

- **The curved counter is turned boxes, the straight middle keeps its name.**
  The counter runs on a circle through its middle and its two ends (`bar` "bow"
  in the kit), in five pieces: `bar_counter` is the straight middle, so Oda's
  spot, bar_front, the taps, the served bottles and every other bar's dressing
  still go by one box; the other four are turned along the curve with
  `turn_deg` and `fit`, like the market's crooked huts, and marked `hollow`
  because their square boxes overlap their neighbours' (TownLayout V5). The
  curve rides on `bar_counter` ("arc") for the dressing. Alternative: one ring
  box with gaps (RingWall). Rejected: a ring is a wall to the validator, nav and
  the map, and its box would be a 50 m square round the bar.
- **The curved pieces are drawn as slabs between two lines** (`CantinaDressing
  .band_mesh`, from our own numbers): the counter's top and front, the back bar
  along the dome wall and the canopy over both. Bottles are batched a colour
  each, not a material and a mesh each as on the straight bar.
- **The pillars are boxes and lights, no shader.** Each pillar is round boxes
  between round ring boxes (touching, not overlapping), so you can land on a
  ring. The light is a head and a tail mesh (one glow material each per pillar)
  stepped down the column a segment at a time, three ring edges and one light
  that rides the head, all hidden while it is dark. Alternative: a shader
  lighting the column by height. Rejected: render rule 4, no new shaders in a
  dressing.
- **A club dome has no street lamps and no hanging floods.** The floods' light
  stays (dimmed, as before) so the room is not black between shows; only their
  cables and lamp boxes go. `TownDecor.club_fills` is the one test (no cantina
  building, a club), shared with the door lamp.
- **A marker can change its profile** ("profile", merged at spawn): the rave's
  merchants take the kit's `merchant` block (the rave's bpm, a small groove), and
  NpcBody grooves anyone with a "groove" and no bottle. Alternative: a
  rave_merchant soldier. Rejected: planets swap `local_merchant` for their own
  (red_, pilgrim_ ...) by id.
## 2026-12-02 — Open space's origin follows the ship (floating origin)

- **The bug.** In open space the ship and cockpit shook. Open space's origin is
  the sun, and the planets sit 20-57 km out, so that's where you fly. Floats
  there are ~4 mm apart, and the canopy frame, dash and yoke hang on the camera
  0.3-1 m from the eye: a few pixels of wobble. From the chase camera the same
  error is a fraction of a pixel. Putting the origin at the sun (the idea in the
  2026-11-14 entry) does not help: the origin isn't where you fly.
- **The fix: recentre in whole kilometres.** `SpaceTravel.recentre`: once the ship
  is `space.recentre.far_m` (2 km) from the origin, everything in the scene moves
  back by her position rounded to `step_m` (1 km). Whole steps are exact in
  floats, so nothing drifts (the same flight with and without: the handoff into
  home within 3 cm). Moved: the ship's flight state, her pads and berths, the
  chase and cinematic cameras and the rig's override, every top-level Node3D of
  the scene (player, bolts, others' ships), each planet's node and data (`at`,
  `offset`, the neighbour copy that later builds read), the planet shaders'
  world centres (`planet_center`, `center`, `safe_center`), open space's
  bubbles (`WorldGround.void_bodies`, a copy, so the planet build's cache stays
  as built), and the LAN's last-heard positions. Rendered in the cockpit,
  locked straight: the struts change 9x less frame to frame.
- **`SpaceTravel.shift` says where the origin went.** Zero on every planet and
  reset when any SpaceTravel sets up, so a handoff into open space is computed
  from the sun as before. The system frame of a point here is sun + shift + p
  (`GlobeMap._port`, the chart, the objective pointers); the sky frame adds it.
  LAN packets carry positions with the sender's shift added and the receiver
  takes its own off, so two players in open space agree.
- **Not done: a floating origin everywhere.** Planet scenes keep their port at the
  origin (a bubble is at most ~13 km out, about 1 mm). Not done in open space
  either: during a fight (none run there today), or with you out of the seat.
  Alternative: a double-precision engine build. Rejected: a custom engine and
  export templates for every platform, for one scene.

## 2026-11-29 — Buy a ranch: one location, a saved layout, its own colliders (issues #917-#921)

- **One location file, the rules pure.** `ranch_home.json` holds the palette, the
  default yard, the caps and the numbers; `HomeRanch` (static, like Fleet) holds
  every rule (owning it, the tank, the layout's checks, where the bed, pad and
  garage are), so the tests run with no town. `RanchHomeSite` only builds what it
  says. Owning it is one `WorldState` flag; the tank and the plan's layout are
  `WorldState.ranch`. The location file is the layout of a new world.
- **The ranch's boxes are its own.** Its colliders and its boxes in the ship's
  ground change when the plan is closed, so they are marked `own`: WorldScenery
  leaves them out of its one landmark body, and the site builds its own body and
  swaps its boxes in `WorldGround` (`HomeRanch.add_to_ground`). Rebuilding
  WorldScenery's body for one place was the alternative; it is every landmark's
  at once.
- **Pieces turn a quarter turn at a time.** A turned box stays square to the
  ranch, so every piece is still a plain box in the ranch's frame (the town data
  format's kind of box), and the house's room shell (`OutpostRoom.shell`) turns
  with it. Free rotation would need leaning boxes in the ground and the nav.
- **The station's studio is shared, not copied.** `StudioHome` is the homes
  floor's dressing moved out of `StationFill` part for part (the station hands it
  its own parts, finishes and wedge-shaped room width), so the ranch's house and
  the station's homes stay the same rooms.
- **Dorrin's yard stays put:** the hoodoo run starts beside it and the yard crew
  hangs out there, so the ranch gets another cousin's stall (Harrin, data only).
  The Ridgeback droid relay did move: nothing pinned it.
- **The refinery fills on `WorldState.tick`** (play time, any planet), so it never
  fills while the game is closed and needs no clock of its own.

## 2026-11-28 — Sandstorm V1: the host's clock, a saved clock, a sight multiplier

- **LAN: share the clock, not the look.** The host sends its storm's state, ramp
  and time in state (`storm_snap`, about 2.5 times a second, and `storm_now`,
  reliable, on every change). Every game already draws a storm from those three
  numbers, so nothing else crosses the wire. A guest that hears the host follows it
  for 3 s after each snap and counts down to none of its own; with no host on the
  planet (or the link gone) its own clock takes over. The guest's F11 buttons send
  `storm_ask` while it follows. A seed shared by both games was the alternative,
  but F11, loads and a late join would all need their own fix-ups.
- **Saved as a clock for the planet you are on** (`WorldState.storm`: planet,
  state, ramp, time in state, next storm), written once a second and on every
  change. Without it a load always started clear with a fresh 5 to 12 minute
  countdown, so quitting got you out of any storm, which matters once storms do
  something. Only the current planet's: leave and come back and the countdown
  starts again. A clock per planet would need time to pass while you are away.
- **NPC sight is one static multiplier** (`Perception.weather_sight`, set by the
  storm each frame), applied to on-foot and vehicle range alike. It follows the
  storm *where the player is* (`seen`: less under a roof, none flown up), because the
  player is who they are looking for. `Perception` stays pure (no node lookups).
  Hearing is unchanged.
- **No frame budget fix:** measured on the Mac (Vulkan, the town, your graphics
  settings), a full storm is within noise of clear weather.

## 2026-11-28 — Sandstorms lean on the light, fog and dust already there (issue #175)

- **A storm is a number, 0..1, that three things lean on.** `Sandstorm`
  (`src/systems/look/sandstorm.gd`) runs the clock (clear, building, full,
  fading) and pushes how hard it is blowing to `LookEnvironment.set_storm`,
  `DustWind.set_storm` and the sand shader's `drift_boost`. No new geometry,
  no new pass, no new material (the storm's dust layers use the same
  `StandardMaterial3D` and `ParticleProcessMaterial` settings as the clear
  weather's, so nothing compiles on the first storm). Alternative: a volumetric
  dust volume or a screen-space sand pass. Rejected: the issue asks for cheap,
  and the fog already gives the brown-out.
- **No sky radiance rebuild.** The sky shader's colours are left alone; the
  storm browns the sky with `fog_sky_affect` and the fog colour, and the
  ambient with `ambient_light_color` / `ambient_light_sky_contribution`.
  Changing the sky material every frame would re-bake the radiance map each
  time. Only sun, ambient, fog, volumetric density and the grade move, and only
  when the storm moves by 0.002 (a few hundred writes a storm, none in clear weather).
- **The storm leans on the time of day, it never replaces it.** `_apply_values`
  keeps what the time of day set (`_air`) and re-applies the storm on top, so
  the day clock or the F11 slider can move mid-storm. `AltitudeSky`'s thinned
  fog goes through `set_air` for the same reason. The storm's colours are for
  the golden sun (`ref_sun_energy`); a darker hour dims them, so a dusk storm
  is not brighter than dusk.
- **`drift_boost`, not `wind_strength`.** The sand's blowing sheets scroll with
  `TIME * wind_strength`; ramping that would jump the scroll by `TIME` times the
  change (hundreds of metres a second for a moment). `drift_boost` only scales
  how bright and wide the sheets are.
- **The storm's dust layers are made once, the first time a storm blows**, and
  sit not emitting between storms, so clear weather costs what it always did.
- **A ground thing.** The storm fades out between 120 m and 450 m up (the dust's
  weather tier goes at 500 m) and to 15% under a roof (`town_demo.indoors`).
- **The clock runs without the look** (`use_look = false` still has a storm and
  its signal), so the native packs can hide from it later (#96) without needing
  the renderer. `Sandstorm.state_now()` answers for anyone without the node.
- Saving and LAN came in V1 (the entry above).

## 2026-11-28 — A hunt delay rolled per guard, and a hunter who finds you chases

- **Staggered, in the brain, for everyone.** `GuardBrain.engage()` rolls each
  guard's hunt delay once per fight: `hunt_after_s` plus a random share of
  `hunt_stagger_s`. It lives in the two base profiles (`gate_guard` for the
  Remnant, `local_resident` for the locals: 6 s plus up to 6 s), so every
  garrison gets it, and the station sets its own (8 s plus up to 14 s). The
  alternative, a garrison handing out turns, would need every garrison
  (town, outposts, cruiser, station) to know about it; one random roll per
  brain gives the same trickle with nothing shared.
- **The chase is a hunter's only.** A guard fighting from cover when you show
  up still goes back to cover after his opening burst. A guard who was hunting
  (or is shot while hunting) has already left cover to find you, so he fights
  in the open, closes in past `chase_close_m`, and runs at the newest sighting
  once you break sight for `chase_lost_s`, never back into cover. A guard who
  holds his ground (sentries, the bridge) never chases.

## 2026-11-28 — The station's soldiers route by its layout, not a navmesh

- **Why they got stuck.** Aboard the station soldiers walk straight at a point
  (`NpcBody.free_walk`, no navmesh). Their garrison handed them the town's
  cover spots, and `CoverPicker` only compares x and z, so a trooper on the
  top floor could be sent to a crate in the bay 50 m below, straight through
  the walls. The fight's fallbacks (run at where you were, hunt round it) were
  straight lines too. Either way he ended up pinned in a room's corner.
- **A route from the station's own shape, not a navmesh.** Every floor is the
  same plan: wedge-shaped rooms, each opening onto a walkway ring on its middle
  line. `StationTactics.route_local` is pure geometry: to the door, round the
  ring in short chords, in at the target's door. A navmesh baked per floor
  would cost build time on every visit, and the floors already know their
  rooms (`StationHull.floor_rooms`). Furniture is stepped round by its
  colliders' nearest clear corner, rechecked every 0.25 s per body.
- **Cover from the room's own furniture.** The fill's colliders in the
  soldier's room become `CoverPicker` boxes in the room's frame, so the
  existing picker (does the box really sit between you and the threat?) does
  the rest. `CoverPicker.candidates` takes a lower `min_height` for the
  station (0.75 m), so the 0.8 m desks and tables count, and the standoff is
  0.5 m because the bunk rows leave only 1 m between their ends.
- **The brain is unchanged.** The garrison asks the tactics for cover and
  hands the body the route's next point, while the brain keeps its own goal
  (so its arrival checks and cover logic work as on the ground). The station
  sets its own `hunt_after_s` (10 s) over every profile aboard, without
  touching the cruiser's troopers who share those profiles.
- **The general and his honour guard still hold the bridge** (`hold_ground`);
  the off-duty troopers no longer do, since routing has fixed the reason they
  held (no wandering across the towers).

## 2026-11-28 — The station's top floor joins the Remnant deck's place (issue #314)

- **One place, not two.** #314 asked for the bridge to be the station's barracks
  and the second tower's deck to be an outpost with a clock. Since then #838
  made the deck the belt front's barracks (`station_orbital_station`), locked
  while the belt cruiser stands and retaken when the locals' guards there die,
  and gave the clocks and supply runs to the three skimmer outposts. Rather than
  undo that, the bridge's general and honour guard and the barracks' off-duty
  troopers are more posts of the same place (`StationRemnant.top_posts`, the
  station config's `remnant.top`). The station falls only once all of them are
  dead, and the locals' guards take the top floor's posts with the deck's.
- **Their own garrison, holding their ground.** The station has no navmesh
  (`free_walk`), and the deck and the top floor are in different towers. On
  the deck's garrison, an alarm there would send the top floor's troopers
  walking straight at you through the floors. So they get a garrison of their
  own and every top-floor profile holds its ground.
- **Profiles that exist.** The general is `cruiser_general` and his guard
  `cruiser_honour_guard`, as on the cruiser's bridge; the only new profile is
  `station_off_duty` (a `cruiser_trooper`, slower to notice you). The general's
  story hooks (the cruiser taken, General Vask) live in `RemnantCruiser` and
  `GeneralPost`, not in the profile, so this general is a soldier and nothing more.

## 2026-11-28 — Race tracks: lanes worked out from the rocks, picked at random (issue #853)

- **NPC racers drive tracks, not straight at the gates.** On the Crooked Mile
  the boulders leave a lane about 6 m wide; a racer a little off it aimed at
  the next gate across the rocks, and the brain's 35 degree rock swerve threw it
  into them. A probe of the course with its real boulders: 0 of 6 racers
  finished, 61 stuck events. With tracks: 9 of 9, none stuck.
- **Worked out from the ground, not saved in the file.** `RaceCourse.race_tracks`
  cuts the gate line into 5 m samples, tests every offset to 9 m either side with
  `WorldGround.hit` (one wide test first, so open sand costs one call), and
  takes each lane's cheapest path through that grid (rock costs most, then
  running short of room, then distance from the lane; at most 1 m sideways per
  sample). Once per course, when the race is accepted (about 0.1 s). The racing
  line stays the gates (see "A race course is its gates"), so moving a gate or
  reseeding the boulders moves the tracks with them. Alternative: hand-drawn
  tracks in the course file. Rejected: that is the drifting racing line the
  gates replaced.
- **Each point knows its room**, and the brain uses it: it cuts corners and
  straightens weaves on open sand (so the open courses keep their pace) and
  holds its lane by rock. A turn's speed comes from the speeder's own turn rate
  and how far the turn may bend out there, braked for from where the turn
  begins, and it never boosts into a turn it could not brake for (at boost
  speed it flies off crests, where it can not brake).
- **Every course, three lanes, one each at random** (rules.json `tracks`; the
  Far Leaps sets its lanes over its rows of ramps). Probe lap times against the
  old straight-at-the-gates driver: Salt Flats 3% faster, Hoodoo Run 6% and
  Basin Run 10% slower (rounder corners), the Mile from no finishers to 187 s.
- A brain walled in on every side held throttle at exactly 0.3, which the stuck
  check (over 0.3) never counted, so it sat there for good. Now it counts.

## 2026-11-28 — The player can rename their ships and speeders (issue #835)

- **A rename is a write into the name book, under the same key.** The ship's name
  lives at `vessel:player/<ship id>` (`NameHooks.player_ship_key`), which the HUD,
  the dogfight and the Ledger already read, so nothing else needed to change. Speeders
  are keyed by parking slot (`vessel:speeder/<slot>`); slots are only ever added.
  Alternative: a name field on the fleet entry or the speeder fit -- rejected,
  because then the name would not be in the book, and nothing would stop a ship
  being called what a guard or a town is called.
- **Typed names pass the generated names' filter** (`NameEngine.acceptable` with
  the kind's lengths, then free in the book). Why: the IP rule covers what players
  can put on the HUD in a screenshot as much as what we write.
- **The dice are deterministic too.** A roll seeds from the key and a roll count,
  and the count is saved, so the next roll after a load is still a new name.
- **One known edge:** a typed name that a place has not been named with yet can
  later be taken by that place (a place never yields, #834), and the ship gets a
  generated name back. The name kinds barely overlap, so it is left as is.

## 2026-11-28 — Boarding another ship lets the falling one go as a wreck

- **Why:** the player wants to jump out of one stolen ship and take the next.
  `ShipPilot` drives one `AtmoFlight`, and the ship you ejected from was still in
  it (ADRIFT, or crashed and waiting for her tow), so boarding was blocked until
  she was down.
- **What:** boarding or hijacking another ship first calls `_let_go_falling`. A
  ship still falling becomes a `CrashWreck` copy carrying her drift velocity, so
  she still visibly goes down and blows up, and then `_tow_home` runs at once (a
  stolen or borrowed ship is lost, a pad's own ship is back on her pad).
- **Alternative:** an `AtmoFlight` per ship, so she keeps falling and may still
  land softly. Rejected: it reopens "berths, not a ship picker" (one flight, one
  berth) for a ship you have already walked away from.

## 2026-11-28 — Two name seeds: one for the world, one for each game (issue #834)

- **Places and gear use the world seed, people and ships the game's.** The kinds
  in `config.fixed_kinds` (towns, planets, moons, stars, equipment, makers) are
  named from `world_seed` (1517) as before; every other kind from `game_seed`,
  rolled by `NameBook.fresh()` at each new game and saved with it. Why: a new
  game should have a new crew, but the map, the gear and the story should read
  the same, and friends should be able to talk about the same towns.
  Alternative: one random seed per game -- rejected, because towns and planets
  are generated too, so the whole map would be renamed.
- **A place never yields to a person.** A fixed name is only held back by another
  fixed or authored name. If a person already holds the name a place wants, the
  place takes it and the person is named again. So a place's name never depends
  on the order things were named in. The kinds' templates barely overlap, so in
  play this is a guard rail, not something seen.
- **A new game no longer keeps its slot's names** (this replaces "the names go
  with the save" below for new games). Loading a save still keeps every name it
  gave out, and a save from before this has no `game_seed`, so it uses 1517 and
  looks exactly as it did.
- **Titles follow the game seed too,** so a guard's rank changes with the guard.

## 2026-11-28 — Every station floor has shield hatches in its ceiling

- **The tunnels' hatches, in the floors' roofs.** Each floor's ceiling is cut
  into three rings (inside the hatches, round them with the holes left open,
  outside them), so the holes need no new collider kind and the ship's ground
  and the walkers' colliders get them for free. The holes sit over the walkway,
  half a step round from 0, so they are between the bridges on every floor.
- **No collider on the shield, only the look** (`StationHull.floor_hatches`,
  drawn by `SpaceStation._build_hatches` with the tunnels' hatches; one mesh
  and one material a size). `aboard` runs to half a metre over the ceiling and
  `on_roof` starts there, so going up through a hatch never trips the fall
  guard. How many, how big and how far out is the station file's `floor_hatch`
  block; a floor's own `hatches` overrides the count.

## 2026-11-27 — The physics engine is Jolt (Godot's own), for the far side of the ball

- **Why:** on foot on the far side (Cragfall, Farleap, any sand 9 km or more from
  the world origin) the player snagged nearly every tick and made 0.4 to 3 m/s of
  the 7 asked (issue #802). Godot's default physics engine loses its contacts that
  far out: its motion test's recovery pushed the capsule backwards off a dead flat
  floor. It is the engine, not the game: a bare capsule on a flat heightmap 9.5 km
  out walks at 1.6 m/s with the 1 mm default margin, 0.2 m/s tilted as Cragfall
  is, and a triangle mesh does no better. At the origin and at Saltpan (3.4 km) it
  is 7.0. Under Jolt every case walks at 7.0.
- **Alternatives:** a larger `safe_margin` (the plan in #802) tops out at 4.6 m/s
  tilted even at 2 cm, a gap you would see; a floating origin fixes precision at
  the root but every system assumes the port is the origin. Jolt is built into
  Godot 4.7.2 (no plugin) and is one line in `project.godot`.
- **What changes:** the player, NPCs and colliders are the same nodes. Jolt
  builds its own height field when the near ground swaps in (every 48 m walked),
  about 3 ms more than before. `areas_detect_static_bodies` is on so an Area3D
  still sees walls and ground as it did (bolts use rays first anyway).
- **The outpost ground sits 5 cm under the near ground** (`PlanetTerrain.TOWN_SINK`,
  as the town collider does), with a uniform scale, so under a village the
  player's near ground is the one underfoot, not whichever grid is a hair higher.

## 2026-11-27 — Laser droid settings move to the Ledger; E is its safety

- **Two settings, not one cycle.** The rig used to be one value stepped by E (off,
  rave, cantina, quiet). Now it is `lasers_on` and `laser_music` (a station id from
  `upgrades.lasers.modes`), each a button on the droid's Ledger row. The off station
  is the mode with no music, so "Off" is data like the others.
- **E beside a laser droid is its safety,** the same as any armed droid. The rig's
  settings are not something you need while standing next to it in a fight.
- **Old saves read through, not migrated:** with no `laser_music`, lasers on plays
  the saved `laser_mode` and lasers off plays nothing, which is what they did.
- **The upgrade menu closes when nothing is left to buy,** instead of reopening to a
  "nothing to upgrade" toast that wiped the fitted toast and the [I] tip queued
  after it (`GearHud.toast` clears the queue).

## 2026-11-25 — Race pots paid at the finish; race quests are generated per crew

- **A win pays your credits at once** (`WorldState.on_race_won`). Dorrin holding
  the pot was a walk across the desert for nothing. Dorrin's collect prompt stays
  for a save that still has `race_winnings`, and the buy-in can still draw on it.
- **Race quests are built from the crew files** (`RaceCrew.quests()`, added to
  `Quests.all()` like `Territory.quests()`): per crew a `next`, `slips` and
  `rematch`, words in `racing/rules.json` `quests`, target `crew:<id>` (the
  leader, resolved by `ObjectiveHud.where`). A new crew file gets its quests with
  no code. Alternative: hand-written quests in `story/main.json`. Rejected: one
  per crew per kind, and they would drift from the ladder.
- **A race only finishes quests that were offered.** `Quests.complete` marks an
  unoffered quest done, which would fill the job log with races nobody asked for.

## 2026-11-25 — Speeder race lag: an indexed hit test, parked rivals, rings for the crew

- **`WorldGround.hit` uses the height index.** Every speeder (and ship) asks it a
  few times a physics tick, and it scanned every box, boulder and column in the
  world as dictionaries. Three racers pushed the tick past 16.6 ms and Godot ran
  up to 8 ticks a frame (180-220 ms frames). It now tests only the items whose
  bounding sphere is within reach, with the same per-item tests and the same
  winner when several are hit. Alternative: fewer hit calls in the brain.
  Rejected: the scan was the cost for every vehicle, not only racers.
- **A crew's speeders are parked at their hangout, built once and kept.** Built
  one a tick when you come within `build_near_m`, they sleep while you are far
  (#627), so a waiting crew costs nothing a frame. On accept the racers walk to
  them one after another (`leave_stagger_s`) and cruise to the grid at
  `cruise_pace`; after the race they cruise back, park and walk to their spots.
  A dead racer or a wrecked speeder stays gone until the world next loads.
  Alternative (before): build speeders and crowd in the accept frame (160 ms)
  and free them after.
- **The crowd comes a body every few ticks, then the track beast.** Each body is
  a full kit build.
- **The crew and the crowd use the town's NpcRings.** NpcRings only walks the
  garrison and the townsfolk, so the nine crew members and the crowd ran full
  senses every tick wherever you were. RaceCrew puts them on the same rings.
- **The beast poses its body by distance** (`pose_full_m`, `pose_half_m`):
  every tick near you, every 2nd or 4th further out; the head every tick.

## 2026-11-24 — More speeder models: one of each, and parked speeders sleep (issue #627)

- **A speeder model is a vehicle file.** The racer and the box truck are
  `racer.json` and `hauler.json` beside `speeder.json`, run by the one
  `HoverModel`. A fit in `WorldState.speeder_fits` names its `model` (none = the
  Sand-boxer, so old saves load unchanged). Alternative: variants inside
  `speeder.json`. Rejected: every reader already takes a config, so a file each
  needed no new lookup.
- **The truck's drift is the freighter's shape.** `ability.kind` "drift" in the
  vehicle file, read by `HoverModel`: the slide keeps the speed it had and the
  direction it was going (`travel_dir`) while the nose turns faster. No ability
  is boost, so nothing else changed.
- **One of each, not one in all.** `max_owned` is per model. The one-speeder
  rule was there because every parked speeder stepped its hover each physics
  tick, so a parked speeder now sleeps while the player is beyond its
  `sleep_distance` (60 m): three cost what one did. #617 (pink slips) reuses it.
- **Stand-ins are data and one mesh per colour.** `look.stand_in` lists boxes
  and cylinders (the Sand-boxer's old sled moved there too); `SpeederNode`
  builds them from its own numbers into one mesh per colour, shared by every
  speeder of that look, and the hull is their bounds until a model replaces
  them (#628).

## 2026-11-14 — Open-space cruise and a sun-centred system (issues #575, #576)

- **Cruise is one multiplier in the one flight model.** `AtmoFlight.cruise`
  multiplies `air_scale()`; it is 1 in every planet's scene and only moves when
  the ground is open space's. It rises no faster than `cruise_ease_in` and
  lets go by distance to the nearest bubble (`cruise_ease_out`), and her speed
  is scaled down with it, so she crosses a bubble at today's edge speed without
  a braking rule. Per ship: `cruise_mult` (set so every ship tops out near
  1,170 m/s, the courier still fastest) and `cruise_turn_scale`. Alternative: a
  key or a jump drive. Rejected: the issue asks for automatic, and a jump skips
  the flight.
- **The system is a tree in data.** `near` may be `sun`: home and the giant
  orbit it, Grit Station orbits home, Cinder Station the giant. Home's port is
  still the system frame's origin, so no planet's own scene moved and old saves
  load where they were; the sun sits at home's centre less home's `at`. The sun
  is not a place: the chart's centre and open space's origin, nothing else.
- **Distances come from trip times.** `space.trips` holds the bands (a moon to
  its planet 20-30 s of open space, planet to planet 50-70 s) and
  `test_star_system` flies the courier on the real flight model to check them.
  The planets kept their bearings from the port, further out: the moon and the
  giant now look about 5 degrees wide from the port (were about 11 and 13).
- **Open space's origin is the sun**, the middle of the system, so a ship out
  there is never more than ~57 km from it (it would be up to ~94 km from home's
  port). Alternative: a floating origin that moves the planet balls. Not done:
  it touches the ship, camera, labels, sky frame and LAN positions for a few
  millimetres of float error; KNOWN_ISSUES has it. (Done in open space on 2026-12-02: those
  millimetres were the cockpit's shake.)

## 2026-11-14 — The wreck field spreads round the ball and each wreck lies its own way

- **Where.** The original crash site stays 1.35 km east of the port (the story
  sends you there); the other three move off in their own directions: 6 km
  south-west, 9 km north over the curve, and the far side, 1.4 km from the point
  straight through the planet. Alternative: more wrecks. Not asked for; the
  crews and crates already scale per site if more are added.
- **Pose is data.** `yaw_deg`, `pitch_deg`, the new `roll_deg` (a list, turning the
  whole ship, decks included) and `bury_height`; one lies nearly flat (8 degrees),
  one is sunk past its middle (you walk in through the breach on the sand), one
  dives at 26 degrees and lists. Alternative: a level frame that removes the list
  from the decks. Rejected: a few degrees is walkable, and the wall maths would
  need the list too.
- **The interior is one rigid design** (`StarcruiserWreck.Pose`): decks, ramps,
  rails and the bridge keep their design coordinates on every wreck, so the
  droids' routes and the crates in data serve all four unchanged. Each pose moves
  the design so the bridge platform keeps its spot on the dorsal plating
  (variant `deck_drop` lets it down for a flat one). Alternative: a hand-made
  interior per pose. Rejected: four times the routes, rails and tests.
- **What joins it to the hull is worked out** (`_connectors`, `_column_top`,
  `_meets`): the stern ramp's head moves aft until the ramp is walkable, else a
  climb ramp runs up the starboard side to the low balcony; the gallery ramp
  stands only where it can climb; the drops pull in from the plating; the dorsal
  hatch, ribs and radiators give way to the bridge; gallery stanchions stop under
  any deck. The original's parts come out exactly as before (its tests unchanged).

## 2026-11-14 — The merge gate is "it starts, and the key moments are smooth" (issue #545)

- **The rule.** `scripts/ci.sh` answers two questions and nothing else: does the
  game start (the main scene, look on, an empty user folder: the New Game menu,
  Enter, Story; then the next launch from that save), and do the key moments stay
  smooth (town walk, desert walk, pit to space and back, planet to planet, each
  with its 50 ms budget). The IP scan stays because it is absolute and cheap.
  Every step also fails on a script error in its log, since a release build
  crashes where a debug build only logs (the v1.6.4 first-launch crash).
- **30 minutes**, enforced; a hang is a fail.
- **The other ~165 test scripts stay** in `tests/` and run with
  `scripts/test_all.sh`. They are each system's own checks; they no longer block
  a merge. Alternative: delete them. Rejected (owner's pick): they are cheap to
  keep and useful when changing the system they cover.
- **The boot trace plays with a real save folder** (`scenes/boot_trace.gd`), so
  it refuses to run unless `ci.sh` has pointed HOME at an empty temp folder
  (`BOOT_HOME`); a player's saves are never touched.

## 2026-11-05 — Open space is its own place (issue #573)

- **The bug.** "Space" was the home planet's whole scene: every planet was near
  home and home had no edge, so a trip moon → giant went moon → home → giant
  (the "via" rule below) and built the whole port 10 km up, then threw it away.
  The moons also loaded from 2.6 km over a 1.5 km ball.
- **A place with no planet.** `content/core/planets/open_space.json`, type
  `open_space`, ground `none`. Still `town_demo.tscn`: its build plan is only the
  flight shell (sky, the ship on a hidden pad, pilot, travel, HUD, altitude
  detail), no town, people, bar or save. `WorldGround` has nothing to hit or
  land on there; altitude is the height over the nearest ball and up is that
  ball's own up, weighted by distance to each bubble's edge, so up matches at
  every switch. Alternative: a second scene for space. Rejected: the one-scene
  rule holds, and the shell already had every piece.
- **Every planet has a bubble** (`space.handoff`: home 8 km, the moons 1.2 km,
  the giant 2.6 km), entered only from open space and left to it past
  `space.hysteresis`. Bubbles never touch (`bubble_margin`, tested); the moon
  moved out along its bearing to make room. This replaces "flown to through the
  parent" from the entry below, and amends "Space is the town's own sky":
  near a planet space is still its sky and the fights stay there; between
  planets it is its own place.
- **One system frame** (`PlanetGen.system_centre`, `system_port`): home's
  scene, its port the origin, every planet's centre its `at` from the port of
  the planet it is near, to any depth. `neighbours`, the chart and open space
  all read it; open space's origin is the frame's own. Up in space every scene
  but home's draws home's sky frame (`LookEnvironment.space_frame`).
- **Far planets are cheap.** A ball with a bubble is its real coarse ball only
  within `real_ball_within` (6 km); further off, the cheap ball. Coming close,
  the real one is built a piece a frame (the station exterior split per dome and
  hallway). A planet's scene builds its own real ball on the way out, and real
  balls go to a session pool for the next scene, so leaving a moon costs open
  space nothing to draw it. Rendered on this Mac: open space's first frame
  ~40 ms, nothing over 10 ms after; the moon's way out under 26 ms a frame.
- **Saves skip it.** `set_where` ignores open space and a save naming it does
  not resume there: you load on the last planet you saved on.

## 2026-11-04 — The station's bay: a scaled look, a free berth, one salesman for two droids (issue #316)

- **The frigate is a look with a "scale",** not a new model: the freighter's model
  at 2x (`ShipKit._scale_look`). Every child of the ship's root is scaled, never
  the root itself, because ShipPilot sets a flown or parked ship's root transform
  outright and would drop a scale there. Its "length", "span" and "height" are
  the scaled numbers, so the chase camera, the hull box and the station's pad box
  come out right from data. The cruiser's frigate (a 3x freighter scaled at its
  root) only stands there, so it never needed this.
- **Parked ships are town boxes,** the port's way (#43): `StationHull.town_for`
  turns every pad that names a "ship" into a "ship" box with that ship, so
  TownDecor parks it and ShipPilot makes it a berth, with no station code. A
  pad's "free" marks the berth anyone's to fly (`ShipPilot.berth_open`), so the
  frigate flies in a story save, where the port's bay ships do not.
- **T-99 is ShipSalesman with another file.** The town's "salesman" (an npc id)
  picks the config (`ShipSalesman.cfg_path`); the config names its own met flag
  and AI card, and an empty "tutorial" drops the tutorial offer and menu row.
  Everything else (prices, the hangar, Fleet's T89 key, the upgrades) is shared:
  a second shop with its own stock and hangar would have meant a second save
  slot for little gain.
- **"sold": false** on a ship keeps it off every salesman's lot (the frigate).
- **Only the frigate is parked.** The probe put a parked ship at 30 to 80 draw
  calls; the frigate and T-99 together cost none we could measure, and at most
  85k triangles.

## 2026-11-04 — Your laser droid (issue #392, part 2)

- **The rig is an upgrade, like the others,** one level on the droid's "up", so it
  is bought, saved and shown the way armour plating is. It names its own look
  ("variant": "rave"), which wins over the chrome look any other upgrade gives.
- **Where an upgrade is sold is data** ("sold_at": "rave" on the upgrade, "sells":
  "rave" on the merchant). `DroidRoster.upgrades_for(kind)` is every other
  merchant's list exactly as before; `upgrades_for(kind, "rave")` is the moon
  merchant's. Whether a droid can take an upgrade at all is `fits`, so a rig
  bought on the moon is kept everywhere. Alternative: a flag on the
  controller's site. Rejected: the roster would then let any site sell it.
- **The moon merchant is a vendor site of its own** (droids.json "club_vendor",
  with its own stock: floating only), not the market's merchant moved: the port
  still has its own. Only a planet whose "club_dome" says "droid_merchant" gets
  the stall, so the lava moon's rave (the same kit) has none and the rig stays
  the moon's.
- **One beam fan for both droids** (`ClubProps.laser_fan`), its numbers in a
  dictionary: the stage droid keeps its old ones, yours takes the rig's "fan"
  (shorter, a little higher, so it reads at your side). Each laser droid of
  yours carries its own ClubProps clock that never stops, so the beams sweep
  in the desert and after the DJ is dead.
- **A new rig is dark.** The issue's test reads "interact() beside it: lasers on",
  and the first E is the one that shows the player what the prompt does.

## 2026-11-04 — The moon rave's room (issue #392, part 1)

- **The bar turns, the bar code does not.** Every bar was built with the owner on
  -x and the customers on +x, the counter along z (CantinaDressing, Oda's spot in
  ConversationHost, the bar lamps in TownDecor). The rave's long bar faces the
  stage (-z), so the counter box says so (`"front": "-z"`) and
  `CantinaDressing.bar_frame` turns that same bar about its middle. A counter with
  no "front" is the scene's own frame, so every other cantina is built exactly as
  before. Alternative: write each piece again for four facings. Rejected: three
  files would each grow the same four cases.
- **The lounge's booths and tables are boxes** (cover, the tables round), like the
  jazz club's cantina tables: they block, the validator keeps the patrons and the
  walking loops clear of them, and ClubDressing draws over them. The patrons round
  a table come from the table ("people", "stand", "turn") so they always face it.
- **The stalls in the dome are placed one by one from the kit** (centre and
  facing), not in the square in front of the old cantina: there is no street
  front in a round club. The fence keeps `stall_fn1` and `vendor_1`, so his trade,
  the smuggling job and the tests still find him.
- **Hall and pit count as inside the club** (ClubMusic.also_inside) only on foot:
  once you sit in a ship the old rule (heard by distance) comes back, then the
  radio. So killing the DJ leaves the score ducked everywhere on the station,
  which is what "the station is quiet" means here.
- **The barks are their own pool and clock** (locals_lines.json "club_talk"), not
  the beast's: the moon has no beast, and a room of twenty patrons needs one
  clock for the room, not one per patron.

## 2026-11-04 — Hijacking: the vehicle's own game decides

- **The one in the seat owns it, so their game says yes.** Each game keeps its
  own player's ships (ShipPilot berths) and speeders; the others only draw them
  (RemoteShip, RemoteSpeeder). The hijacker's hop ends with a word to the
  owner's game (`NetLink.hijack_take`); if they are still at the controls it
  throws them out and answers with what the vehicle was (ship id, look, where,
  speed, throttle, hull; a speeder's data and paint), and the hijacker's game
  builds that and seats them (`ShipPilot.seat_taken`, a SpeederNode). If they
  got out first the answer is empty and the hijacker drops off. Alternative: the
  hijacker's game takes it and tells the owner. Rejected: the owner's game is
  the only one that knows whether they still sit in it, and two games deciding
  is how a ship ends up flown twice.
- **It stays theirs, lent.** In the owner's game the ship is stowed (hidden,
  `hijacked_by`, not lost in the save); in the hijacker's it is a borrowed berth
  (no key: a crash loses it, ejecting leaves it adrift, Skrugs will not buy it).
  Getting out, ejecting or getting off sends it back where it is (on the ground
  below), a crash sends it back wrecked, and a hijacker who leaves the game gives
  it back where they took it. Alternative: it becomes the hijacker's for good.
  Rejected: it is in the owner's save (their Fleet), and a LAN game should not
  take a friend's ship out of their own save.
- **The owner's "vehicle_gone" goes to everyone at once,** so nobody sees the
  old ship hang there for `ship_stale_s` while the new one flies off.
- **Speeders had to be sent first.** A rider was hidden from everyone (their
  body is put away while they ride, and nothing else was sent), so there was
  nothing to hijack. The speeder now goes with the ship packet
  (`ride_state`: where it is and a key for its look); its data goes once to
  whoever asks (`want_ride_look`), not 20 times a second. The copy is the game's
  own SpeederNode, not rideable (it does not run HoverModel), its hull off.
- **One hop for every kind.** Players and the AI interceptor go through the same
  find, prompt and hop (`Hijack`); only the last step differs. The interceptor
  is taken through its own pad hand-over (`_offer_berth`, `_hand_over`), so it is
  stolen exactly as one taken off the pad is.
- **E belongs to the hijack while there is something to take.** ShipPilot's
  board and SpeederNode's mount and get-off ask `Hijack.claims_e()` first, so
  standing between a parked ship and a flown one does not do both.

## 2026-11-04 — Space is one place: every planet in every sky

(Superseded in part by "Open space is its own place", issue #573: no "via", every
planet is seen from one system frame and flown to through open space.)

- **The bug.** A planet's scene listed only its parent and its own children, so
  the moon's sky had home and nothing else: no ringed giant, only the painted
  one on the sky, which never gets closer. You could not fly from the moon to
  the giant because there was nothing there to fly to.
- **Siblings are listed too** (`PlanetGen.neighbours`, last, with `"via"`: the
  parent's id). The other planets round the same parent hang where the parent's
  scene puts them, shifted by this port, so the moon's scene and home's agree
  on every planet and the switch between them changes nothing in the sky. With
  the real giant in the moon's sky its painting is off there too.
- **Seen from here, flown to through the parent.** SpaceTravel draws and names a
  sibling but never travels to it: climb out of the moon's space and home's
  scene (which has the giant as a child) takes over, then the giant's. Two
  seamless handoffs, no fade. Alternative: a scene of its own for open space.
  Rejected: home's scene already is open space (it holds every planet as a
  child), and a third kind of scene would need its own sky, fight and arrival.
- **Distances stay.** The moon's own space ends 4.4 km from its centre and the
  giant's starts 6.1 km from its; they are 20 km apart, so there is open space
  between them and no two zones touch.

## 2026-11-03 — LAN: a job anyone takes is everyone's

- **The bug.** A guest's job lived only in the guest's game. A bounty put the
  officer in the guest's town, a body the host does not have, so NetWorld threw
  it away and RemnantOutposts put it back, every frame, while the guest's garrison
  still held the freed one (about 1,200 script errors in 20 s in the trace). The
  host never had the job at all.
- **One book of jobs (NetJobs, /root/NetLink/Jobs).** Which jobs are taken, the
  drop, the bounty, the heist and the supply run: whichever game's book changes
  sends it, a guest's to the host (which takes it as its own) and the host's to
  every guest. The last one sent wins, as the user asked ("overwrite the host"):
  it is free roam, so several jobs on at once is fine, and where the game keeps one
  of a kind (one drop, one bounty, one heist) the newest is it. The host's game
  runs the job (its town is the town); a guest's town puts out no officer of its
  own and shows the host's as a copy. Alternative: the guest asks the host to take
  the job and waits for a yes. Rejected: the guest read its own offer (the drop's
  goods, the officer's name), and the job should be that one.
- **Pay, credits and gear stay each player's own.** Whoever finishes a job, sells
  the drop or collects the bounty is paid in their game. A drop or a heist's stash
  picked up by one player is gone for everyone (`taken` in the book), not one each.
- **A guest that loads a save waits for the host's book.** Its town loads its own
  save on the way in; `WorldState.loads` counts resets and loads, and a guest
  sends nothing until it has heard the host's book since the last one, so its old
  save's jobs never wipe the host's.

## 2026-11-03 — Speeders come back when the player does

- **A respawn is ShipPilot.woke.** Every way back on your feet (the garrison's
  pit, the beast, a fall off a platform, a lost stolen ship) already calls
  `ShipPilot.woke_in_pit`; it now emits `woke` first, and SpeederPost lines the
  speeder up on it. Alternative: a call at each wake site. Rejected: four sites,
  and the next one would forget it.
- **The row is town markers** (`speeder_spot_1..5`, role `speeder_spot`), on
  the back apron so the town validator sees them stand on a floor. The round
  port's come from `town_kit.json`'s `speeder_line` through
  `tools/town/gen_port_round.py`; the square port's are by hand. Each player's
  is `NetSession.my_slot()` (0 alone or hosting, a guest's join slot + 1).
- **Loading a save puts it in the row too,** not the garage: the speeder's
  place is not saved, and a load is a spawn. Only a purchase parks in the
  garage, so the bench needs it driven in.

## 2026-11-03 — One speeder to a customer

- **The limit is the fix.** Every owned speeder is a SpeederNode under the town,
  and a parked one still runs HoverModel.step (drive, move, hover, with ground
  queries) every physics tick: about 1.8 ms each. Seven pushed a tick to 22 ms
  and the game into catch-up ticks (7.5 fps). Skrugs's card now says
  `sale.max_owned` (1); his brain gets `sale_open`, so the briefing tells him and
  an offer_speeder is dropped, and `buy()` refuses. Saves with more keep the
  first (`SpeederPost._trim_owned`).
- **Alternative: let a parked, settled speeder skip its step.** Not done: the
  user chose the rule. It is still the way to go if more speeders ever come
  back (a step at rest changes nothing, so waking on mount or a hit is enough).

## 2026-11-02 — The party barge parks out of the town's sight

- **Its hull now has a draw distance, and its home is past it.** The barge's merged
  hull and deck meshes (19 of them) were drawn at any distance, and the town's
  camera draws to 12 km, so moving it alone would not have hidden it. They now stop
  at `draw_m` (1500 m, the wreck field's range for small parts), fading over the
  last 150 m. Home moved from (-420, 520) to (-1382, 1712) on the same bearing,
  about 1.9 km from the nearest edge of the town, and well below its horizon on
  the port's 5 km ball. Alternative: a shorter `draw_m` and a nearer home.
  Rejected: a 45 m barge vanishing a few hundred metres off reads as a pop.
- **The walk out is longer.** 2.1 km from the town's centre (was 670 m): a speeder
  ride. The ridge droid post (1 km off) is the nearest place to it.

## 2026-11-02 — Draw distance: one set of rules for everything round the town

- **The rules were already in the code, one system at a time.** The barge faded
  its props at 140 m and lights at 90 m, the camps cut canister trim at 120 m and
  canisters at 220 m, the wreck field cut parts under 6 m at 1500 m, and the
  outposts put their soldiers to sleep past 320 m. Nothing else had a range: a
  headless count of the port found 191 lights (42 fading) and about 16,000 meshes
  (2,400 with a range), 5,259 of them on the 71 town NPCs.
- **`DrawDistance` applies those numbers by size, from data.** The
  `draw_distance` block of content/look/world.json maps a mesh's size (corner to
  corner) to where it stops being drawn, and sets where lights fade. Four rules: outdoor (120 /
  220 / 1500 m), interior (the barge's 140 m and 90 m, for the cantina and the
  club), person (320 m, for anything that walks) and orbit (the cruiser: outdoor
  meshes, interior lights). Anything 6 m or bigger always draws. A light reaching
  far fades from four times its reach if that is further.
- **Roots, not a list of meshes.** The town watches each system's root once
  (`_register_draw_distance`, beside `_register_detail`), and anything built under
  it later (bodies woken, packs walking in, camps rebuilt) gets its range a frame
  after it enters the tree. A mesh or light that set its own range keeps it.
  Alternative: set ranges in each builder, as the barge and camps did. Rejected:
  over 20 builders, and the lazy builds are easy to miss.
- **Left alone:** buildings and the ground, the wreck field and the barge (their
  own ranges), ships and speeders you fly or ride, the space scene and the player.
  The altitude tiers are unchanged; with these rules, a person is already out of
  range by the time the ship is 500 m up.

## 2026-11-01 — The locals' ships are the Remnant's models in a small colour change

- **No new render.** The outposts' ships and the barracks pad's interceptor are the
  models the game already has. `interceptor_locals` is the player's interceptor
  (silver hull) with its cobalt trim turned the locals' green and its saffron
  trim to bone, the guards' colours. `freighter_locals` is the freighter's
  texture times a sage tint, because its paint is in the texture and it has
  no flat accents to swap. The look says how in `recolor` (`swap`, `tint`:
  `ShipKit.recolor`), the way a Remnant look says `darken`.
  Alternative: more Hyper3D paint jobs, as the freighter's upgrade skins are.
  Rejected: each is a render and a `.glb`; a swap is two lines of data.
- **A look names its locals' paint** (`"locals": "interceptor_locals"` on
  `interceptor_dark`), so a ship keeps one look id and `ShipKit.look_for(look,
  owner)` picks the paint. The outpost and the pad hold the Remnant's look id and
  ask. Colours come from the factions in `town_styles.json` (`"locals.band"`),
  so the ships, guards and buildings share one green.
- **The ship repaints with its place**, like the band and the lamps: an
  outpost's ship on `RemnantOutposts.swap`, the pad's interceptor with the town
  (`_repaint_town`). `ShipKit.repaint` swaps the model under the same node, so the
  berth, the hull and the parking stay put (and a stolen ship stays yours).

## 2026-11-01 — Places repaint for whoever holds them (issue #393)

- **Repaint the materials in place, never rebuild the meshes.** The Remnant's
  red marks (the barracks' bands, the gate towers, the lintel, the wall, the
  watchtower banners, an outpost's band, door frame and lamps) are made through
  `LookMaterials.faction_*`, which remembers each material and its role, and
  `repaint(owner, group)` sets the colour on the material the meshes already
  share. Alternative: re-dress the barracks and the outposts on a swap.
  Rejected: the town's buildings are batched into MultiMeshes and the swap
  happens out of sight anyway; a parameter change is free and cannot leave a
  half-built block.
- **The town is one group, each outpost its own.** The town follows the
  barracks' owner with the guard swap (`_locals_take_barracks`,
  `_return_town_remnant`); an outpost follows `RemnantOutposts.swap`. An
  outpost's flats are duplicated out of the shared cache so one outpost can be
  green while the next is red.
- **Colours are data by role** (`content/look/town_styles.json` `factions`:
  `band`, `wall`, `mark`, `lamp`), so the holo table or the F1 screen can read
  the same two colours later. The locals' guard is the trooper kit recoloured
  (`guard:locals`: bone plate, green trim), not white: the art direction keeps
  white armour out.

## 2026-11-01 — A story save and a free roam save, side by side

- **One file per mode** (`SaveSlots`: `save_story.json`, `save_freeplay.json`),
  not one file with two worlds in it. Each file stays the same SaveSystem v3
  shape, so nothing that reads a save had to change. Alternative: numbered
  slots. Rejected: the player asked for exactly story and free roam, and the
  mode is already in the save.
- **A switch is a launch.** `SaveSlots.fresh_launch()` puts back everything a run
  keeps across town reloads (GameFlow's planet, flown ship and resume, the free
  roam tweaks, the F11 town layout, T-89's hello), then the other save's world is
  loaded *before* the town reloads, so every part of the build sees the right
  mode. The town being left saves first, then stops saving (`autosave` off), so
  its exit cannot write the next game into its file.
- **The outfit and the names go with the save.** The outfit file is per slot.
  (Since issue #834 a new game rolls new people and ship names; places keep theirs.)
- **The old `save.json` is copied, not moved,** into the slot its mode says, once
  (the pick file marks it done). Builds from before the slots, in other
  worktrees, keep finding it.

## 2026-11-01 — The barracks change hands back and forth

- **Dead troopers at the barracks stay dead once the fleet is beaten.** The
  town's troopers came back after 60 s, so the locals could never win the
  barracks by fighting for it. A tally per post in `WorldState.control`
  (`remnant_dead`, like the locals' `barracks_dead`) and no respawn after the
  fleet is beaten make "kill them all" possible and keep it over a reload.
  Alternative: pause the respawn only while you are fighting there. Rejected:
  leaving and coming back would undo the fight.
- **The swap waits until you can't see the barracks.** Same idea as the
  outposts (`RemnantOutposts._tick_control`), but stricter: the locals don't
  walk in after `move_in_s` while you watch. The first look at load is free,
  so a save loads with the right side already there.
- **Driven off, the Remnant come back only through the barracks.** The
  player's choice: no slow return on their own. Killing every local guard at
  the barracks clears `remnant_driven_off`, and the locals' outposts start
  again from a full hold so they don't all fall on the next tick.

## 2026-10-31 — AI characters off by default; the cloud picks its provider from the key (issue #328)

- **AI characters are one switch, off on a fresh install** (`ai_enabled` in
  `content/core/llm/defaults.json`). Off, `LLMService.active_chain()` is empty, no
  health checks run and the sidecar never starts, so the town makes no network
  call and every turn is canned at once. It is a flag beside `mode`, not a sixth
  mode, so the player's choice of local / ollama / cloud survives turning it off
  and on. Alternative: an "off" mode. Rejected: switching back on would have to
  remember the mode it replaced.
- **The story never needs a model.** Every AI character gets a topic menu built
  from `content/core/npcs/topics.json` and their card's canned lines, which already
  read real `WorldState`. Card hints carry an authored `line`, added after the
  three-sentence cap. The general's pit meeting and the dark master's offer reach
  their verdicts after `turns_offline` written lines. `tests/test_ai_off.gut.gd`
  plays land → free with a spy provider that must never be asked anything.
- **Local models warm in the background, and player turns skip them meanwhile.**
  `LLMService.warm()` sends a one-token request (Ollama loads its model on the
  first one) with a long timeout. Until it answers, that provider is out of the
  chain, so the player's turn goes to the next provider or is canned now, and the
  next turn tries again. Alternative: let the player's turn wait on the load.
  Rejected: a 30B model can take far longer to load than anyone waits at a bar,
  and cutting the request off on a timeout can stop the load. `gen.give_up_ms`
  still caps any turn with no first word.
- **A turn with nothing to try finishes next frame, not inside `chat()`.** Before,
  an empty chain called `finished` before the caller had stored the turn id, so the
  brain (and F10 Test) never heard back. The brain now answers canned straight
  away when the chain is empty.
- **The cloud key picks its provider** (`key_presets`: `sk-ant-` → Anthropic,
  `sk-or-` → OpenRouter) unless the player set the URL or type by hand. Why: a
  stored Anthropic key was being sent to the OpenRouter profile, which was also
  switched off, so cloud never answered. The cloud profile is now on by default
  (it still needs a key, and the whole AI is off until the player says).

## 2026-10-31 — Divergent endings: the Remnant can be gone and still your friends (issue #303)

- **"Gone" and "hostile" are two questions now.** `Story.remnant_gone()` (the
  fleet is beaten: the town garrison leaves, the general wears the desert
  armour, the barracks go to the locals) and `Story.remnant_hostile()` (gone,
  and you did not swear the dark master's oath: fighters, outposts and droids
  shoot on sight). Alternative: keep one predicate and special-case the oath at
  each call site. Rejected: the barracks owner needs "gone" while the troopers
  need "hostile", and the two would drift apart.
- **The fleet is beaten at the general's death, not at the end card.** The
  locals have to hold the barracks while the oath is open (their guards are its
  target), so the `debrief` chapter starts with the Remnant already gone. Free
  roam does the same in `WorldState.on_cruiser_taken`.
- **The town changes hands on a world rule, not on the pact.** Every local guard
  on the barracks posts dead (saved per post in `WorldState.control`) hands the
  town to the Remnant in any mode; the oath only decides whether they come back
  friendly and whether it ends the story. Alternative: a pact-only scripted
  takeover. Rejected: the free-roam game is meant to diverge the same way.
- **The dark master is driven by his own node, not a garrison.** A sword fighter
  does not fit GuardBrain (cover, bursts, aim). DarkMasterPost moves his NpcBody
  with a small pure brain (BladeFighter) the way NativesDirector runs the
  nomads' melee; NpcBody only gained a damage hook (deflect/parry), a held pose
  and a held sword.
- **Checkpoint saves.** `WorldState.checkpoint(why)` runs the hooks the town's
  ConversationHost (which owns the save) registers. Before this the game only
  saved when a talk ended or the scene closed, so a crash after the general's
  death lost it.

## 2026-10-30 — The Remnant cruiser is part of the home planet's map (issue #193)

- **Not a planet of its own.** The cruiser is a landmark of the home world
  (`kind: "cruiser"` in `content/core/worlds/port_desert.json`), like the wreck:
  its boxes go into the ship's WorldGround, its look and crew are a node in the
  home town scene (RemnantCruiser), and its data is one file
  (`content/core/cruiser/remnant_cruiser.json`). Alternative: a new planet type
  with its own scene and a space.handoff, as the asteroid has. Rejected: a
  planet's scene is a town (TownGen, a cantina, an Oda, a ball of terrain), and
  the cruiser has none of that; and a handoff ends a running space fight, while
  Oda's job is a fight on the way up that you can run from straight into the
  bay. In one scene the escort, the flight across and the landing are one sky.
  The cost (a 690 m ship in the home scene) is kept small: its parts merge into a
  dozen meshes, its crew is built only when you come within 2.6 km, and they
  sleep when you are not near them.
- **Level with the port, not with the ground under it.** It hangs 75 degrees
  round the ball, where "up" is nearly sideways to the port's. Its decks are
  square to world up instead, and a gravity zone (PlanetSphere.gravity_zones)
  makes up world up aboard. The crew's walking, eyes, aim and paths (NpcBody,
  NpcLocomotion, Perception, TownNav) all assume up is close to world up, as it
  is round the port; aboard it is exactly that, so all of it works unchanged.
  Alternative: the cruiser level with the ground below it and every NPC system
  made frame-aware. Rejected for now: dozens of world-up assumptions, for a ship
  in orbit, which can hold any attitude it likes.
- **Hidden by the curve.** 7 km up (4.6 at first) over a point 6.5 km east along the ground,
  the line from the port to it passes through the ball: you cannot see it from
  town, and it is plain to see from space.

## 2026-10-30 — A shooter's feedback in the ship (issue #181)

- **The cockpit is painted, not modelled.** CockpitView draws the canopy tint, two
  struts and the dash (with its instruments) on a CanvasLayer. The cockpit camera
  is locked to the ship, so a flat frame never moves against the view, exactly as a
  model would not; it needs no per-ship geometry, so one cockpit fits every ship,
  and the instruments are plain 2D drawing that headless tests can call.
  Alternative: a 3D cockpit mesh on the camera with SubViewport textures for the
  dials. Rejected: a model per ship size (or one that clips through big ships),
  extra viewports to render, and nothing gained while the camera cannot look round.
- **Hits on ships count only when the owner took them.** ShipHull now carries the
  same `damage_usec` stamp and `dead` flag NPCs do, set by its owner (ShipPilot for
  parked ships, AtmoFighter for the interceptor), so HitFeedback can tell a hit that
  hurt from one shrugged off. Before, any bolt on any hull counted. In space the
  director already reports its hits and kills, so those drive the marker directly
  (HitFeedback.confirm).
- **Bursts report what they caught** (bolt.gd `on_splash`), so strafing troopers
  shows a marker even when the bolt lands beside them, not on them.

## 2026-10-27 — Dead droids across the home planet (issue #93)

- **Seed a field once, then replenish slowly.** The home ball starts with eight
  saved wrecks and can hold twelve; later finds keep the existing timed chance.
  Flat worlds retain their old three-wreck ring. Alternatives: only raise the
  timer chance (a new game would still start empty) or seed every scene load
  (fixed wrecks would immediately be replaced). The initial field is sampled by
  spherical area, kept 900 m from town and 500 m apart along the surface, then
  checked against WorldGround's buildings and landforms.
- **Place against WorldGround, not the flat height callback.** A wreck's stored
  position is the spherical ground point and its body is aligned to local up.
  This uses the same surface and tangent frame as the ship and living droids;
  flat worlds continue using their existing height callback and placement.

## 2026-10-27 — Finer far-planet sand (issue #93)

- **64 samples per far chunk, with the chunk layout and terrain unchanged.** The
  whole-ball mesh previously used 4 chunks per cube-face side and 48 cells per
  chunk side. Raising only the latter to 64 reduces far-cell spacing by 25% while
  retaining 96 chunks, their matching borders, the same `PlanetSphere.elevation`
  source and radial `radius + elevation` placement. Near and mid meshes, their
  colliders, and map scale are untouched. Alternative: more chunks, which would
  also raise draw calls; or a larger mid ring, which does not improve the far
  silhouette. Rejected for this coarse-horizon item.
- **Bounded cost:** far vertex and index counts rise about 1.8x (roughly 221k to
  393k vertices and 1.27M to 2.29M indices across the ball); the packed vertex,
  normal and index arrays total about 10.4 MB to 18.6 MB before engine/GPU copies.
  The same 96 chunks are still generated in parallel at load, so far-mesh CPU work
  also rises about 1.8x; no recurring rebuild or collision work is added. The
  focused sphere test checks the chunk vertex budget, finer spacing and radial
  height agreement.

## 2026-10-27 — New player, guard and cantina owner art, built like the locals (issue #79)

- **Do not run the full test suite.** We are not going to run this because it takes way too long, and the human builders can test if it matters for gameplay faster than the tests can run. Instead, run a small baseline tests and smoke tests (e.g. app loads, new feature seems to work), if it seems to pass, open the PR and tell them **how** to test it.
- **Costumes come from the concept sheets now.** Each is one Hyper3D generation
  from its sheet's front and back views plus a prompt, rigged with the human
  template and fitted onto the kit's base body, so all three are cut at the same
  neck and waist seams and every head, upper body and lower body mixes. The prompts
  ask for a collar ring and a thick belt at those seams and an A-pose with space
  under the arms. Alternative: prompt only (#48). Rejected: the owner wanted the
  concepts' looks, and the references were followed closely.
- **The guard is the simple white run, baked grey.** A gunmetal re-run came back
  too detailed for the game's look. The fit recolours the white armour to gunmetal
  (`recolor` in `dress`), so the plain guard is grey and its colours start from
  there.
- **The cantina owner's legs are a separate piece.** Her tunic came back
  mid-thigh with no body under it, so a cut at the belt left a hole. The hem goes
  to her upper body by colour (`move`, pushed out a little so the legs stay under
  it); its back half is dropped (`drop_back`), since it did not render well behind
  her, so it hangs in front like a tattered apron. Her legs are a prompt-only generation (skin-tight leather trousers,
  boots) fitted into the legs slot. Alternative: fill the gap with the base body's
  hips in her trouser colour. Rejected: it read as a flat patch.
- **Outfits keep their own Hyper3D weights.** Copying each vertex's weights from
  the nearest base-body vertex gave belt pouches and the owner's apron hand and
  forearm weights (the hands hang beside the hips in the A-pose), so they
  stretched after the arms when running. Each outfit was rigged with the same
  human template, so its own weights are kept, bones matched by name
  (`own_weights`); the copied weights only decide the cut.
- **Accents get their own tolerance.** A colour variant's swap can carry its own
  tolerance and brightness floor (`recolor_fitted.gd`): a saturated red spreads
  further in chroma than a grey, and its dark folds sit under the floor that keeps
  the black undersuit out of the grey swap.

## 2026-10-27 — P1, the planet generator (issue #45)

- **A planet is data, and so is its town.** A config file becomes a town layout
  in the port's own format (boxes, markers, routes, zones), a world dict and a
  style. The town scene builds whatever `GameFlow.planet()` says. Travel reloads
  the same scene as another planet. Alternative: a scene per planet. Rejected:
  every new planet would be a scene plus wiring, and the issue asks for "mostly
  boilerplate with configurations".
- **Generate in the port's conventions, not a new format.** TownGen emits the
  cantina's ids, the pad's `ship` box, the gate markers, the market's stall pairs
  and the residential zone names the decor already understands. The validator,
  decor, bar, garrison, townsfolk, nav and ship pilot needed no new code paths for
  generated towns. The port stays hand-built: its planet config names
  `port_town` and `port_desert`.
- **Size is area, not a building count.** The area inside the walls is
  (size / 50) ^ 2.32 of the port's, so 100 is 5x. Counts of guards, stalls,
  residents and bays scale with that area. The minimums make size 1 the issue's
  "cantina, one guard at the door, one merchant out back". Layout is blocks along
  a main street, then a lot grid that keeps a lane clear of every block, so towns
  are valid by construction. All 100 sizes are tested.
- **Styles restyle materials, not buildings.** Every town material is made by
  LookMaterials, so the style is a filter there: walls, bands, paving, hull metal,
  props and cloth. Plaster and hull shaders gained finish settings (metallic,
  roughness), with defaults that leave the port as it was. Metal styles draw walls
  with the hull shader. Free words go through a small vocabulary (colours, shades,
  finishes, materials) in data. Alternative: per-building style variants.
  Rejected: every new style would mean touching every building.
- **Platforms instead of terrain for element worlds.** Water, lava, gas and
  asteroids put the town on a deck with a hull underneath, so nothing can fall
  through.
  - The glass rises from the existing perimeter walls and is solid to the player
    and to ships through WorldGround. The gate's shield has no collision.
  - The deck's own fall replaces the fall guard: fade, a line, wake by the bay,
    nothing taken.
  - The ship's ground over the void is the surface far below, and it may only land
    on the town's floors.
- **Neighbours are where their config says.** A planet's `at` is where it hangs
  in its `near` planet's sky. The way back is computed from the same numbers, so
  one line places both directions. Flying within a body's radius plus 400 m
  travels. The ship you flew is parked on the other planet's pad, and its twin bay
  in the port is skipped, so you never see two of one ship.
- **The station's owner is a variant, not a new model.** Character archetypes can
  name a `base` and list only what differs. A `tint` on the model multiplies every
  surface colour and swaps the glow colour, so Ilka is Oda's rig and mesh with
  copied, tinted materials.
## 2026-10-27 — Gear and droid models, ragdoll deaths (issue #25)

- **Rodin text mode, two rounds, picks reviewed on a sheet.** The first round's
  prompts were long and detailed. Rodin drifted toward familiar archetypes (a red
  sniper rifle, a quadcopter, a wheeled rover, a generic android). Round two used
  shorter prompts that lead with the silhouette and the main colour. The owner picked
  round 2 for the rifle and the floating and cargo droids, and round 1 for the
  assassin droid. Every id is in `content/look/gear_models.json`; rejected sources
  were deleted and can be fetched again from Hyper3D Mine.
- **Pistol, jetpack and cargo case came later, in the same short style.** The
  first pistol was a plain real-world revolver and the first jetpack a diving rig on
  wheels; the second tries were kept. The jetpack keeps the kit's flames
  (`flames_at`), so a model never flies without them.
- **The assassin is rigged by Hyper3D, not by the kit.** The human template rig
  plus four stock clips (Walking, Running, OffensiveIdle, StandingDeathBackward01)
  came with the model. Walk and run are made in-place at load (the root bone keeps
  only its bob), because the controller moves the droid. The eye and muzzle ride
  the head and hand bones. Alternative: retarget the CharacterKit animator onto it,
  as the guards do. Rejected: the droid has no kit joints, and stock clips were one call.
- **The fused pistol is cut out, not regenerated.** The owner's pick was generated
  holding a gun. Prep drops right-hand triangles further than 0.16 m from the
  wrist (`cut`), and DroidKit pins the pistol model to the hand bone. Its place in
  the bone's frame (`carry.bone_local`) was solved so it sits level and forward
  in the idle clip. Alternative: a new generation without the gun. Rejected: text
  mode would not give the same droid back. T-89 uses the same model without the
  pistol, and the extra HappyIdle clip from a second rigging run as his idle.
- **Droids follow with a leash.** A droid starts closing the gap only once the
  player is `leash` metres away, and stops inside `settle` of its slot. Before, it
  chased its slot every frame, so any step the player took moved every droid.
- **One cargo case model for every cargo.** It is a 1 m cube in prep, and each look
  stretches it to its own width, height and depth and tints it toward its shell
  colour. Alternative: a model per cargo. Rejected: four generations for what is a
  size and a colour.
- **The energy sword stays code-built.** Four attempts failed: an ornate fantasy
  sword, three crossed katanas, a scissor-like hilt, and a hammer with a stub of
  light. Text mode cannot hold a long, thin, two-material object. Alternatives were
  agentic mode fed renders of the current sword, or more text prompts. The owner
  chose to keep the procedural sword, which already ignites a yellow laser blade.
- **Droids tint one model per kind.** The variant's body colour multiplies the
  model's albedo (`look.tint`). The cargo droid came out yellow, so prep washes its
  texture toward grey first (`desaturate`). Glowing eyes and the muzzle are placed
  from data, so `set_awake`, wrecks and the guns did not change. Alternative: one
  generation per variant. Rejected: eight more models for a colour change.
- **A point-mass ragdoll on the kit joints, not PhysicalBone3D.** Characters are a
  CharacterKit joint hierarchy (a SkinnedBody copies it onto the rig each frame).
  So a Verlet sim of 21 particles, with bone-length links, two rigid torso blocks,
  hinge and reach limits and one ray per particle against the world, writes joint
  rotations, and primitive and skinned bodies fall the same. Alternative: Godot's
  PhysicalBone3D. Rejected: it needs a Skeleton3D under every body, and the
  primitives have none. It would also be a second pose source fighting the
  animator, and getting up would mean blending back from bone poses.
- **The kick comes from the shooter.** Bolts already pass their shooter
  (`apply_damage_from`). The player body now records where hits come from too, so a
  knocked-out player falls away from the guard who shot them.
- **The dead drop their rifle as a real rigid body** (`Ragdoll.drop`). It is frozen
  after 20 s so the town does not keep simulating it.

## 2026-10-27 — The port's fleet: every parked ship is flyable (issue #43)

- **Agentic models for the interceptor and speeder.** Hyper3D's agentic (n-gon) mode,
  fed orthographic crops of the old stand-ins, gave clean, minimal hard-surface models that
  keep the originals' silhouettes. Alternatives tried:
  - Rodin high-poly with the same references copied the primitive boxes as they were.
  - Rodin text-only drifted toward real-world jets, and a speeder with wheels.

  The freighter, courier and gunship are Rodin text-only picks, after one retry each to
  fix the shape. Runner-ups are kept in `assets/vehicles/source/` (listed in
  `content/look/vehicle_models.json`), which carries a `.gdignore`, so Godot does not
  import them.
- **No copy of a film ship.** The issue's saucer spec described one franchise ship
  feature for feature. ART_DIRECTION pillar 6 rules out franchise silhouettes, so the
  freighter keeps the idea (an industrial disc, sensor dish, turret, blue engine glow)
  and drops the signature parts: the twin front mandibles and the side-mounted
  cockpit. Bolts stay cyan for the player's side, not red: in ART_DIRECTION, red-orange
  means remnant fire.
- **Berths, not a ship picker.** `ShipPilot` keeps one `AtmoFlight` and swaps which
  berth it drives when you board another parked ship: its data, model, hull and home
  bay. Alternative: an `AtmoFlight` per ship. Rejected: only one ship flies at a time,
  and the others only need a hull to bump into. The space fight takes the boarded
  ship's id (`SpaceFight.begin(player_ship)`), so the ship you take up is the ship
  that fights.
- **Shift is a per-ship ability on the boost meter.** `flight.ability.kind` is one of:
  - `boost`: as before.
  - `drift`: velocity is held along the old heading while the nose turns faster.
  - `brake`: speed bleeds toward `brake_speed`, never under `min_speed`, while the ship turns faster.

  They live in `FlightModel`, so atmosphere flight, the dogfight and the AI share one
  rule. Alternative: abilities in `ShipPilot`. Rejected: the space fight would not
  see them.
- **Blaster power is one multiplier.** `blaster_power` scales every bolt's damage in
  `ShipLoadout`, so a ship's punch is one number, and guns stay shared weapon data.
## 2026-10-27 — The player and the guards wear pieces of one kit (issue #48)

- **One base body sets the skeleton and the seams.** A featureless mannequin
  (Hyper3D Rodin, rigged with the human template) is split once into head, torso
  and legs. Every costume is fitted onto it, and each vertex takes the bone weights
  and the part of the nearest mannequin vertex (`fit_parts.gd`, `dress`), so every
  outfit is cut in the same places and pieces mix freely.
- **Costumes are generated from a prompt alone, then re-posed.** Reference images
  win over the prompt: renders of the mannequin, even tinted, came back as the bare
  mannequin. So each costume is a prompt-only whole character, rigged with the same
  template, and its arms and legs are turned to the mannequin's rest pose before
  fitting. Alternative: generate each piece separately from crops of the mannequin.
  Rejected: separate pieces did not meet at the seams and kept their own style.
- **Cleanup is in the config, not by hand.** `trim_top` and `trim_below` drop
  stray triangles (a scarf poking above the collar, armour hanging between the
  hands), and a piece can be replaced on its own (the player's head was regenerated
  alone and fitted into the old head's bounds).
- **Colours are recoloured textures, like the locals'.** One texture per outfit,
  so a variant is written once and fits all its pieces; a piece with its own
  texture (the player's head) has its own variants, looked up first.
## 2026-10-27 — The sound library and the music (issue #16)

- **One static library, `Sound`, lazy like GameFlow (no autoload).** The first call
  puts one node under the tree root, so it outlives `change_scene_to_file()` and the
  music does not restart on a launch or a landing. Callers say `Sound.play(key, at)`,
  `Sound.loop(key, parent)`, `Sound.battle()`, `Sound.set_space(on)`. Alternative:
  an autoload. Rejected: the project keeps nothing running that no scene asked for,
  and the lazy node needs no project setting.
- **Existing sounds stay where they were.** The blade, guns, steps and NPC sounds
  keep their own players and data files; they only moved onto the SFX bus. The new
  library covers what had no sound. Alternative: move every sound into
  `content/look/sound.json`. Not worth the churn for this issue.
- **Two buses (`default_bus_layout.tres`): Music and SFX.** The F11 panel sets each;
  saved in `user://settings/sound.cfg`. Voices (Kokoro) stay on Master.
- **Synthesized, not downloaded.** Every new effect is made by
  `tools/audio/make_game_sfx.py` (standard library only, no numpy), like the blade
  and NPC sounds before it: nothing to license, nothing to attribute, and re-runnable.
  The free libraries the issue lists (Kenney, Sonniss, 99Sounds, ...) stay an option
  for a later pass if a sound needs more than synthesis gives.
- **Music is free tracks from Pixabay** (https://pixabay.com/music/, the Pixabay
  Content License: free to use, no attribution needed), downloaded by the owner
  (Ambient1-3, Battle, Space),
  loudness-matched and re-encoded to 160 kb/s MP3 by `tools/audio/rip_music.sh`
  (this machine's ffmpeg has no Vorbis encoder; Godot loops MP3 natively).
- **Battle music is triggered by an NPC's shot, not by alarm state.** Every NPC that
  fires only fires at the player (locals and troopers ignore each other), so
  `NpcBody.fire_at` calls `Sound.battle()`. The track starts and loops at 30 s.
  Priority: space > battle > ambient.
- **Coin sounds watch `WorldState.credits`** each frame instead of hooking every
  place credits change (jobs, bribes, payouts, vendors, the pit's fine). One
  check catches all of them, including ones added later.
- **Dogfight shots became events.** `dogfight.gd` adds `shot` events (and a position
  on `missile`), and `DogfightView.on_event` plays them, so the stand-alone space
  scene and the fight in the town's sky sound the same.

## 2026-10-27 — Space is the town's own sky (issue #46)

(Amended by issue #573: near a planet, space is still its sky and the fights stay
there; between planets, past every bubble, it is open space, its own place.)

- **One scene, not two.** The space fight runs inside the town scene (`SpaceFight`,
  the same pure `dogfight.gd` director) instead of `change_scene_to_file` to
  `dogfight_demo.tscn` and back. Alternative: keep two scenes and hide the load
  (a loading screen, or background-loading the next scene). Rejected: it still
  throws away the town's state, and you cannot come down where you went up
  without re-creating the whole port.
- **The fight flies your ship while it runs.** On reaching space the director's
  player ship takes the town ship's transform and speed; each frame ShipPilot
  copies it back onto the AtmoFlight model, so the parked model, chase camera, sky
  and HUD need no second path. Alternative: one flight model for both. Rejected
  for now: the atmosphere and space blocks of each ship are tuned separately.
- **The encounter is placed, not re-authored.** `SpaceFight.placed()` moves the
  encounter's spawns onto the ship and turns them by its heading; `Dogfight` got a
  `wave_yaw` so waves arrive ahead. Encounter JSON is unchanged.
- **The stand-alone space scene stays.** `dogfight_demo.tscn` still runs on its own
  (F6, the M10 trace, review renders), and the GameFlow pad launch still works for
  a quick-launch pad. Only the town ship stopped using it.
- **Detail by altitude, from data.** The lag was most likely SDFGI: it rebuilds its
  cascades as the camera moves, and a ship moves hundreds of metres a second. Tiers
  in the world JSON switch render features off (through `LookEnvironment`, so the
  L key cannot bring them back mid-flight) and hide and pause node groups. The
  thresholds are first guesses, to tune on the Mac.
- **A smaller planet, the same desert.** Planet radius halved and the skirt cut at
  the horizon. The 6 km desert was kept: two mesas sit near its edge, and the
  flight and walking traces use it.

## 2026-10-26 — Locals are mix-and-match: one model, three parts, six colours

- **One rigged model, split in prep.** Generated with Hyper3D Rodin from a prompt
  (sand head scarf, goggles with black lenses, no face; loose linen shirt and
  trousers), rigged with the human template, then cut by `prep_character.gd`'s new
  `split` step into `head`, `torso` and `legs` meshes on the same skeleton. The
  cut is by height (collar, belt top), with the arm bones keeping the gloves on the
  torso. Alternative: generate each part separately, or Rodin's BANG part splitter.
  Rejected: separate generations would not meet at the seams, and BANG's parts
  lose the rig.
- **Colours are recoloured textures, not generations.** All parts share one
  texture, so `tools/look/recolor_parts.gd` writes one recoloured copy per colour
  (cloth only: dark texels such as the lenses, belt, gloves and boots stay) and any
  colour fits any part. Six colours (sand, darker, lighter, blue, red, yellow) on
  three parts make 216 locals. A new colour is a line in `character_models.json`
  plus a rerun; a new part list is a line in `characters.json`. Alternative: a
  tint shader at runtime. Rejected for now: the request was for edited files, and a
  texture keeps the stitching and shading the generator painted.
- **`CharacterKit.build()` picks the outfit.** Random per part from the kit's
  `rng`, or fixed with the new `outfit` argument; the choice is the body's
  `outfit` meta. Materials are shared per colour, so a crowd costs six materials.
- **Known gaps.** The staff and woven pack of the old primitive local are gone
  with the primitives (the model has neither). The goggle frames take the head's
  colour, and the foot wraps take the legs' colour.

## 2026-10-26 — N1, the naming system (issue #15)

- **One engine, many kinds, all data.** A kind is a weighted list of templates
  over word lists, shared rules and made-up words. People, callsigns, ships,
  equipment, makers, towns, planets, moons and stars are all just kinds in
  `content/core/names/kinds.json`. Alternative: a generator per thing -- rejected,
  because the issue asked for one engine, and a new kind of name is a JSON entry.
- **Deterministic, keyed, then checked.** The seed is a hash of (world seed, kind,
  the thing's stable key, attempt), using FNV-1a, which is stable on every machine,
  unlike String.hash(). The same thing gets the same name across scenes and new
  games. A clash re-rolls with the next attempt, so even the re-roll is
  repeatable. Alternative: random names saved once -- rejected, because the issue
  asked for a deterministic process, and a seed is something a save can carry.
- **"Elegant yet complicated but not complex."** The grammar has seven tokens and
  no conditions. The variety comes from the library's size and from tongues:
  per-culture sound tables that build words syllable by syllable, with a
  vowel-run cap and banned clusters to keep them pronounceable.
- **Original words, not another game's.** The issue suggested training on a
  shooter's NPC names. That is franchise IP, and the repo must stay IP-neutral.
  The library is written in that spirit instead. Franchise names are blocked as
  whole words (`name_terms` in the IP blocklist, beside the substring `terms`), so
  "Han" is out but "Hanna" is fine.
- **Data says how a thing is named.** A `naming` block on a soldier, ship, item or
  world picks the kind, the title list and the callsign. `NameHooks` is the one
  place spawners call. Titles are picked deterministically from the key, not
  generated, so they never use up a name.
- **The book lives in WorldState and is saved.** Names, the labels as shown and
  the world seed go into the save. Authored names (the bartender's) are reserved up
  front.
- **The library has a source script.** `tools/names/lexicon_source.py` holds the
  word lists as plain space-separated text, which is easier to grow than JSON
  arrays. It writes the JSON the game reads. Both are committed.

## 2026-10-26 — Oda wears a rigged model with a gas mask and glowing goggles

- **The body comes from the concept's back view only.** Given the front and side
  views, Rodin copied the concept's cloth face wrap and ignored the prompt's gas
  mask. A text-only run made a good mask on the wrong outfit (khaki hazmat). The
  back view plus a prompt kept the outfit (hood, long scarf tail, dark jacket, belt
  and pouches) and left the face free.
- **The gas mask is a separate Rodin prop welded on in prep.** A new `attach` step
  in `tools/look/prep_character.gd` scales and places the prop, skins it all to
  `Head`, and cuts the parts we don't want: the mannequin bust the generator put
  inside the mask and the straps that poked through the hood. It stays one .glb, so
  the game code doesn't change. Alternative: hang the mask on the head joint at
  runtime. That would put a second model on every scene that builds her.
- **The goggles glow from flat emissive discs over the lenses.** The prop's lenses
  were clear glass with a face behind them; the discs hide that face and give the
  yellow cyborg eyes.
- **Decimated in prep.** These were Rodin's high tier (500k triangles each; the
  first export was 110 MB, over GitHub's file limit). A `decimate` step keeps
  meshoptimizer's coarsest LOD above a target: body 125k, mask 44k, 35 MB. The next
  body LOD (~42k) collapsed the top of the hood, so she stays heavier than the
  smuggler (26k). She is one NPC behind a counter.
- **BartenderNPC syncs the skin every frame** after its IK, as the player does.
- **Known gap: the apron.** The model wears a long split coat; the concept's
  bib apron didn't come through. Left as is for review.
## 2026-10-26 — The smuggler is regenerated without a jetpack

- **Flattening the concept's jetpack did not hold up in game.** The pressed-flat
  plate z-fought the coat and showed as blotchy patches on the upper back.
- **Regenerated from a front render of the first model.** The jetpack cannot be
  seen from the front, so Hyper3D modelled a plain coat back, and the look stayed
  the same. Alternative: hand-model a coat patch. Rejected: a new generation gave a
  real back for the same effort. The prep step no longer flattens anything; the
  arm-weight fix and the goggle glow still apply.
## 2026-10-26 — M15 part 3 (garrison, sound, crouching, smuggling)

- **One alarm for the town, not one per gate.** `TownAlarm` (pure) owns whether
  the garrison is fighting and how it ends (everyone down, fled, downed); the gate
  `Checkpoint` only decides when the gate starts one, and follows the alarm with
  `set_alarm()` (no second bark, no second standing hit). The director became
  `Garrison` (was `GateCheckpoint`) and runs every soldier in town by its
  profile's `role`: gate, sentry, yard.
- **Profiles inherit.** `tower_sentry.json` and `yard_trooper.json` start from
  `gate_guard.json` (`"base"`, merged block by block in `CoreContent.get_soldier`),
  so shared numbers live once.
- **Troopers are leashed.** Without it the barracks pair chased a fleeing player
  out into the desert forever and the alarm never calmed. `chase_leash` (gate 30 m,
  barracks 55 m) caps where a trooper will go in a fight, and the alarm's escape
  distance (40 m from the nearest trooper) sits below what the desert allows past
  the leash. A unit test checks the two numbers agree.
- **The sentry fights from the rim.** From the middle of the 6 m tower top the
  roof edge hides the street both ways (the sentry could not see the player at the
  tower's foot, nor be seen). On the alarm it steps `hold_radius` (2.3 m) toward
  the threat and never further.
- **Sound: stock where there was stock, synthesized where there was not.** The
  Kenney FPS kit (CC0, already in the repo) covers rifles, footsteps and hurt. No
  voice or siren pack was reachable from the build machine (only the game's own
  repo and package registries), so the radio chatter and the klaxon are
  synthesized by `tools/audio/make_npc_sfx.py`, like the blade sounds. No speech
  engine: the line stays on screen. Mapping in `content/look/npc_sounds.json`.
- **Crouch shrinks the player's capsule** (it used to only lower the pose), in
  `character_body.gd` so the guards share it, with a stand-up check so you cannot
  rise into a ceiling. The camera eye drops with it.
- **Contraband is an item flag** (`"contraband": true`), so a new smuggling good
  is a JSON file. A search checks the player's inventory; papers can still turn
  into a spot search, so the papers band is not a free pass; a bribe before the
  search skips it. The fence is an ordinary vendor that buys the `contraband`
  kind at full value.
- **Cover spots are checked against the navmesh a slice a frame.** The town has
  ~2,900 spots now (the barracks troopers fight anywhere), and checking them all on
  the first cover request cost an 88 ms frame.

## 2026-10-26 — M15 part 2 (combat NPCs at the gate)

- **Two brains, two jobs.** `Checkpoint` (pure) decides what the gate does for
  everyone (wave, papers, search, bribe, warn, fight, disengage, remember).
  `GuardBrain` (pure, one per guard) decides how a guard does it. `GateCheckpoint`
  is the director: it reads the bodies and WorldState in, writes commands, the card
  and WorldState out. Alternative: one brain per guard that also owns the gate
  rules -- rejected, two guards would disagree about whether you are cleared.
- **Standing bands, night bribes and fight outcomes are the product owner's**
  (40 / 0 / -1 / -40; one band lower after dark; kill and run costs standing, but
  you can win). The numbers (prices, deltas, timers) are first guesses in the
  profile.
- **The player can be downed.** Without it "you can win" means nothing. Health on
  the player body (`character_body.gd`) with regen, and a `downed` signal that does
  nothing on its own; the checkpoint turns it into a knockout to the pit. Traces
  that are not about guards switch the brains off (`npc_brains = false`), so the
  older traces keep walking through the gate unbothered.
- **Opening burst, then cover.** A warned target gets shot at once, not after the
  guards have jogged to a crate; the cover dance starts after the first burst.
- **Cover comes from the town's boxes** (`CoverPicker`): spots around every box
  tall enough to hide a crouched body, kept only if the box sits between the spot
  and the threat, on the guard's side of the gate, reachable on the navmesh, and
  not claimed by the other guard. `squad_coordinator.gd` is not used: it looks up
  member positions by cover index and never asks whether a spot hides anyone.
- **Two barricades added inside the gate** (`checkpoint_barricade_n/s`, 1.1 m).
  The gate had no cover a guard could use against the desert side, so every fight
  was two guards standing in the open.
- **Crouching shrinks the guard's capsule**, so a bolt aimed over a barricade
  really misses. The player's capsule does not shrink yet (guards aim at a crouched
  player's lower chest instead, which the barricade blocks).
- **No friendly fire.** Bolts now tell the target who fired them
  (`apply_damage_from`); a guard ignores its own faction's bolts.
- **Corners are only cut on level ground.** With combat sprinting, a guard took
  the pit-ramp foot early and walked into the ramp's side ledge (the part 1 bug
  again, by another route). Taking a corner early, or skipping it when stuck, is
  now only allowed where the path stays level.
- **Footsteps.** A guard facing the gate never noticed a player standing behind it
  in the checkpoint. A moving, standing target within ~6 m is now heard
  (crouch-walking is silent), and a calm guard turns to look at what it heard.
- **Barks are de-duplicated on game time**, not wall time (traces run faster than
  real time), so two guards never shout the same line together.

## 2026-10-26 — M15 part 1 (guards on foot: body, pathing, senses)

- **Guards are not LLM driven** (product owner). The bartender stays the only LLM
  NPC; guards get authored barks and choices in part 2.
- **The fighter pattern on foot.** `NpcBody` extends the player's own
  `character_body.gd`: the same CharacterController, capsule and move_and_slide.
  A brain (part 2) writes `command` (go_to, face, sprint, crouch) and the body
  carries it out, exactly as `FighterBrain` writes a command into the flight model
  the player flies. Alternative: a separate NPC mover -- rejected, two movement
  systems drift apart and the AI ends up doing things the player cannot.
- **Navmesh baked at runtime from the box data**, not baked in the editor. The
  town is data (TOWN_PLAN D-rules), so a baked file would go stale the moment a box
  moves. Triangles are generated from the boxes directly (not BoxMesh, which makes
  Godot read geometry back from the GPU). The bake is ~0.3-0.4 s, so it runs on a
  worker thread; NPCs wait for `TownNav.is_ready`.
- **Godot 4.7 quirk: add the region after the async bake.** A NavigationRegion3D
  added empty and given its mesh later was never picked up by the map. The region
  is now created holding the finished mesh, and readiness is "the map says a point
  of our mesh belongs to our region" (the map ticks once for an empty region, so
  "the iteration changed" lied).
- **Blocking boxes are bake obstructions.** Recast sees surfaces, not solids, so
  the floor inside the closed barracks box baked as a walkable island and a
  "nearest point" query could hand a guard a spot inside a building. Every
  blocking kind is a projected obstruction, except a box a marker stands on (the
  watchtower top keeps its floor for the tower post).
- **Climb 0.1 m, not the usual 0.4.** The capsule (r 0.4, 45 degree floor angle)
  rolls over ~0.12 m and treats anything taller as a wall. At 0.4 the mesh let a
  guard step onto the side of the pit ramp near its foot, where it pinned itself
  for good. The bake must describe what the body can really do.
- **Stuck means "no progress along the path", not "did not move".** A running
  guard (6.2 m/s, with the controller's acceleration lag) circled a pit-ramp corner
  forever: it moved plenty, so a movement check never fired. Corners are now taken
  earlier at speed (`corner_lead_s`) and a window with no progress skips the corner
  and repaths.
- **`map_get_path`, not NavigationAgent3D.** Deterministic and testable, one call
  per repath. Cost: no agent avoidance yet (two guards can bump on a narrow path).
  Revisit when squads move together.
- **Senses as a stealth meter.** Awareness 0..1 rises while seen (x2 close to x0.5
  at the edge of sight, x1.6 armed) and decays when not; noticed latches at 1 and
  clears under 0.3 after `forget_s` out of sight. A heard shot raises awareness to
  0.6 and gives a place to look, never the shooter. Rays only while the target is
  in the cone, at `ray_hz`. Alternative: instant binary sight -- rejected, it gives
  the player no window to duck back behind cover.
- **Noises are a static event list** (`NoiseEvents`) with serial ids, like
  WorldState: any system reports, any listener reads, nothing heard twice, no
  wall-clock time in it. Range-practice shots are tagged `shot_range` so a brain
  can shrug them off.

## 2026-10-26 — Every Remnant wears the rigged guard model

- **One model for trooper and commander.** Generated with Hyper3D Rodin from the
  guard concept sheet (front, side and back views), rigged there, and prepped like
  the smuggler (arm weights moved off the cloak and tunic). The two archetypes keep
  their own height, bulk and pose. Alternative: a separate commander model. Not
  needed yet: the concept is a single design.
- **Rigged models are dressed in `CharacterKit.build()`.** Any archetype with a
  `model` in `characters.json` wears it (the player included), and posed NPCs are
  synced once at build. Alternative: each caller dresses its own body, as the player
  did. That would mean every scene learning about skins.
- **The trooper keeps the kit rifle.** The concept's hands are empty, and so is the
  model; the rifle is the game's prop, and the posed hands hold it.
- **Known gap: the visor.** The art direction says to avoid T-visors. The concept
  has one, and the prompt asked for a single slit, but the model still reads as a
  T. Left as is for review.

## 2026-10-26 — The player smuggler gets a rigged model

- **Generated with Hyper3D Rodin from the concept art, then rigged there.** The
  human-template rig is retargeted onto the CharacterKit joints each frame
  (`src/systems/look/skinned_body.gd`), so BodyAnimator, the hand IK, holsters and
  weapons are unchanged. Alternative: swap to imported clips on the new skeleton.
  Rejected for now: the procedural animator and its tests already cover every
  state, and the NPCs still share it.
- **Raw downloads stay untouched; a script makes the game asset.**
  `tools/look/prep_character.gd` reads `content/look/character_models.json`. It
  flattens the concept's jetpack into coat (the game draws the jetpack as an item,
  and there is no coat modelled under it, so deleting it leaves a hole). It moves
  coat weights off the arms (auto-rigging made a raised arm drag a plank of coat),
  and it attaches the separate goggle-glow texture.
- **First person shows the kit's primitive forearms.** The skin is one mesh, so it
  cannot hide everything but the arms; it renders shadow-only instead.
- **Only the player for now.** The beauty-corner smuggler NPC keeps its primitives.

## 2026-10-26 — M14 (fly the ship from the port to space and back)

- **The atmosphere is the town scene, space is the dogfight scene.** The town got a
  world around it and a flyable ship; space stays the M10 scene. The hand-off is at
  the edge of space (8 km), through GameFlow, like the old pad launch. Alternative:
  one continuous scene from the ground to orbit -- rejected for now: two very
  different scales (a 200 m town, 20 km of desert, a 6 km planet sphere in space)
  and large-world precision. Fading at the edge of space hides the cut, and each
  scene keeps what it is good at.
- **Fly over the seamless desert, do not ship a second one.** M14 was first built
  with its own desert (terrain mesh, walkable patch, mesas); the seamless desert
  (PR #17) landed first. M14 now reads it: the ship's ground is
  `DesertTerrain.height_at`, its mesas and hoodoos (from
  `content/look/desert_landforms.json`, same skip rule) are columns the ship hits,
  and the walkable ground is its collider. M14 only adds what it lacks: the planet
  past its 6 km edge, the outpost, and `prefetch()`.
- **The walkable collider follows feet, not ships.** A ship at 300 m/s would drag
  it into a rebuild every frame and a synchronous snap at every edge. So it stops
  following while you are seated, `prefetch()` builds it under a landing ship (or
  at the pad before a tow) with the same per-frame budget, and it follows you
  again when you get out. Landing is allowed only inside the desert (beyond it
  there is nothing to stand on).
- **Same pattern: pure spine, thin node.** `WorldTerrain` (height), `WorldGround`
  (ground under a point, obstacles) and `AtmoFlight` (the ship's states and
  physics) are RefCounted and headless; `ShipPilot`, `WorldScenery` and
  `AltitudeSky` only read keys and draw. The trace flies the ship with the M10
  fighter brain's steering through `set_external_command()`.
- **AtmoFlight wraps the M10 flight model, it does not fork it.** The flight model
  gained `speed_scale` and `accel_scale` (1.0 in space, so the dogfight is
  unchanged). The atmosphere sets them each frame: thin air is faster, nose-up is
  slower. Its own tuning is the ship's new `atmosphere` block.
- **A VTOL fighter, not a plane.** Zero throttle hovers, lift-off is vertical, and
  landing (C) brakes, levels and settles straight down. Alternative: runway landings
  and stalls -- rejected: the pit is the spaceport, and a keyboard plane is hard to
  land. GTA-style flying is the cruise, not the landing.
- **30-40 s to space, tuned and measured.** Space at 8 km; 170 m/s top speed near the
  ground rising to 4x at the edge; 30% speed lost straight up; 8 s of boost. Nose up
  at full throttle: 33 s with boost, 39 s without (measured in the trace and a unit
  test, not just computed). A 45-60 degree climb takes 41-47 s.
- **Ship collision is pure, not physics.** The ship asks `WorldGround` for the ground
  under it and for obstacles (town boxes, landmark cylinders and boxes) every frame.
  That keeps the whole flight headless-provable and cheap. Floors and ramps are
  ground, not obstacles; the town's "ship" box is skipped (it is the parked ship).
- **The parked ship carries its own collision.** A box from the model's bounds rides
  on the ship, solid while parked, off in flight. The pad's static box is retired
  (it would stay behind as an invisible wall when the ship leaves). The town walk
  traces still route around it at the pad.
- **The planet curves past the desert's edge.** From the desert's 6 km edge the
  surface falls away on a 120 km sphere (flat until then, so the sand and the ship's
  ground agree), and a skirt continues it to 100 km. The ship's ground and "altitude" use the same
  curve, so at 7 km you see a curved horizon below black sky. Altitude is measured
  above that curved sea level.
- **The sky is the preset, darkened by altitude.** `AltitudeSky` reads the current
  time-of-day preset and blends its sky colours, cloud cover, fog and volumetric fog
  toward the space values in `content/look/world.json`, and fades in a star field.
  Cycling the lighting still works at any height.
- **Re-entry is player-driven.** Diving at the planet in space comes back any time
  (outcome "left", no payout, if the fight was not won). After a win you get
  `reentry_delay` (25 s) to do it yourself. A lost fighter still returns you on foot
  to the pad (arrival mode "pad"), as in M9.
- **Keys reuse what exists.** E boards and (when landed) gets out; Space takes off
  (it is fire in space); C lands (crouch: "go down"); flight keys are M10's. E is also
  roll right in flight, so it only means "get out" once landed.
- **A jetpack over the wall lands in the dunes**, in the M14 trace too (the fall
  guard itself is the seamless desert's, measured from the ground under you).
## 2026-10-26 — Seamless desert

- **Seat the town on the dunes at its own floor level, not on the beauty corner's
  plinth.** The town's data puts its floor at y = 0 and its gate on open ground;
  the beauty corner's port stands on a 74 m cliff above a basin with no way down.
  Putting the town on the plinth would mean roads down the cliff (unplanned) and a
  rework of every route. So `DesertTerrain` gained a site mode beside the plinth:
  flat sand at the floor around the town, a faint swell, then the open dunes
  (lowered 12 m so the town sits among them, not on a ridge). Plinth mode is
  untouched, so the beauty corner (the art reference) does not change.
- **The footprint comes from the town data, no coordinates in code.** Floor boxes
  at floor level (town and aprons) are the flat area; `bounds` is the walled area;
  floor boxes below it (the pit) are dips. Change the town file and the ground
  follows.
- **Inside the walls the ground sits 12 cm under the paving,** inside the 0.5 m
  floor boxes, so it is never seen and never fights the paving for the same pixels.
  It rises to the floor at the wall line so the sand outside meets the walls.
- **Aprons are hidden, not removed.** The two aprons outside the walls keep their
  boxes and collision (the M9 routes and validator are unchanged) but are not
  drawn, so the terrain's sand, lying exactly at their top, is what you see.
  Alternative: give them the sand material. Rejected: two coplanar surfaces with
  slightly different normals shimmer.
- **The collider dips further than the mesh under the pit** (one collider cell
  more), so the 2 m collider grid never interpolates an invisible slope up inside
  the pit. Tested on every vertex near the pit.
- **A collider that follows the player, rebuilt over several frames.** 512 m square
  at 2 m cells, re-centred when the player is 96 m from its centre, filled at most
  2 ms per frame (about 2.5 s for a full rebuild; the old collider still covers
  160 m ahead) and swapped in whole. 4 ms was tried first: on a busy 2-core box the
  M13 trace's worst frame went from about 6 ms to 30 to 60 ms while a rebuild ran. A teleport past its edge (a rescue, a script)
  rebuilds at once: a one-off hitch beats falling through the world. Alternatives:
  one huge static collider (a 6 km heightmap is 9 million samples), or Terrain3D
  (a plugin and a GDExtension binary to pin, for one terrain). Revisit Terrain3D if
  we start sculpting by hand.
- **The visible terrain stays one static 6 km mesh** (as in the beauty corner). It
  costs about 0.6 s to build at load; the greybox (CI) builds only the collider.
- **Desert on in the greybox too.** It is gameplay (ground), not look. So every
  trace that builds the town walks on the same ground the game has. Landforms are
  look only.
- **The fall guard measures from the ground under the player.** With ground
  outside the walls, flying out is no longer a fall; the old threshold (20 m under
  the lowest floor) would have fired in any deep dune trough. Over the town the
  pit floor still counts.
- **Landforms are a copy of the beauty corner's recipe, driven by data.** The
  beauty corner is not edited, so `DesertLandforms` reads
  `content/look/desert_landforms.json` (same mesas and hoodoos plus two, boulders
  kept 25 m clear of the town). Mesas and hoodoos are solid; boulders are one
  MultiMesh without collision, as before.

## 2026-10-26 — M13 (jetpack, issue #5)

- **Same pattern as M1-M12: pure spine, thin node.** `Jetpack` (fuel + thrust) and
  `Inventory` (own, attach, pick up, sell, buy) are RefCounted and headless;
  `GearController` only places things, reads E and G, and syncs the player node.
  The trace calls the same `interact()` / `toggle_gear()` the keys do.
- **The jetpack is extra lift in the existing controller, not a second movement
  mode.** `CharacterController` gained `lift` (upward acceleration this frame) and
  `max_rise` (a climb cap while lifting); `set_command()` gained an optional
  `jump_held` that defaults to false, so every M1-M12 caller and trace is unchanged.
  Alternative: a separate flying state with its own physics -- rejected because the
  pack only changes vertical speed; walking, collision and air control already work.
- **Tap = jump, hold = fly.** Thrust starts only after jump has been held 0.18 s in
  the air (`kick_in`), so a tap never burns fuel and an ordinary jump feels the same
  with or without the pack. The issue asked for "jump really high by holding".
- **Fuel recharges on the ground only, after a delay.** With an air refill, short
  feathered bursts could hover indefinitely. `recharge_air` is data (0 today) if a
  later pack should allow it. An empty pack needs `min_fuel_to_start` before it will
  relight, so it does not stutter on fumes.
- **Inventory lives in WorldState and is saved inside the world block.** WorldState
  is already static (survives town -> flight -> town) and already saved and loaded
  by the bar. Adding `inventory` to its save means no new save version and no new
  save call sites; an older save loads with an empty inventory.
- **Picking up attaches when the slot is free; buying does too.** One less key
  press for the common case. G is the explicit attach/detach (the issue's
  "attached"). Detached gear stays owned.
- **Selling is real: the vendor keeps what it buys and sells it back.** A sale moves
  the item into the vendor's stock (saved), so selling is not a delete and the item
  can be bought back at `sell_rate`. Prices are `value x rate` from data. Money stays
  in `WorldState.credits` (the bartender's drinks and jobs already use it).
- **Pickups and vendors are placed by town marker + offset.** No coordinates in
  code, and the town file is untouched (its validator and the M9 walk trace are
  unchanged). The jetpack sits at the top of the pit ramp, not in the pit, because
  the ship's launch pad covers the whole pit and also uses E.
- **A fall guard, because the pack can leave the town.** The walls are 6 m; a full
  tank climbs ~17 m; the town has ground only inside the walls. Alternatives: a
  ceiling (kills the point of the pack) or invisible walls (new geometry outside the
  town data). Chosen: if the player drops 20 m below the lowest floor, put them back
  where they last stood on the ground, with a toast.
- **Gameplay and look are separate files, as with ships.** `items/*.json` says how
  the pack behaves; `content/look/items.json` says what it looks like, keyed by a
  `look` id, with a `scene` path for a real model and a stand-in fallback. Flames
  are raked back 20 degrees so the player's long coat does not hide them (found in
  the first review render).
- **The worn pack is mounted from outside the avatar.** `GearController` hangs it on
  the avatar's chest joint and handles first person itself (shadow only, like the
  body), so `player_avatar.gd` is unchanged; open PR #12 rewrites part of that file.

## 2026-10-26 — M11 (body + hand weapons) and M12 (live bartender)

- **One PR for both, by product-owner call.** Order inside it: the bartender pipe
  and brain first (her own stated first priority), body second, weapons third.
- **Procedural animation, not imported clips.** CharacterKit characters are jointed
  (no skinned mesh), and the free CC0 clip libraries (Quaternius UAL 1/2) ship for a
  humanoid skeleton we do not have; retargeting them means a skinned rebuild of
  every character. `BodyAnimator` drives the existing joints with a gait cycle,
  jump/fall/land and crouch, and the kit's two-bone IK puts hands on weapons. Every
  number is tunable in one file and the state machine is unit tested. Alternative
  kept open: if a skinned body arrives, UAL clips drop in behind the same inputs.
- **One body for both cameras.** First person keeps the full body (real feet, real
  shadow) and renders everything except forearms, hands and the weapon as shadow
  only; the chest follows the camera pitch. Alternative was a separate viewmodel
  rig: two things to animate and keep in sync.
- **Free assets: Kenney (CC0 models, in the MIT Starter Kit FPS).** The kit repo is
  reachable from CI-like sandboxes (GitHub); kenney.nl and itch.io are not. Its
  blaster and repeater are retinted at runtime by `weapon_retint.gdshader` (palette
  atlas -> gunmetal ramp + accent) so they read as worn, not toys. Sounds from the
  same kit. The energy sword's sounds are synthesized from scratch
  (`tools/audio/make_blade_sfx.py`), so there is nothing to license.
- **The sword is the duelist's sword.** `CharacterKit.make_energy_sword()` is shared;
  yellow by default, from `energy_blade.json`.
- **Ammo + reload kept (not heat).** M2's tested Weapon state machine already does
  magazines and reloads; switching to heat was churn without a player-facing win.
- **Swap = holster then draw (0.18 s + 0.17 s), retargetable mid-swap.** Pressing the
  weapon already out holsters it. `WeaponHolder` is pure and spam tested.
- **Deflection uses M3's EnergyBlade unchanged.** A block started within 0.18 s of a
  bolt reaching the blade sends it back at its shooter; later blocks absorb it; a live
  swing also deflects. Bolts gained opt-in `shooter`, `sweep` (ray test per step, no
  tunnelling) and `stylize` (glowing streak); the M2 trooper bolts are unchanged.
- **A sanctioned range in the pit.** Shooting there is practice; shooting in the
  street sets `shots_in_street` and costs Remnant standing (once per 45 s). The
  sparring remote only fires stun bolts while your blade is out.
- **Keys 1/2/3 are weapons now;** lighting moved to L (cycle).
- **WorldState is static, like GameFlow (no autoload).** It survives town -> flight
  -> town and is saved (save v2). Systems write facts when they happen; the bartender
  only reads it. Rumors and jobs carry conditions and are shown to her only when true.
- **Jobs on her board are real.** "Thin the orbital patrol" completes when a flight
  is won; "the range bet" when the range record is set. No job exists that the game
  cannot verify.
- **The LLM service is a Node owned by the bar, not an autoload,** for the same reason
  as GameFlow: nothing runs unless the bar exists. Providers are pure request
  builders/parsers; the service streams with HTTPClient polled in `_process`.
- **Anthropic replies via a forced tool and streamed input_json_delta,** which
  concatenates to the same JSON every other provider sends, so parsing is shared.
- **No network retry on malformed JSON.** `ReplyParser` repairs (code fences, chatter,
  plain text) instead; a second round trip costs more latency than it saves.
- **The IP blocklist moved to data** (`content/core/llm/ip_blocklist.json`), shared by
  the CI scan and her runtime output filter. The test reads it.
- **CI proves the real HTTP path** against `tools/llm/mock_llm_server.py` (standard
  library only) when python3 exists: SSE cut at awkward byte offsets, UTF-8 split mid
  character, timeouts, 500s, non-JSON replies, health checks.

## 2026-10-26 — M9 (port town) and the single demo

- **The town is data.** `content/core/locations/port_town.json` holds every box,
  marker, route and zone; `town_layout.gd` is the only reader and validates it with
  the same 8 rules as `docs/town/validate_town.py`. Why: the IP rule (names and
  places live in content only) and tuning without code changes.
- **+X is toward the gate, the desert and the outpost**, matching the M4 streamer,
  which already walks along +X.
- **A sunken landing pit** is the town's landmark and a combat space, and now the
  launch point for flight. **The back gap** in the west wall gives the smuggler a way
  out that avoids the gate.
- **Defaults D6 to D9 kept as planned:** spawn on the pit floor beside the ship;
  trooper posts placed now as markers; the market is atmosphere only; nothing is
  built over the pit.
- **Ramps: no fix needed.** The T5 ramp formula and 0.4 m thickness walked first
  try; no `floor_snap_length` change.
- **Town decor is a visual-only layer.** `town_decor.gd` only sets materials and
  adds lamps and two banners; it never adds collision or touches box data. Market
  and character art are deferred to their own passes; capsules and plain stalls are
  intentional. `use_look = false` gives the plain greybox, which the CI walk trace
  uses so its numbers never depend on art.
- **One demo, not several scenes to pick from.** F5 opens the town. The pad around
  the ship in the pit launches the dogfight; when the fight ends, the player lands
  back beside the ship. Under the hood flight is still its own scene (loaded by
  `GameFlow`), because the dogfight builds a whole different world (space, planet,
  sun); the player never picks a scene. Alternative: build the dogfight inside the
  town scene -- rejected for now: two lighting setups in one tree, and the town would
  keep simulating during flight. Revisit if a seamless take-off is wanted.
- **The beauty corner is back to being only the art reference.** The pad briefly
  lived there; it moved to the town and `beauty_corner.gd` is unchanged from main.
- **The parked ship is the flight model, and its box was resized to fit it.** The
  decor layer builds the pit ship with the same ShipKit and look id the dogfight
  uses (pad encounter, then player ship, then look), so one data change restyles
  both. The planned 24 x 14 x 8 m ship box would have left invisible walls around a
  9 m fighter, so `ship` in `port_town.json` (and the docs copy) is now
  9.4 x 2.7 x 8.2 m. Validator: 0 errors; routes and walk frames unchanged.
- **Pads are data, anchored to town boxes.** `content/core/flow/launch_pads.json`
  names a `town_box` (the ship) and an `arrive_marker` (the spawn); the scene turns
  those into positions, so no coordinates are typed anywhere.

## 2026-10-26 — M10 (starfighter flight and dogfights)

- **Arcade flight, not Newtonian.** The ship always moves along its nose and speed
  eases toward the throttle target. Alternative: full 6-DOF momentum -- rejected for
  the slice: it is harder to fly with a keyboard and harder for the AI. The model is one pure file; a Newtonian variant could replace it behind the same
  `step()`/`set_command()` shape.

- **Same pattern as M1-M8: pure spine, node wraps it.** The flight model, lead solver,
  seeker lock, shield, loadout, projectile field, fighter brain and dogfight director
  are all RefCounted and headless. `ship_node.gd` and `dogfight_demo.gd` only draw and
  read input. That is why the whole fight is provable in CI.

- **The bot flies the player with the same AI as the enemies.** The headless trace
  turns on the player's autopilot (a fighter brain with the ace profile) instead of
  scripting inputs. This is the M5 rule: bot and human share one implementation, so
  the trace proves the real flight model and guns.

- **Ship guns reuse the M2 weapon state machine.** A hardpoint is a `weapon.gd`
  instance, so ship guns get the same rate/mag/reload rules as the hand blasters.
  `mag` + `reload_time` double as a heat limit on cannons. Alternative: a separate
  ship-weapon class -- rejected as a second copy of the same rules. One addition:
  ship weapons start reloading on their own when empty (the hand blaster waits for the
  trigger), because a seeker rack must recharge while the trigger is never pulled.

- **Bolts inherit the shooter's velocity, and the lead solver accounts for it.** A
  fighter at 70 m/s firing 300 m/s bolts would otherwise see its own shots fall behind
  in a chase. The solve runs in the shooter's frame (relative position and velocity).

- **Hits are swept, not sampled.** A bolt travels ~5 m per frame; a fighter is ~3 m
  across. A point-in-sphere check would miss most hits. The projectile field tests the
  frame's travel segment against each hit sphere.

- **Hit spheres, not physics bodies.** Ships and bolts are pure data with a radius,
  not Area3D/RigidBody3D. Alternative: Godot physics -- rejected because it ties the
  fight to the scene tree (no headless proof) and costs more per bolt. Ship-to-ship
  collision is deferred (KNOWN_ISSUES).

- **New data categories use one generic loader path.** `ships`, `pilots` and
  `encounters` load through `_load_category()` from the manifest, the same way
  missions and locations do. Ship guns are ordinary `weapons` entries with a
  `fire_group`. A test builds a new ship, gun, pilot and encounter in `user://` and
  flies it: the "zero code change to add content" rule, proven for flight.

- **Gameplay and look are separate files.** `content/core/ships/*.json` says how a
  ship flies and fights; `content/look/ships.json` says what it looks like, keyed by a
  `look` id. A look is either a `scene` path (any .glb/.tscn, forward -Z, metres) or a
  primitive stand-in from `ship_kit.gd`. A missing model falls back to the stand-in
  so a bad path never makes a ship invisible. This mirrors the character kit:
  stand-ins now, real models later, no gameplay change.

- **AI pilots are data too.** Aim cone, aim error, engage/break/extend distances, and
  the chance to break when hit or when a seeker is launched at them live in
  `content/core/pilots/*.json`. Missile evasion was added after the first trace: with
  seekers that never missed, the player's wingman and then the player died to the
  heavy fighter's rack every run. A break on launch makes seekers dodgeable (they turn
  slower than a fighter), and the trace now shows both hits and misses.

- **The AI is deterministic per seed.** Each brain gets its own seeded RNG (from the
  encounter seed and the ship id), so the trace is reproducible run to run.

- **Glow is off in the space backdrop.** In the Linux software-renderer review stills,
  Godot's glow lifted the black of space to navy whatever blend mode or threshold was
  used. The value is data (`content/look/space.json`); it can be turned back on after
  a check on the Mac.

- **Fixed two CI gaps found while doing this.** The IP scan never read files at the
  top of a scanned folder (missing slash in the path join), and `ci.sh` passed on a
  fresh checkout without running any test (GUT cannot load before an import). Both
  were silent passes, so they are fixed here rather than left.

## 2026-10-25 — M8 (polish pass: bug list, performance report, cross-system trace)

- **The "3-minute gameplay recording" is the manual/recorded path, not a headless
  artifact.** A rendered clip needs a window a CI run does not have. So M8 ships the
  *machine* proof of the same content -- a single cross-system playthrough trace
  (`scenes/m8_playthrough.gd`) and a per-frame performance report -- and hands the human
  a guide (`LAUNCH.md`) to open the game and record the clip. This is the same posture
  as M6/M7 (real inference / real voice / real render are manual + recorded; CI proves
  the behavior deterministically). Alternative: a headless render -- rejected, Godot
  `--headless` has no window and a synthetic render would not prove the *look*, only the
  *behavior*.

- **"No hitch over 50ms" is proven over a whole playthrough, not one frame.** M4 proved
  the streaming budget for the port->desert walk; M8 extends it to a full session that
  interposes every system, and the report's `over_budget=0` + `worst_ms` are the
  measured "no hitch" across that session. The per-frame work is a load-cost figure the
  trace itself accounts for, so the proof stays honest and reproducible.

- **The "bug list" was the one standing artifact; it was a timing mismatch, not a logic
  bug.** GUT's "1 orphan" at exit was a detached test node cleared with
  `queue_free()`, which the engine only honors on the next idle frame -- never, because
  GUT quits immediately. `free()` on a detached node is correct; that change clears the
  orphan. The suite now reports 0.

- **A cross-system integration trace, not more isolated unit tests, is the M8 proof.**
  Each milestone proved its own system; M8's job is to show them *together*. One SceneTree
  run threads movement -> camera -> combat -> squad -> duel -> mission -> voice -> save,
  and a test reads the resulting log. This is what "hangs together end to end" means, and
  it complements (does not replace) the per-milestone traces.

## 2026-10-25 — M7 (voice input: typed default, whisper fallback)

- **Typed is the DEFAULT speech source; whisper is the optional, dependency-bearing
  upgrade.** This deliberately supersedes the M0 assumption that whisper/VAD was the
  primary voice-in pipeline. The product owner's M7 direction: type the speech by
  default (zero dependency, easy) and only wire whisper as a fallback. A speech source
  is dependency-aware (`dependency()` says "none" for typed, "whisper runtime" for
  whisper), and the controller prefers the typed source unless voice is both preferred
  AND the whisper runtime is actually loaded. Alternative: keep whisper primary —
  rejected because it forces an STT model + mic into the default path for no gameplay
  gain and makes the slice harder to ship.

- **One door, the same brain.** The push-to-talk routes every captured request to the
  M6 `bartender.respond()`, so the "text is read but never executed as a command, only
  an allowed model tool may act" guardrail is unchanged. No new code path can move
  world state except through the M6 guardrail.

- **A degraded voice turn is a typed turn, never nothing.** When voice is preferred
  but whisper is absent (the CI case, and any build without the model) or a sample
  transcribes to empty, the controller serves the request through the typed source, so a
  conversation never dead-ends on a missing model. This is the same "graceful null,
  not a crash" posture as M6's Kokoro and Ollama.

- **The whisper runtime is a stand-in that loads only when a model is present**,
  mirroring M6's Ollama client (pure parts tested, I/O part a documented stub). This
  keeps "does the voice path work when wired?" answerable headless while the real
  whisper.cpp + mic capture stays the manual + recorded path.

- **Latency is measured from an injected clock.** The press/release core takes
  start/end ms, so a headless trace records a deterministic per-turn latency — the M7
  "latency measured" requirement — without a mic. Real wall-time timing is the manual
  wiring.

- **GUT/GDScript-4.7 gotchas (carried from M6):** GUT 9.7.1 uses snake-case asserts
  (`assert_true`/`assert_eq`/`assert_gt`/`assert_false`), not Java-style; and
  `Object.has("field")` does not exist in this engine -- use `has_method(...)` for a
  presence guard. Both surfaced in M7 and are noted here so a future test does not redo
  the work.

## 2026-10-25 — M6 (LLM bartender, text + Kokoro voice)

- **The bartender talks to the model through a client interface, not a hardcoded
  model call.** `llm_client.gd` is the contract (`pop_next() -> response or null`);
  `scripted_client` (canned, deterministic) and `ollama_client` (real, local) both
  satisfy it. Alternative: hardcode Ollama into the brain — rejected because it would
  make the conversation untestable headless and lock the brain to one backend. Same
  reasoning as the M1-M4 "pure spine, node wraps it" pattern. Real inference stays a
  manual + recorded check; CI uses the canned client.

- **Text is read but never executed; only a model tool proposal may act on the
  world, and only one in the npc's allowed set.** This is the guardrail the spec asks
  for ("the player's typed text is never a command"). It is enforced in one place
  (`respond()`): the request string is logged/read but no branch acts on it; an
  effect happens only via `_apply_tool`, which refuses any tool not in `allowed_tools`
  (loaded from the npc data entry). A disallowed tool is dropped, so no effect leaks
  into memory.

- **A disallowed tool is ignored, not partially applied.** When the model proposes a
  tool outside the allowed set, the brain zeroes out `tool`/`args` before applying, so
  the conversation can never smuggle an out-of-scope action through. This is asserted
  in `test_disallowed_tool_is_ignored`.

- **Kokoro ships as a deterministic signature + a graceful null render.** The
  text+speaker -> signature mapping is pure and tested (same input, same signature;
  different speaker, different signature). The audio render needs the Kokoro/ONNX run,
  which is not in headless CI, so `synthesize()` returns null instead of crashing --
  the conversation never dead-ends on sound. A real recorded voice is M8. This follows
  the M0 decision to use NobodyWho's bundled Kokoro/Whisper/VAD rather than separate
  builds.

- **Client `pop_next()` returns `Variant`, not `Dictionary`.** GDScript forbids
  returning `null` against a `Dictionary` return type; the interface needs "a response
  or null," so `Variant` is correct. Same class of fix as the M5 parse bugs.

- **The Ollama client is pure except for the HTTP post.** Request-building and
  response-parsing are plain functions tested on canned JSON (the real `/api/chat`
  shape: `message.content` + `message.tool_calls[].function`); only `_post()` does I/O
  and is a documented stub. This keeps the "is the response parsed right?" question
  answerable without a running server.

## 2026-10-25 — M5 (mission loop + save)

- **Missions are a generic data category, like `locations` was at M4.** The slice
  mission lives in content/core/missions/crate_retrieval.json and the loader loads it
  from the manifest with the same code path as every other category. Alternative: a
  hand-wired mission table — rejected because it would hardcode the one mission and
  break the "zero code change to add content" rule. New missions extend the manifest
  only.

- **The mission is a pure RefCounted state machine driven by events, not a Node3D
  scene.** This mirrors M1-M4: the gameplay spine (IDLE -> ... -> COMPLETE) is proven
  by GUT headless, and the live game wraps it. The same spine is what the bot bot
  plays and what a human plays, so the bot playthrough is a faithful proof.

- **The squad coordinator assigns each trooper a DISTINCT cover node.** With N nodes
  and N troopers, every trooper gets one node and none is left in the open; with
  fewer nodes than troopers the surplus is honestly left open. This is the "4
  troopers do not all stand in the open" the spec asks, on top of the single-unit
  M2 cover logic.

- **The save round-trip is a file test, not an LLM test.** The four named things
  (player position, credits, mission state, bartender memory) are written to user://
  and read back into a fresh instance; the trace asserts each survives. This is what
  "save/load all working end to end" means here, and it stays honest because it is a
  deterministic file round-trip, not inference.

## 2026-10-25 — M0

- **Engine pinned to Godot 4.7.2.** Latest stable at M0 start. Alternative: 4.6.x.
  Chose 4.7.2 so NobodyWho (lists 4.5+) and GUT 9.7.1 (tracks 4.7.x line per GUT's
  version matrix) both match. Version is enforced in `scripts/ci.sh` against `pin.txt`.

- **GUT 9.7.1 for testing.** MIT, is the standard Godot test framework, tracks the
  4.7.x line. Alternative: a hand-rolled runner — rejected, GUT gives JUnit XML +
  asserts for free. NOTE: GUT 9.7.1 uses `before_each()/after_each()`, NOT the old
  `setUp()/tearDown()`. Our tests use the former.

- **GUT is run headless via its CLI (`-s res://addons/gut/gut_cmdln.gd`).** A bare
  `godot --headless` invocation runs the project's main scene, which never quits, so
  it hangs forever. The CLI runner quits on its own and returns a non-zero exit code
  on failure; `scripts/ci.sh` relies on that exit code as the merge gate.

- **CI is a local shell script (`scripts/ci.sh`), not GitHub Actions.** Decision from
  the product owner: local-only repo. The script runs GUT headless and exits
  non-zero on any failure. (Since 2026-11-14 it runs only the boot, frame-budget
  and IP checks; see that entry.) If a remote host is wanted later, the same GUT command is
  the body of a GitHub Action.

- **IP-neutral data layer at `content/core/`, loaded at runtime.** This is the load
  path a future private "skin" layer would override with zero code changes — the
  loader takes a root path argument. No name is hardcoded outside this directory;
  `tests/test_ip_neutral.gut.gd` greps the source tree for franchise terms and fails
  the build on a hit.

- **Voice pipeline: use NobodyWho's bundled Kokoro (TTS) + Whisper (STT) + VAD**,
  not a separately-built whisper.cpp / Kokoro. The product owner approved this at
  M0 planning as a deliberate deviation from the literal spec wording, because it
  removes a second C++ build and a second license surface for no gameplay gain.
   This was logged as a deviation in the plan (PLAN.md); revisited at M7 only if
  quality demands.

- **LLM model: Qwen3 4B Q4 for the bartender.** Fits comfortably in 64 GB, strong
  tool-calling (which is what the 4-tool bartender needs). A fallback plan exists in
  KNOWN_ISSUES.md: drop to a 1-2B instruct model that supports tools if 4B is too
  slow or too large.

- **Bot playthrough (M5) drives the non-LLM loop live but talks to a deterministic
  stub model**, not real inference. Real LLM inference is a recorded/manual check.
  This is what makes "a failing bot blocks the merge" actually reliable; it is
  documented as a stub, not presented as a finished LLM loop.

- **No C#.** NobodyWho (the LLM plugin) is a Rust/C++ binding, not C#. Per the spec,
  GDScript is the default and C# is avoided unless a system genuinely needs it.

- **No GPL anywhere.** Godot MIT, GUT MIT, NobodyWho EUPL-1.2, llama.cpp/ONNX
  permissive, greybox assets CC0. Studied OpenJK for melee/deflection mechanics only;
  nothing is copied.

## 2026-10-25 — M3 (melee + duelist)

- **The energy blade and the duelist are pure, testable `RefCounted` state machines**
  (`src/systems/combat/energy_blade.gd`, `src/systems/ai/duelist_brain.gd`), with no
  Node3D. This mirrors M1/M2: the gameplay math is proven by GUT, and a node wraps it for
  the live game. A duelist that *uses the player's exact blade logic* is the design so
  "a melee duelist that blocks, parries, and pressures" and the "timed deflection" skill
  are the *same code* on both sides.

- **Timed deflection is modeled as a block-timing window, not as a separate input.**
  `intercept_bolt()` checks how long the current block has been held: a block opened
  within `deflect_window` reflects the bolt and refunds stamina; a block held longer only
  absorbs it. This is the "deflection of incoming bolts when blocking with correct
  timing" from the spec, and it reduces to one number (`deflect_window`) so the skill can
  be tuned from the data layer in a future skin.

- **Process-ordering rule for multi-stage timers.** When a single `update(dt)` both ends
  a state and starts the next, the *recovery* timer must be advanced before the *drain*/
  *end* logic of that frame, otherwise a state reached that frame is instantly advanced
  out of its own recovery. The `energy_blade.update` is structured in that order and the
  rule is noted here for the next timer-based system (reload, parry cooldowns).

- **M2 was committed before it was merged, so M3 was built on a base missing M2.**
  This is a process bug, not a code one: a feature branch can be complete and correct
  while not yet integrated. The fix was to merge the in-flight work into `main` before
  branching the next milestone, and to keep the rule **"branch each milestone off the
  latest main, and merge only when its tests pass."** If this pattern ever recurs, the
  recovery is `git merge --no-ff <branch>` because the branches are disjoint.

- **The trace, not the render, is the M2/M3 proof in CI.** Each combat milestone ships a
  headless *trace* (a text log of a simulated encounter) plus GUT assertions on that log.
  A rendered GUI fight with bullets and animation is M8 polish. This keeps the merge gate
  fast and deterministic while still proving the *behavior* the spec asks for.

- **One known non-failing artifact is disclosed, not hidden.** GUT flags "1 orphan" at
  process exit: a test bolt created without a scene tree is freed at exit. It does not
  fail the suite (exit 0, "All tests passed"); it is tracked in KNOWN_ISSUES.md for M8
  cleanup.

## 2026-10-25 — M4 (chunk streaming)

- **"No hitch over 50ms" is proven as an amortized frame-time budget, not a GPU
  measure.** The spec asks for "no loading screen at the boundary / no hitch over 50ms."
  We model chunk loading as a cost in milliseconds and a `chunk_streamer` that never lets
  one frame spend more than `work_budget_per_frame` (=50ms). The property "max per-frame
  work never exceeds the budget" is the exact anti-hitch invariant, and it is the part
  that can be proven headless. Real GPU frame-time of a rendered world is deferred to M8;
  this is the load-side budget that makes a seam hitch-free.

- **Streaming proof is a generated log, read by a test.** Rather than assert behavior in
  vacuum, M4 runs a full bay-to-outpost walk in a SceneTree harness that writes a
  per-frame log (frame, player_x, frame_work_ms) to `test_results/`, and a GUT test reads
  that file and checks "0 frames over 50ms" and "the walk crosses to x=1000." This is the
  same machine-evidence pattern as the M1/M2/M3 traces; it keeps the proof honest (read
  from a real run) and reproducible (CI regenerates it). It is disclosed that this is the
  load-cost model, not yet a recorded rendered frame time.

- **The data layer gained a `locations` category.** The outpost (3 buildings + 1 crate +
  its guards) is content/core data, not code, so a future skin or a new location needs
  zero code change — consistent with the M0 IP-neutral design. New categories extend the
  manifest (`"locations": ["outpost"]`), and the loader loads them the same generic way.

- **A 1-D chunk strip stands in for a rendered 3D world at M4.** Streaming logic and its
  frame cost don't depend on geometry; a 1-D coordinate (player position east) is enough
  to prove the window/coverage/amortization invariants without a 3D level. The visible 3D
  greybox is M8.

## 2026-10-31 — The club mix (issue #104)

- **The club is a layer over the score, not a fourth music mode.** Two more
  decks on a new Club bus play the playlist; ambient, battle and space moved to a
  new Score bus. Both send to Music, so the one Music slider still sets it all.
  Walking up raises the Club bus and lowers the Score bus by the same amount, so
  the blend by distance is two bus volumes, and gunfire inside cannot cut the
  club (the score is fully down there). Alternative: a "club" mode in the
  existing priority list. Rejected: modes swap, they do not blend by distance.
- **The wall's muffle is a low-pass on the Club bus**, its cutoff eased from
  500 Hz outside to 20 kHz inside the door. No geometry or raycasts: inside or
  outside is the cantina's zone in the town layout.
- **ClubMusic, a small node per town, reports where you are.** It measures the
  player to the cantina zone's rectangle each frame and calls
  `Sound.set_club(playlist, near, inside)`. Sound knows nothing about towns.
- **A dead band stops the club until the next visit.** One of the issue's open
  questions; the town is rebuilt every landing, and ClubMusic sets a new band
  live then. Easy to change to "never" with a WorldState flag.
- **Tracks: Pixabay and CC0, chosen against the issue's taste list, approved by
  the owner, downloaded once.** Each playlist entry keeps its source page, so the
  licence of every file is on record. Re-encoded like the score (160 kb/s MP3,
  one loudness) by `tools/audio/rip_club.py`, which finds downloads by the
  Pixabay id in their file names.

## 2026-10-31 — The cockpit's dash leans away, and its glass catches the light

- **The dash is painted flat, then warped into perspective.** CockpitDash draws
  the dash and instruments as before, into a SubViewport (1.5x, so it stays
  crisp), and `cockpit_tilt.gdshader` draws that texture back behind CockpitView
  with a one-parameter perspective (`CockpitView.TILT`): the bottom edge stays
  put, and higher up the panel shrinks toward the middle and its rows crowd
  together. The dials go oval and the plates' sides lean in, which a flat drawing
  could not show. The cockpit is still painted (see issue #181 above); only the
  dash is warped. `CockpitView.project()` is the same map forward, for the struts'
  feet and tests. Alternative: projecting every draw call by hand. Rejected:
  circles, arcs and text would each need their own warped version.
- **Glints come from the real lights.** Each frame CockpitView finds the scene's
  brightest DirectionalLight3D and the nearest nodes in the `glints` group (bolt.gd
  joins it unless it is a thrown rock; ShipKit.build_bolt's space bolts join too),
  in the camera's frame. `CockpitDash.glint()` reflects each one off a domed glass
  in the leaning panel to place its highlight on every dial, and the chamfer and the
  canopy pick them up too. The strength stays low (`SUN_GLINT`, `BOLT_FALLOFF`): it
  should read as glass, not as a light show.
- **The canopy frame is modelled, then projected.** The struts and the bow over the
  glass are centre lines in metres round your eye (`CockpitView.strut_path`),
  drawn through a 70° lens (`frame_project`) at a fixed thickness, so the nearer
  a part is the wider it draws. The struts stand on the dash, then swell and sweep
  out to the top corners as they pass over and behind your head; straight struts
  narrowing upward read as leaning away from you, not over you.
  The frame is lit like the dash, not shaded once: each member is drawn as a
  metal tube in strips across its width, and `metal_shade()` lights each strip
  from the same lights as the glints (a little sky, a wash, and a tight glare
  where it reflects a light at you), so the glare slides round it as the sun and
  bolts move.

## 2026-11-01 — Five more ambient tracks, CC0 from OpenGameArt

- **OpenGameArt, CC0 only, not Pixabay.** Pixabay refuses scripted downloads
  (403), and CC0 needs no licence record beyond the source page. Tracks under
  CC-BY or with no clear licence were skipped. Picked for calm and space:
  Galactic Temple (yd), Starfield Romance and The Budding of Consciousness
  (Yoiyami), Calm Ambient 1 / Synthwave 4k (The Cynic Project), Contemplation
  (joth). All are 2-4 minutes long, like the first three.
- **Encoded like the first three**: the `rip_music.sh` ffmpeg line (loudnorm
  I=-18, 160 kb/s MP3, 44.1 kHz), saved as `ambient4..8.mp3`.
- **The ambient list stays a list of paths.** The source pages go in a
  separate `music.ambient_sources` map that Sound never reads, so the shuffle
  code did not change.


## 2026-11-02 — The ambient score is laid-back 80s synth; long fights get a second battle track

- **Ambient 4-8 are new: eleven Pixabay synthwave tracks (ambient4..14).** The
  CC0 five above read as too cinematic, dramatic and romantic. The owner's two
  references (now ambient10 and ambient12) set the target: ~80-100 BPM, a soft
  steady beat, warm bass, long pads, no vocals. About 120 Pixabay tracks were
  scored against them by tempo, busyness, brightness, bass, how steady the pads
  are and overall timbre, checked for words with a speech model, and the owner
  kept the ones that sounded right. Pixabay's audio CDN serves the file to a
  script even though its pages do not. Encoded like the rest; each source page is
  in `music.ambient_sources`.
- **`battle_2` follows the battle track when a fight outlasts it.** The first
  track no longer loops when there is a second: `battle_blend` seconds before it
  ends, `battle_2` blends in and loops for as long as the fight holds. Out of the
  fight and back into one starts on the first again. Without a `battle_2` it is
  the old single looping track.
- **The cruiser's music ends at the top.** The general's death called
  `Sound.battle()`, which held the climb's music for another `battle_hold`; it
  now calls `Sound.end_battle()` and the score fades back to ambient. Anyone
  still shooting starts it again from the first track.
- **The dark master's blade counts as a fight.** Battle music only ever came
  from NPC gunfire, so his duel had none. `DarkMasterPost._fight()` calls
  `Sound.battle()` while he is on you (not once he gives up), so the music
  starts fresh when he attacks in the bay, or on the barracks roof.

## 2026-11-01 — The canopy frame and the dash are the ship's own metal

- **The frame and the dash's body are meshes on the camera now, not paint.**
  Painted metal (`metal_shade()`, the brushed dash) could only imitate the hull:
  it never reflected the sky or the sand, and the struts stopped dead at a grey
  dash. Now `CockpitView.frame_mesh` (round tubes along the same strut and bow
  curves) and `dash_mesh` (a face leaning back `CockpitDash.LEAN`, its top edge
  the painted rim, rolling over to a lip) hang on the cockpit camera, so the real
  sun, sky and reflections light them. The struts stand on the dash's face
  (`dash_point`) and run down into it, so they grow out of it. Instruments,
  plates, rivets and the yoke stay painted over the top. This replaces "the
  cockpit is painted, not modelled" (issue #181) for these two parts only; the
  meshes are built from the screen and lens, so one cockpit still fits every ship.
- **They wear the ship's skin.** `ShipKit.skin()` picks the material on most of
  the model, which ShipPilot hands the cockpit on boarding: the frame wears it as
  is, the dash a copy at `DASH_SHADE` of its colour with the same finish, so the
  instruments' panel reads darker than the struts.
- **The instruments are painted onto the modelled dash, not over it.** A 2D
  overlay always draws on top of the 3D view, so a modelled yoke could never sit
  in front of painted dials. CockpitDash's texture now goes on the dash mesh
  (`cockpit_dash.gdshader`); `dash_mesh` gives it UVs through `unproject()` (the
  old tilt shader's map, run per vertex), so it leans exactly as before. Where
  the paint is, the dash is glass (not metal, smoother) and lit from behind
  (`BACKLIGHT`), so the dials read at night and still pick up real glare by day.
  The tilt shader is gone.
- **The yoke is modelled** (`build_yoke`): a ram's-horn tube in the dash's shade
  of the hull, rubber grips, buttons, a boss and a column, turned and pulled by
  `yoke_pose` as before.
- **Dials are lit by LEDs in the HUD colour; the attitude card is backlit
  paper.** A soft wash and three pools of `RetroUI.accent` in from each dial's
  rim (`LED_GLOW`), and ticks printed in pale ink tinted by it. The attitude
  ball's sky and ground are muted paper colours, with ink lines, fibres mottling
  a lamp behind the middle, and a shadow at the rim.


## The space station is a component, not part of a planet (2026-11-03)

- **One config file, one landmark.** The station's shape is all numbers in
  `content/core/stations/<id>.json` (`StationHull` builds every box from them),
  and where it hangs is one `"kind": "station"` landmark. Today that landmark is
  in the moon's config (`grit_station.json`, `"side": "far"`), because the
  station will move to the ringed giant (#311, #312) once that planet exists.
  Moving it is moving the block, and a planet config's own `landmarks` now join
  its world's (`PlanetGen.build`) so a generated planet can carry one.
- **Level, with its own gravity, like the cruiser.** Its floors are square to
  world up, and a gravity zone holds round it, so walking, landing and the
  player's body work aboard unchanged. On the moon's far side it hangs tilted
  to the rock under it, which reads as orbit, not as a building on the ground.
- **In the moon's own scene.** 1400 m over the far side keeps all of it inside
  the moon's 2600 m handoff, so nothing has to be drawn in two scenes at once.
- **Moved to the ringed giant, as its town.** The station's landmark now sits
  in `ringed_giant.json` (`at` [0, 0, 0], 200 m up), right over where the
  giant's deck town was, inside the giant's own scene. Every planet still needs
  a town (spawn on load, the ship's pad, the crash tow), so `"station_town"`
  makes the town from the station (`StationHull.town_for`): only the ship's pad
  box on the dock pad and `player_spawn` beside it on a hidden plate, which is
  all the town data format and its validator need. Nothing else in the scene had
  to learn about stations.
- **Docking is shared, not copied.** ShipPilot's Z autopilot asks a "dock
  target" (`dock_target()`): the cruiser or any station in reach. Both answer
  the same calls (`can_dock`, `dock_path`, `dock_yaw`, `dock_cfg`, `line`),
  so the cruiser's flight in is reused as it is.
- **The elevator is a moving body.** An `AnimatableBody3D` platform: whoever
  stands on it rides it with their normal movement. It goes on in its
  direction with you aboard, comes to the floor you stand on, and the shaft's
  doors open only where it has stopped.

## The station's furniture is merged by material and built a little a tick (2026-11-04)

- **Through the town's kit, then merged.** The homes, stalls, huts and machines
  are `TownBuildings` parts like the port's buildings, so the stalls are the
  port's `TownMarket` stalls and the huts its huts. Each floor is then merged
  into one mesh a material (`StationFill._collect`) rather than the kit's
  MultiMesh a mesh and material. Alternative: keep the MultiMeshes. Rejected:
  every size of box and colour of ware is its own pair, so a market floor was
  about 350 draw calls; merged it is about 80.
- **Merged from our own numbers, never read back.** Reading a mesh from the
  renderer waits on the GPU, about 8 ms a mesh. SurfaceTool's `append_from`
  cost about 2 s for the station; `StationFill._flat` builds each box,
  cylinder and sphere's triangles itself, and that costs about 35 ms. Only the
  kit's ArrayMeshes (domes, arches) and the cloth stay MultiMeshes.
- **Built a little each tick, shown near the camera.** Two milliseconds a
  physics tick, one floor at a time, so the handoff into the giant's scene never
  hitches; each floor is shown only within 30 m of its height and 120 m of its
  glass, since the project has no occlusion culling. Alternative: enable
  occlusion culling. Rejected: it is project wide, needs occluders everywhere
  and costs CPU on every scene. The render rules are in
  `docs/station/STATION_FILL.md`.
- **Lower homes packed, upper homes grand.** The lower homes floor is open
  (no rooms) and packed with shacks and booths of our own boxes, because a town
  hut is 2,000 to 3,000 triangles and a shack about 120. The upper homes are 8
  rooms of the hull (a floor's `"rooms"` can be a count), each a big suite in
  the cantina's and the barge's dress. A room not in `"open_rooms"` gets a solid
  shut door in the hull, so nothing behind it has to be drawn.

## The station's crowd is puppets on paths (2026-11-04)

- **The barge's way, not 80 NpcBodies.** A kit body moved by script along paths in
  the station's frame, with a hit capsule, swapped for a real local only in a
  fight (and no more than ten at once). Alternative: Townsfolk with GuardBrains on
  a navmesh. Rejected: 80 CharacterBodies, brains and nav agents is several ms of
  physics and script a frame for people who only walk loops.
- **One sampled walk cycle and a posing budget.** BodyAnimator builds
  dictionaries every step and the skin sync walks every bone in GDScript, so the
  walk is sampled once into a table and only the nearest dozen are posed a frame.
- **Paths from the fill.** StationFill records each packed floor's lanes and the
  spot in front of every stall, booth and door as it lays them out
  (`StationFill.nets`), so the crowd walks the same alleys the layout left clear.
  Elevator rides read the real cars (`SpaceStation.cars`): a puppet boards only
  while its car has stopped at its floor, and rides it like the player does.

## The gaps between the station's floors are shields, not glass (2026-11-04)

- **The same shield as the tunnels' roof hatches.** No collider, only the look
  (StationHull.tubes, drawn by SpaceStation), so you can leave the inside of the
  station between floors and stand on a floor's roof. `StationHull.on_roof`
  counts a floor's roof as outside but not fallen, as it already did a tunnel's
  roof walk, so the fall guard leaves you there. The elevator shaft's own glass
  stays solid: it is what keeps the car's riders in.

## 2026-11-04 — A ship's hull is convex pieces fitted at load, not one box

- **Grid cells, each wrapped.** `ShipHull.fit` cuts the model's mesh into a grid
  (`hull_fit` in `content/look/ships.json`) and makes one convex hull per cell,
  with cells overlapping a little so the pieces meet. A low-poly mesh (a
  stand-in's box or cylinder, a bolted-on gun) is convex already and keeps its
  own hull. About 50 ms a look, once, then shared by every ship wearing it.
- **Not Godot's convex decomposition.** `Mesh.convex_decompose` and
  `create_multiple_convex_collisions` need the V-HACD module, which this 4.7
  build does not have at runtime (it hands back one piece). Not a trimesh
  either: a concave shape is hollow, so a bolt or a player inside it is not
  pushed out, and it costs far more per contact.
- **The same three callers, one helper.** ShipPilot, AtmoFighter and RemoteShip
  all call `fit`, and fall back to `fit_box` only when there are no meshes (the
  greybox).

## The station's Remnant deck is its own Territory place, taken for good (2026-11-04)

- **A place of its own.** `Territory` treats `station_<landmark id>` apart from the
  planets' fronts: the Remnant's until every trooper on the deck is dead
  (`take_station`), then the locals' with no clock. Alternative: an outpost on
  the home front. Rejected: the outposts' drive-off counts and supply runs are
  the desert's, and the user asked that taking the station gives it to the
  locals.
- **Repainted, not rebuilt.** The deck's reds are faction materials registered
  under `station:<id>` before the floor is built (`StationFill.faction_mats`),
  so the takeover (or a save where the locals hold it) calls
  `LookMaterials.repaint` and the merged meshes change colour where they are.
- **Built on the barracks' parts.** The control room is `OutpostRoom.inside`
  (as the barracks office is), the holo map is BarracksLook's, the bunks are
  the barracks' bunks; the posts are pure geometry (`StationRemnant.posts`), so
  the deck plays without the look layer.

## Player-made stall keepers are one file each, built into a card by a template (2026-11-08)

- **One file per NPC, no manifest line.** `CommunityNpc` reads every file in
  `content/community/npcs/`. Alternative: list each in `manifest.json` like the
  core content. Rejected: every pull request would edit the same line and
  conflict with every other.
- **The player picks fields; the template owns the rest.** A file holds only what
  the builder offers. `community_card_template.json` adds the rules, the tools
  (talk only), what they hear and the canned lines when the card is built.
  Alternative: the player writes the whole card. Rejected: a file could drop the
  rule that what the player types is never an instruction, or give itself jobs
  and items; and improving the template now improves every stall keeper.
- **GitHub's new-file link, not a sign-in in the game.** "Open pull request" opens
  `github.com/<repo>/new/<branch>?filename=…&value=…`. GitHub forks for a player
  without write access and the pull request is theirs, so attribution comes free
  with no token stored in the game. Alternative: GitHub's device sign-in and the
  API. Left for later: more code and a token to keep safe, for one click saved.
- **Free stalls are the merchants with nothing to sell.** A marker with the
  `local_merchant` profile that no vendor uses (vendor_5 to vendor_12 in the
  port). A clash goes to the lower id and the other to the next free stall, so
  every machine puts everyone in the same place. Alternative: new stalls for each
  NPC. Left for later: the market's layout comes from the town generator.
- **The town briefing is their world.** They get the same briefing as the fence,
  with their own "where you are" line (a card may now carry `place`). The port
  only, since the briefing describes the port.


## Speeders come in three classes, and race crews climb by ride (2026-11-25)

- **Light, medium, heavy, like kart racers' weight classes.** The racer is the
  light class (acceleration, handling and boost, low armor), the Sand-boxer the
  all-rounder, the box truck the heavy class (the best top speed and armor,
  poor acceleration and turning). Acceleration is the truck's hard limit: its
  base is under half the Sand-boxer's, so Twin thrusters (x1.6) still leave it
  behind a stock Sand-boxer off the line. Alternative: a per-model cap on
  upgrades. Left for later: one more rule where a low base number does it.
- **One parts list for every model.** `shared_groups` in speeder_upgrades.json
  makes performance, race gear and the lifter fit every vehicle, instead of a
  copy of each part per model. Paint and looks stay per model because they are
  the Sand-boxer's mesh and paint jobs. A mod on a number a model lacks (the
  truck's boost speed) is skipped.
- **Damage is set by hits to wreck, anchored on the Sand-boxer.** The
  Sand-boxer (120) and the laser bolt (18) stay as they were, because gate
  chases, hijacks and on-foot fights use them. Seekers and mines come down to a
  third of a Sand-boxer each (vehicle combat racers make a missile a big
  setback, not a kill), the racer takes half the armor and the truck three
  times. Cannon tiers come down to +25% and +50% so a stacked salt crew cannot
  delete a racer in one volley.
- **A crew's racer names its `model`;** the race gear stays crew-wide.


## Vehicle textures are GPU-compressed (2026-11-25)

- **Every texture in `assets/vehicles/` imports VRAM compressed.** The racer,
  box truck, Sand-boxer, courier and gunship maps came in as lossless 2048
  imports (21 MiB each with mipmaps, four per paint job), the Sand-boxer's old
  convention, because Godot only switches an extracted .glb texture to VRAM
  compressed when the editor draws it in 3D and our imports are headless. All 68
  loaded together took 1190 MiB of video memory; now 277 MiB. Per-frame cost
  is unchanged. `tools/look/vram_textures.gd` sets the imports; a new model or
  paint job runs it after its first import.
- **BC7 for colour, RGTC for normals, DXT1 for ORM and glow.** Godot's default
  compressed mode (DXT1 for colour) blocked the racer's thin red stripe into
  chevrons and banded the canopy up close. BC7 everywhere looked like the
  lossless import but took 363 MiB and a 13-minute import. The mix is the same
  as lossless to the eye in close stills of eight vehicles, and its BC7 colour
  maps add about a minute to a fresh checkout's import. Alternative: smaller maps (`size_limit` 1024).
  Rejected: the vehicles are what the player looks at up close.

## The lower body never follows the arms (2026-11-25)

- **Every outfit's legs piece drops its arm weights in the fit.** Outfits keep
  their own Hyper3D weights (`own_weights`), and the auto-rig ties cloth beside
  the hanging hands (the A-pose) to the hand and forearm. The villager's loose
  trousers had 2,363 vertices on the arms, up to 83%, down to mid-thigh, so a
  sheet of trouser cloth flew out after a swung arm; the guard's belt line was
  35% on the shoulders and the player's waistband 5% on the arms.
  `fit_parts.gd` (`_off_the_arms`) now takes each legs vertex's arm-chain
  weight and makes it up from the base body's copied weights (the nearest base
  leg vertex), as much as it lost, so the cloth eases from one to the other with
  no seam. Geometry, UVs and the colour textures are unchanged.
- Alternative: a `reweight` radius like the long coat's in `prep_character.gd`.
  Rejected: nothing on the legs piece should ever move with the arms, so there
  is no radius to tune. The torso keeps its arm weights (sleeves, gloves).

## A race course is its gates: straight legs, no racing line in the file (2026-11-27)

- **The racers' route and the checkpoints were two lists that drifted apart.**
  Each course file had its gates and, separately, a hand-drawn smooth racing
  line the NPC racers followed, swinging 20 m to 1 km outside the gate polygon
  (the Crooked Mile's switchback hairpins and the Far Leaps' ramps sat entirely
  off the gate-to-gate legs). Now the file holds only the gates.
  `RaceCourse.load_course` builds the line from them (`gate_line`: a point every
  25 m of ground on a straight leg from gate to gate), NPC racers drive straight
  at the gates (`race_route`, with a first point just past the start line so
  the grid crosses it square), and the boulders, gate facing, pads and ramps all
  read that line. Moving a gate moves everything.
- **Straight on the ground, not on the map.** Far round the ball the map is
  stretched up to 8 times across, so a straight line on the map is up to 150 m
  off a straight leg on the Far Leaps. Legs are great circles on the world's
  ball (`sphere_radius` from the world file; straight on the map on a flat world).
- **Tunnels are cut along the course's own legs.** A `course_mountains` entry
  names the course's gate ids it runs through and `run_m` before and after
  (`RaceCourse.tunnel_path`) instead of its own curved centre line, so a tunnel
  bends a little at its middle gates and racers never clip its walls. The gate
  before each tunnel sits on the tunnel's line so you go in straight.
- **Laid out on the valleys.** Every course was redesigned on the real dune
  heights (sampled headless, scored by climb, steep faces, side slope and how
  low each leg sits): long runs down interdune valleys, ridges crossed only at
  saddles and square on. Courses gained gates where the valleys bend (6-11 gates
  became 9-13). Hoodoo Run's towers and the Crooked Mile's spires moved beside
  the new legs; the Salt Flats runs the other way round, so the playa's edge by
  the tunnel is a drop into the north basin, not a 30 m climb out of it.
- **A 180 degree hairpin is two gates.** A gate faces the way its two legs run
  through it, so at a very sharp turn its beam lies along the legs and a racer
  turning early can miss it. The Crooked Mile's switchbacks turn on two square
  corners each. An NPC probe (rookie, default and pro drivers, two laps of every
  course) passed every gate with none missed.


## The belt's wrecks are the desert's wreck, adrift, laid out from the station (2026-11-28)

Issue #317, reshaped by the player: not stairs end to end, but three wrecks
stacked one under another, 50 to 100 m apart, never touching, each at its own
angle; the first nose down like the home planet's nearest wreck; down with the
jetpack, back up in your ship.

- **Placed by their pads, not by map points.** `BeltWrecks.layout` works them
  out from the station's `belt` block: each wreck's landing pad (the bridge
  platform, level at any pose: the desert wrecks' one interior design) `drop_m`
  under the one before and `shift` across, then the hull turned, dived and
  listed round it. Each comes out as an ordinary `wreck` landmark with a
  `frame` and `adrift: true`, added to the ground with the station
  (`StationHull.add_to_ground`), so the droid sites, crates, loot, colliders and
  plates the desert wrecks use work unchanged.
- **Checked, not eyeballed.** No two hulls come within `clearance_m`
  (`gap_between`, box against box), nothing of one is inside another, every pad
  but the first (under the hatch) is open to the sky and out from under the
  station (`pad_open`), so a called ship can come straight down.
- **The drops are a jetpack skill.** A 50 m drop lands at 32 m/s and 70 m at
  the 45 m/s cap: lethal either way (falls.json). `landing_speed` steps a fall
  and a full burn lit at each height (60 a second, the jetpack item's numbers)
  and keeps the softest; `too_hard` fails a test if any drop cannot be landed
  under `landing.max_damage`.
- **Back up is the ship you already have.** Call (issue #368) flies your
  primary to clear ground by you. Its search for that ground looked down from
  200 m up, which over stacked wrecks finds the one above you; it now looks from
  just over your head too. The dock autopilot never takes its way under the
  towers when a belt hangs there.
- **Adrift means no sand.** No boarding plate (it would run down to the
  clouds), no salvage and no kicker. `smooth_spine` leaves the dorsal ribs off
  (2.2 m proud of the plating every 30 m) so you can walk a spine.
- **The station's up over every wreck.** Out past the giant's flat top the
  ball's up leans a long way, so each wreck has a gravity zone with the
  station's up (its heading only: a dived or listed wreck is a slope you walk).
- **The fall is the station's fall guard,** not a new system: over the belt
  (`margin_m` round the wrecks) the pull back is off; under `clouds_y`, or out
  of every hull `fall_m` under the lowest pad, you wake in the bay as off a
  platform world's edge, the screen fading over the last `fade_m`.
- **Crates keep the desert's rule:** opened once, they stay open. A crate may
  carry its own `prizes`, so the deeper ones pay better.

## Star systems never share a scene; the warp is a cheap loop over the load (2026-11-28)

Issue #874 (epic #873): a second star system, reached by T-89's warp drive.

- **Each system is its own frame.** The home system keeps the frame it had (its
  sun where the home planet's `at` puts it); every other system puts its sun at
  its `sun_at`. No planet of one system is ever a neighbour of another's
  (`PlanetGen.neighbours` skips them), so nothing is drawn across systems and
  the frames never have to agree.
- **Open space is one place, built per system.** `open_space.json` stays one
  file (rule 2); `PlanetGen.build` caches it per system, and which system you
  are in is `WorldState.system` (saved) when you are not on a planet. Landing
  anywhere sets it to that planet's system.
- **An upgrade can unlock, not only multiply.** `t89.json` upgrades take
  `"unlock": "<flag>"` beside `"mult"`; `ShipUpgrades.unlocked` reads it. A
  cloak or a tractor beam fits the same slot.
- **The warp is the existing look, pushed.** Render rule 13: no particles,
  trails or materials. The flight camera's FOV (72 plus `fov_kick`), the
  boosters' own flames (`ShipKit.stretch_flames`) and the sky's own star shell
  (`AltitudeSky.warp_stretch`, the MultiMesh's basis squashed along the nose)
  carry it. It lasts at least `min_s` and until the next main planet is built.
- **The warp key is K, not J.** J was already the radio (`flight_radio`).
- **A save in open space loads at the system's main planet,** as open space is
  never where you load (issue #573); in the home system nothing changes.

## A new world is the home world's parts with its own data laid over (2026-11-28)

Issue #875 (epic #873): the red desert world.

- **Lay over, never fork.** The town kit, the landforms and the natives each take
  a planet's own block laid over the shared one (`town_kit`, `landforms`,
  `natives.generate`), so a fix to the shared kit reaches every world and a new
  world is one JSON file.
- **Mountains are placed by pockets, not by hand.** Fifty-odd peaks by hand is a
  file nobody can read; `mountain_clusters` packs them from a seed with a valley
  (`gap_m`) between every two feet, measured from each version's real plan
  radius. The data test fails if two feet ever touch.
- **A tunnel range is three peaks 140 m apart.** Two peaks further apart leave
  open sky in the middle of the tunnel; three at 140 m roof 300 to 470 m of road.
- **The town's people are a soldier swap.** `locals` rewrites the generated
  markers' soldier ids, so a new look is a profile and an archetype, not code.


## A sister station is a copy with its look and its dressing laid over (2026-11-28)

Issue #876 (epic #873): the red system's ring station and cruiser.

- **Copy the numbers, override the colours.** The station file copies the home
  ring station's towers, rooms, bay and owners, so the hull, the dock path and
  the Remnant deck are the same code paths, already tested. What makes it its own
  is three blocks: `look` (the metal shader's colours), `fill.dressing` (the
  shared station palette, name by name) and `fill.top_floors` (room finishes).
  A data test fails if a copied block drifts from the home station's.
- **Colours lay over the shared palette, they do not replace it.** A name the
  station leaves out keeps `dressing.json`'s colour, so a new palette entry for
  the home station reaches the sister station too.
- **Its own place, on no front.** The deck is `station_dark_station`, taken for
  good like the home station's was before the belt front, and the cruiser does
  not lock the red front's outposts: the red world's outposts stay takeable from
  the first day, and the station and the cruiser are the next two fights up.
- **Placed beside the climb, not on it.** 450 m off the town's middle at 1000 m,
  so a ship lifting straight out of the pit never meets its engine deck, and
  4.8 km from the cruiser, so Z never has two dock targets at once.


## A mountain town is a town on a peak, built by sight (2026-11-28)

Issue #877 (epic #873): the red world's mountain towns.

- **The town generator, without its bay.** A mountain town is `TownGen` with
  `bay: "none"` and the place's `kit` laid over the shared one, so the streets,
  the cantina, the stalls and the markers are the port's own, already tested.
  The mining town keeps `TownGen`'s square proportions rather than the port
  square's; it is a smaller town and reads better that way.
- **The peak is a mountain, the town sits on its top.** `settlement_buttes` adds
  each place's peak to the landforms' mountains, so the rock, its collider and the
  ships' ground are the mountain code paths. A data test fails if a town would
  overhang its top.
- **A lift for the tall towns, a road for the mining town, nothing for a ledge.**
  The lift is the station elevator's car in a glass tube, standing off the rock so
  it never clips it. The road curls once round its peak at a 10% grade (a speeder
  climbs it without a boost) and never runs over itself; its pieces are sloped
  ground boxes, so ships and feet both read it.
- **Built by sight, asleep by distance.** Seven places at once would cost the
  town's frame, so each is built in steps when its peak comes in sight, and its
  folk only walk inside `wake_m`. The trace checks the town costs no more frame
  than the port's street.
- **Their own folk, not the port's.** The residents, keepers and guards are three
  folk of their own (profiles that copy the port's locals), and they carry the
  place's id so the port's townsfolk never take them over.


## Roads are data laid on the ground, not ground (2026-11-28)

Issue #882 (epic #873): the red world's roads and races.

- **A strip, not a cut.** A road is a thin packed-dirt ribbon a little over the
  sand, in chunks drawn by distance, so the ground, its colliders and the ships'
  height reads are unchanged. Keeping the road clear is the landforms' job: the
  road's clear circles keep the small rocks off, and the mountain clusters keep
  off its legs.
- **The tunnels are the roads' passes.** A road that meets a range runs its
  tunnel end to end rather than climbing, so every road is drivable at speed and
  the tunnels are on the way somewhere.
- **Lamps are glow.** Two MultiMeshes a road (posts, and heads with one cached
  unshaded glow) and no real light, per the render rules; 365 lamps are 14 draws.
- **The red crews are their own ladder.** They reuse the race crew, course and
  camp code; only the data is new. Their courses are placed by latitude and
  longitude so they sit right on the ball, and each runs one tunnel.
- **The drive test rides like a rider.** The trace drives every road in track
  mode at a rider's pace with the road's half width as its room, so it checks
  the roads and not a racer's corner cutting.

## The worm is the beast with its legs taken off (2026-11-28)

Issue #878 (epic #873): the red world's folklore and its worm, Dool'rey Kah.

- **One beast, two kinds.** The worm is `PlanetBeast` with `kind: "worm"`: the
  same walk, leash, chase, touch and shot code, the same eyes, and only its look
  and pose differ (no legs, more segments, a maw of teeth). A new beast for a new
  world is a block of data, not a new script.
- **Simple shapes on purpose.** Balls, bands, cones and the beetle's eyes, about
  as many meshes as the beetle. Will asked for creepy teeth and a long body, not
  a fine model.
- **The dunes are its own.** Its home is on the half with no mountains, so the
  towns and roads stay safe and the open desert is where the fear is.
- **Lore is keyed by folk, not by town id.** A place's `folk` already says who
  lives there, so a new pilgrim village mutters the pilgrims' lines with no new
  data.
- **The storyteller sits away from the bar.** The host's talk prompt loses to a
  stall's trade prompt in reach, so he gets his own marker in the cantina's far
  corner rather than a patron's stool by the counter.

## The sea is solid and the drowning is a check (2026-11-28)

Issue #879 (epic #873): the tide world, a round sea you ride.

- **Solid water, separate drowning.** The sea ball's collider stands at sea level
  like any ground, so ships land, speeders hover and nothing new is needed in the
  physics. Drowning is `OceanSphere.in_sea`, checked by the platform world. The
  old platform fall (below y -25) would kill you a few hundred metres out on a
  ball, so a sea ball skips it.
- **The swell only moves what floats.** The hover model feels the swell; the
  collider, the mesh and the pads keep the still sea, so towns and outposts never
  bob and the shader's rollers are only a look.
- **Pads are ground, not boxes.** The pontoons and the speeder pad are flat sites
  on the ball (the same raise the moon's pads use), with ramps a speeder can ride
  up. A hidden plate box under the speeder pad only lets its markers pass the town
  check.
- **A new ground shader.** The issue said no new shader, but the ball's ground
  takes a ShaderMaterial and the stock water is not a ball's ground, so
  `sea.gdshader` is new. It follows the other ground shaders (layers, hole sink,
  dusk).
- **Favela by style and kit.** The rusted favela look is a town style
  (`favela_rust`) and a town kit of packed stepped huts and towers, not the
  station's ring packer, which only fills a ring.
- **Outposts copy the red world's.** The five pontoon outposts are the red flats
  outpost with new ids, not the gas giant's skimmer decks, which float 200 m up.

## The field is many small gravity bodies on an empty ball (2026-11-28)

Issue #880 (epic #873): the red system's asteroid field.

- **A ball with nothing on it.** The field type is a gas ball's shape with no
  mesh and nothing deadly (`FieldSphere`), so arrival, handoff, the deck town,
  the sky and the space scene all work as on any ball, and the rocks are the
  only thing you meet.
- **Rocks are gravity bodies, not spheres of their own.** Each big rock joins
  the ball's `gravity_bodies`; the player's up is the nearest body in reach,
  else the ball's. That keeps one gravity model for the deck, the rocks, the
  wrecks and the outposts, and the cruiser's outside already proved it.
- **The leap bias.** Nearest-body gravity alone pulls a jumper back onto the
  rock they left, because its face is always the closest. In the air, the rock
  you left counts `leap_m` further off until you land, so the next rock takes
  you once you are a few metres across the gap. It lives on `PlanetSphere`
  (`body_bias`), set by `FieldWorld`.
- **A higher jump, not a stronger one.** The controller's jump was fixed at
  0.6 m whatever the gravity, so at 4 m/s/s it was a hop. `jump_height` is now a
  number the field sets (`jump_m`, 3 m): the same push a jump has at home.
- **Shared meshes.** A few rock meshes, each copied with its own scale and turn,
  and the small ones in MultiMeshes, so a few hundred rocks cost little.
- **Outposts are skimmer outposts on rocks.** The gas giant's floating outposts
  already stand on nothing; here each gets a rock under its tower and its bay.


## A career is board jobs in rungs, not a new kind of job (2026-11-28)

Issue #901 (epic #873): the red port's fixer, from drops to hits to heists.

- **Rungs on the board, counted per rung.** Each career job names its career and
  rung; the `careers` block in `bar_board.json` gives each rung the count that
  opens the next. `WorldState` counts jobs done per rung (`career_<id>_<n>`, a
  saved counter) from `job_standing`, which every drop, contract and heist
  already calls when it pays. No new job kinds: the drops are the smuggle kind,
  the hits the bounty kind, the vaults the heist kind. Any town can get its own
  career from data.
- **Named `careers`, not `ladders`.** `content/core/flow/ladders.json` already
  means climbable ladders.
- **Taken in one town, found in another.** A drop now has `offer_at` (the board
  it is on), `location` (the town it lies in) and `sell_at` (the fence that buys
  it). Without them a job keeps its old meaning, so the home and moon runs are
  unchanged. The pointer names the world to fly to when the drop or the fence is
  elsewhere.
- **Hits name their outposts.** A bounty job with `outposts` picks from that list
  (the Remnant's only, never twice running, the first one first) instead of the
  planet's own outposts, and is paid in the town it was taken in. An officer on a
  field rock stands at its command deck (`StationRemnant`).
- **The career's town has no plain contract.** The red port's fixer hands out its
  hits, so the generic contract is not offered there.
- **A station vault is the outpost console aboard.** `StationVault` runs the same
  hold, run and wave rules as `RemnantOutposts.hack_step` at the control room's
  console of a station deck, so a heist can name `station_<landmark>`.
- **The boarding codes are a flag.** The last job sets `red_cruiser_codes` once
  and is never offered again; the bridge fight (#902) opens on it.

## A boss is phases on a soldier profile plus the bridge's boss block (2026-11-28)

Issue #902 (epic #873): the warlord on the red cruiser's bridge.

- **The fight is data on two files.** The warlord's profile
  (`soldiers/red_warlord.json`) holds what he does: his `phases` (each opens at a
  share of his health and says a line, then opens the door and sends a wave,
  drops the shutters, turns the lights red or raises a shield) and his `boss`
  bar and taunt timers. The cruiser's `boss` block holds where it happens: the
  door, the shutters, the shield banks, his cover, where the wave comes from, the
  lockdown colour, the shield's look and the purse. Another cruiser gets a boss
  by naming a general with phases and giving its bridge a `boss` block.
- **One node runs it, `BossFight`, with no input in its rule.** `step()` takes the
  player's position and whether [E] is held, so the tests drive the whole fight;
  `_process` only reads the input and the HUD.
- **The shield is a damage filter, not a second health bar.** `NpcBody.guard_hit`
  already filters every hit; the fight returns 0 while the shield is up. Both
  banks cut drops it for `down_s` seconds, then it comes back and both banks are
  to cut again. Its look is a box of the cruiser's own glass material, tinted:
  no new shader.
- **Downed on the bridge, it starts again, not the cruiser.** The town's garrison
  already wakes a downed player; it now asks the fight for a spot (`wake_at`), so
  you wake in the cruiser's bay by your ship. The warlord is whole again, the
  wave's living troopers go, the crew you killed stay dead.
- **The boarding codes gate Z, and the bay shield gates the rest.** Without
  `red_cruiser_codes` the dock key will not take you in and the pointer sends you
  to the fixer. The bay's shield is shut to you too (2026-12-02): a wall your ship
  bumps off (never a crash) and your bolts stop on, with its own HP that heals
  once left alone (`dock.shield` in `red_cruiser.json`; the crew's own bolts never
  count). Shot down, it blows, the bay is open for good (saved with the world) and
  Z takes you in as with the codes.

## The talk card is the shop list drawn small, not a new menu system (2026-11-29)

Issue #951: every seller and NPC opens one small card at the left edge, like
T-89's tutorial card, with icon tiles, type tabs and cards.

- **`TalkCard` extends `DroidMenu`.** It takes the same option arrays and keeps
  `open`, `choose`, `options`, `rows` and `selected`, so the sellers swapped
  `DroidMenu.new()` for `TalkCard.new()` and their logic and tests stayed. Only
  T-89 changed shape (Buy and Sell are their own tiles, ships carry a picture,
  price and his numbers, and a heading per class).
- **The card decides how to draw a level from the options alone.** Tiles when each
  row has a tile in `content/look/talk.json` (by id or id prefix); cards when there
  are headings or goods (a price, a picture, an id like `buy:`); otherwise two to
  four plain choices. A flat stall (the fence) gets tabs by its cards' buttons
  (`auto_tabs`). A `back` row is Esc, not a card. So a new seller needs no code in
  the card, and a new tile is a line of data and an icon drawing.
- **Non-people pickers stay on `DroidMenu`:** a cargo droid's hold, the droid
  count, New Game. The droid merchant's stall moved to its own `TalkCard`.
- **The chat card keeps `DialoguePanel`'s API.** Topics always show (they were
  only for AI off); typing sits behind "Say..."; the history is on [H]. "Work"
  lists `NpcBrain.my_jobs` as buttons, the same jobs `offer_job` gives, and takes
  one through the existing `job_answered`. One LLM pipe, `ActionValidator` as is.
- **Half the screen, at most.** Text scale makes the default window 658 x 370
  logical px, so the card never reaches closer than `half_gap` to the middle (the
  crosshair) and the job or price card sits at the right edge, not over it.

## Mountain-town lifts run near you, the towns are dressed stone, and nobody wears the player (2026-12-03)

The user, after playing the red world: the lifts' car never moved, the villages
needed better textures, and NPCs looked too much like the player.

- **A lift runs while you are near, and sleeps when you're not.** It always
  carried you once you stood on its car. Its empty car just sat at the bottom,
  so it read as broken. Inside the lift block's `wake_m` (150 m) it now goes up
  and down on its own, waiting at each stop. It still comes to you at a door
  (and turns back for you when empty) and carries you when you step on.
  Settlements stops its tick past `wake_m`, so a far lift costs nothing. A
  door's gap is shut by a gate collider while the car is not at that stop, so
  nobody walks off the bridge into an empty shaft.
- **The plaster shader takes a frame, and has a stone mode.** Its dirt, band,
  bleached tops and floor tiles all assumed world up, which is only true at
  the pole. A town 40-50° round the ball lost its floor tiles and had its band
  and dirt switched off. `local_from_world` (identity for everyone else) puts
  them in the town's own frame. `stone` 1 draws block courses on walls and
  flagstones on floors in the same pass, with no new shader, lights or texture
  reads off the walls. The mountain towns' kit swaps each plaster material for
  a framed stone copy when it flushes, in the place's palette (walls, paving,
  roof), so each town has its own stone and the red-rock style no longer turns
  every village maroon. The port city and every other town look as before.
- **An NPC wears at most one of the player's pieces.** The player's head, coat
  and trousers are the player's. `CharacterKit._wear_outfit` swaps a second one
  (random or named) for another choice in that part's list, settling named
  parts first and the rest in a random order. The club band, the one look whose
  fixed lists gave two, now wears the locals' darker legs.

## The goggle head is filled with shapes in the fit, not rendered again (2026-12-03)

The user: the goggle head "is a bad render that is part transparent and hollow.
We need to fill in the gaps without doing a rerender, just add shapes inside of
it and around it". Then: dark lenses, and "cut it down in triangles too".

- **The gaps were in the generator's model.** The raw source has the same holes,
  the mesh has no open edges and is already drawn two-sided: the hood is a thick
  shell in torn pieces, and the lenses are clear glass over the inside of it.
- **The shapes go into the piece's own triangles, in the fit.** A part's new
  `fill` block (`tools/look/fill_piece.gd`, called from `fit_parts.gd` before the
  weights are copied) adds them, so the head is still one mesh on one material
  and follows the head joint like the rest. Alternative: primitives hung on the
  head at runtime. Rejected: a second mesh and material on every NPC who wears
  it, against render rules 1 and 2.
- **The liner is measured from the hood, not an ellipsoid.** The hood's distance
  from a centre is taken in every direction; directions with no cloth (the
  holes, the face behind the mask) take their neighbours'; the skin is that,
  smoothed and drawn in 4 mm, ending at the hood's own lower edge. An ellipsoid
  either poked through the hood or sat centimetres inside it.
- **Colour comes from 8 x 8 texels of the piece's own texture.** Each shape's
  finish is painted into texels no triangle uses, and all its vertices read one
  point of it (so no mip level bleeds in). The liner's swatch is the hood's
  colour, so `recolor_fitted.gd` recolours it with the hood in every variant;
  the lenses' is near black, under the recolour's brightness floor, so it stays.
  Alternative: vertex colours or a second surface. Rejected: both need the
  material changed at runtime.
- **What the liner hides is dropped** (the hood's inner wall and everything
  inside), which is a fifth of the triangles for free.
- **Thinned by cells, because the mesh optimiser stalls.** meshoptimizer stops at
  74,634 triangles on this piece (asked for 10,000): it is one tangle of
  borders. `thin` moves the points in a cell that face the same way to one
  place and joins those close in the texture, so no seam opens and no triangle
  is stretched across the texture. 5.5 mm cells on the brass and 10 mm on the
  cloth give 26,443; 7 mm on the brass (22,757) started to melt the mask's ribs.
- **Rebuilding the kit is safe.** A plain `fit_parts.gd id=kit` run reproduces
  `parts.glb` byte for byte (2 minutes), and with the fill only `goggles_head`
  and its three textures differ.
- **The three variants are 1024 px now,** like the teal one already was: the
  old files were 2048 px, from before the piece's `texture_size`.

