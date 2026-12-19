"""WA-52 Sentry: the owner's sketch (2026-12-20) in the Front Mission 4-5 manner.

Read from the sketch: a wide square chest box with a raised centre breastplate, a small turret head sitting on
the roof between the pods, tall box shoulder pods with a block on the outer top corner, slim upper arms over
long block forearms, a pelvis faced with a mesh grille and grille boxes on the hips, short thigh plates, and
shins that flare toward the ankle over long spiked claws. Added: launcher cells in the pod blocks, a mono-eye
turret, cheek blocks, grille vents, bolt plates, handrails and stencils.

Painted grey only (no hue): the game's dye system gives the colour.
Numbers follow recipes.py: metres in Godot axes from each joint pivot (+X right, +Y up, -Z front); limbs are
drawn at 0.8 of their size (build_armor.LIMB_DRAWN_AT); the pelvis is in true metres.
"""
import math

import bmesh
from mathutils import Matrix, Vector

from armor_kit import Part, frame

FRONT = ((-1, 0, 0), (0, 1, 0))
REAR = ((1, 0, 0), (0, 1, 0))
TOP = ((1, 0, 0), (0, 0, -1))
SIDE_R = (0, 0, -1)


def outer(s):
    return ((0, 0, -s), (0, 1, 0))


def bar(p, f, a, b, w, t, mat="steel"):
    """A flat bar from a to b (2D points on surface frame f), w wide, t proud of the surface."""
    a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
    d = b - a
    m = f @ Matrix.Translation((a + b) / 2) @ Matrix.Rotation(math.atan2(d.y, d.x), 4, "Z")
    h = d.length / 2
    p.prism([(-h, -w / 2), (h, -w / 2), (h, w / 2), (-h, w / 2)], -0.01, t, "z", mat, 0, m=m)


def grille(p, f, w, h, pitch=0.11, rim=0.035, depth=0.045):
    """Mesh grille: raised rim, dark well, two crossing sets of diagonal bars (the sketch's crosshatch)."""
    hw, hh = w / 2, h / 2
    for x0, x1, y0, y1 in ((-hw - rim, hw + rim, hh, hh + rim), (-hw - rim, hw + rim, -hh - rim, -hh),
                           (-hw - rim, -hw, -hh, hh), (hw, hw + rim, -hh, hh)):
        p.prism([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], -0.02, depth, "z", "paint2", 0.008, m=f)
    p.prism([(-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh)], -0.02, 0.004, "z", "dark", 0, m=f)
    for sgn in (1, -1):  # lines y = sgn * x + c, clipped to the well
        c = -(hw + hh)
        while c <= hw + hh:
            pts = []
            for x in (-hw, hw):
                y = sgn * x + c
                if -hh <= y <= hh:
                    pts.append((x, y))
            for y in (-hh, hh):
                x = (y - c) * sgn
                if -hw < x < hw:
                    pts.append((x, y))
            if len(pts) >= 2:
                pts.sort()
                if (Vector(pts[-1]) - Vector(pts[0])).length > 0.05:
                    bar(p, f, pts[0], pts[-1], 0.022, depth * (0.55 if sgn > 0 else 0.35))
            c += pitch


def turret(p):
    """Small head turret on the roof between the pods: no neck, a ring, an angled cowl with one eye."""
    hz, lift = -0.30, 0.22
    # Wide armoured collar (not a neck) lifts the turret so it shows over the chest, as in the sketch.
    p.prism([(hz - 0.30, 0.96), (hz - 0.30, 1.16), (hz - 0.22, 1.30), (hz + 0.36, 1.30), (hz + 0.40, 0.96)], -0.32, 0.32, "x", "paint2", 0.03)
    p.cyl((0, 1.26, hz), (0, 1.30, hz), 0.30, n=12, mat="dark", c=0.01)
    m = Matrix.Translation((0, lift, 0))
    b0 = len(p.bm.verts)
    cowl = [(hz - 0.34, 1.06), (hz - 0.40, 1.20), (hz - 0.26, 1.42), (hz + 0.16, 1.46), (hz + 0.34, 1.34), (hz + 0.36, 1.06)]
    p.prism(cowl, -0.24, 0.24, "x", "paint", 0.03)
    p.strip([(hz - 0.42, 1.21), (hz - 0.28, 1.445), (hz + 0.14, 1.485)], 0.04, -0.20, 0.20, "paint2", 0.012)  # brow
    p.box(-0.20, 0.20, 1.14, 1.26, hz - 0.41, hz - 0.30, "dark", 0.008)  # visor band
    p.cyl((0.0, 1.20, hz - 0.38), (0.0, 1.20, hz - 0.45), 0.055, n=12, mat="steel")
    p.cyl((0.0, 1.20, hz - 0.41), (0.0, 1.20, hz - 0.465), 0.040, n=12, mat="lens")
    for s in (1, -1):  # cheek blocks (the sketch's small blocks beside the head)
        p.prism([(hz - 0.26, 1.04), (hz - 0.30, 1.22), (hz - 0.16, 1.32), (hz + 0.26, 1.30), (hz + 0.30, 1.04)],
                s * 0.24, s * 0.36, "x", "ochre", 0.02)
        p.slab(frame((s * 0.36, 1.17, hz), *outer(s)), 0.32, 0.14, 0.02, "paint2", cut=0.03)
    p.cyl((-0.14, 1.42, hz + 0.18), (-0.14, 1.92, hz + 0.30), 0.012, 0.006, n=6)
    p.cyl((-0.14, 1.40, hz + 0.18), (-0.14, 1.50, hz + 0.20), 0.028, n=8, mat="dark")
    p.bm.verts.ensure_lookup_table()
    bmesh.ops.transform(p.bm, matrix=m, verts=p.bm.verts[b0:])


def head():
    p = Part("HeadShell")
    turret(p)
    bmesh.ops.transform(p.bm, matrix=Matrix.Translation((0, -0.536, 0.16)), verts=p.bm.verts)
    return [p]


def body():
    left, right, top_, waist = Part("BodySideL"), Part("BodySideR"), Part("BodyTop"), Part("BodyWaist")

    def walls(poly, x0, x1, **k):
        right.prism(poly, x0, x1, **k)
        left.prism(poly, -x1, -x0, **k)

    # The chest box: square side walls, a stepped outer plate, a belt rail.
    walls([(-1.28, -0.30), (1.16, -0.30), (1.30, -0.16), (1.30, 0.86), (1.16, 1.00), (-1.10, 1.00), (-1.28, 0.82)], 0.685, 0.76, c=0.03)
    walls([(-1.02, -0.20), (0.96, -0.20), (1.08, -0.08), (1.08, 0.24), (0.40, 0.24), (0.28, 0.06), (-0.30, 0.06), (-0.40, 0.24),
           (-1.02, 0.24)], 0.75, 0.82, c=0.02)
    walls([(-1.10, -0.58), (1.10, -0.58), (1.14, -0.36), (-1.14, -0.36)], 0.685, 0.72, mat="paint2", c=0.015)
    for s, shell in ((1, right), (-1, left)):
        shell.cyl((s * 0.75, 0.46, 0), (s * 0.86, 0.46, 0), 0.34, n=8, mat="paint2", c=0.02)  # axle collar
        shell.cyl((s * 0.84, 0.46, 0), (s * 0.95, 0.46, 0), 0.22, n=16, mat="dark", c=0.01)
        grille(shell, frame((s * 0.82, -0.07, 0.64), *outer(s)), 0.52, 0.22, 0.09)
        f = frame((s * 0.82, -0.07, -0.66), *outer(s))
        shell.slab(f, 0.50, 0.22, 0.025, "paint2", cut=0.04)
        shell.bolts(f, [(x, y) for x in (-0.19, 0.19) for y in (-0.06, 0.06)], 0.016)
        shell.handle(frame((s * 0.72, -0.47, 0.0), *outer(s)), 0.40, 0.06, 0.014)
        shell.text("52", frame((s * 0.765, 0.62, -0.62 * s), (0, 0, -s), (0, 1, 0)), 0.24)

    # Chest face: two flat plates either side of a raised breastplate.
    for s in (1, -1):
        sh = right if s > 0 else left
        sh.prism([(-1.30, -0.30), (-1.44, -0.16), (-1.46, 0.72), (-1.30, 0.94), (-1.10, 0.98), (-1.10, -0.30)],
                 s * 0.30, s * 0.76, "x", "paint", 0.03)
        f = frame((s * 0.53, 0.30, -1.46), *FRONT)
        sh.slab(f, 0.36, 0.56, 0.03, "paint", cut=0.06)
        sh.bolts(f, [(x, y) for x in (-0.13, 0.13) for y in (-0.22, 0.22)], 0.018)
        sh.box(*sorted((s * 0.38, s * 0.70)), -0.34, -0.18, -1.48, -1.30, "paint2", 0.02)
    door = Part("HatchFront")
    keel = [(-1.10, -0.66), (-1.42, -0.52), (-1.62, -0.22), (-1.64, 0.62), (-1.46, 0.98), (-1.06, 1.04)]
    door.prism(keel, -0.31, 0.31, "x", "paint2", 0.035)
    door.prism([(-1.56, -0.12), (-1.70, 0.02), (-1.70, 0.56), (-1.56, 0.74)], -0.20, 0.20, "x", "ochre", 0.025)  # inset plate
    door.box(-0.12, 0.12, 0.20, 0.30, -1.725, -1.68, "dark", 0.004)
    door.bolts(frame((0, 0.29, -1.70), *FRONT), [(x, y) for x in (-0.14, 0.14) for y in (-0.22, 0.22)], 0.018)
    door.vent(frame((0, -0.34, -1.56), (-1, 0, 0), (0, 0.35, -0.30)), 0.40, 0.22, 3, 0.04)
    for s in (1, -1):
        door.box(*sorted((s * 0.42, s * 0.52)), -0.66, -0.50, -1.42, -1.18, "steel", 0.015)  # tow hooks

    # Roof: flat deck with a raised spine, vents and lifting eyes; the turret sits forward.
    top_.box(-0.76, 0.76, 0.97, 1.06, -1.10, 1.20, c=0.03)
    top_.prism([(-0.30, 1.02), (0.30, 1.02), (0.24, 1.13), (-0.24, 1.13)], 0.10, 1.12, "z", "paint2", 0.02)
    for s in (1, -1):
        grille(top_, frame((s * 0.48, 1.06, 0.62), *TOP), 0.32, 0.62, 0.10)
        top_.cyl((s * 0.62, 1.06, -0.86), (s * 0.62, 1.15, -0.86), 0.05, n=8, mat="steel")
        top_.handle(frame((s * 0.44, 1.06, -0.86), *TOP), 0.24, 0.06, 0.014)
    turret(top_)

    waist.prism([(-0.40, -0.40), (0.40, -0.40), (0.46, -0.30), (0.46, 0.30), (0.40, 0.40), (-0.40, 0.40), (-0.46, 0.30), (-0.46, -0.30)],
                -0.96, -0.70, "y", "dark", 0.03)
    waist.prism([(-0.50, -0.46), (0.50, -0.46), (0.50, 0.46), (-0.50, 0.46)], -0.86, -0.76, "y", "paint2", 0.025)

    rear = Part("HatchRear")  # engine deck on the cockpit door
    rear.prism([(1.28, -0.60), (1.56, -0.46), (1.62, 0.76), (1.46, 0.96), (1.28, 0.98)], -0.64, 0.64, "x", "paint", 0.04)
    grille(rear, frame((0, 0.30, 1.61), *REAR), 0.86, 0.46, 0.11)
    for s in (1, -1):
        rear.cyl((s * 0.50, 0.78, 1.52), (s * 0.50, 1.26, 1.62), 0.075, n=10, mat="steel", c=0.01)
        rear.cyl((s * 0.50, 1.18, 1.60), (s * 0.50, 1.28, 1.625), 0.09, n=10, mat="dark")
        rear.handle(frame((s * 0.34, -0.30, 1.59), *REAR), 0.20, 0.05)
    rear.text("CAUTION", frame((0, -0.18, 1.592), *REAR), 0.09)
    return [left, right, top_, waist, door, rear]


def arm(side):
    """Tall box pod with a launcher block on its outer top corner; slim upper arm; long block forearm."""
    pod = Part("pauldron_shell", side)
    prof = [(-0.30, 0.06), (-0.34, 0.70), (-0.24, 0.82), (0.80, 0.82), (0.92, 0.70), (0.94, 0.10), (0.84, 0.00), (-0.20, 0.00)]
    pod.prism(prof, -0.54, 0.54, "z", "paint", 0.04)
    for z, d in ((-0.54, -1), (0.54, 1)):
        f = frame((0.32, 0.40, z + d * 0.005), (d, 0, 0), (0, 1, 0))
        pod.slab(f, 0.84, 0.54, 0.04, "paint", cut=0.08)
        pod.slab(f @ Matrix.Translation((-0.18, 0.04, 0.04)), 0.30, 0.22, 0.025, "paint2", cut=0.04)
        pod.bolts(f @ Matrix.Translation((0, 0, 0.04)), [(x, y) for x in (-0.36, 0.36) for y in (-0.21, 0.21)], 0.018)
    f = frame((0.94, 0.40, 0), SIDE_R, (0, 1, 0))
    pod.slab(f, 0.80, 0.56, 0.05, "paint", cut=0.09)
    pod.text("52", frame((side * 0.995, 0.40, 0.12 * side), (0, 0, -side), (0, 1, 0)), 0.26)
    # Launcher block: four cells facing forward, a hinged cover on top.
    pod.prism([(0.36, 0.80), (0.36, 1.06), (0.46, 1.12), (0.94, 1.12), (0.98, 1.04), (0.98, 0.80)], -0.46, 0.30, "z", "paint2", 0.03)
    pod.box(0.40, 0.95, 0.83, 1.09, -0.475, -0.44, "dark", 0.006)
    for x in (0.53, 0.82):
        for y in (0.90, 1.02):
            pod.cyl((x, y, -0.47), (x, y, -0.40), 0.05, n=8, mat="steel")
    pod.box(0.40, 0.96, 1.11, 1.15, -0.40, 0.22, "paint", 0.012)
    pod.handle(frame((0.10, 0.82, 0.0), *TOP), 0.22, 0.05, 0.014)
    # Short outer skirt, so the upper arm shows under the pod.
    pod.prism([(-0.34, -0.14), (-0.24, -0.24), (0.24, -0.24), (0.34, -0.14), (0.40, 0.10), (-0.40, 0.10)], 0.86, 0.95, "x", "paint2", 0.02)

    up = Part("UpperArmShell", side)
    up.prism([(-0.22, -0.28), (0.22, -0.28), (0.28, -0.20), (0.28, 0.30), (0.22, 0.36), (-0.22, 0.36), (-0.28, 0.30), (-0.28, -0.20)],
             -0.46, -0.14, "y", "paint2", 0.02)
    up.box(0.26, 0.32, -0.42, -0.18, -0.16, 0.16, "paint", 0.016)
    up.bolts(frame((0.32, -0.30, 0), SIDE_R, (0, 1, 0)), [(x, y) for x in (-0.10, 0.10) for y in (-0.06, 0.06)], 0.014)

    lo = Part("ForearmShell", side)
    lo.prism([(0.28, -0.18), (0.42, -0.14), (0.48, 0.10), (0.40, 0.28), (0.31, 0.26), (0.33, 0.06)], -0.19, 0.19, "x", "paint2", 0.02)
    lo.prism([(-0.44, -0.62), (-0.34, -0.72), (0.34, -0.72), (0.44, -0.60), (0.46, -0.08), (0.34, 0.02), (-0.32, 0.02), (-0.44, -0.10)],
             -0.28, 0.30, "x", "paint", 0.03)
    # Outer armour block: the long plate down the forearm in the sketch, ribbed.
    lo.prism([(-0.48, -0.74), (0.30, -0.74), (0.46, -0.56), (0.44, -0.04), (0.30, 0.06), (-0.48, 0.06)], 0.29, 0.40, "x", "paint", 0.025)
    for y in (-0.56, -0.40, -0.24):
        lo.box(0.40, 0.43, y - 0.04, y + 0.04, -0.40, 0.26, "paint2", 0.01)
    lo.bolts(frame((0.43, -0.10, 0), SIDE_R, (0, 1, 0)), [(-0.36, 0), (0.22, 0)], 0.018)
    lo.box(-0.16, 0.20, -0.52, -0.14, -0.53, -0.42, "paint2", 0.022)
    lo.prism([(-0.30, -0.30), (0.30, -0.30), (0.30, 0.30), (-0.30, 0.30)], -0.80, -0.68, "y", "dark", 0.025)  # wrist cuff
    return [pod, up, lo]


def leg():
    """Short thigh plate over a bare knee; the shin flares out toward the ankle; long spiked claws."""
    th = Part("ThighShell")
    th.prism([(-0.36, -0.20), (-0.46, -0.36), (-0.44, -0.74), (-0.30, -0.86), (0.36, -0.86), (0.44, -0.72), (0.44, -0.36), (0.34, -0.20)],
             -0.33, 0.33, "x", "paint", 0.03)
    f = frame((0, -0.52, -0.45), *FRONT)
    th.slab(f, 0.44, 0.40, 0.035, "paint2", cut=0.06)
    th.bolts(f @ Matrix.Translation((0, 0, 0.035)), [(x, y) for x in (-0.16, 0.16) for y in (-0.14, 0.14)], 0.018)
    th.vent(frame((0, -0.54, 0.435), *REAR), 0.34, 0.36, 4, 0.03)
    for s in (1, -1):
        th.slab(frame((s * 0.33, -0.54, 0.0), *outer(s)), 0.56, 0.48, 0.04, "paint2", cut=0.06)
        th.piston((s * 0.15, -0.92, 0.40), (s * 0.15, -1.30, 0.32), 0.045)

    sh = Part("ShinShell")
    sh.prism([(-0.30, 0.24), (-0.42, 0.30), (-0.56, 0.16), (-0.60, -0.06), (-0.46, -0.20), (-0.30, -0.16)], -0.21, 0.21, "x", "paint2", 0.03)
    for s in (1, -1):
        sh.cyl((s * 0.22, 0, -0.02), (s * 0.32, 0, -0.02), 0.20, 0.17, n=8, mat="paint2", c=0.018)
        sh.cyl((s * 0.31, 0, -0.02), (s * 0.35, 0, -0.02), 0.10, n=12, mat="steel", c=0.01)
    # Flared shin: narrow under the knee, widest just above the ankle.
    prof = [(-0.36, -0.20), (-0.46, -0.40), (-0.58, -0.86), (-0.50, -1.12), (0.40, -1.12), (0.50, -0.84), (0.46, -0.40), (0.34, -0.18)]
    sh.prism(prof, -0.28, 0.28, "x", "paint", 0.035)
    sh.prism([(-0.18, -0.26), (0.18, -0.26), (0.30, -0.70), (0.34, -1.02), (0.20, -1.10), (-0.20, -1.10), (-0.34, -1.02), (-0.30, -0.70)],
             -0.66, -0.52, "z", "paint", 0.028)
    f = frame((0, -0.72, -0.66), *FRONT)
    sh.slab(f, 0.40, 0.42, 0.03, "paint2", cut=0.06)
    sh.bolts(f @ Matrix.Translation((0, 0, 0.03)), [(x, y) for x in (-0.15, 0.15) for y in (-0.16, 0.16)], 0.018)
    for s in (1, -1):  # side flares
        sh.prism([(-0.36, -0.34), (-0.52, -0.88), (-0.44, -1.10), (0.36, -1.10), (0.46, -0.86), (0.34, -0.34)],
                 s * 0.27, s * 0.44, "x", "paint", 0.03, taper=1.0)
        f = frame((s * 0.44, -0.80, -0.02), *outer(s))
        sh.slab(f, 0.56, 0.30, 0.025, "paint2", cut=0.05)
        sh.bolts(f, [(x, y) for x in (-0.22, 0.22) for y in (-0.10, 0.10)], 0.016)
        sh.piston((s * 0.14, -0.60, 0.42), (s * 0.14, -1.10, 0.30), 0.05)
    grille(sh, frame((0, -0.68, 0.50), *REAR), 0.40, 0.48, 0.14)
    # Ankle guard (the sketch's small block at the ankle).
    sh.prism([(-0.40, -1.06), (-0.52, -1.14), (-0.50, -1.30), (-0.30, -1.34), (-0.26, -1.10)], -0.16, 0.16, "x", "ochre", 0.02)

    ft = Part("FootShell")
    ft.prism([(-0.42, -0.18), (-0.50, -0.04), (-0.28, 0.14), (-0.06, 0.16), (0.22, 0.08), (0.34, -0.10), (0.32, -0.20)], -0.27, 0.27, "x", "paint", 0.028)
    # Spiked claws: four forward, splayed, each tipped with a pointed armour cap.
    toe = [(-0.28, -0.25), (-0.28, 0.02), (-0.70, 0.03), (-1.22, -0.12), (-1.46, -0.25)]
    cap = [(-0.32, 0.00), (-0.32, 0.12), (-0.70, 0.11), (-1.12, -0.04), (-1.20, -0.12), (-0.70, -0.03)]
    for a, w in ((12, 0.085), (-12, 0.085), (38, 0.08), (-38, 0.08)):
        m = Matrix.Translation((0, 0, 0.04)) @ Matrix.Rotation(math.radians(a), 4, "Y")
        ft.prism(toe, -w, w, "x", "steel", 0.016, m=m)
        ft.prism(cap, -w - 0.02, w + 0.02, "x", "paint", 0.016, m=m)
    ft.prism([(0.22, -0.25), (0.22, 0.00), (0.56, -0.02), (1.04, -0.25)], -0.11, 0.11, "x", "steel", 0.016)
    ft.prism([(0.26, -0.04), (0.26, 0.09), (0.54, 0.07), (0.84, -0.10), (0.80, -0.14)], -0.14, 0.14, "x", "paint", 0.016)
    for s in (1, -1):
        ft.box(*sorted((s * 0.26, s * 0.33)), -0.18, 0.04, -0.22, 0.20, "paint2", 0.018)
    return [th, sh, ft, pelvis()]


def pelvis():
    """True metres from the midpoint between the hips: waist 0.5 above, hip joints x 0.95. A square core faced
    with a crosshatch grille, a crotch block, and grille boxes over the hip housings."""
    p = Part("PelvisShell")
    p.prism([(-0.48, 0.32), (-0.54, 0.24), (-0.54, -0.04), (-0.40, -0.24), (0.40, -0.24), (0.54, -0.04), (0.54, 0.24), (0.48, 0.32)],
            -0.44, 0.44, "z", "paint", 0.035)
    p.box(-0.50, 0.50, 0.30, 0.40, -0.40, 0.40, "paint2", 0.02)  # belt
    grille(p, frame((0, 0.06, -0.45), *FRONT), 0.62, 0.34, 0.12)
    p.vent(frame((0, 0.06, 0.45), *REAR), 0.62, 0.30, 4, 0.04)
    p.prism([(-0.46, 0.00), (-0.56, -0.12), (-0.50, -0.42), (-0.34, -0.52), (0.34, -0.52), (0.46, -0.40), (0.48, -0.12), (0.40, 0.00)],
            -0.20, 0.20, "x", "paint", 0.03)  # crotch block
    p.slab(frame((0, -0.24, -0.56), (-1, 0, 0), (0, 1, 0.12)), 0.30, 0.20, 0.03, "ochre", cut=0.04)
    for s in (1, -1):
        p.box(*sorted((s * 0.52, s * 0.66)), -0.20, 0.30, -0.36, 0.36, "paint2", 0.03)
        p.vent(frame((s * 0.59, 0.05, -0.37), *FRONT), 0.10, 0.32, 3, 0.03, 0.02)
        p.bolts(frame((s * 0.59, 0.30, 0.0), *TOP), [(0, -0.24), (0, 0.24)], 0.018)
    return p
