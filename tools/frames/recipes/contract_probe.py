"""Contract probe: plain tapered members on the shared joint layout, no design.

The fixture for build_frame_models.check(). It uses every section, required piece,
socket and feature kind the library interprets, each piece built around its own
joint and far under every triangle budget. It is not a frame design.
"""
from frame_lib import ANKLE_DROP_C, ELBOW_DROP_C, KNEE_DROP_C, LAYOUT, SOLE_DROP_C, WRIST_DROP_C

THICKNESS = 1.0
SHOULDER_X = LAYOUT["shoulder_x"][0]  # metres; the spans and heights are the layout's (ADR 0008)
HIP_X = LAYOUT["hip_x"][0]
HIP_Y = LAYOUT["hip_y"]


def _tube(piece, name, top_z, bottom_z, r_top, r_bottom):
    """A straight member down the piece's joint axis, tapering from r_top to r_bottom."""
    return {
        "piece": piece,
        "name": name,
        "path": [(0.0, 0.0, top_z), (0.0, 0.0, bottom_z)],
        "stations": [(0.0, r_top * THICKNESS, r_top * THICKNESS), (1.0, r_bottom * THICKNESS, r_bottom * THICKNESS)],
    }


RECIPE = {
    "id": "contract_probe",
    "thickness": THICKNESS,
    "body": {
        "shoulder_x": SHOULDER_X,
        "members": [
            # Tub from the waist socket up past the shoulder line, widest at the chest.
            {"piece": "CockpitTub", "name": "probe_tub", "path": [(0.0, 0.0, -0.84), (0.0, 0.0, 0.55)],
             "stations": [(0.0, 0.40, 0.30), (0.7, 0.70, 0.50), (1.0, 0.55, 0.40)]},
            # Thin hatch plate on the front (+Y) of the tub.
            {"piece": "SlidingCarriage", "name": "probe_hatch", "path": [(0.0, 0.58, -0.25), (0.0, 0.58, 0.30)],
             "stations": [(0.0, 0.25, 0.05), (1.0, 0.25, 0.05)]},
        ],
        "features": [
            # Yoke from flank to flank through both shoulder sockets.
            ("strut", {"piece": "CockpitTub", "name": "probe_yoke", "a": (-SHOULDER_X, 0.0, 0.42), "b": (SHOULDER_X, 0.0, 0.42), "r": 0.08}),
        ],
    },
    "arm": {
        "members": [
            _tube("arm_upper", "probe_upper_arm", 0.10, -(ELBOW_DROP_C + 0.03), 0.12, 0.09),
            _tube("arm_forearm", "probe_forearm", 0.08, -WRIST_DROP_C, 0.10, 0.08),
        ],
        "features": [
            ("bevel", {"target": "probe_forearm", "width": 0.01, "segments": 1}),
        ],
    },
    "leg": {
        "members": [
            _tube("leg_thigh", "probe_thigh", 0.10, -(KNEE_DROP_C + 0.02), 0.15, 0.11),
            _tube("leg_shin", "probe_shin", 0.08, -(ANKLE_DROP_C + 0.02), 0.12, 0.09),
            # Foot: from above the ankle down to the sole, long front to back at the sole.
            {"piece": "leg_foot", "name": "probe_foot", "path": [(0.0, 0.0, 0.06), (0.0, 0.0, -SOLE_DROP_C)],
             "stations": [(0.0, 0.09, 0.09), (1.0, 0.12, 0.24)]},
        ],
        "features": [
            ("piston", {"piece": "leg_shin", "name": "probe_shin_piston", "a": (0.0, 0.16, -0.05), "b": (0.0, 0.16, -0.60),
                        "r_outer": 0.04, "r_inner": 0.02}),
        ],
    },
    "leg_unit": {
        "hip_x": HIP_X,
        "members": [
            # Pelvis bar from hip to hip at hip height; a member along X takes its width on Z.
            {"piece": "leg_pelvis", "name": "probe_pelvis", "path": [(-HIP_X, 0.0, HIP_Y), (HIP_X, 0.0, HIP_Y)],
             "stations": [(0.0, 0.16, 0.20), (0.5, 0.24, 0.28), (1.0, 0.16, 0.20)], "exponent": 3.0},
        ],
        "features": [],
    },
}
