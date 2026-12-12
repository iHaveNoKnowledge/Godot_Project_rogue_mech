"""Heavy Frame (catalog *_04): the house walking tank with its armour taken off (frame shapes spec 4.3).

A steel structure, not a skeleton: chamfered box-section beams, I-beams, C-channels, gusset plates, bolted
brackets, cross bracing, octagonal joint housings and exposed hydraulic pistons, with see-through gaps between
members. Every angle is 90 or 45 degrees; nothing is round except the pistons. No head: a sensor block sits flush
in the top front of the cage. One frame colour. The stocky bulk of the references (design_valkren, the owner's
photos) is armour: each limb member here is about half to two-thirds as wide as the "line" armour block over it
(measured on the mech: thigh armour 0.96 x 0.81 m, shin 0.96 x 0.84 m, forearm 0.71 x 0.74 m, foot 0.81 x 1.0 m).

Heavy's variation (spec 4.3 table): doubled, larger shoulder-mount frames (two gusseted brackets per side around a
bearing block); extra-thick shins (two deep C-channel side members, cross-braced in front, with two big exposed
pistons behind); the widest stance (hips at x 0.80, the top of the layout range). Flat claw feet with three splayed
claw toes.

Units and axes: Blender (+X right, +Y front, +Z up). Limb pieces: container units around each piece's joint,
drawn as the LEFT limb (outboard is -X). Body: container units (mesh_units "container"), origin at the Body
pivot. Leg unit: metres from the ground. Cross-sections and radii are Standard-equivalent values times THICKNESS
(k()); paths (positions and lengths) are the Heavy's own and are never scaled.

The body is the exception to "smaller than the armour" (spec 4.3): a box cage of beams around the cockpit tub
(TUB, the box frame_models_verify seats; all eight corners in the cage's bounds, none in a member), sized by the
tub, not by the thickness. Its front-bottom is a 45-degree chin (CHIN_Z, CHIN_Y): the punch swing bows the body frame
up to 70-90 degrees and turns it 45-64 degrees, which sweeps the raised left thigh through that region of body space
(the tub box's two front-bottom corners included), so no member may sit there. The two front-bottom tub corners lie
under the chin, inside the cage's bounds but outside its hull. The cockpit opens at the rear (spec 4.7):
  - the hatch (SlidingCarriage) is a door on the cage's rear face (hatch_door) plus two guide rails that ride on
    the cage's top side beams (hatch_rails). It slides HATCH_TRAVEL straight back; the rails stay on the beams;
  - the seat (CockpitSeat; the pilot sits at its origin, the body pivot) runs on two runners over the cage's floor
    rails. Then it slides SEAT_TRAVEL straight back out through the opening, under the hatch rails and in front of
    the open door, until the pilot lies wholly behind the cage (0.064, 0.107 m, to spare);
  - FrameVariantData.HATCH_TRAVEL_BY_MODEL / SEAT_TRAVEL_BY_MODEL carry the same two values for the GLB.
build_frame_models.check() sweeps both slides with the seated pilot mannequin (_cockpit_problems).

Layout constraints this shape meets (container units unless stated; hips at +-0.476, i.e. 0.80 m):
  - hip clearance (heavy_frame_fixes_verify): body geometry within 0.4 m of a hip joint stays above the hip top
    (z -0.381): the cage's bottom side beams end at z -0.36; everything lower (floor rails, floor channels, ties,
    the waist ring) stays within |x| LOW_X (0.395 m), outside that reach;
  - thigh swing (frame_shapes_verify i, run, punch and kneel): the chin, LOW_X and the floor's front edge
    (FLOOR_FRONT) keep every body vertex 0.027 (4.6 cm) or more outside the thighs at the test's samples; the
    thigh frame sits outboard on its hip (inner face 0.635 m);
  - mixed shoulders (frame_shapes_verify g): the shoulder mounts end at |x| 0.72 (1.210 m); the upper arm's
    innermost point (its inner elbow lug) is 0.068 inboard of the socket (1.186 m);
  - the foot is 0.56 long (0.94 m, heel to claw tip), the length the run's landing on a 12 degree slope allows
    (heavy_legs_motion_verify), and its sole is flat at SOLE_DROP_C.
"""
from frame_lib import SOLE_DROP_C, WRIST_DROP_C

THICKNESS = 1.45
SHOULDER_X = 1.30  # metres, as BODY_SOCKETS_HEAVY
HIP_X = 0.80  # metres, as LEG_UNIT_SOCKETS_HEAVY: the widest stance
HATCH_TRAVEL = 0.58  # container units, straight back (Godot +Z)
SEAT_TRAVEL = 0.79  # container units, straight back, after the hatch
OCTAGON = 0.586  # box chamfer that makes a regular octagon (joint housings)


def k(v):
    """A cross-section size or radius given at Standard thickness."""
    return v * THICKNESS


def beam(piece, name, a, b, hw, hd, hw1=None, hd1=None, profile="box", chamfer=0.3, mirror=False, mesh=None,
         stations=None, **extra):
    """A straight steel member from a to b, hw x hd (half sizes) at a, tapering to hw1 x hd1 at b. Half-width
    runs along X (along Z for a member running along X); half-depth along the remaining axis."""
    st = stations or [(0.0, hw, hd), (1.0, hw if hw1 is None else hw1, hd if hd1 is None else hd1)]
    m = {"piece": piece, "name": name, "path": [a, b], "stations": st, "profile": profile, "chamfer": chamfer,
         "mirror": mirror}
    if mesh:
        m["mesh"] = mesh
    m.update(extra)
    return m


def drum(piece, name, x0, x1, y, z, r, mirror=False, mesh=None):
    """An octagonal joint housing (or bearing) along X."""
    return beam(piece, name, (x0, y, z), (x1, y, z), r, r, chamfer=OCTAGON, mirror=mirror, mesh=mesh)


def post(piece, name, x, y, z0, z1, hw, hd, mirror=False, mesh=None):
    """A vertical member."""
    return beam(piece, name, (x, y, z0), (x, y, z1), hw, hd, mirror=mirror, mesh=mesh)


def plate(piece, name, pts, thickness, mirror=False, mesh=None):
    p = {"piece": piece, "name": name, "pts": pts, "thickness": thickness, "mirror": mirror}
    if mesh:
        p["mesh"] = mesh
    return ("plate", p)


def strut(piece, name, a, b, r, mirror=False, mesh=None, sides=8):
    p = {"piece": piece, "name": name, "a": a, "b": b, "r": r, "sides": sides, "mirror": mirror}
    if mesh:
        p["mesh"] = mesh
    return ("strut", p)


def piston(piece, name, a, b, r_outer, r_inner, mirror=False, mesh=None):
    p = {"piece": piece, "name": name, "a": a, "b": b, "r_outer": r_outer, "r_inner": r_inner, "mirror": mirror}
    if mesh:
        p["mesh"] = mesh
    return ("piston", p)


def yz_plate(piece, name, x, pts_yz, thickness, mirror=False):
    """A plate in the plane x (a clevis lug, a side gusset), from (y, z) points."""
    return plate(piece, name, [(x, y, z) for y, z in pts_yz], thickness, mirror)


def xz_plate(piece, name, y, pts_xz, thickness, mirror=False, mesh=None):
    """A plate in the plane y (a bracket web, a front gusset), from (x, z) points."""
    return plate(piece, name, [(x, y, z) for x, z in pts_xz], thickness, mirror, mesh)


# --- Body: the cockpit cage ------------------------------------------------------------------------------------
# The cockpit tub box (frame_models_verify, Godot metres / 1.68, as Blender axes): x +-0.2393, y -0.4464..0.4792,
# z +-0.3333. Every cage member stays outside it (GAP); the seat and the pilot move inside it.
TUB_X, TUB_BACK, TUB_FRONT, TUB_Z = 0.2393, -0.4464, 0.4792, 0.3333
GAP = 0.006
B = k(0.024)  # cage beam half size
PX = TUB_X + GAP + B  # cage side plane (posts and side beams)
FY = TUB_FRONT + GAP + B  # front posts
RY = -(-TUB_BACK + GAP + B)  # rear posts
TOP_Z = 0.33  # top of the cage's top beams (the hatch rails ride on them)
TOP_C = TOP_Z - B  # top beam centre line
BOT_C = -0.36 + B  # bottom side beams: lowest at -0.36, above the hip top (-0.381)
MOUNT_Y = 0.115  # the doubled shoulder-mount frames, in front of and behind the socket
SOCKET_Z = 0.25  # shoulder socket height (0.42 m)
MOUNT_END = 0.72  # outer end of the body's shoulder bearing (the arm's drum starts there)
FLOOR_X = 0.15  # floor rails and seat runners
LOW_X = 0.235  # members below the side beams stay within this |x| (under the tub floor), clear of the thighs
# The chin: the punch bows the body frame up to 70-90 degrees and turns it 45-64 degrees, which sweeps the raised left
# thigh through the cage's front-bottom (body space y > 0.44, z < -0.18; the tub box's front-bottom corners
# included). The front face stops at CHIN_Z and a 45-degree chin runs back down to the floor's front edge at CHIN_Y.
CHIN_Z = -0.10
CHIN_Y = 0.27
FLOOR_FRONT = 0.32  # front end of the floor rails, the floor's front channel and the seat runners
FLOOR_TOP = -0.353  # top of the floor rails and the bottom cross beams (the runners ride 3 mm above)

BODY_MEMBERS = [
    # Corner posts (front and rear) and the posts that carry the shoulder mounts.
    post("CockpitTub", "post_front", -PX, FY, CHIN_Z, TOP_Z, B, B, mirror=True),
    post("CockpitTub", "post_rear", -PX, RY, BOT_C - B, TOP_Z, B, B, mirror=True),
    post("CockpitTub", "post_mount_front", -PX, MOUNT_Y, -0.36, TOP_Z, B, k(0.018), mirror=True),
    post("CockpitTub", "post_mount_rear", -PX, -MOUNT_Y, -0.36, TOP_Z, B, k(0.018), mirror=True),
    # Top frame: box side beams the hatch rails ride on, I-beam cross beams front and rear (the rear one over the
    # opening, above the seat's headrest), all flush at TOP_Z.
    beam("CockpitTub", "top_side", (-PX, RY - B, TOP_C), (-PX, FY + B, TOP_C), B, B, mirror=True),
    beam("CockpitTub", "top_front", (-PX - B, FY, TOP_C), (PX + B, FY, TOP_C), B, B, profile="ibeam", roll=90.0),
    beam("CockpitTub", "top_rear", (-PX - B, RY, TOP_C), (PX + B, RY, TOP_C), B, B, profile="ibeam", roll=90.0),
    # Bottom frame: side beams (kept above the hip top), and under the tub floor (within LOW_X, so a bowing or
    # turning torso never dips them into a thigh) C-channel cross beams front and rear (the rear one under the
    # opening, below the seat runners), floor rails the seat runs on and two floor ties; 45-degree corner braces
    # join them to the posts.
    beam("CockpitTub", "bottom_side", (-PX, RY, BOT_C), (-PX, CHIN_Y, BOT_C), B, B, mirror=True),
    # The chin: 45-degree rails from the front face's foot down to the bottom side beams, a cross beam at its top.
    beam("CockpitTub", "chin_rail", (-PX, FY, CHIN_Z), (-PX, CHIN_Y - B, BOT_C), B, k(0.02), mirror=True),
    beam("CockpitTub", "chin_beam", (-PX - B, FY, CHIN_Z), (PX + B, FY, CHIN_Z), 0.03, B, profile="ibeam", roll=90.0),
    beam("CockpitTub", "bottom_front", (-0.20, FLOOR_FRONT, FLOOR_TOP - 0.03), (0.20, FLOOR_FRONT, FLOOR_TOP - 0.03), k(0.016), 0.03,
         profile="channel", roll=90.0),
    beam("CockpitTub", "bottom_rear", (-LOW_X, RY, FLOOR_TOP - 0.03), (LOW_X, RY, FLOOR_TOP - 0.03), B, 0.03,
         profile="channel", roll=-90.0),
    beam("CockpitTub", "floor_rail", (-FLOOR_X, RY, FLOOR_TOP - 0.018), (-FLOOR_X, FLOOR_FRONT, FLOOR_TOP - 0.018),
         k(0.015), 0.018, mirror=True),
    beam("CockpitTub", "floor_tie", (-LOW_X, 0.25, FLOOR_TOP - 0.018), (LOW_X, 0.25, FLOOR_TOP - 0.018), 0.018, k(0.012)),
    beam("CockpitTub", "floor_tie_rear", (-LOW_X, -0.25, FLOOR_TOP - 0.018), (LOW_X, -0.25, FLOOR_TOP - 0.018), 0.018,
         k(0.012)),
    beam("CockpitTub", "corner_brace_front", (-PX, CHIN_Y - 0.02, BOT_C), (-0.17, FLOOR_FRONT - 0.045, FLOOR_TOP - 0.04), 0.02,
         k(0.016), mirror=True),
    beam("CockpitTub", "corner_brace_rear", (-PX, RY, BOT_C), (-LOW_X + 0.02, RY, FLOOR_TOP - 0.045), 0.02, k(0.016),
         mirror=True),
    beam("CockpitTub", "floor_hanger", (-PX, 0.25, BOT_C), (-LOW_X + 0.02, 0.25, FLOOR_TOP - 0.02), 0.016, k(0.010),
         mirror=True),
    beam("CockpitTub", "floor_hanger_rear", (-PX, -0.25, BOT_C), (-LOW_X + 0.02, -0.25, FLOOR_TOP - 0.02), 0.016,
         k(0.010), mirror=True),
    # Waist: the slewing ring the body turns on, under the floor (on the leg unit's turntable).
    beam("CockpitTub", "waist_ring", (0.0, 0.0, -0.43), (0.0, 0.0, FLOOR_TOP - 0.036), 0.17, 0.17, chamfer=OCTAGON),
    # Shoulder mounts (left; mirrored): a bearing block on the doubled bracket frames, the socket ring outboard.
    beam("CockpitTub", "shoulder_block", (-0.56, 0.0, SOCKET_Z), (-0.665, 0.0, SOCKET_Z), 0.10, 0.14,
         chamfer=0.45, mirror=True),
    drum("CockpitTub", "shoulder_ring", -0.665, -MOUNT_END, 0.0, SOCKET_Z, k(0.055), mirror=True),
    beam("CockpitTub", "mount_beam_front", (-PX - B + 0.01, MOUNT_Y, 0.30), (-0.60, MOUNT_Y, 0.30), 0.03, k(0.016),
         mirror=True),
    beam("CockpitTub", "mount_beam_rear", (-PX - B + 0.01, -MOUNT_Y, 0.30), (-0.60, -MOUNT_Y, 0.30), 0.03, k(0.016),
         mirror=True),
    beam("CockpitTub", "mount_strut_front", (-PX - B + 0.01, MOUNT_Y, -0.06), (-0.58, MOUNT_Y, 0.17), 0.026,
         k(0.014), mirror=True),
    beam("CockpitTub", "mount_strut_rear", (-PX - B + 0.01, -MOUNT_Y, -0.06), (-0.58, -MOUNT_Y, 0.17), 0.026,
         k(0.014), mirror=True),
    # Sensor block flush in the top front (the built-in camera; no head).
    beam("CockpitTub", "sensor_block", (0.0, FY + B - 0.01, 0.24), (0.0, FY + B + 0.05, 0.24), 0.08, 0.05,
         chamfer=0.45),
    beam("CockpitTub", "sensor_lens", (0.0, FY + B + 0.045, 0.255), (0.0, FY + B + 0.07, 0.255), 0.028, 0.028,
         chamfer=OCTAGON),
]
BODY_FEATURES = [
    # Cross bracing: the side bays (front and rear of the mounts) and the front face.
    strut("CockpitTub", "brace_side_f1", (-PX, MOUNT_Y + 0.03, BOT_C + 0.03), (-PX, FY - 0.03, TOP_C - 0.04), k(0.009), mirror=True),
    strut("CockpitTub", "brace_side_f2", (-PX, MOUNT_Y + 0.03, TOP_C - 0.04), (-PX, FY - 0.10, CHIN_Z - 0.05), k(0.009), mirror=True),
    strut("CockpitTub", "brace_side_r1", (-PX, -MOUNT_Y - 0.03, BOT_C + 0.03), (-PX, RY + 0.03, TOP_C - 0.04), k(0.009), mirror=True),
    strut("CockpitTub", "brace_side_r2", (-PX, -MOUNT_Y - 0.03, TOP_C - 0.04), (-PX, RY + 0.03, BOT_C + 0.03), k(0.009), mirror=True),
    strut("CockpitTub", "brace_front_1", (-PX + 0.03, FY, CHIN_Z + 0.03), (PX - 0.03, FY, TOP_C - 0.05), k(0.009)),
    strut("CockpitTub", "brace_front_2", (PX - 0.03, FY, CHIN_Z + 0.03), (-PX + 0.03, FY, TOP_C - 0.05), k(0.009)),
    # Gussets: the corner plates of each shoulder bracket against the cage, and the sensor block's side cheeks.
    xz_plate("CockpitTub", "mount_gusset_front", MOUNT_Y, [(-PX - B, 0.27), (-PX - B, 0.02), (-0.46, 0.27)], 0.014, mirror=True),
    xz_plate("CockpitTub", "mount_gusset_rear", -MOUNT_Y, [(-PX - B, 0.27), (-PX - B, 0.02), (-0.46, 0.27)], 0.014, mirror=True),
    xz_plate("CockpitTub", "mount_web_front", MOUNT_Y, [(-0.50, 0.30), (-0.60, 0.30), (-0.60, 0.17), (-0.54, 0.13)], 0.012, mirror=True),
    xz_plate("CockpitTub", "mount_web_rear", -MOUNT_Y, [(-0.50, 0.30), (-0.60, 0.30), (-0.60, 0.17), (-0.54, 0.13)], 0.012, mirror=True),
    # Bolted brackets: the waist ring's four lugs onto the floor ties.
    yz_plate("CockpitTub", "waist_lug", -0.10, [(0.25, FLOOR_TOP - 0.036), (0.10, -0.43), (-0.10, -0.43), (-0.25, FLOOR_TOP - 0.036)], 0.014, mirror=True),
]

# --- Rear hatch (SlidingCarriage): the door on the rear face, the guide rails on the cage's top side beams -------
DOOR_Y = RY - B - GAP - 0.016  # door plate centre, 6 mm behind the rear posts
HATCH_MEMBERS = [
    beam("SlidingCarriage", "door_plate", (0.0, DOOR_Y, FLOOR_TOP - 0.067), (0.0, DOOR_Y, TOP_Z + 0.035), 0.30,
         0.016, chamfer=0.4),
    beam("SlidingCarriage", "door_stiffener", (-0.19, DOOR_Y - 0.034, FLOOR_TOP - 0.04), (-0.19, DOOR_Y - 0.034, TOP_Z - 0.02),
         k(0.015), 0.018, mirror=True),
    beam("SlidingCarriage", "door_rib", (-0.19, DOOR_Y - 0.034, -0.03), (0.19, DOOR_Y - 0.034, -0.03), k(0.015), 0.018),
    beam("SlidingCarriage", "door_header", (-PX - 0.022, DOOR_Y - 0.012, TOP_Z + 0.02), (PX + 0.022, DOOR_Y - 0.012, TOP_Z + 0.02),
         0.016, 0.03),
    beam("SlidingCarriage", "rail", (-PX, DOOR_Y, TOP_Z + 0.02), (-PX, 0.26, TOP_Z + 0.02), 0.022, 0.015,
         mirror=True, mesh="hatch_rails"),
]
HATCH_FEATURES = [
    strut("SlidingCarriage", "door_brace_1", (-0.17, DOOR_Y - 0.034, -0.01), (0.17, DOOR_Y - 0.034, TOP_Z - 0.04), k(0.008)),
    strut("SlidingCarriage", "door_brace_2", (0.17, DOOR_Y - 0.034, -0.01), (-0.17, DOOR_Y - 0.034, TOP_Z - 0.04), k(0.008)),
    xz_plate("SlidingCarriage", "door_latch", DOOR_Y - 0.03, [(-0.06, -0.12), (0.06, -0.12), (0.06, -0.20), (-0.06, -0.20)], 0.03),
]

# --- Seat (CockpitSeat): the pilot sits at its origin; runners over the floor rails -----------------------------
# The seated mannequin (part_mesh_manager) here: torso bottom face (y 0.0045, z -0.128)..(y -0.093, z -0.172), back
# face up to (y -0.195, z 0.057), head centre (y -0.167, z 0.19) r 0.054, legs down to z -0.303 at y 0.166 and
# forward to y 0.205, arms out to |x| 0.137. The seat keeps 7 to 8 mm off it.
RUNNER_C = FLOOR_TOP + 0.003 + 0.014
SEAT_MEMBERS = [
    beam("CockpitSeat", "runner", (-FLOOR_X, -0.20, RUNNER_C), (-FLOOR_X, FLOOR_FRONT, RUNNER_C), 0.02, 0.014, mirror=True),
    beam("CockpitSeat", "footrest", (-0.13, 0.18, RUNNER_C + 0.02), (0.13, 0.18, RUNNER_C + 0.02), 0.006, 0.055),
    beam("CockpitSeat", "pan", (0.0, -0.0943, -0.1941), (0.0, 0.0309, -0.1383), 0.10, 0.012, chamfer=0.5),
    beam("CockpitSeat", "backrest", (0.0, -0.1116, -0.1798), (0.0, -0.2255, 0.076), 0.095, 0.012, chamfer=0.5),
    post("CockpitSeat", "headrest", 0.0, -0.240, 0.13, 0.235, 0.06, 0.012),
    beam("CockpitSeat", "upright", (-0.105, -0.19, RUNNER_C), (-0.105, -0.252, 0.20), 0.012, 0.012, mirror=True),
    post("CockpitSeat", "pan_post", -0.10, -0.05, RUNNER_C, -0.19, 0.012, 0.014, mirror=True),
    beam("CockpitSeat", "head_bar", (-0.117, -0.252, 0.19), (0.117, -0.252, 0.19), 0.012, 0.012),
    beam("CockpitSeat", "runner_tie", (-FLOOR_X, -0.19, RUNNER_C), (FLOOR_X, -0.19, RUNNER_C), 0.012, 0.012),
]

# --- Arm (left; the right is its mirror) ----------------------------------------------------------------------
ARM_MEMBERS = [
    # Shoulder joint housing: an octagonal drum turning in the body's shoulder ring, a face plate outboard.
    drum("arm_upper", "shoulder_drum", SHOULDER_X / 1.68 - MOUNT_END, -0.12, 0.0, 0.0, k(0.061)),
    drum("arm_upper", "shoulder_face", -0.12, -0.135, 0.0, 0.0, k(0.045)),
    # Two side rails (box sections) from under the drum to the elbow lugs, tapering 45 degrees at the foot.
    beam("arm_upper", "rail_outer", (-0.125, 0.0, -0.05), (-0.09, 0.0, -0.30), 0.022, k(0.041),
         stations=[(0.0, 0.022, k(0.041)), (0.85, 0.022, k(0.041)), (1.0, 0.022, k(0.030))]),
    beam("arm_upper", "rail_inner", (0.025, 0.0, -0.05), (0.052, 0.0, -0.30), 0.016, k(0.035),
         stations=[(0.0, 0.016, k(0.035)), (0.85, 0.016, k(0.035)), (1.0, 0.016, k(0.026))]),
    # Cross ties between the rails, top and above the elbow.
    beam("arm_upper", "tie_top", (-0.125, 0.0, -0.075), (0.025, 0.0, -0.075), 0.02, k(0.03)),
    beam("arm_upper", "tie_low", (-0.09, 0.0, -0.275), (0.05, 0.0, -0.275), 0.018, k(0.024)),
]
ARM_FEATURES = [
    # Elbow clevis lugs flanking the forearm's elbow drum (octagon-cut plates).
    yz_plate("arm_upper", "elbow_lug_outer", -0.085, [(-0.06, -0.30), (0.06, -0.30), (0.06, -0.40), (0.03, -0.43), (-0.03, -0.43), (-0.06, -0.40)], 0.02),
    yz_plate("arm_upper", "elbow_lug_inner", 0.06, [(-0.055, -0.30), (0.055, -0.30), (0.055, -0.40), (0.025, -0.43), (-0.025, -0.43), (-0.055, -0.40)], 0.016),
    # Cross bracing on the back face; the bicep hydraulic on the front, on its brackets.
    strut("arm_upper", "brace_1", (-0.115, -0.045, -0.10), (0.03, -0.045, -0.29), k(0.007)),
    strut("arm_upper", "brace_2", (0.025, -0.045, -0.10), (-0.10, -0.045, -0.29), k(0.007)),
    piston("arm_upper", "bicep_piston", (-0.04, 0.095, -0.06), (-0.025, 0.085, -0.345), k(0.017), k(0.010)),
    xz_plate("arm_upper", "bicep_bracket", 0.07, [(-0.08, -0.04), (0.0, -0.04), (0.0, -0.09), (-0.08, -0.09)], 0.016),
]

# Forearm: elbow drum, two box rails to a heavy wrist cuff whose face is the wrist (WRIST_DROP_C).
ARM_MEMBERS += [
    drum("arm_forearm", "elbow_drum", -0.07, 0.045, 0.0, 0.0, k(0.048)),
    beam("arm_forearm", "fore_rail_outer", (-0.055, 0.0, -0.04), (-0.095, 0.0, -0.41), 0.018, k(0.040),
         stations=[(0.0, 0.018, k(0.030)), (0.12, 0.018, k(0.042)), (1.0, 0.018, k(0.040))]),
    beam("arm_forearm", "fore_rail_inner", (0.032, 0.0, -0.04), (0.072, 0.0, -0.41), 0.016, k(0.036),
         stations=[(0.0, 0.016, k(0.027)), (0.12, 0.016, k(0.038)), (1.0, 0.016, k(0.036))]),
    beam("arm_forearm", "wrist_cuff", (-0.01, 0.0, -0.40), (-0.01, 0.0, -WRIST_DROP_C), k(0.080), k(0.055), chamfer=0.4),
    beam("arm_forearm", "fore_tie", (-0.062, 0.0, -0.11), (0.04, 0.0, -0.11), 0.018, k(0.028)),
]
ARM_FEATURES += [
    piston("arm_forearm", "forearm_piston", (-0.01, -0.085, -0.03), (-0.01, -0.075, -0.39), k(0.015), k(0.009)),
    strut("arm_forearm", "fore_brace_1", (-0.07, 0.05, -0.15), (0.062, 0.05, -0.37), k(0.006)),
    strut("arm_forearm", "fore_brace_2", (0.045, 0.05, -0.15), (-0.088, 0.05, -0.37), k(0.006)),
]

# --- Leg (left; the right is its mirror) ----------------------------------------------------------------------
SOLE = -SOLE_DROP_C
LEG_MEMBERS = [
    # Hip joint housing, then two thigh rails (deep box sections) to the knee lugs, tapering 45 degrees at the knee.
    drum("leg_thigh", "hip_drum", -0.155, 0.075, 0.0, 0.0, k(0.066)),
    beam("leg_thigh", "thigh_rail_outer", (-0.15, 0.0, -0.06), (-0.125, 0.012, -0.67), 0.028, k(0.076),
         stations=[(0.0, 0.028, k(0.076)), (0.84, 0.028, k(0.076)), (1.0, 0.028, k(0.052))], profile="ibeam",
         web=0.25, flange=0.16),
    beam("leg_thigh", "thigh_rail_inner", (0.07, 0.0, -0.06), (0.105, 0.012, -0.67), 0.028, k(0.076),
         stations=[(0.0, 0.028, k(0.076)), (0.84, 0.028, k(0.076)), (1.0, 0.028, k(0.052))], profile="ibeam",
         web=0.25, flange=0.16),
    beam("leg_thigh", "thigh_tie", (-0.14, -0.06, -0.40), (0.09, -0.06, -0.40), 0.022, k(0.016)),
    beam("leg_thigh", "thigh_tie_low", (-0.13, 0.0, -0.635), (0.105, 0.0, -0.635), 0.02, k(0.05)),
]
LEG_FEATURES = [
    # Knee clevis lugs flanking the shin's knee housing.
    yz_plate("leg_thigh", "knee_lug_outer", -0.14, [(-0.09, -0.66), (0.09, -0.66), (0.10, -0.80), (0.05, -0.865), (-0.05, -0.865), (-0.10, -0.80)], 0.026),
    yz_plate("leg_thigh", "knee_lug_inner", 0.125, [(-0.09, -0.66), (0.09, -0.66), (0.10, -0.80), (0.05, -0.865), (-0.05, -0.865), (-0.10, -0.80)], 0.026),
    # The hip actuator in front, cross bracing behind.
    piston("leg_thigh", "thigh_piston", (-0.035, 0.125, -0.09), (-0.012, 0.115, -0.63), k(0.022), k(0.013)),
    xz_plate("leg_thigh", "thigh_piston_bracket", 0.10, [(-0.09, -0.06), (0.02, -0.06), (0.02, -0.13), (-0.09, -0.13)], 0.03),
    strut("leg_thigh", "thigh_brace_1", (-0.14, -0.085, -0.12), (0.075, -0.085, -0.38), k(0.008)),
    strut("leg_thigh", "thigh_brace_2", (0.065, -0.085, -0.12), (-0.135, -0.085, -0.38), k(0.008)),
    strut("leg_thigh", "thigh_brace_3", (-0.135, -0.085, -0.42), (0.09, -0.085, -0.62), k(0.008)),
    strut("leg_thigh", "thigh_brace_4", (0.08, -0.085, -0.42), (-0.13, -0.085, -0.62), k(0.008)),
]

# Shin (extra thick): the big knee housing on a knee block, a four-post box truss tapering to the ankle block,
# cross-braced on both sides, two big exposed pistons behind, clevis lugs at the ankle.
_SHIN_TOP, _SHIN_BOT = -0.14, -0.66
LEG_MEMBERS += [
    drum("leg_shin", "knee_drum", -0.112, 0.10, 0.0, 0.0, k(0.074)),
    drum("leg_shin", "knee_cap_outer", -0.112, -0.122, 0.0, 0.0, k(0.058)),
    beam("leg_shin", "knee_block", (-0.12, 0.0, _SHIN_TOP), (0.105, 0.0, _SHIN_TOP), 0.045, k(0.095), chamfer=0.45),
    beam("leg_shin", "shin_head", (-0.185, 0.0, _SHIN_TOP - 0.035), (0.165, 0.0, _SHIN_TOP - 0.035), 0.028, k(0.085)),
    # The two side members: deep C-channels (webs outside, flanges front and back), tapering to the ankle block.
    beam("leg_shin", "shin_side_outer", (-0.165, 0.0, _SHIN_TOP), (-0.13, 0.0, _SHIN_BOT), 0.03, k(0.08),
         stations=[(0.0, 0.03, k(0.08)), (0.8, 0.03, k(0.075)), (1.0, 0.03, k(0.058))], profile="channel",
         web=0.22, flange=0.2),
    beam("leg_shin", "shin_side_inner", (0.145, 0.0, _SHIN_TOP), (0.11, 0.0, _SHIN_BOT), 0.03, k(0.08),
         stations=[(0.0, 0.03, k(0.08)), (0.8, 0.03, k(0.075)), (1.0, 0.03, k(0.058))], profile="channel",
         web=0.22, flange=0.2, roll=180.0),
    beam("leg_shin", "shin_front", (-0.13, 0.115, -0.30), (0.11, 0.115, -0.30), 0.03, k(0.012), profile="ibeam", roll=90.0),
    beam("leg_shin", "ankle_block", (-0.15, 0.0, _SHIN_BOT), (0.13, 0.0, _SHIN_BOT), 0.04, k(0.072), chamfer=0.45),
]
LEG_FEATURES += [
    strut("leg_shin", "shin_brace_1", (-0.135, 0.11, -0.34), (0.115, 0.10, -0.60), k(0.009)),
    strut("leg_shin", "shin_brace_2", (0.115, 0.11, -0.34), (-0.135, 0.10, -0.60), k(0.009)),
    piston("leg_shin", "calf_piston_o", (-0.085, -0.155, -0.11), (-0.07, -0.135, -0.64), k(0.024), k(0.015)),
    piston("leg_shin", "calf_piston_i", (0.065, -0.155, -0.11), (0.05, -0.135, -0.64), k(0.024), k(0.015)),
    xz_plate("leg_shin", "calf_bracket_top", -0.13, [(-0.12, -0.07), (0.10, -0.07), (0.10, -0.14), (-0.12, -0.14)], 0.03),
    xz_plate("leg_shin", "calf_bracket_low", -0.12, [(-0.11, -0.62), (0.09, -0.62), (0.09, -0.69), (-0.11, -0.69)], 0.03),
    yz_plate("leg_shin", "ankle_lug_outer", -0.112, [(-0.075, -0.64), (0.075, -0.64), (0.075, -0.76), (0.035, -0.82), (-0.035, -0.82), (-0.075, -0.76)], 0.024),
    yz_plate("leg_shin", "ankle_lug_inner", 0.095, [(-0.075, -0.64), (0.075, -0.64), (0.075, -0.76), (0.035, -0.82), (-0.035, -0.82), (-0.075, -0.76)], 0.024),
]

# Foot: ankle housing, an ankle block down to a flat foot plate (sole exactly SOLE_DROP_C below the ankle), a heel
# bar, three splayed claw toes (tapered box sections with flat soles) and the toe actuator.
_FOOT_HD = k(0.024)
LEG_MEMBERS += [
    drum("leg_foot", "ankle_drum", -0.09, 0.075, 0.0, 0.0, k(0.048)),
    beam("leg_foot", "ankle_post", (-0.008, 0.0, -0.02), (-0.008, 0.01, SOLE + 2 * _FOOT_HD), k(0.042), k(0.05), chamfer=0.45),
    beam("leg_foot", "foot_plate", (-0.008, -0.17, SOLE + _FOOT_HD), (-0.008, 0.15, SOLE + _FOOT_HD), 0.12, _FOOT_HD,
         chamfer=0.45),
    beam("leg_foot", "heel_bar", (-0.11, -0.19, SOLE + 0.028), (0.095, -0.19, SOLE + 0.028), 0.028, 0.03, chamfer=0.45),
    beam("leg_foot", "toe_claw_mid", (-0.008, 0.12, SOLE + 0.032), (-0.008, 0.34, SOLE + 0.012), 0.04, 0.032,
         hw1=0.012, hd1=0.012, chamfer=0.4),
    beam("leg_foot", "toe_claw_outer", (-0.085, 0.10, SOLE + 0.032), (-0.17, 0.295, SOLE + 0.012), 0.036, 0.032,
         hw1=0.012, hd1=0.012, chamfer=0.4),
    beam("leg_foot", "toe_claw_inner", (0.069, 0.10, SOLE + 0.032), (0.154, 0.295, SOLE + 0.012), 0.036, 0.032,
         hw1=0.012, hd1=0.012, chamfer=0.4),
]
LEG_FEATURES += [
    piston("leg_foot", "toe_piston", (-0.008, 0.07, -0.05), (-0.008, 0.17, SOLE + 0.07), k(0.012), k(0.007)),
    yz_plate("leg_foot", "ankle_gusset_outer", -0.07, [(-0.10, SOLE + 2 * _FOOT_HD), (0.10, SOLE + 2 * _FOOT_HD), (0.04, -0.06), (-0.04, -0.06)], 0.014),
    yz_plate("leg_foot", "ankle_gusset_inner", 0.055, [(-0.10, SOLE + 2 * _FOOT_HD), (0.10, SOLE + 2 * _FOOT_HD), (0.04, -0.06), (-0.04, -0.06)], 0.014),
]

# --- Leg unit (metres from the ground) ---------------------------------------------------------------------
# A box-section pelvis beam between the hip bearings, hip axles out into the thighs' housings, a turntable the
# body's slewing ring sits on (top at 3.125, the body ring's underside), gusset plates and waist dampers.
UNIT_MEMBERS = [
    beam("leg_pelvis", "pelvis_beam", (-0.46, 0.0, 3.0), (0.46, 0.0, 3.0), k(0.068), k(0.10), chamfer=0.4),
    beam("leg_pelvis", "hip_bearing", (-0.45, 0.0, 3.001), (-0.60, 0.0, 3.001), k(0.088), k(0.11), chamfer=0.45,
         mirror=True),
    beam("leg_pelvis", "turntable", (0.0, 0.0, 3.08), (0.0, 0.0, 3.125), 0.26, 0.26, chamfer=OCTAGON),
    beam("leg_pelvis", "waist_column", (0.0, 0.0, 3.0), (0.0, 0.0, 3.08), 0.17, 0.17, chamfer=OCTAGON),
]
UNIT_FEATURES = [
    strut("leg_pelvis", "hip_axle", (-0.45, 0.0, 3.001), (-HIP_X, 0.0, 3.001), k(0.036), mirror=True),
    xz_plate("leg_pelvis", "pelvis_gusset_front", 0.16, [(-0.42, 2.92), (0.42, 2.92), (0.24, 3.08), (-0.24, 3.08)], 0.022),
    xz_plate("leg_pelvis", "pelvis_gusset_rear", -0.16, [(-0.42, 2.92), (0.42, 2.92), (0.24, 3.08), (-0.24, 3.08)], 0.022),
    piston("leg_pelvis", "waist_damper", (-0.30, 0.20, 2.96), (-0.17, 0.20, 3.10), k(0.016), k(0.010), mirror=True),
]

RECIPE = {
    "id": "heavy",
    "thickness": THICKNESS,
    "body": {"shoulder_x": SHOULDER_X, "mesh_units": "container", "hatch_travel": HATCH_TRAVEL, "seat_travel": SEAT_TRAVEL,
             "members": BODY_MEMBERS + HATCH_MEMBERS + SEAT_MEMBERS, "features": BODY_FEATURES + HATCH_FEATURES},
    "arm": {"members": ARM_MEMBERS, "features": ARM_FEATURES},
    "leg": {"members": LEG_MEMBERS, "features": LEG_FEATURES},
    "leg_unit": {"hip_x": HIP_X, "members": UNIT_MEMBERS, "features": UNIT_FEATURES},
}
