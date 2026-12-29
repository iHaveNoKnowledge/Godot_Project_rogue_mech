"""Post-build fixes for the Standard frame GLBs, applied after standard_innerframe.build_game() writes them. Plain
Python (no bpy), so it runs inside Blender or from a shell; build_game() runs it on its output:

    python tools/frames/standard_fixups.py assets/models/frames

The body is not made here: tools/frames/torso.py builds it, with the owner's hand-made shoulder bridges and waist core
(ADR 0009).
slim_upper_arm(standard_arm_left/right.glb): the hand-made upper arm member was 0.211 container units across, wider
than the Heavy upper arm (0.184 at thickness 1.45). The member (and the pin on it), the parts of the upper arm that
reach below ARM_MEMBER_BELOW, shrink in width and depth by ARM_SLIM about the arm's axis, to 0.130: the forearm
member's width (0.127) and the thickness ladder (frame_shapes_verify check d). The shoulder ball, a part of its own,
and the forearm keep their shape.
Each step marks the file (asset extras) and does nothing the second time.
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import arm_length  # noqa: E402

def _add_accessor(doc, binary, values, acc_type, comp_type, target):
    """Appends `values` (tuples) as a new tightly packed accessor; returns its index."""
    comps = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc_type]
    fmt = {5126: "f", 5125: "I", 5123: "H"}[comp_type]
    flat = [c for v in values for c in v]
    data = struct.pack("<%d%s" % (len(flat), fmt), *flat)
    binary.extend(b"\0" * (-len(binary) % 4))
    view = {"buffer": 0, "byteOffset": len(binary), "byteLength": len(data)}
    if target:
        view["target"] = target
    doc["bufferViews"].append(view)
    binary.extend(data)
    acc = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": comp_type, "count": len(values), "type": acc_type}
    if acc_type == "VEC3" and comp_type == 5126:
        acc["min"] = [min(v[k] for v in values) for k in range(3)]
        acc["max"] = [max(v[k] for v in values) for k in range(3)]
    doc["accessors"].append(acc)
    return len(doc["accessors"]) - 1


def _primitive_of(doc, binary, prim, tris):
    """A copy of `prim` holding only the triangles `tris` (vertex index triples), with its own compact vertices."""
    used = sorted({i for t in tris for i in t})
    remap = {old: new for new, old in enumerate(used)}
    out = {k: v for k, v in prim.items() if k not in ("attributes", "indices")}
    out["attributes"] = {}
    for name, ai in prim["attributes"].items():
        acc = doc["accessors"][ai]
        values = _accessor(doc, binary, ai)
        out["attributes"][name] = _add_accessor(doc, binary, [values[i] for i in used], acc["type"], acc["componentType"], 34962)
    flat = [(remap[i],) for t in tris for i in t]
    out["indices"] = _add_accessor(doc, binary, flat, "SCALAR", 5125 if len(used) > 65535 else 5123, 34963)
    return out


def _read(path):
    data = open(path, "rb").read()
    jlen = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + jlen])
    rest = data[20 + jlen:]
    blen = struct.unpack_from("<I", rest, 0)[0]
    return doc, bytearray(rest[8:8 + blen])


def _write(path, doc, binary):
    binary = bytes(binary) + b"\0" * (-len(binary) % 4)
    doc["buffers"][0]["byteLength"] = len(binary)
    js = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    js += b" " * (-len(js) % 4)
    body = struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(binary), b"BIN\0") + binary
    open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)


def _accessor(doc, binary, i):
    acc = doc["accessors"][i]
    view = doc["bufferViews"][acc["bufferView"]]
    comps = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
    fmt, size = {5126: ("f", 4), 5125: ("I", 4), 5123: ("H", 2), 5121: ("B", 1)}[acc["componentType"]]
    stride = view.get("byteStride", size * comps)
    base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    return [struct.unpack_from("<%d%s" % (comps, fmt), binary, base + k * stride) for k in range(acc["count"])]


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


# The hand-made upper arm member reaches below this (container units) and slims by ARM_SLIM (slim_upper_arm).
ARM_MEMBER_BELOW = -0.30
ARM_SLIM = 0.616


def _done(doc, step):
    """True when the step already ran on this file; marks it otherwise."""
    extras = doc.setdefault("asset", {}).setdefault("extras", {})
    if extras.get(step):
        return True
    extras[step] = True
    return False


def _parts(pos, idx):
    """Connected parts of a triangle list (vertices welded by position): a list of vertex index sets."""
    weld = {}
    for i, p in enumerate(pos):
        weld.setdefault(tuple(round(c, 4) for c in p), []).append(i)
    parent = list(range(len(pos)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for group in weld.values():
        for i in group[1:]:
            parent[root(i)] = root(group[0])
    for t in range(0, len(idx), 3):
        a = root(idx[t])
        for k in (1, 2):
            b = root(idx[t + k])
            if a != b:
                parent[b] = a
    out = {}
    for i in range(len(pos)):
        out.setdefault(root(i), set()).add(i)
    return list(out.values())


def slim_upper_arm(path: str) -> str:
    doc, binary = _read(path)
    if _done(doc, "standard_fixups_slim_upper_arm"):
        return "%s: already slim" % path
    moved = 0
    for node in doc["nodes"]:
        if not str(node.get("name", "")).startswith("arm_upper_") or "mesh" not in node:
            continue
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            pos = _accessor(doc, binary, prim["attributes"]["POSITION"])
            idx = [i[0] for i in _accessor(doc, binary, prim["indices"])]
            acc = doc["accessors"][prim["attributes"]["POSITION"]]
            view = doc["bufferViews"][acc["bufferView"]]
            stride = view.get("byteStride", 12)
            base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
            for part in _parts(pos, idx):
                if min(pos[i][1] for i in part) >= ARM_MEMBER_BELOW:
                    continue  # the shoulder ball
                for i in part:
                    x, y, z = pos[i]
                    struct.pack_into("<3f", binary, base + i * stride, x * ARM_SLIM, y, z * ARM_SLIM)
                    pos[i] = (x * ARM_SLIM, y, z * ARM_SLIM)
                    moved += 1
            acc["min"] = [min(p[k] for p in pos) for k in range(3)]
            acc["max"] = [max(p[k] for p in pos) for k in range(3)]
    _write(path, doc, binary)
    return "%s: upper arm member slimmed x%.3f (%d vertices)" % (path, ARM_SLIM, moved)


# How far the toes reach in front of the ankle, metres: the Heavy and roller feet the pelvis grounding was tuned on
# (0.716 and 0.717 m). The hand-made toe claws reached 0.94 m, and the trailing foot's claw tip, its ground contact
# in a pulse dash, swung so far that the grounding left both feet 0.035 m in the air for two frames.
FOOT_TOE_REACH_M = 0.717


def fit_feet(path: str) -> str:
    """Shortens the toe claws (each foot's vertices in front of the ankle, -z) to FOOT_TOE_REACH_M."""
    doc, binary = _read(path)
    if _done(doc, "standard_fixups_fit_feet"):
        return "%s: feet already fitted" % path
    out = []
    for node in doc["nodes"]:
        if not str(node.get("name", "")).startswith("leg_foot_") or "mesh" not in node:
            continue
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            acc = doc["accessors"][prim["attributes"]["POSITION"]]
            view = doc["bufferViews"][acc["bufferView"]]
            stride = view.get("byteStride", 12)
            base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
            pos = _accessor(doc, binary, prim["attributes"]["POSITION"])
            reach = -min(p[2] for p in pos) * LIMB_WORLD_SCALE
            k = min(1.0, FOOT_TOE_REACH_M / reach)
            for i, (x, y, z) in enumerate(pos):
                if z < 0.0:
                    pos[i] = (x, y, z * k)
                    struct.pack_into("<3f", binary, base + i * stride, *pos[i])
            acc["min"] = [min(p[k2] for p in pos) for k2 in range(3)]
            acc["max"] = [max(p[k2] for p in pos) for k2 in range(3)]
            out.append("%s toes %.3f -> %.3f m" % (node["name"], reach, reach * k))
    _write(path, doc, binary)
    return "%s: %s" % (path, ", ".join(out))


LIMB_WORLD_SCALE = 2.1  # metres per limb container unit (MechaScaleSystem.LIMB_WORLD_SCALE)

ARM_BOLT_C = 0.05  # arm parts lower than this (bolts, pins) keep their shape when the arm gets longer


def lengthen_arm(path: str) -> str:
    """Longer, slimmer arms (arm_length.py, ADR 0009): the upper arm and forearm members stretch between their joints and
    every arm part slims by ARM_WIDTH; the hand keeps its hand-made shape."""
    doc, binary = _read(path)
    if _done(doc, "standard_fixups_lengthen_arm"):
        return "%s: already long" % path
    for node in doc["nodes"]:
        name = str(node.get("name", ""))
        if name in ("hand_L", "hand_R"):
            x, y, z = node["translation"]
            node["translation"] = [x, arm_length.stretch(y, arm_length.LOWER), z]
        band = arm_length.UPPER if name.startswith("arm_upper_") else arm_length.LOWER if name.startswith("arm_forearm_") else None
        if band is None or "mesh" not in node:
            continue
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            acc = doc["accessors"][prim["attributes"]["POSITION"]]
            view = doc["bufferViews"][acc["bufferView"]]
            stride = view.get("byteStride", 12)
            base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
            pos = _accessor(doc, binary, prim["attributes"]["POSITION"])
            for part in _parts(pos, [i[0] for i in _accessor(doc, binary, prim["indices"])]):
                part = sorted(part)
                for i, y in zip(part, arm_length.stretch_part([pos[i][1] for i in part], band, ARM_BOLT_C)):
                    pos[i] = (pos[i][0] * arm_length.ARM_WIDTH, y, pos[i][2] * arm_length.ARM_WIDTH)
                    struct.pack_into("<3f", binary, base + i * stride, *pos[i])
            acc["min"] = [min(p[c] for p in pos) for c in range(3)]
            acc["max"] = [max(p[c] for p in pos) for c in range(3)]
    _write(path, doc, binary)
    return "%s: elbow %.3f m below the shoulder, wrist %.3f m below the elbow" % (
        path, arm_length.ELBOW_M, arm_length.WRIST_DROP_C * LIMB_WORLD_SCALE)


def detail_all(out_dir: str) -> list:
    import standard_details
    return [standard_details.apply(sys.modules[__name__], os.path.join(out_dir, f)) for f in (
        "standard_arm_left.glb", "standard_arm_right.glb", "standard_legs.glb")]


def apply_all(out_dir: str) -> list:
    out = []
    for side in ("left", "right"):
        out.append(slim_upper_arm(os.path.join(out_dir, "standard_arm_%s.glb" % side)))
        out.append(lengthen_arm(os.path.join(out_dir, "standard_arm_%s.glb" % side)))
    out.append(fit_feet(os.path.join(out_dir, "standard_legs.glb")))
    # The owner's hand-made hand with fingers (tools/frames/standard_hand.py, from standard_hand_L.json).
    import standard_hand
    out += standard_hand.add_all(out_dir)
    # Steel colours and mechanical detail, last: it draws on the finished pieces.
    out += detail_all(out_dir)
    import torso
    out.append(torso.build("standard", out_dir))
    return out


if __name__ == "__main__":
    for line in apply_all(sys.argv[1]):
        print(line)
