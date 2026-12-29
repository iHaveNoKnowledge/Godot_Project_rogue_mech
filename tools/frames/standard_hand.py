"""The Standard frame's FIRST hand: the owner's hand-made hand with fingers, on the Standard arm GLBs.

The game no longer draws it: its finger panels are open shells and could not be made bigger. frame_hands.py (ADR 0016) puts
the hand of today on the arms and uses this file's vector and mesh helpers. The data stays in standard_hand_L.json.

Source: scratch/innerframe_animation_handmade_pre_finger03.blend (gitignored), objects Arm_L_Hand / Arm_R_Hand. The
mech's LEFT hand (Arm_L_Hand, -X) is bound to Bone.022.R (the palm) and to two bones per finger, named by the mech's
side: Bone_Thumb_01.L / _02.L, Bone_Index_01.L / _02.L, Bone_Middle_*, Bone_Ring_*, Bone_Pinky_*. Every vertex has one
bone. The reference's rest pose is the open hand. Its RunCycle action holds the fist on every frame: each finger bone
turns about its own local Z, the first joint 50 degrees and the second 60, the thumb 35 and 45 (the left side
negative). The left hand is built and the right is its mirror, like the other Standard pieces.

Two steps:

  1. extract() runs in Blender with the reference open and writes standard_hand_L.json next to this file. It never
     saves the open file. Headless:
         blender -b scratch/innerframe_animation_handmade_pre_finger03.blend --python tools/frames/standard_hand.py
  2. add_hand(glb, side) is plain Python (no bpy): it adds the hand to standard_arm_left.glb / standard_arm_right.glb.
     tools/frames/standard_fixups.apply_all() runs it, so standard_innerframe.build_game() rebuilds it:
         python tools/frames/standard_hand.py assets/models/frames

Where the hand goes (the arm GLBs are limb container units, MechaScaleSystem.LIMB_WORLD_SCALE 2.1 m, the forearm
piece's origin at the elbow and its wrist face at FRAME_MODEL_WRIST_Y -0.6554762): the hand keeps the reference's size
and its place under the forearm's cuff. A reference point p goes to x = (p.x - elbow.x) / 2.1,
y = (p.z - cuff bottom) / 2.1 - 0.465, z = -(p.y - elbow.y) / 2.1 (Blender +Y front -> -Z). The elbow is the forearm's
elbow hub centre, measured as standard_innerframe.measure_joints() does; the cuff bottom is the forearm's lowest
point. This is how standard_innerframe.plan() moves the hand meshes (rigidly with the cuff).

Nodes (left; the right ends _R):
  hand_L                  the palm and the wrist block, origin at the wrist face centre (0, -0.6554762, 0)
    hand_index_1_L        first joint at the knuckle, its child hand_index_2_L the second joint
    hand_middle_1_L / _2_L, hand_ring_1_L / _2_L, hand_pinky_1_L / _2_L, hand_thumb_1_L / _2_L
Each joint node stands at its bone's head. Its local +X is the joint's hinge (the bone's local Z, signed so that a
positive turn closes the hand) and its extras carry {"fist_deg": the reference's fist angle}. The game closes a
finger by turning both its joints about local X by curl * fist_deg (FrameHandPose, 0 open .. 1 fist).

Triangles: the reference hand is 7224 triangles a side, most in nine hinge barrels of 640 faces with 64-sided end
caps. Each barrel becomes a BARREL_SIDES-sided prism on its own axis and its caps go; the panels stay as they are.
The hand stays under HAND_TRI_BUDGET (800) a side, outside the arm's own 2000.
Materials: the whole hand is StdFrame_White, hinge barrels included, as the reference draws it (owner, 2026-12-20:
the dark barrels did not match the reference hand).
"""
import json
import math
import os
import struct
import sys

REFERENCE = "innerframe_animation_handmade_pre_finger03.blend"
HAND_OBJECT = "Arm_L_Hand"
FOREARM_OBJECT = "Arm_L_Forearm"
FIST_ACTION = "RunCycle"
LIMB_WORLD_SCALE = 2.1
WRIST_Y = -0.6554762
HAND_TRI_BUDGET = 800
BARREL_SIDES = 10
BARREL_MIN_VERTS = 60  # components this big are hinge barrels or their caps
PALM_BONE = "Bone.022.R"
# piece -> (bone of the mech's left hand, parent piece)
JOINTS = (
    ("index_1", "Bone_Index_01.L", "hand"), ("index_2", "Bone_Index_02.L", "index_1"),
    ("middle_1", "Bone_Middle_01.L", "hand"), ("middle_2", "Bone_Middle_02.L", "middle_1"),
    ("ring_1", "Bone_Ring_01.L", "hand"), ("ring_2", "Bone_Ring_02.L", "ring_1"),
    ("pinky_1", "Bone_Pinky_01.L", "hand"), ("pinky_2", "Bone_Pinky_02.L", "pinky_1"),
    ("thumb_1", "Bone_Thumb_01.L", "hand"), ("thumb_2", "Bone_Thumb_02.L", "thumb_1"),
)
MATERIALS = {
    "StdFrame_White": ((0.86, 0.87, 0.88, 1.0), 0.1, 0.45),
    "StdFrame_Dark": ((0.05, 0.06, 0.08, 1.0), 0.85, 0.3),
}
DATA = os.path.join(os.path.dirname(os.path.abspath(globals().get("__file__", "") or "x")), "standard_hand_L.json")


# --- small vector helpers (plain Python, shared by both steps) ---------------------------------------------------

def _sub(a, b):
    return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]


def _add(a, b):
    return [a[0] + b[0], a[1] + b[1], a[2] + b[2]]


def _mul(a, k):
    return [a[0] * k, a[1] * k, a[2] * k]


def _dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def _cross(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def _norm(a):
    n = math.sqrt(_dot(a, a))
    return [a[0] / n, a[1] / n, a[2] / n] if n > 1e-12 else [0.0, 0.0, 0.0]


def _mat_t_vec(cols, v):
    """R^T v for a rotation given by its columns."""
    return [_dot(cols[0], v), _dot(cols[1], v), _dot(cols[2], v)]


def _mat_vec(cols, v):
    return [cols[0][k] * v[0] + cols[1][k] * v[1] + cols[2][k] * v[2] for k in range(3)]


def _quat_from_cols(cols):
    """(x, y, z, w) of the rotation whose columns are `cols`."""
    m00, m10, m20 = cols[0]
    m01, m11, m21 = cols[1]
    m02, m12, m22 = cols[2]
    tr = m00 + m11 + m22
    if tr > 0.0:
        s = math.sqrt(tr + 1.0) * 2.0
        return [(m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s, 0.25 * s]
    if m00 > m11 and m00 > m22:
        s = math.sqrt(1.0 + m00 - m11 - m22) * 2.0
        return [0.25 * s, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s]
    if m11 > m22:
        s = math.sqrt(1.0 + m11 - m00 - m22) * 2.0
        return [(m01 + m10) / s, 0.25 * s, (m12 + m21) / s, (m02 - m20) / s]
    s = math.sqrt(1.0 + m22 - m00 - m11) * 2.0
    return [(m02 + m20) / s, (m12 + m21) / s, 0.25 * s, (m10 - m01) / s]


# --- step 1: extract (Blender) -------------------------------------------------------------------------------------

def _components(faces):
    """Connected parts of a face list (vertices welded by position): lists of face indices."""
    parent = list(range(len(faces)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    owner = {}
    for fi, f in enumerate(faces):
        for p in f["pts"]:
            key = tuple(round(c, 5) for c in p)
            if key in owner:
                a, b = root(owner[key]), root(fi)
                if a != b:
                    parent[b] = a
            else:
                owner[key] = fi
    out = {}
    for fi in range(len(faces)):
        out.setdefault(root(fi), []).append(fi)
    return list(out.values())


def _prism(pts, axes):
    """A BARREL_SIDES-sided prism replacing a hinge barrel: the axis (of `axes`) about which the points' radial
    distance varies least, the points' extent along it and their largest radius. Returns triangles (point triples)."""
    centre = _mul([sum(p[k] for p in pts) for k in range(3)], 1.0 / len(pts))
    best = None
    for a in axes:
        a = _norm(a)
        radii = []
        for p in pts:
            d = _sub(p, centre)
            t = _dot(d, a)
            radii.append(math.sqrt(max(0.0, _dot(d, d) - t * t)))
        mean = sum(radii) / len(radii)
        spread = math.sqrt(sum((r - mean) ** 2 for r in radii) / len(radii))
        if best is None or spread < best[0]:
            best = (spread, a, max(radii))
    _spread, a, radius = best
    ts = [_dot(_sub(p, centre), a) for p in pts]
    t0, t1 = min(ts), max(ts)
    u = _norm(_cross(a, [1.0, 0.0, 0.0] if abs(a[0]) < 0.9 else [0.0, 1.0, 0.0]))
    v = _cross(a, u)
    ring = lambda t, i: _add(_add(centre, _mul(a, t)), _add(_mul(u, radius * math.cos(2 * math.pi * i / BARREL_SIDES)),  # noqa: E731
                                                             _mul(v, radius * math.sin(2 * math.pi * i / BARREL_SIDES))))
    tris = []
    n = BARREL_SIDES
    for i in range(n):
        j = (i + 1) % n
        tris.append(([ring(t0, i), ring(t0, j), ring(t1, j)], "side"))
        tris.append(([ring(t0, i), ring(t1, j), ring(t1, i)], "side"))
    for i in range(1, n - 1):
        tris.append(([ring(t1, 0), ring(t1, i + 1), ring(t1, i)], "cap"))
        tris.append(([ring(t0, 0), ring(t0, i), ring(t0, i + 1)], "cap"))
    return tris, centre, a


def extract(out_path: str = DATA) -> str:
    import bpy  # noqa: F401  (Blender only)
    if os.path.basename(bpy.data.filepath) != REFERENCE:
        raise RuntimeError("open %s (it is read, never saved)" % REFERENCE)
    arm = bpy.data.objects["Armature"]
    arm.data.pose_position = 'REST'
    bpy.context.view_layer.update()
    to_arm = lambda o: arm.matrix_world.inverted() @ o.matrix_world  # noqa: E731
    # The forearm: elbow hub centre (its highest 390-vertex part) and cuff bottom, as measure_joints().
    fore = bpy.data.objects[FOREARM_OBJECT]
    fm = to_arm(fore)
    fpts = [fm @ v.co for v in fore.data.vertices]
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(fore.data)
    bm.verts.ensure_lookup_table()
    seen, parts = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, comp = [v], []
        seen.add(v.index)
        while stack:
            x = stack.pop()
            comp.append(x.index)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index)
                    stack.append(y)
        parts.append(comp)
    bm.free()
    hubs = [c for c in parts if len(c) == 390]
    hub = max(hubs, key=lambda c: max(fpts[i].z for i in c))
    elbow = [(min(fpts[i][k] for i in hub) + max(fpts[i][k] for i in hub)) * 0.5 for k in range(3)]
    cuff = min(p.z for p in fpts)
    to_c = lambda p: [(p[0] - elbow[0]) / LIMB_WORLD_SCALE, (p[2] - cuff) / LIMB_WORLD_SCALE + WRIST_Y,  # noqa: E731
                      -(p[1] - elbow[1]) / LIMB_WORLD_SCALE]
    to_d = lambda d: [d[0], d[2], -d[1]]  # noqa: E731
    # The fist: each finger bone's turn in the fist action (constant over the action), about its local Z.
    action = bpy.data.actions[FIST_ACTION]
    try:
        fcurves = list(action.fcurves)
    except AttributeError:
        fcurves = [fc for layer in action.layers for strip in layer.strips for bag in strip.channelbags for fc in bag.fcurves]
    quat = {}
    finger_bones = {bone for _p, bone, _par in JOINTS}
    for fc in fcurves:
        if fc.data_path.endswith("rotation_quaternion") and '"' in fc.data_path:
            bone = fc.data_path.split('"')[1]
            if bone not in finger_bones:
                continue
            vals = [k.co[1] for k in fc.keyframe_points]
            if max(vals) - min(vals) > 1e-4:
                raise ValueError("%s %s[%d] is not constant in %s" % (bone, fc.data_path, fc.array_index, FIST_ACTION))
            quat.setdefault(bone, [1.0, 0.0, 0.0, 0.0])[fc.array_index] = vals[0]
    # Faces of the hand by bone (every vertex has one bone), in container units.
    hand = bpy.data.objects[HAND_OBJECT]
    hm = to_arm(hand)
    names = {g.index: g.name for g in hand.vertex_groups}
    bone_of_vert = []
    for v in hand.data.vertices:
        gs = [(g.weight, names[g.group]) for g in v.groups if g.weight > 0.0]
        if len(gs) != 1:
            raise ValueError("vertex %d has %d bones" % (v.index, len(gs)))
        bone_of_vert.append(gs[0][1])
    piece_of_bone = {PALM_BONE: "hand"}
    piece_of_bone.update({bone: piece for piece, bone, _p in JOINTS})
    faces = {}
    for poly in hand.data.polygons:
        bone = bone_of_vert[poly.vertices[0]]
        pts = [to_c(hm @ hand.data.vertices[i].co) for i in poly.vertices]
        faces.setdefault(piece_of_bone[bone], []).append({"pts": pts, "mat": "StdFrame_White"})
    # Joint frames (container units): origin at the bone head, local +X the hinge (signed to close), Y the bone.
    bones = arm.data.bones
    joints = {}
    for piece, bone, parent in JOINTS:
        b = bones[bone]
        q = quat[bone]
        if abs(q[1]) > 1e-4 or abs(q[2]) > 1e-4:
            raise ValueError("%s turns off its local Z in the fist: %s" % (bone, q))
        angle = 2.0 * math.degrees(math.atan2(q[3], q[0]))  # signed turn about local Z
        z_axis = [b.matrix_local[k][2] for k in range(3)]
        y_axis = [b.matrix_local[k][1] for k in range(3)]
        x_col = _norm(to_d(_mul(z_axis, 1.0 if angle >= 0.0 else -1.0)))
        y_col = to_d(y_axis)
        y_col = _norm(_sub(y_col, _mul(x_col, _dot(x_col, y_col))))
        z_col = _cross(x_col, y_col)
        joints[piece] = {"bone": bone, "parent": parent, "pivot": to_c(list(b.head_local)), "cols": [x_col, y_col, z_col],
                         "fist_deg": round(abs(angle), 4)}
    joints["hand"] = {"bone": PALM_BONE, "parent": None, "pivot": [0.0, WRIST_Y, 0.0], "cols": [[1, 0, 0], [0, 1, 0], [0, 0, 1]],
                      "fist_deg": 0.0}
    # Pieces: panels as they are (fan-triangulated), each hinge barrel a prism, its caps dropped.
    pieces = {}
    report = {}
    for piece, flist in faces.items():
        tris = []
        barrels = caps = degenerate = 0
        j = joints[piece]
        for comp in _components(flist):
            pts = {tuple(round(c, 6) for c in p) for fi in comp for p in flist[fi]["pts"]}
            if len(pts) < BARREL_MIN_VERTS:
                for fi in comp:
                    f = flist[fi]
                    for k in range(1, len(f["pts"]) - 1):
                        t = [f["pts"][0], f["pts"][k], f["pts"][k + 1]]
                        area = _cross(_sub(t[1], t[0]), _sub(t[2], t[0]))
                        if math.sqrt(_dot(area, area)) < 1e-10:
                            degenerate += 1  # a face with two vertices on one point draws nothing
                            continue
                        tris.append({"pts": t, "mat": f["mat"], "smooth": None})
                continue
            plist = [list(p) for p in pts]
            lo = [min(p[k] for p in plist) for k in range(3)]
            hi = [max(p[k] for p in plist) for k in range(3)]
            if min(hi[k] - lo[k] for k in range(3)) < 1e-4 or _flat(plist):
                caps += 1  # an end cap of a barrel: the prism has its own
                continue
            barrels += 1
            axes = [j["cols"][0], j["cols"][1], j["cols"][2], [1, 0, 0], [0, 1, 0], [0, 0, 1]]
            ptris, centre, axis = _prism(plist, axes)
            for t, kind in ptris:
                tris.append({"pts": t, "mat": "StdFrame_White", "smooth": (centre, axis) if kind == "side" else None})
        # Into the joint's own space.
        pivot, cols = j["pivot"], j["cols"]
        local = []
        for t in tris:
            item = {"pts": [_mat_t_vec(cols, _sub(p, pivot)) for p in t["pts"]], "mat": t["mat"]}
            if t["smooth"] is not None:
                c, a = t["smooth"]
                item["smooth"] = [_mat_t_vec(cols, _sub(c, pivot)), _mat_t_vec(cols, a)]
            local.append(item)
        pieces[piece] = local
        report[piece] = "%d triangles (%d barrels, %d caps and %d degenerate triangles dropped)" % (len(local), barrels, caps, degenerate)
    total = sum(len(t) for t in pieces.values())
    if total > HAND_TRI_BUDGET:
        raise ValueError("the hand is %d triangles, budget %d" % (total, HAND_TRI_BUDGET))
    data = {"source": REFERENCE, "elbow": elbow, "cuff_bottom": cuff, "joints": joints, "pieces": pieces,
            "triangles": total, "report": report}
    with open(out_path, "w", encoding="utf-8") as fh:
        json.dump(data, fh, separators=(",", ":"))
    return "%s: %d triangles; elbow %s, cuff %.4f; %s; fist %s" % (
        out_path, total, [round(c, 4) for c in elbow], cuff, report, {k: v["fist_deg"] for k, v in joints.items()})


def _flat(pts) -> bool:
    """True when the points lie in one plane (a 64-sided cap disc, possibly not axis-aligned)."""
    a, b = pts[0], None
    for p in pts[1:]:
        if math.sqrt(_dot(_sub(p, a), _sub(p, a))) > 1e-4:
            b = p
            break
    if b is None:
        return True
    n = None
    for p in pts:
        c = _cross(_sub(b, a), _sub(p, a))
        if math.sqrt(_dot(c, c)) > 1e-8:
            n = _norm(c)
            break
    if n is None:
        return True
    return max(abs(_dot(_sub(p, a), n)) for p in pts) < 1e-4


# --- step 2: add the hand to an arm GLB (plain Python) --------------------------------------------------------------

def _fixups():
    here = os.path.dirname(os.path.abspath(DATA))
    if here not in sys.path:
        sys.path.insert(0, here)
    import standard_fixups
    return standard_fixups


def _material_index(doc, name: str) -> int:
    for i, m in enumerate(doc.setdefault("materials", [])):
        if m.get("name") == name:
            return i
    rgba, metal, rough = MATERIALS[name]
    doc["materials"].append({"name": name, "doubleSided": True, "pbrMetallicRoughness": {
        "baseColorFactor": list(rgba), "metallicFactor": metal, "roughnessFactor": rough}})
    return len(doc["materials"]) - 1


def _mesh(doc, binary, fx, name, tris, mirror):
    """A glTF mesh from local triangles: one primitive per material, flat normals on panels and caps, radial normals
    on barrel sides. `mirror` reflects x (the right hand) and keeps the faces outward."""
    by_mat = {}
    for t in tris:
        pts = [list(p) for p in t["pts"]]
        if mirror:
            pts = [[-p[0], p[1], p[2]] for p in reversed(pts)]
        if "smooth" in t:
            c, a = [list(v) for v in t["smooth"]]
            if mirror:
                c, a = [-c[0], c[1], c[2]], [-a[0], a[1], a[2]]
            normals = []
            for p in pts:
                d = _sub(p, c)
                normals.append(_norm(_sub(d, _mul(a, _dot(d, a)))))
        else:
            n = _norm(_cross(_sub(pts[1], pts[0]), _sub(pts[2], pts[0])))
            normals = [n, n, n]
        by_mat.setdefault(t["mat"], []).append((pts, normals))
    prims = []
    for mat, items in by_mat.items():
        pos = [tuple(p) for pts, _n in items for p in pts]
        nor = [tuple(n) for _p, ns in items for n in ns]
        idx = [(i,) for i in range(len(pos))]
        prims.append({
            "attributes": {"POSITION": fx._add_accessor(doc, binary, pos, "VEC3", 5126, 34962),
                           "NORMAL": fx._add_accessor(doc, binary, nor, "VEC3", 5126, 34962)},
            "indices": fx._add_accessor(doc, binary, idx, "SCALAR", 5123 if len(pos) <= 65535 else 5125, 34963),
            "material": _material_index(doc, mat)})
    doc["meshes"].append({"name": name, "primitives": prims})
    return len(doc["meshes"]) - 1


def _mirror_cols(cols):
    """The right hand's joint frame: the left frame reflected in x, kept a rotation (X stays the closing hinge)."""
    x, y = cols[0], cols[1]
    x_r = [x[0], -x[1], -x[2]]
    y_r = [-y[0], y[1], y[2]]
    return [x_r, y_r, _cross(x_r, y_r)]


def add_hand(path: str, side: str, data_path: str = DATA) -> str:
    """Adds the hand nodes to an arm GLB (side "L" or "R"). Marks the file and does nothing the second time."""
    fx = _fixups()
    doc, binary = fx._read(path)
    if fx._done(doc, "standard_hand"):
        return "%s: hand already on" % path
    data = json.load(open(data_path, encoding="utf-8"))
    mirror = side == "R"
    joints = data["joints"]
    frames = {}
    for piece, j in joints.items():
        pivot = list(j["pivot"])
        cols = [list(c) for c in j["cols"]]
        if mirror:
            pivot = [-pivot[0], pivot[1], pivot[2]]
            cols = _mirror_cols(cols) if piece != "hand" else cols
        frames[piece] = (pivot, cols)
    nodes = doc["nodes"]
    index = {}
    order = ["hand"] + [p for p, _b, _par in JOINTS]
    for piece in order:
        pivot, cols = frames[piece]
        parent = joints[piece]["parent"]
        if parent is None:
            t, q = pivot, [0.0, 0.0, 0.0, 1.0]
        else:
            ppivot, pcols = frames[parent]
            t = _mat_t_vec(pcols, _sub(pivot, ppivot))
            rel = [_mat_t_vec(pcols, c) for c in cols]
            q = _quat_from_cols(rel)
        name = ("hand_%s" % side) if piece == "hand" else ("hand_%s_%s" % (piece, side))
        tris = data["pieces"].get(piece, [])
        node = {"name": name, "translation": [round(c, 7) for c in t], "rotation": [round(c, 9) for c in q]}
        if tris:
            node["mesh"] = _mesh(doc, binary, fx, name, tris, mirror)
        if piece != "hand":
            node["extras"] = {"fist_deg": joints[piece]["fist_deg"]}
        nodes.append(node)
        index[piece] = len(nodes) - 1
        if parent is None:
            doc["scenes"][doc.get("scene", 0)]["nodes"].append(index[piece])
        else:
            nodes[index[parent]].setdefault("children", []).append(index[piece])
    fx._write(path, doc, binary)
    return "%s: hand_%s with %d triangles, joints %s" % (path, side, data["triangles"], [nodes[i]["name"] for i in index.values()])


def add_all(out_dir: str) -> list:
    return [add_hand(os.path.join(out_dir, "standard_arm_left.glb"), "L"),
            add_hand(os.path.join(out_dir, "standard_arm_right.glb"), "R")]


if __name__ == "__main__":
    try:
        import bpy  # noqa: F401
        in_blender = True
    except ImportError:
        in_blender = False
    if in_blender:
        print(extract())
    else:
        for line in add_all(sys.argv[1]):
            print(line)
