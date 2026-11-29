# ADR 0001: Leg Unit and Head merged into Body (slot level)

Status: Accepted (planned; Step 1 not yet implemented)

## Context
The mech currently has six slots (`head`, `body`, `arm_left`, `arm_right`, `leg_left`, `leg_right`).
Design wants fewer, coarser parts: both legs are one **Leg Unit**, and the **head** is part of the **Body**.

## Decision
- The *slot / data* model changes: `GlobalData.MECHA_SLOTS` becomes `body`, `arm_left`, `arm_right`, `leg`.
- The *3D scene nodes stay* (`Head`, `Body`, `LegLeft`, `LegRight`). Animation, IK and walking keep driving the two legs separately.
- Head effects (spread, lock-on, HUD glitch, pilot light) become consequences of **Body wear**, not a separate head part.
- Legacy saves keys `leg_left`/`leg_right` map to `leg`; `head` maps to `body` (migration in `save_game_io.gd`).
- Leg capacity comes from the Leg Unit's `load_capacity`.

## Consequences
- Many scripts/resources/tests reference the old slot keys; they must be migrated in the same change set.
- Phases R20-I*, R22, R23 (innerframe run-cycle, two-leg animation) are not reopened; only slot lookups change.
- Pilot Survival invariant is unchanged: a destroyed mech still does not end the run by itself.
