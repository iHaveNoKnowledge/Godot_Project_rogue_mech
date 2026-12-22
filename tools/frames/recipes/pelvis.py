"""The pelvis every leg unit is built around (metres from the ground, Blender axes: +Y front, +Z up).

ADR 0008: the waist stands LAYOUT["leg_waist"] - LAYOUT["hip_y"] (0.5 m) above the hip axles, so the pelvis
reads as its own block between the torso and the thighs: a keel-shaped core that narrows to the crotch, an
octagonal bearing out to each hip, wing plates front and rear, and a waist column that is clearly thinner
than both the core and the torso.

`top` is the turntable's upper face; it stays below the lowest point of the body that stands on it.
"""
from frame_lib import LAYOUT

OCTAGON = 0.586
PIECE = "leg_pelvis"


def _beam(name, a, b, stations, chamfer=0.3, mirror=False):
    return {"piece": PIECE, "name": name, "path": [a, b], "stations": stations, "profile": "box",
            "chamfer": chamfer, "mirror": mirror}


def _plate(name, y, pts, thickness):
    return ("plate", {"piece": PIECE, "name": name, "pts": [(x, y, z) for x, z in pts],
                      "thickness": thickness, "mirror": True})


def pelvis_unit(thickness: float, top: float) -> dict:
    """The "leg_unit" section of a recipe."""
    hip_x, z = LAYOUT["hip_x"][0], LAYOUT["hip_y"]
    q = hip_x / 0.95  # the bearings and wings were drawn for hips at 0.95
    w = 1.0 + (thickness - 1.0) * 0.5  # the core grows by half the frame's extra thickness
    r = 0.15 * w
    d = 0.27 * w  # half depth at the wing plates
    members = [
        _beam("core", (0.0, 0.0, z - 0.46), (0.0, 0.0, z + 0.28),
              [(0.0, 0.12 * w * q, 0.15 * w), (0.38, 0.28 * w * q, d), (0.82, 0.33 * w * q, d), (1.0, 0.26 * w * q, 0.20 * w)]),
        _beam("hip_bearing", (-0.26 * q, 0.0, z), (-0.60 * q, 0.0, z), [(0.0, r, r), (1.0, r, r)], OCTAGON, True),
        _beam("hip_collar", (-0.50 * q, 0.0, z), (-0.57 * q, 0.0, z), [(0.0, r * 1.25, r * 1.25), (1.0, r * 1.25, r * 1.25)],
              OCTAGON, True),
        _beam("waist_column", (0.0, 0.0, z + 0.26), (0.0, 0.0, top - 0.04), [(0.0, 0.14, 0.14), (1.0, 0.14, 0.14)], OCTAGON),
        _beam("turntable", (0.0, 0.0, top - 0.05), (0.0, 0.0, top), [(0.0, 0.23, 0.23), (1.0, 0.23, 0.23)], OCTAGON),
    ]
    wing = [(-0.08, z + 0.24), (-0.34 * w, z + 0.24), (-0.66, z + 0.10), (-0.66, z - 0.09), (-0.36 * w, z - 0.18),
            (-0.10, z - 0.40)]
    wing = [(x * q, y) for x, y in wing]
    features = [
        ("strut", {"piece": PIECE, "name": "hip_axle", "a": (-0.58 * q, 0.0, z), "b": (-hip_x, 0.0, z), "r": 0.034 * thickness,
                   "sides": 8, "mirror": True}),
        _plate("wing_front", d + 0.015, wing, 0.03),
        _plate("wing_rear", -d - 0.015, wing, 0.03),
        ("piston", {"piece": PIECE, "name": "waist_damper", "a": (-0.27 * w * q, 0.14, z + 0.16), "b": (-0.17, 0.14, top - 0.03),
                    "r_outer": 0.032, "r_inner": 0.018, "mirror": True}),
    ]
    return {"hip_x": hip_x, "members": members, "features": features}
