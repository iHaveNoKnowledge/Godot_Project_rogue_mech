# ADR 0002: Decoupled Legs Facing (upper body aims, lower body travels)

Status: Accepted (player mech only; enemies and AI pilots unchanged)

## Context
The player's mech used one yaw for the whole body. Running diagonally while shooting sideways meant the legs and torso could not face different directions. The design wants the upper body (torso, arms, head, weapons) to face the aim direction, while the legs face the travel direction.

## Decision
- The root `CharacterBody3D` yaw is the **upper body** and always follows camera aim for the player (`MechaController.decoupled_legs`, default true, player-driven only).
- The **legs** take a yaw relative to the root through `MechaLegsFacing` (`scripts/mecha/mecha_legs_facing.gd`):
  - Travel within 90 deg of aim: legs turn to travel, forward gait (`run` clip).
  - Travel more than 90 deg from aim (S, A+S, S+D): legs stay in the front half, and locomotion goes to the procedural gait (reverse flag). Legs never turn more than 90 deg from aim, so no full-turn lower body is needed.
  - At rest, legs recentre to aim.
- Leg yaw is applied as an offset on each hip joint (`LegLeft`/`LegRight`) on top of the gait's own yaw. Node paths and rest positions do not change.
- **Single source of truth:** the only authored locomotion clip is `run` (`MechaRig.CLIP_RUN`). The `sprint_kimodo` and `ai_run` substitutes were removed. A missing `run` clip means procedural, never a different animation.
- **Backward locomotion** stays procedural (`MechaWalkingSystem`) until a real backward clip is authored and registered beside `CLIP_RUN`. It then replaces the procedural branch.

## Consequences
- The strafe overlay (`_update_clip_strafe_overlay`) is skipped while decoupled, because the leg yaw now turns the stride itself.
- A pivot node (`LegsPivot`) was considered and rejected for now. Reparenting the legs would change paths and rest positions across about 15 files for no visible gain. Per-hip yaw gives the same stride direction.
- Foot IK ground rays and ankle alignment still use the root basis. Feet can be off when the legs are yawed far from the root; this is not yet verified in game.
- Enemies keep yaw-to-travel until they are moved to this model in a later change.
