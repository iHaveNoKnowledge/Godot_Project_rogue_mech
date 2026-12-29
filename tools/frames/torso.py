"""Every frame's body (ADR 0009, 2026-12-22): a spine and shoulder girdle, open rails in front that body armour hangs
on, and the cockpit behind the spine, sized by the real pilot sitting in it (scenes/pilot/pilot_seated.glb).

One layout, four builds (BUILDS): the frames differ in how heavy the members are and how closed the cabin is. The
Standard build keeps the owner's hand-made shoulder bridges and waist core (standard_body_parts.json, taken from the
hand-made body), fitted to the narrower shoulders.

Drawn in metres from the Body pivot (Godot axes: +y up, -z front), written in body container units (metres / 1.68).
Plain Python: python3 tools/frames/torso.py [out_dir]"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import standard_details as sd  # noqa: E402
import standard_fixups as fx  # noqa: E402
from standard_details import BRONZE, HOSE, JOINT, MARK, PANEL, ROD, STEEL, Kit  # noqa: E402

UNIT = 1.68
OUT = os.path.join(HERE, "..", "..", "assets", "models", "frames")
PARTS = os.path.join(HERE, "standard_body_parts.json")
SEAT_FABRIC, SCREEN, GUN = "Frame_Seat", "Frame_Screen", "FrameBuild_Gunmetal"
EXTRA = {SEAT_FABRIC: ((0.045, 0.040, 0.034), 0.0, 0.85), SCREEN: ((0.05, 0.45, 0.55), 0.0, 0.3), GUN: ((0.09, 0.10, 0.12), 0.45, 0.45)}

# --- the layout -----------------------------------------------------------------------------------------------------
SHOULDER = (1.42, 0.231)  # |x| and height of the shoulder joints
WAIST_Y = -0.84
# The seated pilot's reach from the hips (tools/pilot/seat_pilot.py prints it): x, y low and high, z front and back.
PILOT = {"x": 0.260, "lo": -0.525, "hi": 0.889, "front": -0.795, "back": 0.290}
CABIN = {"in_x": 0.395, "floor": -0.655, "roof": 0.830, "front": 0.145, "back": 1.375}  # inner faces
WALL = 0.035
HIPS = (0.0, CABIN["floor"] + 0.030 - PILOT["lo"], CABIN["front"] + 0.030 - PILOT["front"])
SEAT_TRAVEL = CABIN["back"] + 0.075 + 0.05 - (HIPS[2] + PILOT["front"])  # the pilot ends clear behind the cabin
HATCH_TRAVEL = SEAT_TRAVEL + 0.06
RAIL_Z = -0.60  # the front rails' face, where body armour hangs

# id: (file, member size, cabin style, structure material, shoulder mount end in metres or None for the bridges)
BUILDS = {
    "standard": ("standard_body_frame.glb", 1.00, "closed", STEEL, None),
    "light": ("light_body_frame.glb", 0.85, "closed", STEEL, 1.08),
    "medium": ("medium_body_frame.glb", 1.12, "braced", GUN, 1.08),
    "heavy": ("heavy_body_frame.glb", 1.30, "braced", GUN, 1.08),
}


def box(k, m, x0, x1, y0, y1, z0, z1, face=None, bevel=0.0):
    k.plate(m, (min(x0, x1), min(y0, y1), min(z0, z1)), (max(x0, x1), max(y0, y1), max(z0, z1)), face, bevel)


def beam(k, m, a, b, h):
    """A square bar from a to b, half size h."""
    d = sd._norm(sd._sub(b, a))
    k.rod(m, a, b, h * 1.30, 4)


def spine(k, t, m):
    """Vertebrae from the waist to the girdle, in front of the cabin, cables beside them."""
    y, n = -0.62, 7
    step = (0.40 - y) / n
    for i in range(n):
        w = (0.115 + 0.012 * (i % 2)) * t
        box(k, m if i % 2 else JOINT, -w, w, y + 0.008, y + step - 0.008, -0.20, 0.045, "-z", 0.016)
        box(k, PANEL, -0.050 * t, 0.050 * t, y + 0.030, y + step - 0.030, -0.232, -0.19, "-z", 0.010)
        for s in (-1, 1):
            k.rod(ROD, (s * w, y + step / 2, -0.10), (s * (w + 0.022), y + step / 2, -0.10), 0.024, 6)
        y += step
    for s in (-1, 1):
        x = s * 0.185 * t
        k.hose([(s * 0.12, -0.70, -0.05), (x, -0.55, -0.12), (x, -0.15, -0.14), (x, 0.10, -0.12), (s * 0.12, 0.30, -0.10)], 0.017)
        k.hose([(s * 0.10, -0.72, 0.02), (x + s * 0.035, -0.50, -0.06), (x + s * 0.035, -0.05, -0.07), (s * 0.20, 0.12, -0.05)], 0.012)
        k.ram((s * 0.24 * t, -0.60, 0.0), (s * 0.30 * t, 0.06, -0.05), 0.030 * t)
    # Waist block and the floor beams the cabin stands on.
    box(k, m, -0.21 * t, 0.21 * t, -0.735, -0.62, -0.23, 0.20, "-z", 0.03)
    k.rod(JOINT, (0, -0.775, 0), (0, -0.735, 0), 0.17 * t, 14)
    for s in (-1, 1):
        box(k, m, s * 0.17, s * 0.27, -0.735, -0.69, 0.10, 1.34)
        k.bolts((s * 0.15 * t, -0.68, -0.235), (0, 0, -1), 0.0, 1, 0.016, 0.006)
    for z in (0.42, 0.80, 1.18):
        box(k, JOINT, -0.20, 0.20, -0.730, -0.695, z - 0.035, z + 0.035)


def girdle(k, t, m, mount, arms):
    """The shoulder beam across the spine's top. With `mount`, brackets run out to a ring there (the arm's drum starts
    at it), into `arms`: their own mesh, so body armour is fitted to the torso and not to them; without, the hinged
    bridges start at the beam's ends."""
    y = SHOULDER[1]
    box(k, m, -0.42, 0.42, y - 0.115 * t, y + 0.115 * t, -0.17, 0.09, "-z", 0.025)
    box(k, PANEL, -0.17, 0.17, y - 0.075, y + 0.075, -0.205, -0.165, "-z", 0.014)
    k.corners("-z", (-0.17, y - 0.075, -0.205), (0.17, y + 0.075, -0.165), 0.028, 0.012, 0.005)
    for s in (-1, 1):
        box(k, JOINT, s * 0.34, s * 0.455, y - 0.15 * t, y + 0.16 * t, -0.155, 0.10, "-z", 0.012)
        k.bolts((s * 0.398, y, -0.158), (0, 0, -1), 0.062, 4, 0.013, 0.006, ROD, 0.785)
        if mount:
            k_, k = k, arms
            beam(k, m, (s * 0.44, y + 0.07, -0.02), (s * (mount - 0.10), y + 0.05, 0), 0.050 * t)
            beam(k, m, (s * 0.44, y - 0.22, -0.02), (s * (mount - 0.10), y - 0.05, 0), 0.036 * t)
            k.ram((s * 0.46, y + 0.02, -0.12), (s * (mount - 0.12), y + 0.02, -0.09), 0.024 * t)
            k.rod(JOINT, (s * (mount - 0.16), y, 0), (s * (mount - 0.02), y, 0), 0.135 * t, 8)
            k.rod(PANEL, (s * (mount - 0.06), y, 0), (s * mount, y, 0), 0.105 * t, 12)
            k.hose([(s * 0.40, y + 0.13, 0.03), (s * 0.60, y + 0.17, 0.03), (s * 0.80, y + 0.15, 0.03), (s * (mount - 0.08), y + 0.10, 0.03)], 0.015)
            k = k_


def rails(k, t, m):
    """The armour rack: two uprights in front of the spine, held by ribs, with round hardpoints on their faces."""
    for s in (-1, 1):
        x = s * 0.30
        box(k, m, x - 0.045 * t, x + 0.045 * t, -0.42, 0.44, RAIL_Z, RAIL_Z + 0.07 * t, "-z", 0.012)
        for y in (0.33, 0.02, -0.31):
            k.rod(JOINT, (x, y, RAIL_Z + 0.01), (x, y, RAIL_Z - 0.028), 0.062, 10)
            k.rod(BRONZE, (x, y, RAIL_Z - 0.02), (x, y, RAIL_Z - 0.042), 0.030, 8)
        beam(k, m, (s * 0.20, 0.22, -0.13), (x, 0.36, RAIL_Z + 0.04), 0.032 * t)
        beam(k, m, (s * 0.14, -0.02, -0.17), (x, 0.02, RAIL_Z + 0.04), 0.026 * t)
        beam(k, m, (s * 0.15, -0.56, -0.17), (x, -0.36, RAIL_Z + 0.04), 0.032 * t)
        k.ram((s * 0.13, -0.18, -0.19), (s * 0.27, -0.26, RAIL_Z + 0.08), 0.022)
    for y in (0.40, -0.38):
        box(k, JOINT, -0.27, 0.27, y - 0.030 * t, y + 0.030 * t, RAIL_Z + 0.012, RAIL_Z + 0.055)


def cabin(k, t, m, style):
    """The pilot's box: inner faces at CABIN, open at the back where the hatch closes it."""
    c, w = CABIN, WALL
    x, y0, y1, z0, z1 = c["in_x"], c["floor"], c["roof"], c["front"], c["back"]
    skin = PANEL if style == "closed" else JOINT
    box(k, m, -x - w, x + w, y0 - w, y0, z0 - w, z1)  # floor
    box(k, skin, -x - w, x + w, y1, y1 + w, z0 + 0.22, z1)  # roof
    box(k, m, -x - w, x + w, y0 - w, 0.50, z0 - w, z0)  # front wall
    # The raked front of the roof, clear of the pilot's view of the screens.
    f0, f1 = (0.50, z0 - w), (y1 + w, z0 + 0.22)
    d = (w, 0.0)
    for (a, b) in (((-x - w), (x + w)),):
        pts = [(a, f0[0], f0[1]), (b, f0[0], f0[1]), (b, f1[0], f1[1]), (a, f1[0], f1[1])]
        back = [(p[0], p[1] - 0.012, p[2] + w) for p in pts]
        k._quad(PANEL, pts[0], pts[3], pts[2], pts[1])
        k._quad(PANEL, back[0], back[1], back[2], back[3])
        for i in range(4):
            j = (i + 1) % 4
            k._quad(PANEL, pts[i], pts[j], back[j], back[i])
    for s in (-1, 1):
        k_out = s * (x + w)
        # Side wall under the rake's line.
        inner, out = s * x, k_out
        prof = [(y0 - w, z0 - w), (0.50, z0 - w), (y1 + w, z0 + 0.22), (y1 + w, z1), (y0 - w, z1)]
        A = [(inner, y, z) for y, z in prof]
        B = [(out, y, z) for y, z in prof]
        for poly, flip in ((A, s > 0), (B, s < 0)):
            q = poly if flip else poly[::-1]
            for i in range(1, len(q) - 1):
                k._tri(skin, (q[0], q[i], q[i + 1]))
        for i in range(len(prof)):
            j = (i + 1) % len(prof)
            q = (A[i], B[i], B[j], A[j])
            k._quad(skin, *(q if s > 0 else q[::-1]))
        # Outside: corner frame, a ribbed cooler, a service hatch, a hose, all within 0.03 of the wall.
        e = s * (x + w - 0.004)
        q = s * (x + w + 0.022)
        for z in (z0 - w, 0.72, z1 - 0.055 * t):
            box(k, m, e, q, y0 - w, y1 - (0.16 if z < 0.2 else 0.0), z, z + 0.055 * t)
        for y in (y0 - w, 0.02, y1 - 0.02):
            box(k, m, e, q, y, y + 0.05 * t, z0 + (0.20 if y > 0.5 else -w), z1)
        side = "-x" if s < 0 else "+x"
        if style == "closed":
            lo, hi = sorted((e, s * (x + w + 0.008)))
            k.slats((lo, -0.58, 0.22), (hi, -0.05, 0.66), 8, side, 0.010)
            box(k, STEEL, e, s * (x + w + 0.016), -0.58, -0.05, 0.84, 1.26, side, 0.014)
            k.corners(side, (min(e, s * (x + w + 0.016)), -0.58, 0.84), (max(e, s * (x + w + 0.016)), -0.05, 1.26), 0.045, 0.014, 0.005)
            box(k, MARK, e, s * (x + w + 0.0185), -0.10, -0.075, 0.90, 1.20)
        else:
            for a, b in (((-0.60, 0.22), (-0.02, 0.68)), ((-0.02, 0.22), (-0.60, 0.68)), ((-0.60, 0.80), (-0.02, 1.30)), ((-0.02, 0.80), (-0.60, 1.30))):
                k.rod(m, (s * (x + w + 0.008), a[0], a[1]), (s * (x + w + 0.008), b[0], b[1]), 0.013 * t, 6)
        box(k, STEEL if style == "closed" else m, e, s * (x + w + 0.012), 0.16, 0.74, 0.82, 1.27, side, 0.014)
        k.hose([(q, 0.12, 0.20), (s * (x + w + 0.018), 0.14, 0.45), (s * (x + w + 0.018), 0.52, 0.55), (s * (x + w + 0.010), y1 - 0.06, 0.62)], 0.014)
        # Roof edge rail the hatch hangs from.
        box(k, ROD, s * (x - 0.02), s * (x + 0.03), y1 + w, y1 + w + 0.028, z0 + 0.30, z1)
    box(k, STEEL if style == "closed" else m, -0.27, 0.27, y1 + w - 0.004, y1 + w + 0.022, 0.46, 0.84, "+y", 0.02)
    k.corners("+y", (-0.27, y1 + w, 0.46), (0.27, y1 + w + 0.022, 0.84), 0.045, 0.014, 0.005)
    for i in range(6):
        box(k, JOINT, -0.24, 0.24, y1 + w - 0.004, y1 + w + 0.018, 0.90 + i * 0.066, 0.93 + i * 0.066)
    # Inside: the console over the pilot's shins, side ledges, a roof lamp.
    box(k, JOINT, -0.33, 0.33, 0.30, 0.62, z0, z0 + 0.07)
    for s in (-1, 1):
        box(k, STEEL, s * 0.300, s * x, -0.10, -0.02, z0 + 0.02, 0.62)
        for i in range(4):
            k.rod((MARK, ROD, PANEL, ROD)[i], (s * 0.345, -0.024, 0.24 + i * 0.09), (s * 0.345, -0.008, 0.24 + i * 0.09), 0.014, 6)
    box(k, SCREEN, -0.10, 0.10, y1 - 0.010, y1 + 0.002, 0.60, 0.64)


def screens(k):
    z = CABIN["front"] + 0.07
    box(k, SCREEN, -0.15, 0.15, 0.36, 0.58, z - 0.002, z + 0.010)
    for s in (-1, 1):
        box(k, SCREEN, s * 0.18, s * 0.31, 0.40, 0.56, z - 0.002, z + 0.010)


def hatch(k, t, m):
    c, w = CABIN, WALL
    z0 = c["back"] + 0.006
    x = c["in_x"] + w
    box(k, PANEL if m == STEEL else JOINT, -x, x, c["floor"] - w, c["roof"] + w, z0, z0 + 0.040, "+z", 0.020)
    box(k, m, -x + 0.07, x - 0.07, 0.10, c["roof"] - 0.05, z0 + 0.036, z0 + 0.062, "+z", 0.016)
    k.slats((-0.24, -0.50, z0 + 0.034), (0.24, -0.12, z0 + 0.046), 6, "+z", 0.014)
    for s in (-1, 1):
        k.ram((s * 0.34, 0.02, z0 + 0.062), (s * 0.34, -0.56, z0 + 0.062), 0.020)
        k.rod(ROD, (s * 0.10, -0.03, z0 + 0.064), (s * 0.22, -0.03, z0 + 0.064), 0.012, 6)
        # Runners over the roof rails.
        box(k, m, s * (c["in_x"] - 0.03), s * (c["in_x"] + 0.04), c["roof"] + w + 0.031, c["roof"] + w + 0.052, 0.62, z0 + 0.02)
        box(k, m, s * (c["in_x"] - 0.03), s * (c["in_x"] + 0.04), c["roof"] + w - 0.03, c["roof"] + w + 0.052, z0 + 0.004, z0 + 0.036)


def seat(k, m):
    """Round the pilot, from the hips: pan, back and head rest at the recline of the pose, stick posts under the hands,
    pedals, runners on the floor."""
    a = math.radians(18.0)
    up, back = (0.0, math.cos(a), math.sin(a)), (0.0, -math.sin(a), math.cos(a))
    foot = CABIN["floor"] - HIPS[1]

    def slab(mat, x0, x1, u0, u1, b0, b1):
        """A box in the backrest's plane: u along it, b behind it."""
        c = {}
        for i in range(8):
            X, U, B = (x0, x1)[i & 1], (u0, u1)[i >> 1 & 1], (b0, b1)[i >> 2 & 1]
            c[(i & 1, i >> 1 & 1, i >> 2 & 1)] = (X, up[1] * U + back[1] * B, up[2] * U + back[2] * B)
        for f in (((0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)), ((0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)),
                  ((0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)), ((0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)),
                  ((0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)), ((1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1))):
            k._quad(mat, *(c[q] for q in f))
    slab(SEAT_FABRIC, -0.20, 0.20, -0.10, 0.60, 0.135, 0.165)
    slab(m, -0.22, 0.22, -0.12, 0.62, 0.165, 0.185)
    slab(SEAT_FABRIC, -0.10, 0.10, 0.66, 0.86, 0.125, 0.155)
    slab(m, -0.04, 0.04, 0.60, 0.80, 0.155, 0.180)
    box(k, SEAT_FABRIC, -0.21, 0.21, -0.165, -0.130, -0.36, 0.10)
    box(k, m, -0.22, 0.22, -0.200, -0.165, -0.34, 0.12)
    for s in (-1, 1):
        box(k, JOINT, s * 0.10, s * 0.16, foot + 0.030, -0.20, -0.22, 0.05)  # pedestal
        box(k, ROD, s * 0.09, s * 0.17, foot + 0.004, foot + 0.030, -0.40, 0.28)  # runner
        k.rod(JOINT, (s * 0.30, -0.18, -0.25), (s * 0.27, 0.04, -0.42), 0.018, 6)  # stick post, outboard of the thigh
        k.rod(m, (s * 0.21, -0.182, -0.24), (s * 0.31, -0.182, -0.24), 0.018, 6)
        k.rod(HOSE, (s * 0.27, 0.04, -0.42), (s * 0.235, 0.085, -0.455), 0.022, 8)
    box(k, m, -0.05, 0.05, foot + 0.004, foot + 0.022, -0.62, -0.38)
    box(k, STEEL, -0.24, 0.24, foot + 0.004, foot + 0.020, -0.70, -0.60)  # pedal bar


def hand_made(k, name, mirror_of=None):
    """Triangles of a part of the owner's hand-made body, as metres in its own space."""
    with open(PARTS) as f:
        data = json.load(f)[name]
    for mat, tris in data.items():
        for pts, ns in tris:
            k.tris.setdefault(mat, []).append((tuple(map(tuple, pts)), [tuple(n) for n in ns]))


def extract_hand_made(body_glb: str) -> None:
    """One-off: the owner's shoulder bridges (hinge at the origin) and waist core out of the last hand-made body, fitted to
    the 1.42 m shoulders. Kept in standard_body_parts.json."""
    doc, binary = fx._read(body_glb)
    root = BRIDGE_ROOT
    end_old, end_new = 1.624 - 0.38 * UNIT, 1.42 - BALL_R - 0.005 - root
    out = {}
    for node in doc["nodes"]:
        if node.get("name") not in ("shoulder_bridge_L", "shoulder_bridge_R", "WaistCore"):
            continue
        part = {}
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            pos = fx._accessor(doc, binary, prim["attributes"]["POSITION"])
            nor = fx._accessor(doc, binary, prim["attributes"]["NORMAL"])
            idx = [i[0] for i in fx._accessor(doc, binary, prim["indices"])]
            mat = doc["materials"][prim["material"]]["name"]
            mat = {"StdFrame_Dark": JOINT, "StdFrame_Chrome": ROD, "StdFrame_Brass": BRONZE, "StdFrame_White": PANEL}.get(mat, mat)
            f = (end_new / end_old, 0.85, 0.85) if node["name"] != "WaistCore" else (1.0, 1.0, 1.0)
            for t in range(0, len(idx), 3):
                part.setdefault(mat, []).append(([[round(pos[i][c] * UNIT * f[c], 5) for c in range(3)] for i in idx[t:t + 3]],
                                                 [[round(nor[i][c], 3) for c in range(3)] for i in idx[t:t + 3]]))
        out[node["name"]] = part
    with open(PARTS, "w") as fh:
        json.dump(out, fh, separators=(",", ":"))


BRIDGE_ROOT = 0.44
BALL_R = 0.184 * 0.86 * 2.1  # the Standard shoulder ball, arm_length.ARM_WIDTH


def build(model: str, out_dir: str = OUT) -> str:
    name, t, style, m, mount = BUILDS[model]
    parts = {}
    k = parts["tub_shell"] = Kit()
    spine(k, t, m)
    arms = Kit()
    girdle(k, t, m, mount, arms)
    if mount:
        parts["shoulder_bridge_mounts"] = arms
    rails(k, t, m)
    cabin(k, t, m, style)
    k = parts["CenterHUD"] = Kit()
    screens(k)
    k = parts["hatch_door"] = Kit()
    hatch(k, t, m)
    k = parts["seat_frame"] = Kit()
    seat(k, m)
    k = parts["WaistCore"] = Kit()
    hand_made(k, "WaistCore")
    k.tris.pop(ROD, None)  # its long damper ran back to where the pilot's feet are now
    if mount is None:
        for s in ("L", "R"):
            parts["shoulder_bridge_" + s] = Kit()
            hand_made(parts["shoulder_bridge_" + s], "shoulder_bridge_" + s)
    doc = {"asset": {"version": "2.0", "generator": "tools/frames/torso.py"}, "scene": 0, "scenes": [{"nodes": []}],
           "nodes": [], "meshes": [], "accessors": [], "bufferViews": [], "buffers": [{"byteLength": 0}], "materials": []}
    binary = bytearray()
    index = {}
    for n, (rgb, metal, rough) in {**sd.MATERIALS, **EXTRA}.items():
        index[n] = len(doc["materials"])
        doc["materials"].append({"name": n, "pbrMetallicRoughness": {"baseColorFactor": list(rgb) + [1.0], "metallicFactor": metal, "roughnessFactor": rough}})
    doc["materials"][index[SCREEN]]["emissiveFactor"] = [0.05, 0.55, 0.70]

    def node(n, at=None, kids=None):
        d = {"name": n}
        if at:
            d["translation"] = [c / UNIT for c in at]
        if kids:
            d["children"] = kids
        doc["nodes"].append(d)
        return len(doc["nodes"]) - 1

    def socket(n, at):
        """Sockets are in metres (MechSocketLayout)."""
        return node("Socket_" + n, tuple(c * UNIT for c in at))

    def mesh_node(n, at=None):
        prims, total = [], 0
        for mat, tris in parts[n].tris.items():
            P = [tuple(c / UNIT for c in p) for pts, _ in tris for p in pts]
            N = [tuple(q) for _, ns in tris for q in ns]
            prims.append({"attributes": {"POSITION": fx._add_accessor(doc, binary, P, "VEC3", 5126, 34962), "NORMAL": fx._add_accessor(doc, binary, N, "VEC3", 5126, 34962)},
                          "indices": fx._add_accessor(doc, binary, [(i,) for i in range(len(P))], "SCALAR", 5125, 34963), "material": index[mat]})
            total += len(tris)
        doc["meshes"].append({"name": n, "primitives": prims})
        i = node(n, at)
        doc["nodes"][i]["mesh"] = len(doc["meshes"]) - 1
        counts[n] = total
        return i

    counts = {}
    tub = [mesh_node("tub_shell"), mesh_node("CenterHUD")]
    if mount:
        tub.append(mesh_node("shoulder_bridge_mounts"))
    if mount is None:
        tub += [mesh_node("shoulder_bridge_" + s, (x * BRIDGE_ROOT, SHOULDER[1], 0.0)) for s, x in (("L", -1), ("R", 1))]
    kids = [node("CockpitTub", None, tub), node("SlidingCarriage", None, [mesh_node("hatch_door")]),
            node("CockpitSeat", HIPS, [mesh_node("seat_frame")]), mesh_node("WaistCore")]
    for s, x in (("L", -1), ("R", 1)):
        kids.append(socket("Shoulder_" + s, (x * SHOULDER[0], SHOULDER[1], 0.0)))
    kids += [socket("Neck", NECK), socket("Waist", (0.0, WAIST_Y, 0.0))]
    doc["scenes"][0]["nodes"] = kids
    path = os.path.join(out_dir, name)
    fx._write(path, doc, binary)
    return "%s: %d triangles %s" % (name, sum(counts.values()), counts)


NECK = (0.0, 0.330, -0.16)

if __name__ == "__main__":
    if not os.path.exists(PARTS):
        extract_hand_made(sys.argv[2])
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    for b in BUILDS:
        print(build(b, out))
    print("seat travel %.4f, hatch travel %.4f (container units %.4f, %.4f); hips %s" % (SEAT_TRAVEL, HATCH_TRAVEL, SEAT_TRAVEL / UNIT, HATCH_TRAVEL / UNIT, HIPS))
