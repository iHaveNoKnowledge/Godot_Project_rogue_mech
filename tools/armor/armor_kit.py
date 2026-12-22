"""Hard-surface helpers for armour recipes (Blender 5.x / bpy).

Everything is authored in GODOT axes, metres, relative to the joint pivot:
+X right, +Y up, -Z forward. `to_blender` converts on mesh creation, and the glTF
exporter (export_yup) converts back, so recipe numbers match what the game shows.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

MATS = ["paint", "paint2", "steel", "dark", "lens", "stencil", "ochre"]


def to_blender(v):
    return Vector((v[0], -v[2], v[1]))


def frame(origin, right=(1, 0, 0), up=(0, 1, 0)):
    """Local space on a surface: x = right, y = up, z = outward normal."""
    r = Vector(right).normalized()
    u = Vector(up)
    u = (u - r * u.dot(r)).normalized()
    n = r.cross(u)
    return Matrix(((r.x, u.x, n.x, origin[0]), (r.y, u.y, n.y, origin[1]),
                   (r.z, u.z, n.z, origin[2]), (0, 0, 0, 1)))


class Part:
    """Collects chamfered solids into one mesh object."""

    def __init__(self, name, side=1):
        self.name = name
        self.side = side  # +1 right arm, -1 left arm: mirrors X of everything added
        self.bm = bmesh.new()
        self.texts = []

    def _merge(self, b, mat, m=None, mirror=True):
        if m is not None:
            bmesh.ops.transform(b, matrix=m, verts=b.verts)
        if mirror and self.side < 0:
            bmesh.ops.scale(b, vec=(-1, 1, 1), verts=b.verts)
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
        me = bpy.data.meshes.new("tmp")
        for f in b.faces:
            f.material_index = MATS.index(mat)
        b.to_mesh(me)
        b.free()
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)

    @staticmethod
    def _chamfer(b, c):
        if c > 0:
            edges = [e for e in b.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.35]
            bmesh.ops.bevel(b, geom=edges, offset=c, segments=1, affect="EDGES",
                            clamp_overlap=True, profile=0.5)

    def prism(self, poly, a, b_, axis="x", mat="paint", c=0.025, taper=1.0, m=None, taper_c=None):
        """Extrudes a 2D polygon from `a` to `b_` along an axis.
        poly coordinates: axis x -> (z, y), axis z -> (x, y), axis y -> (x, z).
        `taper` scales the far end about `taper_c` (default: polygon centre)."""
        cx = sum(p[0] for p in poly) / len(poly)
        cy = sum(p[1] for p in poly) / len(poly)
        if taper_c:
            cx, cy = taper_c

        def place(p, t):
            return {"x": (t, p[1], p[0]), "z": (p[0], p[1], t), "y": (p[0], t, p[1])}[axis]

        b = bmesh.new()
        lo = [b.verts.new(place(p, a)) for p in poly]
        hi = [b.verts.new(place((cx + (p[0] - cx) * taper, cy + (p[1] - cy) * taper), b_)) for p in poly]
        b.faces.new(lo)
        b.faces.new(hi)
        n = len(poly)
        for i in range(n):
            b.faces.new((lo[i], lo[(i + 1) % n], hi[(i + 1) % n], hi[i]))
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
        self._chamfer(b, c)
        self._merge(b, mat, m)

    def both(self, poly, a, b_, **k):
        """The same x-prism on both sides of the centre plane."""
        self.prism(poly, a, b_, **k)
        self.prism(poly, -b_, -a, **k)

    def box(self, x0, x1, y0, y1, z0, z1, mat="paint", c=0.025, m=None):
        self.prism([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, "z", mat, c, m=m)

    def strip(self, line, t, x0, x1, mat="paint", c=0.02):
        """Bent plate: a (z, y) polyline thickened to its left by t, extruded along x."""
        out = []
        for i, p in enumerate(line):
            ns = []
            for j in (i - 1, i):
                if 0 <= j < len(line) - 1:
                    d = Vector((line[j + 1][0] - line[j][0], line[j + 1][1] - line[j][1])).normalized()
                    ns.append(Vector((-d.y, d.x)))
            n = (ns[0] + ns[-1]).normalized()
            k = t / max(0.4, n.dot(ns[0]))
            out.append((p[0] + n.x * k, p[1] + n.y * k))
        self.prism(list(line) + out[::-1], x0, x1, "x", mat, c)

    def cyl(self, p0, p1, r, r2=None, n=12, mat="steel", c=0.0):
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        b = bmesh.new()
        bmesh.ops.create_cone(b, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2,
                              depth=d.length)
        self._chamfer(b, c) if c else None
        self._merge(b, mat, Matrix.Translation((p0 + p1) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4())

    # --- surface details; f = frame(origin, right, up) -------------------------------------
    def slab(self, f, w, h, t, mat="paint", c=0.014, cut=0.0, sink=0.02):
        """Bolt-on plate, optionally with 45-degree corner cuts."""
        w, h = w / 2, h / 2
        p = [(-w, -h), (w, -h), (w, h), (-w, h)]
        if cut:
            p = [(-w + cut, -h), (w - cut, -h), (w, -h + cut), (w, h - cut), (w - cut, h), (-w + cut, h),
                 (-w, h - cut), (-w, -h + cut)]
        self.prism(p, -sink, t, "z", mat, c, m=f)

    def bolts(self, f, pts, r=0.02, mat="steel"):
        for x, y in pts:
            b = bmesh.new()
            bmesh.ops.create_cone(b, cap_ends=True, segments=6, radius1=r, radius2=r * 0.8, depth=r * 1.3)
            self._merge(b, mat, f @ Matrix.Translation((x, y, r * 0.5)))

    def vent(self, f, w, h, n=5, depth=0.05, rim=0.03):
        """Framed louvre: raised rim, dark well, slanted slats."""
        for x0, x1, y0, y1 in ((-w / 2 - rim, w / 2 + rim, h / 2, h / 2 + rim), (-w / 2 - rim, w / 2 + rim, -h / 2 - rim, -h / 2),
                               (-w / 2 - rim, -w / 2, -h / 2, h / 2), (w / 2, w / 2 + rim, -h / 2, h / 2)):
            self.prism([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], -0.02, depth, "z", "paint2", 0.008, m=f)
        self.prism([(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)], -0.02, 0.004, "z", "dark", 0, m=f)
        s = h / n
        for i in range(n):
            y = -h / 2 + s * (i + 0.5)
            m = f @ Matrix.Translation((0, y, depth * 0.45)) @ Matrix.Rotation(math.radians(38), 4, "X")
            self.prism([(-w / 2, -s * 0.42), (w / 2, -s * 0.42), (w / 2, s * 0.42), (-w / 2, s * 0.42)],
                       -0.007, 0.007, "z", "steel", 0, m=m)

    def handle(self, f, w=0.18, h=0.05, r=0.012):
        a, b, c, d = (f @ Vector(p) for p in ((-w / 2, 0, 0), (-w / 2, 0, h), (w / 2, 0, h), (w / 2, 0, 0)))
        for p, q in ((a, b), (b, c), (c, d)):
            self.cyl(p, q, r, n=6)

    def piston(self, p0, p1, r=0.05):
        p0, p1 = Vector(p0), Vector(p1)
        mid = p0.lerp(p1, 0.55)
        self.cyl(p0, mid, r, n=10, mat="dark", c=0.008)
        self.cyl(mid, p1, r * 0.55, n=10)
        self.cyl(p0.lerp(p1, 0.5), mid, r * 1.2, n=10)

    def text(self, s, f, size, mat="stencil"):
        """Stencil marking. Never mirrored: `f` is given in final (already sided) space."""
        cu = bpy.data.curves.new("t", "FONT")
        cu.body, cu.size, cu.align_x, cu.align_y, cu.resolution_u = s, size, "CENTER", "CENTER", 1
        ob = bpy.data.objects.new("t", cu)
        bpy.context.collection.objects.link(ob)
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        b = bmesh.new()
        b.from_mesh(me)
        bmesh.ops.transform(b, matrix=f @ Matrix.Translation((0, 0, 0.004)), verts=b.verts)
        for fc in b.faces:
            fc.material_index = MATS.index(mat)
        b.to_mesh(me)
        b.free()
        self.bm.from_mesh(me)
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(me)

    # Optional fit cavity (ArmorFrameFit): ((cx, cy, cz), (hx, hz)) in true metres, Godot axes, from the joint
    # pivot. The builder exports it as an empty "FitCavity_<name>" parented to this mesh. Its height is left
    # flat on purpose: a flat axis keeps scale 1, so the armour is fitted in width and depth, never in length.
    fit_cavity = None

    def finish(self, mats):
        bmesh.ops.transform(self.bm, matrix=Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))),
                            verts=self.bm.verts)
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces)
        bmesh.ops.dissolve_degenerate(self.bm, dist=1e-5, edges=self.bm.edges)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.collection.objects.link(ob)
        return ob
