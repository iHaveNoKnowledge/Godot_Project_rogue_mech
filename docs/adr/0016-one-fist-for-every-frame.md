# ADR 0016: One hand for every frame, solid, jointed and in proportion

Date: 2026-12-29. Status: accepted (owner). Second version, the same day.

## Context
Only the Standard frame had fingers that bend; the other three drew a fixed, half-open hand in code. Beside the reference
picture every hand was too small. The first version grew the Standard hand to a 0.71 m wide fist. The owner's verdict: too
wide for its length, finger faces missing (its panels are open shells), and the thumb closed in the wrong place. He sent a
picture of a mechanical fist to follow.

## Decision
- **Every arm carries the same model hand**, each frame in its own metal. The hand drawn in code is gone.
- **Longer than wide**: 0.58 m over the four fingers, 0.82 m from the wrist to the end of the fist, the same on every frame, bare or armoured.
  The hand is part of the frame, so armour does not resize it.
- **A finger is three solid blocks** on paired hinge discs, every block closed on all sides. In a fist the fingertips
  lie against the heel of the palm.
- **The thumb is three blocks** on the front of the palm. Its last block lies over the index and middle finger.
- **Each joint carries its own angles** (`grip_deg`, `fist_deg` in the model's extras). `FrameHandPose` has no table.
- **The weapon mount sits in the channel between palm and fingers**: 1.66 m below the elbow (was 1.51).

## Consequences
- The owner's hand-made hand is no longer drawn; `standard_hand.py` and `standard_hand_L.json` keep it.
- The two-hand hold turns the hands of all four frames.
- A hand is 2492 triangles.
- `tools/frames/frame_hands.py` builds them and replaces the hand on a finished arm. Pinned by `hand_assembly_verify`
  (size, solid blocks, thumb) and `standard_hand_verify`.
