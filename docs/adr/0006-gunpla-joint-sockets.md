# ADR 0006: Gunpla-style joint sockets (legs set the height)

Status: Accepted. Phase 1 implemented; Phase 2 and 3 planned.

## Context
Pivot rest positions (`FrameVariantData.*_REST`) were hand-typed per frame variant.
The body did not own where the arms plug in, and nothing said that the legs decide
how high the mech stands. Swapping to a body with a different shoulder span, or to
a different Leg Unit (ADR 0001), meant retyping every number above the waist.

A Gunpla kit solves this with sockets: the torso has a shoulder socket on each side,
and the pelvis has a hip socket for each leg.

## Decision
- **Body sockets** (body-local, required on every body):
  `Socket_Shoulder_L`, `Socket_Shoulder_R`, `Socket_Neck`, `Socket_Waist`.
- **Leg Unit sockets** (mecha-local, origin = ground under the feet, required on every leg unit):
  `Socket_Waist`, `Socket_Hip_L`, `Socket_Hip_R`.
- **The legs set the height.** Body pivot = leg `Socket_Waist` - body `Socket_Waist`.
  Arms = body + shoulder sockets; Head = body + neck socket; legs = hip sockets.
- Joints inside a limb (elbow, knee, ankle) belong to that limb (`LIMB_JOINTS_*`).
- `MechSocketLayout` (`scripts/systems/mech_socket_layout.gd`) is the single authority
  that turns sockets into pivot rest positions (`compose_rest`) and validates them
  (`missing`, `is_valid_body`, `is_valid_leg_unit`).
- `FrameVariantData.*_REST` are **derived** from the socket tables and are read-only.
  `FrameVariantResolver.apply_rest` stays the only writer of pivot rest positions and
  also moves the socket markers.

## Phases
1. **Done.** Socket data and markers. `mecha_base.tscn` has `Body/Socket_*` and
   `LegUnit/Socket_*` markers; the node tree is otherwise unchanged (pivots are still
   siblings under the root). Every derived rest value equals the old table exactly.
2. **Planned.** Read sockets from the part glb itself (Blender empties named
   `Socket_*`, via `MechSocketLayout.sockets_from_scene`) so a new body or leg unit
   brings its own layout. Collision capsule and camera height follow the composed
   height. Needs a pre-tree hook in mech assembly (resolver lifecycle rule).
3. **Planned, needs its own decision.** Real hierarchy
   `LegUnit -> Pelvis -> WaistJoint -> Body -> Arms/Head` with clips played on a
   shared skeleton (`BoneAttachment3D` sockets) instead of `MechaClipRetarget`.
   This changes the upper/lower facing authority (root = upper body today) and the
   node paths used by ~60 scripts and 119 test files.

## Consequences
- Adding a frame variant means writing sockets, not a pivot table.
- `_follow_shoulder` and `HEAD_COLLAR_LOCAL` remain until Phase 3.
- The Leg Unit node is the pelvis: its waist socket sits on top of the pelvis block and its hip
  sockets on the flanks (every frame, Heavy included: waist 4.251, hips 3.751; ADR 0007 put every frame on one joint layout, ADR 0008 set its numbers). `MechaAnimation` turns the Leg Unit with the
  hip yaw about the waist axis and lifts it with the mean hip height, so the pelvis follows the
  running legs while the body turns on the waist socket. This gives the Phase 3 look without the
  hierarchy change.
- Pinned by `test/unit/mech_socket_layout_verify` (exact parity with the old tables,
  legs-own-height, missing-socket rejection, scene markers, resolver marker moves).
