"""WA-52 Sentry: the owner's sketch (2026-12-20) in the Front Mission 4-5 manner.

The sketch's colours mark where the armour splits: one colour patch is one plate, with a seam (a gap) to the
next. Details (bolts, vents, cells, stencils) stay inside a plate and add no seam of their own.

Colour → plate, and the grey each is painted (the game's dye system gives the colour; no hue here):
  head      a small box running back, side view [____7; green ring (paint2) round a red glass (lens), a camera in it
  chest     cyan side halves (paint); green lid standing out from the top (ochre); red three-faced column (paint)
            slanting from under the lid back into the body, so the side view reads 7; orange frame round the red
            (paint2); outermost orange: vents; a team lamp in a small square on the left collarbone (SideLamp)
  shoulder  two plates front and back (II from above), each a D with its round end cut flat (paint), and a
            smaller block between them at the outer corner (paint2)
  arm       upper arm and forearm: two small plates each, either side of the frame (paint)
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
    """Head: a small box that runs back from its front face, side view [____7 from front to back (the top runs
    further back than the bottom, the back slants down and forward). In the front: a green ring holding a red
    glass with a camera inside it."""
    z0, y0, y1 = -1.06, 1.00, 1.27
    p.box(-0.20, 0.20, 0.96, 1.00, z0 + 0.10, z0 + 0.62, "dark", 0.01)  # seat on the roof (not a neck)
    side = [(z0, y0), (z0, y1), (z0 + 0.86, y1), (z0 + 0.86, y1 - 0.06), (z0 + 0.64, y0)]
    p.prism(side, -0.18, 0.18, "x", "paint", 0.025)
    p.vent(frame((0.18, 1.14, z0 + 0.48), (0, 0, -1), (0, 1, 0)), 0.30, 0.10, 3, 0.02, 0.015)
    p.vent(frame((-0.18, 1.14, z0 + 0.48), (0, 0, 1), (0, 1, 0)), 0.30, 0.10, 3, 0.02, 0.015)
    p.cyl((-0.10, y1, z0 + 0.66), (-0.10, y1 + 0.45, z0 + 0.78), 0.011, 0.006, n=6)
    # The "[" of the side view: a rim standing proud of the front face.
    yc = (y0 + y1) / 2
    p.cyl((0, yc, z0 + 0.01), (0, yc, z0 - 0.06), 0.12, n=16, mat="paint2", c=0.008)  # green ring
    p.cyl((0, yc, z0 - 0.02), (0, yc, z0 - 0.055), 0.095, n=16, mat="lens")  # red glass
    p.cyl((0, yc, z0 - 0.03), (0, yc, z0 - 0.075), 0.045, n=12, mat="steel")  # the camera inside
    p.cyl((0, yc, z0 - 0.06), (0, yc, z0 - 0.08), 0.03, n=12, mat="dark")


def head():
    p = Part("HeadShell")
    turret(p)
    bmesh.ops.transform(p.bm, matrix=Matrix.Translation((0, -0.536, 0.16)), verts=p.bm.verts)
    return [p]


def body():
    left, right, top_, waist = Part("BodySideL"), Part("BodySideR"), Part("BodyTop"), Part("BodyWaist")
    door, rear, lamp = Part("HatchFront"), Part("HatchRear"), Part("SideLamp")

    # Cyan: each half wraps the side wall and the outer front corner of the chest.
    for s, sh in ((1, right), (-1, left)):
        sh.prism([(-1.28, -0.62), (1.16, -0.62), (1.30, -0.48), (1.30, 0.86), (1.16, 1.00), (-1.14, 1.00), (-1.30, 0.84)],
                 *sorted((s * 0.685, s * 0.80)), "x", "paint", 0.03)
        sh.prism([(-1.30, -0.62), (-1.46, -0.48), (-1.48, 0.70), (-1.34, 0.96), (-1.14, 1.00), (-1.14, -0.62)],
                 *sorted((s * 0.58, s * 0.80)), "x", "paint", 0.03)
        sh.cyl((s * 0.79, 0.46, 0), (s * 0.86, 0.46, 0), 0.30, n=8, mat="dark", c=0.02)
        sh.cyl((s * 0.85, 0.46, 0), (s * 0.95, 0.46, 0), 0.20, n=16, mat="steel", c=0.01)
        sh.bolts(frame((s * 0.80, 0.0, -0.70), *outer(s)), [(x, y) for x in (-0.22, 0.22) for y in (-0.42, 0.62)], 0.016)
        sh.handle(frame((s * 0.80, -0.42, 0.0), *outer(s)), 0.40, 0.06, 0.014)
        sh.text("52", frame((s * 0.805, 0.56, -0.66 * s), (0, 0, -s), (0, 1, 0)), 0.26)
        sh.bolts(frame((s * 0.69, 0.0, -1.48), *FRONT), [(0, -0.40), (0, 0.50)], 0.018)
        # Orange, outermost (between the cyan and the red's frame): vents.
        sh.box(*sorted((s * 0.38, s * 0.58 - s * GAP)), -0.58, 0.72, -1.42, -1.30, "dark", 0.01)
        for k in range(7):
            y = -0.50 + k * 0.17
            sh.box(*sorted((s * 0.40, s * 0.555)), y, y + 0.06, -1.45, -1.40, "paint2", 0.006)
    # The lamp on the left collarbone: a small square opening with the bulb inside.
    f = frame((-0.69, 0.84, -1.44), *FRONT)
    left.prism([(-0.09, -0.09), (0.09, -0.09), (0.09, 0.09), (-0.09, 0.09)], -0.03, 0.01, "z", "dark", 0.0, m=f)
    lamp.box(-0.74, -0.64, 0.79, 0.89, -1.46, -1.40, "lens", 0.012)

    # Orange, beside the red: the frame round it.
    door.prism([(-0.36, -0.66), (0.36, -0.66), (0.36, 0.80), (-0.36, 0.80)], -1.48, -1.30, "z", "paint2", 0.025)
    door.box(-0.25, 0.25, -0.58, 0.72, -1.50, -1.47, "dark", 0.004)
    door.bolts(frame((0, 0.07, -1.48), *FRONT), [(x, y) for x in (-0.31, 0.31) for y in (-0.66, -0.2, 0.3, 0.68)], 0.016)
    # Green: a lid standing out from the top of the chest, the top of the 7.
    door.prism([(-1.14, 0.80), (-1.94, 0.80), (-2.00, 0.86), (-1.96, 0.98), (-1.14, 1.00)], -0.38, 0.38, "x", "ochre", 0.03)
    door.bolts(frame((0, 0.99, -1.62), *TOP), [(x, y) for x in (-0.28, 0.28) for y in (-0.22, 0.22)], 0.016)
    # Red: a three-faced column, the stroke of the 7: its top fixed under the lid's front, its bottom slanting
    # back into the body.
    bot, top = Vector((0, -0.58, -1.38)), Vector((0, 0.80, -1.84))
    d = top - bot
    m = Matrix.Translation(bot) @ Matrix.Rotation(-math.atan2(-d.z, d.y), 4, "X")
    door.prism([(-0.21, 0.04), (-0.21, -0.02), (-0.11, -0.17), (0.11, -0.17), (0.21, -0.02), (0.21, 0.04)], 0.0, d.length - 0.02, "y", "paint", 0.02, m=m)
    door.bolts(m @ Matrix.Translation((0, 0, -0.17)) @ Matrix.Rotation(-math.pi / 2, 4, "X"),
               [(x, y) for x in (-0.07, 0.07) for y in (0.30, d.length - 0.30)], 0.016)

    # Roof under the head, and the head.
    top_.box(-0.56, 0.56, 0.97, 1.03, -1.10, 1.20, "dark", 0.02)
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
    return [left, right, top_, waist, door, rear, lamp]


def arm(side):
    """Shoulder: two plates, front and back (II from above), each a D with its round end cut flat, and a smaller
    block between them at the outer corner. Upper arm and forearm: two small plates each, either side of the
    frame."""
    pod = Part("pauldron_shell", side)
    d = [(-0.30, 0.00), (-0.30, 0.82), (0.50, 0.84), (0.74, 0.78), (0.90, 0.64), (0.92, 0.18), (0.76, 0.02), (0.50, -0.04)]
    for z0, z1, zf in ((-0.56, -0.44, -1), (0.44, 0.56, 1)):
        pod.prism(d, z0, z1, "z", "paint", 0.03)
        f = frame((0.30, 0.40, z0 if zf < 0 else z1), (zf, 0, 0), (0, 1, 0))
        pod.bolts(f, [(-0.52, -0.30), (-0.52, 0.30), (0.50, -0.28), (0.50, 0.30)], 0.018)
    pod.text("52", frame((side * 0.34, 0.40, -0.565), (-1, 0, 0), (0, 1, 0)), 0.30)  # text is not mirrored
    # The smaller block between the plates at the outer corner.
    pod.prism([(0.46, 0.40), (0.46, 0.74), (0.70, 0.72), (0.82, 0.62), (0.84, 0.40)], -0.44 + GAP, 0.44 - GAP, "z", "paint2", 0.025)
    pod.vent(frame((0.84, 0.54, 0), SIDE_R, (0, 1, 0)), 0.56, 0.18, 4, 0.025, 0.02)
    pod.bolts(frame((0.62, 0.735, 0), *TOP), [(x, 0) for x in (-0.28, 0.28)], 0.016)

    up = Part("UpperArmShell", side)
    for s in (1, -1):
        up.prism([(-0.20, -0.14), (0.18, -0.14), (0.22, -0.20), (0.22, -0.46), (0.16, -0.52), (-0.18, -0.52), (-0.22, -0.46), (-0.22, -0.20)],
                 *sorted((s * 0.23, s * 0.29)), "x", "paint", 0.02)
        up.bolts(frame((s * 0.29, -0.33, 0), *outer(s)), [(x, y) for x in (-0.12, 0.12) for y in (-0.10, 0.10)], 0.014)

    lo = Part("ForearmShell", side)
    for s in (1, -1):
        lo.prism([(-0.30, -0.04), (0.22, -0.04), (0.30, -0.12), (0.30, -0.64), (0.20, -0.72), (-0.24, -0.72), (-0.32, -0.62), (-0.32, -0.14)],
                 *sorted((s * 0.29, s * 0.38)), "x", "paint", 0.02)
        lo.bolts(frame((s * 0.38, -0.38, 0), *outer(s)), [(x, y) for x in (-0.20, 0.18) for y in (-0.24, 0.24)], 0.015)
    lo.vent(frame((0.38, -0.38, 0), SIDE_R, (0, 1, 0)), 0.26, 0.20, 3, 0.02, 0.015)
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
