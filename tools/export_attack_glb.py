"""Cleans a raw Blender glTF export of innerframe attack clips for MechaClipRetarget.

Input: a GLB exported from the innerframe armature (bones named like innerframe_animation_handmade.blend).
Output: a GLB whose joint nodes use canonical MechaRig names (via export_innerframe_glb.BONE_MAP)
and whose only animations are the Mech_Attack* clips. Unlike the run cleaner, it does NOT rename
actions to 'run' and does NOT transfer hip bob, because attack clips have their own timing.

Usage: python tools/export_attack_glb.py <raw.glb> <out.glb>
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(__file__))
from export_innerframe_glb import BONE_MAP  # noqa: E402

KEEP_PREFIX = "Mech_Attack"


def clean_attack_glb(input_path: str, output_path: str) -> bool:
    if not os.path.exists(input_path):
        print(f"Error: input file {input_path} not found.")
        return False

    with open(input_path, "rb") as f:
        raw = f.read()

    json_len = struct.unpack("<I", raw[12:16])[0]
    g = json.loads(raw[20:20 + json_len].decode("utf-8"))
    bin_chunk = bytearray(raw[20 + json_len + 8:])

    # Rename every node that is a known innerframe bone to its canonical MechaRig name.
    renamed = 0
    for n in g.get("nodes", []):
        old = n.get("name")
        if old in BONE_MAP:
            n["name"] = BONE_MAP[old]
            renamed += 1
    print(f"Renamed {renamed} nodes to canonical MechaRig names.")

    # Keep only attack clips. Blender writes ARP and other actions too; they are dropped here.
    kept = [a for a in g.get("animations", []) if str(a.get("name", "")).startswith(KEEP_PREFIX)]
    g["animations"] = kept
    print("Kept animations:", [a["name"] for a in kept])
    if not kept:
        print("Error: no Mech_Attack clips found in input.")
        return False

    g["buffers"][0]["byteLength"] = len(bin_chunk)
    new_json = json.dumps(g).encode("utf-8")
    new_json += b" " * ((4 - (len(new_json) % 4)) % 4)
    bin_chunk.extend(b"\x00" * ((4 - (len(bin_chunk) % 4)) % 4))

    total = 12 + 8 + len(new_json) + 8 + len(bin_chunk)
    os.makedirs(os.path.dirname(output_path) or ".", exist_ok=True)
    with open(output_path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<II", len(new_json), 0x4E4F534A))
        f.write(new_json)
        f.write(struct.pack("<II", len(bin_chunk), 0x004E4942))
        f.write(bin_chunk)
    print(f"Attack GLB written to {output_path} ({os.path.getsize(output_path)} bytes).")
    return True


def _read_glb(path: str):
    raw = open(path, "rb").read()
    jl = struct.unpack("<I", raw[12:16])[0]
    g = json.loads(raw[20:20 + jl].decode("utf-8"))
    binary = bytearray(raw[20 + jl + 8:])
    return g, binary


_ELEM = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def _accessor_bytes(g: dict, binary: bytearray, acc_idx: int) -> bytes:
    acc = g["accessors"][acc_idx]
    if acc.get("componentType") != 5126:
        raise ValueError("attack clip accessors must be float32")
    if "sparse" in acc:
        raise ValueError("sparse accessors are not supported")
    bv = g["bufferViews"][acc["bufferView"]]
    elem = _ELEM[acc["type"]] * 4
    stride = bv.get("byteStride", elem)
    start = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    count = acc["count"]
    if stride == elem:
        return bytes(binary[start:start + count * elem])
    return b"".join(bytes(binary[start + i * stride:start + i * stride + elem]) for i in range(count))


def merge_attack_into_base(base_path: str, attack_path: str, out_path: str,
                           keep_existing: bool = False, only=None) -> bool:
    """Writes a GLB that keeps the base skin/meshes and carries only the attack animations.

    Channels are re-targeted to base joint nodes by name. Channels whose node is not
    present in the base skeleton are dropped. The base file is not modified.
    keep_existing: keep the base's own animations (a clip from attack_path with the same name
    replaces it). only: when given, take just these clip names from attack_path.
    """
    bg, bbin = _read_glb(base_path)
    ag, abin = _read_glb(attack_path)

    base_nodes: dict = {}
    for i, n in enumerate(bg.get("nodes", [])):
        name = n.get("name")
        if name in base_nodes:
            print(f"Error: duplicate node name in base: {name}")
            return False
        base_nodes[name] = i

    attack_anims = [a for a in ag.get("animations", []) if str(a.get("name", "")).startswith(KEEP_PREFIX)]
    if only is not None:
        attack_anims = [a for a in attack_anims if a["name"] in only]
    if not attack_anims:
        print("Error: attack GLB has no Mech_Attack animations.")
        return False

    def add_accessor(data: bytes, count: int, acc_type: str, min_max_values=None) -> int:
        pad = (4 - (len(bbin) % 4)) % 4
        bbin.extend(b"\x00" * pad)
        start = len(bbin)
        bbin.extend(data)
        bv_idx = len(bg["bufferViews"])
        bg["bufferViews"].append({"buffer": 0, "byteOffset": start, "byteLength": len(data)})
        acc = {"bufferView": bv_idx, "componentType": 5126, "count": count, "type": acc_type}
        if min_max_values is not None:
            acc["min"], acc["max"] = min_max_values
        bg["accessors"].append(acc)
        return len(bg["accessors"]) - 1

    out_anims = []
    dropped = 0
    for anim in attack_anims:
        new_anim = {"name": anim["name"], "channels": [], "samplers": []}
        sampler_map: dict = {}
        for ch in anim.get("channels", []):
            src_node = ag["nodes"][ch["target"]["node"]].get("name")
            if src_node not in base_nodes:
                dropped += 1
                continue
            s_idx = ch["sampler"]
            if s_idx not in sampler_map:
                s = anim["samplers"][s_idx]
                in_bytes = _accessor_bytes(ag, abin, s["input"])
                in_count = ag["accessors"][s["input"]]["count"]
                in_vals = struct.unpack(f"<{in_count}f", in_bytes)
                in_acc = add_accessor(in_bytes, in_count, "SCALAR", ([min(in_vals)], [max(in_vals)]))
                out_acc_src = ag["accessors"][s["output"]]
                out_bytes = _accessor_bytes(ag, abin, s["output"])
                out_acc = add_accessor(out_bytes, out_acc_src["count"], out_acc_src["type"])
                new_anim["samplers"].append({"input": in_acc, "output": out_acc,
                                             "interpolation": s.get("interpolation", "LINEAR")})
                sampler_map[s_idx] = len(new_anim["samplers"]) - 1
            new_anim["channels"].append({"sampler": sampler_map[s_idx],
                                         "target": {"node": base_nodes[src_node], "path": ch["target"]["path"]}})
        out_anims.append(new_anim)

    if keep_existing:
        new_names = {a["name"] for a in out_anims}
        out_anims = [a for a in bg.get("animations", []) if a.get("name") not in new_names] + out_anims
    bg["animations"] = out_anims
    bg["buffers"][0]["byteLength"] = len(bbin)
    new_json = json.dumps(bg).encode("utf-8")
    new_json += b" " * ((4 - (len(new_json) % 4)) % 4)
    bbin.extend(b"\x00" * ((4 - (len(bbin) % 4)) % 4))
    total = 12 + 8 + len(new_json) + 8 + len(bbin)
    os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<II", len(new_json), 0x4E4F534A))
        f.write(new_json)
        f.write(struct.pack("<II", len(bbin), 0x004E4942))
        f.write(bbin)
    print(f"Merged {len(out_anims)} attack clips into {out_path} ({os.path.getsize(out_path)} bytes); "
          f"dropped {dropped} channels for nodes absent from the base skeleton.")
    return True


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "append":
        # append <base_with_clips.glb> <attack_clean.glb> <out.glb> <clip> [<clip> ...]
        base, attack, out = sys.argv[2], sys.argv[3], sys.argv[4]
        names = sys.argv[5:] or None
        sys.exit(0 if merge_attack_into_base(base, attack, out, keep_existing=True, only=names) else 1)
    if len(sys.argv) > 1 and sys.argv[1] == "merge":
        base = sys.argv[2] if len(sys.argv) > 2 else "scenes/mecha/animations/innerframe_run_cycle_clean.glb"
        attack = sys.argv[3] if len(sys.argv) > 3 else "scratch/attack_clips_clean.glb"
        out = sys.argv[4] if len(sys.argv) > 4 else "scratch/innerframe_attack_clips.glb"
        sys.exit(0 if merge_attack_into_base(base, attack, out) else 1)
    src = sys.argv[1] if len(sys.argv) > 1 else "scratch/attack_clips_raw.glb"
    dst = sys.argv[2] if len(sys.argv) > 2 else "scratch/attack_clips_clean.glb"
    sys.exit(0 if clean_attack_glb(src, dst) else 1)
