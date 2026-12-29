"""TM-71 Anvil, the tankmech set (assault weight): an original design in the boxy military-walker manner the owner asked
for (2026-12-27; squared up on 12-28: "angular blocks, like a tank, not round like a balloon").

What makes it read as itself:
  plates    flat faces and straight edges. A shell is a box with its corners cut (block()). Nothing swells.
  size      the armour sets the outline, not the frame (owner, 2026-12-28: "bare frames may look smaller, but in armour they
            must be equal"). The same shells
            on every frame, and a shell grows only where a frame is too big for it (ROOM, ArmorFrameFit).
            Limbs, pods and fists follow the owner's picture, measured in metres off its two views (shin 1.26 x 1.65, thigh
            0.8-1.05, forearm 0.7, fist 0.74). The torso does not: it is as big as a seated pilot needs (ADR 0009).
  shoulder  the pale cheek is part of the TORSO: a slab on each side of the body that the shoulder axle runs through.
            Outside it the arm carries a square collar that hides the whole shoulder joint, and from the collar a box climbs
            to an outer face of four launcher doors.
  chest     a tank's bow: glacis plate, dark sight slot, a lower plate with cut corners falling back to the waist
  head      a low box sunk between collar blocks, a slot with one eye off centre
  limbs     boxes with one bevel at each end; the frame shows at the elbow, above the knee and at the ankle
  pelvis    a square keel, with a low sloping cowl over each hip
  foot      a block over the ankle and TWO prongs on a hinge of their own (ToeShell): the game bends them (FootToes)
  dark bands run round the shells; "71" is stencilled on the pods and shins

Body and head follow recipes.py: metres in Godot axes from the joint pivot (+X right, +Y up, -Z front), drawn round the
first torso; proportions.py refits them to ADR 0009. The limbs, pods and pelvis are drawn in TRUE metres, straight against
the frame's measured outline, and as_drawn() turns them into what proportions.refit() expects.
"""
import math

import bmesh
from mathutils import Matrix

from armor_kit import Part, frame
from limbs import FRONT, REAR, SIDE_R, SOLE, TOE, TOP, as_drawn, band, block, carve, hull, outer, pad, plate, scaled
from proportions import grow_head

NUMBER = "71"


# Room inside each shell's straight part, true metres (x, y, z from-to): 3 cm of wall off the drawing. The game grows a shell only on
# a frame that needs more (Part.fit_room). The pod's is round the shoulder ball, the pelvis's round the hip balls.
ROOM = {"pauldron_shell": ((-0.42, 0.42), (-0.15, 0.40), (-0.605, 0.605)),
        "UpperArmShell": ((-0.275, 0.275), (-0.74, -0.40), (-0.33, 0.38)), "ForearmShell": ((-0.315, 0.315), (-0.82, -0.08), (-0.375, 0.40)),
        "ThighShell": ((-0.395, 0.395), (-0.90, -0.28), (-0.50, 0.50)), "ShinShell": ((-0.504, 0.504), (-1.10, -0.24), (-0.69, 0.54)),
        "FootShell": ((-0.51, 0.51), (-0.40, -0.05), (0.0, 0.0)), "PelvisShell": ((0.0, 0.0), (-0.05, 0.40), (-0.515, 0.515))}


def helmet(p, lamp):
    """A low box, wider than tall, no neck. The eye sits off centre in a dark slot; the main team lamp (SideLamp) is on the
    left cheek and faces ahead."""
    z = -0.50
    block(p, [(1.13, 0.35, z - 0.30, z + 0.36), (1.03, 0.35, z - 0.26, z + 0.36)], 0.06, "paint2", 0.012)
    p.box(-0.28, 0.28, 1.12, 1.23, z - 0.24, z + 0.20, "dark", 0.0)
    p.prism([(z - 0.36, 1.215), (z + 0.32, 1.215), (z + 0.32, 1.35), (z - 0.10, 1.35), (z - 0.36, 1.275)], -0.35, 0.35, "x", "paint", 0.016)
    for s in (1, -1):
        p.box(*sorted((s * 0.24, s * 0.35)), 1.09, 1.23, z - 0.30, z + 0.16, "paint2", 0.012)
    p.cyl((0.09, 1.172, z - 0.23), (0.09, 1.172, z - 0.30), 0.050, n=12, mat="steel")
    p.cyl((0.09, 1.172, z - 0.27), (0.09, 1.172, z - 0.315), 0.036, n=12, mat="lens")
    p.box(-0.17, -0.03, 1.155, 1.19, z - 0.26, z - 0.20, "lens", 0.0)
    p.box(0.12, 0.27, 1.34, 1.43, z + 0.02, z + 0.22, "paint2", 0.012)  # periscope box
    p.box(0.145, 0.245, 1.36, 1.41, z + 0.0, z + 0.06, "dark", 0.0)
    p.cyl((-0.22, 1.33, z + 0.24), (-0.22, 1.74, z + 0.30), 0.011, 0.006, n=6)
    lamp.box(-0.330, -0.262, 1.125, 1.195, z - 0.325, z - 0.285, "lens", 0.006)


def head():
    p, lamp = Part("HeadShell"), Part("SideLampHead")
    helmet(p, lamp)
    for q in (p, lamp):
        bmesh.ops.transform(q.bm, matrix=Matrix.Translation((0, -0.536, 0.16)), verts=q.bm.verts)
    return [p, lamp]


def body():
    left, right, top_, waist = Part("BodySideL"), Part("BodySideR"), Part("BodyTop"), Part("BodyWaist")
    door, rear = Part("HatchFront"), Part("HatchRear")

    for s, sh in ((1, right), (-1, left)):
        def wall(poly, a, b, mat="paint", c=0.014):
            sh.prism(poly, *sorted((s * a, s * b)), "x", mat, c)
        # Flank: a flat wall, and under it a track-guard skirt set back a step.
        wall([(-1.20, 0.98), (1.24, 0.98), (1.24, -0.34), (0.96, -0.46), (-0.96, -0.46), (-1.20, -0.20)], 0.68, 0.80)
        wall([(-0.98, -0.42), (1.26, -0.30), (1.26, -0.74), (-0.80, -0.74)], 0.68, 0.735, "paint2", 0.012)
        # The cheek (owner, 2026-12-28): the pale slab beside the arm is the torso's own shoulder. Its outer face stays
        # inside 0.93 m, clear of the arm (ADR 0008).
        wall([(-0.74, 1.12), (-0.56, 1.34), (0.40, 1.34), (0.56, 1.16), (0.56, -0.08), (0.38, -0.34), (-0.52, -0.34), (-0.74, -0.06)],
             0.78, 1.20, "paint2", 0.016)
        wall([(-0.60, 1.02), (0.44, 1.02), (0.44, 0.02), (0.30, -0.16), (-0.44, -0.16), (-0.60, 0.02)], 1.18, 1.27, "paint", 0.012)
        sh.cyl((s * 1.20, 0.46, 0), (s * 1.285, 0.46, 0), 0.30, n=16, mat="dark", c=0.01)  # the axle's housing
        sh.vent(frame((s * 0.99, 0.62, -0.74), *FRONT), 0.20, 0.52, 5, 0.035, 0.025)
        sh.box(*sorted((s * 0.88, s * 1.10)), 0.02, 0.18, -0.775, -0.70, "paint", 0.012)
        plate(sh, frame((s * 0.99, 0.62, 0.56), *REAR), 0.26, 0.58, 0.03, "paint", 0.0, False)
        top = frame((s * 0.99, 1.34, -0.08), *TOP)
        sh.bolts(top, [(x, y) for x, y in ((-0.14, -0.36), (0.14, 0.36))], 0.018)
        # Behind the cheek: a radiator and a stowage plate on the flank.
        sh.vent(frame((s * 0.802, 0.40, 0.92), *outer(s)), 0.34, 0.50, 5, 0.035)
        plate(sh, frame((s * 0.80, 0.44, -0.97), *outer(s)), 0.30, 0.62, 0.03, "paint", 0.05)
        sh.box(*sorted((s * 0.73, s * 0.79)), -0.62, -0.50, 0.44, 1.08, "paint", 0.012)
        for z in (-0.40, 0.42):  # belly pistons: the narrow waist shows its works
            sh.piston((s * 0.70, -0.40, z), (s * 0.50, -0.90, z * 0.7), 0.045)

    # Roof and the collar blocks beside the head: straight boxes, so the head looks sunk.
    top_.box(-0.74, 0.74, 0.95, 1.04, -0.60, 1.22, "paint", 0.022)
    for s in (1, -1):
        top_.both([(-1.10, 0.98), (-1.10, 1.08), (-0.52, 1.30), (0.18, 1.30), (0.18, 0.98)], 0.46, 0.74, mat="paint", c=0.022) if s > 0 else None
        top_.bolts(frame((s * 0.60, 1.30, -0.16), *TOP), [(x, y) for x, y in ((-0.08, -0.20), (0.08, 0.20))], 0.016)
        plate(top_, frame((s * 0.50, 1.04, 0.80), *TOP), 0.36, 0.60, 0.035, "paint2", 0.04)
    top_.vent(frame((0, 1.04, 0.80), *TOP), 0.42, 0.60, 6, 0.05)
    head_lamp = Part("SideLampHead")
    before = [set(top_.bm.verts), set(head_lamp.bm.verts)]
    helmet(top_, head_lamp)
    grow_head((top_, head_lamp), before, (0, 1.02, -0.62), (1.45, 1.6, 1.7))

    waist.prism([(-0.40, -0.40), (0.40, -0.40), (0.46, -0.34), (0.46, 0.34), (0.40, 0.40), (-0.40, 0.40), (-0.46, 0.34), (-0.46, -0.34)],
                -0.96, -0.70, "y", "dark", 0.03)
    for y, w in ((-0.80, 0.52), (-0.89, 0.49)):
        waist.prism([(-w, -w), (w, -w), (w, w), (-w, w)], y - 0.025, y + 0.025, "y", "steel", 0.012)

    # Bow. Glacis: one flat plate from the roof down to the sight slot.
    door.prism([(-0.74, 0.86), (-0.74, 1.03), (-1.08, 1.03), (-1.90, 0.68), (-1.90, 0.57), (-1.20, 0.57)], -0.73, 0.73, "x", "paint", 0.014)
    door.box(-0.68, 0.68, 0.36, 0.60, -1.72, -1.20, "dark", 0.0)  # the slot
    for x, r in ((-0.24, 0.045), (0.24, 0.045), (0.0, 0.028)):
        door.cyl((x, 0.47, -1.70), (x, 0.47, -1.755), r, n=10, mat="lens")
    for s in (1, -1):  # posts at the slot's ends
        door.box(*sorted((s * 0.56, s * 0.73)), 0.34, 0.60, -1.78, -1.10, "paint2", 0.015)
    # Lower plate: upright, its corners cut, then sloping under to the waist. (Both corner faces are flat: parallel edges.)
    hull(door, [(s * x, y, z) for s in (1, -1) for x, y, z in (
        (0.73, 0.39, -1.02), (0.73, 0.39, -1.56), (0.50, 0.39, -1.92), (0.73, -0.02, -1.02), (0.73, -0.02, -1.56), (0.50, -0.02, -1.92),
        (0.66, -0.72, -0.84), (0.66, -0.72, -1.00), (0.46, -0.72, -1.313))], "paint", 0.014)
    plate(door, frame((0, 0.19, -1.92), *FRONT), 0.76, 0.28, 0.045, "paint2", 0.04)
    n = (0, 0.70, -0.607)  # up along the sloping plate
    plate(door, frame((0, -0.34, -1.643), (-1, 0, 0), n), 0.56, 0.50, 0.04, "paint", 0.06)
    door.slab(frame((0.0, -0.34, -1.690), (-1, 0, 0), n), 0.20, 0.26, 0.02, "ochre", cut=0.0)
    for s in (1, -1):
        door.box(*sorted((s * 0.40, s * 0.48)), -0.66, -0.52, -1.46, -1.20, "steel", 0.010)  # tow hooks
        door.bolts(frame((s * 0.52, 0.855, -1.49), (-1, 0, 0), (0, 0.35, 0.82)), [(0, -0.24), (0, 0.24)], 0.020)
        plate(door, frame((s * 0.24, 0.855, -1.49), (-1, 0, 0), (0, 0.35, 0.82)), 0.36, 0.44, 0.03, "paint", 0.0, False)

    # Power pack at the rear (the hatch): a square box, a radiator, two stacks up its corners.
    rear.prism([(1.28, -0.60), (1.54, -0.60), (1.66, -0.44), (1.66, 0.70), (1.46, 0.98), (1.28, 0.98)], -0.62, 0.62, "x", "paint", 0.030)
    rear.vent(frame((0, 0.22, 1.66), *REAR), 0.62, 0.56, 6, 0.05)
    for s in (1, -1):
        rear.box(*sorted((s * 0.44, s * 0.72)), -0.34, 0.54, 1.34, 1.76, "paint2", 0.030)
        rear.box(*sorted((s * 0.46, s * 0.60)), 0.52, 1.12, 1.44, 1.60, "steel", 0.015)
        rear.box(*sorted((s * 0.445, s * 0.615)), 1.06, 1.18, 1.425, 1.615, "dark", 0.0)
        rear.handle(frame((s * 0.58, 0.08, 1.76), *REAR), 0.16, 0.05)
    rear.text(NUMBER, frame((0, -0.28, 1.66), *REAR), 0.18)
    return [left, right, top_, waist, door, rear, head_lamp]


def arm(side):
    # Pod: a long box that climbs away from the torso, its ends cut, out of a square collar round the shoulder joint.
    pod = Part("pauldron_shell", side)
    z1 = 0.60
    bar = [(-0.34, 0.16), (-0.34, 0.79), (-0.25, 0.882), (1.16, 1.174), (1.245, 1.114), (1.305, 0.57), (1.205, 0.45), (0.42, 0.22)]
    pod.prism(bar, -z1, z1, "z", "paint", 0.016)
    # The collar hides the joint (owner, 2026-12-28): the thickest frame's shoulder ball is 0.41 m, the arm comes out underneath.
    c = Matrix.Translation((0.05, 0, 0))
    block(pod, [(0.82, 0.42, -0.58, 0.58), (0.74, 0.45, -0.635, 0.635), (0.02, 0.45, -0.635, 0.635), (-0.36, 0.40, -0.50, 0.50)], 0.08, "paint", 0.016, c)
    pod.box(-0.62, -0.38, -0.16, 0.58, -0.36, 0.36, "dark", 0.015)  # toward the cheek: the axle's housing
    # Outer end: a frame and four launcher doors, square to the bar.
    e = frame((1.272, 0.842, 0.0), SIDE_R, (-0.06, 0.544, 0))
    pod.prism([(-0.53, -0.235), (0.53, -0.235), (0.53, 0.235), (-0.53, 0.235)], -0.06, 0.030, "z", "dark", 0.0, m=e)
    for x in (-0.252, 0.252):
        for y in (-0.113, 0.113):
            f = e @ Matrix.Translation((x, y, 0.030))
            pod.slab(f, 0.466, 0.200, 0.040, "paint", cut=0.0, c=0.012)
            pod.prism([(-0.09, -0.011), (0.09, -0.011), (0.09, 0.011), (-0.09, 0.011)], 0.035, 0.055, "z", "steel", 0.0, m=f @ Matrix.Translation((0, -0.045, 0)))
    # Front and rear walls: a thick plate and the number on the bar, a small plate low on the collar.
    up = (-0.207, 0.978, 0)
    for zf in (-1, 1):
        f = frame((0.88, 0.775, zf * z1), (zf, zf * 0.2115, 0), up)
        plate(pod, f, 0.58, 0.46, 0.036, "paint", 0.05)
        h = frame((side * 0.88, 0.775, zf * (z1 + 0.040)), (zf, zf * 0.2115 * side, 0), (-0.207 * side, 0.978, 0))
        pod.text(NUMBER, h, 0.29)
        plate(pod, frame((0.05, 0.38, zf * 0.635), (zf, 0, 0), (0, 1, 0)), 0.54, 0.46, 0.030, "paint2", 0.05)
    deck = frame((0.62, 1.062, 0), (0.978, 0.207, 0), (0, 0, -1))
    plate(pod, deck, 0.60, 0.88, 0.032, "paint2", 0.06)
    pod.slab(frame((0.62, 1.092, 0), (0.978, 0.207, 0), (0, 0, -1)), 0.14, 0.88, 0.016, "ochre", c=0.0)
    pod.handle(frame((0.04, 0.942, 0), (0, 0, 1), (-0.978, -0.207, 0)), 0.30, 0.05, 0.014)
    for z in (-0.31, 0.31):
        pod.piston((0.47, 0.05, z), (1.00, 0.44, z), 0.045)

    # Upper arm: a square sleeve from under the collar, bare at the elbow.
    up_ = Part("UpperArmShell", side)
    block(up_, [(-0.24, 0.290, -0.330, 0.390), (-0.34, 0.305, -0.360, 0.410), (-0.74, 0.305, -0.360, 0.410), (-0.90, 0.250, -0.290, 0.395)], 0.05, c=0.014)
    plate(up_, frame((0.305, -0.55, 0.025), *outer(1)), 0.50, 0.28, 0.028, "paint2", 0.03)
    up_.slab(frame((0, -0.55, -0.360), *FRONT), 0.38, 0.25, 0.022, "paint", cut=0.0)

    # Forearm: a square box, and a flat guard plate outside it that runs past the elbow and the wrist.
    lo = Part("ForearmShell", side)
    block(lo, [(0.05, 0.275, -0.320, 0.360), (-0.08, 0.345, -0.405, 0.430), (-0.82, 0.345, -0.405, 0.430), (-1.02, 0.326, -0.340, 0.400)], 0.05, c=0.014)
    band(lo, -0.79, 0.055, 0.351, -0.411, 0.436, 0.05)
    lo.prism([(-0.35, 0.20), (0.24, 0.20), (0.43, 0.02), (0.43, -0.98), (0.31, -1.15), (-0.32, -1.15), (-0.44, -1.00), (-0.44, 0.09)], 0.310, 0.392, "x", "paint", 0.014)
    plate(lo, frame((0.392, -0.40, 0.0), *outer(1)), 0.60, 0.62, 0.028, "paint2", 0.06)
    lo.slab(frame((0.392, -0.86, 0.0), *outer(1)), 0.46, 0.080, 0.014, "ochre", c=0.0)
    plate(lo, frame((0, -0.42, -0.405), *FRONT), 0.42, 0.42, 0.030, "paint", 0.03)
    lo.vent(frame((0, -0.42, 0.430), *REAR), 0.34, 0.30, 4, 0.03, 0.02)
    lo.box(-0.318, 0.318, -1.18, -0.98, -0.320, 0.330, "dark", 0.02)  # wrist cuff
    return [as_drawn(q, ROOM) for q in (pod, up_, lo)]


def leg():
    # Thigh: a square box, cut off short; the frame and its pistons show from there to the knee.
    th = Part("ThighShell")
    block(th, [(0.09, 0.330, -0.360, 0.360), (-0.16, 0.425, -0.530, 0.530), (-0.90, 0.425, -0.530, 0.530), (-1.08, 0.390, -0.430, 0.495)], 0.06, c=0.016)
    band(th, -0.865, 0.055, 0.431, -0.536, 0.536, 0.06)
    plate(th, frame((0, -0.49, -0.530), *FRONT), 0.60, 0.54, 0.045, "paint2", 0.05, False)
    for s in (1, -1):
        plate(th, frame((s * 0.425, -0.49, 0.0), *outer(s)), 0.76, 0.52, 0.032, "paint", 0.06, False)
        th.slab(frame((s * 0.457, -0.36, 0.0), *outer(s)), 0.74, 0.065, 0.010, "ochre", c=0.0)
        th.piston((s * 0.17, -0.96, 0.48), (s * 0.13, -1.50, 0.38), 0.050)
    th.vent(frame((0, -0.52, 0.530), *REAR), 0.40, 0.32, 3, 0.03, 0.02)

    # Shin: a tall box from under the knee to over the ankle, straight walls, one bevel at each end.
    sh = Part("ShinShell")
    block(sh, [(-0.15, 0.42, -0.56, 0.44), (-0.19, 0.42, -0.58, 0.46), (-0.90, 0.42, -0.58, 0.46), (-1.09, 0.34, -0.44, 0.37)], 0.06, c=0.014)
    band(sh, -0.83, 0.055, 0.427, -0.587, 0.467, 0.06)
    # Knee guard: a square plate standing off the shell and rising over the joint.
    sh.prism([(-0.36, 0.34), (-0.56, 0.24), (-0.74, -0.06), (-0.74, -0.44), (-0.62, -0.60), (-0.54, -0.60), (-0.54, -0.10), (-0.36, 0.10)],
             -0.27, 0.27, "x", "paint", 0.022)
    plate(sh, frame((0, -0.25, -0.74), *FRONT), 0.38, 0.28, 0.035, "paint2", 0.0, False)
    for s in (1, -1):
        sh.box(*sorted((s * 0.20, s * 0.32)), -0.17, 0.17, -0.20, 0.16, "paint2", 0.030)  # square knee caps
        sh.cyl((s * 0.31, 0, -0.02), (s * 0.36, 0, -0.02), 0.11, n=12, mat="steel", c=0.01)
        plate(sh, frame((s * 0.42, -0.52, -0.06), *outer(s)), 0.72, 0.42, 0.032, "paint", 0.06, False)
        sh.text(NUMBER, frame((s * 0.455, -0.52, -0.06), *outer(s)), 0.24)
        sh.piston((s * 0.17, -0.94, 0.40), (s * 0.15, -1.24, 0.28), 0.045)
    sh.vent(frame((0, -0.52, 0.46), *REAR), 0.42, 0.36, 4, 0.04)

    # Foot: a stepped block over the ankle, ending at the toe hinge, and a square heel.
    ft = Part("FootShell")
    sole, (zt, yt) = SOLE * 0.8, (q * 0.8 for q in TOE)
    block(ft, [(0.15, 0.24, -0.17, 0.22), (0.05, 0.36, -0.22, 0.36), (sole + 0.06, 0.40, -0.26, 0.42), (sole, 0.38, -0.25, 0.40)], 0.06, c=0.018)
    band(ft, -0.17, 0.035, 0.392, -0.25, 0.402, 0.06)
    # Instep guard over the hinge. Nothing of this block reaches past the hinge: the foot rolls on its ball.
    ft.prism([(-0.13, 0.14), (-0.19, 0.14), (-0.272, 0.02), (-0.272, -0.15), (-0.20, -0.15)], -0.345, 0.345, "x", "paint2", 0.014)
    for s in (1, -1):
        plate(ft, frame((s * 0.385, -0.09, 0.10), *outer(s)), 0.34, 0.16, 0.03, "paint2", 0.0, False)
        ft.cyl((s * 0.36, yt, zt), (s * 0.455, yt, zt), 0.105, n=12, mat="steel", c=0.01)  # hinge caps
    ft.prism([(0.38, sole), (0.74, sole), (0.74, sole + 0.09), (0.60, -0.14), (0.38, -0.08)], -0.22, 0.22, "x", "paint", 0.018)
    ft.box(-0.10, 0.10, sole, sole + 0.10, 0.72, 0.82, "steel", 0.012)

    # Toes: two square prongs on the hinge drum, drawn flat on the ground.
    toe = Part("ToeShell")
    toe.cyl((-0.46, yt, zt), (0.36, yt, zt), 0.085, n=14, mat="dark")
    for s in (1, -1):
        m = Matrix.Translation((s * 0.20, 0, zt)) @ Matrix.Rotation(math.radians(-7 * s), 4, "Y")
        # (z from the hinge, y)
        toe.prism([(0.02, sole), (0.02, yt + 0.05), (-0.13, yt + 0.12), (-0.38, yt + 0.09), (-0.61, yt - 0.02), (-0.61, sole)], -0.150, 0.150, "x", "paint", 0.018, m=m)
        toe.prism([(-0.20, yt + 0.10), (-0.20, yt + 0.145), (-0.38, yt + 0.125), (-0.56, yt + 0.035), (-0.56, yt - 0.01)], -0.095, 0.095, "x", "paint2", 0.010, m=m)
        toe.prism([(-0.60, sole), (-0.60, yt - 0.035), (-0.90, sole + 0.035), (-0.90, sole)], -0.120, 0.120, "x", "steel", 0.010, m=m)
    scaled(sh, 1.27, 1.25, 1.24)
    for q in (ft, toe):
        scaled(q, 1.35, 1.25, 1.25)
    return [as_drawn(q, ROOM) for q in (th, sh, ft, toe, pelvis())]


def pelvis():
    """From the midpoint between the hips (waist 0.5 above; the frame's axle housing is 0.30 deep and 0.45 tall). A keel in
    front that slopes back to the crotch, a block behind, and a low cowl over each hip."""
    p = Part("PelvisShell")
    block(p, [(0.30, 0.34, -0.355, 0.355), (0.05, 0.40, -0.355, 0.355), (-0.26, 0.27, -0.33, 0.33)], 0.07, "dark", 0.016)
    # Keel.
    block(p, [(0.40, 0.300, -0.66, -0.24), (0.33, 0.330, -0.74, -0.24), (-0.14, 0.330, -0.74, -0.24), (-0.42, 0.240, -0.64, -0.22), (-0.64, 0.210, -0.56, -0.20)], 0.06, c=0.014)
    plate(p, frame((0, 0.09, -0.74), *FRONT), 0.42, 0.34, 0.040, "paint2", 0.04, False)
    p.slab(frame((0, 0.09, -0.780), *FRONT), 0.14, 0.17, 0.014, "ochre", c=0.0)
    block(p, [(0.34, 0.200, 0.22, 0.42), (0.24, 0.250, 0.22, 0.47), (-0.06, 0.250, 0.22, 0.47), (-0.42, 0.150, 0.20, 0.33)], 0.06, c=0.014)
    p.vent(frame((0, 0.09, 0.47), *REAR), 0.28, 0.18, 3, 0.022, 0.018)
    # Hip cowls: a cut-cornered cover close round each axle drum (0.38 m), low enough for the torso to turn over it (6 cm under the waist), its outer end and lower edges sloping to the joint.
    for s in (1, -1):
        cowl = [(-0.535, 0.17), (-0.36, 0.420), (0.36, 0.420), (0.535, 0.17), (0.535, 0.02), (0.44, -0.12), (-0.44, -0.12), (-0.535, 0.02)]
        cuts = [((s * 1.04, 0.420, 0), (s * 0.55, 1.0, 0)), ((s * 1.04, 0, -0.535), (s * 0.45, 0, -1.0)), ((s * 1.04, 0, 0.535), (s * 0.45, 0, 1.0))]
        carve(p, cowl, *sorted((s * 0.33, s * 1.16)), "x", cuts, "paint", 0.014)
        pad(p, frame((s * 0.70, 0.110, -0.535), *FRONT), 0.44, 0.16, 0.020, "paint2", 0.03, False)
        pad(p, frame((s * 0.70, 0.420, 0), *TOP), 0.46, 0.50, 0.020, "paint2", 0.05)
    return p
