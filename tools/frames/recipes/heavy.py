"""Heavy Frame: the siege walker (catalog *_04), from concept heavy_3 (docs/concepts/frames/heavy.jpg).

Read against the picture: a wide rounded pod of a torso on a narrow core, big round shoulder drums that
ride on the arms, upper arms slanting in from the drums to the elbows, heavy forearm cuffs, thick tapered
thighs, long shins with a rear truss and a calf piston, broad flat feet, a wide stance. The global rules
override the picture: the shared joint layout (one height for every frame), thickness 1.45, no head (the
picture's top camera becomes a flush lens in the top-front of the canopy), left-right symmetric, one frame
colour.

Units and axes: Blender (+X right, +Y front, +Z up). Limb pieces: container units around each piece's
joint, drawn as the LEFT limb (outboard is -X). Body: container units (mesh_units "container"; Godot
places the body pieces in Body/FrameMesh, scaled by WORLD_SCALE), origin at the Body pivot. Leg unit:
metres from the ground.

Thickness: every station (half-width and half-depth) and every strut and piston radius is the
Standard-equivalent value times THICKNESS, through st() and r(). Paths (positions and lengths) are written
as the Heavy places them and are never scaled.

Layout constraints this shape meets (container units unless stated):
  - the body clears the thigh swing (frame_shapes_verify samples a run, a punch and the kneel): everything under
    the pod lies within 0.21 (0.35 m) of the vertical axis, inside the thighs' inner faces (0.40 m), so turning,
    bowing or leaning never swings it over a thigh; the lowest point (the waist ring) is at -0.27 (3.387 m);
  - the cockpit cavity's corners (|x| = 0.24, z = +-0.333, y -0.446 / 0.479; frame_models_verify) lie in open
    space inside the pod; the lower core's spine, struts and dampers pass behind and beside the seated pilot
    mannequin's legs (seen only with the hatch open);
  - each upper arm's inner edge stays outside the body's half-width at shoulder height (the drums ride
    on the arms, outboard of the body's socket bosses);
  - the hatch (SlidingCarriage) covers the cavity's upper front and lifts up and forward clear of its opening
    and the canopy lip (FrameVariantData.HATCH_TRAVEL_BY_MODEL), away from the kneeling mech's raised thigh.
"""
from frame_lib import ANKLE_DROP_C, ELBOW_DROP_C, KNEE_DROP_C, SOLE_DROP_C, WRIST_DROP_C

THICKNESS = 1.45
SHOULDER_X = 1.30  # metres, as BODY_SOCKETS_HEAVY
HIP_X = 0.72  # metres, as LEG_UNIT_SOCKETS_HEAVY


def st(*rows):
    """Stations (t, half-width, half-depth) given at Standard thickness, scaled to this frame."""
    return [(t, hw * THICKNESS, hd * THICKNESS) for t, hw, hd in rows]


def r(v):
    """A strut or piston radius given at Standard thickness."""
    return v * THICKNESS


def member(piece, name, path, stations, exponent=3.0, sides=12, mirror=False):
    return {"piece": piece, "name": name, "path": path, "stations": stations,
            "exponent": exponent, "sides": sides, "mirror": mirror}


def disc(piece, name, x0, x1, y, z, radius_rows, sides=16, mirror=False):
    """A round member along X (a joint drum or axle housing)."""
    return member(piece, name, [(x0, y, z), (x1, y, z)], st(*radius_rows), exponent=2.0, sides=sides, mirror=mirror)


# --- Body -------------------------------------------------------------------------------------------------
# Wide flattened pod (canopy lid over two rounded flank lobes, rear bulkhead, hatch in front) on a compact open
# core (waist ring, spine column, cage struts, dampers). The cockpit cavity inside the pod is left open.
BODY_MEMBERS = [
    # Canopy: the pod's lid, domed front to back; its underside clears the pilot's head.
    member("CockpitTub", "pod_canopy",
           [(0.0, -0.50, 0.42), (0.0, -0.25, 0.48), (0.0, 0.10, 0.505), (0.0, 0.42, 0.48), (0.0, 0.62, 0.40)],
           st((0.0, 0.30, 0.021), (0.22, 0.428, 0.041), (0.5, 0.455, 0.052), (0.78, 0.434, 0.041), (1.0, 0.297, 0.021)),
           exponent=2.4, sides=18),
    # Flank lobes: the pod's rounded sides, outboard of the cavity.
    member("CockpitTub", "pod_flank", [(0.47, -0.50, 0.32), (0.47, 0.08, 0.34), (0.47, 0.58, 0.34)],
           st((0.0, 0.069, 0.075), (0.1, 0.103, 0.12), (0.3, 0.128, 0.152), (0.55, 0.131, 0.152), (0.8, 0.121, 0.135),
              (0.93, 0.097, 0.105), (1.0, 0.062, 0.066)),
           exponent=2.2, sides=16, mirror=True),
    # Lower core: everything under the pod stays within CORE_R of the body's vertical axis, inside the thighs'
    # inner faces, so a torso turn, bow or lean never swings it over a raised thigh. A waist bearing ring, a
    # spine column at the back and two front cage struts carry the pod.
    member("CockpitTub", "waist_ring", [(0.0, 0.0, -0.27), (0.0, 0.0, -0.20)],
           st((0.0, 0.124, 0.124), (0.3, 0.138, 0.138), (1.0, 0.131, 0.131)),
           exponent=2.0, sides=20),
    member("CockpitTub", "spine_column", [(0.0, -0.10, -0.22), (0.0, -0.12, 0.12)],
           st((0.0, 0.055, 0.045), (0.5, 0.048, 0.041), (1.0, 0.062, 0.05)),
           exponent=2.6, sides=12),
    # Rear: a rounded bulkhead closes the pod behind the cockpit, and a spine closes the core below it.
    member("CockpitTub", "pod_back", [(-0.40, -0.50, 0.27), (0.0, -0.53, 0.27), (0.40, -0.50, 0.27)],
           st((0.0, 0.124, 0.034), (0.3, 0.152, 0.041), (0.5, 0.155, 0.045), (0.7, 0.152, 0.041), (1.0, 0.124, 0.034)),
           exponent=2.6, sides=14),
    # Arm-joint sockets: a boss on each flank at the shoulder, the drums turn on them.
    disc("CockpitTub", "shoulder_socket", 0.60, 0.72, 0.0, 0.25,
         ((0.0, 0.083, 0.083), (0.75, 0.083, 0.083), (1.0, 0.062, 0.062)), mirror=True),
    # Hatch (the pod's front face), bowed forward, with the visor brow across its upper part.
    member("SlidingCarriage", "hatch_plate", [(-0.42, 0.50, 0.24), (0.0, 0.60, 0.24), (0.42, 0.50, 0.24)],
           st((0.0, 0.117, 0.021), (0.2, 0.152, 0.031), (0.5, 0.162, 0.034), (0.8, 0.152, 0.031), (1.0, 0.117, 0.021)),
           exponent=3.0, sides=12),
    member("SlidingCarriage", "hatch_visor", [(-0.34, 0.60, 0.37), (0.0, 0.665, 0.37), (0.34, 0.60, 0.37)],
           st((0.0, 0.017, 0.014), (0.5, 0.024, 0.017), (1.0, 0.017, 0.014)),
           exponent=2.5, sides=10),
]
BODY_FEATURES = [
    # The built-in camera: a lens flush in the canopy's top-front.
    ("strut", {"piece": "CockpitTub", "name": "camera_lens", "a": (0.0, 0.45, 0.50), "b": (0.0, 0.47, 0.535),
               "r": r(0.028), "sides": 10}),
    ("strut", {"piece": "CockpitTub", "name": "cage_strut", "a": (0.11, 0.12, -0.22), "b": (0.12, 0.13, 0.08),
               "r": r(0.015), "sides": 8, "mirror": True}),
    ("piston", {"piece": "CockpitTub", "name": "waist_damper", "a": (0.14, -0.04, -0.21), "b": (0.12, -0.08, 0.08),
                "r_outer": r(0.016), "r_inner": r(0.009), "mirror": True}),
    ("bevel", {"target": "pod_flank", "width": 0.012}),
    ("bevel", {"target": "hatch_plate", "width": 0.008}),
]

# --- Arm (left; the right is its mirror) ---------------------------------------------------------------------
ARM_MEMBERS = [
    # Shoulder drum on the arm: a hub turning in the body's socket, then the big drum outboard of it.
    disc("arm_upper", "shoulder_drum", 0.025, -0.235, 0.0, 0.05,
         ((0.0, 0.05, 0.05), (0.18, 0.052, 0.052), (0.24, 0.124, 0.124), (0.88, 0.124, 0.124), (1.0, 0.093, 0.093)),
         sides=20),
    # Drum face: the darker round face of the picture's shoulder pods, a step proud of the drum.
    disc("arm_upper", "drum_face", -0.23, -0.25, 0.0, 0.05, ((0.0, 0.076, 0.076), (1.0, 0.066, 0.066)), sides=20),
    # Upper arm: slants in from under the drum to the elbow, waisted above the elbow.
    member("arm_upper", "upper_arm", [(-0.10, 0.0, -0.03), (-0.06, 0.0, -0.22), (0.0, 0.0, -(ELBOW_DROP_C + 0.02))],
           st((0.0, 0.062, 0.076), (0.2, 0.069, 0.086), (0.5, 0.068, 0.083), (0.8, 0.059, 0.072), (1.0, 0.052, 0.066)),
           exponent=4.0, sides=14),
    # Forearm: elbow drum, then a heavy cuff tapering to the wrist face.
    disc("arm_forearm", "elbow_drum", 0.10, -0.10, 0.0, 0.0,
         ((0.0, 0.048, 0.048), (0.15, 0.059, 0.059), (0.85, 0.059, 0.059), (1.0, 0.048, 0.048))),
    member("arm_forearm", "forearm_cuff", [(0.0, 0.0, 0.04), (0.0, 0.012, -0.20), (0.0, 0.012, -WRIST_DROP_C)],
           st((0.0, 0.052, 0.059), (0.18, 0.079, 0.09), (0.55, 0.083, 0.09), (0.85, 0.076, 0.072), (1.0, 0.076, 0.059)),
           exponent=4.0, sides=14),
]
ARM_FEATURES = [
    # Bicep hydraulic on the front of the upper arm.
    ("piston", {"piece": "arm_upper", "name": "bicep_piston", "a": (-0.085, 0.125, -0.07), "b": (-0.02, 0.105, -0.33),
                "r_outer": r(0.015), "r_inner": r(0.009)}),
    # Forearm hydraulic behind the cuff.
    ("piston", {"piece": "arm_forearm", "name": "forearm_piston", "a": (0.0, -0.15, -0.02), "b": (0.0, -0.125, -0.36),
                "r_outer": r(0.013), "r_inner": r(0.008)}),
    ("bevel", {"target": "upper_arm", "width": 0.008}),
    ("bevel", {"target": "forearm_cuff", "width": 0.008}),
]

# --- Leg (left; the right is its mirror) ----------------------------------------------------------------------
# The foot is broad but kept short (0.94 m heel to toe): a longer foot (1.14 m) made the run's landing shift
# sink the feet into a 12 degree slope (heavy_legs_motion_verify). The shin's rear truss is its own piece so
# each mesh's bounds stay tight for the pelvis grounding.
_FOOT_HD = 0.052  # foot block half-height at Standard thickness; the sole sits exactly SOLE_DROP_C below the ankle
_FOOT_Z = -SOLE_DROP_C + _FOOT_HD * THICKNESS
LEG_MEMBERS = [
    # Thigh: hip housing, then a thick block bowed slightly forward, waisted above the knee.
    disc("leg_thigh", "hip_housing", 0.13, -0.13, 0.0, 0.0,
         ((0.0, 0.055, 0.055), (0.2, 0.066, 0.066), (0.8, 0.066, 0.066), (1.0, 0.055, 0.055))),
    member("leg_thigh", "thigh", [(0.0, 0.0, 0.06), (0.0, 0.025, -0.36), (0.0, 0.0, -(KNEE_DROP_C + 0.02))],
           st((0.0, 0.09, 0.103), (0.1, 0.128, 0.138), (0.45, 0.131, 0.138), (0.75, 0.11, 0.117), (0.9, 0.076, 0.083), (1.0, 0.062, 0.069)),
           exponent=5.0, sides=16),
    # Thigh side vent: a raised rib panel on the outer face.
    member("leg_thigh", "thigh_vent", [(-0.18, 0.03, -0.10), (-0.18, 0.03, -0.46)],
           st((0.0, 0.012, 0.055), (0.5, 0.014, 0.062), (1.0, 0.012, 0.05)), exponent=3.0, sides=8),
    # Shin: knee drum, a front plate member offset forward, a rear truss of paired rails and zig-zag
    # braces (the picture's open lattice), tapering to the ankle.
    disc("leg_shin", "knee_drum", 0.13, -0.13, 0.0, 0.0,
         ((0.0, 0.052, 0.052), (0.15, 0.066, 0.066), (0.85, 0.066, 0.066), (1.0, 0.052, 0.052))),
    disc("leg_shin", "knee_cap", -0.13, -0.17, 0.0, 0.0, ((0.0, 0.083, 0.083), (1.0, 0.069, 0.069)), sides=16),
    disc("leg_shin", "knee_cap_inner", 0.13, 0.155, 0.0, 0.0, ((0.0, 0.076, 0.076), (1.0, 0.066, 0.066)), sides=16),
    member("leg_shin", "shin", [(0.0, 0.035, 0.04), (0.0, 0.05, -0.30), (0.0, 0.025, -(ANKLE_DROP_C + 0.02))],
           st((0.0, 0.069, 0.076), (0.12, 0.09, 0.09), (0.4, 0.086, 0.083), (0.8, 0.066, 0.066), (1.0, 0.055, 0.059)),
           exponent=4.5, sides=16),
    # Foot: ankle drum, an instep down to a broad flat foot block, toe and heel bumpers.
    disc("leg_foot", "ankle_drum", 0.10, -0.10, 0.0, 0.0,
         ((0.0, 0.041, 0.041), (0.2, 0.048, 0.048), (0.8, 0.048, 0.048), (1.0, 0.041, 0.041))),
    member("leg_foot", "instep", [(0.0, -0.02, 0.03), (0.0, 0.14, -0.09)],
           st((0.0, 0.059, 0.059), (1.0, 0.09, 0.048)), exponent=3.0, sides=12),
    member("leg_foot", "foot_block", [(0.0, -0.19, _FOOT_Z), (0.0, 0.30, _FOOT_Z)],
           st((0.0, 0.103, _FOOT_HD), (0.1, 0.124, _FOOT_HD), (0.7, 0.131, _FOOT_HD), (0.92, 0.117, _FOOT_HD), (1.0, 0.086, _FOOT_HD)),
           exponent=4.0, sides=12),
    member("leg_foot", "toe_bumper", [(-0.16, 0.26, -0.135), (0.16, 0.26, -0.135)],
           st((0.0, 0.041, 0.041), (0.5, 0.050, 0.048), (1.0, 0.041, 0.041)), exponent=2.5, sides=12),
    member("leg_foot", "heel_bumper", [(-0.13, -0.17, -0.14), (0.13, -0.17, -0.14)],
           st((0.0, 0.034, 0.034), (0.5, 0.041, 0.038), (1.0, 0.034, 0.034)), exponent=2.5, sides=12),
]
LEG_FEATURES = [
    ("strut", {"piece": "leg_shin_truss", "name": "truss_rail", "a": (0.06, -0.12, -0.06), "b": (0.045, -0.085, -0.70),
               "r": r(0.015), "sides": 6, "mirror": True}),
    ("strut", {"piece": "leg_shin_truss", "name": "truss_brace_1", "a": (0.06, -0.115, -0.10), "b": (-0.055, -0.105, -0.30), "r": r(0.011)}),
    ("strut", {"piece": "leg_shin_truss", "name": "truss_brace_2", "a": (-0.055, -0.105, -0.30), "b": (0.05, -0.095, -0.50), "r": r(0.011)}),
    ("strut", {"piece": "leg_shin_truss", "name": "truss_brace_3", "a": (0.05, -0.095, -0.50), "b": (-0.047, -0.088, -0.68), "r": r(0.011)}),
    ("piston", {"piece": "leg_shin_truss", "name": "calf_piston", "a": (0.0, -0.15, -0.03), "b": (0.0, -0.115, -0.52),
                "r_outer": r(0.019), "r_inner": r(0.011)}),
    ("bevel", {"target": "thigh", "width": 0.010}),
    ("bevel", {"target": "shin", "width": 0.008}),
    ("bevel", {"target": "foot_block", "width": 0.010}),
]

# --- Leg unit (metres from the ground) ---------------------------------------------------------------------
# A pelvis block between the hips, hip axles out to the thighs, a waist column up into the body's open core,
# waist dampers and a front plate.
UNIT_MEMBERS = [
    member("leg_pelvis", "pelvis", [(-0.34, 0.0, 2.99), (0.34, 0.0, 2.99)],
           st((0.0, 0.103, 0.152), (0.2, 0.131, 0.186), (0.5, 0.138, 0.193), (0.8, 0.131, 0.186), (1.0, 0.103, 0.152)),
           exponent=3.0, sides=12),
    member("leg_pelvis", "pelvis_front", [(-0.26, 0.29, 2.95), (0.26, 0.29, 2.95)],
           st((0.0, 0.079, 0.021), (0.5, 0.09, 0.028), (1.0, 0.079, 0.021)), exponent=3.0, sides=10),
    member("leg_pelvis", "waist_column", [(0.0, 0.0, 3.10), (0.0, 0.0, 3.33)],
           st((0.0, 0.138, 0.138), (0.6, 0.138, 0.138), (0.7, 0.172, 0.172), (1.0, 0.172, 0.172)),
           exponent=2.0, sides=16),
]
UNIT_FEATURES = [
    ("strut", {"piece": "leg_pelvis", "name": "hip_axle", "a": (0.30, 0.0, 3.001), "b": (HIP_X - 0.06, 0.0, 3.001),
               "r": r(0.069), "sides": 12, "mirror": True}),
    ("piston", {"piece": "leg_pelvis", "name": "waist_damper", "a": (0.22, 0.30, 3.05), "b": (0.12, 0.19, 3.30),
                "r_outer": r(0.024), "r_inner": r(0.014), "mirror": True}),
    ("bevel", {"target": "pelvis", "width": 0.012}),
]

RECIPE = {
    "id": "heavy",
    "thickness": THICKNESS,
    "body": {"shoulder_x": SHOULDER_X, "mesh_units": "container", "members": BODY_MEMBERS, "features": BODY_FEATURES},
    "arm": {"members": ARM_MEMBERS, "features": ARM_FEATURES},
    "leg": {"members": LEG_MEMBERS, "features": LEG_FEATURES},
    "leg_unit": {"hip_x": HIP_X, "members": UNIT_MEMBERS, "features": UNIT_FEATURES},
}
