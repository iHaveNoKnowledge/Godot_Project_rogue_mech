"""The hand of every frame (ADR 0016): a mechanical hand of solid blocks, redrawn 2026-12-29 after the owner's picture.

Proportions: the fist is 0.58 m over the four fingers and 0.82 m from the wrist to its end, longer than wide. A finger
is three blocks on paired hinge discs; every block is closed on all sides. The thumb is three blocks too: it stands on the
front of the palm and folds over the middle blocks of the index and the middle finger.

The skeleton is the one FrameHandPose bends: hand_<side> / hand_<finger>_1_<side> / _2_ / _3_, each joint's hinge on its
local +X, the block along local -Y, its back on +Z. Extras per joint: grip_deg (curl 1, round a handle) and fist_deg (an
empty hand). The model's rest pose is the open hand.

All frames wear the same hand in their own metal:
  Standard (01)          standard_arm_*.glb: takes the place of the owner's first hand (standard_hand.py), whose fingers were
                         open shells; its data stays in standard_hand_L.json
  Alaya-Vijnana (02)     valkyrion_hand_left / _right.glb (the arm itself has no model)
  Roller, Heavy (03, 04) medium_arm_*.glb, heavy_arm_*.glb

    pip install bpy==5.3.1
    python tools/frames/frame_hands.py assets/models/frames

Runs again on finished files: it takes the hand off and puts the new one on. Run it after build_frame_models.py rewrites an
arm. Numbers are metres in Godot axes from the wrist face, for the LEFT hand (-X outward, +X toward the body, -Z front).
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import arm_length  # noqa: E402
import standard_fixups as fx  # noqa: E402
import standard_hand as sh  # noqa: E402

UNIT = sh.LIMB_WORLD_SCALE
WRIST_Y = -0.465 - arm_length.LOWER[2]  # PartMeshManager.FRAME_MODEL_WRIST_Y
TRI_BUDGET = 2600

FINGERS = ("index", "middle", "ring", "pinky")
PITCH, WIDE, THICK = 0.147, 0.136, 0.148          # finger to finger; a finger's width and thickness
KNUCKLE = (-0.150, -0.720)                        # (x, y) of the knuckle hinges
LENGTHS = {"index": (0.265, 0.262, 0.135), "middle": (0.272, 0.268, 0.135), "ring": (0.268, 0.262, 0.135), "pinky": (0.258, 0.246, 0.125)}
FIST = (84.0, 95.0, 75.0)
GRIP = (64.0, 72.0, 42.0)
DISC = 0.064                                      # hinge disc radius
# The thumb as it lies on the fist: its hinges and its tip, and the way each block's inner face looks.
THUMB = ((0.020, -0.150, -0.345), (0.110, -0.350, -0.400), (0.272, -0.470, -0.350), (0.284, -0.515, -0.100))
THUMB_INNER = ((-0.2, 0.0, 1.0), (-0.75, 0.1, 0.65), (-1.0, 0.0, 0.0))
THUMB_OPEN = (0.20, -0.62, -0.76)                 # where the first block points when the hand is open
THUMB_GRIP = 0.80                                 # of the fist's angles
THUMB_SIZE = ((0.196, 0.190), (0.166, 0.158), (0.150, 0.126))

# (base colour, metallic, roughness); names an arm already has keep the arm's own material
METAL = {
    "standard": {"body": "StdFrame_Panel", "plate": "StdFrame_Panel", "disc": "StdFrame_Steel", "dark": "StdFrame_Joint"},
    "lattice": {"body": ("Hand_Block", (0.13, 0.145, 0.17, 1.0), 0.45, 0.45), "plate": ("Hand_Panel", (0.19, 0.21, 0.245, 1.0), 0.35, 0.5),
                "disc": ("Hand_Pin", (0.42, 0.45, 0.49, 1.0), 0.55, 0.32), "dark": ("Hand_Joint", (0.022, 0.026, 0.034, 1.0), 0.4, 0.5)},
    "solid": {"body": ("Hand_Block", (0.040, 0.050, 0.068, 1.0), 0.35, 0.45), "plate": ("Hand_Panel", (0.075, 0.09, 0.12, 1.0), 0.3, 0.5),
              "disc": ("Hand_Pin", (0.36, 0.38, 0.43, 1.0), 0.6, 0.32), "dark": ("Hand_Joint", (0.012, 0.014, 0.018, 1.0), 0.3, 0.6)},
}
IDENTITY = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]


# --- geometry: {"pts": three points, "mat": slot} in a piece's own space, metres ------------------------------------

def _tris(part, slots):
    import bmesh
    from armor_kit import MATS
    bmesh.ops.triangulate(part.bm, faces=part.bm.faces)
    return [{"pts": [list(v.co) for v in f.verts], "mat": slots[MATS[f.material_index]]} for f in part.bm.faces if f.calc_area() > 1e-9]


SLOTS = {"paint": "body", "paint2": "plate", "steel": "disc", "dark": "dark"}


def _disc(x0, x1, r, n, mat, caps=True):
    """A hinge disc on the X axis; its rim is shaded round."""
    ring = [(r * math.cos(2 * math.pi * k / n), r * math.sin(2 * math.pi * k / n)) for k in range(n)]
    out = []
    for k in range(n):
        (a, b), (c, d) = ring[k], ring[(k + 1) % n]
        for pts in ([[x0, a, b], [x1, a, b], [x1, c, d]], [[x0, a, b], [x1, c, d], [x0, c, d]]):
            nrm = sh._cross(sh._sub(pts[1], pts[0]), sh._sub(pts[2], pts[0]))
            out.append({"pts": pts if nrm[1] * (a + c) + nrm[2] * (b + d) > 0 else pts[::-1], "mat": mat, "smooth": [[0, 0, 0], [1, 0, 0]]})
    if caps:
        for x, s in ((x0, -1), (x1, 1)):
            for k in range(1, n - 1):
                pts = [[x, *ring[0]], [x, *ring[k]], [x, *ring[k + 1]]]
                nrm = sh._cross(sh._sub(pts[1], pts[0]), sh._sub(pts[2], pts[0]))
                out.append({"pts": pts if nrm[0] * s > 0 else pts[::-1], "mat": mat})
    return out


def _hinge(w, r=DISC):
    """Two discs with a gap between them and a dark pin behind."""
    out = _disc(-w * 0.12, w * 0.12, r * 0.70, 8, "dark", False)
    for s in (-1, 1):
        a, b = sorted((s * w * 0.09, s * w * 0.40))
        out += _disc(a, b, r, 10, "disc")
    return out


def _block(length, w, t, last=False, roll=0.0):
    """One finger block: closed, its ends cut back on the inside so two of them fold to a right angle, its back edges bevelled."""
    from armor_kit import Part
    from mathutils import Matrix
    p = Part("block")
    h = t / 2
    back, inner = 0.030, h * 0.95
    end = [(-(length - back), h), (-(length - inner), -h)] if not last else [(-(length - 0.05), h), (-length, h - 0.05), (-length, -h + 0.03), (-(length - 0.03), -h)]
    poly = [(-inner, -h), (-back, h)] + end
    m = Matrix.Rotation(roll, 4, "Y")
    p.prism([(z, y) for y, z in poly], -w / 2, w / 2, "x", "paint", 0.013, m=m)
    return _tris(p, SLOTS)


def _palm():
    from armor_kit import Part
    sys.path.append(os.path.join(HERE, "..", "armor"))
    from limbs import hull
    p = Part("hand")
    half = 1.5 * PITCH + WIDE / 2
    kx, ky = KNUCKLE
    h = THICK / 2
    p.cyl((-0.03, 0.05, 0), (-0.03, -0.09, 0), 0.150, n=12, mat="dark")
    # The palm itself, down to the knuckles.
    p.prism([(kx - h, -0.075), (-0.055, -0.075), (-0.055, ky + h * 0.95 + 0.012), (kx - h, ky + 0.030)], -half, half, "z", "paint", 0.012)
    # The back: one big faceted plate, wide at the knuckles, its lower end over them.
    outer = [(-half * 0.80, -0.045), (half * 0.80, -0.045), (half * 1.03, -0.21), (half * 1.03, ky + 0.09), (half * 0.88, ky - 0.012), (-half * 0.88, ky - 0.012), (-half * 1.03, ky + 0.09), (-half * 1.03, -0.21)]
    b = kx - h
    hull(p, [(b + 0.025, y, z) for z, y in outer] + [(b - 0.030, y, z) for z, y in outer] + [(b - 0.078, y * 0.80 - 0.055, z * 0.72) for z, y in outer], "paint2", 0.010)
    # The heel of the palm, in two blocks; the fingertips close down on it.
    for z0, z1, x1, y1 in ((-0.055, half, 0.180, -0.385), (-half, -0.085, 0.115, -0.365)):
        hull(p, [(x, y, z) for z in (z0, z1) for x, y in ((-0.07, -0.070), (x1 - 0.045, -0.070), (x1, -0.125), (x1 - 0.015, y1), (-0.07, y1 - 0.015))], "paint", 0.012)
    hull(p, [(x, y, z) for z in (-half + 0.03, -half - 0.055) for x, y in ((-0.10, -0.080), (0.085, -0.080), (0.100, -0.150), (0.060, -0.235), (-0.10, -0.235))], "paint", 0.012)  # the thumb's root
    return _tris(p, SLOTS)


# --- joints ---------------------------------------------------------------------------------------------------------

def _rot_x(deg):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return [[1, 0, 0], [0, c, s], [0, -s, c]]


def _mul(a, b):
    """Rotation product of two column lists."""
    return [sh._mat_vec(a, c) for c in b]


def hand_data():
    """{piece: {"parent", "cols", "pivot", "grip", "fist"}} of the open hand, and {piece: triangles}. Metres."""
    import bpy  # noqa: F401  (gives bmesh and mathutils)
    sys.path.append(os.path.join(HERE, "..", "armor"))
    joints = {"hand": {"parent": None, "cols": IDENTITY, "pivot": [0.0, 0.0, 0.0]}}
    pieces = {"hand": _palm()}
    hinge = [[0.0, 0.0, 1.0], [0.0, 1.0, 0.0], [-1.0, 0.0, 0.0]]  # turning about +Z closes the left hand toward +X
    for i, name in enumerate(FINGERS):
        y, parent = KNUCKLE[1], "hand"
        for k, length in enumerate(LENGTHS[name]):
            piece = "%s_%d" % (name, k + 1)
            joints[piece] = {"parent": parent, "cols": hinge, "pivot": [KNUCKLE[0], y, (i - 1.5) * PITCH], "grip": GRIP[k], "fist": FIST[k]}
            pieces[piece] = _hinge(WIDE) + _block(length, WIDE, THICK, k == 2)
            y -= length
            parent = piece
    # The thumb is drawn as it lies on the fist, then opened hinge by hinge.
    d = [sh._norm(THUMB_OPEN)] + [sh._norm(sh._sub(THUMB[k + 1], THUMB[k])) for k in range(3)]
    lay, turn = [], []
    for k in range(3):
        x = sh._norm(sh._cross(d[k], d[k + 1]))
        y = [-c for c in d[k + 1]]
        lay.append([x, y, sh._cross(x, y)])
        turn.append(math.degrees(math.acos(max(-1.0, min(1.0, sh._dot(d[k], d[k + 1]))))))
    parent, rest, at = "hand", IDENTITY, [0.0, 0.0, 0.0]
    for k in range(3):
        before, origin = (lay[k - 1], THUMB[k - 1]) if k else (IDENTITY, [0.0, 0.0, 0.0])
        rel = [sh._mat_t_vec(before, c) for c in lay[k]]
        at = sh._add(at, sh._mat_vec(rest, sh._mat_t_vec(before, sh._sub(THUMB[k], origin))))
        rest = _mul(rest, _mul(rel, _rot_x(-turn[k])))
        piece = "thumb_%d" % (k + 1)
        joints[piece] = {"parent": parent, "cols": rest, "pivot": at, "grip": turn[k] * THUMB_GRIP, "fist": turn[k]}
        w, t = THUMB_SIZE[k]
        inner = sh._mat_t_vec(lay[k], sh._norm(THUMB_INNER[k]))
        length = math.sqrt(sum(c * c for c in sh._sub(THUMB[k + 1], THUMB[k])))
        pieces[piece] = _hinge(w, DISC * 0.96) + _block(length, w, t, k == 2, math.atan2(-inner[0], -inner[2]))
        parent = piece
    total = sum(len(t) for t in pieces.values())
    if total > TRI_BUDGET:
        raise ValueError("the hand is %d triangles, budget %d" % (total, TRI_BUDGET))
    return joints, pieces, total


# --- files ----------------------------------------------------------------------------------------------------------

def _strip(doc, binary):
    """Takes the hand nodes off and drops the data only they used."""
    keep = [i for i, n in enumerate(doc["nodes"]) if not n.get("name", "").startswith("hand_")]
    if len(keep) == len(doc["nodes"]):
        return binary
    new = {o: k for k, o in enumerate(keep)}
    doc["nodes"] = [doc["nodes"][i] for i in keep]
    for n in doc["nodes"] + doc["scenes"]:
        key = "children" if "children" in n else "nodes"
        if key in n:
            n[key] = [new[c] for c in n[key] if c in new]
    used = sorted({n["mesh"] for n in doc["nodes"] if "mesh" in n})
    doc["meshes"] = [doc["meshes"][i] for i in used]
    for n in doc["nodes"]:
        if "mesh" in n:
            n["mesh"] = used.index(n["mesh"])
    out, views, accs, vmap, amap = bytearray(), [], [], {}, {}

    def view(i):
        if i not in vmap:
            v = dict(doc["bufferViews"][i])
            a = v.get("byteOffset", 0)
            out.extend(b"\0" * (-len(out) % 4))
            v["byteOffset"] = len(out)
            out.extend(binary[a:a + v["byteLength"]])
            vmap[i] = len(views)
            views.append(v)
        return vmap[i]

    def accessor(i):
        if i not in amap:
            a = dict(doc["accessors"][i])
            a["bufferView"] = view(a["bufferView"])
            amap[i] = len(accs)
            accs.append(a)
        return amap[i]

    for m in doc["meshes"]:
        for p in m["primitives"]:
            p["attributes"] = {k: accessor(v) for k, v in p["attributes"].items()}
            if "indices" in p:
                p["indices"] = accessor(p["indices"])
    for im in doc.get("images", []):
        if "bufferView" in im:
            im["bufferView"] = view(im["bufferView"])
    doc["accessors"], doc["bufferViews"] = accs, views
    return out


def put_hand(path, side, metal, data=None):
    """Puts the hand on an arm GLB (side "L" or "R"), in place of the one it has. A missing file is made: the hand alone."""
    joints, pieces, total = data or hand_data()
    if os.path.exists(path):
        doc, binary = fx._read(path)
        binary = _strip(doc, binary)
    else:
        doc, binary = {"asset": {"version": "2.0", "generator": "frame_hands.py"}, "scene": 0, "scenes": [{"nodes": []}], "nodes": [], "meshes": [],
                       "accessors": [], "bufferViews": [], "buffers": [{"byteLength": 0}], "materials": []}, bytearray()
    names = {}
    for slot, m in METAL[metal].items():
        if isinstance(m, tuple):
            sh.MATERIALS[m[0]] = m[1:]
            for o in doc["materials"]:
                if o["name"] == m[0]:
                    o["pbrMetallicRoughness"] = {"baseColorFactor": list(m[1]), "metallicFactor": m[2], "roughnessFactor": m[3]}
        names[slot] = m[0] if isinstance(m, tuple) else m
    mirror = side == "R"
    placed, index = {}, {}
    for piece, j in joints.items():
        pivot, cols = list(j["pivot"]), j["cols"]
        if mirror:
            pivot[0] = -pivot[0]
            cols = sh._mirror_cols(cols) if piece != "hand" else cols
        placed[piece] = (pivot, cols)
        if j["parent"] is None:
            at, q = [0.0, WRIST_Y, 0.0], [0.0, 0.0, 0.0, 1.0]
        else:
            ppivot, pcols = placed[j["parent"]]
            at = [c / UNIT for c in sh._mat_t_vec(pcols, sh._sub(pivot, ppivot))]
            q = sh._quat_from_cols([sh._mat_t_vec(pcols, c) for c in cols])
        name = "hand_%s" % side if piece == "hand" else "hand_%s_%s" % (piece, side)
        tris = [dict(t, pts=[[c / UNIT for c in p] for p in t["pts"]], mat=names[t["mat"]]) for t in pieces[piece]]
        node = {"name": name, "translation": [round(c, 7) for c in at], "rotation": [round(c, 9) for c in q], "mesh": sh._mesh(doc, binary, fx, name, tris, mirror)}
        if piece != "hand":
            node["extras"] = {"grip_deg": round(j["grip"], 3), "fist_deg": round(j["fist"], 3)}
        doc["nodes"].append(node)
        index[piece] = len(doc["nodes"]) - 1
        if j["parent"] is None:
            doc["scenes"][doc.get("scene", 0)]["nodes"].append(index[piece])
        else:
            doc["nodes"][index[j["parent"]]].setdefault("children", []).append(index[piece])
    fx._write(path, doc, binary)
    return "%s: hand_%s, %d triangles" % (path, side, total)


FILES = (("standard_arm_%s.glb", "standard"), ("medium_arm_%s.glb", "lattice"), ("heavy_arm_%s.glb", "lattice"), ("valkyrion_hand_%s.glb", "solid"))


def add_all(out_dir):
    data = hand_data()
    return [put_hand(os.path.join(out_dir, f % name), side, metal, data) for f, metal in FILES for name, side in (("left", "L"), ("right", "R"))]


if __name__ == "__main__":
    print("\n".join(add_all(sys.argv[1])))
