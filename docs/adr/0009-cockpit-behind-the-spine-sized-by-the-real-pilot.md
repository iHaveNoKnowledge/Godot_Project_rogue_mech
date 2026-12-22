# ADR 0009: The cockpit stands behind the spine and is sized by the real pilot

Date: 2026-12-22. Status: accepted (owner). Replaces the torso and arm numbers of ADR 0008; its legs, waist and
container units stand.

## Context
Next to the owner's reference the mechs read as too wide: the width over the shoulder boxes was about the mech's height
(about 0.74 of it in the reference). The cause was the cockpit in the middle of the torso, 1.35 x 1.70 x 2.53 m, which
set the torso, which set the shoulders, which made the arms need 3 m to reach the crotch. The pilot in it was a
box mannequin.

## Decision
- **The cockpit stands behind the spine.** The torso is a spine, a shoulder girdle and two open rails in front of them
  that body armour covers; the cabin hangs behind.
- **The pilot who walks out is the one who sits in it.** `tools/pilot/seat_pilot.py` poses the on-foot model sitting and
  saves it as `scenes/pilot/pilot_seated.glb` (static, true size: 1.41 m tall sitting). The cabin's inner size,
  0.79 x 1.49 x 1.23 m, is that pilot plus room to slide in and out. **The cabin may not be made smaller than the pilot.**
- **One torso generator for every frame**, `tools/frames/torso.py` (Standard, light for Valkyrion and Pre-Cog, Medium,
  Heavy). Frames differ in member size and how closed the cabin is. The Standard body keeps the owner's hand-made
  shoulder bridges and waist core (`standard_body_parts.json`).

| Joint | Value (was) |
|---|---|
| Shoulders | x 1.42 (1.55; Standard 2.014), y 0.231 on the body (0.42) |
| Neck | y 0.330 (0.536) |
| Hips | x 0.74 (0.95), y 3.751 unchanged |
| Elbow | 1.05 below the shoulder |
| Fist | 1.05 below the elbow (Heavy 1.15; Standard's closed fist 1.51) |
| Arm width | 0.86 of the first drawing (`ArmLength.ARM_WIDTH`) |

- Every body's shoulder mount ends at 1.08 m, so any arm meets any body.
- Reach: shoulder to closed fist 2.56 m; the crotch is 2.48 m away.
- Armour: the sets stay drawn as they were; `tools/armor/proportions.py` refits them (narrower and lower in front, over
  the cabin behind, bigger sensor head, smaller shoulder boxes, thigh plates up over the hip).
- Melee reach did not change (`MELEE_STD_ARM` moved with the arm).

## Consequences
- The hatch and seat travel are the same for every body model (`COCKPIT_HATCH_TRAVEL`, `COCKPIT_SEAT_TRAVEL`).
- The recipes in `tools/frames/recipes/` make limbs and leg units only.
- Bosses with their own body (Thanatos) keep the procedural torso, with the real pilot on a generated seat.
- Pinned by `pilot_seat_verify`, `frame_shapes_verify`, `mech_socket_layout_verify`, `wanzer_armor_sets_verify`.
