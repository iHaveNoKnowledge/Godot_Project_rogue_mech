"""WA-38 Drover, the line set (redrawn 2026-12-29 to the size rule of ADR 0015, limbs.py).

What makes it read as itself:
  windows   each limb wears a front shell and a back shell; between them a strip of the frame shows, held by two straps
  shield    the shoulder is a bent plate standing off the joint's cover, smoke dischargers behind its top edge
  grille    the big radiator in the chest, repeated small on the forearm and the calf
  ochre     one work-worn tab on each limb; "38" is stencilled on the shields
Lighter than Bulwark, heavier than Sentry. Body and head come from recipes.py, with the torso's own shoulder plates added.
Limbs, pods and pelvis: true metres from the joint pivot (+X right / outward, +Y up, -Z front)."""
from mathutils import Matrix

import recipes
from armor_kit import Part, frame
from limbs import FRONT, REAR, SIDE_R, SOLE, TOE, TOP, as_drawn, block, carve, column, hinge, knee, outer, pad, plate, prong

NUMBER = "38"
ROOM = {"pauldron_shell": ((-0.41, 0.41), (-0.15, 0.36), (-0.52, 0.52)),
        "UpperArmShell": ((-0.265, 0.265), (-0.74, -0.40), (-0.30, 0.32)), "ForearmShell": ((-0.295, 0.295), (-0.80, -0.10), (-0.32, 0.36)),
        "ThighShell": ((-0.385, 0.385), (-0.90, -0.28), (-0.42, 0.42)), "ShinShell": ((-0.43, 0.43), (-1.05, -0.32), (-0.52, 0.46)),
        "FootShell": ((-0.46, 0.46), (-0.40, -0.05), (0.0, 0.0)), "PelvisShell": ((0.0, 0.0), (-0.05, 0.40), (-0.50, 0.50))}
T = 0.055  # how thick the shells are


def window(p, x, y0, y1, zf, zb, z0, z1, cut=0.12, c=0.014):
    """A front shell and a back shell of a limb `x` half wide, from height y0 down to y1, open at both sides from z0 to z1.
    Each is a bent plate: a face, two cut corners and two short sides."""
    for z, w, d in ((zf, z0, 1), (zb, z1, -1)):
        # the outline of the bent plate in plan (x, z), outside then inside
        out = [(-x, w), (-x, z + d * cut), (-x + cut, z), (x - cut, z), (x, z + d * cut), (x, w)]
        k = T * 0.45
        inn = [(x - T, w), (x - T, z + d * (cut + k)), (x - cut - k, z + d * T), (-x + cut + k, z + d * T), (-x + T, z + d * (cut + k)), (-x + T, w)]
        p.prism(out + inn, y1, y0, "y", "paint", c)


def straps(p, x, ys, z0, z1, h=0.075, sides=(1, -1), bolts=False):
    """The straps that carry the back shell on the front one, across the window."""
    for y in ys:
        for s in sides:
            p.box(*sorted((s * (x - 0.040), s * (x - 0.008))), y - h / 2, y + h / 2, z0 - 0.03, z1 + 0.03, "paint2", 0.0)
            if bolts:
                p.bolts(frame((s * x, y, 0), *outer(s)), [(-s * z, 0) for z in (z0 - 0.05, z1 + 0.05)], 0.018)


def head():
    return recipes.head("drover")


def body():
    parts = recipes.body("drover")
    by = {q.name: q for q in parts}
    for s, sh in ((1, by["BodySideR"]), (-1, by["BodySideL"])):
        # The torso's own shoulder: an upright plate with cut corners on a dark block, the axle runs through it.
        def wall(poly, a, b, mat="paint", c=0.016):
            sh.prism(poly, *sorted((s * a, s * b)), "x", mat, c)
        wall([(-0.52, 0.94), (0.40, 0.94), (0.40, -0.12), (-0.52, -0.12)], 0.74, 1.00, "dark", 0.0)
        wall([(-0.72, 0.84), (-0.48, 1.18), (0.36, 1.18), (0.56, 0.98), (0.56, 0.00), (0.32, -0.30), (-0.48, -0.30), (-0.72, 0.02)], 1.00, 1.14)
        sh.cyl((s * 1.13, 0.46, 0), (s * 1.22, 0.46, 0), 0.27, n=14, mat="dark", c=0.01)
        sh.slab(frame((s * 1.14, 0.98, -0.06), *outer(s)), 0.52, 0.18, 0.026, "paint2", cut=0.03)
        sh.slab(frame((s * 0.87, 0.42, -0.52), *FRONT), 0.18, 0.80, 0.03, "paint2", cut=0.03)
    return parts


def arm(side):
    pod = Part("pauldron_shell", side)
    # The joint's cover: a square block, the arm comes out underneath.
    block(pod, [(0.62, 0.36, -0.44, 0.44), (0.48, 0.44, -0.55, 0.55), (-0.10, 0.44, -0.55, 0.55), (-0.32, 0.38, -0.44, 0.44)], 0.09, "paint2", 0.018)
    pod.box(-0.60, -0.38, -0.14, 0.50, -0.32, 0.32, "dark", 0.0)  # toward the torso: the axle's housing
    for d in (-1, 1):
        plate(pod, frame((0.0, 0.19, d * 0.55), (d, 0, 0), (0, 1, 0)), 0.56, 0.44, 0.035, "paint", 0.05)
    # Shield: a bent plate in three flats, standing off the cover on two arms.
    sh = [(0.24, 1.00), (0.70, 0.98), (1.02, 0.66), (1.12, 0.12), (1.00, -0.42), (0.90, -0.40), (1.01, 0.12), (0.93, 0.60), (0.66, 0.88), (0.26, 0.90)]
    pod.prism(sh, -0.68, 0.68, "z", "paint", 0.020)
    for z in (-0.30, 0.30):
        pod.box(0.40, 1.04, 0.06, 0.24, z - 0.07, z + 0.07, "dark", 0.0)
        pod.box(0.28, 0.40, 0.56, 0.93, z - 0.07, z + 0.07, "dark", 0.0)
    up = (-0.10, 0.54, 0)
    pod.slab(frame((1.07, 0.39, 0), SIDE_R, up), 0.96, 0.40, 0.035, "paint", cut=0.07)
    pod.text(NUMBER, frame((side * 1.107, 0.395, 0), (0, 0, -side), (-side * 0.10, 0.54, 0)), 0.36)
    lowr = frame((1.06, -0.15, 0), SIDE_R, (0.12, 0.54, 0))
    pod.slab(lowr, 1.06, 0.34, 0.035, "paint2", cut=0.06)
    pod.bolts(lowr @ Matrix.Translation((0, 0, 0.035)), [(x, y) for x in (-0.44, 0.44) for y in (-0.10, 0.10)], 0.022)
    pod.slab(frame((0.86, 0.82, 0), SIDE_R, (-0.32, 0.32, 0)), 0.40, 0.24, 0.026, "ochre", cut=0.03)
    # Smoke dischargers on the cover, looking over the shield's front edge.
    pod.box(-0.26, 0.24, 0.60, 0.72, -0.40, -0.02, "paint", 0.018)
    for i in range(3):
        x = -0.17 + i * 0.16
        pod.cyl((x, 0.66, -0.26), (x, 0.90, -0.52), 0.064, n=9, mat="dark")

    # Upper arm: front and back shells, a strap on each side.
    up_ = Part("UpperArmShell", side)
    window(up_, 0.305, -0.24, -0.88, -0.35, 0.37, -0.10, 0.16, 0.09)
    straps(up_, 0.305, (-0.42, -0.72), -0.10, 0.16, bolts=True)
    up_.slab(frame((0, -0.56, -0.35), *FRONT), 0.34, 0.34, 0.026, "paint2", cut=0.04)

    # Forearm: the same, with a tall guard outside; the frame shows along the inner side.
    lo = Part("ForearmShell", side)
    window(lo, 0.335, 0.02, -1.00, -0.40, 0.42, -0.06, 0.16, 0.10)
    straps(lo, 0.335, (-0.20, -0.74), -0.06, 0.16, sides=(-1,), bolts=True)
    lo.prism([(-0.34, -1.12), (0.16, -1.12), (0.42, -0.84), (0.46, -0.10), (0.30, 0.26), (0.00, 0.34), (-0.26, 0.22), (-0.44, -0.10), (-0.44, -0.96)], 0.31, 0.40, "x", "paint", 0.020)
    g = frame((0.40, -0.44, 0.0), *outer(1))
    lo.slab(g, 0.60, 0.72, 0.030, "paint2", cut=0.10)
    lo.slab(g @ Matrix.Translation((0, -0.10, 0.030)), 0.36, 0.30, 0.018, "ochre", cut=0.04)
    lo.bolts(g, [(x, y) for x in (-0.36, 0.36) for y in (-0.30, 0.34)], 0.022)
    lo.vent(frame((0, -0.44, -0.40), *FRONT), 0.30, 0.42, 5, 0.035, 0.024)
    lo.box(-0.30, 0.30, -1.18, -0.94, -0.30, 0.31, "dark", 0.02)  # wrist cuff
    return [as_drawn(q, ROOM) for q in (pod, up_, lo)]


def leg():
    th = Part("ThighShell")
    # Over the joint a closed collar, below it the two shells.
    column(th, [(0.26, -0.48), (0.39, -0.34), (0.39, 0.34), (0.26, 0.46)], [(0.09, 0.82, 0.76), (-0.10, 1.02, 1.02), (-0.24, 1.02, 1.02)], c=0.018)
    window(th, 0.42, -0.20, -1.08, -0.53, 0.50, -0.14, 0.20, 0.14)
    straps(th, 0.42, (-0.46, -0.84), -0.14, 0.20, 0.09)
    f = frame((0, -0.60, -0.53), *FRONT)
    th.slab(f, 0.46, 0.60, 0.040, "paint2", cut=0.07)
    th.slab(f @ Matrix.Translation((0, 0.10, 0.040)), 0.26, 0.20, 0.018, "ochre", 0.0, 0.03)
    th.bolts(f @ Matrix.Translation((0, 0, 0.040)), [(x, y) for x in (-0.16, 0.16) for y in (-0.22, 0.24)], 0.020)
    th.vent(frame((0, -0.58, 0.50), *REAR), 0.40, 0.42, 5, 0.035, 0.022)
    for s in (1, -1):
        th.piston((s * 0.17, -0.98, 0.42), (s * 0.13, -1.50, 0.36), 0.050)

    # Shin: a kite plate in front that rises over the knee, a calf shell behind, the frame between them.
    sh = Part("ShinShell")
    window(sh, 0.475, -0.20, -1.26, -0.62, 0.50, -0.10, 0.18, 0.16, 0.018)
    straps(sh, 0.475, (-0.50, -0.96), -0.10, 0.18, 0.10)
    carve(sh, [(-0.27, 0.40), (0.27, 0.40), (0.42, 0.04), (0.38, -0.62), (0.20, -1.22), (-0.20, -1.22), (-0.38, -0.62), (-0.42, 0.04)], -0.86, -0.58, "z",
          [((0, 0.14, -0.86), (0, 0.55, -1.0)), ((0, -0.70, -0.86), (0, -0.30, -1.0)), ((0.24, 0, -0.86), (0.75, 0, -1.0)), ((-0.24, 0, -0.86), (-0.75, 0, -1.0))], "paint", 0.018)
    sh.box(-0.26, 0.26, 0.02, 0.32, -0.62, -0.46, "dark", 0.0)
    sh.slab(frame((0, -0.27, -0.858), *FRONT), 0.34, 0.60, 0.034, "paint2", cut=0.06)
    sh.slab(frame((0, -0.18, -0.890), *FRONT), 0.18, 0.26, 0.018, "ochre", 0.0, 0.03)
    knee(sh, 0.24, 0.40, 0.19, 0.05)
    for s in (1, -1):  # side wings of the calf, sloping to the ankle
        sh.prism([(0.16, -0.26), (0.44, -0.26), (0.54, -0.44), (0.46, -1.00), (0.30, -1.16), (0.16, -1.16)], *sorted((s * 0.465, s * 0.53)), "x", "paint", 0.016)
        sh.prism([(-0.50, -0.34), (-0.12, -0.34), (-0.12, -1.06), (-0.30, -1.14), (-0.50, -0.96)], *sorted((s * 0.465, s * 0.52)), "x", "paint2", 0.014)
        sh.piston((s * 0.16, -1.02, 0.42), (s * 0.15, -1.46, 0.28), 0.05)
    sh.vent(frame((0, -0.62, 0.50), *REAR), 0.44, 0.44, 5, 0.045)

    ft, toe = Part("FootShell"), Part("ToeShell")
    column(ft, [(0.34, -0.30), (0.48, -0.18), (0.48, 0.38), (0.34, 0.52)], [(0.12, 0.64, 0.58), (0.00, 0.94, 0.92), (SOLE + 0.07, 1, 1), (SOLE, 0.95, 0.96)], c=0.016)
    for s in (1, -1):
        plate(ft, frame((s * 0.48, -0.21, 0.12), *outer(s)), 0.36, 0.20, 0.030, "paint2", 0.03, False)
    ft.prism([(0.46, SOLE), (0.90, SOLE), (0.90, SOLE + 0.10), (0.70, -0.20), (0.46, -0.12)], -0.20, 0.20, "x", "paint", 0.016)
    hinge(ft, toe, 0.44, 0.12)
    toe.prism([(-0.30, SOLE + 0.05), (-0.30, -0.10), (-0.40, -0.08), (-0.58, -0.18), (-0.62, SOLE + 0.05)], -0.36, 0.36, "x", "paint2", 0.016)
    for s in (1, -1):
        m, y = prong(s * 0.24, -8 * s), TOE[1]
        toe.prism([(0.03, SOLE), (0.03, y + 0.05), (-0.18, y + 0.13), (-0.46, y + 0.08), (-0.74, SOLE + 0.09), (-0.74, SOLE)], -0.165, 0.165, "x", "paint", 0.016, m=m)
        toe.slab(m @ frame((0, y + 0.107, -0.32), (1, 0, 0), (0, -0.05, -0.28)), 0.20, 0.20, 0.024, "paint2", 0.0, 0.03)
        toe.prism([(-0.72, SOLE), (-0.72, SOLE + 0.09), (-1.03, SOLE + 0.02), (-1.03, SOLE)], -0.13, 0.13, "x", "steel", 0.0, m=m)
    return [as_drawn(q, ROOM) for q in (th, sh, ft, toe, pelvis())]


def pelvis():
    """From the midpoint between the hips (waist 0.5 above). A flat apron with a step, a tool box behind, a cowl over each hip."""
    p = Part("PelvisShell")
    block(p, [(0.30, 0.34, -0.355, 0.355), (0.05, 0.40, -0.355, 0.355), (-0.26, 0.27, -0.33, 0.33)], 0.07, "dark", 0.0)
    block(p, [(0.39, 0.29, -0.60, -0.24), (0.30, 0.31, -0.68, -0.24), (-0.10, 0.31, -0.68, -0.24), (-0.58, 0.22, -0.56, -0.24)], 0.07, c=0.016)
    p.slab(frame((0, 0.10, -0.68), *FRONT), 0.40, 0.30, 0.035, "ochre", cut=0.05)
    p.box(-0.29, 0.29, -0.34, 0.32, 0.26, 0.56, "paint", 0.030)
    p.handle(frame((0, 0.05, 0.56), *REAR), 0.26, 0.05, 0.014)
    for s in (1, -1):
        cowl = [(-0.53, 0.15), (-0.36, 0.420), (0.36, 0.420), (0.53, 0.15), (0.53, 0.02), (0.42, -0.10), (-0.42, -0.10), (-0.53, 0.02)]
        cuts = [((s * 1.02, 0.420, 0), (s * 0.60, 1.0, 0)), ((s * 1.02, 0, -0.53), (s * 0.50, 0, -1.0)), ((s * 1.02, 0, 0.53), (s * 0.50, 0, 1.0))]
        carve(p, cowl, *sorted((s * 0.34, s * 1.14)), "x", cuts, "paint", 0.016)
        plate(p, frame((s * 0.68, 0.085, -0.53), *FRONT), 0.46, 0.15, 0.030, "paint2", 0.03, False)
        pad(p, frame((s * 0.70, 0.420, 0), *TOP), 0.40, 0.46, 0.020, "paint2", 0.05)
    return p
