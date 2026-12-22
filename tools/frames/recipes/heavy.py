"""Heavy Frame (catalog *_04): the house walking tank with its armour taken off (frame shapes spec 4.3).

A steel structure, not a skeleton: chamfered box-section beams, I-beams, C-channels, gusset plates, bolted
brackets, cross bracing, octagonal joint housings and exposed hydraulic pistons, with see-through gaps between
members. Every angle is 90 or 45 degrees; nothing is round except the pistons. No head: a sensor block sits flush
in the top front of the cage. One frame colour. The stocky bulk of the references (design_valkren, the owner's
photos) is armour: each limb member here is about half to two-thirds as wide as the "line" armour block over it
(measured on the mech: thigh armour 0.96 x 0.81 m, shin 0.96 x 0.84 m, forearm 0.71 x 0.74 m, foot 0.81 x 1.0 m).

Heavy's variation (spec 4.3 table): doubled, larger shoulder-mount frames (two gusseted brackets per side around a
bearing block); extra-thick shins (two deep C-channel side members, cross-braced in front, with two big exposed
pistons behind). The widest stance of ADR 0007 (hips at x 0.80) is gone: every frame stands at hips x 0.95 and
shoulders x 1.55 (ADR 0008). Flat claw feet with three splayed claw toes.

Units and axes: Blender (+X right, +Y front, +Z up). Limb pieces: limb container units (metres / LIMB_WORLD_SCALE,
2.1) around each piece's joint, drawn as the LEFT limb (outboard is -X). Body: container units (mesh_units "container"), origin at the Body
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

Layout constraints this shape meets on the ADR 0008 layout (body container units unless stated; hips at +-0.565,
i.e. 0.95 m, 1.34 m below the body pivot; measured in FRAME_BUILD, 2026-12-17):
  - hip clearance (heavy_frame_fixes_verify): body geometry within 0.4 m of a hip joint stays above the hip top
    (the hip plus 0.2 m, z -0.679): the body's lowest point, the waist ring at z -0.43 (4.369 m), stands 0.42 m over
    the thighs' top (3.952 m). The cage's bottom side beams end at z -0.36 and everything lower (floor rails, floor
    channels, ties, the waist ring) stays within |x| LOW_X (0.395 m), as on ADR 0007's layout (hip top z -0.381);
  - thigh swing (frame_shapes_verify i, run, punch and kneel): the chin, LOW_X and the floor's front edge
    (FLOOR_FRONT) keep every body vertex outside the thighs at the test's samples; the thigh frame sits outboard on
    its hip (innermost point 0.660 m);
  - mixed shoulders (frame_shapes_verify g): the shoulder mounts end at |x| MOUNT_END 0.72 (1.210 m,
    ShoulderSpan.MOUNT_END); the arm's shoulder drum runs in from the 1.55 m socket to meet them, so its inner end
    (1.210 m) is the upper arm's innermost point;
  - the foot is 0.56 long (1.18 m, heel to claw tip), the length the run's landing on a 12 degree slope allows
    (heavy_legs_motion_verify), and its sole is flat at SOLE_DROP_C.
"""
from arm_length import OLD_WRIST_C as WRIST_DROP_C
from arm_length import ARM_WIDTH, lengthen_recipe
from frame_lib import SOLE_DROP_C

from .pelvis import pelvis_unit

THICKNESS = 1.45
SHOULDER_X = 1.42  # metres, as BODY_SOCKETS_HEAVY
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


# The body is built by tools/frames/torso.py (ADR 0009).
MOUNT_END = 0.643  # outer end of the body's shoulder ring, container units (torso.BUILDS): the arm's drum starts there

# --- Arm (left; the right is its mirror) ----------------------------------------------------------------------
ARM_MEMBERS = [
    # Shoulder joint housing: an octagonal drum turning in the body's shoulder ring, a face plate outboard.
    drum("arm_upper", "shoulder_drum", (SHOULDER_X - MOUNT_END * 1.68) / 2.1 / ARM_WIDTH, -0.12, 0.0, 0.0, k(0.061)),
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

# Drawn at the first arm lengths; the longer arms of 2026-12-22 stretch the members between the joints.
ARM_MEMBERS, ARM_FEATURES = lengthen_recipe(ARM_MEMBERS), lengthen_recipe(ARM_FEATURES)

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

# --- Leg unit (metres from the ground): the shared pelvis (recipes/pelvis.py) at this frame's thickness -------
# Its top stays below the body's lowest point, the waist ring, 4.369 m.
PELVIS_TOP = 4.20  # under every body's waist core (tools/frames/torso.py)

RECIPE = {
    "id": "heavy",
    "thickness": THICKNESS,
    "body": {"shoulder_x": SHOULDER_X},
    "arm": {"members": ARM_MEMBERS, "features": ARM_FEATURES},
    "leg": {"members": LEG_MEMBERS, "features": LEG_FEATURES},
    "leg_unit": pelvis_unit(THICKNESS, PELVIS_TOP),
}
