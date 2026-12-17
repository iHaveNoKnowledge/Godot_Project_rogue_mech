"""Adds left-hand mirrors of the baked one-handed sword clips to innerframe_attack_clips.glb.

The baked Mech_AttackSword / Mech_AttackSwordCombo clips swing with one arm only (the ActionForge
source is a right-hand swing). This tool writes Mech_AttackSwordL / Mech_AttackSwordComboL: the same
clips reflected across the mech's sagittal plane (x = 0 in skeleton space, the YZ plane).

Method (world-space, so it does not depend on the rig's left/right local axes being mirror images):
  1. Forward-kinematics the original clip at every key time T (all animated samplers share T).
  2. World rotation delta of every bone against its rest:  D = W * Wrest^-1.
  3. Reflect across x -> -x:  a rotation (x, y, z, w) becomes (x, -y, -z, w);  a vector's x is negated.
  4. A bone takes the reflected delta of its left/right partner (centre bones are their own partner):
        W'_b = reflect(D_partner) * Wrest_b,   local q'_b = W'_parent^-1 * W'_b.
  5. Animated translations follow the same rule through their parent's world rotation.
Keys, timing and interpolation are copied, so strike windows stay identical.

Usage:  python tools/mirror_attack_clips.py [glb]     (default scenes/mecha/animations/innerframe_attack_clips.glb)
Idempotent: existing *L mirror clips are replaced.
"""
import json
import math
import os
import struct
import sys

SOURCES = {"Mech_AttackSword": "Mech_AttackSwordL", "Mech_AttackSwordCombo": "Mech_AttackSwordComboL"}
DEFAULT_GLB = os.path.join(os.path.dirname(__file__), "..", "scenes", "mecha", "animations", "innerframe_attack_clips.glb")


# ---- quaternion (x, y, z, w) helpers -------------------------------------------------------
def qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (aw * bx + ax * bw + ay * bz - az * by,
            aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw,
            aw * bw - ax * bx - ay * by - az * bz)


def qinv(q):
    return (-q[0], -q[1], -q[2], q[3])


def qnorm(q):
    n = math.sqrt(sum(c * c for c in q)) or 1.0
    return tuple(c / n for c in q)


def qreflect(q):
    """Reflection across the YZ plane (x -> -x) of a rotation."""
    return (q[0], -q[1], -q[2], q[3])


def qrot(q, v):
    x, y, z, w = q
    u = (x, y, z)
    t = (2 * (u[1] * v[2] - u[2] * v[1]), 2 * (u[2] * v[0] - u[0] * v[2]), 2 * (u[0] * v[1] - u[1] * v[0]))
    c2 = (u[1] * t[2] - u[2] * t[1], u[2] * t[0] - u[0] * t[2], u[0] * t[1] - u[1] * t[0])
    return (v[0] + w * t[0] + c2[0], v[1] + w * t[1] + c2[1], v[2] + w * t[2] + c2[2])


def qslerp(a, b, t):
    d = sum(x * y for x, y in zip(a, b))
    if d < 0.0:
        b = tuple(-c for c in b)
        d = -d
    if d > 0.9995:
        return qnorm(tuple(x + (y - x) * t for x, y in zip(a, b)))
    th = math.acos(min(1.0, d))
    s = math.sin(th)
    k1, k2 = math.sin((1 - t) * th) / s, math.sin(t * th) / s
    return qnorm(tuple(k1 * x + k2 * y for x, y in zip(a, b)))


def partner_name(name):
    if name.startswith("piston_"):
        return name[:-2] if name.endswith(".L") else name + ".L"
    for a, b in (("_L_", "_R_"), ("_R_", "_L_")):
        if a in name:
            return name.replace(a, b)
    for a, b in (("_L", "_R"), ("_R", "_L"), (".L", ".R"), (".R", ".L")):
        if name.endswith(a):
            return name[:-len(a)] + b
    return name


# ---- GLB io ---------------------------------------------------------------------------------
def read_glb(path):
    raw = open(path, "rb").read()
    jl = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20:20 + jl].decode("utf-8")), bytearray(raw[20 + jl + 8:])


def write_glb(path, g, binary):
    g["buffers"][0]["byteLength"] = len(binary)
    js = json.dumps(g).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    binary.extend(b"\x00" * ((4 - len(binary) % 4) % 4))
    g["buffers"][0]["byteLength"] = len(binary)
    js = json.dumps(g).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(js) + 8 + len(binary)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(binary), 0x004E4942))
        f.write(binary)


_N = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}


def read_acc(g, binary, idx):
    acc = g["accessors"][idx]
    bv = g["bufferViews"][acc["bufferView"]]
    n = _N[acc["type"]]
    start = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = bv.get("byteStride", n * 4)
    return [struct.unpack_from("<%df" % n, binary, start + i * stride) for i in range(acc["count"])]


def add_acc(g, binary, rows, typ):
    binary.extend(b"\x00" * ((4 - len(binary) % 4) % 4))
    start = len(binary)
    for r in rows:
        binary.extend(struct.pack("<%df" % len(r), *r))
    g["bufferViews"].append({"buffer": 0, "byteOffset": start, "byteLength": len(binary) - start})
    acc = {"bufferView": len(g["bufferViews"]) - 1, "componentType": 5126, "count": len(rows), "type": typ}
    if typ == "SCALAR":
        acc["min"], acc["max"] = [min(r[0] for r in rows)], [max(r[0] for r in rows)]
    g["accessors"].append(acc)
    return len(g["accessors"]) - 1


# ---- mirroring --------------------------------------------------------------------------------
def mirror_clip(g, binary, src_name, dst_name):
    nodes = g["nodes"]
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get("children", []):
            parent[c] = i
    by_name = {n.get("name"): i for i, n in enumerate(nodes)}
    rest_q = [tuple(n.get("rotation", (0, 0, 0, 1))) for n in nodes]
    rest_t = [tuple(n.get("translation", (0, 0, 0))) for n in nodes]

    seen, topo = set(), []

    def visit(i):
        if i in seen:
            return
        seen.add(i)
        if i in parent:
            visit(parent[i])
        topo.append(i)
    for i in range(len(nodes)):
        visit(i)

    anim = next(a for a in g["animations"] if a["name"] == src_name)
    track = {}  # (node, path) -> (times, values, interpolation)
    for ch in anim["channels"]:
        s = anim["samplers"][ch["sampler"]]
        track[(ch["target"]["node"], ch["target"]["path"])] = (
            [r[0] for r in read_acc(g, binary, s["input"])], read_acc(g, binary, s["output"]),
            s.get("interpolation", "LINEAR"))
    key_times = max((t[0] for t in track.values()), key=len)
    for t in track.values():
        if len(t[0]) > 2 and t[0] != key_times:
            raise ValueError("animated samplers do not share key times")

    def sample(node, path, time, rest):
        tr = track.get((node, path))
        if tr is None:
            return rest
        times, vals, interp = tr
        if len(times) == 1 or time <= times[0]:
            return tuple(vals[0])
        if time >= times[-1]:
            return tuple(vals[-1])
        k = max(i for i in range(len(times)) if times[i] <= time)
        if interp == "STEP":
            return tuple(vals[k])
        f = (time - times[k]) / (times[k + 1] - times[k])
        if path == "rotation":
            return qslerp(tuple(vals[k]), tuple(vals[k + 1]), f)
        return tuple(a + (b - a) * f for a, b in zip(vals[k], vals[k + 1]))

    partner = [by_name.get(partner_name(n.get("name", "")), i) for i, n in enumerate(nodes)]

    def world(rots):
        w = [None] * len(nodes)
        for i in topo:
            w[i] = qmul(w[parent[i]], rots[i]) if i in parent else rots[i]
        return w

    w_rest = world(rest_q)
    # Only channels that really animate (more than the 2-key constant) are mirrored; a bone whose
    # partner animates is animated too.
    animated = {k for k, v in track.items() if len(v[0]) > 2}
    out_rot = {}
    out_tr = {}
    for node, path in animated:
        for target in (node, partner[node]):
            (out_rot if path == "rotation" else out_tr).setdefault(target, [])
    prev = {}
    for time in key_times:
        rots = [sample(i, "rotation", time, rest_q[i]) for i in range(len(nodes))]
        trs = [sample(i, "translation", time, rest_t[i]) for i in range(len(nodes))]
        w = world(rots)
        delta = [qmul(w[i], qinv(w_rest[i])) for i in range(len(nodes))]
        # Bones that get a track follow the reflected partner; every other bone keeps its rest local
        # rotation (exactly what the player will do), so the parent frames below are the real ones.
        w_new = [None] * len(nodes)
        for i in topo:
            if i in out_rot:
                w_new[i] = qnorm(qmul(qreflect(delta[partner[i]]), w_rest[i]))
                q = qnorm(qmul(qinv(w_new[parent[i]]), w_new[i])) if i in parent else w_new[i]
                if i in prev and sum(a * b for a, b in zip(q, prev[i])) < 0:
                    q = tuple(-c for c in q)
                prev[i] = q
                out_rot[i].append(q)
                w_new[i] = qmul(w_new[parent[i]], q) if i in parent else q
            else:
                w_new[i] = qmul(w_new[parent[i]], rest_q[i]) if i in parent else rest_q[i]
        for i in out_tr:
            p = partner[i]
            wp = w[parent[p]] if p in parent else (0.0, 0.0, 0.0, 1.0)
            v = qrot(wp, tuple(a - b for a, b in zip(trs[p], rest_t[p])))
            v = (-v[0], v[1], v[2])
            wn = w_new[parent[i]] if i in parent else (0.0, 0.0, 0.0, 1.0)
            local = qrot(qinv(wn), v)
            out_tr[i].append(tuple(a + b for a, b in zip(rest_t[i], local)))

    t_acc = add_acc(g, binary, [(t,) for t in key_times], "SCALAR")
    new = {"name": dst_name, "channels": [], "samplers": []}

    def add_channel(node, path, rows, typ):
        new["samplers"].append({"input": t_acc, "output": add_acc(g, binary, rows, typ), "interpolation": "LINEAR"})
        new["channels"].append({"sampler": len(new["samplers"]) - 1, "target": {"node": node, "path": path}})
    for i, rows in out_rot.items():
        add_channel(i, "rotation", rows, "VEC4")
    for i, rows in out_tr.items():
        add_channel(i, "translation", rows, "VEC3")
    g["animations"] = [a for a in g["animations"] if a["name"] != dst_name] + [new]
    return len(key_times)


def main(path):
    g, binary = read_glb(path)
    for src, dst in SOURCES.items():
        print(f"{src} -> {dst}: {mirror_clip(g, binary, src, dst)} keys")
    write_glb(path, g, binary)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else DEFAULT_GLB)
