# ADR 0007: One joint layout for every frame

Status: Superseded by ADR 0008 (2026-12-16); kept as history. Its rule (one joint layout) stands, its numbers do not.

## Context
ADR 0006 let each leg unit set the mech's height, and each frame carry its own limb lengths. The Heavy
frame used that: hips at 3.30, a waist at 4.04 and limbs about 14% longer than Standard. The clip retarget
transfers joint angles, so a frame with longer limbs reaches different positions from the same clip.
Measured on the Heavy legs, the same run clip lifted the foot 14% higher and lengthened the stride 11%.
The game wants every frame to play the same run, punch and kneel the same way, and to tell frames apart
by their shape (docs/superpowers/specs/2026-12-11-frame-shapes-design.md).

## Decision
All frames share one joint layout; frames differ by thickness and shape.

- Every vertical value and every limb length is fixed (mecha-local metres): leg unit `Socket_Waist`
  (0, 3.001, 0); hips at y 3.001; knee 1.34 below the hip; ankle 1.291 below the knee (0.37 above the
  ground); body `Socket_Waist` (0, -0.84, 0), so the body pivot sits at 3.841; shoulders at y 0.42, z 0;
  elbow 0.6384 below the shoulder; `Socket_Neck` (0, 0.536, -0.16), an invisible marker for the
  built-in camera.
- A frame chooses only its horizontal spans: shoulder x from 1.10 to 1.40, hip x from 0.60 to 0.80.
- `FrameVariantData.sockets_for_frames` reads a model's sockets (or its table) and passes them through
  `conform_to_layout`, which keeps each socket's x and takes y and z from the Standard tables. Every
  frame uses `LIMB_JOINTS_STANDARD`.
- Thickness follows catalog weight (`FrameVariantData.THICKNESS_BY_FRAME_TYPE`: Pre-Cog 0.70, Standard
  and Valkyrion 1.00, Medium and High-Mobility 1.20, Heavy 1.45). It scales member cross-sections and
  the manipulator hand, never lengths.
- The body clears the hips by its own shape, not by a higher waist.

## Consequences
- The same clip gives the same pose on every frame; the mech is the same height on every frame, and
  the camera height lift (`rest_lift`) is zero for all of them.
- `LIMB_JOINTS_HEAVY`, the `EXTENDED` variant and its tables are deleted. `LEG_UNIT_SOCKETS_HEAVY` keeps
  only its wider stance (hips x 0.80, the top of the range: the Heavy house-style rebuild of 2026-12-12 needs
  it for the thighs to clear the cockpit cage).
- The High-Mobility leg unit's waist socket (3.60 in `roller_leg_unit.glb`) now conforms to 3.001, so
  roller legs no longer lift the mech by 0.6 m. Its pelvis turret still reaches 3.62 until the roller
  leg unit is rebuilt on this layout.
- Pinned by `test/unit/frame_shapes_verify` (every catalog model composes the layout heights) and
  `test/unit/mech_socket_layout_verify`.
