"""WA-52 Sentry: the owner's sketch (2026-12-20) in the Front Mission 4-5 manner.

The sketch's colours mark where the armour splits: one colour patch is one plate, with a seam (a gap) to the
next. Details (bolts, vents, cells, stencils) stay inside a plate and add no seam of their own.

Colour → plate, and the grey each is painted (the game's dye system gives the colour; no hue here):
  head      a small box running back, side view [____7; green ring (paint2) round a red glass (lens), a camera in it
  lamps     team lamps (SideLamp): the main one on the head, beside the glass; an extra on the left collarbone
  chest     cyan side halves (paint); green lid standing out from the top (ochre); red three-faced column (paint)
            slanting from under the lid back into the body, so the side view reads 7; orange frame round the red
            (paint2); outermost orange: vents; a team lamp in a small square on the left collarbone (SideLamp)
  shoulder  two plates front and back (II from above), each a D with its round end cut flat (paint), and a
            angular block between them over the outer 60 % that stands up past their tops (paint2); the top closed
            by a cap (paint)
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
from proportions import grow_head

FRONT = ((-1, 0, 0), (0, 1, 0))
REAR = ((1, 0, 0), (0, 1, 0))
TOP = ((1, 0, 0), (0, 0, -1))
SIDE_R = (0, 0, -1)
GAP = 0.025  # seam between plates

# Fit cavities (ArmorFrameFit): the leg plates were drawn round the Medium frame, so each leg segment's cavity is
# the Medium frame segment's furthest reach from the joint plus the fit clearance, as half width (x) and half depth
# (z) in true metres. On Medium
# the armour stays as drawn; thinner or thicker frames shrink or grow it (within ArmorFrameFit's clamp) in
# width and depth so it always encloses the frame. A dark liner inside fills what is left between plates and
# frame, so no gap shows on a thin frame.
# The arms hug their frame (owner, 2026-12-22: just a little past the frame): their cavity is the armour's own outer
# width and depth, so the fit makes the armour's outside the frame plus the clearance.
CAVITY = {"UpperArmShell": ((0.0, -0.40, 0.0), (0.4375, 0.3875)), "ForearmShell": ((0.0, -0.45, 0.0), (0.475, 0.40)),
          "ThighShell": ((0.0, -0.80, 0.0), (0.378, 0.336)), "ShinShell": ((0.0, -0.75, 0.0), (0.42, 0.399)),
          "FootShell": ((0.0, -0.05, -0.10), (0.399, 0.65))}


def fit(part):
    part.fit_cavity = CAVITY[part.name]
    return part


def hull(p, pts, mat="paint", c=0.02, mirror=False):
    """A faceted solid: the convex hull of the given corners, edges chamfered. mirror=True adds the -X twin."""
    for sx in ((1, -1) if mirror else (1,)):
        b = bmesh.new()
        for q in pts:
            b.verts.new((q[0] * sx, q[1], q[2]))
        bmesh.ops.convex_hull(b, input=b.verts)
        for f in b.faces:
            f.smooth = False
        p._chamfer(b, c)
        p._merge(b, mat)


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


def turret(p, lamp):
    """Head: a small box that runs back from its front face, side view [____7 from front to back (the top runs
    further back than the bottom, the back slants down and forward). In the front: a green ring holding a red
    glass with a camera inside it. Beside the glass, on the left, a team lamp facing ahead (into `lamp`)."""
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
    p.box(-0.27, -0.17, 1.10, 1.24, z0 - 0.03, z0 + 0.12, "dark", 0.01)  # lamp housing on the left cheek
    lamp.box(-0.255, -0.185, 1.13, 1.21, z0 - 0.05, z0 - 0.01, "lens", 0.008)


def head():
    p, lamp = Part("HeadShell"), Part("SideLampHead")  # the main lamp
    turret(p, lamp)
    for q in (p, lamp):
        bmesh.ops.transform(q.bm, matrix=Matrix.Translation((0, -0.536, 0.16)), verts=q.bm.verts)
    return [p, lamp]


def body():
    """Chest in the manner the owner pointed to (2026-12-20, 2nd pass): faceted plates set at angles, a V in plan
    and in front view, the torso tapering to the waist, a raised collar, a dark ribbed abdomen. The plates are
    still the sketch's colour patches: cyan halves, green lid, red column, orange frame, orange vents."""
    left, right, top_, waist = Part("BodySideL"), Part("BodySideR"), Part("BodyTop"), Part("BodyWaist")
    door, rear, lamp = Part("HatchFront"), Part("HatchRear"), Part("SideLampChest")  # an extra lamp

    for s, sh in ((1, right), (-1, left)):
        def h(pts, mat="paint", c=0.02):
            hull(sh, [(x * s, y, z) for x, y, z in pts], mat, c)
        # Cyan, one plate per side, built from overlapping faceted blocks (no seam between them):
        # pectoral: its face turns in toward the centre and down toward the waist.
        # Its lower edge runs as a V (low at the centre, high at the side) and the face under it is raked steeply
        # back, so it shows from the front; the vents sit in that face, so they follow the V.
        # The chest stands far out over the flank (owner, 2026-12-20: 80 degrees out from the upright body), and
        # the raked face under it is turned up toward the front so its vents show from ahead: it rises 35 degrees
        # from the horizontal as it runs forward.
        bi, bo = (0.42, -0.30, -1.30), (0.80, 0.04, -1.16)  # where the raked face meets the flank
        rake = math.tan(math.radians(35))
        fi = (0.42, bi[1] + 0.60 * rake, bi[2] - 0.60)  # front-lower edge, inner and outer
        fo = (0.80, bo[1] + 0.54 * rake, bo[2] - 0.54)  # same rake, so the raked face is one flat plane
        h([(0.40, 0.90, -1.62), (0.80, 1.00, -1.42), (0.82, 1.00, -0.80), (0.40, 0.98, -1.10),
           fi, fo, bi, bo, (0.82, 0.18, -0.80)])
        sv = Vector((s, 1, 1))
        r = (Vector(fo) - Vector(fi)) * sv
        u = (Vector(fi) - Vector(bi)) * sv
        mid = (Vector(fi) + Vector(fo) + Vector(bi) + Vector(bo)) / 4 * sv
        if r.cross(u).z > 0:  # face the front on both sides
            r = -r
        f = frame((mid.x, mid.y, mid.z), r, u)
        sh.vent(f, r.length * 0.82, u.length * 0.70, 6, 0.04, 0.025)
        # side wall, its top edge falling back and its lower edge tucking in toward the waist.
        h([(0.68, 1.00, -1.10), (0.82, 1.00, -1.10), (0.82, 0.94, 1.20), (0.68, 0.94, 1.26),
           (0.68, -0.62, -1.06), (0.76, -0.62, -1.00), (0.76, -0.62, 1.10), (0.68, -0.62, 1.20), (0.84, 0.30, 0.0)])
        # flank under the pectoral: a smaller plate stepping in toward the hips.
        h([(0.50, -0.30, -1.30), (0.80, 0.04, -1.16), (0.80, 0.00, -0.90), (0.50, -0.32, -1.00),
           (0.56, -0.62, -1.26), (0.74, -0.62, -1.18), (0.74, -0.62, -0.90), (0.56, -0.62, -1.02)])
        # collar: a raised rim along the inner top edge, rising beside the head.
        h([(0.30, 0.98, -1.20), (0.46, 0.98, -1.26), (0.48, 0.98, -0.60), (0.32, 0.98, -0.60),
           (0.34, 1.22, -1.02), (0.44, 1.20, -1.06), (0.44, 1.14, -0.66), (0.34, 1.16, -0.64)], c=0.015)
        # Collar fins: two bent plates standing over the shoulder bridge, front, top and back, so nothing shows
        # between the chest and the shoulder box (owner's reference, 2026-12-22).
        for x0, x1, k, m in ((0.84, 0.93, 1.0, "paint2"), (0.97, 1.06, 0.92, "paint")):
            for zs in (-1, 1):
                sh.prism([(zs * 0.32, 0.06), (zs * 0.32, 0.98 * k), (zs * 0.50, 0.94 * k), (zs * 0.74 * k, 0.72), (zs * 0.80 * k, 0.40),
                          (zs * 0.72 * k, -0.14), (zs * 0.52, -0.26), (zs * 0.36, -0.20)], *sorted((s * x0, s * x1)), "x", m, 0.025)
            sh.box(*sorted((s * x0, s * x1)), 0.94, 1.04 * k + 0.02, -0.44, 0.44, m, 0.02)
        for zs in (-1, 1):
            sh.box(*sorted((s * 0.80, s * 1.03)), -0.10, 0.90, *sorted((zs * 0.34, zs * 0.58)), "dark", 0.01)
        sh.box(*sorted((s * 0.80, s * 1.03)), 0.86, 0.95, -0.40, 0.40, "dark", 0.01)
        sh.cyl((s * 0.79, 0.46, 0), (s * 0.86, 0.46, 0), 0.30, n=8, mat="dark", c=0.02)
        sh.cyl((s * 0.85, 0.46, 0), (s * 0.95, 0.46, 0), 0.20, n=16, mat="steel", c=0.01)
        sh.bolts(frame((s * 0.84, 0.30, 0.30), *outer(s)), [(x, y) for x in (-0.40, 0.40) for y in (-0.50, 0.40)], 0.016)
        sh.handle(frame((s * 0.80, -0.30, 0.50), *outer(s)), 0.40, 0.06, 0.014)
        sh.text("52", frame((s * 0.835, 0.30, 0.55 * s), (0, 0, -s), (0, 1, 0)), 0.24)
    # Team lamp on the left collarbone: set into the pectoral's front face just under its top edge, so the plates
    # never close over it.
    ti, to = Vector((-0.40, 0.90, -1.62)), Vector((-0.80, 1.00, -1.42))  # the face's top edge (left side)
    bl = Vector((-0.61, 0.27, -1.80))  # the face's bottom, under the lamp
    top = (ti + to) / 2
    down = (bl - top).normalized()
    r, u = to - ti, top - bl
    if r.cross(u).z > 0:
        r = -r
    f = frame(top + down * 0.20, r, u)
    left.prism([(-0.08, -0.08), (0.08, -0.08), (0.08, 0.08), (-0.08, 0.08)], -0.04, 0.01, "z", "dark", 0.0, m=f)
    lamp.prism([(-0.05, -0.05), (0.05, -0.05), (0.05, 0.05), (-0.05, 0.05)], -0.02, 0.03, "z", "lens", 0.01, m=f)

    # Orange frame round the column: a shield that narrows to a point at the bottom (V from the front).
    hull(door, [(-0.40, 0.84, -1.44), (0.40, 0.84, -1.44), (-0.40, 0.84, -1.20), (0.40, 0.84, -1.20),
                (-0.30, -0.10, -1.50), (0.30, -0.10, -1.50), (-0.26, -0.10, -1.24), (0.26, -0.10, -1.24),
                (0.0, -0.72, -1.40), (0.0, -0.72, -1.24)], "paint2", 0.02)
    # Green lid: swept to a point at the front, a ridge down its middle, standing out over the chest.
    hull(door, [(-0.44, 0.82, -1.12), (0.44, 0.82, -1.12), (-0.44, 1.02, -1.12), (0.44, 1.02, -1.12),
                (-0.32, 0.82, -1.76), (0.32, 0.82, -1.76), (-0.30, 0.96, -1.74), (0.30, 0.96, -1.74),
                (0.0, 0.84, -2.02), (0.0, 0.94, -2.00), (0.0, 1.08, -1.40)], "ochre", 0.02)
    door.bolts(frame((0, 1.0, -1.40), *TOP), [(x, 0) for x in (-0.26, 0.26)], 0.016)
    # Red column: three faces, its top under the lid's front, slanting back into the frame; a pointed foot.
    bot, top = Vector((0, -0.50, -1.44)), Vector((0, 0.80, -1.86))
    d = top - bot
    m = Matrix.Translation(bot) @ Matrix.Rotation(-math.atan2(-d.z, d.y), 4, "X")
    door.prism([(-0.20, 0.04), (-0.20, -0.02), (-0.10, -0.17), (0.10, -0.17), (0.20, -0.02), (0.20, 0.04)], 0.0, d.length - 0.02, "y", "paint", 0.02, m=m)
    hull(door, [(-0.20, -0.50, -1.40), (0.20, -0.50, -1.40), (-0.10, -0.50, -1.60), (0.10, -0.50, -1.60),
                (0.0, -0.80, -1.44), (0.0, -0.76, -1.52)], "paint", 0.015)
    door.bolts(m @ Matrix.Translation((0, 0, -0.17)) @ Matrix.Rotation(-math.pi / 2, 4, "X"),
               [(x, y) for x in (-0.07, 0.07) for y in (0.30, d.length - 0.30)], 0.016)

    # Roof under the head, and the head.
    top_.box(-0.74, 0.74, 0.93, 1.02, -1.08, 1.22, "paint", 0.02)
    top_.box(-0.40, 0.40, 1.00, 1.06, 0.46, 1.10, "paint2", 0.02)  # service hatch over the cabin
    top_.vent(frame((0, 1.06, 0.78), *TOP), 0.56, 0.44, 5, 0.03, 0.025)
    for s in (1, -1):
        top_.bolts(frame((s * 0.58, 1.02, 0.78), *TOP), [(0, y) for y in (-0.30, 0.0, 0.30)], 0.018)
    head_lamp = Part("SideLampHead")  # the main lamp, on the head this body carries
    before = [set(top_.bm.verts), set(head_lamp.bm.verts)]
    turret(top_, head_lamp)
    grow_head((top_, head_lamp), before, (0, 0.96, -0.95), (2.0, 1.75, 1.6))

    # Dark ribbed abdomen showing under the chest's V, then the waist collar.
    for k, y in enumerate((-0.58, -0.70, -0.82)):
        w = 0.50 - k * 0.04
        waist.box(-w, w, y - 0.05, y + 0.05, -1.36 + k * 0.04, 0.90, "dark", 0.02)
    waist.prism([(-0.40, -0.40), (0.40, -0.40), (0.46, -0.30), (0.46, 0.30), (0.40, 0.40), (-0.40, 0.40), (-0.46, 0.30), (-0.46, -0.30)],
                -0.96, -0.70, "y", "dark", 0.03)

    # Cockpit door at the rear (the sketch shows the front only): one plate, details inside it.
    rear.prism([(1.28, -0.60), (1.56, -0.46), (1.62, 0.76), (1.46, 0.96), (1.28, 0.98)], -0.62, 0.62, "x", "paint", 0.04)
    grille(rear, frame((0, 0.30, 1.61), *REAR), 0.80, 0.42, 0.11)
    for s in (1, -1):
        rear.cyl((s * 0.48, 0.78, 1.52), (s * 0.48, 1.24, 1.62), 0.07, n=10, mat="steel", c=0.01)
        rear.handle(frame((s * 0.34, -0.30, 1.59), *REAR), 0.20, 0.05)
    rear.text("CAUTION", frame((0, -0.18, 1.592), *REAR), 0.09)
    return [left, right, top_, waist, door, rear, lamp, head_lamp]


def arm(side):
    """Shoulder: two plates, front and back (II from above), each a D with its round end cut flat, and a smaller
    block between them at the outer corner. Upper arm and forearm: two small plates each, either side of the
    frame."""
    pod = Part("pauldron_shell", side)
    # The box sits round the shoulder ball and is closed on every side but below (owner, 2026-12-22: it stood open and
    # above the joint). It hangs to 0.40 m under the joint, clear of a raised arm's upper plates.
    d = [(-0.40, -0.26), (-0.40, 0.50), (0.50, 0.54), (0.74, 0.48), (0.90, 0.34), (0.92, -0.14), (0.76, -0.30), (0.40, -0.34)]
    for z0, z1, zf in ((-0.56, -0.44, -1), (0.44, 0.56, 1)):
        pod.prism(d, z0, z1, "z", "paint", 0.03)
        f = frame((0.26, 0.10, z0 if zf < 0 else z1), (zf, 0, 0), (0, 1, 0))
        pod.bolts(f, [(-0.56, -0.28), (-0.56, 0.32), (0.52, -0.26), (0.52, 0.28)], 0.018)
    pod.text("52", frame((side * 0.30, 0.12, -0.565), (-1, 0, 0), (0, 1, 0)), 0.30)  # text is not mirrored
    # Inner wall, with a slot for the shoulder bridge: a panel in front of it, one behind it, a header over it.
    for z0, z1 in ((-0.46, -0.20), (0.22, 0.46)):
        pod.box(-0.40, -0.33, -0.24, 0.48, z0, z1, "paint2", 0.012)
    pod.box(-0.40, -0.33, 0.37, 0.48, -0.22, 0.24, "paint2", 0.012)
    # Outer wall, down to the plates' lower edge.
    pod.prism([(0.80, 0.02), (0.90, 0.02), (0.90, -0.13), (0.76, -0.27), (0.68, -0.22)], -0.46, 0.46, "z", "paint2", 0.015)
    # The smaller block between the plates at the outer corner: it stands above the plates (the sketch's block on the
    # pod's outer top corner), angular, its top raked, over the outer 60 % of the pod's width.
    pod.prism([(0.13, 0.36), (0.13, 0.66), (0.30, 0.82), (0.70, 0.86), (0.86, 0.74), (0.92, 0.58), (0.90, 0.00), (0.80, 0.00), (0.72, 0.36)],
              -0.42 + GAP, 0.42 - GAP, "z", "paint2", 0.03)
    pod.vent(frame((0.91, 0.28, 0), SIDE_R, (0, 1, 0)), 0.52, 0.30, 4, 0.025, 0.02)
    pod.bolts(frame((0.50, 0.84, 0), *TOP), [(x, 0) for x in (-0.16, 0.16)], 0.016)
    # The top is closed: a cap between the two plates from the inner wall to the block, a dark lining under it.
    pod.box(-0.40, 0.13 - GAP, 0.42, 0.52, -0.46, 0.46, "paint", 0.02)
    pod.box(-0.34, 0.74, 0.34, 0.43, -0.45, 0.45, "dark", 0.01)
    pod.bolts(frame((-0.13, 0.52, 0), *TOP), [(x, y) for x in (-0.18, 0.18) for y in (-0.30, 0.30)], 0.016)

    up = fit(Part("UpperArmShell", side))
    up.box(-0.23, 0.23, -0.52, -0.14, -0.31, 0.31, "dark", 0.01)  # liner between the plates, deep enough for thick frames
    for s in (1, -1):
        up.prism([(-0.24, -0.14), (0.22, -0.14), (0.26, -0.20), (0.26, -0.46), (0.20, -0.52), (-0.22, -0.52), (-0.26, -0.46), (-0.26, -0.20)],
                 *sorted((s * 0.23, s * 0.35)), "x", "paint", 0.02)
        up.bolts(frame((s * 0.35, -0.33, 0), *outer(s)), [(x, y) for x in (-0.12, 0.12) for y in (-0.10, 0.10)], 0.014)

    lo = fit(Part("ForearmShell", side))
    lo.box(-0.29, 0.29, -0.70, -0.06, -0.26, 0.28, "dark", 0.01)  # liner between the plates
    for s in (1, -1):
        lo.prism([(-0.30, -0.04), (0.22, -0.04), (0.30, -0.12), (0.30, -0.64), (0.20, -0.72), (-0.24, -0.72), (-0.32, -0.62), (-0.32, -0.14)],
                 *sorted((s * 0.29, s * 0.38)), "x", "paint", 0.02)
        lo.bolts(frame((s * 0.38, -0.38, 0), *outer(s)), [(x, y) for x in (-0.20, 0.18) for y in (-0.24, 0.24)], 0.015)
    lo.vent(frame((0.38, -0.38, 0), SIDE_R, (0, 1, 0)), 0.26, 0.20, 3, 0.02, 0.015)
    return [pod, up, lo]


def leg():
    """Thigh: red upper and lower blocks between orange side plates. Shin: red knee, orange side plates under
    red caps, pink front. Foot: a red cover with two prongs."""
    th = fit(Part("ThighShell"))
    th.box(-0.25, 0.25, -1.06, -0.24, -0.36, 0.36, "dark", 0.01)  # liner: shows only in the seams
    for y0, y1 in ((-0.20, -0.62), (-0.62 - GAP * 2, -1.10)):  # red upper, red lower
        th.prism([(-0.36, y0), (-0.42, y0 - 0.06), (-0.42, y1 + 0.06), (-0.36, y1), (0.36, y1), (0.42, y1 + 0.06), (0.42, y0 - 0.06), (0.36, y0)],
                 -0.27, 0.27, "x", "ochre", 0.03)
        th.bolts(frame((0, (y0 + y1) / 2, -0.42), *FRONT), [(x, 0) for x in (-0.17, 0.17)], 0.018)
    for s in (1, -1):  # orange side plates sandwiching both blocks
        th.prism([(-0.40, -0.26), (0.40, -0.26), (0.44, -0.40), (0.40, -1.06), (-0.40, -1.06), (-0.46, -0.40)],
                 *sorted((s * (0.27 + GAP), s * 0.37)), "x", "paint2", 0.03)
        th.bolts(frame((s * 0.37, -0.66, 0), *outer(s)), [(x, y) for x in (-0.30, 0.30) for y in (-0.30, 0.30)], 0.018)
    th.vent(frame((0, -0.86, 0.42), *REAR), 0.30, 0.22, 3, 0.03)

    sh = fit(Part("ShinShell"))
    sh.box(-0.24, 0.24, -1.04, -0.30, -0.46, 0.36, "dark", 0.01)  # liner behind the front and side plates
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

    ft = fit(Part("FootShell"))  # rides the frame's foot pivot, so it turns and rolls with the frame's foot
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
