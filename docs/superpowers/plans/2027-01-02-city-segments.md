# City Segments Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the downtown arena from joinable 40 m segments, with expressways, raised ground, breakable spans, three moods and a PS2-era look.

**Architecture:** `CityLayout` (pure, seeded) places segments on the `ArenaFootprint` grid. Segment scenes hold `CityPart` nodes, which are visible in the editor. `CityBuilder` turns placed parts into bodies, shared-mesh buildings and MultiMeshes, and owns the nav source geometry.

**Tech Stack:** Godot 4.6.2, GDScript, spatial shaders. Executable: `h:/hack/project/godot/Godot_v4.6.2-stable_win64_console.exe`.

**Spec:** `docs/superpowers/specs/2027-01-02-city-segments-design.md`

## Global Constraints

- Godot 4.6.2 only. Forward is -Z.
- Cell 40 m; road 16 m, sidewalk 3 m, lot 9 m. Deck top 10 m, slab 1 m, deck 14 m wide, rails 1 m.
- Downtown only: theme `CITY_HIGHRISE` with sub-zone not `urban_industrial` or `urban_park`.
- Same seed, same city. Height segments at most one cell in six. At most 8 real lights, no shadows.
- Every change under `scripts/` has a test in `test/unit/`, registered in `run_tests.sh`. Commit and push each task.
- Frame time median and p95 no worse than the baseline.

## Decisions the spec left open

- Edge bits N=1 (-Z), E=2 (+X), S=4 (+Z), W=8 (-X). `quarter` is clockwise quarter turns: `rotation.y = -quarter * PI / 2`.
- A ramp starts 10 m inside its end cell and runs 40 m, so there is room to drive onto it.
- Columns stand at 9.5 m to each side, on the sidewalk, so the street below stays open.
- The ground is one flat plane. The road shader reads edges and surface per cell from a small texture.
- The campaign clock already has a night. If it is night there, downtown uses the night mood.
- `ArenaNavSetup` only parses its own children today. Downtown bakes from explicit geometry instead.

## Review Focus

1. A footprint with holes or thin arms: every open cell is still reachable (Task 2).
2. The player stands under a span as it falls: pushed clear or damaged, never trapped inside (Task 5).
3. Two spans, or a span and a building, fall together: one rebake follows, not a pile-up (Task 5).
4. The battle scene is left during the 1 s warning or a rebake: no errors (Task 5).
5. A building is destroyed while flashing from a hit: no stuck flash material (Task 3).

---

### Task 1: Baseline bench

**Files:** Create `tools/city_bench.gd`, `tools/city_bench.tscn`.

- [ ] Window of 1600x900, vsync off, fixed seed, arena sizes 240 and 400, real atmosphere and cover scripts. The camera flies one fixed path of 600 frames at mech height after a 120 frame warm-up.
- [ ] Print `BENCH size= load_ms= median_ms= p95_ms= draws= prims=`. Save three screenshots to the path given after `--`.
- [ ] Run on the current arena. Record the result in the spec, section 9. Commit.

### Task 2: Segments and layout

**Files:** Create `scripts/arena/city/city_part.gd`, `city_segment.gd`, `city_segment_library.gd`, `city_layout.gd`, `tools/gen_city_segments.gd`, `scenes/arena/city/*.tscn` (18). Test `test/unit/city_layout_verify.gd/.tscn`.

**Interfaces, produced:**
- `CityPart` (`@tool`, Node3D): `kind: Kind {BUILDING, PLATFORM, RAMP, CAR, CONTAINER, BARRIER, LAMP, SIGNAL, TREE, SIGN}`, `size: Vector3`, `height_max: float`, `chance: float`
- `CitySegment` (Node3D): `segment_id: StringName`, `edges: int`, `surface: int`, `is_height: bool`
- `CitySegmentLibrary.all() -> Dictionary`, `.rotate_mask(mask: int, quarter: int) -> int`, `.resolve(placement: Dictionary, layout: CityLayout) -> Array[Dictionary]` with `{kind, xform, size, seed}`
- `CityLayout.create(fp: ArenaFootprint, seed: int, mood := -1) -> CityLayout`; `placements: Array[Dictionary]` `{cell, id, quarter, mask, seed}`; `expressway: Dictionary` `{type, axis, line, spans, ramps}`; `mood: int`; `street_points() -> PackedVector3Array`

- [ ] Write tests over 200 seeds for sizes 240, 300, 320 and 400: shared edges agree; no edge leaves the footprint; road cells form one network; no building overlaps a road, a deck corridor or another building; same seed gives equal output; different seeds differ; height cells within the cap; through and ramp types and all three moods occur; flood fill at 1 m with 2 m clearance reaches every open point; every scene's `edges` matches the gaps in its parts.
- [ ] Run and see it fail. Implement. Run and see it pass. Commit.

### Task 3: Shaders, builder and the flat city

**Files:** Create `shaders/city_building.gdshader`, `shaders/city_road.gdshader`, `shaders/city_prop.gdshader`, `scripts/arena/city/city_builder.gd`, `city_meshes.gd`, `city_car.gd`. Modify `arena_generator.gd`, `arena_seed_system.gd`, `arena_backdrop_spawner.gd`, `destructible_building.gd`, `spawn_manager.gd`. Test `test/unit/city_arena_verify.gd/.tscn`.

**Interfaces, produced:** `CityBuilder.build(parent: Node3D, layout: CityLayout) -> CityBuilder`, `.street_points()`, `.nav_source() -> NavigationMeshSourceGeometryData3D`, signal `structure_fell`.

- [ ] Tests: downtown has node `SkyscraperCity` with at least 10 `destructible_building` children; industrial and park are unchanged; no random cover downtown; player and enemy spawns are on streets and not under a deck; a hit then a kill in the same frame leaves no flash material; buildings share one mesh and one material.
- [ ] Implement, run, look at it in a window, commit.

### Task 4: Height and expressways

**Files:** Create `scripts/arena/city/city_expressway.gd`, `destructible_span.gd`. Modify `arena_nav_setup.gd`, `enemy_dummy.gd`, `state_chase.gd`. Test `test/unit/city_height_verify.gd/.tscn`.

- [ ] Tests: ramp 14 degrees within 0.5; 9 m clearance; a body the size of the mech drives up a ramp and under a span; nav path from street to ramped deck exists; a through deck is closed at both field edges and no path leads up; a melee enemy below an unreachable player holds instead of running on the spot; a death on a deck stays on the deck.
- [ ] Implement, run, look at it in a window, commit.

### Task 5: Breakable spans, cars and street props

**Files:** Modify `destructible_span.gd`, `city_car.gd`, `city_builder.gd`, `arena_nav_setup.gd`. Test `test/unit/city_break_verify.gd/.tscn`.

- [ ] Tests: cracks at half health; 1 s warning; the fallen slab is a walkable slope; bodies beneath are damaged once and not trapped; two falls in one frame give one rebake; afterwards a nav path up exists; freeing the scene mid-warning gives no error; a car burns, then explodes once; a touched lamp falls.
- [ ] Implement, run, commit.

### Task 6: Moods, skyline, measurement

**Files:** Modify `city_builder.gd`, `atmosphere_manager.gd`, `arena_backdrop_spawner.gd`. Test `test/unit/city_mood_verify.gd/.tscn`. Update `docs/ai/ARCHITECTURE_AUTHORITY_MAP.md`, `WORK_HANDOFF.md`, `GLOSSARY.md`.

- [ ] Tests: ruined has fallen buildings and broken spans; night has at most 8 lights, none with shadows; the skyline uses the building material.
- [ ] Run the bench again and compare with Task 1. If worse, reduce detail until it passes.
- [ ] Run `run_tests.sh` and the existing arena suites. Screenshot all three moods. Commit.
