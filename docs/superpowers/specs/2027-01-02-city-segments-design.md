# City Segments: a Downtown Built from Joinable Pieces, with Height and Breakable Structures

Date: 2027-01-02. Status: design, waiting for the design owner's approval.

## 1. Intent

The design owner asked for a city map that looks more like a city (streets, buildings), runs
smoothly, and uses materials or a shader that suit the game's PS2-era look. They then asked for many
versions, built as segments joined together for variety, and for height differences and breakable
scenery, such as an expressway crossing overhead and ramps up and down.

## 2. What is wrong today

All in the downtown arena (`BiomeTheme.CITY_HIGHRISE`, `_build_city_highrise_structures`).

- Towers and painted roads use unrelated spacings, so towers stand on the roads.
- Roads are colour bands in a 256 px image stretched over the field. No lanes, crossings or kerbs.
- Towers and the skyline are plain boxes with no windows. The ground is hilly.
- 62 to 85 cover props are scattered at random (`arena_seed_system.gd`), including inside towers.

## 3. Goals

- It reads as a city at a glance, from the mech camera.
- Each battle gets a different city. The same battle always gets the same city.
- Fights use height: under, on and off an expressway, and up onto raised plazas.
- Structures break, and a break changes the fight.
- Frame time is no worse than the current downtown arena (section 9).

## 4. Non-goals and anti-goals

Non-goals: the industrial, park, suburb, crossroads and harbour arenas; building interiors; towers
that topple sideways (they collapse in place, as today); saving damage after the battle.

Anti-goals, each a failure even if the rest works:
- A road that ends at a wall, or a building standing on a road.
- A mech, enemy or dropped item stuck on, under or inside the expressway.
- Vertex wobble or texture shimmer that makes aiming harder.
- A night city where enemies cannot be seen.

## 5. Approaches

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | Each segment is its own Godot scene. Repeated parts are batched at load | Can be edited and added to in the editor. Needs a batching step |
| B | Everything generated in code | Fewer files, but hard to art-direct and cities look alike |

The design owner chose A.

## 6. Segments

### 6.1 Grid and joining

A segment is 40 x 40 m, the same as one `ArenaFootprint` cell, so a segment fills exactly one cell.
The footprint still decides the battlefield's outline.

Each segment declares which of its four edges carry a road. Neighbours must agree on a shared edge.
Segments rotate in 90 degree steps. Cross-section of a road cell: road 16 m, sidewalk 3 m each side,
building lot 9 m each side. Lots of neighbouring cells sit back to back and read as 18 m blocks.

### 6.2 First set: 18 ground segments and 4 expressway pieces

| Kind | Count | Content |
|---|---|---|
| Straight road | 3 | shops, offices, mixed with an alley |
| Crossroads | 2 | signals; wide with a traffic island |
| T-junction | 2 | shops; offices |
| Corner | 2 | low-rise; tower |
| Dead end | 1 | turning area with a barricade, for cells with one road edge |
| No road | 5 | large tower, car park, pocket park, fuel station, construction site |
| Height | 3 | raised plaza, stepped terrace, multi-storey car park with a drive-up ramp |
| Expressway piece | 4 | on-ramp, span, broken span, roadblocked edge |

Expressway pieces are an upper layer laid over road segments. They are not cells of their own.

### 6.3 Assembly

`CityLayout` is a pure, seeded function: footprint and seed in, list of placed segments out. It builds
no nodes, so it can be tested over many seeds.

1. Build a road network that connects every road cell, with no road leaving the footprint.
2. Choose the expressway type and lay it (6.4).
3. Choose a segment for each cell from those whose edges match. Identical segments may not touch
   while an alternative exists. Cap height segments at one cell in six.
4. Choose details per segment: building heights, colours, shop fronts, parked cars, cover.
5. Choose the city mood (section 8).

### 6.4 Height

- **Expressway:** the road top is 10 m up and the slab is 1 m thick, leaving 9 m of clearance. The
  player mech is 6.31 m tall. The seed picks one of two types, or none:
  - **Through expressway (no ramps):** comes in from the distant skyline, crosses the battlefield in a
    straight line and leaves the other side. It is mainly scenery, overhead cover and something to
    bring down. It needs no minimum row length, so it fits any footprint.
  - **Expressway with ramps:** runs along one straight row of at least 4 footprint cells: ramp,
    spans, ramp. If no row is long enough, the through type is used instead.
- **Edges of a through expressway:** the deck continues past the battlefield as scenery until fog and
  the skyline hide its end. The void barrier is only 6 m high, so a wrecked-vehicle roadblock and an
  invisible wall close the deck at the battlefield edge. Only spans inside the field can break.
- **Reaching a through deck:** no road leads up, and enemies never choose to go there. A mech with
  strong legs may still jump up, and a fallen span makes a slope up. Both are allowed. Ranged
  enemies shoot at a player up there, and melee enemies wait below in cover instead of running on
  the spot.
- **Ramps:** 10 m of rise over 40 m, about 14 degrees. Mechs climb up to 60 degrees and the pilot 48.
  A ramp is 14 m wide, leaving 13 m of street on each side.
- **Raised plaza and terrace:** up to 4 m, with ramps of at most 15 degrees on two sides. All their
  outer edges stay at street level, so they join any neighbour.
- Guard rails are 1 m high. A mech can jump over them and drop off.

### 6.5 Breakable structures

| Structure | On destruction |
|---|---|
| Building | Collapses into a low mound, as today |
| Expressway span | At half health: cracks and dust. At zero: a 1 second warning shake, then one end drops and it becomes a broken slab |
| Parked car | Burns, then explodes with a small blast |
| Lamp, signal, sign | Falls over. No effect on movement |

A dropped span leaves a 14 degree slope, so the break opens a new way up to the deck while cutting
the expressway. On a through expressway this is the only way up on foot. Falling spans damage every mech and pilot beneath them, on either side. Ramps do not
break. Anyone on a deck can always drop off the side.

## 7. Look

- **Building shader:** draws windows, floors, shop fronts and roof edges from world size, so every
  building shares one box mesh. Low-resolution texel grid, limited dusty palette, no metallic
  reflections. Window pattern, colour and damage are per-instance values.
- **Road shader:** asphalt, lane lines, crossings, patches and kerbs on the same texel grid.
- **Vertex snap:** the same method as `mecha_master_pbr.gdshader`, at a very light setting, on
  scenery only. Never on ground that mechs stand on.
- The existing full-screen `ps2_look` effect stays as it is and supplies the dither.
- The distant skyline uses the building shader too.

## 8. City moods

The battle's seed picks one. The same segments are used for all three.

| Mood | Difference |
|---|---|
| Evacuated | Daylight and dust. Buildings whole, abandoned cars, a few war marks |
| Ruined | Some buildings already collapsed, broken spans, rubble, smoke |
| Night | Moonlight fill, lit windows, signs and street lamps. At most 8 real lights, none casting shadows |

## 8a. Other parts of the city

Added 2027-01-02 after the design owner saw the remaining grey arenas. This replaces the earlier
limit to downtown. Each zone has its own segments, chosen by `CitySegment.zones`:

| Zone | Board sub-zone | Look | Expressway |
|---|---|---|---|
| Downtown | `urban_downtown` | shops, offices, towers | ramped or through |
| Industrial | `urban_industrial` | sheet-metal warehouses, silos, containers | ramped or through |
| Park | `urban_park` | lawns, trees, fountain, pavilion | through only |
| Village | `suburb_village` | rows of people-sized houses with porches facing the road | none |
| Meadow | `suburb_meadow` | open grass, farms, few houses | none |

`suburb_water` keeps the river arena.

## 9. Performance

- Repeated small props (lamps, signals, cones, rails) become one `MultiMeshInstance3D` per kind.
  Breaking one hides its instance.
- Buildings share one mesh and one material. Small props cast no shadow.
- The random cover scatter is off downtown. Segments place their own cover.
- Measure before and after in a window, not headless: same seed, arena size and camera path. Report
  median and 95th percentile frame time, draw calls and load time.
- **Pass:** neither frame-time figure is worse than today's. If one is, reduce detail until it passes.

Measured with `tools/city_bench.tscn` on an RTX 4070 Ti, 2027-01-02:

| Arena | Version | Median ms | 95% ms | Draw calls | Triangles |
|---|---|---|---|---|---|
| 240 m | old city | 5.07 | 7.85 | 255 | 109,700 |
| 240 m | segments, day | 3.00 | 3.56 | 106 | 39,134 |
| 400 m | old city | 6.68 | 9.12 | 224 | 160,332 |
| 400 m | segments, day | 2.98 | 3.54 | 133 | 58,138 |

Nearly all of the time saved comes from turning SDFGI and SSIL off downtown. With them on, the
new city had a slower median than the old one at 240 m (5.67 ms). Do not turn them back on here
without measuring.

## 10. Existing code that height affects

| Code | Problem | Change |
|---|---|---|
| `arena_generator.gd` player spawn and `SpawnManager.snap_to_ground` | Rays start 60 m up, so they land on a deck or roof | Downtown spawns use only street cells with no deck above |
| `settle_all_grounded_props` | Would lift props under a deck onto it | City parts join `no_ground_settle`; segments set exact heights |
| `arena_nav_setup.gd` | Bakes once, and assumes walkers 2 m tall | Downtown uses 6.5 m, and rebakes on a thread after a span or building falls |
| `enemy_dummy.gd` death pose | Moves the body to world height 0.55 m, so a wreck on a deck would sink | Use the height of the floor it died on |
| `mecha_camera` spring arm | The deck can push the camera in | Check under the deck; adjust only if the view is bad |

Enemies already path in 3D and aim up and down when they fire, so neither needs a redesign.

## 11. Parts

- `scripts/arena/city/city_layout.gd`: assembly rules, no nodes.
- `scripts/arena/city/city_segment.gd`: script on each segment scene; edges, kind, lots, cover points.
- `scripts/arena/city/city_builder.gd`: instances the layout, batches props, applies the mood.
- `scripts/arena/city/destructible_span.gd`: expressway span health and fall.
- `scenes/arena/city/*.tscn`: one scene per segment.
- `shaders/city_building.gdshader`, `shaders/city_road.gdshader`.
- `arena_generator.gd` only calls the builder. `DestructibleBuilding` is reused.

## 12. Tests

- **Layout, 200 seeds at every arena size:** matching edges, one connected road network, no building
  on a road, same seed gives the same city, different seeds differ.
- **Every segment scene loads** and its declared edges match its geometry.
- **Height:** ramp angles and clearance are within 6.4. A mech drives up a ramp and under a span.
- **Through expressway:** its deck reaches past the field on both sides, nobody can walk or jump
  out along it, and melee enemies do not get stuck beneath a player on it.
- **Breaking:** a span cracks, falls, damages what is beneath and triggers a nav rebake.
- **Paths:** an enemy reaches a player on the street, on the deck, and on the deck after a span falls.
- **Spawns:** nothing spawns on a roof, on a deck or inside a structure.
- Existing arena suites and `run_tests.sh` stay green.
- **By eye, in a window:** screenshots of all three moods and a played battle.

## 13. Order of work

1. Record the frame-time baseline.
2. Layout, flat ground segments and both shaders, in the evacuated mood. First playable version.
3. Height segments and the expressway, with the section 10 changes.
4. Breakable spans and cars.
5. Ruined and night moods, skyline, final measurement.

## 14. Calls made here, not by the design owner

- Sizes: road widths, 10 m deck, 14 degree ramps, segment counts.
- A dropped span becomes a usable slope, and falling spans hurt both sides.
- Ramps cannot be destroyed.
- All three moods are included, because the design owner asked for several versions.
- Only the downtown arena changes in this work.
- Health and damage numbers are left to the builder, tuned by playing.
