"""Bakes an ActionForge (Quaternius UAL / UE-mannequin) clip onto the innerframe armature in Blender.

Run inside Blender (for example through the Blender MCP: exec(open(path).read())) with the
innerframe armature in the scene. Call bake(src_glb, src_action, out_action).

Why not copy rotations: the source rests in a T-pose (upper arm along X) while the innerframe arms
hang down (upper arm along -Z). A world-space rotation delta applied to a different rest points the
limb somewhere else. So each limb bone is first turned from its own rest onto the source's rest
direction (ALIGN), then the source's world-space delta is applied. The result points every mapped
segment where the source segment points and keeps the source twist.

Axes: the source faces Blender -Y, the innerframe faces +Y (AGENTS.md), so source motion is mapped
with a 180 deg turn about Z (M). Source *_l is on +X and lands on innerframe *.R (-X), which
export_innerframe_glb.BONE_MAP names *_L: the mech's own left.

Pelvis and feet are not aligned: their rest directions differ by design (the mech pelvis bone
points down, a flat mech foot vs an angled mannequin foot), so aligning would flip the hip mesh or
tilt the feet into the floor. They take the source delta only.
"""
import math

import bpy
from mathutils import Matrix, Vector

TARGET = "Armature.001"
M3 = Matrix.Rotation(math.pi, 3, "Z")
Y = Vector((0.0, 1.0, 0.0))

# (source bone, innerframe bone, align rest direction)
PAIRS = [
    ("pelvis", "pelvis", False),
    ("spine_01", "abs", True),
    ("spine_02", "Bone", True),
    ("spine_03", "Bone.001", True),
    ("neck_01", "Bone.032", True),
    ("Head", "Bone.033", True),
    ("clavicle_l", "Bone.002.R", True),
    ("upperarm_l", "Bone.019.R", True),
    ("lowerarm_l", "Bone.020.R", True),
    ("hand_l", "Bone.022.R", True),
    ("clavicle_r", "Bone.002.L", True),
    ("upperarm_r", "Bone.019.L", True),
    ("lowerarm_r", "Bone.020.L", True),
    ("hand_r", "Bone.022.L", True),
    ("thigh_l", "Bone.006.R", True),
    ("calf_l", "Bone.007.R", True),
    ("foot_l", "Bone.014.R", False),
    ("thigh_r", "Bone.006.L", True),
    ("calf_r", "Bone.007.L", True),
    ("foot_r", "Bone.014.L", False),
]


def _depth(bone) -> int:
    d = 0
    while bone.parent:
        bone = bone.parent
        d += 1
    return d


def _import_source(src_glb: str, src_action: str):
    before = set(bpy.data.objects.keys())
    bpy.ops.import_scene.gltf(filepath=src_glb)
    new = [o for o in bpy.data.objects if o.name not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    act = bpy.data.actions.get(src_action)
    if act is None:
        raise RuntimeError(f"action {src_action} not found after importing {src_glb}")
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = act
    return arm, act, new


def bake(src_glb: str, src_action: str, out_action: str) -> dict:
    scn = bpy.context.scene
    vl = bpy.context.view_layer
    tgt = bpy.data.objects[TARGET]
    src, act, imported = _import_source(src_glb, src_action)

    pairs = sorted(PAIRS, key=lambda p: _depth(tgt.data.bones[p[1]]))
    align = {}
    for s, d, do_align in pairs:
        if not do_align:
            align[d] = Matrix.Identity(3)
            continue
        src_rest_dir = (M3 @ (src.matrix_world.to_3x3() @ src.data.bones[s].matrix_local.to_3x3() @ Y)).normalized()
        tgt_rest_dir = (tgt.data.bones[d].matrix_local.to_3x3() @ Y).normalized()
        align[d] = tgt_rest_dir.rotation_difference(src_rest_dir).to_matrix()

    # Hip height ratio scales the pelvis bob from the 1.8 m source to the mech.
    src_hip = src.data.bones["pelvis"].head_local
    tgt_hip = tgt.data.bones["pelvis"].head_local
    scale = tgt_hip.z / max(src_hip.z, 0.001)
    roots = [b.name for b in tgt.data.bones if b.parent is None]

    for pb in tgt.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    if tgt.animation_data is None:
        tgt.animation_data_create()
    old = bpy.data.actions.get(out_action)
    if old is not None:
        tgt.animation_data.action = None
        bpy.data.actions.remove(old)
    out = bpy.data.actions.new(out_action)
    out.use_fake_user = True
    tgt.animation_data.action = out

    first, last = int(act.frame_range[0]), int(act.frame_range[1])
    src_pelvis_rest = src.matrix_world @ src.data.bones["pelvis"].head_local
    for f in range(first, last + 1):
        scn.frame_set(f)
        vl.update()
        bob = M3 @ ((src.matrix_world @ src.pose.bones["pelvis"].matrix).to_translation() - src_pelvis_rest) * scale
        # Roots carry the bob so the legs root and the pelvis move together.
        for r in roots:
            pb = tgt.pose.bones[r]
            rest = pb.bone.matrix_local
            pb.matrix = Matrix.Translation(rest.to_translation() + bob) @ rest.to_3x3().to_4x4()
            vl.update()
            pb.keyframe_insert("location", frame=f)
            pb.keyframe_insert("rotation_quaternion", frame=f)
        for s, d, _ in pairs:
            spb = src.pose.bones[s]
            dpb = tgt.pose.bones[d]
            rs = (src.matrix_world @ spb.matrix).to_3x3()
            rs0 = (src.matrix_world @ spb.bone.matrix_local).to_3x3()
            delta = M3 @ (rs @ rs0.inverted()) @ M3.inverted()
            rd = delta @ align[d] @ dpb.bone.matrix_local.to_3x3()
            dpb.matrix = Matrix.Translation(dpb.matrix.to_translation()) @ rd.to_4x4()
            vl.update()
            dpb.keyframe_insert("rotation_quaternion", frame=f)

    for o in imported:
        bpy.data.objects.remove(o, do_unlink=True)
    return {"action": out.name, "frames": (first, last), "fps": scn.render.fps, "bob_scale": scale}
