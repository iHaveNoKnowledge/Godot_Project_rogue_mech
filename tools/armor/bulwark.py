"""WA-45 Bulwark, the heavy assault set (redrawn 2026-12-29 to the size rule of ADR 0015, limbs.py).

What makes it read as itself:
  wedge     every shell meets the front with a prow: two sloping faces and a narrow edge, like the cockpit's nose
  bricks    reactive armour bolted on in rows, over the pods, forearms, thighs and shins
  skirts    slabs hang over the joints; the frame shows only at the elbow, behind the knee and at the ankle
  shoulder  a long level slab, its outer end a skirt that covers the shoulder ball and the head of the arm
  "45" is stencilled on the pods and the shins

Body and head come from recipes.py; here they get the torso's own shoulder block, so the axle no longer stands bare.
Limbs, pods and pelvis: true metres from the joint pivot (+X right / outward, +Y up, -Z front)."""
from mathutils import Matrix

import recipes
from armor_kit import Part, frame
from limbs import FRONT, REAR, SIDE_R, SOLE, TOE, TOP, as_drawn, block, carve, column, hinge, knee, outer, pad, plate, prong

NUMBER = "45"
ROOM = {"pauldron_shell": ((-0.42, 0.42), (-0.15, 0.40), (-0.60, 0.60)),
        "UpperArmShell": ((-0.285, 0.285), (-0.74, -0.40), (-0.33, 0.38)), "ForearmShell": ((-0.315, 0.315), (-0.80, -0.10), (-0.33, 0.40)),
        "ThighShell": ((-0.40, 0.40), (-0.90, -0.28), (-0.42, 0.48)), "ShinShell": ((-0.475, 0.475), (-1.05, -0.32), (-0.52, 0.48)),
        "FootShell": ((-0.50, 0.50), (-0.40, -0.05), (0.0, 0.0)), "PelvisShell": ((0.0, 0.0), (-0.05, 0.40), (-0.515, 0.515))}


def bricks(p, f, cols, rows, w, h, t=0.055, gap=0.022, c=0.012):
    """Reactive armour: cols x rows bricks on surface frame f, w x h over all."""
    bw, bh = (w - gap * (cols - 1)) / cols, (h - gap * (rows - 1)) / rows
    for i in range(cols):
        for j in range(rows):
            g = f @ Matrix.Translation((-w / 2 + bw / 2 + i * (bw + gap), -h / 2 + bh / 2 + j * (bh + gap), 0))
            p.slab(g, bw, bh, t, "paint" if (i + j) % 2 else "paint2", c=c)


def wedge_face(s, a, b, y, lean=0.0):
    """The surface frame of a prow's sloping face, between plan points a (front) and b (side), at height y."""
    dx, dz = b[0] - a[0], b[1] - a[1]
    right = (-dx, 0, -dz) if s > 0 else (-dx, 0, dz)
    return frame((s * (a[0] + b[0]) / 2, y, (a[1] + b[1]) / 2), right, (0, 1, lean))


def head():
    return recipes.head("bulwark")


def body():
    parts = recipes.body("bulwark")
    by = {q.name: q for q in parts}
    for s, sh in ((1, by["BodySideR"]), (-1, by["BodySideL"])):
        def wall(poly, a, b, mat="paint", c=0.018):
            sh.prism(poly, *sorted((s * a, s * b)), "x", mat, c)
        # The torso's own shoulder: a block with a sloping bow, the axle runs through it.
        wall([(-0.84, 0.72), (-0.50, 1.28), (0.46, 1.28), (0.66, 1.08), (0.66, -0.06), (0.42, -0.34), (-0.50, -0.34), (-0.84, 0.02)], 0.76, 1.16)
        wall([(-0.60, 0.80), (-0.40, 1.10), (0.36, 1.10), (0.50, 0.96), (0.50, 0.04), (0.32, -0.16), (-0.42, -0.16), (-0.60, 0.06)], 1.14, 1.24, "paint2", 0.014)
        sh.cyl((s * 1.20, 0.46, 0), (s * 1.27, 0.46, 0), 0.28, n=14, mat="dark", c=0.01)
        bow = frame((s * 0.96, 1.00, -0.67), (-1, 0, 0), (0, 0.56, 0.34))
        bricks(sh, bow, 2, 1, 0.34, 0.44, 0.05)
        sh.vent(frame((s * 0.96, 0.30, -0.84), *FRONT), 0.24, 0.36, 4, 0.03, 0.022)
        plate(sh, frame((s * 0.96, 1.28, 0.02), *TOP), 0.28, 0.62, 0.03, "paint2", 0.04, False)
    return parts


def arm(side):
    # Pod: a long level slab over the joint, stepped plates and bricks front and rear, a skirt at its outer end.
    pod = Part("pauldron_shell", side)
    slab = [(-0.42, 0.10), (-0.46, 0.66), (-0.34, 0.86), (0.96, 0.98), (1.14, 0.84), (1.20, 0.26), (1.10, 0.04), (0.50, -0.02)]
    pod.prism(slab, -0.62, 0.62, "z", "paint", 0.022)
    pod.prism([(-0.26, 0.84), (-0.20, 0.99), (0.72, 1.08), (0.86, 0.95)], -0.46, 0.46, "z", "paint", 0.018)  # deck
    pod.handle(frame((0.26, 1.035, 0), (0, 0, 1), (-1, -0.09, 0)), 0.30, 0.05, 0.014)
    # The sleeve that hides the joint; the arm comes out underneath.
    block(pod, [(0.16, 0.45, -0.60, 0.60), (-0.14, 0.45, -0.60, 0.60), (-0.38, 0.40, -0.50, 0.50)], 0.09, "paint2", 0.016)
    pod.box(-0.55, -0.38, -0.16, 0.56, -0.34, 0.34, "dark", 0.0)  # toward the torso: the axle's housing
    for z, d in ((-0.62, -1), (0.62, 1)):
        f = frame((0.36, 0.48, z), (d, d * 0.09, 0), (-0.09, 1, 0))
        plate(pod, f, 1.26, 0.60, 0.045, "paint", 0.10, False)
        bricks(pod, f @ Matrix.Translation((0, 0, 0.045)), 4, 2, 1.06, 0.46, 0.05)
    # Outer skirt: a slab hung from the end, sloping in below.
    carve(pod, [(-0.50, 0.92), (0.50, 0.92), (0.62, 0.74), (0.62, -0.10), (0.40, -0.40), (-0.40, -0.40), (-0.62, -0.10), (-0.62, 0.74)], 1.08, 1.27, "x",
          [((1.27, 0.62, 0), (1.0, 0.42, 0)), ((1.27, -0.05, 0), (1.0, -0.35, 0))], "paint", 0.018)
    g = frame((1.268, 0.29, 0), SIDE_R, (0, 1, 0))
    pod.slab(g, 0.74, 0.44, 0.024, "paint2", cut=0.05)
    pod.text(NUMBER, frame((side * 1.292, 0.29, 0), (0, 0, -side), (0, 1, 0)), 0.40)
    pod.bolts(g, [(x, y) for x in (-0.46, 0.46) for y in (-0.16, 0.18)], 0.022)

    # Upper arm: a sleeve with a prow and one slab outside.
    up = Part("UpperArmShell", side)
    plan = [(0.17, -0.44), (0.315, -0.30), (0.315, 0.36), (0.25, 0.42)]
    column(up, plan, [(-0.22, 0.92, 0.88), (-0.34, 1, 1), (-0.76, 1, 1), (-0.90, 0.86, 0.82)])
    plate(up, frame((0.315, -0.56, 0.02), *outer(1)), 0.52, 0.38, 0.050, "paint", 0.05)
    up.slab(frame((0, -0.56, -0.44), *FRONT), 0.24, 0.30, 0.026, "paint2", cut=0.03)

    # Forearm: a box with a prow, a brick guard outside that covers the elbow from the side.
    lo = Part("ForearmShell", side)
    plan = [(0.19, -0.52), (0.35, -0.34), (0.35, 0.36), (0.27, 0.45)]
    column(lo, plan, [(0.04, 0.80, 0.74), (-0.10, 1, 1), (-0.84, 1, 1), (-1.03, 0.92, 0.84)])
    lo.slab(frame((0, -0.46, -0.52), *FRONT), 0.28, 0.58, 0.035, "paint2", cut=0.04)
    lo.prism([(-0.30, 0.26), (0.26, 0.26), (0.46, 0.06), (0.46, -0.94), (0.30, -1.14), (-0.30, -1.14), (-0.48, -0.92), (-0.48, 0.06)], 0.33, 0.42, "x", "paint", 0.018)
    bricks(lo, frame((0.42, -0.42, -0.01), *outer(1)), 2, 3, 0.70, 0.88, 0.05)
    lo.bolts(frame((0.42, 0.13, 0), *outer(1)), [(-0.20, 0), (0.20, 0)], 0.022)
    lo.vent(frame((0, -0.46, 0.45), *REAR), 0.34, 0.36, 4, 0.03, 0.022)
    lo.box(-0.32, 0.32, -1.18, -0.98, -0.32, 0.33, "dark", 0.02)  # wrist cuff
    return [as_drawn(q, ROOM) for q in (pod, up, lo)]


def leg():
    # Thigh: a prow in front, a brick skirt on each side.
    th = Part("ThighShell")
    a, b = (0.15, -0.63), (0.43, -0.40)
    column(th, [a, b, (0.43, 0.42), (0.33, 0.53)], [(0.09, 0.78, 0.68), (-0.16, 1, 1), (-0.90, 1, 1), (-1.10, 0.90, 0.84)], c=0.020)
    for s in (1, -1):
        bricks(th, wedge_face(s, a, b, -0.52), 1, 2, 0.32, 0.58, 0.045, c=0.0)
        bricks(th, frame((s * 0.43, -0.54, 0.02), *outer(s)), 2, 2, 0.68, 0.64, 0.040, c=0.0)
        th.piston((s * 0.17, -0.98, 0.47), (s * 0.13, -1.50, 0.38), 0.050)
    th.slab(frame((0, -0.52, -0.63), *FRONT), 0.20, 0.60, 0.040, "paint", cut=0.03)
    th.vent(frame((0, -0.50, 0.53), *REAR), 0.40, 0.36, 4, 0.035, 0.022)

    # Shin: the widest block of the mech. A prow, side skirts that hang to the ankle, exhausts behind.
    sh = Part("ShinShell")
    a, b = (0.17, -0.88), (0.50, -0.56)
    column(sh, [a, b, (0.50, 0.44), (0.36, 0.58)], [(-0.17, 0.80, 0.70), (-0.32, 1, 1), (-1.04, 1, 1), (-1.38, 0.76, 0.66)], c=0.022)
    carve(sh, [(-0.52, 0.42), (-0.76, 0.28), (-0.96, -0.10), (-1.00, -0.52), (-0.84, -0.66), (-0.62, -0.30), (-0.50, 0.10)], -0.34, 0.34, "x",
          [((0.20, 0, -0.98), (0.62, 0, -1.0)), ((-0.20, 0, -0.98), (-0.62, 0, -1.0))], "paint", 0.020)  # knee guard, its own prow
    sh.slab(frame((0, 0.10, -0.875), (-1, 0, 0), (0, 0.38, 0.20)), 0.30, 0.24, 0.035, "paint2", cut=0.04)
    knee(sh, 0.24, 0.42, 0.21, 0.05)
    for s in (1, -1):
        bricks(sh, wedge_face(s, a, b, -0.80), 1, 2, 0.36, 0.48, 0.045, c=0.0)
        sh.prism([(-0.50, -0.34), (0.38, -0.34), (0.48, -0.50), (0.42, -1.06), (0.26, -1.24), (-0.34, -1.24), (-0.58, -1.00), (-0.58, -0.46)], *sorted((s * 0.49, s * 0.565)), "x", "paint", 0.018)
        f = frame((s * 0.565, -0.74, -0.06), *outer(s))
        sh.slab(f, 0.66, 0.44, 0.018, "paint2", cut=0.06)
        sh.text(NUMBER, frame((s * 0.584, -0.74, -0.06), *outer(s)), 0.36)
        sh.bolts(f, [(x, y) for x in (-0.38, 0.38) for y in (-0.28, 0.28)], 0.017)
        sh.cyl((s * 0.20, -0.96, 0.50), (s * 0.20, -1.24, 0.66), 0.115, 0.14, n=10, mat="dark", c=0.0)
    sh.vent(frame((0, -0.62, 0.58), *REAR), 0.50, 0.40, 4, 0.05)

    # Foot: a wedge over the ankle, two broad claws.
    ft, toe = Part("FootShell"), Part("ToeShell")
    column(ft, [(0.36, -0.30), (0.53, -0.16), (0.53, 0.40), (0.42, 0.54)], [(0.16, 0.62, 0.60), (0.02, 0.92, 0.94), (SOLE + 0.08, 1, 1), (SOLE, 0.95, 0.96)], c=0.018)
    for s in (1, -1):
        plate(ft, frame((s * 0.53, -0.20, 0.12), *outer(s)), 0.42, 0.24, 0.035, "paint2", 0.04)
    ft.box(-0.30, 0.30, SOLE, -0.18, 0.48, 0.78, "paint", 0.030)
    ft.prism([(0.76, SOLE), (0.76, SOLE + 0.16), (0.98, SOLE + 0.03), (0.98, SOLE)], -0.17, 0.17, "x", "steel", 0.012)
    hinge(ft, toe, 0.48, 0.13)
    toe.prism([(-0.30, SOLE + 0.05), (-0.30, -0.08), (-0.40, -0.06), (-0.62, -0.17), (-0.66, SOLE + 0.05)], -0.40, 0.40, "x", "paint2", 0.018)  # instep
    for s in (1, -1):
        m, y = prong(s * 0.27, -9 * s), TOE[1]
        toe.prism([(0.04, SOLE), (0.04, y + 0.06), (-0.16, y + 0.17), (-0.42, y + 0.11), (-0.66, y - 0.03), (-0.66, SOLE)], -0.205, 0.205, "x", "paint", 0.018, m=m)
        toe.prism([(-0.20, y + 0.15), (-0.22, y + 0.20), (-0.42, y + 0.16), (-0.60, y + 0.05), (-0.60, y - 0.02)], -0.14, 0.14, "x", "paint2", 0.012, m=m)
        toe.prism([(-0.64, SOLE), (-0.64, y - 0.04), (-0.80, y - 0.07), (-1.00, SOLE + 0.03), (-1.00, SOLE)], -0.165, 0.165, "x", "steel", 0.010, m=m)
    return [as_drawn(q, ROOM) for q in (th, sh, ft, toe, pelvis())]


def pelvis():
    """From the midpoint between the hips (waist 0.5 above). A wedge keel under the nose, a cowl over each hip with bricks in front."""
    p = Part("PelvisShell")
    block(p, [(0.30, 0.34, -0.355, 0.355), (0.05, 0.40, -0.355, 0.355), (-0.26, 0.27, -0.33, 0.33)], 0.07, "dark", 0.0)
    column(p, [(0.12, -0.84), (0.31, -0.62), (0.31, -0.22)], [(0.40, 1, 0.88), (0.24, 1, 1), (-0.18, 0.95, 0.97), (-0.70, 0.62, 0.72)], c=0.018)
    p.slab(frame((0, 0.04, -0.835), *FRONT), 0.17, 0.34, 0.035, "paint2", cut=0.03)
    block(p, [(0.34, 0.24, 0.22, 0.46), (0.22, 0.28, 0.22, 0.54), (-0.08, 0.28, 0.22, 0.54), (-0.46, 0.17, 0.20, 0.36)], 0.06, c=0.016)
    p.vent(frame((0, 0.07, 0.54), *REAR), 0.30, 0.20, 3, 0.025, 0.02)
    for s in (1, -1):
        cowl = [(-0.56, 0.17), (-0.38, 0.420), (0.38, 0.420), (0.56, 0.17), (0.56, 0.00), (0.46, -0.16), (-0.46, -0.16), (-0.56, 0.00)]
        cuts = [((s * 1.08, 0.420, 0), (s * 0.55, 1.0, 0)), ((s * 1.08, 0, -0.56), (s * 0.45, 0, -1.0)), ((s * 1.08, 0, 0.56), (s * 0.45, 0, 1.0))]
        carve(p, cowl, *sorted((s * 0.33, s * 1.19)), "x", cuts, "paint", 0.016)
        bricks(p, frame((s * 0.70, 0.085, -0.56), *FRONT), 2, 1, 0.58, 0.17, 0.045)
        pad(p, frame((s * 0.70, 0.420, 0), *TOP), 0.46, 0.52, 0.020, "paint2", 0.05)
    return p

