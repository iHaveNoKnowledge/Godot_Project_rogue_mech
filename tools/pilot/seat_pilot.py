"""The on-foot pilot (scenes/pilot/pilot_pistol_kit.glb), posed sitting, as one static mesh for the cockpit.

The pilot who sits in the mech is the model that walks out of it: this poses its own skeleton, applies the pose and
writes scenes/pilot/pilot_seated.glb. True metres at the size the pilot walks at (PilotController pilot_height),
origin at the hips' centre, facing -Z like the mech. The pistol is left out.

Run: python3 tools/pilot/seat_pilot.py   (needs bpy)"""
import math
import os

import bpy
from mathutils import Matrix, Vector

REPO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SRC = os.path.join(REPO, "scenes", "pilot", "pilot_pistol_kit.glb")
OUT = os.path.join(REPO, "scenes", "pilot", "pilot_seated.glb")
PILOT_HEIGHT, KIT_HEIGHT = 1.75, 1.7  # PilotController pilot_height and KIT_MODEL_HEIGHT: the size the pilot walks at
RECLINE = 18.0  # degrees the trunk leans back


def yz(deg_from_up, x=0.0):
    """A direction in the side plane: degrees from straight up, turning forward. The kit stands facing Blender -Y."""
    a = math.radians(deg_from_up)
    return Vector((x, -math.sin(a), math.cos(a))).normalized()


# bone, child whose joint the bone points at, direction in Blender axes (model faces -Y, its left is +X)
POSE = [
    ("spine_01", "spine_02", yz(-RECLINE)), ("spine_02", "spine_03", yz(-RECLINE)), ("spine_03", "neck_01", yz(-RECLINE + 2)),
    ("neck_01", "Head", yz(-2)), ("Head", "Head_end", yz(2)),
    ("thigh_l", "calf_l", yz(86, 0.10)), ("thigh_r", "calf_r", yz(86, -0.10)),
    ("calf_l", "foot_l", yz(165, 0.02)), ("calf_r", "foot_r", yz(165, -0.02)),
    ("upperarm_l", "lowerarm_l", Vector((0.20, -0.42, -0.88))), ("upperarm_r", "lowerarm_r", Vector((-0.20, -0.42, -0.88))),
    ("lowerarm_l", "hand_l", Vector((-0.06, -0.98, 0.10))), ("lowerarm_r", "hand_r", Vector((0.06, -0.98, 0.10))),
    ("hand_l", "middle_02_l", Vector((-0.05, -0.90, -0.30))), ("hand_r", "middle_02_r", Vector((0.05, -0.90, -0.30))),
]


def pin_loose_parts(body, posed):
    """Small loose parts (the mask's hoses, the collar) hang on bones a sitting pose does not carry along: each one
    whose main bone is not posed, or which straddles several, follows the head or the upper chest, whichever is nearer."""
    me = body.data
    names = {g.index: g.name for g in body.vertex_groups}
    root = list(range(len(me.vertices)))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            root[a] = b
    weld = {}
    for v in me.vertices:
        key = tuple(round(c, 4) for c in v.co)
        if key in weld:
            a, b = find(weld[key]), find(v.index)
            if a != b:
                root[a] = b
        else:
            weld[key] = v.index
    parts = {}
    for v in me.vertices:
        parts.setdefault(find(v.index), []).append(v)
    for vs in parts.values():
        tot = {}
        for v in vs:
            for g in v.groups:
                tot[names[g.group]] = tot.get(names[g.group], 0.0) + g.weight
        lo = min((body.matrix_world @ v.co).z for v in vs)
        hi = max((body.matrix_world @ v.co).z for v in vs)
        wide = max(abs((body.matrix_world @ v.co).x) for v in vs)
        print("PART", len(vs), "z %.2f..%.2f x %.2f" % (lo, hi, wide), sorted(((round(t / len(vs), 2), n) for n, t in tot.items()), reverse=True)[:3])
        if len(vs) < 700 and lo > 1.30 and wide < 0.20:
            to = "Head" if (lo + hi) / 2 > 1.52 else "spine_03"
            idx = [v.index for v in vs]
            for g in body.vertex_groups:
                g.remove(idx)
            body.vertex_groups[to].add(idx, 1.0, "REPLACE")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    if arm.animation_data:
        arm.animation_data_clear()
    body = max((o for o in bpy.data.objects if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)), key=lambda o: len(o.data.vertices))
    pb = arm.pose.bones
    for b in pb:
        b.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    w = arm.matrix_world
    pin_loose_parts(body, {n for n, _c, _d in POSE})
    for name, child, want in POSE:
        b, c = pb[name], pb[child]
        have = (w @ c.head - w @ b.head) if child != "Head_end" else (w @ c.head - w @ b.head)
        rot = have.normalized().rotation_difference(want.normalized()).to_matrix().to_4x4()
        head = w @ b.head
        b.matrix = w.inverted() @ Matrix.Translation(head) @ rot @ Matrix.Translation(-head) @ w @ b.matrix
        bpy.context.view_layer.update()
    # Fingers close on the sticks.
    for side, sgn in (("l", 1), ("r", -1)):
        for f in ("index", "middle", "ring", "pinky"):
            for i in ("02", "03"):
                b = pb.get("%s_%s_%s" % (f, i, side))
                if b is None:
                    continue
                head = w @ b.head
                rot = Matrix.Rotation(math.radians(55), 4, Vector((1, 0, 0)))
                b.matrix = w.inverted() @ Matrix.Translation(head) @ rot @ Matrix.Translation(-head) @ w @ b.matrix
                bpy.context.view_layer.update()
    hips = (w @ pb["thigh_l"].head + w @ pb["thigh_r"].head) / 2
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(body.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    k = PILOT_HEIGHT / KIT_HEIGHT
    turn = Matrix.Rotation(math.pi, 4, "Z")  # the kit faces the other way
    me.transform(turn @ Matrix.Scale(k, 4) @ Matrix.Translation(-hips) @ body.matrix_world)
    for m in me.materials:  # the kit's body materials ship with alpha 0 (PilotController makes them opaque too)
        n = m.node_tree.nodes.get("Principled BSDF") if m and m.node_tree else None
        if n:
            for l in list(n.inputs["Alpha"].links):
                m.node_tree.links.remove(l)
            n.inputs["Alpha"].default_value = 1.0
    o = bpy.data.objects.new("PilotSeated", me)
    bpy.context.collection.objects.link(o)
    for other in list(bpy.data.objects):
        if other != o:
            bpy.data.objects.remove(other, do_unlink=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_animations=False, export_skins=False, export_tangents=False)
    P = [v.co for v in me.vertices]  # Godot: x, z up, -y
    lo = [min(p[i] for p in P) for i in range(3)]; hi = [max(p[i] for p in P) for i in range(3)]
    print("SEATED godot x %.3f..%.3f  y %.3f..%.3f  z %.3f..%.3f  tris %d" % (lo[0], hi[0], lo[2], hi[2], -hi[1], -lo[1], sum(len(f.vertices) - 2 for f in me.polygons)))
    for a, b in ((-0.6, -0.4), (-0.4, -0.2), (-0.2, 0), (0, 0.2), (0.2, 0.4), (0.4, 0.6), (0.6, 0.8), (0.8, 1.0)):
        q = [p for p in P if a <= p[2] < b]
        if q:
            print("  y %.1f..%.1f  |x| %.3f  z %.3f..%.3f" % (a, b, max(abs(p[0]) for p in q), min(-p[1] for p in q), max(-p[1] for p in q)))


main()
