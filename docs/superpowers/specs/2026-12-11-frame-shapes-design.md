# Frame Shapes: One Silhouette per Catalog Model, One Height, Thickness by Weight

Date: 2026-12-11. Status: design, waiting for the design owner's approval. The design owner chose
approach 1 (4.0) and chose to put Standard on the pivot pipeline (4.4 step 4).

## 1. Intent

Every frame in the game reads as the same blunt boxes. Medium, Valkyrion and Pre-Cog frames are
built in code from `BoxMesh` and `CylinderMesh` (`PartMeshManager._build_procedural_inner_frame`).
The Heavy GLBs are blocky too. A player cannot tell one frame model from another by its shape.

The design owner wants each catalog model to look like its own product, the way each car model has
its own face. The frames are steel structures in the genre of Japanese military "walking tank"
real robots. Limbs have waists (narrow sections) and curves instead of plain boxes and cylinders.

A light frame is thin everywhere (body, arms, legs). A heavy frame is thick everywhere. Frames
differ in **thickness and shape only, never in height**. All frames share one joint layout, so the
same run, punch and kneel clips produce the same pose on every frame. This follows the 2026-12-11
finding that the retarget transfers joint angles. With equal limb lengths, equal angles give equal
positions. Measured on today's Heavy legs (11% longer than Standard), the same run clip lifts the
foot 14% higher and lengthens the stride 11%.

## 2. Goals

- One distinct silhouette per catalog model. There are 5 models per slot: Standard (`*_01`),
  Valkyrion (`*_02`), Medium with High-Mobility legs (`*_03`), Heavy (`*_04`) and Pre-Cog
  (`*_vagrant`). That makes 15 designs: 5 bodies, 5 arms and 5 legs. Left and right arms are
  mirrors, and each leg design includes its leg unit (pelvis).
- Every model uses the shared joint layout in 4.1. The mech's height is the same on every frame.
- Thickness follows catalog weight, from Pre-Cog (thinnest) to Heavy (thickest) (4.2).
- Limbs are structural frames with tapers, waists and curved members. They are not boxes or
  cylinders.
- Low polygon counts to suit the game's PS2-era look (budget in 4.5).

## 3. Non-goals and anti-goals

Non-goals:
- Armour plates (`ArmorMesh`, FitCavity armour) are not redesigned. They must still fit over the
  new frames (6.3).
- No new catalog entries, stats or balance changes.
- No animation, clip or retarget changes.
- No head models. Per ADR 0001 the head is part of the Body. Every body has a built-in camera sensor
  (5.1).
- The manipulator hand stays the shared procedural hand (`_build_manipulator_hand`). Only its scale
  follows thickness.

Anti-goals. Each of these is a failure even if the work otherwise "works":
- Any model taller or shorter than the joint layout. That breaks identical animation.
- A copy of a specific existing game or anime mech. Genre inspiration only.
- Another "box with bevels" frame, or a blobby AI-mesh look.
- Regressions in how any frame plays: the punch torso turn, the run, kneel, foot grounding, the leg
  shake tests.

## 4. Decisions

### 4.0 Approaches considered

| Approach | Trade-off | Outcome |
|---|---|---|
| 1. ComfyUI concepts, then a Blender build script per model | Heights and the thickness ladder are exact because the script enforces them. Clean low-poly suits the PS2 look. Rerunnable. Shape detail is limited to what the script can build, and each model takes time. | **Chosen by the design owner.** |
| 2. ComfyUI concepts, then AI image-to-3D (Trellis / Hunyuan3D, used before here) | Rich detail fast. But each model comes out as one blob that must be cut at elbow and knee. A past fit left the feet floating (`tools/clean_hy_part.py` notes). Thickness is hard to control, and the polygon count is too high. | Rejected. |
| 3. Procedural meshes in Godot code (`part_mesh_manager.gd`) | No asset files. But the file is already 3,580 lines, shapes are hard to judge by eye, and this is how today's box frames were made. | Rejected. |

For Standard, three options were weighed: join the pivot pipeline, move every pivot to the skinned
rig's proportions, or keep the split. The design owner chose to join the pivot pipeline (4.4 step 4).

### 4.1 The joint layout (one for every frame)

All values are mecha-local metres (root scale 1.382 applies on top). ADR 0008 (2026-12-16) replaced
this table's first numbers (hips 3.001, knee 1.34, ankle 1.291, elbow 0.6384, shoulder x 1.10 to 1.40,
hip x 0.60 to 0.80); the table below carries ADR 0008's:

| Joint | Where | Value |
|---|---|---|
| Leg unit waist | `Socket_Waist` | (0, 4.251, 0), 0.5 above the hips: the room for the pelvis |
| Hips | `Socket_Hip_L/R` | y 3.751, x ±0.95 (a leg design may only be wider) |
| Knee | `LegX/ShinX` below hip | −1.675 |
| Ankle | `ShinX/FootX` below knee | −1.6135 (ankle 0.4625 above ground) |
| Body waist | body `Socket_Waist` | (0, −0.84, 0), so the body pivot sits at 5.091 |
| Shoulders | body `Socket_Shoulder_L/R` | y 0.42, z 0; x ±1.55 (a body may only be wider; ShoulderSpan slides them out for armour) |
| Elbow | `ArmX/ForearmX` below shoulder | −0.798 |
| Fist | hand mount below the elbow | −0.90 (Heavy −1.00) |
| Camera | body `Socket_Neck` | (0, 0.536, −0.16), an invisible marker for the built-in camera |

Limb models are authored in limb container units (metres / `LIMB_WORLD_SCALE`, 2.1), body model meshes in
body container units (metres / 1.68, their sockets in metres), leg units in metres. Every vertical value
and every limb length is fixed. The Heavy tables (`LIMB_JOINTS_HEAVY`, `LEG_UNIT_SOCKETS_HEAVY`, the
Heavy body and leg unit GLB sockets, `HEAVY_REST`) collapse onto this layout. So does the unused
`EXTENDED` variant.

This reverses part of ADR 0006, where the Heavy leg unit sits higher (hips 3.30, waist 4.04). Record
it in a new ADR 0007: "All frames share one joint layout; frames differ by thickness and shape." Then
point ADR 0006's Heavy consequence line at it.

### 4.2 Thickness ladder

The thickness factor scales limb cross-sections (width and depth) against Standard. It does not
scale lengths. The ladder comes from the catalog weights (body 5 / 6 / 6 / 10 / 16):

| Model | Factor (start values, tune on renders) |
|---|---|
| Pre-Cog | 0.70 |
| Standard | 1.00 |
| Valkyrion | 1.00 (same weight as Standard, told apart by shape) |
| Medium / High-Mobility | 1.20 |
| Heavy | 1.45 |

The body's width and depth follow the same factor, and the hand scale follows it too.

### 4.3 House style for frames (design owner, 2026-12-11; replaces the first identity briefs)

The first concepts (`docs/concepts/frames/`) and the first Heavy model were rejected for two reasons.
They read as armoured mechs instead of frames, and as tall, slender humanoids instead of the
project's house mechs. Every frame now follows the house style in the `mech-style-designer` skill
(`references/style-guide.md`) and the design owner's references (a stocky, top-heavy military
walking tank). The references are used for proportions and style only; every design is original.

**What a frame is.** It is the house mech with its armour plates removed: a steel structure the
armour bolts onto, like a vehicle chassis or a steel building frame. It is NOT a human skeleton
(owner): no ribs, no spine column, no bone shapes, no skull. It is built from engineering steel parts:
box-section beams, I-beams and C-channels, steel tubes, gusset plates, bolted brackets and mounting
flanges, cross bracing, visible joint housings and exposed hydraulic pistons, with see-through gaps
between members. Its silhouette still carries the house proportions.

**The frame is clearly smaller than the armour (owner).** The stocky, top-heavy bulk of the house
references is the armour. The frame is the structure inside it and must read clearly thinner than
the armoured mech in the references. Proposal (tune on renders): each frame member is about half to
two-thirds the width of the armour block that covers that section, with a visible gap where the
armour shell sits outside it. The thickness ladder (4.2) works inside that frame size range: Heavy
is the thickest frame and Pre-Cog the thinnest, and both stay smaller than armour.

**The body is the exception: the cockpit sets its minimum size (owner).** Every body frame is a
cage that the cockpit tub drops into. The tub box that `frame_models_verify` already uses for Heavy
must fit inside the cage cavity (all eight corners in the cavity, none inside a member), and the
hatch (`SlidingCarriage`) must open clear of the cage. The body may not shrink below that, whatever
its thickness factor. Bodies differ in the steel cage around the tub (a box frame of beams with
cross bracing), not in the tub.

**House rules for every frame** (the design owner's decisions on the style-guide conflicts are
marked):
- House skeleton proportions, at frame size: a wide stance; a shoulder yoke beam long enough to carry
  the big shoulder armour (the boxy shoulder pods are armour, so the frame has only their mount
  brackets); a torso cage around the cockpit; forearm and shin frames made of rails and pistons that
  the big forearm and shin armour blocks wrap around; flat splayed feet with 3 claw toes.
- The mech gets stocky from the armour on top of the frame, never from swelling the frame. The
  joint layout (4.1) stays (owner: "mass first"). Legs are shortened for every frame together only
  if armoured renders still read as too leggy.
- No head (owner). A small sensor block sits flush in the top front of the torso, between the
  shoulder mounts. This overrides the style guide's "small sunk head".
- Normal knees (owner). Legs keep the forward-bending knee that every animation uses. The house
  leg look comes from thick shin blocks, big knee housings and claw feet. This overrides the style
  guide's reverse-joint legs.
- Angular tapers (owner). Waists and tapers are built from flat faces with 45° chamfers, with hard
  90° and 45° edges. No smooth, curved or organic shells. No spikes, wings, horns or crests.
- Frames share the dark frame material (4.4). Camo and stencils belong to the armour, not the frame.

**Variation per model.** Each model changes at most two major blocks from the Standard frame, per
the skill's rule:

| Model | Thickness | Varied blocks |
|---|---|---|
| Standard | 1.00 | none (the base house frame) |
| Valkyrion | 1.00 | forward-raked, taller shoulder mounts; narrower waist column |
| Medium / High-Mobility | 1.20 | roller wheels in place of claw feet (keeps the roller identity); wedge chest keel |
| Heavy | 1.45 | doubled, larger shoulder-mount frames; extra-thick shins with big exposed pistons, widest stance |
| Pre-Cog | 0.70 | light lattice-girder (truss) limbs; an open cross-braced truss back in place of the closed torso back |

Renders, not AI concepts, settle each model. The local checkpoint could not draw an open frame
(concept pass 2), so each model goes straight to a Blender recipe that the design owner judges on
renders.

### 4.4 Pipeline (approach 1, chosen by the design owner)

1. **Concepts (ComfyUI, local, RTX 4070 Ti).** Use one prompt template per model: genre, thickness
   class, the brief, and the body requirements in 5.1, as front, 3/4 and side views on a plain
   background. Make about 3 candidates per model and show them side by side on a private concept
   board page. The design owner picks one per model. Commit the chosen concepts downscaled under
   `docs/concepts/frames/`.
2. **Blender build script** (`tools/frames/build_frame_models.py`). It has:
   - a shared library: the joint layout in 4.1; a lofted member builder (superellipse
     cross-section swept along a path with a radius curve, which gives waists and curves); strut,
     rib and piston helpers; bevel and mirror helpers;
   - one recipe per model (data, not code): thickness factor, per-member radius curves, feature
     list.

   It builds in its own scene. Never touch the user's "Scene". Export with `export_yup=True`, front
   features toward Blender +Y. Each GLB carries the ADR 0006 socket empties. The script can be rerun,
   and a recipe change plus a rerun is how shapes get tuned.
3. **Outputs per model** (`assets/models/frames/<model>_*.glb`):
   - `_body.glb`, with the cockpit hatch: follow how `heavy_body_frame.glb` names its hatch nodes,
     plus `HATCH_TRAVEL_BY_MODEL`;
   - `_arm_left.glb` and `_arm_right.glb`, using today's split rule (node names containing
     "forearm" or "hand" go to the forearm container, wrist cuff at `FRAME_MODEL_WRIST_Y`);
   - `_leg_unit.glb` (pelvis and sockets);
   - `_leg_left.glb` and `_leg_right.glb` (new, see 4.6).
4. **Standard joins the same pipeline (design owner's decision).** Standard is built as GLB parts on
   the shared joint layout, the same as every other model. The skinned model
   (`innerframe_attack_clips.glb`) is no longer drawn as the Standard frame. It stays only as the
   hidden pose source for swings: `show_clip` poses it, and `follow_pivot_frames` carries the
   pivot-drawn frames on its bones. That path already works for an all-Heavy mech (worst 0.056 deg,
   `heavy_run_pose_verify`).

   Why: measured in game, the skinned model's limbs do not follow the pivot layout. Its shoulders
   are 0.37 m wider, its upper arm is 1.01 m long against 0.64 m on the pivots, its knee is 0.10 m
   higher and its ankle 0.14 m higher (mech-local units). `DISPLAY_SCALE 0.75` was fitted to the head
   and torso heights only. With Standard on the pivots, all five models pose identically.

   What changes for Standard:
   - its hands become the shared procedural manipulator hand. The clip-driven fingers are gone;
   - the collar swing of the authored run arms is gone. The arm pivots still take the clip's full
     arm turn (`_apply_arm`);
   - `FrameVariantData.SKINNED_MODEL_BY_FRAME_TYPE` becomes empty, so no section is skinned;
   - the skinned-frame drawing paths in `AttackRigDisplay` (`show_pivot_pose`, `follow_armor`,
     `follow_mounts`, `sync_sections`, `hide_pivot_visuals`, authored arms, `skinned_leg_contact`
     and their helpers) have no callers left. They are deleted in the same change, and the tests
     that pin them are migrated to the pivot-drawn behaviour (Migrate Callers Then Delete Legacy
     APIs);
   - the five overlay problems listed in `2026-12-02-frame-model-ownership-addendum.md` go away,
     because the drawn frame is the pivot frame again. Hit tests, damage cracks, the cockpit hatch and
     armour then all use what the player sees. That proposal is superseded.

   Standard goes last because it touches the most tests.

### 4.5 Budgets

| Part | Triangles (max) |
|---|---|
| Body | 4,000 |
| Arm (one side, upper + forearm, hand excluded) | 2,000 |
| Leg (one side, thigh + shin + foot) | 2,500 |
| Leg unit | 1,500 |

That is at most about 15k triangles per mech. The skinned Standard model is 79k today (measured), so
moving Standard to the pivot pipeline lowers the count.

### 4.6 Godot integration

- Body and arm catalog entries point at their models through `model_path`, as Heavy does today.
- Leg catalog entries gain `model_path` too. `PartMeshManager` splits a leg model like an arm
  model: names containing "shin" go to the shin container, names containing "foot" or "toe" go to
  the foot container, the rest go to the thigh container. Leg units stay in
  `LEG_UNIT_MODEL_BY_FRAME_TYPE`.
- A frame type that has its model no longer builds procedural box frames for that section. The
  procedural path stays only where something still needs it (the bare or scrap stand-in, 6.4).
- `FrameVariantData.sockets_for_frames` gets the vertical layout from one table. Models supply only
  their horizontal spans.

### 4.7 Cockpit access opens to the rear (design owner, 2026-12-11)

Today the front carriage (`SlidingCarriage`) slides forward and down, and the pilot steps out 2.2 m in
front of the mech (`mecha_eject.gd`). The design owner wants the cockpit to open at the back:
- the hatch at the rear of the body cage slides straight back on rails, and the front stays closed;
- the seat, carrying the pilot, then slides back out through the opening;
- the pilot dismounts at the seat's open position behind the mech, and boarding runs the same
  motion in reverse (seat back in, then hatch closed);
- every body behaves the same, with or without a frame model. A body model carries a `CockpitSeat`
  node (the pilot rides on it) next to its hatch. For a body without one, `PartMeshManager` wraps the
  pilot mannequin in a generated `CockpitSeat` holder;
- travel per body model comes from data (hatch and seat travel per model, default values for the
  rest), with the rear (+Z) as the direction.

## 5. Constraints

### 5.1 Body requirements (from the design owner, every body)
- An arm-joint socket on each flank, mid-height on the rear half of the side, visible from 3/4.
- No head and no neck socket on the model. A small built-in camera sensor sits flush in the
  top-front armour. `Socket_Neck` stays as an invisible marker at that camera, because
  `MechSocketLayout.BODY_REQUIRED` needs it.
- Left-right symmetric.
- Body clears the hip joints and the thigh swing at the shared waist height (today the Heavy body
  needed a 4.04 waist for that; at 3.001 the clearance has to come from the body's shape).

### 5.2 Project rules
- Godot 4.6.2 only. Each change is committed and pushed. Tests in `test/unit/`, and `./run_tests.sh`
  exits 0.
- Never stage other sessions' files.
- `AttackRigDisplay`, `MechaAnimation` and the pivots stay the authorities (ARCHITECTURE_AUTHORITY_MAP).
  This work changes models and data, not the pose pipeline.

## 6. Verification

1. **New `frame_shapes_verify`**, for every catalog model:
   - each section's model loads;
   - the composed rest equals the joint layout (hip, knee, ankle, body, shoulder and elbow heights
     match within 0.001);
   - thickness order: mid-thigh and mid-upper-arm cross-section width rise along the ladder (Standard
     and Valkyrion within 10% of each other);
   - triangle budgets hold;
   - bodies carry the required sockets.
2. **Existing tests that pin Heavy heights** are updated to the shared layout, not deleted:
   `frame_models_verify`, `frame_models_in_game_verify`, `socket_rest_follows_frames_verify`,
   `heavy_frame_fixes_verify`, `heavy_legs_motion_verify`, `leg_unit_models_verify`,
   `mech_socket_layout_verify`. The grounding, leg shake and swing tests run per leg type and must
   stay green.
3. **Armour fit**: render each model with its full armour set, then with armour removed. Armour
   encloses the thin Pre-Cog frame without gaps and does not clip into the thick Heavy frame.
4. **Renders** (temporary `tools/_probe_*`, deleted afterwards): a contact sheet of all 5 models
   side by side, standing, front and 3/4, at the same camera height (equal heights are visible),
   plus mid-punch and mid-run. The design owner approves each model's render against its concept.

## 7. Order of work

1. ADR 0007 and the shared layout in data. Heavy collapses onto it with today's Heavy GLBs scaled
   down in length. This is the first verifiable step: equal heights, all tests green.
2. Concept board for all 5 models, then the design owner's picks.
3. Build script library, then Heavy as the pilot model end to end (models, leg split, tests,
   renders).
4. Medium/High-Mobility, Valkyrion, Pre-Cog.
5. Standard on the pivot pipeline: its models, retiring the skinned drawing paths, and migrating
   their tests.

## 8. Left to the builder

- Exact radius curves, feature placement and polygon distribution within the budgets.
- The ComfyUI checkpoint and workflow. Check what is installed and clear `local_check` before
  running.
- Module layout of the Blender script, and whether it runs headless (`blender --background`) or
  through the Blender MCP.
- How the procedural box path is trimmed once models exist, as long as the bare and scrap stand-in
  keeps working.

## 9. Calls made while writing this (not decided by the design owner)

- The thickness factors in 4.2, and the rule that Standard and Valkyrion share a factor.
- The identity briefs in 4.3. They are starting points, and the concept picks overrule them.
- The triangle budgets in 4.5.
- The allowed horizontal ranges for shoulder x (±1.10 to ±1.40) and hip x (±0.60 to ±0.80). Replaced by
  ADR 0008: shoulders x 1.55 and hips x 0.95 for every frame, wider only.
- All frames keep the shared dark frame material. Identity comes from shape, not colour.
- Legs get a catalog `model_path` and a name-based split, like arms.
- Heavy is the pilot model, because it also carries the height change.
- The concept board is a private page for side-by-side picking. Chosen concepts are committed
  downscaled under `docs/concepts/frames/`.
- A new ADR 0007 records the shared joint layout.
