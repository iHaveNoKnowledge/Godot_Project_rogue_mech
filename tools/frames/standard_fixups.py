"""Post-build fixes for the Standard frame GLBs, applied after standard_innerframe.build_game() writes them. Plain
Python (no bpy), so it runs inside Blender or from a shell; build_game() runs it on its output:

    python tools/frames/standard_fixups.py assets/models/frames

cockpit(standard_body_frame.glb): a rear-opening cockpit (frame shapes spec 4.7). The owner's hand-made cockpit was
not made to open at the rear: its seat sits inside the body's panels and its rear door covers only the back plate.
On the exported GLB (container units, origin at the Body pivot) this step:
  - puts seat_frame under a CockpitSeat empty (the build_frame_models contract). Godot seats the pilot mannequin
    at the CockpitSeat origin, so the empty stands at PILOT_AT, where the pilot sits on the seat, and the seat mesh
    moves by SEAT_SHIFT (up and back) so its frame clears the WaistCore and fits the pilot;
  - cuts the body shell where the pilot sits (PILOT_PARTS around PILOT_AT) and along the way the seat and the
    pilot slide out (CORRIDOR), and behind the door's face over its footprint (DOOR_SLIDE), so the seat and the
    door slide clear. Only triangles that overlap a box are dropped;
  - flattens the back of the dash plate, which reached 0.04 container units (0.066 m) into the cockpit tub volume
    every body holds (TUB_BOX), at the tub's front face;
  - moves the hinged shoulder bridges (shell parts reaching past BRIDGE_FROM_X) out of tub_shell into their own mesh,
    SHOULDER_BRIDGE under CockpitTub, so the body armour wraps the cockpit and not the shoulder hardware;
    split_bridge() later makes them two hinged bones on the shoulder axis.
  Both meshes get their own compact vertex data.
  FrameVariantData.HATCH_TRAVEL_BY_MODEL / SEAT_TRAVEL_BY_MODEL carry the travels for this GLB; frame_shapes_verify
  (check h) and cockpit_rear_access_verify prove the result.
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

PILOT_AT = (0.0, 0.11, 0.17)
SEAT_SHIFT = (0.0, 0.05, 0.10)
GROW = 0.01
# The pilot mannequin's parts around its origin (PartMeshManager._create_cockpit_pilot_mannequin), container units.
PILOT_PARTS = (
    ((-0.0834, -0.1718, -0.0046), (0.0834, 0.1004, 0.1951)),  # torso
    ((-0.0536, 0.1369, 0.1130), (0.0536, 0.2441, 0.2203)),  # head
    ((-0.1370, -0.0886, -0.1030), (0.1370, -0.0067, 0.0554)),  # thighs
    ((-0.0953, -0.3032, -0.2046), (0.0953, -0.0777, -0.0811)),  # shins
)
# The way out: the seat frame and the pilot, swept straight back from closed (z from the pilot's feet) past the rear.
CORRIDOR = ((-0.28, -0.34, -0.05), (0.28, 0.51, 3.0))
# The door's footprint behind its front face.
DOOR_SLIDE = ((-0.375, -0.4666, 0.875), (0.375, 0.5034, 3.0))
# The cockpit tub every body holds (frame_shapes_verify TUB_BOX_M, Body-local metres / 1.68).
TUB_BOX = ((-0.2393, -0.3333, -0.4792), (0.2393, 0.3333, 0.4464))
# The cockpit body is 0.40 container units (0.67 m) to a side; shell parts that reach further out are the hinged
# shoulder bridges, which go to their own mesh (SHOULDER_BRIDGE, under CockpitTub). Like the slid-out shoulder axles
# they are joint hardware: the body armour does not wrap them (PartMeshManager._enclose_body_model).
BRIDGE_FROM_X = 0.45
SHOULDER_BRIDGE = "shoulder_bridge"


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


def tri_box(tri, lo, hi) -> bool:
    """Separating-axis test: does the triangle overlap the axis-aligned box?"""
    c = tuple((lo[k] + hi[k]) * 0.5 for k in range(3))
    h = tuple((hi[k] - lo[k]) * 0.5 for k in range(3))
    v = [_sub(p, c) for p in tri]
    e = [_sub(v[1], v[0]), _sub(v[2], v[1]), _sub(v[0], v[2])]
    axes = [(1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0)]
    tests = list(axes) + [_cross(e[0], e[1])] + [_cross(a, ed) for a in axes for ed in e]
    for ax in tests:
        if _dot(ax, ax) < 1e-18:
            continue
        p = [_dot(x, ax) for x in v]
        r = sum(h[k] * abs(ax[k]) for k in range(3))
        if min(p) > r or max(p) < -r:
            return False
    return True


def _grow(box, g):
    return (tuple(x - g for x in box[0]), tuple(x + g for x in box[1]))


def cut_boxes():
    boxes = [_grow(((lo[0] + PILOT_AT[0], lo[1] + PILOT_AT[1], lo[2] + PILOT_AT[2]),
                    (hi[0] + PILOT_AT[0], hi[1] + PILOT_AT[1], hi[2] + PILOT_AT[2])), GROW) for lo, hi in PILOT_PARTS]
    return boxes + [CORRIDOR, DOOR_SLIDE]


def cockpit(path: str) -> str:
    doc, binary = _read(path)
    if _done(doc, "standard_fixups_cockpit"):
        return "%s: cockpit already open" % path
    nodes = doc["nodes"]
    names = {n.get("name"): i for i, n in enumerate(nodes)}
    seat_frame = names["seat_frame"]
    if "CockpitSeat" not in names:
        for n in nodes:
            if seat_frame in n.get("children", []):
                n["children"].remove(seat_frame)
        nodes.append({"name": "CockpitSeat", "children": [seat_frame]})
        doc["scenes"][doc.get("scene", 0)]["nodes"].append(len(nodes) - 1)
        names["CockpitSeat"] = len(nodes) - 1
    nodes[names["CockpitSeat"]]["translation"] = list(PILOT_AT)
    nodes[seat_frame]["translation"] = [SEAT_SHIFT[k] - PILOT_AT[k] for k in range(3)]
    # Flatten the dash plate, cut the shell, and move the shoulder bridges to their own mesh.
    mesh = doc["meshes"][nodes[names["tub_shell"]]["mesh"]]
    flattened = _clear_tub_front(doc, binary, mesh)
    boxes = cut_boxes()
    dropped = kept = 0
    bridge_prims, shell_prims = [], []
    for prim in mesh["primitives"]:
        pos = _accessor(doc, binary, prim["attributes"]["POSITION"])
        idx = [i[0] for i in _accessor(doc, binary, prim["indices"])]
        bridge = set()
        for part in _parts(pos, idx):
            if max(abs(pos[i][0]) for i in part) > BRIDGE_FROM_X:
                bridge |= part
        shell_tris, bridge_tris = [], []
        for t in range(0, len(idx), 3):
            tri = (idx[t], idx[t + 1], idx[t + 2])
            if tri[0] in bridge:
                bridge_tris.append(tri)
            elif any(tri_box([pos[i] for i in tri], lo, hi) for lo, hi in boxes):
                dropped += 1
            else:
                shell_tris.append(tri)
        kept += len(shell_tris)
        if bridge_tris:
            bridge_prims.append(_primitive_of(doc, binary, prim, bridge_tris))
        if shell_tris:
            shell_prims.append(_primitive_of(doc, binary, prim, shell_tris))
    mesh["primitives"] = shell_prims
    if bridge_prims:
        doc["meshes"].append({"name": SHOULDER_BRIDGE, "primitives": bridge_prims})
        nodes.append({"name": SHOULDER_BRIDGE, "mesh": len(doc["meshes"]) - 1})
        nodes[names["CockpitTub"]]["children"].append(len(nodes) - 1)
    _write(path, doc, binary)
    return "%s: CockpitSeat at %s, seat moved %s, shell %d triangles kept, %d cut, %d in the shoulder bridges, dash parts flattened %d" % (
        path, PILOT_AT, SEAT_SHIFT, kept, dropped, sum(len(_accessor(doc, binary, bp["indices"])) // 3 for bp in bridge_prims), flattened)


def _clear_tub_front(doc, binary, mesh) -> int:
    """A shell part that holds a front corner of the cockpit tub volume (TUB_BOX: the hand-made dash plate) is
    flattened at the tub's front face: its vertices behind it move to TUB_BOX's front, less 0.005."""
    lo, hi = TUB_BOX
    n = 0
    for prim in mesh["primitives"]:
        pos = _accessor(doc, binary, prim["attributes"]["POSITION"])
        idx = [i[0] for i in _accessor(doc, binary, prim["indices"])]
        acc = doc["accessors"][prim["attributes"]["POSITION"]]
        view = doc["bufferViews"][acc["bufferView"]]
        stride = view.get("byteStride", 12)
        base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        used = set(idx)
        for part in _parts(pos, idx):
            part = [i for i in part if i in used]
            if not part:
                continue
            pmin = [min(pos[i][k] for i in part) for k in range(3)]
            pmax = [max(pos[i][k] for i in part) for k in range(3)]
            corners = [(x, y, lo[2]) for x in (lo[0], hi[0]) for y in (lo[1], hi[1])]
            holds = any(all(pmin[k] <= c[k] <= pmax[k] for k in range(3)) for c in corners)
            if not (holds and pmin[2] < lo[2] < pmax[2] < 0.0):
                continue
            for i in part:
                x, y, z = pos[i]
                if z > lo[2] - 0.005:
                    struct.pack_into("<3f", binary, base + i * stride, x, y, lo[2] - 0.005)
                    pos[i] = (x, y, lo[2] - 0.005)
            n += 1
        acc["min"] = [min(p[k] for p in pos) for k in range(3)]
        acc["max"] = [max(p[k] for p in pos) for k in range(3)]
    return n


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
WORLD_SCALE = 1.68  # metres per body container unit (MechaScaleSystem.WORLD_SCALE)
# The Standard default shoulder span (ShoulderSpan.DEFAULT_SPAN) and the shoulder joint height on the body, metres.
STANDARD_SPAN_M = 2.014
SHOULDER_Y_M = 0.42
SHOULDER_BAND_M = 0.10  # frame_shapes_verify SHOULDER_BAND
BRIDGE_ROOT_X = 0.38  # where the bridges leave the cockpit wall, container units
BRIDGE_GAP_M = 0.005


ARM_BOLT_C = 0.05  # arm parts lower than this (bolts, pins) keep their shape when the arm gets longer


def lengthen_arm(path: str) -> str:
    """Longer arms (arm_length.py, 2026-12-22): the upper arm and forearm members stretch between their joints; the
    shoulder ball, the elbow, the wrist face and the hand keep their hand-made shape."""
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
                    pos[i] = (pos[i][0], y, pos[i][2])
                    struct.pack_into("<3f", binary, base + i * stride, *pos[i])
            acc["min"] = [min(p[c] for p in pos) for c in range(3)]
            acc["max"] = [max(p[c] for p in pos) for c in range(3)]
    _write(path, doc, binary)
    return "%s: elbow %.3f m below the shoulder, wrist %.3f m below the elbow" % (
        path, arm_length.ELBOW_M, arm_length.WRIST_DROP_C * LIMB_WORLD_SCALE)


def fit_bridge(body_path: str, arm_path: str) -> str:
    """The hinged shoulder bridges reached 0.137 m into the arm's shoulder ball at the default span (their end at
    1.766 m, the ball's inner surface at 1.629 m). Each bridge shortens in x, from its root at the cockpit wall
    (BRIDGE_ROOT_X) out, so its end at the shoulder height stops BRIDGE_GAP_M short of the ball's inner surface."""
    doc, binary = _read(body_path)
    if _done(doc, "standard_fixups_fit_bridge"):
        return "%s: bridges already fitted" % body_path
    adoc, abin = _read(arm_path)
    inner = None
    for node in adoc["nodes"]:
        if str(node.get("name", "")).startswith("arm_upper_") and "mesh" in node:
            for prim in adoc["meshes"][node["mesh"]]["primitives"]:
                pts = _accessor(adoc, abin, prim["attributes"]["POSITION"])
                left = node["name"].endswith("_L")
                reach = min(-p[0] if left else p[0] for p in pts)  # inboard: +x for the left arm, -x for the right
                inner = STANDARD_SPAN_M + reach * LIMB_WORLD_SCALE if inner is None else min(inner, STANDARD_SPAN_M + reach * LIMB_WORLD_SCALE)
    end_cu = (inner - BRIDGE_GAP_M) / WORLD_SCALE
    names = {n.get("name"): n for n in doc["nodes"]}
    mesh = doc["meshes"][names[SHOULDER_BRIDGE]["mesh"]]
    band_lo, band_hi = (SHOULDER_Y_M - SHOULDER_BAND_M) / WORLD_SCALE, (SHOULDER_Y_M + SHOULDER_BAND_M) / WORLD_SCALE
    allpos = []
    for prim in mesh["primitives"]:
        allpos += _accessor(doc, binary, prim["attributes"]["POSITION"])
    band_max = max(abs(p[0]) for p in allpos if band_lo <= p[1] <= band_hi)
    k = (end_cu - BRIDGE_ROOT_X) / (band_max - BRIDGE_ROOT_X)
    for prim in mesh["primitives"]:
        acc = doc["accessors"][prim["attributes"]["POSITION"]]
        view = doc["bufferViews"][acc["bufferView"]]
        stride = view.get("byteStride", 12)
        base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        pos = _accessor(doc, binary, prim["attributes"]["POSITION"])
        for i, (x, y, z) in enumerate(pos):
            if abs(x) > BRIDGE_ROOT_X:
                x = (BRIDGE_ROOT_X + (abs(x) - BRIDGE_ROOT_X) * k) * (1.0 if x > 0.0 else -1.0)
                pos[i] = (x, y, z)
                struct.pack_into("<3f", binary, base + i * stride, x, y, z)
        acc["min"] = [min(p[c] for p in pos) for c in range(3)]
        acc["max"] = [max(p[c] for p in pos) for c in range(3)]
    _write(body_path, doc, binary)
    return "%s: ball inner surface %.3f m; bridge end at the shoulders %.3f -> %.3f m (x%.3f from the root)" % (
        body_path, inner, band_max * WORLD_SCALE, end_cu * WORLD_SCALE, k)


SHOULDER_Y_CU = SHOULDER_Y_M / WORLD_SCALE


def split_bridge(body_path: str) -> str:
    """The shoulder bridges become two bones, shoulder_bridge_L and _R, each hinged at the cockpit wall
    (BRIDGE_ROOT_X, the shoulder height, z 0) so PartMeshManager can aim it at its arm's shoulder joint every frame
    (ShoulderBridgeRig). The hand-made bridges sat 0.43 m in front of the shoulder axis (z -0.40..-0.11 container
    units); each moves back so its middle lies on the axis, over the hips as seen from the side."""
    doc, binary = _read(body_path)
    if _done(doc, "standard_fixups_split_bridge"):
        return "%s: bridges already split" % body_path
    nodes = doc["nodes"]
    old = next(n for n in nodes if n.get("name") == SHOULDER_BRIDGE)
    mesh = doc["meshes"][old["mesh"]]
    allpos = []
    for prim in mesh["primitives"]:
        allpos += _accessor(doc, binary, prim["attributes"]["POSITION"])
    zc = (min(p[2] for p in allpos) + max(p[2] for p in allpos)) / 2.0
    halves = {}
    for side, tag in ((1.0, "R"), (-1.0, "L")):
        root = (side * BRIDGE_ROOT_X, SHOULDER_Y_CU, 0.0)
        prims = []
        for prim in mesh["primitives"]:
            pos = _accessor(doc, binary, prim["attributes"]["POSITION"])
            idx = [i[0] for i in _accessor(doc, binary, prim["indices"])]
            tris = [(idx[t], idx[t + 1], idx[t + 2]) for t in range(0, len(idx), 3) if pos[idx[t]][0] * side > 0.0]
            if not tris:
                continue
            new = _primitive_of(doc, binary, prim, tris)
            acc = doc["accessors"][new["attributes"]["POSITION"]]
            view = doc["bufferViews"][acc["bufferView"]]
            base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
            moved = [(x - root[0], y - root[1], z - zc) for x, y, z in _accessor(doc, binary, new["attributes"]["POSITION"])]
            for i, v in enumerate(moved):
                struct.pack_into("<3f", binary, base + i * view.get("byteStride", 12), *v)
            acc["min"] = [min(v[c] for v in moved) for c in range(3)]
            acc["max"] = [max(v[c] for v in moved) for c in range(3)]
            prims.append(new)
        doc["meshes"].append({"name": SHOULDER_BRIDGE + "_" + tag, "primitives": prims})
        halves[tag] = {"name": SHOULDER_BRIDGE + "_" + tag, "mesh": len(doc["meshes"]) - 1, "translation": list(root)}
    old.clear()
    old.update(halves["R"])  # the old node becomes the right bridge; the left one is new
    nodes.append(halves["L"])
    tub = next(n for n in nodes if n.get("name") == "CockpitTub")
    tub["children"].append(len(nodes) - 1)
    _write(body_path, doc, binary)
    return "%s: bridges split at the cockpit wall, moved back %.3f m onto the shoulder axis" % (body_path, -zc * WORLD_SCALE)


def detail_all(out_dir: str) -> list:
    import standard_details
    return [standard_details.apply(sys.modules[__name__], os.path.join(out_dir, f)) for f in (
        "standard_body_frame.glb", "standard_arm_left.glb", "standard_arm_right.glb", "standard_legs.glb")]


def apply_all(out_dir: str) -> list:
    out = [cockpit(os.path.join(out_dir, "standard_body_frame.glb"))]
    for side in ("left", "right"):
        out.append(slim_upper_arm(os.path.join(out_dir, "standard_arm_%s.glb" % side)))
        out.append(lengthen_arm(os.path.join(out_dir, "standard_arm_%s.glb" % side)))
    out.append(fit_bridge(os.path.join(out_dir, "standard_body_frame.glb"), os.path.join(out_dir, "standard_arm_right.glb")))
    out.append(split_bridge(os.path.join(out_dir, "standard_body_frame.glb")))
    out.append(fit_feet(os.path.join(out_dir, "standard_legs.glb")))
    # The owner's hand-made hand with fingers (tools/frames/standard_hand.py, from standard_hand_L.json).
    import standard_hand
    out += standard_hand.add_all(out_dir)
    # Steel colours and mechanical detail, last: it draws on the finished pieces.
    out += detail_all(out_dir)
    return out


if __name__ == "__main__":
    for line in apply_all(sys.argv[1]):
        print(line)
