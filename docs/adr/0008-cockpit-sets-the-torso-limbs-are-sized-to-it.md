# ADR 0008: The cockpit sets the torso's size; the standard limbs are sized to it

Status: Accepted (owner, 2026-12-16). Replaces the numbers in ADR 0007. Its rule stays: one joint layout
for every frame.

> **Changed by ADR 0009 (2026-12-22):** the cockpit moved behind the spine and got smaller; shoulders 1.42, hips 0.74,
> elbow 1.05, fist 1.05. The torso, shoulder and arm numbers below are history.

## Context
A pilot has to fit in the cockpit, so its tub has one fixed size (about 1.35 m wide and 2.6 m deep in
mecha-local metres). On ADR 0007's limb lengths the torso around it looked too big for the arms and legs.
The owner decided that the cockpit is the base measure and the limbs are sized to it, and that the new
proportions are the standard for every mech, at scale 1.0: nobody multiplies a size factor.

## Decision
The shared joint layout, in mecha-local metres:

| Joint | Value |
|---|---|
| Hips | y 3.751, x 0.95 |
| Waist | y 4.251, 0.5 above the hips: the room for the pelvis |
| Knee | 1.675 below the hip |
| Ankle | 1.6135 below the knee (0.4625 above the ground) |
| Body pivot | y 5.091 (body waist -0.84, unchanged) |
| Shoulders | y 0.42 on the body, x 1.55 (the minimum; see "Per-frame default span") |
| Elbow | 1.25 below the shoulder (0.798 until 2026-12-22, see "Longer arms") |
| Fist | 1.30 below the elbow (Heavy 1.40; Standard's closed fist 1.76) |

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
- The Standard hand (2026-12-20) is the owner's hand-made hand with fingers (`tools/frames/standard_hand.py`), hanging
  from the forearm's wrist face at the reference's size. It closes to the reference's fist when it holds a weapon
  (`FrameHandPose`). Owner decision (2026-12-20): the Standard weapon grip (`mounts.hand`) is the closed fist, 1.76 m
  below the elbow (1.36 before the longer arms), not the 1.30 fist point above. Muzzles and the melee strike point move with it; the melee reach
  follows the grip (+0.46 m for Standard). See `docs/ai/OPEN_ISSUES.md` Issue 6.
- The skinned drawing paths in `AttackRigDisplay` have no user in the game now. They are kept, with their
  tests registering a model themselves, until the Standard frame model lands.
- Gameplay numbers (move speed, weapon and melee range) did not change.
- Pinned by `frame_shapes_verify`, `mech_socket_layout_verify` and `wanzer_armor_sets_verify`.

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

## Longer arms (2026-12-22)

Owner: the arms looked short; they must be long enough to cup the crotch between the legs. The elbow drops from 0.798
to 1.25 m below the shoulder and everything below the elbow moves 0.40 m further down.

- Only the member between two joints gets longer. Shoulder ball, elbow, wrist, hand and thickness stay as drawn. One
  map does it for the frame models and the armour (`tools/frames/arm_length.py`) and for the procedural arms
  (`scripts/systems/arm_length.gd`).
- Melee reach did not change: `MELEE_STD_ARM` moved with the arm. Muzzles and strike points follow the hand.

## Standard frame colours and detail (2026-12-22)

`tools/frames/standard_details.py`, the last step of `standard_fixups.py`, gives the hand-made Standard parts steel
colours by job and adds machinery (rams, hoses, covers, grilles, bolts) as extra surfaces of the same nodes. Its
triangle budgets are higher than the other frames': body 6000, arm 5000, leg 5500.

## The pelvis (2026-12-16)

With the waist at hip height there was no room for a pelvis, and the legs looked as if they grew out of the
torso. The waist now stands 0.5 m above the hip axles and every frame draws a pelvis there.

- The pelvis belongs to the legs: it is the leg unit model under `LegUnit`, so it turns with the legs and not
  with the torso. All leg units share one shape (`tools/frames/recipes/pelvis.py`) at their frame's thickness;
  Standard, Valkyrion and Pre-Cog legs use `standard_leg_unit.glb`.
- The procedural torso no longer draws pelvis pieces.
- Pelvis armour is leg armour: a `PelvisShell` mesh in the leg GLB (metres from the midpoint between the hips),
  or a procedural stand-in, under `LegUnit/PelvisArmor`.
