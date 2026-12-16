"""Armour recipes: WA-45 Bulwark (assault) and WA-38 Drover (line).

Numbers are metres in Godot axes from each joint pivot (+X right, +Y up, -Z front).
Arms are authored for the right side (+X = outward); Part(side=-1) mirrors them.
Both legs of a mech draw the same model, so the leg is symmetric in X.
The cockpit tub sets the torso's minimum: x +-0.68, y -0.87..0.97, z -1.35..1.26.
"""
import math

import bmesh
from mathutils import Matrix, Vector

from armor_kit import Part, frame

FRONT = ((-1, 0, 0), (0, 1, 0))  # right/up of a surface facing -Z
REAR = ((1, 0, 0), (0, 1, 0))


def rect(w, h):
    return [(-w, -h), (w, -h), (w, h), (-w, h)]


def outer(s):  # right/up of a surface facing outward on side s
    return ((0, 0, -s), (0, 1, 0))


def sensor(shell, heavy):
    """Sensor block: sits low in the collar, no neck (house rule)."""
    hz = -0.46
    shell.prism([(hz - 0.30, 1.04), (hz - 0.34, 1.16), (hz - 0.20, 1.40), (hz + 0.20, 1.42), (hz + 0.42, 1.28), (hz + 0.46, 1.04)],
                -0.25, 0.25, "x", "paint", 0.03)
    if heavy:  # slit visor with a brow plate and one offset main eye
        shell.strip([(hz - 0.36, 1.26), (hz - 0.21, 1.395), (hz + 0.18, 1.415)], 0.045, -0.27, 0.27, "paint2", 0.015)
        shell.box(-0.21, 0.21, 1.15, 1.27, hz - 0.355, hz - 0.2, "dark", 0.01)
        shell.cyl((0.09, 1.21, hz - 0.33), (0.09, 1.21, hz - 0.40), 0.052, n=12, mat="steel")
        shell.cyl((0.09, 1.21, hz - 0.36), (0.09, 1.21, hz - 0.415), 0.038, n=12, mat="lens")
        shell.box(-0.17, -0.03, 1.19, 1.23, hz - 0.37, hz - 0.3, "lens", 0.004)
    else:  # twin stacked optics beside a rangefinder box
        shell.box(-0.22, 0.04, 1.10, 1.34, hz - 0.40, hz - 0.1, "dark", 0.015)
        for y, r in ((1.27, 0.055), (1.16, 0.038)):
            shell.cyl((-0.09, y, hz - 0.38), (-0.09, y, hz - 0.46), r + 0.015, n=12, mat="steel")
            shell.cyl((-0.09, y, hz - 0.40), (-0.09, y, hz - 0.468), r, n=12, mat="lens")
        shell.box(0.06, 0.24, 1.12, 1.32, hz - 0.42, hz - 0.1, "paint2", 0.02)
    for s in (1, -1):
        shell.slab(frame((s * 0.25, 1.22, hz + 0.08), *outer(s)), 0.30, 0.18, 0.035, "paint2", cut=0.04)
    shell.cyl((0.18, 1.38, hz + 0.26), (0.18, 1.86, hz + 0.36), 0.012, 0.006, n=6)
    shell.cyl((0.18, 1.36, hz + 0.26), (0.18, 1.46, hz + 0.28), 0.028, n=8, mat="dark")


def head(v):
    """Stand-alone sensor block for the head slot. In the mech it is part of the body (ADR 0001)."""
    p = Part("HeadShell")
    sensor(p, v == "bulwark")
    bmesh.ops.transform(p.bm, matrix=Matrix.Translation((0, -0.536, 0.16)), verts=p.bm.verts)
    return [p]


def body(v):
    heavy = v == "bulwark"
    # Fixed shell in four meshes; only "HatchFront" rides the cockpit hatch (PartMeshManager).
    left, right, top_, waist = Part("BodySideL"), Part("BodySideR"), Part("BodyTop"), Part("BodyWaist")

    def walls(poly, x0, x1, **k):
        right.prism(poly, x0, x1, **k)
        left.prism(poly, -x1, -x0, **k)

    # Side walls with a notch under the shoulder axle, then an outer belt plate.
    walls([(-1.22, -0.30), (-0.98, -0.72), (1.16, -0.72), (1.30, -0.50), (1.30, 0.80), (1.12, 1.00),
                (-0.60, 1.00), (-1.22, 0.62)], 0.685, 0.765, c=0.03)
    walls([(-1.12, -0.26), (-0.92, -0.62), (-0.34, -0.62), (-0.46, 0.02), (-0.62, 0.56), (-1.12, 0.50)],
               0.74, 0.86, mat="paint", c=0.025)
    walls([(0.46, -0.62), (1.12, -0.62), (1.22, -0.46), (1.22, 0.60), (0.62, 0.60), (0.52, 0.02)],
               0.74, 0.86, c=0.025)
    walls([(-0.36, -0.66), (0.44, -0.66), (0.40, -0.14), (-0.40, -0.14)], 0.74, 0.82, mat="paint2", c=0.02)
    # Shoulder axle collar.
    for s, shell in ((1, right), (-1, left)):
        shell.cyl((s * 0.74, 0.46, 0), (s * 0.86, 0.46, 0), 0.40, 0.36, n=8, mat="paint2", c=0.02)
        shell.cyl((s * 0.84, 0.46, 0), (s * 0.90, 0.46, 0), 0.31, n=16, mat="dark", c=0.01)
        f = frame((s * 0.86, -0.02, 0.92), *outer(s))
        shell.vent(f, 0.36, 0.56, 6)
        f = frame((s * 0.86, 0.18, -0.88), *outer(s))
        shell.slab(f, 0.36, 0.34, 0.03, "paint", cut=0.06)
        shell.bolts(f, [(x, y) for x in (-0.14, 0.14) for y in (-0.13, 0.13)], 0.018)
        shell.handle(frame((s * 0.82, -0.40, 0.02), *outer(s)), 0.34, 0.06, 0.014)
    # Roof, with a raised spine, crew handrails and lifting eyes.
    top_.box(-0.74, 0.74, 0.97, 1.07, -0.42, 1.16, c=0.03)
    top_.prism([(-0.34, 1.02), (0.34, 1.02), (0.26, 1.16), (-0.26, 1.16)], 0.10, 1.10, "z", "paint2", 0.025)
    for s in (1, -1):
        top = frame((s * 0.53, 1.07, 0.62), (1, 0, 0), (0, 0, -1))
        top_.slab(top, 0.26, 0.66, 0.025, "paint", cut=0.05)
        top_.bolts(top, [(x, y) for x in (-0.09, 0.09) for y in (-0.28, 0, 0.28)], 0.016)
    top_.vent(frame((0, 1.16, 0.66), (1, 0, 0), (0, 0, -1)), 0.34, 0.56, 6, 0.035, 0.025)

    sensor(top_, heavy)
    # Collar guards on each side of the sensor.
    for s in (1, -1):
        g = [(-0.94, 0.98), (-0.80, 1.16), (-0.62, 1.30), (0.02, 1.30), (0.16, 1.04), (0.16, 0.98)]
        top_.prism(g, s * 0.36, s * 0.70, "x", "paint", 0.03)
        top_.bolts(frame((s * 0.53, 1.30, -0.3), (1, 0, 0), (0, 0, -1)), [(x, y) for x in (-0.1, 0.1) for y in (-0.2, 0.2)], 0.018)

    # Waist: belt, centre plates and hip guards (short, so the thighs can swing).
    waist.prism([(-0.62, -0.92), (0.62, -0.92), (0.72, -0.66), (-0.72, -0.66)], -0.86, 0.92, "z", "paint2", 0.03)
    waist.strip([(-0.86, -1.26), (-1.00, -1.02), (-1.00, -0.68)], 0.08, -0.24, 0.24, "paint", 0.02)
    waist.strip([(1.02, -0.68), (1.02, -1.02), (0.88, -1.26)], 0.08, -0.24, 0.24, "paint", 0.02)
    for s in (1, -1):
        waist.prism([(-0.38, -0.62), (-0.44, -0.80), (-0.34, -1.16), (0.34, -1.16), (0.44, -0.80), (0.38, -0.62)],
                    s * 1.08, s * 1.16, "x", "paint", 0.025)
        waist.box(s * 0.80 if s > 0 else -1.12, 1.12 if s > 0 else -0.80, -0.66, -0.56, -0.30, 0.30, "paint2", 0.02)
        waist.bolts(frame((s * 1.16, -0.88, 0), *outer(s)), [(-0.26, 0), (0.26, 0), (-0.2, 0.16), (0.2, 0.16)], 0.02)
        # Front/rear skirts flank the centre plate.
        waist.strip([(-0.92, -1.06), (-0.95, -0.68)], 0.06, *sorted((s * 0.28, s * 0.66)), mat="paint2", c=0.02)
        waist.strip([(0.97, -0.68), (0.94, -1.06)], 0.06, *sorted((s * 0.28, s * 0.66)), mat="paint2", c=0.02)

    # Front cockpit door: its own object, so the hatch carriage can take it.
    door = Part("HatchFront")
    if heavy:  # wedge nose: long glacis, short vertical face, deep undercut
        nose = [(-0.96, -0.74), (-1.30, -0.50), (-1.66, -0.02), (-1.66, 0.30), (-1.12, 0.94), (-0.46, 0.99)]
        door.strip(nose, -0.09, -0.66, 0.66, "paint", 0.025)
        cheek = [(-1.25, -0.52), (-1.30, -0.48), (-1.63, -0.02), (-1.63, 0.29), (-1.25, 0.76)]
        door.both(cheek, 0.655, 0.735, mat="paint", c=0.02)
        n = Vector((0, 0.54, -0.64)).normalized()
        up = Vector((0, 0.64, 0.54))
        gl = frame((0, 0.62, -1.39), (-1, 0, 0), up)
        door.slab(gl, 0.84, 0.50, 0.07, "paint", cut=0.10, c=0.02)
        door.bolts(frame(Vector((0, 0.62, -1.39)) + n * 0.07, (-1, 0, 0), up),
                   [(x, y) for x in (-0.36, 0.36) for y in (-0.12, 0.12)], 0.022)
        door.slab(frame(Vector((0.24, 0.62, -1.39)) + n * 0.07, (-1, 0, 0), up), 0.16, 0.30, 0.02, "paint2", cut=0.03)
        door.box(-0.40, 0.40, 0.03, 0.25, -1.74, -1.64, "paint2", 0.02)
        door.box(-0.34, 0.34, 0.10, 0.18, -1.752, -1.70, "dark", 0.004)
        for x in (-0.26, 0.26):
            door.cyl((x, 0.14, -1.74), (x, 0.14, -1.77), 0.034, n=10, mat="lens")
        for s in (1, -1):
            door.box(*sorted((s * 0.46, s * 0.62)), -0.02, 0.28, -1.78, -1.64, "paint", 0.025)
        und = Vector((0, 0.36, 0.48)).normalized()
        door.vent(frame((0, -0.26, -1.50), (-1, 0, 0), (0, 0.48, -0.36)), 0.70, 0.30, 4, 0.05)
    else:  # upright stepped face with a big radiator grille
        nose = [(-0.94, -0.74), (-1.34, -0.60), (-1.46, -0.34), (-1.50, 0.46), (-1.30, 0.84), (-0.46, 0.99)]
        door.strip(nose, -0.09, -0.66, 0.66, "paint", 0.025)
        door.both([(-1.25, -0.62), (-1.33, -0.57), (-1.44, -0.33), (-1.47, 0.45), (-1.29, 0.82), (-1.25, 0.84)],
                  0.655, 0.735, mat="paint", c=0.02)
        for s in (1, -1):
            door.box(*sorted((s * 0.36, s * 0.66)), -0.30, 0.42, -1.62, -1.44, "paint", 0.04)
            fr = frame((s * 0.51, 0.16, -1.62), *FRONT)
            door.slab(fr, 0.20, 0.36, 0.02, "paint2", cut=0.04)
            door.bolts(fr, [(x, y) for x in (-0.07, 0.07) for y in (-0.14, 0.14)], 0.014)
        door.vent(frame((0, 0.06, -1.495), *FRONT), 0.56, 0.52, 7, 0.06)
        door.box(-0.33, 0.33, 0.40, 0.52, -1.58, -1.42, "paint2", 0.02)
        door.slab(frame((0, 0.93, -0.90), (-1, 0, 0), (0, 0.15, 0.84)), 0.80, 0.50, 0.05, "paint", cut=0.08)
        door.box(-0.30, 0.30, -0.58, -0.44, -1.50, -1.34, "paint2", 0.02)
        door.text("38", frame((-0.51, -0.14, -1.625), *FRONT), 0.20)
    for s in (1, -1):  # tow hooks
        door.box(*sorted((s * 0.46, s * 0.54)), -0.62, -0.46, -1.46, -1.22, "steel", 0.015)

    # Engine deck / rear door.
    rear = Part("HatchRear")
    if heavy:
        rear.prism([(1.28, -0.62), (1.62, -0.46), (1.74, -0.10), (1.74, 0.66), (1.54, 0.94), (1.28, 0.98)], -0.60, 0.60, "x", "paint", 0.04)
        for s in (1, -1):
            rear.vent(frame((s * 0.30, 0.30, 1.74), *REAR), 0.36, 0.56, 7, 0.05)
            rear.cyl((s * 0.46, 0.72, 1.62), (s * 0.46, 1.24, 1.74), 0.085, n=10, mat="steel", c=0.01)
            rear.cyl((s * 0.46, 1.16, 1.722), (s * 0.46, 1.26, 1.745), 0.10, n=10, mat="dark")
            rear.box(*sorted((s * 0.60, s * 0.72)), -0.30, 0.60, 1.32, 1.62, "paint2", 0.03)
        rear.box(-0.42, 0.42, -0.40, -0.14, 1.66, 1.80, "paint2", 0.025)
    else:
        rear.prism([(1.28, -0.58), (1.52, -0.48), (1.58, 0.70), (1.44, 0.94), (1.28, 0.98)], -0.62, 0.62, "x", "paint", 0.04)
        rear.vent(frame((0, 0.44, 1.572), (1, 0, 0), (0, 1, 0.05)), 0.80, 0.36, 5, 0.05)
        for s in (1, -1):
            rear.box(*sorted((s * 0.10, s * 0.54)), -0.40, 0.10, 1.48, 1.74, "paint2", 0.035)
            rear.handle(frame((s * 0.32, -0.02, 1.74), *REAR), 0.2, 0.05)
            rear.cyl((s * 0.58, -0.10, 1.56), (s * 0.58, -0.10, 1.80), 0.07, n=10, mat="dark", c=0.01)
    rear.text("CAUTION", frame((0, -0.27 if heavy else -0.16, 1.802 if heavy else 1.585), *REAR), 0.10)
    return [left, right, top_, waist, door, rear]


def arm(v, side):
    heavy = v == "bulwark"
    up = Part("pauldron_shell", side)  # the name stops PartMeshManager adding its stand-in box
    S = 1  # authored side; Part mirrors
    if heavy:  # tall slab pod that rises past the sensor block
        pod = [(-0.20, 0.10), (-0.20, 0.64), (-0.02, 0.84), (0.54, 0.84), (0.77, 0.63), (0.80, 0.04), (0.70, -0.06), (0.00, -0.06)]
        up.prism(pod, -0.62, 0.62, "z", "paint", 0.04)
        for z, d in ((-0.62, -1), (0.62, 1)):  # stepped face plates
            face = [(-0.12, 0.14), (-0.12, 0.60), (0.03, 0.76), (0.50, 0.76), (0.68, 0.59), (0.71, 0.05), (0.06, 0.05)]
            up.prism(face, z - d * 0.02, z + d * 0.09, "z", "paint", 0.025)
            f = frame((0.28, 0.41, z + d * 0.09), (d, 0, 0), (0, 1, 0))
            up.slab(f, 0.34, 0.30, 0.03, "paint2", cut=0.05)
            up.bolts(f, [(x, y) for x in (-0.13, 0.13) for y in (-0.11, 0.11)], 0.018)
        # Outer side: plate with number, hanging skirt below.
        side_r, side_u = (0, 0, -1), (-0.04, 0.60, 0)
        up.slab(frame((0.784, 0.30, 0), side_r, side_u), 0.92, 0.42, 0.06, "paint", cut=0.09, c=0.02)
        up.prism([(-0.50, -0.52), (-0.36, -0.64), (0.36, -0.64), (0.50, -0.52), (0.54, -0.02), (-0.54, -0.02)], 0.64, 0.76, "x", "paint", 0.03)
        up.prism([(-0.36, -0.46), (-0.28, -0.54), (0.28, -0.54), (0.36, -0.46), (0.38, -0.14), (-0.38, -0.14)], 0.74, 0.80, "x", "paint2", 0.02)
        up.bolts(frame((0.80, -0.34, 0), side_r, (0, 1, 0)), [(-0.26, 0.12), (0.26, 0.12), (-0.26, -0.1), (0.26, -0.1)], 0.02)
        for z in (-0.40, 0.40):  # lifting eyes
            up.handle(frame((0.22, 0.84, z), (1, 0, 0), (0, 0, -1)), 0.16, 0.06, 0.016)
        up.slab(frame((0.24, 0.84, 0), (1, 0, 0), (0, 0, -1)), 0.40, 0.50, 0.03, "paint2", cut=0.05)
        num = frame((side * 0.848, 0.30, 0), *((0, 0, -side), (-side * 0.04, 0.6, 0)))
        up.text("45", num, 0.36)
    else:  # sloped shield on a stand-off bracket, with smoke dischargers
        pod = [(-0.20, 0.14), (-0.20, 0.52), (-0.06, 0.66), (0.40, 0.62), (0.56, 0.40), (0.56, -0.02), (0.12, -0.02)]
        up.prism(pod, -0.44, 0.44, "z", "paint2", 0.035)
        sh = [(0.46, -0.58), (0.74, -0.40), (0.82, 0.10), (0.62, 0.66), (0.30, 0.84), (0.26, 0.76), (0.54, 0.60), (0.72, 0.10), (0.64, -0.34), (0.42, -0.50)]
        up.prism(sh, -0.58, 0.58, "z", "paint", 0.025)
        f = frame((0.782, -0.02, 0), (0, 0, -1), (0.08, 0.50, 0))
        up.slab(f, 0.70, 0.34, 0.035, "paint", cut=0.06)
        up.bolts(f, [(x, y) for x in (-0.42, 0.42) for y in (-0.10, 0.16)], 0.022)
        f = frame((0.725, 0.38, 0), (0, 0, -1), (-0.20, 0.56, 0))
        up.slab(f, 0.50, 0.30, 0.03, "paint2", cut=0.05)
        up.box(0.02, 0.40, 0.60, 0.72, -0.40, -0.10, "paint2", 0.02)
        for i in range(3):
            x = 0.08 + i * 0.13
            up.cyl((x, 0.68, -0.28), (x, 0.86, -0.50), 0.052, n=10, mat="dark", c=0.006)
        num = frame((side * 0.758, 0.39, 0), *((0, 0, -side), (-side * 0.20, 0.56, 0)))
        up.text("38", num, 0.24)
    # Upper-arm sleeve.
    up.prism([(-0.30, -0.34), (0.30, -0.34), (0.36, -0.24), (0.36, 0.24), (0.30, 0.34), (-0.30, 0.34), (-0.34, 0.24), (-0.34, -0.24)],
             -0.46, 0.02, "y", "paint2", 0.02)
    up.box(0.30, 0.40, -0.44, -0.10, -0.20, 0.20, "paint", 0.02)

    lo = Part("ForearmShell", side)
    # Elbow guard rides behind the joint.
    lo.prism([(0.30, -0.20), (0.46, -0.16), (0.52, 0.10), (0.44, 0.30), (0.34, 0.28), (0.36, 0.06)], -0.24, 0.24, "x", "paint", 0.025)
    if heavy:
        blk = [(-0.50, -0.58), (-0.40, -0.70), (0.36, -0.70), (0.50, -0.56), (0.52, -0.06), (0.36, 0.06), (-0.34, 0.06), (-0.50, -0.10)]
        lo.prism(blk, -0.36, 0.42, "x", "paint", 0.035)
        lo.prism([(-0.40, -0.52), (-0.32, -0.60), (0.30, -0.60), (0.40, -0.50), (0.42, -0.12), (0.30, -0.02), (-0.28, -0.02), (-0.40, -0.12)],
                 0.40, 0.52, "x", "paint", 0.025)
        f = frame((0.52, -0.31, 0), (0, 0, -1), (0, 1, 0))
        lo.slab(f, 0.44, 0.30, 0.03, "paint2", cut=0.05)
        lo.bolts(f, [(x, y) for x in (-0.31, 0.31) for y in (-0.18, 0.18)], 0.02)
        lo.box(-0.24, 0.30, -0.56, -0.10, -0.60, -0.46, "paint2", 0.03)
        lo.vent(frame((0.03, -0.33, 0.515), *REAR), 0.40, 0.26, 4, 0.04)
        lo.box(-0.24, 0.30, -0.54, -0.22, -0.64, -0.56, "paint", 0.02)
    else:
        blk = [(-0.42, -0.60), (-0.34, -0.68), (0.34, -0.68), (0.46, -0.46), (0.44, -0.04), (0.32, 0.04), (-0.32, 0.04), (-0.44, -0.12)]
        lo.prism(blk, -0.33, 0.36, "x", "paint", 0.03)
        lo.prism([(-0.56, -0.74), (0.20, -0.74), (0.46, -0.40), (0.40, 0.14), (-0.10, 0.14), (-0.56, -0.16)], 0.36, 0.45, "x", "paint", 0.025)
        f = frame((0.45, -0.30, 0.02), (0, 0, -1), (0, 1, 0))
        lo.slab(f, 0.50, 0.22, 0.03, "ochre", cut=0.04)
        lo.bolts(f, [(x, y) for x in (-0.33, 0.33) for y in (-0.17, 0.17)], 0.02)
        lo.box(-0.22, 0.24, -0.50, -0.10, -0.50, -0.38, "paint2", 0.025)
    lo.box(-0.40, -0.32, -0.50, -0.10, -0.26, 0.26, "paint2", 0.02)  # inner plate
    lo.prism([(-0.26, -0.26), (0.26, -0.26), (0.26, 0.26), (-0.26, 0.26)], -0.78, -0.66, "y", "dark", 0.03)  # wrist cuff
    return [up, lo]


def leg(v):
    heavy = v == "bulwark"
    th = Part("ThighShell")
    prof = [(-0.40, -0.30), (-0.52, -0.46), (-0.50, -0.94), (-0.36, -1.06), (0.28, -1.06), (0.40, -0.90), (0.42, -0.46), (0.32, -0.30)]
    th.prism(prof, -0.43, 0.43, "x", "paint", 0.035)
    th.prism([(-0.28, -0.40), (0.28, -0.40), (0.32, -0.50), (0.26, -0.92), (-0.26, -0.92), (-0.32, -0.50)], -0.60, -0.49, "z", "paint", 0.025)
    th.vent(frame((0, -0.68, 0.415), *REAR), 0.40, 0.30, 4, 0.03)
    for s in (1, -1):
        th.prism([(-0.36, -0.44), (-0.40, -0.56), (-0.36, -0.88), (0.22, -0.88), (0.30, -0.76), (0.30, -0.44)], s * 0.42, s * 0.49, "x", "paint2", 0.02)
        th.bolts(frame((s * 0.49, -0.66, -0.03), *outer(s)), [(x, y) for x in (-0.24, 0.26) for y in (-0.15, 0.15)], 0.02)
        th.piston((s * 0.24, -0.96, 0.34), (s * 0.24, -1.26, 0.22), 0.05)
    fr = frame((0, -0.62, -0.60), *FRONT)
    th.slab(fr, 0.34, 0.20, 0.025, "paint2", cut=0.04)

    sh = Part("ShinShell")
    # Knee cap, then the shin block: the leg's largest mass.
    sh.prism([(-0.36, 0.30), (-0.50, 0.36), (-0.66, 0.22), (-0.70, -0.06), (-0.56, -0.26), (-0.36, -0.22)], -0.30, 0.30, "x", "paint", 0.035)
    sh.slab(frame((0, 0.08, -0.685), (-1, 0, 0), (0, 0.28, 0.04)), 0.34, 0.22, 0.04, "paint2", cut=0.05)
    for s in (1, -1):
        sh.cyl((s * 0.28, 0, -0.02), (s * 0.42, 0, -0.02), 0.25, 0.22, n=8, mat="paint2", c=0.02)
        sh.cyl((s * 0.40, 0, -0.02), (s * 0.45, 0, -0.02), 0.12, n=12, mat="steel", c=0.01)
    if heavy:
        prof = [(-0.46, -0.20), (-0.64, -0.40), (-0.70, -0.96), (-0.58, -1.12), (0.40, -1.12), (0.60, -0.92), (0.62, -0.46), (0.40, -0.18)]
        sh.prism(prof, -0.44, 0.44, "x", "paint", 0.04)
        sh.prism([(-0.30, -0.32), (0.30, -0.32), (0.38, -0.46), (0.38, -0.96), (0.28, -1.06), (-0.28, -1.06), (-0.38, -0.96), (-0.38, -0.46)],
                 -0.80, -0.62, "z", "paint", 0.03)
        fr = frame((0, -0.70, -0.80), *FRONT)
        sh.slab(fr, 0.44, 0.34, 0.035, "paint2", cut=0.06)
        sh.bolts(fr, [(x, y) for x in (-0.29, 0.29) for y in (-0.24, 0.24)], 0.02)
        for s in (1, -1):
            sh.prism([(-0.54, -0.40), (-0.60, -0.94), (-0.50, -1.04), (0.30, -1.04), (0.50, -0.86), (0.52, -0.50), (0.34, -0.32), (-0.44, -0.32)],
                     s * 0.42, s * 0.54, "x", "paint", 0.03)
            f = frame((s * 0.54, -0.66, 0.0), *outer(s))
            sh.slab(f, 0.56, 0.30, 0.03, "paint2", cut=0.06)
            sh.bolts(f, [(x, y) for x in (-0.36, 0.36) for y in (-0.20, 0.20)], 0.02)
            sh.text("45", frame((s * 0.572, -0.66, 0.0), *outer(s)), 0.24)
            sh.cyl((s * 0.22, -1.02, 0.50), (s * 0.22, -1.20, 0.62), 0.13, 0.15, n=10, mat="dark", c=0.01)
        sh.vent(frame((0, -0.62, 0.612), *REAR), 0.56, 0.40, 5, 0.05)
    else:
        prof = [(-0.42, -0.20), (-0.56, -0.40), (-0.58, -0.94), (-0.46, -1.12), (0.30, -1.12), (0.44, -0.84), (0.60, -0.46), (0.38, -0.14)]
        sh.prism(prof, -0.38, 0.38, "x", "paint", 0.035)
        sh.prism([(-0.22, -0.30), (0.22, -0.30), (0.34, -0.60), (0.40, -1.10), (0.16, -1.20), (-0.16, -1.20), (-0.40, -1.10), (-0.34, -0.60)],
                 -0.68, -0.55, "z", "paint", 0.03)
        fr = frame((0, -0.56, -0.68), *FRONT)
        sh.slab(fr, 0.26, 0.34, 0.03, "ochre", cut=0.05)
        for s in (1, -1):
            sh.prism([(-0.34, -0.30), (-0.48, -0.86), (0.16, -1.02), (0.62, -0.60), (0.56, -0.28)], s * 0.37, s * 0.47, "x", "paint", 0.025)
            f = frame((s * 0.47, -0.56, 0.06), *outer(s))
            sh.slab(f, 0.40, 0.22, 0.025, "paint2", cut=0.04)
            sh.bolts(f, [(x, y) for x in (-0.26, 0.26) for y in (-0.13, 0.13)], 0.018)
            sh.piston((s * 0.18, -0.70, 0.54), (s * 0.18, -1.18, 0.34), 0.055)
        sh.vent(frame((0, -0.42, 0.585), (1, 0, 0), (0, 1, 0.1)), 0.46, 0.22, 3, 0.04)

    ft = Part("FootShell")
    # Instep wedge over the ankle, three splayed claws, heel claw. Sole on the frame's sole line.
    ft.prism([(-0.44, -0.18), (-0.52, -0.06), (-0.30, 0.16), (-0.10, 0.20), (0.22, 0.10), (0.36, -0.10), (0.34, -0.20)], -0.36, 0.36, "x", "paint", 0.03)
    ft.box(-0.22, 0.22, 0.02, 0.10, -0.52, -0.30, "paint2", 0.02, m=frame((0, 0.02, 0.04)))
    toe = [(-0.30, -0.25), (-0.30, 0.04), (-0.62, 0.02), (-1.00, -0.10), (-1.12, -0.25)]
    cap = [(-0.36, 0.00), (-0.36, 0.10), (-0.60, 0.08), (-0.84, -0.01), (-0.84, -0.10), (-0.6, -0.04)]
    for a, w in ((0, 0.125), (27, 0.115), (-27, 0.115)):
        m = Matrix.Translation((0, 0, 0.02)) @ Matrix.Rotation(math.radians(a), 4, "Y")
        ft.prism(toe, -w, w, "x", "steel", 0.02, m=m)
        ft.prism(cap, -w - 0.025, w + 0.025, "x", "paint", 0.02, m=m)
    ft.prism([(0.24, -0.25), (0.24, 0.00), (0.50, -0.02), (0.78, -0.25)], -0.15, 0.15, "x", "steel", 0.02)
    ft.prism([(0.28, -0.04), (0.28, 0.08), (0.48, 0.05), (0.62, -0.06), (0.60, -0.12)], -0.18, 0.18, "x", "paint", 0.02)
    for s in (1, -1):
        ft.box(*sorted((s * 0.34, s * 0.42)), -0.20, 0.06, -0.26, 0.24, "paint2", 0.02)
    return [th, sh, ft]
