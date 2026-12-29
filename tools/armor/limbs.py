"""What every armour set's limbs share: the size rule (ADR 0015), the joints' places and the plate shapes.

The arms, legs, pods and pelvis are drawn in TRUE metres, Godot axes, from the joint pivot. The set's drawing is its size: the same
on every frame. ROOM (one table per set) gives the room inside each shell's straight part as ((x from, to), (y), (z)); the
game grows a shell only on a frame that needs more. as_drawn() turns true metres into what proportions.refit() expects.
The frame shows on purpose at the joints and through the windows a set leaves; it never comes through a plate."""
import math

import bmesh
from mathutils import Matrix, Vector

import arm_length
from armor_kit import Part
from proportions import HIP, POD

FRONT = ((-1, 0, 0), (0, 1, 0))
REAR = ((1, 0, 0), (0, 1, 0))
TOP = ((1, 0, 0), (0, 0, -1))
SIDE_R = (0, 0, -1)
SOLE = -0.4625  # the frame's sole under the ankle
TOE = (-0.31, -0.31)  # (z, y) of the toe hinge: FootToes.HINGE
DRAWN_AT = 0.8  # build_armor.LIMB_DRAWN_AT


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


def as_drawn(part, room):
    """True metres -> the units proportions.refit() maps back: limbs at DRAWN_AT, arms before they were slimmed and lengthened."""
    band = {"UpperArmShell": arm_length.UPPER, "ForearmShell": arm_length.LOWER}.get(part.name)
    unit = arm_length.LIMB_WORLD_SCALE
    for v in part.bm.verts:
        x, y, z = v.co
        if part.name == "PelvisShell":
            v.co = (x / HIP, y, z)
        elif part.name == "pauldron_shell":
            v.co = Vector((x, y, z)) * (DRAWN_AT / POD)
        elif band:
            top, bottom, add = (q * unit for q in band)
            if y <= bottom - add:
                y += add
            elif y < top:
                y = top + (y - top) * (top - bottom) / (top - bottom + add)
            v.co = (x * DRAWN_AT / arm_length.ARM_WIDTH, y * DRAWN_AT, z * DRAWN_AT / arm_length.ARM_WIDTH)
        else:
            v.co = Vector((x, y, z)) * DRAWN_AT
    if part.name in room:
        span = room[part.name]
        part.fit_room = (tuple((a + b) / 2 for a, b in span), tuple(max((b - a) / 2, 1e-5) for a, b in span))
    return part


def outer(s):
    return ((0, 0, -s), (0, 1, 0))


def block(p, levels, cut=0.07, mat="paint", c=0.018, m=None):
    """A box with cut corners through level outlines (y, half width, front z, back z), top to bottom. The same cut at every
    level keeps each corner face flat."""
    pts = []
    for y, x, zf, zb in levels:
        for s in (1, -1):
            pts += [(s * x, y, zf + cut), (s * (x - cut), y, zf), (s * x, y, zb - cut), (s * (x - cut), y, zb)]
    hull(p, [tuple(m @ Vector(q)) for q in pts] if m else pts, mat, c)


def column(p, plan, levels, mat="paint", c=0.016, sides=(1, -1)):
    """A shell that keeps one outline over its height: `plan` is the +X half of it, (x, z) from front to back, scaled at each
    level (y, scale x, scale z). Every wall stays flat."""
    hull(p, [(s * x * kx, y, z * kz) for y, kx, kz in levels for x, z in plan for s in sides], mat, c)


def band(p, y, h, x, zf, zb, cut=0.07, mat="dark"):
    """A dark band round a block at height y."""
    block(p, [(y + h / 2, x, zf, zb), (y - h / 2, x, zf, zb)], cut, mat, 0.0)


def plate(p, f, w, h, t, mat="paint", cut=0.05, bolts=True, r=0.015):
    """Bolt-on armour: a thick flat plate with cut corners and a bolt near each."""
    p.slab(f, w, h, t, mat, cut=cut)
    if bolts:
        g = f @ Matrix.Translation((0, 0, t))
        p.bolts(g, [(x * (w / 2 - 0.045), y * (h / 2 - 0.045 - cut * 0.4)) for x in (-1, 1) for y in (-1, 1)], r)


def pad(p, f, w, h, t, mat="paint2", cut=0.05, bolts=True, r=0.013):
    """Bolt-on armour with sloping edges: its rim falls to the shell all round instead of standing square."""
    w2, h2 = w / 2, h / 2
    pts = []
    for z, k in ((-0.02, 0.0), (0.0, 0.0), (t, t * 1.1)):
        a, b = w2 - k, h2 - k
        pts += [f @ Vector((sx * x, sy * y, z)) for x, y in ((a, b - cut), (a - cut, b)) for sx in (1, -1) for sy in (1, -1)]
    hull(p, [tuple(q) for q in pts], mat, 0.0)
    if bolts:
        g = f @ Matrix.Translation((0, 0, t))
        p.bolts(g, [(x * (w2 - t - 0.035 - cut * 0.3), y * (h2 - t - 0.035 - cut * 0.3)) for x in (-1, 1) for y in (-1, 1)], r)


def carve(p, poly, a, b, axis, cuts, mat="paint", c=0.018):
    """A prism (Part.prism's axes) with flat slopes cut off it: each cut is (point, outward normal)."""
    q = Part("carve")
    q.prism(poly, a, b, axis, mat, 0.0)
    for at, n in cuts:
        r = bmesh.ops.bisect_plane(q.bm, geom=q.bm.verts[:] + q.bm.edges[:] + q.bm.faces[:], plane_co=at, plane_no=n, clear_outer=True, dist=1e-5)
        bmesh.ops.holes_fill(q.bm, edges=[e for e in r["geom_cut"] if isinstance(e, bmesh.types.BMEdge)])
    pts = [tuple(v.co) for v in q.bm.verts]
    q.bm.free()
    hull(p, pts, mat, c)


def scaled(part, x, y, z):
    """The lower legs keep the drawing the owner chose; this is the size it stood at on the mech, in true metres."""
    for v in part.bm.verts:
        v.co = (v.co.x * x, v.co.y * y, v.co.z * z)
    return part


def knee(p, x0, x1, r, cap, y=0.0, z=-0.02, mat="paint2"):
    """The covers on the knee's axle, both sides: a square block and a steel cap."""
    for s in (1, -1):
        p.box(*sorted((s * x0, s * x1)), y - r, y + r, z - r, z + r, mat, 0.030)
        p.cyl((s * (x1 - 0.01), y, z), (s * (x1 + cap), y, z), r * 0.55, n=12, mat="steel", c=0.01)


def hinge(ft, toe, x, r, mat="steel"):
    """The toe hinge (FootToes): caps on the foot, the drum on the toes."""
    zt, yt = TOE
    for s in (1, -1):
        ft.cyl((s * (x - 0.02), yt, zt), (s * (x + 0.09), yt, zt), r, n=12, mat=mat, c=0.01)
    toe.cyl((-(x - 0.03), yt, zt), (x - 0.03, yt, zt), r * 0.82, n=14, mat="dark")


def prong(at_x, turn):
    """Where a toe prong stands: on the hinge, turned outward by `turn` degrees."""
    return Matrix.Translation((at_x, 0, TOE[0])) @ Matrix.Rotation(math.radians(turn), 4, "Y")
