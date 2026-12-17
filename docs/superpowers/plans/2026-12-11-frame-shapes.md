# Frame Shapes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give each of the 5 catalog frame models its own walking-tank silhouette, thin for light frames and thick for heavy ones, on one shared joint layout, so every frame is the same height and poses identically.

**Architecture:** A rerunnable Blender build script (`tools/frames/`) turns one data recipe per model into GLBs that carry ADR 0006 sockets. Godot draws them through the existing frame-model path (`PartMeshManager._attach_frame_model`), extended to legs. `FrameVariantData.sockets_for_frames` takes every vertical value from one layout and only horizontal spans from models. Standard leaves the skinned overlay and is drawn like the others. The skinned rig stays as the hidden swing pose source.

**Tech Stack:** Godot 4.6.2 (GDScript, headless tests), Blender 5.2 via Blender MCP (`execute_blender_code`), ComfyUI local (127.0.0.1:8188, RTX 4070 Ti).

**Spec:** `docs/superpowers/specs/2026-12-11-frame-shapes-design.md`

## Global Constraints

- Godot 4.6.2 only. Each change is committed and pushed. Tests in `test/unit/`, and `./run_tests.sh` exits 0.
- Never stage other sessions' files: `project.godot`, `scripts/ui/training_room_controller.gd`, `tools/drift_probe_tmp.gd`, untracked `*.uid`.
- Known suite noise: `contact_sparks_verify` fails only on another session's uncommitted `training_room_controller.gd`. Run the rest from a scratchpad copy of `run_tests.sh` without that line. `run_touchdown_audio_verify` is flaky; rerun it alone 3 times before treating it as a failure.
- CRLF files (`mecha_animation.gd`, `attack_rig_display.gd`, `heavy_legs_motion_verify.gd`): normalize to LF, edit, write back CRLF.
- Joint layout (mecha-local metres): leg unit `Socket_Waist` (0, 3.001, 0); hips y 3.001, x ±0.60 to ±0.80; knee −1.34 below hip; ankle −1.291 below knee (0.37 above ground); body `Socket_Waist` (0, −0.84, 0); shoulders y 0.42, z 0, x ±1.10 to ±1.40; elbow −0.6384 below shoulder; `Socket_Neck` (0, 0.536, −0.16).
- Thickness factors: Pre-Cog 0.70, Standard 1.00, Valkyrion 1.00, Medium/High-Mobility 1.20, Heavy 1.45.
- Triangle budgets (max): body 4,000; arm one side, hand excluded 2,000; leg one side 2,500; leg unit 1,500.
- Body: an arm-joint socket visible on each flank (mid-height, rear half); no head and no visible neck; a camera sensor flush in the top-front armour; left-right symmetric; `Socket_Neck` kept as an invisible marker.
- Original designs in the Japanese military walking-tank genre. Never copy a specific game or anime mech.
- Blender: build in a scene named `FRAME_BUILD`, never touch the user's `Scene`. Before every export, deselect all, then select the export set and use `use_selection=True`, `export_yup=True`. Front features face Blender +Y.
- After adding or replacing a GLB: `"h:/hack/project/godot/Godot_v4.6.2-stable_win64.exe" --headless --path . --import`.
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

### GLB conventions (measured from today's Heavy GLBs)

| GLB | Units | Origin and nodes |
|---|---|---|
| `<model>_body_frame.glb` | Socket empties in body-local mech metres. Meshes in container units (mech metres ÷ 1.68), origin at the Body pivot; `PartMeshManager` places them in `Body/FrameMesh` (measured in Task 3). | `CockpitTub` (static shell), `SlidingCarriage` (hatch), optional `WaistCore`, plus `Socket_Shoulder_L/R`, `Socket_Neck`, `Socket_Waist` |
| `<model>_arm_left.glb` / `_arm_right.glb` | Container units = mech metres ÷ 1.68 (`MechaScaleSystem.WORLD_SCALE`) | `arm_upper_L` with its origin at the shoulder; `arm_forearm_L` with its origin at the elbow (0.3800 below the shoulder); wrist face at y −0.465 in forearm units (`FRAME_MODEL_WRIST_Y`) |
| `<model>_leg_unit.glb` | Mech metres, origin on the ground | Pelvis meshes, plus `Socket_Waist`, `Socket_Hip_L/R` |
| `<model>_legs.glb` (new) | Container units | `leg_thigh_L/R` at the hip; `leg_shin_L/R` at the knee (0.7976 below the hip); `leg_foot_L/R` at the ankle (0.7685 below the knee), sole 0.2202 below the ankle |

One GLB holds both legs because one leg catalog entry drives both sides (`frame_leg_left_*` fills the `leg` slot for both visual sections). The spec's separate left and right leg files become one file. This is a plan-level adjustment.

## Review Focus

1. Mixed parts, such as a Heavy arm on a Pre-Cog body. The thick arm must not sink into the thin body's flank. Pinned in Task 3 (`frame_shapes_verify` mixed check), with rows added in Tasks 4 and 5.
2. Kneel (`power_down`) on every leg model. The knee and foot touch the ground within 0.12 m. Pinned in Task 3, rows added later.
3. A destroyed leg section draws nothing, even when it has a model, and repair draws it again. Pinned in Task 1.
4. Every body opens its cockpit hatch (has `SlidingCarriage` and `CockpitTub`). Pinned in Task 3, rows added later.
5. Frozen views (hangar showroom, training room UI mode) show the model frames for Standard after the skinned overlay is gone. Pinned in Task 5.

Order note: the spec's §7 step 1 (collapse heights first) is folded into Task 3. A standalone collapse would ship the old Heavy body over hips lowered from 3.30 to 3.001. Its geometry reaches 0.43 below its waist socket (comment in `frame_variant_data.gd`), so it would visibly cut into the hip joints until the new Heavy body exists.

---

### Task 1: Legs draw from a frame model

**Files:**
- Modify: `scripts/mecha/part_mesh_manager.gd` (`_attach_frame_model` at ~838, call site at ~423)
- Create: `test/fixtures/frame_shapes/stub_legs.tscn` (root Node3D; MeshInstance3D children `leg_thigh_L`, `leg_shin_L`, `leg_foot_L`, `leg_thigh_R`, `leg_shin_R`, `leg_foot_R`, each a small BoxMesh)
- Test: `test/unit/leg_frame_model_verify.gd` + `.tscn`, registered in `run_tests.sh` after `heavy_run_pose_verify`

**Interfaces:**
- Produces: `_attach_frame_model(upper: Node3D, lower: Node3D, path: String, slot_name: String = "", foot: Node3D = null) -> bool`. For `leg_left` it takes only children whose lowercased name ends in `_l` (`leg_right`: `_r`). Names containing `shin` go to `lower`, names containing `foot` or `toe` go to `foot`, the rest go to `upper`. Children of the other side are freed. The arm rule is unchanged.
- Produces: leg catalog entries may carry `model_path`. Both sides read the same file.

- [ ] **Step 1: Write the failing test.** `leg_frame_model_verify` spawns `mecha_base.tscn` with Standard frames, and the `leg` entry duplicated with `model_path = "res://test/fixtures/frame_shapes/stub_legs.tscn"`, then waits 30 physics frames. Checks:
  - `LegLeft/FrameMesh` has exactly one MeshInstance3D child named `leg_thigh_L`;
  - `LegLeft/ShinLeft/FrameMesh` has `leg_shin_L`;
  - `LegLeft/ShinLeft/FootLeft/FrameMesh` has `leg_foot_L`;
  - the right side has the `_R` names, and no `_L` node exists under `LegRight`;
  - after `PartMeshManager.hide_slot_completely("leg_left")` (the path `_on_part_destroyed` takes), `leg_thigh_L` is not `is_visible_in_tree()`; after `refresh_from_loadout` with the same loadout (repair), it is visible again.
- [ ] **Step 2: Run it and confirm it fails.** Run `"h:/hack/project/godot/Godot_v4.6.2-stable_win64.exe" --headless --path . res://test/unit/leg_frame_model_verify.tscn`. Expected: FAIL. The legs are procedural, so `leg_thigh_L` is missing.
- [ ] **Step 3: Implement** the signature above, and route legs at the call site: `slot_name.begins_with("leg_")` and model path set and lower and foot containers present.
- [ ] **Step 4: Run the test (PASS), then the full suite** (see Global Constraints for the noise).
- [ ] **Step 5: Commit** `feat(frames): legs draw from a frame model like arms` and push. Stage only the files above and `run_tests.sh`.

### Task 2: Blender build library and contract check

**Files:**
- Create: `tools/frames/frame_lib.py`, `tools/frames/build_frame_models.py`, `tools/frames/recipes/__init__.py`, `tools/frames/recipes/contract_probe.py`

**Interfaces:**
- Produces (in `frame_lib.py`):
  - `LAYOUT: dict`, the Global Constraints joint layout;
  - `WORLD_SCALE = 1.68`;
  - `to_container(v: float) -> float`;
  - `new_build_scene(name: str = "FRAME_BUILD") -> bpy.types.Scene`, which empties and reuses that scene only;
  - `loft_member(name: str, path: list[Vector], stations: list[tuple[float, float, float]], exponent: float = 2.5, sides: int = 10) -> Object`, where each station is (t along the path 0..1, half-width, half-depth). The superellipse section gives waists and curves. Ends are capped;
  - `strut(name: str, a: Vector, b: Vector, r: float, sides: int = 6) -> Object`;
  - `piston(name: str, a: Vector, b: Vector, r_outer: float, r_inner: float) -> list[Object]`;
  - `bevel(obj: Object, width: float, segments: int = 1) -> None`;
  - `mirror_x(obj: Object, name: str) -> Object`;
  - `join(objs: list[Object], name: str) -> Object`;
  - `add_socket(name: str, pos: Vector) -> Object`;
  - `tri_count(obj: Object) -> int`;
  - `export_glb(objs: list[Object], path: str) -> None`.
- Produces (in `build_frame_models.py`):
  - `build(model_id: str, out_dir: str) -> dict[str, str]`, returning section to exported path;
  - `check(model_id: str) -> list[str]`, returning contract violations: socket positions against `LAYOUT` (y and z exact to 0.001, x inside the allowed range), mesh origins at their joints, triangle budgets.
- Recipe module shape: `RECIPE = {"id": str, "thickness": float, "body": {...}, "arm": {...}, "leg": {...}, "leg_unit": {...}}`. Each section lists `members` (`loft_member` args with stations already multiplied by thickness) and `features` (`("strut"|"piston"|"bevel", params)`), so a recipe is data the library interprets.

- [ ] **Step 1:** Write `contract_probe.py`, plain tapered members on the layout (no design), as the check's fixture.
- [ ] **Step 2:** Run through Blender MCP: `exec(open(r"<repo>/tools/frames/build_frame_models.py").read()); print(check("contract_probe"))`. Expected before the library exists: NameError (fail).
- [ ] **Step 3:** Implement the library and `build` / `check`.
- [ ] **Step 4:** Run `check("contract_probe")` (expected `[]`), then `build("contract_probe", <scratchpad>)`. Expected: 6 GLBs written to the scratchpad (not to the repo). Confirm the user's `Scene` is unchanged: compare its object count before and after.
- [ ] **Step 5: Commit** `feat(tools): rerunnable frame model build script` and push.

### Task 3: Concepts, then Heavy pilot on the shared layout

**Files:**
- Create: `docs/concepts/frames/{standard,valkyrion,medium,heavy,precog}.jpg` (chosen concepts, longest side 768 px)
- Create: `tools/frames/recipes/heavy.py`
- Replace: `assets/models/frames/heavy_body_frame.glb`, `heavy_arm_left.glb`, `heavy_arm_right.glb`, `heavy_leg_unit.glb`
- Create: `assets/models/frames/heavy_legs.glb`
- Modify: `scripts/systems/frame_variant_data.gd`, `resources/data/mech_catalogs.tres` (`frame_leg_left_04` and `frame_leg_right_04` get `model_path` `res://assets/models/frames/heavy_legs.glb`)
- Create: `docs/adr/0007-one-joint-layout.md`. Modify: `docs/adr/0006-gunpla-joint-sockets.md` (the Heavy consequence line points to ADR 0007).
- Test: create `test/unit/frame_shapes_verify.gd` + `.tscn` (register in `run_tests.sh`); update `frame_models_verify`, `frame_variant_resolver_verify`, `heavy_frame_fixes_verify`, `socket_rest_follows_frames_verify`, `mech_socket_layout_verify`

**Interfaces:**
- Consumes: Task 1 leg model split; Task 2 `build`, `check`.
- Produces: `FrameVariantData.conform_to_layout(sockets: Dictionary, layout: Dictionary) -> Dictionary`, which keeps each socket's x and takes y and z from `layout` (`BODY_SOCKETS_STANDARD` or `LEG_UNIT_SOCKETS_STANDARD`). `sockets_for_frames` applies it to model and table sockets, and always returns `LIMB_JOINTS_STANDARD` as `limb`.
- Deletes: `LIMB_JOINTS_HEAVY`, `LIMB_JOINTS_EXTENDED`, `LEG_UNIT_SOCKETS_EXTENDED`, `EXTENDED_ID` and its variant (the only other user is `mech_socket_layout_verify` lines 89-90; give it a synthetic tall leg-unit dict). `LEG_UNIT_SOCKETS_HEAVY` becomes hips (±0.72, 3.001, 0), waist (0, 3.001, 0).
- Produces: `FrameVariantData.THICKNESS_BY_FRAME_TYPE := {"Pre-Cog Frame": 0.70, "Standard Frame": 1.0, "Valkyrion Frame": 1.0, "Medium Frame": 1.2, "High-Mobility": 1.2, "Heavy Frame": 1.45}` and `static func thickness_for_frame_type(frame_type: String) -> float` (default 1.0). The model-arm hand scale becomes `thickness_for_frame_type(arm type)` (spec 4.2), replacing the fixed `FRAME_MODEL_HAND_SCALE` 1.2.
- Produces: `frame_shapes_verify` with a `MODELS` table `[[label, frame suffix, leg suffix]]`. The thickness comes from `thickness_for_frame_type`. Each row runs the checks below, so later tasks add a row each.

- [ ] **Step 1: Concepts.** Measure `heavy_body_frame.glb`'s mesh units first (mesh AABB against its sockets), and write the answer into the GLB conventions table of this plan.
  - Then use ComfyUI: `search_models` for an installed SDXL or Flux checkpoint, clear `local_check`, and run text-to-image with this prompt per model: "original mecha walking tank design, Japanese military real robot, structural inner frame without armour, [brief from spec 4.3], [thin|standard|thick] members with tapered waists and curved struts, torso with arm joint sockets on both flanks and a small camera sensor flush in the top-front armour, no head, no neck, symmetric, front view, three-quarter view and side view, plain light grey background, concept sheet". Negative prompt: "existing franchise, logo, text, head, face".
  - Make 3 seeds per model (15 images), lay them side by side on a private concept board page (claude-artifacts `publish_files`), and send the link.
  - **Gate:** wait for the design owner to pick one per model.
  - Save the picks downscaled to `docs/concepts/frames/`.
- [ ] **Step 2: Write the failing test.** `frame_shapes_verify`, Heavy row plus layout checks for all five suffixes:
  - (a) `MechSocketLayout.compose_rest(sockets_for_frames(...))` heights equal the layout within 0.001: Body y 3.841, ArmLeft y 4.261, ForearmLeft −0.6384, LegLeft y 3.001, ShinLeft −1.34, FootLeft −1.291;
  - (b) every section of the row's mech has model meshes in its `FrameMesh` containers;
  - (c) triangle counts are within budget;
  - (d) mid-upper-arm and mid-thigh width is measured as the max |x| spread of vertices within ±0.05 container units of the segment's mid-length. Each row's width ÷ its thickness factor lies within ±15% of the median of that ratio over all rows that have models. This holds from the second model on, and the order of widths then follows the ladder;
  - (e) the body GLB has `CockpitTub`, `SlidingCarriage` and the 4 body sockets;
  - (f) kneel: after `power_down()` and 120 frames, the lowest leg mesh point is within 0.12 m of the floor;
  - (g) mixed: with each other row's body, the arm's upper mesh inner x edge is ≥ the body mesh's half-width at shoulder height − 0.05 m.
  - (h) cockpit fit (spec 4.3, owner): the cockpit tub box used by `frame_models_verify` has all eight corners inside the body cage cavity (none inside a member), and the hatch opens clear of the cage. Every body row runs it.
- [ ] **Step 3: Run it and confirm it fails.** Expected FAIL: Heavy heights (LegLeft 3.30), and no `heavy_legs` meshes.
- [ ] **Step 4: Implement.** Write the data change (`conform_to_layout`, deletions above). Write the Heavy recipe from the chosen concept at thickness 1.45, run `check("heavy")` (expected `[]`), then `build("heavy", "assets/models/frames")`. Run the Godot import, then edit the catalog. Re-measure the hatch travel into `HATCH_TRAVEL_BY_MODEL`. Write ADR 0007 and the ADR 0006 line.
- [ ] **Step 5: Update the pinned tests** to the shared layout: `frame_models_verify`, `frame_variant_resolver_verify`, `heavy_frame_fixes_verify`, `socket_rest_follows_frames_verify`, `mech_socket_layout_verify`, plus `frame_models_in_game_verify`, `heavy_legs_motion_verify` and `leg_unit_models_verify` when the suite run shows them failing on Heavy heights. Replace the Heavy heights (3.30, 3.55, 4.04, 1.51, 1.42, 0.72) with layout values; keep each test's behavioural check. Run them all (PASS) and the full suite.
- [ ] **Step 6: Render.** Use a temporary `tools/_probe_frames_render.gd`, with Standard and Heavy side by side, front and 3/4, at the same camera height. Shots:
  - standing, mid-punch (`Mech_Attack1_L`), mid-run;
  - standing with the full armour set equipped. Armour encloses the frame without gaps and does not clip into it (spec 6.3).

  Read the PNGs, then delete the probe. **Gate:** send the renders and the concept for design owner approval. Tune the recipe and rebuild until approved.
- [ ] **Step 7: Commit** `feat(frames): Heavy gets its own shape at the shared height` and push.

### Task 3b: Cockpit opens to the rear (spec 4.7), then the Heavy house-style rebuild

**Files:**
- Modify: `scripts/mecha/part_mesh_manager.gd` (`set_cockpit_open`, `_attach_body_model`, the pilot mannequin mount), `scripts/mecha/mecha_eject.gd` (dismount position, boarding order), `scripts/systems/frame_variant_data.gd` (seat travel per body model next to `HATCH_TRAVEL_BY_MODEL`)
- Test: create `test/unit/cockpit_rear_access_verify.gd` + `.tscn`, registered in `run_tests.sh`

**Interfaces:**
- Produces: body models may carry `CockpitSeat` (the pilot mannequin rides on it). `PartMeshManager` generates a `CockpitSeat` holder around the mannequin when the model has none. `FrameVariantData.seat_travel_for_model(path: String, standard: Vector3) -> Vector3`, with the rear (+Z) as the direction.
- Produces: `set_cockpit_open(open, animate)` opens the hatch back, then the seat back; closing runs in reverse. The dismount spawns the pilot at the seat's open position, behind the mech.

- [ ] **Step 1: Write the failing test.** For a Standard mech and a Heavy mech:
  - after `set_cockpit_open(true, false)`, the hatch (`SlidingCarriage`) and `CockpitSeat` have moved toward the mech's rear (+Z local) by their travel, and the front does not move;
  - the pilot mannequin stays on the seat;
  - a voluntary dismount (`mecha_eject`) puts the pilot behind the mech (its offset along the mech's +Z basis is > 0), not in front;
  - `set_cockpit_open(false, false)` returns both to zero.
- [ ] **Step 2: Run it and confirm it fails** (today the hatch moves forward and down, and the pilot exits in front).
- [ ] **Step 3: Implement.** Update the tests that pin the old forward travel (`frame_models_in_game_verify` hatch clearance, `HATCH_OPEN_POS` users) to the rear direction, keeping their behaviour checks (the hatch clears the cage).
- [ ] **Step 4:** Run the test (PASS), then the full suite. Commit `feat(mech): the cockpit opens to the rear and the seat slides out back`, and push.
- [ ] **Step 5: Heavy rebuild in the house style (spec 4.3)**, as a separate commit: the recipe follows spec 4.3. The frame is clearly smaller than the armour; Heavy's variation is doubled shoulder-mount frames plus extra-thick shins with pistons and the widest stance; angular tapers; claw feet; no head. The body cage seats the cockpit (check (h)) and carries a rear hatch and a `CockpitSeat` that slide back. Renders: standing, mid-punch, mid-run, armoured, and cockpit open seen from behind. Gate: design owner approval.

### Task 4: Medium/High-Mobility, Valkyrion, Pre-Cog

One sub-task per model, in this order. Each one repeats Task 3 Steps 2 to 7 with its own row, and commits separately (`feat(frames): <Model> gets its own shape`).

| Model | Recipe | Thickness | GLBs (`assets/models/frames/`) | Catalog entries given `model_path` | Data tables |
|---|---|---|---|---|---|
| Medium / High-Mobility | `medium.py` | 1.20 | `medium_body_frame`, `medium_arm_left/right`, `roller_leg_unit` (rebuilt; wheels on the feet), `roller_legs` | `frame_body_03`, `frame_arm_*_03`, `frame_leg_*_03` | `BODY_MODEL_BY_FRAME_TYPE["Medium Frame"]`, `HATCH_TRAVEL_BY_MODEL` |
| Valkyrion | `valkyrion.py` | 1.00 | `valkyrion_body_frame`, `valkyrion_arm_left/right`, `valkyrion_leg_unit`, `valkyrion_legs` | `frame_*_02` | body and leg-unit tables for `"Valkyrion Frame"`, hatch |
| Pre-Cog | `precog.py` | 0.70 | `precog_body_frame`, `precog_arm_left/right`, `precog_leg_unit`, `precog_legs` | `frame_*_vagrant` | body and leg-unit tables for `"Pre-Cog Frame"`, hatch |

- [ ] **Per model:** add the `frame_shapes_verify` row and run it (FAIL); recipe, `check` (expected `[]`), `build`, import, catalog and tables; run the row (PASS) and the full suite; render next to Heavy (including the armoured shot) and get the gate approval; commit and push.
- [ ] After Medium: update `leg_unit_models_verify` check 2 to the rebuilt roller unit's sockets (heights from the layout).
- [ ] After Medium: restore a torso-clearance check in `leg_unit_models_verify` for roller legs (Task 3 removed it, ledger Ruling 8). The roller pelvis top must sit below the lowest point of the drawn torso (the Standard pivot or model body, not the skinned rig, whose lowest point is 2.74 m). Today the old roller turret top is 3.62 m, which cuts into the torso.

### Task 5: Standard on the pivot pipeline

**Files:**
- Create: `tools/frames/recipes/standard.py`; GLBs `standard_body_frame`, `standard_arm_left/right`, `standard_leg_unit`, `standard_legs`
- Modify: `resources/data/mech_catalogs.tres` (`frame_*_01` `model_path`, so `frame_body_01` leaves `mech_cockpit_tub.glb`), `scripts/systems/frame_variant_data.gd` (`SKINNED_MODEL_BY_FRAME_TYPE = {}`, Standard rows in the model tables)
- Modify: `scripts/mecha/attack_rig_display.gd`, `scripts/mecha/mecha_animation.gd`, plus the hangar panel caller of `sync_skinned_frame` (find it with `grep -rn sync_skinned_frame scripts`)
- Tests: see the table below

**Interfaces:**
- Consumes: Tasks 1 to 3.
- Produces: `AttackRigDisplay` keeps `show_clip`, `hide_rig`, `get_skeleton`, `is_showing`, `follow_pivot_frames`, `release_pivot_frames`. With no skinned type left, `sync_skinned_frame` reduces to the all-pivot branch. Delete `show_pivot_pose`, `_swing_lower_body`, `follow_armor`, `release_armor`, `follow_mounts`, `release_mounts`, `sync_sections`, `hide_pivot_visuals`, authored arms (`set_authored_arms`, `_apply_authored_arms`), `skinned_leg_contact` and their now-unused constants, once `grep` shows no caller. `MechaAnimation` drops the skinned branches; its grounding uses pivot contacts only.

| Test | Action |
|---|---|
| `skinned_standard_frame_verify`, `authored_run_arms_verify` | Delete; the behaviour is removed by decision. Remove their lines from `run_tests.sh`. |
| `hangar_skinned_frame_verify` | Rewrite as `hangar_frame_verify`: the frozen showroom shows `Body/FrameMesh` with model children, and the rig is hidden (Review Focus 5). |
| `per_section_skinned_frame_verify` | Rewrite: changing one section's frame changes only that section's `FrameMesh` children. |
| `skinned_armor_follow_verify` | Rewrite: Standard `ArmorMesh` stays under its pivot, and the pivot frame is visible. |
| `standard_leg_pelvis_verify` | Rewrite: the Standard pelvis comes from `standard_leg_unit.glb` under `LegUnit`. |
| `attack_clip_playback_verify`, `heavy_run_pose_verify`, `heavy_legs_motion_verify` (drop the skinned fallback in `_sole`), `pelvis_grounding_verify`, `leg_shake_verify`, `heavy_frame_fixes_verify`, `socket_rest_follows_frames_verify`, `hand_weapon_visible_verify`, `sword_attack_baked_route_verify`, `sword_left_hand_mirror_verify`, `training_room_verify`, `valkren_spawner_verify`, `leg_unit_models_verify` (Standard now has a leg unit) | Update the assertions that expect the rig visible for Standard to expect the pivot frame. Keep each behavioural check. |

- [ ] **Step 1:** Add the Standard `frame_shapes_verify` row. Run it (FAIL: Standard has no models and the rig is shown).
- [ ] **Step 2:** Recipe, `check`, `build`, import, catalog, `SKINNED_MODEL_BY_FRAME_TYPE = {}`. Run the row (PASS).
- [ ] **Step 3:** Run the full suite and record the failures, which are the tests in the table. Migrate them per the table, then delete the uncalled display paths.
- [ ] **Step 4:** Full suite green. Then `heavy_run_pose_verify` with an all-Standard mech: frames follow the swing bones (worst under 0.5 deg).
- [ ] **Step 5:** Render all 5 models side by side (standing, mid-punch, mid-run, kneeling). **Gate:** design owner approval.
- [ ] **Step 6: Commit** `feat(frames): Standard is drawn from its own models like every frame` and push. Mark `2026-12-02-frame-model-ownership-addendum.md` as superseded in its status line in the same commit.
