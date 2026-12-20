"""WA-52 Sentry: the owner's sketch (2026-12-20) in the Front Mission 4-5 manner.

The sketch's colours mark where the armour splits: one colour patch is one plate, with a seam (a gap) to the
next. Details (bolts, vents, cells, stencils) stay inside a plate and add no seam of their own.

Colour → plate, and the grey each is painted (the game's dye system gives the colour; no hue here):
  head      green shell (paint), red face plate (ochre)
  chest     cyan side halves (paint), orange V collar (paint2), red centre plate (ochre), green corner blocks (ochre)
  shoulder  orange pod (paint), teal block on its outer top corner (paint2)
  arm       orange upper arm, orange forearm (paint)
  pelvis    crosshatch centre box (paint), crosshatch hip boxes (paint2)
  thigh     red upper and lower blocks (ochre) between orange side plates (paint2)
  shin      red knee (ochre), orange side plates (paint2) under red caps (ochre), pink front (paint)
  foot      red cover with two prongs, no more (ochre); it rides the frame's foot pivot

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
GAP = 0.025  # seam between plates


def outer(s):
    return ((0, 0, -s), (0, 1, 0))


def bar(p, f, a, b, w, t, mat="steel"):
    """A flat bar from a to b (2D points on surface frame f), w wide, t proud of the surface."""
    a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
    d = b - a
    m = f @ Matrix.Translation((a + b) / 2) @ Matrix.Rotation(math.atan2(d.y, d.x), 4, "Z")
    h = d.length / 2
    p.prism([(-h, -w / 2), (h, -w / 2), (h, w / 2), (-h, w / 2)], -0.01, t, "z", mat, 0, m=m)


def grille(p, f, w, h, pitch=0.11, rim=0.035, depth=0.045, rim_mat="paint"):
    """Crosshatch grille set into a plate: rim, dark well, two crossing sets of diagonal bars."""
    hw, hh = w / 2, h / 2
    for x0, x1, y0, y1 in ((-hw - rim, hw + rim, hh, hh + rim), (-hw - rim, hw + rim, -hh - rim, -hh),
                           (-hw - rim, -hw, -hh, hh), (hw, hw + rim, -hh, hh)):
        p.prism([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], -0.02, depth, "z", rim_mat, 0.008, m=f)
    p.prism([(-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh)], -0.02, 0.004, "z", "dark", 0, m=f)
    for sgn in (1, -1):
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
    """Head: a green shell with a red face plate, on a wide armoured collar (not a neck) so it shows over the
    chest as in the sketch."""
    hz, lift = -0.30, 0.22
    p.prism([(hz - 0.30, 0.96), (hz - 0.30, 1.16), (hz - 0.22, 1.30), (hz + 0.36, 1.30), (hz + 0.40, 0.96)], -0.32, 0.32, "x", "dark", 0.03)
    b0 = len(p.bm.verts)
    # Green shell.
    shell = [(hz - 0.26, 1.06), (hz - 0.30, 1.22), (hz - 0.20, 1.42), (hz + 0.16, 1.46), (hz + 0.34, 1.34), (hz + 0.36, 1.06)]
    p.prism(shell, -0.26, 0.26, "x", "paint", 0.035)
    p.cyl((-0.15, 1.42, hz + 0.18), (-0.15, 1.90, hz + 0.30), 0.012, 0.006, n=6)
    p.cyl((-0.15, 1.40, hz + 0.18), (-0.15, 1.50, hz + 0.20), 0.028, n=8, mat="dark")
    p.vent(frame((0.265, 1.24, hz + 0.08), (0, 0, -1), (0, 1, 0)), 0.22, 0.10, 3, 0.02, 0.015)
    p.vent(frame((-0.265, 1.24, hz + 0.08), (0, 0, 1), (0, 1, 0)), 0.22, 0.10, 3, 0.02, 0.015)
    # Red face plate, standing proud of the shell's front with a seam round it; one eye in it.
    face = [(hz - 0.30 - GAP, 1.10), (hz - 0.34 - GAP, 1.22), (hz - 0.26 - GAP, 1.38), (hz - 0.20, 1.38), (hz - 0.22, 1.10)]
    p.prism(face, -0.17, 0.17, "x", "ochre", 0.02)
    p.box(-0.13, 0.13, 1.20, 1.27, hz - 0.355 - GAP, hz - 0.32 - GAP, "dark", 0.006)
    p.cyl((0.0, 1.235, hz - 0.35 - GAP), (0.0, 1.235, hz - 0.40 - GAP), 0.045, n=12, mat="steel")
    p.cyl((0.0, 1.235, hz - 0.37 - GAP), (0.0, 1.235, hz - 0.415 - GAP), 0.032, n=12, mat="lens")
    p.bm.verts.ensure_lookup_table()
    bmesh.ops.transform(p.bm, matrix=Matrix.Translation((0, lift, 0)), verts=p.bm.verts[b0:])


def head():
    p = Part("HeadShell")
    turret(p)
    bmesh.ops.transform(p.bm, matrix=Matrix.Translation((0, -0.536, 0.16)), verts=p.bm.verts)
    return [p]


def body():
    left, right, top_, waist = Part("BodySideL"), Part("BodySideR"), Part("BodyTop"), Part("BodyWaist")
    door, rear = Part("HatchFront"), Part("HatchRear")

    # Cyan: each half wraps the side wall and the outer front corner of the chest, one plate per side.
    for s, sh in ((1, right), (-1, left)):
        x0, x1 = sorted((s * 0.685, s * 0.80))
        sh.prism([(-1.28, -0.62), (1.16, -0.62), (1.30, -0.48), (1.30, 0.86), (1.16, 1.00), (-1.14, 1.00), (-1.30, 0.84)],
                 x0, x1, "x", "paint", 0.03)
        sh.prism([(-1.30, -0.62), (-1.48, -0.48), (-1.50, 0.70), (-1.34, 0.96), (-1.14, 1.00), (-1.14, -0.62)],
                 *sorted((s * 0.44, s * 0.80)), "x", "paint", 0.03)
        sh.cyl((s * 0.79, 0.46, 0), (s * 0.86, 0.46, 0), 0.30, n=8, mat="dark", c=0.02)
        sh.cyl((s * 0.85, 0.46, 0), (s * 0.95, 0.46, 0), 0.20, n=16, mat="steel", c=0.01)
        sh.vent(frame((s * 0.80, -0.20, 0.62), *outer(s)), 0.56, 0.24, 4, 0.04)
        sh.bolts(frame((s * 0.80, 0.0, -0.70), *outer(s)), [(x, y) for x in (-0.22, 0.22) for y in (-0.42, 0.62)], 0.016)
        sh.handle(frame((s * 0.80, -0.42, 0.0), *outer(s)), 0.40, 0.06, 0.014)
        sh.text("52", frame((s * 0.805, 0.56, -0.66 * s), (0, 0, -s), (0, 1, 0)), 0.26)
        sh.bolts(frame((s * 0.62, -0.40, -1.495), *FRONT), [(0, 0), (0, 0.9)], 0.018)
        # Green: a block on the chest's top corner beside the head.
        sh.prism([(-1.44, 0.98 + GAP), (-1.40, 1.16), (-1.20, 1.22), (-0.70, 1.22), (-0.66, 0.98 + GAP)],
                 *sorted((s * 0.46, s * 0.74)), "x", "ochre", 0.025)
        sh.vent(frame((s * 0.60, 1.10, -1.43), *FRONT), 0.18, 0.08, 2, 0.02, 0.015)

    # Orange: the V collar under the head, between the cyan halves.
    v = [(-0.44 + GAP, 0.98), (0.44 - GAP, 0.98), (0.30, 0.10), (-0.30, 0.10)]
    door.prism(v, -1.52, -1.30, "z", "paint2", 0.03)
    door.bolts(frame((0, 0.80, -1.52), *FRONT), [(-0.30, 0.08), (0.30, 0.08), (-0.14, -0.14), (0.14, -0.14)], 0.018)
    door.vent(frame((0, 0.70, -1.52), *FRONT), 0.30, 0.10, 3, 0.02, 0.015)
    # Red: the centre plate, proud of the collar and running down past it to the belt.
    keel = [(-1.48, -0.66), (-1.62, -0.52), (-1.70, -0.18), (-1.70, 0.36), (-1.60, 0.50), (-1.48, 0.50)]
    door.prism(keel, -0.19, 0.19, "x", "ochre", 0.03)
    door.bolts(frame((0, 0.10, -1.70), *FRONT), [(x, y) for x in (-0.11, 0.11) for y in (-0.16, 0.20)], 0.018)
    door.vent(frame((0, -0.34, -1.70), *FRONT), 0.24, 0.20, 3, 0.03, 0.02)
    door.box(-0.16, 0.16, -0.70, -0.62, -1.50, -1.30, "dark", 0.01)  # the plate's lower hinge
    door.box(*sorted((0.20, 0.44)), -0.62, 0.08, -1.40, -1.30, "dark", 0.01)  # under-collar frame showing
    door.box(*sorted((-0.20, -0.44)), -0.62, 0.08, -1.40, -1.30, "dark", 0.01)

    # Roof (part of the chest box, under the head) and the head.
    top_.box(-0.66, 0.66, 0.97, 1.05, -1.10, 1.20, "dark", 0.02)
    top_.cyl((0.42, 1.04, 0.70), (0.42, 1.13, 0.70), 0.05, n=8, mat="steel")
    top_.cyl((-0.42, 1.04, 0.70), (-0.42, 1.13, 0.70), 0.05, n=8, mat="steel")
    turret(top_)

    waist.prism([(-0.40, -0.40), (0.40, -0.40), (0.46, -0.30), (0.46, 0.30), (0.40, 0.40), (-0.40, 0.40), (-0.46, 0.30), (-0.46, -0.30)],
                -0.96, -0.70, "y", "dark", 0.03)

    # Cockpit door at the rear (the sketch shows the front only): one plate, details inside it.
    rear.prism([(1.28, -0.60), (1.56, -0.46), (1.62, 0.76), (1.46, 0.96), (1.28, 0.98)], -0.62, 0.62, "x", "paint", 0.04)
    grille(rear, frame((0, 0.30, 1.61), *REAR), 0.80, 0.42, 0.11)
    for s in (1, -1):
        rear.cyl((s * 0.48, 0.78, 1.52), (s * 0.48, 1.24, 1.62), 0.07, n=10, mat="steel", c=0.01)
        rear.handle(frame((s * 0.34, -0.30, 1.59), *REAR), 0.20, 0.05)
    rear.text("CAUTION", frame((0, -0.18, 1.592), *REAR), 0.09)
    return [left, right, top_, waist, door, rear]


def arm(side):
    """Orange pod with the teal block on its outer top corner; orange upper arm; orange forearm."""
    pod = Part("pauldron_shell", side)
    prof = [(-0.30, 0.06), (-0.34, 0.70), (-0.24, 0.82), (0.36, 0.82), (0.36, 0.80), (0.92, 0.80), (0.94, 0.10), (0.84, 0.00), (-0.20, 0.00)]
    pod.prism(prof, -0.54, 0.54, "z", "paint", 0.04)
    for z, d in ((-0.54, -1), (0.54, 1)):
        f = frame((0.32, 0.40, z), (d, 0, 0), (0, 1, 0))
        pod.bolts(f, [(x, y) for x in (-0.50, 0.50) for y in (-0.28, 0.28)], 0.018)
    pod.vent(frame((0.32, 0.36, -0.545), (-1, 0, 0), (0, 1, 0)), 0.40, 0.18, 3, 0.03, 0.02)
    pod.text("52", frame((side * 0.945, 0.36, 0.14 * side), (0, 0, -side), (0, 1, 0)), 0.28)
    pod.handle(frame((0.06, 0.82, 0.0), *TOP), 0.22, 0.05, 0.014)
    # Teal block: its own box on the outer top corner, a seam under it; four launcher cells in its face.
    pod.prism([(0.36 + GAP, 0.80 + GAP), (0.36 + GAP, 1.10), (0.46, 1.18), (0.94, 1.18), (0.98, 1.10), (0.98, 0.80 + GAP)],
              -0.50, 0.40, "z", "paint2", 0.03)
    pod.box(0.44, 0.92, 0.87, 1.12, -0.515, -0.48, "dark", 0.006)
    for x in (0.56, 0.80):
        for y in (0.93, 1.06):
            pod.cyl((x, y, -0.51), (x, y, -0.44), 0.05, n=8, mat="steel")
    pod.bolts(frame((0.67, 1.18, 0.0), *TOP), [(x, y) for x in (-0.22, 0.22) for y in (-0.30, 0.20)], 0.016)

    up = Part("UpperArmShell", side)
    up.prism([(-0.24, -0.28), (0.24, -0.28), (0.30, -0.20), (0.30, 0.30), (0.24, 0.36), (-0.24, 0.36), (-0.30, 0.30), (-0.30, -0.20)],
             -0.50, -0.12, "y", "paint", 0.025)
    up.bolts(frame((0.30, -0.31, 0), SIDE_R, (0, 1, 0)), [(x, y) for x in (-0.12, 0.12) for y in (-0.10, 0.10)], 0.014)

    lo = Part("ForearmShell", side)
    lo.prism([(-0.46, -0.66), (-0.36, -0.76), (0.34, -0.76), (0.46, -0.62), (0.48, -0.06), (0.36, 0.06), (-0.34, 0.06), (-0.46, -0.08)],
             -0.30, 0.40, "x", "paint", 0.035)
    lo.vent(frame((0.40, -0.36, 0), SIDE_R, (0, 1, 0)), 0.40, 0.26, 4, 0.03)
    lo.bolts(frame((0.40, -0.36, 0), SIDE_R, (0, 1, 0)), [(x, y) for x in (-0.34, 0.30) for y in (-0.30, 0.28)], 0.016)
    lo.bolts(frame((0, -0.30, -0.47), *FRONT), [(0, -0.30), (0, 0.24)], 0.018)
    lo.prism([(-0.28, -0.28), (0.28, -0.28), (0.28, 0.28), (-0.28, 0.28)], -0.84, -0.76, "y", "dark", 0.02)  # wrist cuff (frame)
    return [pod, up, lo]


def leg():
    """Thigh: red upper and lower blocks between orange side plates. Shin: red knee, orange side plates under
    red caps, pink front. Foot: a red cover with two prongs."""
    th = Part("ThighShell")
    for y0, y1 in ((-0.20, -0.62), (-0.62 - GAP * 2, -1.10)):  # red upper, red lower
        th.prism([(-0.36, y0), (-0.42, y0 - 0.06), (-0.42, y1 + 0.06), (-0.36, y1), (0.36, y1), (0.42, y1 + 0.06), (0.42, y0 - 0.06), (0.36, y0)],
                 -0.27, 0.27, "x", "ochre", 0.03)
        th.bolts(frame((0, (y0 + y1) / 2, -0.42), *FRONT), [(x, 0) for x in (-0.17, 0.17)], 0.018)
    for s in (1, -1):  # orange side plates sandwiching both blocks
        th.prism([(-0.40, -0.26), (0.40, -0.26), (0.44, -0.40), (0.40, -1.06), (-0.40, -1.06), (-0.46, -0.40)],
                 *sorted((s * (0.27 + GAP), s * 0.37)), "x", "paint2", 0.03)
        th.bolts(frame((s * 0.37, -0.66, 0), *outer(s)), [(x, y) for x in (-0.30, 0.30) for y in (-0.30, 0.30)], 0.018)
    th.vent(frame((0, -0.86, 0.42), *REAR), 0.30, 0.22, 3, 0.03)

    sh = Part("ShinShell")
    # Red knee.
    sh.prism([(-0.26, 0.26), (-0.44, 0.22), (-0.58, 0.04), (-0.58, -0.24), (-0.44, -0.34), (-0.26, -0.30)], -0.24, 0.24, "x", "ochre", 0.03)
    sh.bolts(frame((0, -0.06, -0.58), *FRONT), [(x, 0) for x in (-0.14, 0.14)], 0.018)
    for s in (1, -1):
        x0, x1 = sorted((s * (0.24 + GAP), s * 0.38))
        # Orange side plate, flaring toward the ankle.
        sh.prism([(-0.46, -0.20), (0.34, -0.20), (0.40, -0.40), (0.44, -1.04), (-0.54, -1.04), (-0.56, -0.40)], x0, x1, "x", "paint2", 0.03)
        sh.bolts(frame((s * 0.38, -0.68, -0.06), *outer(s)), [(x, y) for x in (-0.32, 0.28) for y in (-0.26, 0.30)], 0.016)
        # Red cap over the top of the side plate.
        cx0, cx1 = sorted((s * (0.22 + GAP), s * 0.40))
        sh.prism([(-0.48, -0.20 + GAP), (0.36, -0.20 + GAP), (0.38, -0.04), (0.30, 0.04), (-0.40, 0.04), (-0.50, -0.06)], cx0, cx1, "x", "ochre", 0.025)
        sh.cyl((s * 0.40, 0, -0.02), (s * 0.44, 0, -0.02), 0.10, n=12, mat="steel", c=0.01)
    # Pink front, below the knee.
    sh.prism([(-0.20, -0.34 - GAP), (0.20, -0.34 - GAP), (0.22, -0.70), (0.22, -1.06), (-0.22, -1.06), (-0.22, -0.70)], -0.60, -0.46, "z", "paint", 0.03)
    sh.bolts(frame((0, -0.70, -0.60), *FRONT), [(x, y) for x in (-0.13, 0.13) for y in (-0.26, 0.26)], 0.018)
    sh.vent(frame((0, -0.72, -0.60), *FRONT), 0.20, 0.24, 3, 0.025, 0.02)

    ft = Part("FootShell")  # rides the frame's foot pivot, so it turns and rolls with the frame's foot
    ft.prism([(-0.40, -0.18), (-0.48, -0.04), (-0.28, 0.14), (-0.04, 0.16), (0.22, 0.08), (0.34, -0.10), (0.32, -0.20)], -0.26, 0.26, "x", "ochre", 0.028)
    # Two prongs, no more.
    prong = [(-0.30, -0.25), (-0.32, 0.06), (-0.70, 0.08), (-1.14, -0.06), (-1.42, -0.25)]
    for a in (16, -16):
        m = Matrix.Translation((math.copysign(0.10, a), 0, 0.02)) @ Matrix.Rotation(math.radians(a), 4, "Y")
        ft.prism(prong, -0.10, 0.10, "x", "ochre", 0.02, m=m)
        ft.prism([(-1.20, -0.25), (-1.24, -0.13), (-1.36, -0.21), (-1.44, -0.25)], -0.05, 0.05, "x", "steel", 0.006, m=m)
    ft.box(-0.22, 0.22, -0.24, -0.06, 0.30, 0.46, "ochre", 0.02)  # heel cover (a block, not a prong)
    ft.bolts(frame((0, 0.15, -0.10), *TOP), [(x, 0) for x in (-0.14, 0.14)], 0.016)
    return [th, sh, ft, pelvis()]


def pelvis():
    """True metres from the midpoint between the hips: waist 0.5 above, hip joints x 0.95. The crosshatch centre
    box, and a crosshatch box over each hip."""
    p = Part("PelvisShell")
    p.prism([(-0.46, 0.32), (-0.52, 0.24), (-0.52, -0.06), (-0.36, -0.30), (0.36, -0.30), (0.52, -0.06), (0.52, 0.24), (0.46, 0.32)],
            -0.44, 0.44, "z", "paint", 0.035)
    grille(p, frame((0, 0.03, -0.45), *FRONT), 0.62, 0.36, 0.11)
    p.vent(frame((0, 0.03, 0.45), *REAR), 0.62, 0.30, 4, 0.04)
    for s in (1, -1):
        p.box(*sorted((s * (0.52 + GAP), s * 0.68)), -0.22, 0.28, -0.38, 0.38, "paint2", 0.03)
        grille(p, frame((s * 0.60, 0.03, -0.385), *FRONT), 0.08, 0.34, 0.08, 0.02, 0.025, "paint2")
    return p
