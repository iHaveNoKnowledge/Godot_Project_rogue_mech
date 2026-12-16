"""Medium Frame / High-Mobility (catalog *_03): the house walking tank with its armour taken off, on roller feet
(frame shapes spec 4.3).

A steel structure like the Heavy (recipes/heavy.py): chamfered box beams, I-beams, gusset plates, bolted brackets,
cross bracing, octagonal joint housings and exposed pistons, with see-through gaps. Every angle is 90 or 45 degrees;
only the pistons and the wheels are round. No head: a sensor block sits flush on the top of the chest keel. One frame
colour. The frame is clearly smaller than the armour (each limb member about half to two-thirds of the "line" armour
block over it); the body is the exception, a cage sized by the cockpit tub.

Thickness 1.20 (k()), between Standard and Heavy. The base house frame everywhere except the two varied blocks of the
spec 4.3 table (at most two major blocks):
  - ROLLER FEET. The foot is still a foot (owner rule: the roller leg always keeps its foot and claw toes): a flat
    foot frame of two side rails on the ground, a toe beam carrying three splayed claw toes and a heel beam, on an
    ankle post and bridge. The wheels are inserted into that foot: two axles of dual wheels run between the side
    rails, ahead of and behind the ankle post, their treads on the ground line (the sole). The leg is otherwise the
    base frame: I-beam thighs, a box-rail shin with one calf piston (Heavy has two big ones on channel shins);
  - A WEDGE CHEST KEEL. The cage's front face carries a forward wedge: two raked beams top and bottom close on a
    diamond keel post at the centre line, cross-braced on both faces, with a deck plate on top. Its lower end runs back
    at 45 degrees to the chin beam, so it stays out of the region the raised thigh sweeps in the punch (see heavy.py).
    The sensor block sits flush on the keel's top.
Everything else is the base house frame: one shoulder-mount bracket per side (Heavy doubles them), a stance between
Standard and Heavy (hips x 0.74, shoulders x 1.22).

Units and axes: Blender (+X right, +Y front, +Z up). Limb pieces: container units around each piece's joint, drawn as
the LEFT limb (outboard is -X). Body: container units (mesh_units "container"), origin at the Body pivot. Leg unit:
metres from the ground. Cross-sections and radii are Standard-equivalent values times THICKNESS (k()); paths are the
Medium's own and are never scaled.

The cockpit is the Heavy's (spec 4.3, 4.7): a box cage around the tub box (all eight corners in the cage's bounds,
none in a member), a 45-degree chin at the front-bottom, a rear hatch door on guide rails over the cage's top side
beams (SlidingCarriage: hatch_door, hatch_rails) that slides HATCH_TRAVEL back, and a CockpitSeat on runners over the
floor rails that then slides SEAT_TRAVEL back until the pilot lies wholly behind the cage. FrameVariantData
HATCH_TRAVEL_BY_MODEL / SEAT_TRAVEL_BY_MODEL carry the same two values. build_frame_models.check() sweeps both.

Layout constraints this shape meets (container units unless stated; hips at +-0.4405, i.e. 0.74 m):
  - the roller pelvis (leg unit) stays below the drawn torso (controller ruling 8, leg_unit_models_verify): the
    pelvis top is 3.816 m (PELVIS_TOP); the body's lowest point, the waist ring's underside at z -0.425 (3.877 m), and
    the floor's front channel stay above it with the body's idle lean;
  - hip clearance: the cage's bottom side beams end at z -0.36 (above the hip top, z -0.381); everything lower stays
    within |x| LOW_X;
  - thigh swing (frame_shapes_verify i): the chin and LOW_X as the Heavy; the thigh's inner face is 0.082 inboard
    of the hip at the top;
  - mixed shoulders (frame_shapes_verify g): the body's shoulder rings end at |x| MOUNT_END 0.67 (1.126 m); the
    upper arm's innermost point is 0.059 inboard of its socket (0.10 m);
  - the foot is 0.56 long (heel beam to claw tips, as the Heavy), its sole flat at SOLE_DROP_C; the wheel treads
    touch the sole line.
"""
from frame_lib import SOLE_DROP_C, WRIST_DROP_C

THICKNESS = 1.20
SHOULDER_X = 1.55  # metres, |x| of Socket_Shoulder_L/R
HIP_X = 0.95  # metres, |x| of Socket_Hip_L/R (leg_unit_models_verify ROLLER_HIP_X)
HATCH_TRAVEL = 0.58  # container units, straight back (Godot +Z)
SEAT_TRAVEL = 0.78  # container units, straight back, after the hatch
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


def wheel(piece, name, x0, x1, y, z, r):
    """A wheel along X: a 12-sided tread drum (a vertex straight down, so the tread touches z - r)."""
    return {"piece": piece, "name": name, "path": [(x0, y, z), (x1, y, z)], "stations": [(0.0, r, r), (1.0, r, r)],
            "exponent": 2.0, "sides": 12, "mirror": False}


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


def xy_plate(piece, name, z, pts_xy, thickness, mirror=False):
    """A plate in the plane z (a deck plate), from (x, y) points."""
    return plate(piece, name, [(x, y, z) for x, y in pts_xy], thickness, mirror)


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
SOCKET_Z = 0.25  # shoulder socket height (0.42 m)
MOUNT_END = 0.67  # outer end of the body's shoulder ring (the arm's drum starts there)
FLOOR_X = 0.15  # floor rails and seat runners
LOW_X = 0.22  # members below the side beams stay within this |x| (under the tub floor), clear of the thighs
CHIN_Z = -0.10  # the front face stops here; a 45-degree chin runs back down to CHIN_Y (heavy.py: the punch)
CHIN_Y = 0.27
FLOOR_FRONT = 0.32  # front end of the floor rails, the floor's front channel and the seat runners
FLOOR_TOP = -0.353  # top of the floor rails and the bottom cross beams (the runners ride 3 mm above)
RING_BOT = -0.425  # underside of the waist ring, the body's lowest point (3.877 m)
# The wedge chest keel: the nose line KEEL_Y in front of the front face, from KEEL_LOW up to the top beams.
KEEL_Y = FY + 0.19
KEEL_LOW = 0.09  # the heel runs back down at 45 degrees from KEEL_LOW + B to the chin beam's top
SENSOR_Z = 0.20  # the sensor block in the keel's nose

BODY_MEMBERS = [
    # Corner posts (front and rear) and the mid posts that carry the shoulder brackets.
    post("CockpitTub", "post_front", -PX, FY, CHIN_Z, TOP_Z, B, B, mirror=True),
    post("CockpitTub", "post_rear", -PX, RY, BOT_C - B, TOP_Z, B, B, mirror=True),
    post("CockpitTub", "post_mid", -PX, 0.0, -0.36, TOP_Z, B, k(0.018), mirror=True),
    # Top frame: box side beams the hatch rails ride on, I-beam cross beams front and rear, flush at TOP_Z.
    beam("CockpitTub", "top_side", (-PX, RY - B, TOP_C), (-PX, FY + B, TOP_C), B, B, mirror=True),
    beam("CockpitTub", "top_front", (-PX - B, FY, TOP_C), (PX + B, FY, TOP_C), B, B, profile="ibeam", roll=90.0),
    beam("CockpitTub", "top_rear", (-PX - B, RY, TOP_C), (PX + B, RY, TOP_C), B, B, profile="ibeam", roll=90.0),
    # Bottom frame (as the Heavy): side beams above the hip top; under the tub floor, within LOW_X, C-channel cross
    # beams, the floor rails the seat runs on, floor ties and hangers; 45-degree corner braces.
    beam("CockpitTub", "bottom_side", (-PX, RY, BOT_C), (-PX, CHIN_Y, BOT_C), B, B, mirror=True),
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
    # Waist: the slewing ring the body turns on, under the floor, above the roller pelvis (ruling 8).
    beam("CockpitTub", "waist_ring", (0.0, 0.0, RING_BOT), (0.0, 0.0, FLOOR_TOP - 0.036), 0.15, 0.15, chamfer=OCTAGON),
    # Shoulder mount (left; mirrored), the base house bracket: one beam-and-strut bracket at the socket's plane on
    # the mid post, a bearing block, the socket ring outboard.
    beam("CockpitTub", "shoulder_block", (-0.53, 0.0, SOCKET_Z), (-0.615, 0.0, SOCKET_Z), 0.09, 0.12,
         chamfer=0.45, mirror=True),
    drum("CockpitTub", "shoulder_ring", -0.615, -MOUNT_END, 0.0, SOCKET_Z, k(0.05), mirror=True),
    beam("CockpitTub", "mount_beam", (-PX - B + 0.01, 0.0, 0.30), (-0.55, 0.0, 0.30), 0.03, k(0.018), mirror=True),
    beam("CockpitTub", "mount_strut", (-PX - B + 0.01, 0.0, -0.06), (-0.55, 0.0, 0.17), 0.026, k(0.016), mirror=True),
    # The wedge chest keel: a diamond keel post on the nose line, raked beams top and bottom from the front posts,
    # a 45-degree heel back down to the chin beam.
    beam("CockpitTub", "keel_post", (0.0, KEEL_Y, KEEL_LOW), (0.0, KEEL_Y, TOP_Z), k(0.024), k(0.024), roll=45.0),
    beam("CockpitTub", "keel_rake_top", (-PX, FY, TOP_C), (0.0, KEEL_Y, TOP_C), B, B, mirror=True),
    beam("CockpitTub", "keel_rake_low", (-PX, FY, KEEL_LOW + B), (0.0, KEEL_Y, KEEL_LOW + B), B, k(0.02), mirror=True),
    beam("CockpitTub", "keel_heel", (0.0, KEEL_Y, KEEL_LOW + B), (0.0, FY, CHIN_Z + 0.03), k(0.02), k(0.02)),
    # Sensor block flush in the keel's nose, under the top rakes (the built-in camera; no head).
    beam("CockpitTub", "sensor_block", (0.0, KEEL_Y - 0.06, SENSOR_Z), (0.0, KEEL_Y + 0.035, SENSOR_Z), 0.065, 0.042,
         chamfer=0.45),
    beam("CockpitTub", "sensor_lens", (0.0, KEEL_Y + 0.03, SENSOR_Z + 0.01), (0.0, KEEL_Y + 0.055, SENSOR_Z + 0.01), 0.024, 0.024,
         chamfer=OCTAGON),
]
BODY_FEATURES = [
    # Cross bracing: the side bays (front and rear of the mid post), the front face, and both faces of the keel.
    strut("CockpitTub", "brace_side_f1", (-PX, 0.03, BOT_C + 0.03), (-PX, FY - 0.03, TOP_C - 0.04), k(0.009), mirror=True),
    strut("CockpitTub", "brace_side_f2", (-PX, 0.03, TOP_C - 0.04), (-PX, FY - 0.10, CHIN_Z - 0.05), k(0.009), mirror=True),
    strut("CockpitTub", "brace_side_r1", (-PX, -0.03, BOT_C + 0.03), (-PX, RY + 0.03, TOP_C - 0.04), k(0.009), mirror=True),
    strut("CockpitTub", "brace_side_r2", (-PX, -0.03, TOP_C - 0.04), (-PX, RY + 0.03, BOT_C + 0.03), k(0.009), mirror=True),
    strut("CockpitTub", "brace_front_1", (-PX + 0.03, FY, CHIN_Z + 0.03), (PX - 0.03, FY, TOP_C - 0.05), k(0.009)),
    strut("CockpitTub", "brace_front_2", (PX - 0.03, FY, CHIN_Z + 0.03), (-PX + 0.03, FY, TOP_C - 0.05), k(0.009)),
    strut("CockpitTub", "keel_brace_1", (-PX + 0.03, FY + 0.012, KEEL_LOW + 0.05), (-0.035, KEEL_Y - 0.02, TOP_C - 0.04), k(0.008),
          mirror=True),
    strut("CockpitTub", "keel_brace_2", (-PX + 0.03, FY + 0.012, TOP_C - 0.04), (-0.035, KEEL_Y - 0.02, KEEL_LOW + 0.05), k(0.008),
          mirror=True),
    # The keel's deck plate, between the top rakes.
    xy_plate("CockpitTub", "keel_deck", TOP_Z - 0.008, [(-PX, FY), (PX, FY), (0.0, KEEL_Y)], 0.014),
    # Gusset and web of each shoulder bracket, at the socket's plane.
    xz_plate("CockpitTub", "mount_gusset", 0.0, [(-PX - B, 0.27), (-PX - B, 0.04), (-0.44, 0.27)], 0.014, mirror=True),
    xz_plate("CockpitTub", "mount_web", 0.0, [(-0.47, 0.30), (-0.55, 0.30), (-0.55, 0.17), (-0.51, 0.13)], 0.012, mirror=True),
    # Bolted brackets: the waist ring's lugs onto the floor ties.
    yz_plate("CockpitTub", "waist_lug", -0.09, [(0.25, FLOOR_TOP - 0.036), (0.09, RING_BOT + 0.01), (-0.09, RING_BOT + 0.01), (-0.25, FLOOR_TOP - 0.036)], 0.014, mirror=True),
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

# --- Seat (CockpitSeat): the pilot sits at its origin; runners over the floor rails (as the Heavy's) -------------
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
    drum("arm_upper", "shoulder_drum", (SHOULDER_X - MOUNT_END * 1.68) / 2.1, -0.105, 0.0, 0.0, k(0.056)),
    drum("arm_upper", "shoulder_face", -0.105, -0.118, 0.0, 0.0, k(0.042)),
    # Two side rails (box sections) from under the drum to the elbow lugs, tapering 45 degrees at the foot.
    beam("arm_upper", "rail_outer", (-0.108, 0.0, -0.05), (-0.08, 0.0, -0.30), 0.019, k(0.037),
         stations=[(0.0, 0.019, k(0.037)), (0.85, 0.019, k(0.037)), (1.0, 0.019, k(0.027))]),
    beam("arm_upper", "rail_inner", (0.02, 0.0, -0.05), (0.044, 0.0, -0.30), 0.014, k(0.032),
         stations=[(0.0, 0.014, k(0.032)), (0.85, 0.014, k(0.032)), (1.0, 0.014, k(0.024))]),
    beam("arm_upper", "tie_top", (-0.108, 0.0, -0.075), (0.02, 0.0, -0.075), 0.018, k(0.027)),
    beam("arm_upper", "tie_low", (-0.08, 0.0, -0.275), (0.044, 0.0, -0.275), 0.016, k(0.022)),
]
ARM_FEATURES = [
    # Elbow clevis lugs flanking the forearm's elbow drum (octagon-cut plates).
    yz_plate("arm_upper", "elbow_lug_outer", -0.076, [(-0.052, -0.30), (0.052, -0.30), (0.052, -0.40), (0.026, -0.425), (-0.026, -0.425), (-0.052, -0.40)], 0.018),
    yz_plate("arm_upper", "elbow_lug_inner", 0.052, [(-0.048, -0.30), (0.048, -0.30), (0.048, -0.40), (0.022, -0.425), (-0.022, -0.425), (-0.048, -0.40)], 0.014),
    # Cross bracing on the back face; the bicep hydraulic on the front, on its bracket.
    strut("arm_upper", "brace_1", (-0.10, -0.04, -0.10), (0.026, -0.04, -0.29), k(0.0065)),
    strut("arm_upper", "brace_2", (0.022, -0.04, -0.10), (-0.088, -0.04, -0.29), k(0.0065)),
    piston("arm_upper", "bicep_piston", (-0.035, 0.085, -0.06), (-0.022, 0.076, -0.345), k(0.015), k(0.009)),
    xz_plate("arm_upper", "bicep_bracket", 0.062, [(-0.07, -0.04), (0.0, -0.04), (0.0, -0.085), (-0.07, -0.085)], 0.014),
]

# Forearm: elbow drum, two box rails to a wrist cuff whose face is the wrist (WRIST_DROP_C).
ARM_MEMBERS += [
    drum("arm_forearm", "elbow_drum", -0.062, 0.04, 0.0, 0.0, k(0.044)),
    beam("arm_forearm", "fore_rail_outer", (-0.05, 0.0, -0.04), (-0.084, 0.0, -0.41), 0.016, k(0.035),
         stations=[(0.0, 0.016, k(0.027)), (0.12, 0.016, k(0.037)), (1.0, 0.016, k(0.035))]),
    beam("arm_forearm", "fore_rail_inner", (0.028, 0.0, -0.04), (0.062, 0.0, -0.41), 0.014, k(0.032),
         stations=[(0.0, 0.014, k(0.024)), (0.12, 0.014, k(0.033)), (1.0, 0.014, k(0.032))]),
    beam("arm_forearm", "wrist_cuff", (-0.011, 0.0, -0.40), (-0.011, 0.0, -WRIST_DROP_C), k(0.070), k(0.048), chamfer=0.4),
    beam("arm_forearm", "fore_tie", (-0.055, 0.0, -0.11), (0.035, 0.0, -0.11), 0.016, k(0.024)),
]
ARM_FEATURES += [
    piston("arm_forearm", "forearm_piston", (-0.011, -0.075, -0.03), (-0.011, -0.066, -0.39), k(0.013), k(0.008)),
    strut("arm_forearm", "fore_brace_1", (-0.062, 0.044, -0.15), (0.055, 0.044, -0.37), k(0.0055)),
    strut("arm_forearm", "fore_brace_2", (0.04, 0.044, -0.15), (-0.077, 0.044, -0.37), k(0.0055)),
]

# --- Leg (left; the right is its mirror) ----------------------------------------------------------------------
SOLE = -SOLE_DROP_C
LEG_MEMBERS = [
    # Hip joint housing, then two I-beam thigh rails to the knee lugs, tapering 45 degrees at the knee.
    drum("leg_thigh", "hip_drum", -0.135, 0.062, 0.0, 0.0, k(0.060)),
    beam("leg_thigh", "thigh_rail_outer", (-0.13, 0.0, -0.06), (-0.108, 0.01, -0.67), 0.024, k(0.066),
         stations=[(0.0, 0.024, k(0.066)), (0.84, 0.024, k(0.066)), (1.0, 0.024, k(0.046))], profile="ibeam",
         web=0.25, flange=0.16),
    beam("leg_thigh", "thigh_rail_inner", (0.058, 0.0, -0.06), (0.088, 0.01, -0.67), 0.024, k(0.066),
         stations=[(0.0, 0.024, k(0.066)), (0.84, 0.024, k(0.066)), (1.0, 0.024, k(0.046))], profile="ibeam",
         web=0.25, flange=0.16),
    beam("leg_thigh", "thigh_tie", (-0.12, -0.052, -0.40), (0.075, -0.052, -0.40), 0.019, k(0.014)),
    beam("leg_thigh", "thigh_tie_low", (-0.112, 0.0, -0.635), (0.09, 0.0, -0.635), 0.018, k(0.044)),
]
LEG_FEATURES = [
    # Knee clevis lugs flanking the shin's knee housing.
    yz_plate("leg_thigh", "knee_lug_outer", -0.12, [(-0.08, -0.66), (0.08, -0.66), (0.088, -0.79), (0.044, -0.85), (-0.044, -0.85), (-0.088, -0.79)], 0.022),
    yz_plate("leg_thigh", "knee_lug_inner", 0.104, [(-0.08, -0.66), (0.08, -0.66), (0.088, -0.79), (0.044, -0.85), (-0.044, -0.85), (-0.088, -0.79)], 0.022),
    # The hip actuator in front, cross bracing behind.
    piston("leg_thigh", "thigh_piston", (-0.03, 0.108, -0.09), (-0.01, 0.10, -0.63), k(0.019), k(0.011)),
    xz_plate("leg_thigh", "thigh_piston_bracket", 0.086, [(-0.078, -0.06), (0.018, -0.06), (0.018, -0.125), (-0.078, -0.125)], 0.026),
    strut("leg_thigh", "thigh_brace_1", (-0.12, -0.073, -0.12), (0.065, -0.073, -0.38), k(0.007)),
    strut("leg_thigh", "thigh_brace_2", (0.055, -0.073, -0.12), (-0.115, -0.073, -0.38), k(0.007)),
    strut("leg_thigh", "thigh_brace_3", (-0.115, -0.073, -0.42), (0.077, -0.073, -0.62), k(0.007)),
    strut("leg_thigh", "thigh_brace_4", (0.07, -0.073, -0.42), (-0.11, -0.073, -0.62), k(0.007)),
]

# Shin (the base frame): a knee housing on a knee block, two box rails tapering to the ankle block, an I-beam front
# tie with a front X-brace, one exposed calf piston behind, clevis lugs at the ankle.
_SHIN_TOP, _SHIN_BOT = -0.11, -0.66
LEG_MEMBERS += [
    drum("leg_shin", "knee_drum", -0.10, 0.088, 0.0, 0.0, k(0.064)),
    beam("leg_shin", "knee_block", (-0.105, 0.0, _SHIN_TOP), (0.092, 0.0, _SHIN_TOP), 0.038, k(0.078), chamfer=0.45),
    beam("leg_shin", "shin_rail_outer", (-0.14, 0.0, _SHIN_TOP), (-0.112, 0.0, _SHIN_BOT), 0.026, k(0.066),
         stations=[(0.0, 0.026, k(0.066)), (0.8, 0.026, k(0.062)), (1.0, 0.026, k(0.048))]),
    beam("leg_shin", "shin_rail_inner", (0.125, 0.0, _SHIN_TOP), (0.097, 0.0, _SHIN_BOT), 0.026, k(0.066),
         stations=[(0.0, 0.026, k(0.066)), (0.8, 0.026, k(0.062)), (1.0, 0.026, k(0.048))]),
    beam("leg_shin", "shin_front", (-0.112, 0.09, -0.30), (0.097, 0.09, -0.30), 0.026, k(0.01), profile="ibeam", roll=90.0),
    beam("leg_shin", "ankle_block", (-0.13, 0.0, _SHIN_BOT), (0.115, 0.0, _SHIN_BOT), 0.036, k(0.062), chamfer=0.45),
]
LEG_FEATURES += [
    strut("leg_shin", "shin_brace_1", (-0.115, 0.088, -0.34), (0.10, 0.08, -0.60), k(0.008)),
    strut("leg_shin", "shin_brace_2", (0.10, 0.088, -0.34), (-0.115, 0.08, -0.60), k(0.008)),
    piston("leg_shin", "calf_piston", (-0.008, -0.13, -0.10), (-0.008, -0.115, -0.64), k(0.022), k(0.013)),
    xz_plate("leg_shin", "calf_bracket_top", -0.105, [(-0.10, -0.07), (0.085, -0.07), (0.085, -0.13), (-0.10, -0.13)], 0.026),
    xz_plate("leg_shin", "calf_bracket_low", -0.10, [(-0.09, -0.62), (0.075, -0.62), (0.075, -0.68), (-0.09, -0.68)], 0.026),
    yz_plate("leg_shin", "ankle_lug_outer", -0.10, [(-0.066, -0.64), (0.066, -0.64), (0.066, -0.75), (0.03, -0.81), (-0.03, -0.81), (-0.066, -0.75)], 0.022),
    yz_plate("leg_shin", "ankle_lug_inner", 0.085, [(-0.066, -0.64), (0.066, -0.64), (0.066, -0.75), (0.03, -0.81), (-0.03, -0.81), (-0.066, -0.75)], 0.022),
]

# Roller foot: the ankle housing on a post down to a bridge between two flat side rails (their soles exactly
# SOLE_DROP_C below the ankle); a toe beam with three splayed claw toes in front, a heel beam behind. Two axles of
# dual wheels run between the rails, one ahead of the post and one behind it, the treads on the sole line. A toe
# piston runs between the dual wheels to the toe beam.
FOOT_X = -0.008  # foot centre line
RAIL_X = 0.08  # side rails at FOOT_X -+ RAIL_X
RAIL_HW, RAIL_HD = 0.016, 0.03
WHEEL_R = 0.06
WHEEL_HW = 0.023  # tread half-width
WHEEL_DX = 0.034  # each wheel of a pair this far from FOOT_X (hub gap 0.022 between them)
AXLES = (("front", 0.105), ("rear", -0.11))
_AX_Z = SOLE + WHEEL_R
LEG_MEMBERS += [
    drum("leg_foot", "ankle_drum", -0.08, 0.068, 0.0, 0.0, k(0.042)),
    beam("leg_foot", "ankle_post", (FOOT_X, 0.0, -0.02), (FOOT_X, 0.0, SOLE + 0.05), k(0.036), 0.03, chamfer=0.45),
    beam("leg_foot", "foot_bridge", (FOOT_X - RAIL_X, 0.0, SOLE + 0.05), (FOOT_X + RAIL_X, 0.0, SOLE + 0.05), 0.02, 0.022,
         chamfer=0.45),
    beam("leg_foot", "foot_rail_outer", (FOOT_X - RAIL_X, -0.20, SOLE + RAIL_HD), (FOOT_X - RAIL_X, 0.19, SOLE + RAIL_HD),
         RAIL_HW, RAIL_HD, chamfer=0.45),
    beam("leg_foot", "foot_rail_inner", (FOOT_X + RAIL_X, -0.20, SOLE + RAIL_HD), (FOOT_X + RAIL_X, 0.19, SOLE + RAIL_HD),
         RAIL_HW, RAIL_HD, chamfer=0.45),
    beam("leg_foot", "toe_beam", (FOOT_X - RAIL_X - RAIL_HW, 0.19, SOLE + 0.03), (FOOT_X + RAIL_X + RAIL_HW, 0.19, SOLE + 0.03),
         0.03, 0.02, chamfer=0.45),
    beam("leg_foot", "heel_beam", (FOOT_X - RAIL_X - RAIL_HW, -0.20, SOLE + 0.03), (FOOT_X + RAIL_X + RAIL_HW, -0.20, SOLE + 0.03),
         0.03, 0.02, chamfer=0.45),
    beam("leg_foot", "toe_claw_mid", (FOOT_X, 0.19, SOLE + 0.028), (FOOT_X, 0.34, SOLE + 0.012), 0.034, 0.028,
         hw1=0.011, hd1=0.012, chamfer=0.4),
    beam("leg_foot", "toe_claw_outer", (FOOT_X - 0.07, 0.18, SOLE + 0.028), (FOOT_X - 0.145, 0.31, SOLE + 0.012), 0.03, 0.028,
         hw1=0.011, hd1=0.012, chamfer=0.4),
    beam("leg_foot", "toe_claw_inner", (FOOT_X + 0.07, 0.18, SOLE + 0.028), (FOOT_X + 0.145, 0.31, SOLE + 0.012), 0.03, 0.028,
         hw1=0.011, hd1=0.012, chamfer=0.4),
]
for _tag, _y in AXLES:
    for _side, _sx in (("o", -1.0), ("i", 1.0)):
        _x = FOOT_X + _sx * WHEEL_DX
        LEG_MEMBERS += [
            wheel("leg_foot", "foot_wheel_%s_%s" % (_tag, _side), _x - WHEEL_HW, _x + WHEEL_HW, _y, _AX_Z, WHEEL_R),
            drum("leg_foot", "foot_hub_%s_%s" % (_tag, _side), _x - _sx * 0.012, _x + _sx * (WHEEL_HW + 0.004), _y, _AX_Z, 0.028),
        ]
LEG_FEATURES += [
    strut("leg_foot", "foot_axle_front", (FOOT_X - RAIL_X, AXLES[0][1], _AX_Z), (FOOT_X + RAIL_X, AXLES[0][1], _AX_Z), 0.011),
    strut("leg_foot", "foot_axle_rear", (FOOT_X - RAIL_X, AXLES[1][1], _AX_Z), (FOOT_X + RAIL_X, AXLES[1][1], _AX_Z), 0.011),
    piston("leg_foot", "toe_piston", (FOOT_X, 0.035, -0.03), (FOOT_X, 0.19, SOLE + 0.09), k(0.008), k(0.005)),
    # Gussets from the post onto the bridge, in front of and behind it (between the wheel pairs).
    xz_plate("leg_foot", "ankle_gusset_front", 0.024, [(FOOT_X - 0.07, SOLE + 0.07), (FOOT_X + 0.07, SOLE + 0.07), (FOOT_X + 0.03, -0.06), (FOOT_X - 0.03, -0.06)], 0.012),
    xz_plate("leg_foot", "ankle_gusset_rear", -0.024, [(FOOT_X - 0.07, SOLE + 0.07), (FOOT_X + 0.07, SOLE + 0.07), (FOOT_X + 0.03, -0.06), (FOOT_X - 0.03, -0.06)], 0.012),
]

# --- Roller leg unit (metres from the ground) ------------------------------------------------------------------
# A compact pelvis kept low (ruling 8): a box pelvis beam between the hip bearings, hip axles out into the thighs'
# housings, a flush turntable plate under the body's slewing ring, gusset plates and waist dampers. Its top is
# PELVIS_TOP; the body's lowest point (the waist ring, 3.877 m) stays above it.
PELVIS_TOP = 3.816
UNIT_MEMBERS = [
    beam("leg_pelvis", "pelvis_beam", (-0.40, 0.0, 3.751), (0.40, 0.0, 3.751), PELVIS_TOP - 3.751, k(0.085), chamfer=0.4),
    beam("leg_pelvis", "hip_bearing", (-0.40, 0.0, 3.751), (-0.56, 0.0, 3.751), PELVIS_TOP - 3.751, PELVIS_TOP - 3.751,
         chamfer=OCTAGON, mirror=True),
    beam("leg_pelvis", "turntable", (0.0, 0.0, PELVIS_TOP - 0.03), (0.0, 0.0, PELVIS_TOP), 0.20, 0.20, chamfer=OCTAGON),
]
UNIT_FEATURES = [
    strut("leg_pelvis", "hip_axle", (-0.56, 0.0, 3.751), (-HIP_X, 0.0, 3.751), k(0.03), mirror=True),
    xz_plate("leg_pelvis", "pelvis_gusset_front", 0.11, [(-0.38, 3.68), (0.38, 3.68), (0.22, 3.805), (-0.22, 3.805)], 0.018),
    xz_plate("leg_pelvis", "pelvis_gusset_rear", -0.11, [(-0.38, 3.68), (0.38, 3.68), (0.22, 3.805), (-0.22, 3.805)], 0.018),
    piston("leg_pelvis", "waist_damper", (-0.28, 0.17, 3.7), (-0.16, 0.17, 3.79), k(0.014), k(0.009), mirror=True),
]

RECIPE = {
    "id": "medium",
    "thickness": THICKNESS,
    "body": {"shoulder_x": SHOULDER_X, "mesh_units": "container", "hatch_travel": HATCH_TRAVEL, "seat_travel": SEAT_TRAVEL,
             "members": BODY_MEMBERS + HATCH_MEMBERS + SEAT_MEMBERS, "features": BODY_FEATURES + HATCH_FEATURES},
    "arm": {"members": ARM_MEMBERS, "features": ARM_FEATURES},
    "leg": {"members": LEG_MEMBERS, "features": LEG_FEATURES},
    "leg_unit": {"hip_x": HIP_X, "members": UNIT_MEMBERS, "features": UNIT_FEATURES},
    # The legs and leg unit are the roller (High-Mobility) leg frame's: the catalog's leg type, not the body's.
    "files": {"leg_unit": "roller_leg_unit", "legs": "roller_legs"},
}
