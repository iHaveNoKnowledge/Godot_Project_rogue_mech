"""Torso and head of WA-45 Bulwark (assault) and WA-38 Drover (line). Their limbs are in bulwark.py and drover.py.

Numbers are metres in Godot axes from the body joint (+X right, +Y up, -Z front), drawn round the first torso; proportions.py
refits them (ADR 0009). The cockpit tub sets the minimum: x +-0.68, y -0.87..0.97, z -1.35..1.26.
"""
import bmesh
from mathutils import Matrix, Vector

from armor_kit import Part, frame
from proportions import grow_head

FRONT = ((-1, 0, 0), (0, 1, 0))  # right/up of a surface facing -Z
REAR = ((1, 0, 0), (0, 1, 0))


def outer(s):  # right/up of a surface facing outward on side s
    return ((0, 0, -s), (0, 1, 0))


def sensor(shell, heavy, lamp):
    """Sensor block: sits low in the collar, no neck (house rule). The main team lamp (SideLamp) sits on its
    left cheek, facing ahead; its bulb goes into `lamp`."""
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
    shell.box(-0.34, -0.23, 1.15, 1.29, hz - 0.32, hz - 0.14, "dark", 0.01)  # lamp housing, left cheek
    lamp.box(-0.32, -0.25, 1.18, 1.26, hz - 0.34, hz - 0.30, "lens", 0.008)


def head(v):
    """Stand-alone sensor block for the head slot. In the mech it is part of the body (ADR 0001)."""
    p, lamp = Part("HeadShell"), Part("SideLampHead")
    sensor(p, v == "bulwark", lamp)
    for q in (p, lamp):
        bmesh.ops.transform(q.bm, matrix=Matrix.Translation((0, -0.536, 0.16)), verts=q.bm.verts)
    return [p, lamp]


def body(v):
    heavy = v == "bulwark"
    # Fixed shell in four meshes; only "HatchFront" rides the cockpit hatch (PartMeshManager).
    left, right, top_, waist = Part("BodySideL"), Part("BodySideR"), Part("BodyTop"), Part("BodyWaist")

    def walls(poly, x0, x1, **k):
        right.prism(poly, x0, x1, **k)
        left.prism(poly, -x1, -x0, **k)

    # Side walls with a notch under the shoulder axle, then an outer belt plate.
    walls([(-1.22, -0.08), (-0.94, -0.34), (1.06, -0.34), (1.30, -0.10), (1.30, 0.80), (1.12, 1.00),
           (-0.60, 1.00), (-1.22, 0.62)], 0.685, 0.755, c=0.03)
    walls([(-1.12, -0.06), (-0.92, -0.24), (-0.44, -0.24), (-0.54, 0.16), (-0.66, 0.56), (-1.12, 0.50)], 0.74, 0.80, c=0.02)
    walls([(0.54, -0.24), (1.02, -0.24), (1.22, -0.04), (1.22, 0.60), (0.66, 0.60), (0.56, 0.16)], 0.74, 0.80, c=0.02)
    walls([(-0.98, -0.70), (0.98, -0.70), (1.02, -0.40), (-1.04, -0.40)], 0.685, 0.715, mat="paint2", c=0.015)
    walls([(0.90, -0.70), (1.24, -0.70), (1.29, -0.64), (1.29, -0.06), (1.04, -0.32), (0.90, -0.32)], 0.685, 0.735, mat="paint2", c=0.015)  # over the cabin's lower rear corner
    for s, shell in ((1, right), (-1, left)):  # the shoulder block over the front half of the wall is each set's own
        shell.vent(frame((s * 0.80, 0.18, 0.92), *outer(s)), 0.36, 0.50, 5)
    # Roof, with a raised spine, crew handrails and lifting eyes.
    top_.box(-0.74, 0.74, 0.97, 1.07, -0.42, 1.16, c=0.03)
    top_.prism([(-0.34, 1.02), (0.34, 1.02), (0.26, 1.16), (-0.26, 1.16)], 0.10, 1.10, "z", "paint2", 0.025)
    for s in (1, -1):
        top = frame((s * 0.53, 1.07, 0.62), (1, 0, 0), (0, 0, -1))
        top_.slab(top, 0.26, 0.66, 0.025, "paint", cut=0.05)
        top_.bolts(top, [(x, y) for x in (-0.09, 0.09) for y in (-0.28, 0, 0.28)], 0.016)
    top_.vent(frame((0, 1.16, 0.66), (1, 0, 0), (0, 0, -1)), 0.34, 0.56, 6, 0.035, 0.025)

    head_lamp = Part("SideLampHead")  # the main team lamp
    before = [set(top_.bm.verts), set(head_lamp.bm.verts)]
    sensor(top_, heavy, head_lamp)
    grow_head((top_, head_lamp), before, (0, 1.02, -0.55), (1.55, 1.45, 1.6))
    # Collar guards on each side of the sensor.
    for s in (1, -1):
        g = [(-1.00, 0.98), (-0.90, 1.22), (-0.70, 1.40), (0.06, 1.40), (0.22, 1.20), (0.22, 0.98)]
        top_.prism(g, s * 0.40, s * 0.76, "x", "paint", 0.03)
        top_.bolts(frame((s * 0.58, 1.40, -0.3), (1, 0, 0), (0, 0, -1)), [(x, y) for x in (-0.1, 0.1) for y in (-0.2, 0.2)], 0.018)

    # Waist: a thin dark collar under the tub. The pelvis armour belongs to the legs (pelvis()).
    waist.prism([(-0.40, -0.40), (0.40, -0.40), (0.46, -0.30), (0.46, 0.30), (0.40, 0.40), (-0.40, 0.40), (-0.46, 0.30), (-0.46, -0.30)],
                -0.96, -0.70, "y", "dark", 0.03)
    waist.prism([(-0.50, -0.46), (0.50, -0.46), (0.50, 0.46), (-0.50, 0.46)], -0.86, -0.76, "y", "paint2", 0.025)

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
    if heavy:
        rear.text("CAUTION", frame((0, -0.27, 1.802), *REAR), 0.10)
    return [left, right, top_, waist, door, rear, head_lamp]
