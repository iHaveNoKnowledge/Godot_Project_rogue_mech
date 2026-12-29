# ADR 0010: One hand or two comes from the weapon's weight against the arm's power

Date: 2026-12-27. Status: proposed (rule given by the owner; the 0.7 scale is taken from the existing guns).

## Context
Only the Railgun and the Minigun could ask for a second hand (`two_handed` + `power_required`). Every other weapon was
one-hand on any arm, whatever it weighed, and no pose put the second hand on a gun.

## Decision
- A hand weapon needs `WeaponPart.grip_load()` of arm power to be held in one hand: `weight * GRIP_LOAD_PER_WEIGHT`
  (0.7). The two hand-set guns already sat on that line (26 -> 18, 20 -> 14) and keep their numbers.
- Arm power is the holding arm's own: chassis power + that arm frame's `carry_bonus` (`GlobalData.get_arm_power`).
- Arm power below the load: both hands. The other hand's weapon is stowed. At or above it: one hand, the other is free.
- `arm_load` (or `power_required` on a `two_handed` weapon) replaces the weight-made load. Shields are strapped to the
  forearm and shoulder mounts carry the weight themselves, so weight asks nothing of them.
- `WeaponPart.requires_two_hand()` is the only place that decides; `Valkren` applies it to a mech of any side (ADR 0011).
  `HandlingResolver`, `WeaponManager` and the poses (`MechaAnimation`, `TwoHandHold`) read it.

## Consequences
- Weak arms cannot dual-wield heavy guns. Tuning is one constant, or `arm_load` per weapon.
- Allies hang their weapons in their hands after the body is built (they used to hang at the mech root) and hold them.
- Pinned by `grip_weight_rule_verify` and `two_hand_hold_verify`.
