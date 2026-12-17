# Addendum: The Frame Owns Its Model — Proposal

Date: 2026-12-02. Status: proposal for the design owner's decision.
Extends: `docs/superpowers/specs/2026-12-02-valkren-assembly-and-hangars-design.md` (the assembly
spec, on `feat/attack-actionforge-retarget`). If accepted, it replaces that spec's non-goal "Armor
drawn on the skinned frame model ... is separate work" (section 3) and changes how 6.2 / 6.5 pick
the drawn model.

## 1. Problem

The design owner made `innerframe_attack_clips.glb` to be the Standard Frame's model. In code it is
not the frame's model; it is a second drawing laid over the mech:

1. Each slot's frame item (for example `frame_body_01` "Standard Core Structure",
   `model_path = mech_cockpit_tub.glb`) is drawn by `PartMeshManager` as pivot meshes: rigid pieces
   under the joint nodes (`Body/FrameMesh`, `ArmLeft/FrameMesh`, `ArmLeft/ForearmLeft/FrameMesh`, ...).
   This always happens, for every frame type.
2. Separately, `FrameVariantData.SKINNED_MODEL_BY_FRAME_TYPE` maps the frame *type* name
   `"Standard Frame"` to the skinned model. When every section is that type,
   `AttackRigDisplay` (created by `MechaAnimation`, and by the hangar panel for the showroom) loads
   the model, copies the pivot pose onto its bones every physics frame, and hides the pivot
   `FrameMesh` nodes.
3. The pivots stay the gameplay skeleton. Locomotion, IK and AI write the pivots; damage and hit
   tests read the pivot meshes.

Consequences seen so far:

| Symptom | Cause |
|---|---|
| Training Room showed the pivot frame in UI mode; the model appeared only after TAB | The mech is frozen in UI mode, and only `MechaAnimation._physics_process` draws the overlay. Patched by `refresh_frozen_frame` (`dffc055f`). |
| No armour on the Standard Frame | The overlay hid every `ArmorMesh`. Patched by carrying armour onto the bones (`c00bceb0`). |
| Frame damage cracks are not visible on the Standard Frame | `ArmorDamageVisuals` registers only the pivot `FrameMesh` containers as the frame layer; those are hidden. The model's meshes are never registered. |
| Cockpit hatch opens on hidden geometry | `set_cockpit_open` animates the frame carriage inside the (hidden) tub. |
| Hits are judged on geometry the player does not see | `MechaHealthBase` coverage and hit distance use pivot mesh AABBs; the visible frame is the model, drawn at `DISPLAY_SCALE 0.75` with different proportions. |

Root cause: the model is chosen from a type-name table and drawn by an animation-side display. It
is not part of what a frame item is, so every new consumer (Training Room, hangar, damage visuals,
cockpit, ragdoll) has to remember the overlay separately.

## 2. Goal

The frame definition says how the frame is drawn. A mech has one drawn frame. Pivots stay as the
invisible gameplay skeleton. Armour, damage visuals and the cockpit attach to what is drawn.

## 3. Proposal

### 3.1 Frame model set (new data)

A `FrameModelSet` resource (`res://resources/frame_models/*.tres`), one per skinned model:

```gdscript
class_name FrameModelSet extends Resource
@export var model: PackedScene            # innerframe_attack_clips.glb
@export var display_scale: float = 0.75   # today's AttackRigDisplay.DISPLAY_SCALE
@export var pivot_bones: Array            # pivot path -> bone(s)     (today's PIVOT_BONES)
@export var section_meshes: Dictionary    # section -> mesh prefixes  (today's SECTION_MESH_PREFIXES)
@export var armor_segments: Array         # pivot -> bone -> meshes    (today's ARMOR_FOLLOW)
@export var hidden_helpers: Array         # meshes never drawn         (today's HIDDEN_HELPERS)
```

The three tables move out of `AttackRigDisplay` into data, so a second skinned frame (Heavy,
Valkyrion) is a new `.tres`, not new code.

### 3.2 Frame definitions point at it

A frame catalog entry (the definition a `FrameItem` points at) gains `frame_model_set` (resource
path, or empty). Standard entries in every slot point at `standard_innerframe.tres`. Entries without
it keep today's pivot drawing. `SKINNED_MODEL_BY_FRAME_TYPE` is removed.

### 3.3 Valkren decides the drawn model

`Valkren.frame_model() -> FrameModelSet`: the set every frame item shares, or null when they differ
or one has none. This replaces `frame_type()` as the decider of the drawn model (6.2 line
"decides the skinned model"); `frame_type()` stays for stats. `to_loadout()` carries the chosen set.

### 3.4 Drawn once, at assembly

`ValkrenSpawner` / `PartMeshManager.refresh_from_loadout` attaches the model when the loadout has a
set: one `FrameModel` node under the mech root, posed at rest immediately. For the sections the model
owns, `PartMeshManager` does not build pivot frame meshes at all (no hidden duplicates). The cockpit
and armour are attached in the same pass (3.6, 3.7).

Per-frame work is only animation: a `FrameModelDriver` (today's pose copy, `show_pivot_pose`, moved
out of `AttackRigDisplay`) copies the pivot pose onto the bones and plays attack clips. Correct
drawing never depends on the mech processing, so the Training Room and hangar need no special sync
(`refresh_frozen_frame` and `HangarGaragePanel.sync_showroom_frame` go away).

### 3.5 Armour on the model's bones

Each slot's armour scene rides the bone named in `armor_segments` (the follow math of `c00bceb0`,
or `BoneAttachment3D` nodes created at assembly). FitCavity armour is fitted to that segment's model
meshes (`ArmorFrameFit`, `81ecf9ba`). Armour definitions do not change.

### 3.6 Damage, hit tests and loss

- `ArmorDamageVisuals` registers the model's section meshes as the frame layer of their slot, so
  frame cracks land on the visible frame.
- `MechaHealthBase` coverage and hit distance read the drawn meshes: model sections plus armour on
  the bones (decision 5.3).
- Section loss hides that section's model meshes (today's `sync_sections`) and its armour.
- Ragdoll / debris clone the broken section's model meshes at their posed transform.

### 3.7 Cockpit

The cockpit tub (`mech_cockpit_tub.glb`, hatch carriage, pilot seat, fitted for 160–185 cm pilots)
stays a rigid piece attached to the torso bone, inside the body armour, so the hatch, boarding and
pilot fit keep working as tested (decision 5.2).

## 4. Alternatives

- **A. Keep the overlay, patch each consumer.** What `feat/armor-fit-to-frame` does now. Smallest
  change, but two drawings of one frame stay, and every new consumer can repeat the Training Room bug.
  Fine as an interim, not as the design.
- **B. Frame owns its model (proposed).** One drawing, data-driven, works for frozen mechs. Costs the
  damage/hit/ragdoll/cockpit moves in 3.6–3.7.
- **C. Fully skinned mech (armour skinned too).** Best deformation at joints, but every armour scene
  would need weights for the frame's skeleton, which breaks modular armour swapping. Rejected.

## 5. Decisions needed from the design owner

1. **Mixed frames.** Whole mech only (a mixed Valkren draws pivots, as today), or per section (the
   model draws only its own sections and other frames' pivot meshes fill the rest)? Per section needs
   the joints of both to line up (5.5).
2. **Cockpit.** Rigid tub on the torso bone (proposed), or part of the skinned model?
3. **Hit tests.** Drawn meshes as in 3.6 (closest to what the player sees), or bone-attached hit
   volumes per section (cheaper, needs authoring)?
4. **Other frame types.** Do Heavy and Valkyrion get their own `FrameModelSet` later, or stay pivot?
5. **One set of proportions.** The model is scaled 0.75 to roughly match the pivot layout
   (`AttackRigDisplay` notes: rig head 5.81 vs pivot head 4.38). Should the pivot rest positions be
   derived from the model's bones instead, so the gameplay skeleton and the drawing cannot disagree?

## 6. Where it fits in the phases

Insert **phase 1b, Frame model ownership**, right after phase 1 (the Training Room is the first
consumer of the spawner): `FrameModelSet` + `standard_innerframe.tres`, `frame_model()`, drawing at
assembly, `FrameModelDriver`, armour on bones, cockpit on the torso bone, damage visuals and hit
tests on drawn meshes. Phase 2 and 3 then spawn enemies, allies and the player through the same
drawing path with nothing extra.

## 7. Testing

- A Standard Valkren spawns one `FrameModel` and no pivot `FrameMesh` meshes for its sections; a
  mixed Valkren draws pivots (or per section, per decision 5.1).
- Drawing is correct with the mech's processing off (Training Room UI mode, hangar).
- Armour rides its bone and is fitted to the model segment (keeps `skinned_armor_follow_verify` and
  `armor_frame_fit_verify` checks).
- A frame hit puts the crack on the model's section meshes; a lost section hides its meshes and armour.
- Cockpit hatch opens and the 160–185 cm pilot fit still passes on the torso-attached tub.
- `./run_tests.sh` green at the end of the phase.

## 8. Reused from the interim work (`feat/armor-fit-to-frame`)

- `ArmorFrameFit` (FitCavity fit, reset-to-authored, AABB helpers) is used as is.
- The bone-follow math (`AttackRigDisplay._bone_frame`, `follow_armor`) moves into armour attachment.
- `refresh_frozen_frame` and the Training Room refresh are removed once drawing happens at assembly.
