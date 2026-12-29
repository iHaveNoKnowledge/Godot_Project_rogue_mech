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
from proportions import grow_head

FRONT = ((-1, 0, 0), (0, 1, 0))  # right/up of a surface facing -Z
REAR = ((1, 0, 0), (0, 1, 0))


def rect(w, h):
    return [(-w, -h), (w, -h), (w, h), (-w, h)]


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
    # Shoulder axle collar.
    for s, shell in ((1, right), (-1, left)):
        shell.cyl((s * 0.74, 0.46, 0), (s * 0.84, 0.46, 0), 0.36, 0.32, n=8, mat="paint2", c=0.02)
        shell.cyl((s * 0.82, 0.46, 0), (s * 0.94, 0.46, 0), 0.24, n=16, mat="dark", c=0.01)
        f = frame((s * 0.80, 0.18, 0.92), *outer(s))
        shell.vent(f, 0.36, 0.50, 5)
        f = frame((s * 0.80, 0.18, -0.88), *outer(s))
        shell.slab(f, 0.36, 0.34, 0.03, "paint", cut=0.06)
        shell.bolts(f, [(x, y) for x in (-0.14, 0.14) for y in (-0.13, 0.13)], 0.018)
        shell.handle(frame((s * 0.715, -0.55, 0.02), *outer(s)), 0.34, 0.06, 0.014)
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
    if heavy:
        rear.text("CAUTION", frame((0, -0.27, 1.802), *REAR), 0.10)
    return [left, right, top_, waist, door, rear, head_lamp]


def arm(v, side):
    """Limb rule: the pod reaches OUT, the arm under it stays slim, so daylight shows between the
    arm and the torso (torso side x 0.80, shoulder joint x 1.40)."""
    heavy = v == "bulwark"
    pod = Part("pauldron_shell", side)  # own mesh: the game keeps it level (FloatingPauldron)
    side_r = (0, 0, -1)
    if heavy:  # long slab pod on an arm-width bracket, rising past the sensor block
        prof = [(-0.30, 0.10), (-0.36, 0.66), (-0.26, 0.80), (0.72, 0.86), (0.90, 0.72), (0.96, 0.18), (0.86, 0.06), (0.02, 0.02)]
        pod.prism(prof, -0.56, 0.56, "z", "paint", 0.035)
        for z, d in ((-0.56, -1), (0.56, 1)):  # stepped face plates
            face = [(-0.21, 0.16), (-0.26, 0.62), (-0.19, 0.71), (0.67, 0.77), (0.80, 0.67), (0.86, 0.22), (0.80, 0.14), (0.04, 0.10)]
            pod.prism(face, z - d * 0.02, z + d * 0.08, "z", "paint", 0.022)
            f = frame((0.30, 0.44, z + d * 0.08), (d, 0, 0), (0, 1, 0))
            pod.slab(f, 0.50, 0.26, 0.03, "paint2", cut=0.05)
            pod.bolts(f, [(x, y) for x in (-0.20, 0.20) for y in (-0.09, 0.09)], 0.018)
        # Upper deck plate, stepped like the collar blocks.
        pod.prism([(-0.18, 0.78), (-0.12, 0.92), (0.46, 0.96), (0.56, 0.83)], -0.42, 0.42, "z", "paint", 0.025)
        for z in (-0.26, 0.26):
            pod.handle(frame((0.14, 0.955, z), (1, 0, 0), (0, 0, -1)), 0.16, 0.05, 0.015)
        # Outer skirt: short, so the upper arm shows below the pod.
        pod.prism([(-0.40, -0.16), (-0.28, -0.28), (0.28, -0.28), (0.40, -0.16), (0.46, 0.20), (-0.46, 0.20)], 0.80, 0.90, "x", "paint", 0.025)
        up_v = (-0.12, 0.44, 0)
        pod.slab(frame((0.905, 0.44, 0), side_r, up_v), 0.80, 0.36, 0.05, "paint", cut=0.07, c=0.02)
        pod.text("45", frame((side * 0.957, 0.455, 0), (0, 0, -side), (-side * 0.12, 0.44, 0)), 0.32)
    else:  # layered shield plate standing off a slim bracket, smoke dischargers on top
        pod.prism([(-0.24, 0.16), (-0.26, 0.46), (-0.12, 0.58), (0.44, 0.58), (0.56, 0.40), (0.50, 0.12), (0.08, 0.10)],
                  -0.38, 0.38, "z", "paint2", 0.03)
        sh = [(0.60, -0.42), (0.86, -0.26), (0.96, 0.16), (0.80, 0.64), (0.46, 0.86), (0.40, 0.78), (0.70, 0.58), (0.86, 0.16), (0.77, -0.20), (0.56, -0.34)]
        pod.prism(sh, -0.56, 0.56, "z", "paint", 0.025)
        f = frame((0.915, -0.04, 0), side_r, (0.10, 0.42, 0))
        pod.slab(f, 0.70, 0.28, 0.035, "paint", cut=0.06)
        pod.bolts(f, [(x, y) for x in (-0.43, 0.43) for y in (-0.10, 0.12)], 0.022)
        pod.slab(frame((0.885, 0.40, 0), side_r, (-0.16, 0.48, 0)), 0.50, 0.28, 0.03, "paint2", cut=0.05)
        pod.text("38", frame((side * 0.919, 0.41, 0), (0, 0, -side), (-side * 0.16, 0.48, 0)), 0.22)
        pod.box(-0.02, 0.40, 0.56, 0.66, -0.34, -0.06, "paint2", 0.02)
        for i in range(3):
            x = 0.05 + i * 0.13
            pod.cyl((x, 0.62, -0.24), (x, 0.80, -0.46), 0.050, n=10, mat="dark", c=0.006)

    up = Part("UpperArmShell", side)
    up.prism([(-0.22, -0.29), (0.22, -0.29), (0.28, -0.22), (0.28, 0.31), (0.22, 0.38), (-0.22, 0.38), (-0.28, 0.31), (-0.28, -0.22)],
             -0.46, -0.14, "y", "paint2", 0.02)
    up.box(0.26, 0.32, -0.42, -0.18, -0.16, 0.16, "paint", 0.018)

    lo = Part("ForearmShell", side)
    lo.prism([(0.28, -0.18), (0.42, -0.14), (0.48, 0.10), (0.40, 0.28), (0.31, 0.26), (0.33, 0.06)], -0.19, 0.19, "x", "paint", 0.022)  # elbow guard
    if heavy:  # rectangular block, longer fore-aft than wide
        lo.prism([(-0.46, -0.58), (-0.36, -0.70), (0.34, -0.70), (0.46, -0.56), (0.48, -0.10), (0.34, 0.00), (-0.32, 0.00), (-0.46, -0.12)],
                 -0.29, 0.31, "x", "paint", 0.03)
        lo.prism([(-0.36, -0.52), (-0.28, -0.60), (0.28, -0.60), (0.36, -0.50), (0.38, -0.14), (0.28, -0.06), (-0.26, -0.06), (-0.36, -0.14)],
                 0.29, 0.40, "x", "paint", 0.022)
        f = frame((0.40, -0.32, 0), side_r, (0, 1, 0))
        lo.slab(f, 0.40, 0.26, 0.025, "paint2", cut=0.05)
        lo.bolts(f, [(x, y) for x in (-0.27, 0.27) for y in (-0.16, 0.16)], 0.018)
        lo.box(-0.17, 0.22, -0.54, -0.14, -0.55, -0.42, "paint2", 0.025)
        lo.vent(frame((0.03, -0.35, 0.475), *REAR), 0.30, 0.24, 4, 0.035)
    else:  # slim arm behind a tall outer guard
        lo.prism([(-0.40, -0.60), (-0.32, -0.68), (0.32, -0.68), (0.42, -0.46), (0.40, -0.08), (0.30, 0.00), (-0.30, 0.00), (-0.42, -0.14)],
                 -0.29, 0.29, "x", "paint", 0.028)
        lo.prism([(-0.54, -0.76), (0.18, -0.76), (0.44, -0.42), (0.38, 0.12), (-0.10, 0.12), (-0.54, -0.18)], 0.28, 0.36, "x", "paint", 0.022)
        f = frame((0.36, -0.31, 0.02), side_r, (0, 1, 0))
        lo.slab(f, 0.46, 0.20, 0.025, "ochre", cut=0.04)
        lo.bolts(f, [(x, y) for x in (-0.30, 0.30) for y in (-0.16, 0.16)], 0.018)
        lo.box(-0.15, 0.18, -0.50, -0.14, -0.47, -0.36, "paint2", 0.022)
    lo.prism([(-0.30, -0.30), (0.30, -0.30), (0.30, 0.30), (-0.30, 0.30)], -0.78, -0.66, "y", "dark", 0.025)  # wrist cuff
    return [pod, up, lo]


def leg(v):
    """Limb rule: slim thigh, wasp knee, then a shin that swells and pinches at the ankle over long
    claws. Nothing is wider than 0.44 from the leg's own axis (hip joint x 0.80)."""
    heavy = v == "bulwark"
    th = Part("ThighShell")
    th.prism([(-0.34, -0.22), (-0.44, -0.40), (-0.42, -0.88), (-0.30, -1.12), (0.38, -1.12), (0.44, -0.90), (0.44, -0.42), (0.34, -0.22)],
             -0.335, 0.335, "x", "paint", 0.03)
    th.prism([(-0.19, -0.30), (0.19, -0.30), (0.23, -0.42), (0.19, -0.90), (-0.19, -0.90), (-0.23, -0.42)], -0.52, -0.41, "z", "paint", 0.022)
    th.slab(frame((0, -0.58, -0.52), *FRONT), 0.24, 0.24, 0.025, "paint2", cut=0.04)
    th.vent(frame((0, -0.66, 0.435), *REAR), 0.34, 0.34, 5, 0.03)
    for s in (1, -1):
        th.prism([(-0.28, -0.34), (-0.34, -0.48), (-0.28, -0.90), (0.24, -0.90), (0.34, -0.74), (0.32, -0.34)], s * 0.325, s * 0.39, "x", "paint2", 0.018)
        th.bolts(frame((s * 0.39, -0.58, -0.03), *outer(s)), [(x, y) for x in (-0.18, 0.20) for y in (-0.16, 0.16)], 0.018)
        th.piston((s * 0.15, -1.00, 0.42), (s * 0.15, -1.32, 0.34), 0.045)

    sh = Part("ShinShell")
    sh.prism([(-0.30, 0.26), (-0.44, 0.32), (-0.58, 0.18), (-0.62, -0.06), (-0.48, -0.22), (-0.30, -0.18)], -0.22, 0.22, "x", "paint", 0.03)
    sh.slab(frame((0, 0.07, -0.606), (-1, 0, 0), (0, 0.24, 0.04)), 0.24, 0.18, 0.035, "paint2", cut=0.04)
    for s in (1, -1):
        sh.cyl((s * 0.22, 0, -0.02), (s * 0.32, 0, -0.02), 0.21, 0.18, n=8, mat="paint2", c=0.018)
        sh.cyl((s * 0.31, 0, -0.02), (s * 0.35, 0, -0.02), 0.10, n=12, mat="steel", c=0.01)
    if heavy:
        prof = [(-0.40, -0.20), (-0.58, -0.40), (-0.62, -0.72), (-0.44, -1.10), (0.34, -1.10), (0.50, -0.78), (0.56, -0.44), (0.36, -0.18)]
        sh.prism(prof, -0.34, 0.34, "x", "paint", 0.035)
        sh.prism([(-0.22, -0.28), (0.22, -0.28), (0.31, -0.46), (0.31, -0.72), (0.21, -1.04), (-0.21, -1.04), (-0.31, -0.72), (-0.31, -0.46)],
                 -0.71, -0.55, "z", "paint", 0.028)
        fr = frame((0, -0.58, -0.71), *FRONT)
        sh.slab(fr, 0.34, 0.28, 0.03, "paint2", cut=0.05)
        sh.bolts(fr, [(x, y) for x in (-0.22, 0.22) for y in (-0.19, 0.19)], 0.018)
        for s in (1, -1):
            sh.prism([(-0.48, -0.40), (-0.54, -0.68), (-0.38, -0.94), (0.20, -0.94), (0.42, -0.72), (0.46, -0.46), (0.32, -0.30), (-0.38, -0.30)],
                     s * 0.32, s * 0.42, "x", "paint", 0.025)
            f = frame((s * 0.42, -0.60, -0.03), *outer(s))
            sh.slab(f, 0.48, 0.26, 0.025, "paint2", cut=0.05)
            sh.bolts(f, [(x, y) for x in (-0.31, 0.31) for y in (-0.16, 0.16)], 0.018)
            sh.text("45", frame((s * 0.447, -0.60, -0.03), *outer(s)), 0.21)
            sh.cyl((s * 0.16, -0.88, 0.40), (s * 0.16, -1.10, 0.52), 0.10, 0.12, n=10, mat="dark", c=0.01)
        sh.vent(frame((0, -0.50, 0.552), *REAR), 0.42, 0.28, 4, 0.045)
    else:
        prof = [(-0.36, -0.20), (-0.50, -0.40), (-0.52, -0.80), (-0.40, -1.10), (0.32, -1.10), (0.42, -0.76), (0.54, -0.44), (0.34, -0.14)]
        sh.prism(prof, -0.33, 0.33, "x", "paint", 0.03)
        sh.prism([(-0.16, -0.26), (0.16, -0.26), (0.27, -0.52), (0.31, -0.90), (0.13, -1.14), (-0.13, -1.14), (-0.31, -0.90), (-0.27, -0.52)],
                 -0.62, -0.49, "z", "paint", 0.028)
        sh.slab(frame((0, -0.54, -0.62), *FRONT), 0.20, 0.32, 0.028, "ochre", cut=0.045)
        for s in (1, -1):
            sh.prism([(-0.30, -0.28), (-0.42, -0.74), (0.10, -0.94), (0.56, -0.54), (0.50, -0.24)], s * 0.32, s * 0.40, "x", "paint", 0.022)
            f = frame((s * 0.40, -0.52, 0.06), *outer(s))
            sh.slab(f, 0.36, 0.20, 0.022, "paint2", cut=0.04)
            sh.bolts(f, [(x, y) for x in (-0.24, 0.24) for y in (-0.12, 0.12)], 0.016)
            sh.piston((s * 0.14, -0.64, 0.48), (s * 0.14, -1.14, 0.28), 0.05)
        sh.vent(frame((0, -0.38, 0.525), (1, 0, 0), (0, 1, 0.1)), 0.36, 0.20, 3, 0.035)

    ft = Part("FootShell")
    # Low instep over the ankle, three long splayed claws, long heel spur. Sole on the frame's sole line.
    ft.prism([(-0.42, -0.18), (-0.50, -0.06), (-0.28, 0.12), (-0.08, 0.15), (0.20, 0.08), (0.34, -0.10), (0.32, -0.20)], -0.27, 0.27, "x", "paint", 0.028)
    toe = [(-0.28, -0.25), (-0.28, 0.02), (-0.66, 0.02), (-1.16, -0.10), (-1.38, -0.25)]
    cap = [(-0.34, 0.00), (-0.34, 0.09), (-0.64, 0.08), (-0.98, -0.02), (-0.98, -0.10), (-0.64, -0.03)]
    for a, w in ((0, 0.10), (30, 0.095), (-30, 0.095)):
        m = Matrix.Translation((0, 0, 0.04)) @ Matrix.Rotation(math.radians(a), 4, "Y")
        ft.prism(toe, -w, w, "x", "steel", 0.018, m=m)
        ft.prism(cap, -w - 0.022, w + 0.022, "x", "paint", 0.018, m=m)
    ft.prism([(0.22, -0.25), (0.22, 0.00), (0.52, -0.02), (0.96, -0.25)], -0.12, 0.12, "x", "steel", 0.018)
    ft.prism([(0.26, -0.04), (0.26, 0.07), (0.50, 0.05), (0.72, -0.08), (0.70, -0.14)], -0.145, 0.145, "x", "paint", 0.018)
    for s in (1, -1):
        ft.box(*sorted((s * 0.26, s * 0.33)), -0.18, 0.04, -0.22, 0.20, "paint2", 0.018)
    return [th, sh, ft, pelvis(v)]


def pelvis(v):
    """Pelvis armour, in true metres from the midpoint between the hips (the waist is 0.5 above, the hip
    joints at x 0.95 with housings from about x 0.55). A keel block that narrows to the crotch, with hip
    plates standing off it front and rear; nothing hangs over the thighs' swing."""
    heavy = v == "bulwark"
    p = Part("PelvisShell")
    # Core block, stepped: wide belt on top, keel below.
    p.prism([(-0.46, 0.30), (-0.52, 0.22), (-0.52, 0.02), (-0.36, -0.22), (0.36, -0.22), (0.52, 0.02), (0.52, 0.22), (0.46, 0.30)],
            -0.46, 0.46, "z", "paint2", 0.035)
    if heavy:
        # Front keel: a wedge plate from the belt to the crotch, like the cockpit nose above it.
        p.prism([(-0.46, 0.36), (-0.64, 0.24), (-0.70, 0.02), (-0.56, -0.40), (-0.40, -0.56), (-0.28, -0.40), (-0.34, 0.30)],
                -0.25, 0.25, "x", "paint", 0.03)
        p.slab(frame((0, 0.10, -0.685), (-1, 0, 0), (0, 0.22, 0.06)), 0.30, 0.22, 0.035, "paint2", cut=0.05)
        p.prism([(0.34, 0.30), (0.46, 0.36), (0.60, 0.22), (0.60, -0.14), (0.46, -0.42), (0.32, -0.34)], -0.25, 0.25, "x", "paint", 0.03)
        for s in (1, -1):
            for z, d in ((-0.50, -1), (0.50, 1)):  # hip plates, front and rear
                pts = [(s * 0.29, 0.34), (s * 0.80, 0.30), (s * 0.94, 0.14), (s * 0.90, -0.20), (s * 0.66, -0.30), (s * 0.36, -0.20), (s * 0.29, -0.04)]
                p.prism(pts, z, z + d * 0.12, "z", "paint", 0.028)
                f = frame((s * 0.62, 0.04, z + d * 0.12), (d, 0, 0), (0, 1, 0))
                p.slab(f, 0.34, 0.24, 0.03, "paint2", cut=0.05)
                p.bolts(f, [(x, y) for x in (-0.22, 0.22) for y in (-0.14, 0.17)], 0.02)
            # Hip yoke: a short block reaching out to the joint housing.
            p.box(*sorted((s * 0.46, s * 0.60)), -0.12, 0.26, -0.40, 0.40, "paint", 0.03)
    else:
        # Flat apron with a step, and a tool box at the rear.
        p.prism([(-0.46, 0.34), (-0.62, 0.30), (-0.64, -0.10), (-0.54, -0.50), (-0.42, -0.50), (-0.34, 0.30)], -0.28, 0.28, "x", "paint", 0.03)
        p.slab(frame((0, 0.06, -0.635), (-1, 0, 0), (0, 0.30, 0.01)), 0.28, 0.26, 0.03, "ochre", cut=0.05)
        p.box(-0.30, 0.30, -0.30, 0.28, 0.44, 0.64, "paint", 0.035)
        p.handle(frame((0, 0.06, 0.64), *REAR), 0.24, 0.05, 0.014)
        for s in (1, -1):
            pts = [(s * 0.32, 0.32), (s * 0.78, 0.32), (s * 0.90, 0.20), (s * 0.84, -0.26), (s * 0.40, -0.26), (s * 0.32, -0.10)]
            p.prism(pts, -0.60, -0.49, "z", "paint", 0.025)
            f = frame((s * 0.60, 0.04, -0.60), *FRONT)
            p.slab(f, 0.30, 0.26, 0.025, "paint2", cut=0.04)
            p.bolts(f, [(x, y) for x in (-0.20, 0.20) for y in (-0.19, 0.19)], 0.018)
            p.prism(pts, 0.49, 0.58, "z", "paint", 0.025)
            p.box(*sorted((s * 0.46, s * 0.58)), -0.12, 0.24, -0.36, 0.36, "paint", 0.03)
    return p
