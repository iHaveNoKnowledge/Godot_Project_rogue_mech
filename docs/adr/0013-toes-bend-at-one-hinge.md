# ADR 0013: Toes bend at one hinge

Date: 2026-12-28. Status: accepted (owner: "the foot must move like toes do, or the run looks as if it bounces twice").

## Context
The foot was one stiff piece on the ankle. In the run the heel lifts while the mech still stands on the foot, so the foot
turned about its claw tips: they went up to 0.8 m into the floor. The run's landing height (`_run_landing_shift`) was
measured from those tips. It also took the other foot's swing, which passes close to the floor, for a landing. The pelvis
moved between these wrong heights on top of the clip's own bob.

## Decision
- **One toe hinge for every mech** (`FootToes`): 0.31 m ahead of the ankle and 0.31 m below it, the Standard frame's toe
  drum. A model part under the ankle with "toe" in its name hangs from it, in frames and in armour.
- **Frames**: `tools/frames/split_toes.py` moves the claws of `leg_foot_*` into `leg_toe_*`, without touching vertices. Run
  it after a leg model is rebuilt.
- **Armour**: a set that ships a `ToeShell` bends. A set whose foot is one piece keeps the frame's toes straight inside it.
  Only tankmech has a `ToeShell` today.
- **The bend follows the ground** (`FootToes.bend_for`, `MechaAnimation._bend_toes`): the toes hang relaxed until their tips
  would enter the ground, then lie on it, up to 62 degrees. It is worked out from the pose, so every clip and stance has it.
- **A landing is measured at the ball and heel** when the toes bend, and only while the foot moves back under the mech.
- The clip's knee and ankle only pitch: the standing splay used to stay on them and rolled the sole 14 degrees in the run.

## Consequences
- Standing, the toes are flat and settle slowly, so the mech stands on its sole and the legs do not twitch.
- With tankmech the pelvis rises once per step and no foot goes more than 0.12 m into the floor. Pinned by
  `toe_joint_verify`.
- One-piece feet keep the old tip contact at push-off until their sets get a `ToeShell`.
