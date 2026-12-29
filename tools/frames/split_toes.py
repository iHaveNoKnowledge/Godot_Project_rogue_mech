"""Gives the frame leg models their toe joint: moves the toe claws of leg_foot_L/R into nodes of their own,
leg_toe_L/R, which the game hangs on the toe hinge (scripts/mecha/foot_toes.gd).

    python tools/frames/split_toes.py assets/models/frames/standard_legs.glb [more *_legs.glb]

Run it after a leg model is rebuilt. Only the index lists are split: a loose piece of the foot goes to the toe node when
it reaches more than TOE_FROM_M in front of the ankle and is narrower than a cross beam. Vertices, materials and every
other node stay as they are. A file that already has its toe nodes is left alone. No Blender needed."""
import json
import struct
import sys

LIMB_WORLD_SCALE = 2.1  # metres per limb container unit (MechaScaleSystem.LIMB_WORLD_SCALE)
TOE_FROM_M = 0.43
BEAM_WIDTH_M = 0.34
_TYPE = {5121: ("B", 1), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
_COUNT = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def _read(path):
    raw = open(path, "rb").read()
    n = struct.unpack_from("<I", raw, 12)[0]
    return json.loads(raw[20:20 + n]), bytearray(raw[28 + n:])


def _write(path, doc, binary):
    while len(binary) % 4:
        binary.append(0)
    doc["buffers"][0]["byteLength"] = len(binary)
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(binary)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text)
        f.write(struct.pack("<I4s", len(binary), b"BIN\0") + binary)


def _values(doc, binary, index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    code, size = _TYPE[acc["componentType"]]
    n = _COUNT[acc["type"]]
    base, stride = view.get("byteOffset", 0) + acc.get("byteOffset", 0), view.get("byteStride", size * n)
    return [struct.unpack_from("<%d%s" % (n, code), binary, base + i * stride) for i in range(acc["count"])]


def _pieces(pos, idx):
    """Triangles grouped by loose piece (vertices at one place count as one)."""
    root, seen = list(range(len(pos))), {}

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i

    for i, p in enumerate(pos):
        root[find(i)] = find(seen.setdefault(tuple(round(c, 4) for c in p), i))
    tris = [idx[i:i + 3] for i in range(0, len(idx), 3)]
    for a, b, c in tris:
        root[find(b)] = find(a)
        root[find(c)] = find(a)
    out = {}
    for t in tris:
        out.setdefault(find(t[0]), []).append(t)
    return list(out.values())


def _is_toe(pos, tris):
    pts = [pos[i] for t in tris for i in t]
    reach = -min(p[2] for p in pts) * LIMB_WORLD_SCALE
    width = (max(p[0] for p in pts) - min(p[0] for p in pts)) * LIMB_WORLD_SCALE
    return reach > TOE_FROM_M and width < BEAM_WIDTH_M


def split(path):
    doc, binary = _read(path)
    if any(str(n.get("name", "")).startswith("leg_toe_") for n in doc["nodes"]):
        return "%s: toes already split" % path
    report = []

    def add_indices(tris, like):
        flat = [i for t in tris for i in t]
        while len(binary) % 4:
            binary.append(0)
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(binary), "byteLength": 4 * len(flat), "target": 34963})
        binary.extend(struct.pack("<%dI" % len(flat), *flat))
        doc["accessors"].append({"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5125, "count": len(flat), "type": "SCALAR"})
        return dict(like, indices=len(doc["accessors"]) - 1)

    for at, node in enumerate(list(doc["nodes"])):
        name = str(node.get("name", ""))
        if not name.startswith("leg_foot_") or "mesh" not in node:
            continue
        foot, toe, moved = [], [], 0
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            pos = _values(doc, binary, prim["attributes"]["POSITION"])
            keep, toes = [], []
            for tris in _pieces(pos, [v[0] for v in _values(doc, binary, prim["indices"])]):
                (toes if _is_toe(pos, tris) else keep).extend(tris)
            if keep:
                foot.append(add_indices(keep, prim) if toes else prim)
            if toes:
                toe.append(add_indices(toes, prim))
                moved += len(toes)
        if not toe:
            return "%s: no toe pieces found in %s" % (path, name)
        toe_name = name.replace("leg_foot_", "leg_toe_")
        doc["meshes"].append({"name": toe_name, "primitives": toe})
        # A mesh may be shared by both feet: give the foot its own.
        doc["meshes"].append({"name": name, "primitives": foot})
        node["mesh"] = len(doc["meshes"]) - 1
        twin = {k: v for k, v in node.items() if k in ("translation", "rotation", "scale", "matrix")}
        doc["nodes"].append(dict(twin, name=toe_name, mesh=len(doc["meshes"]) - 2))
        for owner in doc["scenes"] + doc["nodes"]:
            key = "children" if "children" in owner else "nodes"
            if at in owner.get(key, []):
                owner[key].append(len(doc["nodes"]) - 1)
        report.append("%s %d triangles" % (toe_name, moved))
    _write(path, doc, binary)
    return "%s: %s" % (path, ", ".join(report))


if __name__ == "__main__":
    for p in sys.argv[1:]:
        print(split(p))
