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


if __name__ == "__main__":
    src = sys.argv[1] if len(sys.argv) > 1 else "scratch/attack_clips_raw.glb"
    dst = sys.argv[2] if len(sys.argv) > 2 else "scratch/attack_clips_clean.glb"
    sys.exit(0 if clean_attack_glb(src, dst) else 1)
