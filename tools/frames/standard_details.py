"""Steel colours and mechanical detail for the Standard frame (owner, 2026-12-22: "it is plain white, it has no colour").

The owner's hand-made shapes stay as they are. This step, run last by standard_fixups.apply_all(), does two things to
the exported GLBs:
  - recolour(): each connected part of a limb mesh gets the material of its job: blue-grey structural steel, dark joint
    housings, light cylinders, bright rods;
  - detail(): adds the machinery between the big shapes as extra surfaces of the same mesh nodes (no new nodes): paired
    hydraulic cylinders, hoses with clamps, layered cover plates, cooling slats, bolt rings and brass pivot caps.
Everything stays within the reach each piece already had, so armour is fitted and shoulders stand as before.

Plain Python. Limb pieces are in limb container units, the body in body container units (Godot axes: +y up, -z front).
The left side is drawn, with -x outboard; the right side is its mirror."""
import math

import arm_length

MATERIALS = {  # linear base colour, metallic, roughness; low metallic: the game has little for steel to reflect
    "StdFrame_Steel": ((0.075, 0.098, 0.140), 0.35, 0.50),
    "StdFrame_Panel": ((0.215, 0.250, 0.300), 0.25, 0.55),
    "StdFrame_Joint": ((0.022, 0.027, 0.036), 0.40, 0.45),
    "StdFrame_Rod": ((0.560, 0.600, 0.640), 0.45, 0.25),
    "StdFrame_Bronze": ((0.420, 0.225, 0.070), 0.45, 0.38),
    "StdFrame_Hose": ((0.010, 0.010, 0.012), 0.00, 0.75),
    "StdFrame_Mark": ((0.560, 0.200, 0.020), 0.05, 0.60),
}
STEEL, PANEL, JOINT, ROD, BRONZE, HOSE, MARK = MATERIALS
STEP = "standard_details"


def _sub(a, b): return tuple(a[k] - b[k] for k in range(3))
def _add(a, b): return tuple(a[k] + b[k] for k in range(3))
def _mul(a, s): return tuple(c * s for c in a)
def _dot(a, b): return sum(a[k] * b[k] for k in range(3))
def _cross(a, b): return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _norm(a):
    n = math.sqrt(_dot(a, a)) or 1.0
    return _mul(a, 1.0 / n)


class Kit:
    """Triangles by material: material -> [(points, normals)]."""

    def __init__(self):
        self.tris = {}

    def _tri(self, mat, pts, normals=None):
        n = normals or [_norm(_cross(_sub(pts[1], pts[0]), _sub(pts[2], pts[0])))] * 3
        self.tris.setdefault(mat, []).append((pts, n))

    def _quad(self, mat, a, b, c, d):
        self._tri(mat, (a, b, c))
        self._tri(mat, (a, c, d))

    def plate(self, mat, lo, hi, face=None, bevel=0.0):
        """A box; with `face` ("-z", "+x"...) that side is inset by `bevel`, so the plate reads as pressed steel."""
        p = [[lo[0], lo[1], lo[2]], [hi[0], hi[1], hi[2]]]
        v = {}
        for i in range(8):
            s = (i & 1, i >> 1 & 1, i >> 2 & 1)
            q = [p[s[k]][k] for k in range(3)]
            if face:
                ax, up = "xyz".index(face[1]), face[0] == "+"
                if bool(s[ax]) == up:
                    for k in range(3):
                        if k != ax:
                            q[k] += bevel * (1 if s[k] == 0 else -1)
            v[s] = tuple(q)
        for f in (((0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)), ((0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)),
                  ((0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)), ((0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)),
                  ((0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)), ((1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1))):
            self._quad(mat, *(v[s] for s in f))

    def rod(self, mat, a, b, r, n=8, r1=None, back=True):
        """A capped cylinder from a to b (`back`: also cap the end at a)."""
        r1 = r if r1 is None else r1
        d = _norm(_sub(b, a))
        u = _norm(_cross(d, (1.0, 0.0, 0.0) if abs(d[0]) < 0.9 else (0.0, 1.0, 0.0)))
        w = _cross(d, u)
        dirs = [_add(_mul(u, math.cos(2 * math.pi * (i + 0.5) / n)), _mul(w, math.sin(2 * math.pi * (i + 0.5) / n))) for i in range(n)]
        for i in range(n):
            j = (i + 1) % n
            a0, a1 = _add(a, _mul(dirs[i], r)), _add(a, _mul(dirs[j], r))
            b0, b1 = _add(b, _mul(dirs[i], r1)), _add(b, _mul(dirs[j], r1))
            self._tri(mat, (a0, a1, b1), [dirs[i], dirs[j], dirs[j]])
            self._tri(mat, (a0, b1, b0), [dirs[i], dirs[j], dirs[i]])
            if 0 < i < n - 1:
                self._tri(mat, (_add(b, _mul(dirs[0], r1)), b0, b1), [d] * 3)
                if back:
                    self._tri(mat, (_add(a, _mul(dirs[0], r)), a1, a0), [_mul(d, -1.0)] * 3)

    def hose(self, pts, r, n=5, mat=HOSE, smooth=3):
        """A bent tube through `pts` (Catmull-Rom, `smooth` steps a span)."""
        path = []
        for i in range(len(pts) - 1):
            p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
            for s in range(smooth):
                t = s / smooth
                path.append(tuple(0.5 * (2 * p1[k] + (p2[k] - p0[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t * t
                                         + (3 * p1[k] - p0[k] - 3 * p2[k] + p3[k]) * t ** 3) for k in range(3)))
        path.append(pts[-1])
        rings, ref = [], (1.0, 0.0, 0.0)
        for i, c in enumerate(path):
            d = _norm(_sub(path[min(i + 1, len(path) - 1)], path[max(i - 1, 0)]))
            ref = _norm(_sub(ref, _mul(d, _dot(ref, d))))
            w = _cross(d, ref)
            rings.append((c, [_add(_mul(ref, math.cos(2 * math.pi * k / n)), _mul(w, math.sin(2 * math.pi * k / n))) for k in range(n)]))
        for (c0, d0), (c1, d1) in zip(rings, rings[1:]):
            for k in range(n):
                j = (k + 1) % n
                a0, a1, b0, b1 = _add(c0, _mul(d0[k], r)), _add(c0, _mul(d0[j], r)), _add(c1, _mul(d1[k], r)), _add(c1, _mul(d1[j], r))
                self._tri(mat, (a0, a1, b1), [d0[k], d0[j], d1[j]])
                self._tri(mat, (a0, b1, b0), [d0[k], d1[j], d1[k]])

    def ram(self, a, b, r, split=0.55):
        """A hydraulic cylinder: light barrel, collar, bright rod, dark eyes at both ends."""
        m = tuple(a[k] + (b[k] - a[k]) * split for k in range(3))
        d = _norm(_sub(b, a))
        self.rod(PANEL, a, m, r)
        self.rod(JOINT, _sub(m, _mul(d, r * 0.5)), _add(m, _mul(d, r * 0.4)), r * 1.18)
        self.rod(ROD, m, b, r * 0.52, 6)
        for c in (a, b):
            self.rod(JOINT, _sub(c, (r * 1.15, 0, 0)), _add(c, (r * 1.15, 0, 0)), r * 1.05, 6)

    def bolts(self, centre, axis, radius, count, r, h, mat=ROD, phase=0.0):
        """A ring of hex bolts round `centre`, standing `h` out along `axis`."""
        axis = _norm(axis)
        u = _norm(_cross(axis, (0.0, 1.0, 0.0) if abs(axis[1]) < 0.9 else (0.0, 0.0, 1.0)))
        w = _cross(axis, u)
        for i in range(count):
            t = 2 * math.pi * i / count + phase
            c = _add(centre, _add(_mul(u, radius * math.cos(t)), _mul(w, radius * math.sin(t))))
            self.rod(mat, _sub(c, _mul(axis, h)), _add(c, _mul(axis, h)), r, 6, None, False)

    def corners(self, face, lo, hi, inset, r=0.0085, h=0.004, mat=ROD):
        """A bolt in each corner of a plate's outward side (`lo`, `hi`, `face` as given to plate())."""
        ax, up = "xyz".index(face[1]), face[0] == "+"
        axis = tuple((1.0 if up else -1.0) if k == ax else 0.0 for k in range(3))
        i, j = [k for k in range(3) if k != ax]
        for u in (lo[i] + inset, hi[i] - inset):
            for v in (lo[j] + inset, hi[j] - inset):
                c = [0.0, 0.0, 0.0]
                c[ax], c[i], c[j] = (hi[ax] if up else lo[ax]), u, v
                c = tuple(c)
                self.rod(mat, _sub(c, _mul(axis, h)), _add(c, _mul(axis, h)), r, 6, None, False)

    def slats(self, lo, hi, count, axis, lift):
        """A cooling grille: a dark well and `count` light slats across it, stacked in y. `axis` is the outward side."""
        k, up = "xyz".index(axis[1]), axis[0] == "+"
        self.plate(JOINT, lo, hi)
        pitch = (hi[1] - lo[1]) / count
        for i in range(count):
            l, h = list(lo), list(hi)
            l[1], h[1] = lo[1] + pitch * (i + 0.18), lo[1] + pitch * (i + 0.62)
            l[k], h[k] = (hi[k] - 0.001, hi[k] + lift) if up else (lo[k] - lift, lo[k] + 0.001)
            self.plate(PANEL, l, h)


# --- the pieces (left side) ------------------------------------------------------------------------------------------
E_ = -arm_length.ELBOW_M / arm_length.LIMB_WORLD_SCALE  # elbow, below the shoulder
W_ = -arm_length.WRIST_DROP_C  # wrist, below the elbow
KNEE, ANKLE = -1.675 / 2.1, -1.6135 / 2.1


def arm_upper(k):
    # Shoulder ball: outboard hub with its bolt ring, and the neck collar the arm hangs from.
    k.rod(JOINT, (-0.150, 0, 0), (-0.186, 0, 0), 0.088, 14)
    k.rod(BRONZE, (-0.180, 0, 0), (-0.190, 0, 0), 0.030, 8)
    k.bolts((-0.186, 0, 0), (-1, 0, 0), 0.064, 8, 0.0095, 0.004)
    k.rod(JOINT, (0, -0.150, 0), (0, -0.196, 0), 0.108, 12, 0.092)
    k.bolts((0, -0.186, 0), (0, -1, 0), 0.084, 8, 0.009, 0.014)
    # Twin rams down the front, onto the elbow yoke.
    for x in (-0.036, 0.036):
        k.ram((x, -0.225, -0.096), (x, E_ + 0.075, -0.086), 0.0215)
    k.plate(JOINT, (-0.062, -0.245, -0.092), (0.062, -0.205, -0.055))
    k.plate(JOINT, (-0.062, E_ + 0.045, -0.084), (0.062, E_ + 0.10, -0.055))
    # Side covers above and below the mid-length (the frame's thickness is measured there).
    for s in (-1, 1):
        for y0, y1 in ((-0.280, -0.205), (E_ + 0.135, -0.316)):
            a, b = sorted((s * 0.064, s * 0.078))
            k.plate(PANEL, (a, y0, -0.042), (b, y1, 0.050), "-x" if s < 0 else "+x", 0.008)
            k.corners("-x" if s < 0 else "+x", (a, y0, -0.042), (b, y1, 0.050), 0.018, 0.0065, 0.003)
        # Elbow yoke plates.
        a, b = sorted((s * 0.064, s * 0.090))
        k.plate(STEEL, (a, E_ - 0.02, -0.066), (b, E_ + 0.105, 0.066), "-x" if s < 0 else "+x", 0.012)
    k.plate(MARK, (-0.0795, -0.232, -0.030), (-0.0775, -0.220, 0.038))
    # Hoses down the back, over the elbow, with clamps.
    for x in (-0.046, 0.046):
        k.hose([(x * 0.8, -0.150, 0.098), (x, -0.235, 0.084), (x, -0.40, 0.080), (x, E_ + 0.09, 0.098), (x * 0.9, E_ + 0.01, 0.138)], 0.0095)
        for y in (-0.262, -0.410):
            k.plate(JOINT, (x - 0.014, y - 0.010, 0.062), (x + 0.014, y + 0.010, 0.094))


def arm_forearm(k):
    # Elbow hub.
    for s in (-1, 1):
        k.rod(JOINT, (s * 0.060, 0.012, 0), (s * 0.104, 0.012, 0), 0.082, 12)
        k.rod(BRONZE, (s * 0.100, 0.012, 0), (s * 0.112, 0.012, 0), 0.030, 8)
        k.bolts((s * 0.104, 0.012, 0), (s, 0, 0), 0.058, 6, 0.009, 0.005)
    # Corner rails the covers sit between.
    for x in (-1, 1):
        for z in (-1, 1):
            a, b = sorted((x * 0.098, x * 0.119)); c, d = sorted((z * 0.098, z * 0.119))
            k.plate(JOINT, (a, -0.455, c), (b, -0.040, d))
    # Front: a cover, a grille, a wrist guard.
    k.plate(PANEL, (-0.086, -0.225, -0.128), (0.086, -0.060, -0.112), "-z", 0.012)
    k.corners("-z", (-0.086, -0.225, -0.128), (0.086, -0.060, -0.112), 0.024)
    k.slats((-0.080, -0.395, -0.116), (0.080, -0.245, -0.110), 6, "-z", 0.010)
    k.plate(STEEL, (-0.086, -0.450, -0.126), (0.086, -0.412, -0.112), "-z", 0.008)
    # Outboard: a deep cover plate with a bronze lock; inboard: two rams to the wrist.
    k.plate(PANEL, (-0.128, -0.300, -0.074), (-0.112, -0.075, 0.074), "-x", 0.014)
    k.plate(STEEL, (-0.126, -0.445, -0.060), (-0.112, -0.320, 0.060), "-x", 0.010)
    k.rod(BRONZE, (-0.126, -0.382, 0), (-0.133, -0.382, 0), 0.022, 8)
    k.corners("-x", (-0.128, -0.265, -0.074), (-0.112, -0.075, 0.074), 0.026)
    k.plate(MARK, (-0.1295, -0.286, -0.052), (-0.1275, -0.272, 0.052))
    for z in (-0.038, 0.038):
        k.ram((0.122, -0.095, z), (0.122, -0.440, z), 0.0165, 0.6)
    k.plate(JOINT, (0.108, -0.110, -0.062), (0.124, -0.078, 0.062))
    # Wrist cuff: bronze ring and bolts; hoses down the back into it.
    k.rod(BRONZE, (0, W_ + 0.030, 0), (0, W_ + 0.048, 0), 0.124, 16)
    k.bolts((0, W_ + 0.125, 0), (0, 1, 0), 0.118, 10, 0.009, 0.020, JOINT)
    for x in (-0.058, 0.058):
        k.hose([(x * 0.8, 0.045, 0.124), (x, -0.06, 0.136), (x, -0.30, 0.132), (x, -0.44, 0.134), (x * 0.85, -0.505, 0.112)], 0.0105)
        for y in (-0.150, -0.350):
            k.plate(JOINT, (x - 0.016, y - 0.011, 0.110), (x + 0.016, y + 0.011, 0.147))


def leg_thigh(k):
    # Hip drum: outboard cover, hub and bolts.
    k.rod(JOINT, (-0.130, 0, 0), (-0.138, 0, 0), 0.128, 16)
    k.rod(PANEL, (-0.134, 0, 0), (-0.141, 0, 0), 0.066, 12)
    k.rod(BRONZE, (-0.138, 0, 0), (-0.145, 0, 0), 0.026, 8)
    k.bolts((-0.138, 0, 0), (-1, 0, 0), 0.098, 10, 0.011, 0.004)
    # Front covers and grille.
    k.plate(PANEL, (-0.058, -0.372, -0.168), (0.054, -0.205, -0.151), "-z", 0.012)
    k.corners("-z", (-0.058, -0.348, -0.168), (0.054, -0.205, -0.151), 0.022)
    k.slats((-0.054, -0.545, -0.156), (0.050, -0.400, -0.150), 6, "-z", 0.011)
    k.plate(STEEL, (-0.058, -0.622, -0.168), (0.054, -0.566, -0.151), "-z", 0.010)
    k.plate(MARK, (-0.040, -0.366, -0.1695), (0.036, -0.355, -0.1675))
    # Side covers on the front half, clear of the hand-made rams behind them.
    for s in (-1, 1):
        x = 0.077 if s < 0 else 0.072
        a, b = sorted((s * (x - 0.001), s * (x + 0.015)))
        f = "-x" if s < 0 else "+x"
        k.plate(PANEL, (a, -0.360, -0.138), (b, -0.215, -0.010), f, 0.012)
        k.plate(STEEL, (a, -0.612, -0.138), (b, -0.440, -0.010), f, 0.012)
        k.corners(f, (a, -0.360, -0.138), (b, -0.215, -0.010), 0.024)
        # Hose from the hip to the knee along the front edge.
        k.hose([(s * 0.060, -0.165, -0.120), (s * (x + 0.012), -0.215, -0.146), (s * (x + 0.012), -0.40, -0.148),
                (s * (x + 0.012), -0.60, -0.146), (s * 0.070, -0.690, -0.128)], 0.0105)
        k.plate(JOINT, (min(s * x, s * (x + 0.028)), -0.412, -0.160), (max(s * x, s * (x + 0.028)), -0.388, -0.134))
        # Knee pivot: bronze cap in a bolt ring.
        k.rod(JOINT, (s * 0.074, KNEE, 0), (s * 0.084, KNEE, 0), 0.118, 16)
        k.bolts((s * 0.084, KNEE, 0), (s, 0, 0), 0.092, 8, 0.010, 0.004)
        k.rod(BRONZE, (s * 0.094, KNEE, 0), (s * 0.103, KNEE, 0), 0.030, 8)


def leg_shin(k):
    # Front: knee-side cover, long ribbed cover, grille, ankle guard.
    k.plate(PANEL, (-0.056, -0.355, -0.128), (0.052, -0.200, -0.108), "-z", 0.012)
    k.corners("-z", (-0.056, -0.335, -0.128), (0.052, -0.200, -0.108), 0.022)
    k.slats((-0.052, -0.540, -0.114), (0.048, -0.385, -0.107), 6, "-z", 0.011)
    k.plate(STEEL, (-0.058, -0.665, -0.126), (0.054, -0.562, -0.108), "-z", 0.012)
    k.plate(MARK, (-0.038, -0.350, -0.1295), (0.034, -0.338, -0.1275))
    # Ankle collar.
    k.plate(JOINT, (-0.086, -0.728, -0.119), (0.082, -0.690, 0.116))
    for s in (-1, 1):
        x = 0.076 if s < 0 else 0.072
        a, b = sorted((s * (x - 0.001), s * (x + 0.013)))
        k.plate(PANEL, (a, -0.660, -0.088), (b, -0.420, 0.010), "-x" if s < 0 else "+x", 0.012)
        k.corners("-x" if s < 0 else "+x", (a, -0.660, -0.088), (b, -0.420, 0.010), 0.024)
        # A slim ram beside the cover, and bronze pins at the calf rams' ends.
        k.ram((s * (x + 0.013), -0.375, 0.046), (s * (x + 0.013), -0.690, 0.046), 0.0125, 0.5)
        for y in (-0.365, -0.690):
            k.rod(BRONZE, (s * 0.040, y, 0.120), (s * 0.104, y, 0.120), 0.013, 8)
    k.hose([(-0.002, -0.150, 0.100), (-0.002, -0.24, 0.124), (-0.002, -0.45, 0.124), (-0.002, -0.62, 0.126), (-0.002, -0.700, 0.108)], 0.0115)
    for y in (-0.300, -0.560):
        k.plate(JOINT, (-0.020, y - 0.012, 0.104), (0.016, y + 0.012, 0.138))


def leg_foot(k):
    for s in (-1, 1):
        k.rod(JOINT, (s * 0.144, -0.050, 0.005), (s * 0.150, -0.050, 0.005), 0.050, 10)
        k.rod(BRONZE, (s * 0.148, -0.050, 0.005), (s * 0.156, -0.050, 0.005), 0.022, 8)
        # Side skids: a cover plate and bolts.
        a, b = sorted((s * 0.171, s * 0.180))
        k.plate(PANEL, (a, -0.148, -0.150), (b, -0.020, 0.145), "-x" if s < 0 else "+x", 0.012)
        for z in (-0.115, 0.110):
            k.rod(ROD, (s * 0.178, -0.084, z), (s * 0.184, -0.084, z), 0.012, 6)
        # Instep rams out to the toes, and a claw cover.
        k.ram((s * 0.062, -0.030, -0.075), (s * 0.084, -0.100, -0.205), 0.014, 0.55)
        a, b = sorted((s * 0.072, s * 0.106))
        k.plate(PANEL, (a, -0.110, -0.262), (b, -0.096, -0.160), "+y", 0.008)
    # Heel grille.
    k.slats((-0.085, -0.168, 0.222), (0.085, -0.108, 0.230), 3, "+z", 0.008)


def tub_shell(k):
    """The cockpit box from outside: front machinery (it has 0.035 of room before the armour), roof hatches, side inlays."""
    f = -0.518
    k.plate(STEEL, (-0.350, 0.300, f - 0.016), (0.350, 0.452, f + 0.004), "-z", 0.014)
    k.slats((-0.300, 0.080, f - 0.008), (-0.115, 0.270, f + 0.002), 6, "-z", 0.014)
    k.slats((0.115, 0.080, f - 0.008), (0.300, 0.270, f + 0.002), 6, "-z", 0.014)
    k.plate(PANEL, (-0.090, -0.180, f - 0.022), (0.090, 0.272, f + 0.004), "-z", 0.018)
    k.corners("-z", (-0.090, -0.180, f - 0.022), (0.090, 0.225, f), 0.032, 0.011, 0.005)
    k.plate(MARK, (-0.060, 0.236, f - 0.0235), (0.060, 0.248, f - 0.0215))
    for s in (-1, 1):
        a, b = sorted((s * 0.115, s * 0.330))
        k.plate(PANEL, (a, -0.180, f - 0.014), (b, 0.050, f + 0.004), "-z", 0.014)
        k.corners("-z", (a, -0.180, f - 0.014), (b, 0.050, f), 0.030, 0.010, 0.005)
        k.hose([(s * 0.345, 0.440, f - 0.010), (s * 0.352, 0.30, f - 0.018), (s * 0.352, 0.0, f - 0.018), (s * 0.345, -0.200, f - 0.008)], 0.012)
        for y in (0.20, -0.08):
            k.plate(JOINT, (s * 0.352 - 0.018, y - 0.013, f - 0.033), (s * 0.352 + 0.018, y + 0.013, f + 0.004))
        k.rod(BRONZE, (s * 0.290, 0.376, f - 0.010), (s * 0.290, 0.376, f - 0.024), 0.017, 6)
    # Roof.
    t = 0.518
    k.plate(PANEL, (-0.240, t - 0.004, -0.380), (0.240, t + 0.014, -0.060), "+y", 0.016)
    k.plate(STEEL, (-0.240, t - 0.004, -0.020), (0.240, t + 0.012, 0.300), "+y", 0.016)
    for i in range(7):
        k.plate(JOINT, (-0.180, t + 0.010, 0.015 + i * 0.038), (0.180, t + 0.018, 0.033 + i * 0.038))
    k.plate(PANEL, (-0.240, t - 0.004, 0.340), (0.240, t + 0.014, 0.780), "+y", 0.016)
    k.corners("+y", (-0.240, t, -0.380), (0.240, t + 0.014, -0.060), 0.036, 0.012, 0.005)
    k.corners("+y", (-0.240, t, 0.340), (0.240, t + 0.014, 0.780), 0.036, 0.012, 0.005)
    for s in (-1, 1):
        k.hose([(s * 0.290, t + 0.004, -0.420), (s * 0.292, t + 0.016, -0.25), (s * 0.292, t + 0.016, 0.45), (s * 0.290, t + 0.004, 0.800)], 0.012)
        for z in (-0.18, 0.12, 0.42):
            k.plate(JOINT, (s * 0.292 - 0.019, t - 0.004, z - 0.013), (s * 0.292 + 0.019, t + 0.031, z + 0.013))
        # Side walls: the armour lies close to them, so these are inlays (the left wall stands 0.016 further in).
        w = 0.384 if s < 0 else 0.400
        a, b = sorted((s * (w - 0.004), s * (w + 0.0018)))
        k.plate(PANEL, (a, 0.090, -0.050), (b, 0.420, 0.380))
        k.plate(STEEL, (a, -0.400, -0.050), (b, 0.050, 0.380))
        k.plate(PANEL, (a, -0.400, 0.420), (b, 0.420, 0.840))
        a, b = sorted((s * (w - 0.004), s * (w + 0.0030)))
        for i in range(8):
            k.plate(JOINT, (a, -0.350 + i * 0.047, 0.010), (b, -0.326 + i * 0.047, 0.320))
        k.plate(MARK, (a, 0.392, 0.450), (b, 0.404, 0.810))


def hatch_door(k):
    b = 0.951
    for s in (-1, 1):
        k.ram((s * 0.300, 0.400, b + 0.022), (s * 0.300, -0.360, b + 0.022), 0.020, 0.6)
        for y in (0.33, -0.28):
            k.plate(JOINT, (s * 0.300 - 0.034, y - 0.024, b - 0.004), (s * 0.300 + 0.034, y + 0.024, b + 0.030))
        k.rod(ROD, (s * 0.250, -0.10, b + 0.020), (s * 0.250, 0.16, b + 0.020), 0.010, 6)


def shoulder_bridge(k):
    """Hinge at the wall (x 0), running out to -x; the rig stretches it a little in x."""
    k.ram((-0.050, -0.020, -0.112), (-0.440, 0.004, -0.092), 0.022, 0.55)
    for z in (0.020, 0.058):
        k.hose([(-0.010, 0.170, z), (-0.10, 0.206, z), (-0.30, 0.206, z), (-0.455, 0.170, z)], 0.0115)
    for x in (-0.150, -0.330):
        k.plate(JOINT, (x - 0.014, 0.182, 0.000), (x + 0.014, 0.224, 0.078))
    k.plate(PANEL, (-0.400, 0.050, -0.154), (-0.120, 0.170, -0.138), "-z", 0.012)
    k.corners("-z", (-0.400, 0.050, -0.154), (-0.120, 0.170, -0.138), 0.024, 0.010)
    k.corners("+z", (-0.133, -0.123, 0.0), (-0.003, 0.247, 0.147), 0.030, 0.010, 0.005)


PIECES = {"arm_upper": arm_upper, "arm_forearm": arm_forearm, "leg_thigh": leg_thigh, "leg_shin": leg_shin,
          "leg_foot": leg_foot, "shoulder_bridge": shoulder_bridge, "tub_shell": tub_shell, "hatch_door": hatch_door}


def _job(piece, box):
    """The material of a hand-made limb part, from its extents ((x0, x1), (y0, y1), (z0, z1))."""
    (x0, x1), (y0, y1), (z0, z1) = box
    w, h, d = x1 - x0, y1 - y0, z1 - z0
    if piece == "arm_upper":
        if h < 0.06:
            return JOINT  # the ball's cap
        if w > 0.3:
            return PANEL  # the ball
        return JOINT if d > 0.3 else (ROD if w < 0.05 else STEEL)
    if piece == "arm_forearm":
        return ROD if w < 0.05 else (JOINT if w < 0.13 or h < 0.21 and w > 0.23 else STEEL)
    if piece == "leg_thigh":
        if w > 0.25:
            return PANEL  # hip drum
        if w > 0.14 and h < 0.35:
            return JOINT  # knee housing
        if w > 0.14:
            return STEEL
        return PANEL if h > 0.5 and w > 0.05 else (ROD if h > 0.5 else JOINT)
    if piece == "leg_shin":
        return STEEL if w > 0.14 else (PANEL if h > 0.3 else JOINT)
    if piece == "leg_foot":
        if w < 0.12 and h > 0.3:
            return STEEL
        return JOINT if w < 0.05 and d < 0.08 or w > 0.2 and h < 0.09 and d < 0.07 else STEEL
    return STEEL


def _materials(doc):
    """Adds the palette; returns name -> material index."""
    mats = doc.setdefault("materials", [])
    out = {}
    for name, (rgb, metal, rough) in MATERIALS.items():
        found = [i for i, m in enumerate(mats) if m.get("name") == name]
        if not found:
            mats.append({"name": name})
            found = [len(mats) - 1]
        mats[found[0]].update({"pbrMetallicRoughness": {"baseColorFactor": list(rgb) + [1.0], "metallicFactor": metal, "roughnessFactor": rough}})
        out[name] = found[0]
    return out


def apply(fx, path: str) -> str:
    """Recolours and details one Standard GLB. `fx` is the standard_fixups module (its GLB helpers)."""
    doc, binary = fx._read(path)
    if fx._done(doc, STEP):
        return "%s: already detailed" % path
    mats = _materials(doc)
    added = 0
    for node in doc["nodes"]:
        name = str(node.get("name", ""))
        side = name[-1] if name[-2:] in ("_L", "_R") else ""
        piece = name[:-2] if side else name
        if "mesh" not in node:
            continue
        mesh = doc["meshes"][node["mesh"]]
        limb = piece.startswith(("arm_", "leg_"))
        if limb or name.startswith("hand_"):
            prims = []
            for prim in mesh["primitives"]:
                old = doc["materials"][prim["material"]]["name"] if "material" in prim else ""
                if name.startswith("hand_"):
                    if old == "StdFrame_White":
                        prim["material"] = mats[PANEL if name in ("hand_L", "hand_R") else STEEL]
                    prims.append(prim)
                    continue
                pos = fx._accessor(doc, binary, prim["attributes"]["POSITION"])
                idx = [i[0] for i in fx._accessor(doc, binary, prim["indices"])]
                job = {}
                for part in fx._parts(pos, idx):
                    box = [(min(pos[i][c] for i in part), max(pos[i][c] for i in part)) for c in range(3)]
                    m = _job(piece, box) if old == "StdFrame_White" else None
                    for i in part:
                        job[i] = m
                groups = {}
                for t in range(0, len(idx), 3):
                    groups.setdefault(job[idx[t]], []).append((idx[t], idx[t + 1], idx[t + 2]))
                for m, tris in groups.items():
                    new = fx._primitive_of(doc, binary, prim, tris)
                    if m:
                        new["material"] = mats[m]
                    prims.append(new)
            mesh["primitives"] = prims
        if piece not in PIECES:
            continue
        kit = Kit()
        PIECES[piece](kit)
        flip = -1.0 if side == "R" else 1.0
        want_uv = "TEXCOORD_0" in mesh["primitives"][0]["attributes"]
        for m, tris in kit.tris.items():
            points, normals, uvs = [], [], []
            for pts, ns in tris:
                for i in ((0, 1, 2) if flip > 0 else (0, 2, 1)):
                    points.append((pts[i][0] * flip, pts[i][1], pts[i][2]))
                    normals.append((ns[i][0] * flip, ns[i][1], ns[i][2]))
                    uvs.append((pts[i][0] + pts[i][2], pts[i][1]))
            attrs = {"POSITION": fx._add_accessor(doc, binary, points, "VEC3", 5126, 34962),
                     "NORMAL": fx._add_accessor(doc, binary, normals, "VEC3", 5126, 34962)}
            if want_uv:
                attrs["TEXCOORD_0"] = fx._add_accessor(doc, binary, uvs, "VEC2", 5126, 34962)
            index = fx._add_accessor(doc, binary, [(i,) for i in range(len(points))], "SCALAR", 5125, 34963)
            mesh["primitives"].append({"attributes": attrs, "indices": index, "material": mats[m]})
            added += len(tris)
    fx._write(path, doc, binary)
    return "%s: steel colours, %d triangles of detail" % (path, added)
