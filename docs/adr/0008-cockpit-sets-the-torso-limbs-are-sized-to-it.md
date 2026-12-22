# ADR 0008: The cockpit sets the torso's size; the standard limbs are sized to it

Status: Accepted (owner, 2026-12-16). Replaces the numbers in ADR 0007. Its rule stays: one joint layout
for every frame.

## Context
A pilot has to fit in the cockpit, so its tub has one fixed size (about 1.35 m wide and 2.6 m deep in
mecha-local metres). On ADR 0007's limb lengths the torso around it looked too big for the arms and legs.
The owner decided that the cockpit is the base measure and the limbs are sized to it, and that the new
proportions are the standard for every mech, at scale 1.0: nobody multiplies a size factor.

## Decision
The shared joint layout, in mecha-local metres:

| Joint | Value |
|---|---|
| Hips | y 3.751, x 0.95 (Standard Frame: x 1.167, see "Hips width") |
| Waist | y 4.251, 0.5 above the hips: the room for the pelvis |
| Knee | 1.675 below the hip |
| Ankle | 1.6135 below the knee (0.4625 above the ground) |
| Body pivot | y 5.091 (body waist -0.84, unchanged) |
| Shoulders | y 0.42 on the body, x 1.55 (the minimum; see "Per-frame default span") |
| Elbow | 0.798 below the shoulder |
| Fist | 0.90 below the elbow (Heavy 1.00) |

- The cockpit tub, body frames and body armour keep their size.
- Every frame uses these spans. A frame may only be wider, never narrower. (Still true after the per-frame
  default span of 2026-12-19.)
- A model authored in metres on this layout is drawn 1:1.
- Arm and leg containers have their own unit, `MechaScaleSystem.LIMB_WORLD_SCALE` (2.1 m per unit; the torso
  keeps 1.68). It converts content authored in container units: procedural limbs and the frame GLBs.
- All frames are drawn on their pivots. No frame type has a skinned model
  (`FrameVariantData.skinned_model_by_frame_type` is empty). The innerframe model stays the hidden pose
  source of the swings.

## Consequences
- Every mech is 0.75 m taller at the hips. `TRUE_HEIGHT`, the scene capsule, the combat and hangar cameras
  and the hangar stance moved with it. `rest_lift` is 0 for every frame again.
- Run cadence: `natural_speed` grew with the legs (Standard 10.625), so the feet do not slide.
- The Standard frame draws its own model (2026-12-19): the owner's hand-made inner frame on this layout
  (`standard_*.glb`, `tools/frames/standard_innerframe.py` then `tools/frames/standard_fixups.py`), with a
  rear-opening cockpit like Heavy and Medium. It no longer shows the procedural frame.
- The skinned drawing paths in `AttackRigDisplay` have no user in the game now. They are kept, with their
  tests registering a model themselves, as before.
- Gameplay numbers (move speed, weapon and melee range) did not change.
- Pinned by `frame_shapes_verify`, `mech_socket_layout_verify` and `wanzer_armor_sets_verify`.

## Hips width (2026-12-22)

The Standard Frame's hips sit at x ±1.167, not 0.95. Its leg unit model (`standard_frame_leg_unit_table.glb`) is
built with its hip sockets at that span, and `FrameVariantData.LEG_UNIT_SOCKETS_STANDARD_FRAME` matches it.
Every other leg unit (Valkyrion, Pre-Cog, Heavy, High-Mobility roller) keeps the 0.95 hips of the table, because its
model is built to them. So the table is no longer one row for every frame: the hips row is the default, and the
Standard Frame is the exception. The frame rule still holds: a frame's horizontal spans may be wider than the
layout's, never narrower.

## Shoulders follow the armour (2026-12-16)

The shoulder span (x 1.55) is the least span. When the armour a mech wears would leave less than 0.1 m between
the torso and the upper arm, both shoulders slide out until it does, at most 0.3 m per side
(`scripts/systems/shoulder_span.gd`).

- The width is measured on the armour as worn, because Medium and Heavy cages spread the same torso armour wider
  (half width 0.94 on Standard, 1.16 on Medium, 1.24 on Heavy).
- `ArmorPart.shoulder_push` on a body or arm armour replaces the measurement.
- Only the axles get longer. The cockpit, the torso and the arms keep their size.
- It is worked out when a loadout is built. Armour that breaks in combat does not move the arms.

## Per-frame default span (owner, 2026-12-19)

The shoulder x 1.55 above is now the shared MINIMUM, for frames that have no default span of their own.

- Every frame has its own default shoulder span: where its shoulder joints stand with no armour. It is data
  (`ShoulderSpan.DEFAULT_SPAN`, by the body's catalog frame type), not the shared minimum.
- Standard's default is the owner's hand-made reference width: x 2.014, the shoulder ball measured at 2.0138 on the
  reference by `tools/frames/standard_innerframe.py` (`measure_joints()`). Every other frame keeps the minimum for now.
- When a body or arm armour is worn, the shoulders push out only if the armour needs more room than the frame's
  default gives: push = the room needed past the default, with the same 0.1 m clearance and the same 0.3 m cap per
  side. If the frame is already wide enough, the push is 0 and the default is used as is.
- The push never makes the span narrower than the frame's default.
- The push is worked out when a loadout is built, not when armour breaks in combat. When armour is destroyed the arms
  stay at their current span until a new frame is installed or the loadout is rebuilt. They go back to the frame's
  default only when no armour that sticks out sideways remains.
- An authored `ArmorPart.shoulder_push` is the push itself and goes on top of the frame's default (owner): on
  Standard an authored p stands the shoulders at 2.014 + p, capped at 0.3 m as before. Without an authored value the
  push is the measured room needed past the default.
- A body's own shoulder mount reaches its default span (the Standard body's hinged shoulder bridges end at
  1.624 m, 0.005 m short of the arm's shoulder ball). The slid-out shoulder axles bridge only the push past it, so a bare
  Standard draws none. The body armour wraps the cockpit, not the bridges.
- Pinned by `standard_span_default_verify` and `shoulder_span_verify`.

## The pelvis (2026-12-16)

With the waist at hip height there was no room for a pelvis, and the legs looked as if they grew out of the
torso. The waist now stands 0.5 m above the hip axles and every frame draws a pelvis there.

- The pelvis belongs to the legs: it is the leg unit model under `LegUnit`, so it turns with the legs and not
  with the torso. All leg units share one shape (`tools/frames/recipes/pelvis.py`) at their frame's thickness;
  Standard legs use `standard_frame_leg_unit.glb`; Valkyrion and Pre-Cog legs use `standard_leg_unit.glb`.
- The procedural torso no longer draws pelvis pieces.
- Pelvis armour is leg armour: a `PelvisShell` mesh in the leg GLB (metres from the midpoint between the hips),
  or a procedural stand-in, under `LegUnit/PelvisArmor`.
