# ADR 0015: The armour sets the outline and grows only where a frame needs it

Date: 2026-12-28. Status: accepted (owner).

## Context
Armour with a `FitCavity` is stretched to hug its frame, so one set comes out thin on a thin frame and thick on a thick one. The
owner wants the limbs in the reference picture's proportion to the torso, a bare frame allowed to look small, every frame equally
big once armoured, and the armour to fit every frame, bigger ones too, by itself.

## Decision
- **A `FitRoom` marker says how much room a shell has inside.** Size = the larger of the drawn size and the frame plus the
  drawn wall. It is worked out per limb and per axis (width, depth), when the mech is built. Never below 1, never in length, at most 1.8.
- **The frame's real surface is measured**, only between the marker's lower and upper end, so a joint ball or a hand next to
  the straight part does not count (`ArmorFrameFit.frame_box`).
- **The shoulder pod and the pelvis grow the same way**, round the shoulder ball and the hip balls.
- **tankmech's sizes are measured in the picture**: shin 1.17 x 1.59 m, thigh 0.93 x 1.15, forearm 0.79 x 0.92, upper arm
  0.66 x 0.79. The shoulders move out 0.25 m to make room (ADR 0008, `shoulder_push`).
- **Bulwark, Drover and Sentry were redrawn to the same rule** (2026-12-29), each keeping its character. How much frame shows
  tells the weight: Bulwark is closed but for the joints, Drover has a window along each limb, Sentry is loose plates on
  spars. The frame may show between plates (owner: normal, and part of the look); it never comes through one.
  `tools/armor/limbs.py` holds what the four sets share.
- **The torso keeps its size.** It is as small as a seated pilot allows (ADR 0009), so it stays larger than the picture's.

## Consequences
- Frames 01, 03 and 04 wear tankmech at exactly the same size. Alaya-Vijnana (02), the thickest, widens the thigh by 6 %.
- No shipped set uses `FitCavity` any more; the game still reads it. A shell with both markers follows `FitCavity`.
- All four sets have two-prong feet with the toe hinge of ADR 0013. Shoulder push: Bulwark 0.25 m, Drover 0.20, Sentry 0.15.
- The hip covers end 5 cm under the waist so the torso can turn above them. Frame 02's larger hip balls show behind them.
- Pinned by `armor_grows_to_frame_verify` (all four sets on all four frames, and on a frame 1.4 times thicker) and `tankmech_proportion_verify`.
