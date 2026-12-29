# ADR 0014: One table for the standing pose, measured from the owner's picture

Date: 2026-12-28. Status: accepted (owner).

## Context
The owner asked for the mechs to stand exactly as in a reference picture, closed fists included, adding nothing. The pose was
written out twice, in `MechaAnimation` (battle) and in `HangarGaragePanel` (showroom), and a test kept the two copies equal.

## Decision
- **`MechaStance.COMBAT` is the pose**, right side only; the left mirrors it. Battle and showroom both read it.
- **The angles are measured.** The picture shows the machine from the front and from behind. A jointed skeleton with our
  mech's bone lengths was fitted to both views at once. Our hips are narrower than the picture's, so the legs spread
  a little more than its do to put the feet in the same places.
- **The table names no height.** In battle the grounding finds the pelvis (0.47 m lower than on straight legs); in the showroom
  `_stand_on_floor()` lowers the mannequin by what the bent legs lift its soles.
- **`MechaFootIK.level_ankle` levels the sole exactly.** Adding up the leg's angles, as before, tilts it 4 degrees once a leg
  is bent, spread and turned out together.
- **An empty hand is a fist** (`FrameHandPose.FIST_DEG`), tighter than the grip round a handle. The thumb's first piece carries
  the palm block of the owner's hand model, so only its tip folds.

## Consequences
- Every mech stands this way: player, allies, enemies. Kneeling, running, dashing and jumping keep their own poses.
- Every frame's hand has finger joints since ADR 0016, so every empty hand closes.
- Pinned by `hangar_posture_parity_verify`, `test_standing_posture_verify`, `standard_hand_verify`.
