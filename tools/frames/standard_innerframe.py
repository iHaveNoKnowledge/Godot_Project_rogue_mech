"""Standard frame from the owner's hand-made inner frame, fitted to the ADR 0008 joint layout.

Source: scratch/innerframe_animation_handmade_pre_loopfix_2026-10-29.blend (gitignored; the thin white frame the
owner wants back). Its rig is Blender's generic names: the mech's LEFT side (-X) is driven by the ".R" bones.

Run inside Blender 5.2 (the Blender MCP) with that file open, after saving it under a new name, because fit()
edits the open file (it refuses to run on the reference itself):

    exec(open(r"<repo>/tools/frames/standard_innerframe.py", encoding="utf-8").read())
    print(fit())                    # rig and meshes onto the ADR 0008 layout (once per file)
    bpy.ops.wm.save_mainfile()      # scratch/innerframe_animation_adr8.blend
    print(export_rig(r"<repo>/assets/models/frames/standard_rig_adr8.glb"))
    print(build_game("assets/models/frames"))   # standard_body_frame, standard_arm_left/right, standard_legs

What fit() does, in armature space (metres, ground at z 0, front +Y):
  - The visual joints (the hip ball, the knee, ankle and elbow hubs, the shoulder ball) are measured on the meshes.
    In the reference they sit up to 0.6 m away from the bones (the arm bones run inboard of the arms).
  - Each limb bone keeps its direction (and roll) and gets the ADR 0008 length: its head goes to the ADR joint and
    its tail is the drop below it (thigh 1.675, shin 1.6135, upper arm 0.798, forearm 0.90 to the fist). The torso
    bones move up with the body, the pelvis bones with the hips.
  - Each limb mesh moves with its segment: its upper joint hub lands on the bone head, the joint regions stay rigid
    and the part between them stretches (thigh, shin, upper arm) or shortens (forearm) along the bone. The foot's
    sole goes down to the ground (0.4625 below the ankle): everything below the ankle hub's centre moves down.
  - The mesh stays bound to the same bones, so the actions drive it as before. No action is re-baked.
build_game() cuts the fitted rest pose into the pivot pieces the game draws (tools/frames/build_frame_models.py
contract), each in its own joint space with the bone's ~1 degree tilt taken out, and decimates them to the frame
shapes spec 4.5 budgets. The pieces keep the reference's look: white limbs with dark and brass parts (StdFrame_*
materials), not the gunmetal of the recipe-built frames. No head; the leg unit stays the shared pelvis
(standard_leg_unit.glb, ADR 0008). build_game() then runs tools/frames/standard_fixups.py on the files (the rear-opening
cockpit, the slim upper arm, and the owner's hand-made hand with fingers from tools/frames/standard_hand.py, whose data
comes from scratch/innerframe_animation_handmade_pre_finger03.blend). The catalog's Standard frames (frame_*_01) draw them.
"""
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

REFERENCE = "innerframe_animation_handmade_pre_loopfix_2026-10-29.blend"
ARMATURE = "Armature"
FIT_FLAG = "adr8_fitted"


def _frames_dir() -> str:
    """tools/frames, found as build_frame_models.py finds it (exec gives the code no __file__)."""
    f = globals().get("__file__")
    if f and os.path.basename(f) == "standard_innerframe.py":
        return os.path.dirname(os.path.abspath(f))
    frame = sys._getframe()
    while frame is not None:
        for c in (frame.f_code.co_filename,) + tuple(frame.f_code.co_consts):
            if isinstance(c, str) and os.path.basename(c) == "standard_innerframe.py" and os.path.isfile(c):
                return os.path.dirname(os.path.abspath(c))
        frame = frame.f_back
    raise RuntimeError("run this file with exec(open(<full path>).read())")


FRAMES_DIR = _frames_dir()
REPO_DIR = os.path.dirname(os.path.dirname(FRAMES_DIR))

# ADR 0008, mecha-local metres (Blender: x right, z up; the layout's z is Blender -y, 0 for every joint).
HIP_X, HIP_Y = 0.95, 3.751
KNEE_DROP, ANKLE_DROP, ANKLE_H = 1.675, 1.6135, 0.4625
SHOULDER_X, SHOULDER_Y = 1.55, 5.511  # body pivot 5.091 + 0.42
ELBOW_DROP, FIST_DROP = 0.798, 0.90
WRIST_FACE_DROP = 0.465 * 2.1  # FRAME_MODEL_WRIST_Y in limb container units -> metres
BODY_PIVOT_Y = 5.091

# Mech side -> (x sign, mesh prefix letter, bone suffix). The reference names its bones by the other side.
SIDES = {"L": (-1.0, "L", ".R"), "R": (1.0, "R", ".L")}
TORSO_BONES = ("abs", "Bone", "Bone.001", "Bone.002.L", "Bone.002.R", "Bone.024", "Bone.027", "Bone.028",
               "Bone.029", "Bone.031", "Bone.032", "Bone.033")
PELVIS_BONES = ("pelvis", "Bone.003.L", "Bone.003.R", "Bone.004.L", "Bone.004.R", "Bone.008.L", "Bone.008.R")


def _arm():
    return bpy.data.objects[ARMATURE]


def _components(obj, mat):
    """Loose parts of a mesh as (vertex count, min, max) in the space `mat` maps the mesh data into."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    seen, out = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, comp = [v], []
        seen.add(v.index)
        while stack:
            x = stack.pop()
            comp.append(x)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index)
                    stack.append(y)
        ws = [mat @ c.co for c in comp]
        out.append((len(comp), Vector([min(w[i] for w in ws) for i in range(3)]), Vector([max(w[i] for w in ws) for i in range(3)])))
    bm.free()
    return sorted(out, key=lambda t: -t[0])


def _arm_space(obj):
    return _arm().matrix_world.inverted() @ obj.matrix_world


def _bounds(obj):
    m = _arm_space(obj)
    ws = [m @ v.co for v in obj.data.vertices]
    return Vector([min(w[i] for w in ws) for i in range(3)]), Vector([max(w[i] for w in ws) for i in range(3)])


def measure_joints() -> dict:
    """The visual joints of each side, armature space (rest pose): hub centres, radii, cuff bottom and sole."""
    out = {}
    for side, (_sx, m, _b) in SIDES.items():
        o = lambda n: bpy.data.objects[n % m]  # noqa: E731
        shoulder = _components(o("Arm_%s_Shoulder"), _arm_space(o("Arm_%s_Shoulder")))[0]
        fore = [p for p in _components(o("Arm_%s_Forearm"), _arm_space(o("Arm_%s_Forearm"))) if p[0] == 390]
        elbow = max(fore, key=lambda p: p[2].z)
        hip = _components(o("Leg_%s_hip_joint"), _arm_space(o("Leg_%s_hip_joint")))[0]
        knee = max((p for p in _components(o("Leg_%s_Shin_keejoint"), _arm_space(o("Leg_%s_Shin_keejoint"))) if p[0] == 390),
                   key=lambda p: (p[2] - p[1]).y)
        ankle = max((p for p in _components(o("Leg_%s_Foot"), _arm_space(o("Leg_%s_Foot"))) if p[0] == 390),
                    key=lambda p: (p[2] - p[1]).y)
        feet = [n for n in bpy.data.objects.keys() if n.startswith("Leg_%s_" % m) and ("Foot" in n or "Toe" in n)]
        c = lambda p: (p[1] + p[2]) * 0.5  # noqa: E731
        out[side] = {
            "shoulder": c(shoulder), "shoulder_r": (shoulder[2] - shoulder[1]).x * 0.5,
            "elbow": c(elbow), "elbow_r": (elbow[2] - elbow[1]).z * 0.5,
            "cuff_bottom": _bounds(o("Arm_%s_Forearm"))[0].z,
            "hip": c(hip), "hip_r": (hip[2] - hip[1]).z * 0.5,
            "knee": c(knee), "knee_r": (knee[2] - knee[1]).z * 0.5,
            "ankle": c(ankle), "ankle_r": (ankle[2] - ankle[1]).z * 0.5,
            "sole": min(_bounds(bpy.data.objects[n])[0].z for n in feet),
        }
    return out


def _down_to(axis: Vector) -> Matrix:
    """Rotation taking straight down (0, 0, -1) onto `axis`."""
    return Vector((0.0, 0.0, -1.0)).rotation_difference(axis.normalized()).to_matrix().to_4x4()


class Segment:
    """One limb segment's move: source top hub `src` (vertical visual axis), target joint `dst`, bone axis `axis`.
    Along the axis (t, metres down from the hub) the top `rigid_top` and the part from `t_src - rigid_bottom` on stay
    rigid; between them the segment stretches so the distal joint goes from t_src to t_dst."""

    def __init__(self, src, dst, axis, t_src, t_dst, rigid_top, rigid_bottom, split=False):
        self.src, self.dst = Vector(src), Vector(dst)
        self.rot = _down_to(axis) if axis is not None else Matrix.Identity(4)
        self.t_src, self.t_dst = t_src, t_dst
        self.a, self.b = rigid_top, rigid_bottom
        self.split = split  # foot: everything below the hub centre moves down by t_dst - t_src

    def stretch(self, t: float) -> float:
        grow = self.t_dst - self.t_src
        if self.split:
            return t + grow if t > 0.0 else t
        if t <= self.a:
            return t
        if t >= self.t_src - self.b:
            return t + grow
        mid = self.t_src - self.a - self.b
        return self.a + (t - self.a) * (mid + grow) / mid

    def local(self, p: Vector) -> Vector:
        """The point in the segment's own joint space: origin at the joint, the segment hanging straight down."""
        d = Vector(p) - self.src
        return Vector((d.x, d.y, -self.stretch(-d.z)))

    def map(self, p: Vector) -> Vector:
        return self.dst + (self.rot @ self.local(p).to_4d()).to_3d()


class Shift:
    """A plain move (and an x scale about the centre line)."""

    def __init__(self, delta, x_scale=1.0):
        self.delta, self.k = Vector(delta), x_scale

    def map(self, p: Vector) -> Vector:
        return Vector((p.x * self.k, p.y, p.z)) + self.delta


def _bone_dir(name: str) -> Vector:
    b = _arm().data.bones[name]
    return (b.tail_local - b.head_local).normalized()


def plan(joints: dict) -> dict:
    """Targets (armature space): bone name -> (head, tail), and the map of every segment, per side."""
    bones = _arm().data.bones
    j = joints["L"]
    body = Shift((0.0, -j["shoulder"].y, SHOULDER_Y - j["shoulder"].z))
    pelvis = Shift((0.0, -j["hip"].y, HIP_Y - j["hip"].z), HIP_X / abs(j["hip"].x))
    maps = {"body": body, "pelvis": pelvis}
    heads = {}
    for name in TORSO_BONES:
        b = bones[name]
        heads[name] = (body.map(b.head_local), body.map(b.tail_local))
    for name in PELVIS_BONES:
        b = bones[name]
        heads[name] = (pelvis.map(b.head_local), pelvis.map(b.tail_local))
    for side, (sx, _m, sfx) in SIDES.items():
        j = joints[side]
        # Legs.
        hip = Vector((sx * HIP_X, 0.0, HIP_Y))
        a_th = _bone_dir("Bone.006" + sfx)
        knee = hip + a_th * (KNEE_DROP / abs(a_th.z))
        a_sh = _bone_dir("Bone.007" + sfx)
        ankle = knee + a_sh * (ANKLE_DROP / abs(a_sh.z))
        thigh = Segment(j["hip"], hip, a_th, j["hip"].z - j["knee"].z, KNEE_DROP / abs(a_th.z), j["hip_r"], j["knee_r"])
        shin = Segment(j["knee"], knee, a_sh, j["knee"].z - j["ankle"].z, ANKLE_DROP / abs(a_sh.z), j["knee_r"], j["ankle_r"])
        foot = Segment(j["ankle"], ankle, None, j["ankle"].z - j["sole"], ANKLE_H, 0.0, 0.0, split=True)
        heads["Bone.006" + sfx] = (hip, knee)
        heads["Bone.007" + sfx] = (knee, ankle)
        old_ankle = bones["Bone.007" + sfx].tail_local
        for name in ("Bone.014", "Bone.015", "Bone.016", "Bone.017"):
            b = bones[name + sfx]
            heads[name + sfx] = (b.head_local - old_ankle + ankle, b.tail_local - old_ankle + ankle)
        # Arms.
        shoulder = Vector((sx * SHOULDER_X, 0.0, SHOULDER_Y))
        a_up = _bone_dir("Bone.019" + sfx)
        elbow = shoulder + a_up * (ELBOW_DROP / abs(a_up.z))
        a_fo = _bone_dir("Bone.020" + sfx)
        fist = elbow + a_fo * (FIST_DROP / abs(a_fo.z))
        upper = Segment(j["shoulder"], shoulder, a_up, j["shoulder"].z - j["elbow"].z, ELBOW_DROP / abs(a_up.z),
                        j["shoulder_r"], 0.2)
        fore = Segment(j["elbow"], elbow, a_fo, j["elbow"].z - j["cuff_bottom"], WRIST_FACE_DROP / abs(a_fo.z),
                       j["elbow_r"], 0.33)
        cuff = Vector((j["elbow"].x, j["elbow"].y, j["cuff_bottom"]))
        hand = Shift(fore.map(cuff) - cuff)
        heads["Bone.019" + sfx] = (shoulder, elbow)
        heads["Bone.020" + sfx] = (elbow, fist)
        collar = bones["Bone.018" + sfx]
        heads["Bone.018" + sfx] = (shoulder - (collar.tail_local - collar.head_local), shoulder)
        # The hand bones start at the fist (the forearm's tail), on the arm, keeping their direction and length.
        wrist = bones["Bone.022" + sfx].head_local
        for name in ("Bone.021", "Bone.022"):
            b = bones[name + sfx]
            heads[name + sfx] = (b.head_local - wrist + fist, b.tail_local - wrist + fist)
        maps.update({"thigh" + side: thigh, "shin" + side: shin, "foot" + side: foot, "upper" + side: upper,
                     "fore" + side: fore, "hand" + side: hand})
        # Pistons ride their segment.
        for b in bones:
            if b.name.startswith("piston_") and b.name.endswith(".L") == (sfx == ".L"):
                seg = thigh if b.parent.name == "Bone.006" + sfx else shin
                heads[b.name] = (seg.map(b.head_local), seg.map(b.tail_local))
    return {"bones": heads, "maps": maps}


def _segment_of_bone(name: str) -> str:
    """Which map moves a mesh bound to (or parented on) this bone."""
    if name in TORSO_BONES:
        return "body"
    if name in PELVIS_BONES:
        return "pelvis"
    side = "L" if name.endswith(".R") or (name.startswith("piston_") and not name.endswith(".L")) else "R"
    base = name.split(".")[0] + "." + name.split(".")[1] if name.startswith("Bone.") else name
    if name.startswith("piston_"):
        b = _arm().data.bones[name]
        return ("thigh" if b.parent.name.startswith("Bone.006") else "shin") + side
    table = {"Bone.006": "thigh", "Bone.007": "shin", "Bone.014": "foot", "Bone.015": "foot", "Bone.016": "foot",
             "Bone.017": "foot", "Bone.018": "upper", "Bone.019": "upper", "Bone.020": "fore", "Bone.021": "hand",
             "Bone.022": "hand"}
    return table[base] + side


def _dominant_bone(obj) -> str:
    if obj.parent_type == 'BONE':
        return obj.parent_bone
    counts = {}
    names = {g.index: g.name for g in obj.vertex_groups}
    for v in obj.data.vertices:
        for g in v.groups:
            if g.weight > 0.0 and names[g.group] in _arm().data.bones:
                counts[names[g.group]] = counts.get(names[g.group], 0) + 1
    return max(counts, key=counts.get) if counts else ""


def mesh_map(obj) -> str:
    """The map that moves this object (a key of plan()["maps"])."""
    if obj.name == "monitor":
        return "body"
    if "ShoulderJoint" in obj.name or obj.name.startswith(("Bridge_", "JointBall", "JointBracket", "BodyMountPlate")):
        return "body"  # the body's shoulder hardware stays with the torso
    bone = _dominant_bone(obj)
    return _segment_of_bone(bone) if bone else "body"


def fit() -> str:
    arm = _arm()
    if os.path.basename(bpy.data.filepath) == REFERENCE:
        raise RuntimeError("fit() edits the open file: save the reference under a new name first")
    if arm.get(FIT_FLAG):
        raise RuntimeError("this file is already fitted")
    if bpy.context.object is not None and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    arm.data.pose_position = 'REST'
    bpy.context.view_layer.update()
    joints = measure_joints()
    p = plan(joints)
    maps = p["maps"]
    # Everything that moves, recorded in armature space before the bones change.
    meshes = [o for o in bpy.data.objects if o.type == 'MESH' and (o.parent == arm or o.name == "monitor")]
    shared = {}
    for o in meshes:
        shared.setdefault(o.data.name, []).append(o.name)
    for data, users in shared.items():
        if len(users) > 1:
            raise RuntimeError("mesh data %s is shared by %s" % (data, users))
    before = {o.name: (mesh_map(o), [(_arm_space(o) @ v.co) for v in o.data.vertices]) for o in meshes}
    empties = [o for o in bpy.data.objects if o.type == 'EMPTY' and o.parent == arm]
    before_empties = {o.name: (_segment_of_bone(o.parent_bone) if o.parent_type == 'BONE' else "body", _arm_space(o)) for o in empties}
    # Bones: parents first, so connected children follow.
    win = bpy.context.window or bpy.context.window_manager.windows[0]
    with bpy.context.temp_override(window=win, active_object=arm, object=arm):
        for o in bpy.context.view_layer.objects:
            o.select_set(False)
        arm.select_set(True)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode='EDIT')
        eb = arm.data.edit_bones

        def depth(b):
            n = 0
            while b.parent is not None:
                b, n = b.parent, n + 1
            return n
        for b in sorted(eb, key=depth):
            if b.name in p["bones"]:
                h, t = p["bones"][b.name]
                roll = b.roll
                b.head, b.tail = h, t
                b.roll = roll
        missing = [b.name for b in eb if b.name not in p["bones"]]
        bpy.ops.object.mode_set(mode='OBJECT')
    bpy.context.view_layer.update()
    # Meshes: each vertex through its map, written back in the object's (possibly new) space.
    for o in meshes:
        key, pts = before[o.name]
        m_new_inv = _arm_space(o).inverted()
        seg = maps[key]
        for v, q in zip(o.data.vertices, pts):
            v.co = m_new_inv @ seg.map(q)
        o.data.update()
    for o in empties:
        key, m_old = before_empties[o.name]
        loc, rot, scale = m_old.decompose()
        o.matrix_world = arm.matrix_world @ Matrix.LocRotScale(maps[key].map(loc), rot, scale)
    arm[FIT_FLAG] = "ADR 0008 (tools/frames/standard_innerframe.py)"
    arm.data.pose_position = 'POSE'
    bpy.context.view_layer.update()
    return "fitted %d meshes, %d empties; bones not moved: %s" % (len(meshes), len(empties), missing)


def export_rig(path: str) -> str:
    """The fitted rig as one GLB for animating: the armature, every visible object under it (skinned meshes and the
    pieces parented to bones) and every action, export_yup. Only those objects are exported."""
    arm = _arm()
    if not arm.get(FIT_FLAG):
        raise RuntimeError("fit() first")
    win = bpy.context.window or bpy.context.window_manager.windows[0]
    view_layer = win.view_layer
    objs = [arm] + [o for o in arm.children_recursive if o.visible_get(view_layer=view_layer)]
    selected = [o for o in view_layer.objects if o.select_get(view_layer=view_layer)]
    active = view_layer.objects.active
    try:
        for o in view_layer.objects:
            o.select_set(False, view_layer=view_layer)
        for o in objs:
            o.select_set(True, view_layer=view_layer)
        view_layer.objects.active = arm
        os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
        with bpy.context.temp_override(window=win):
            bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_yup=True, export_format='GLB',
                                      export_animations=True, export_animation_mode='ACTIONS', export_skins=True,
                                      export_apply=True, export_force_sampling=True, export_def_bones=False)
    finally:
        for o in view_layer.objects:
            o.select_set(o in selected, view_layer=view_layer)
        view_layer.objects.active = active
    return "%s: %d objects, actions %s" % (path, len(objs), [a.name for a in bpy.data.actions])


# --- Game pieces (the frame contract of tools/frames/build_frame_models.py) -------------------------------------
# Each piece is built from the mech's LEFT side (%s = "L"); the right side is its mirror.
# The knee hub turns about its own axis, so it rides the thigh: the thigh then reaches the knee, as the contract asks.
LIMB_PIECES = {
    "arm_upper": ("Arm_%s_Shoulder", "Arm_%s_UpperArm"),
    "arm_forearm": ("Arm_%s_Forearm",),
    "leg_thigh": ("Leg_%s_hip_joint", "Leg_%s_Thigh.015", "Leg_%s_Thigh_piston_barrel", "Leg_%s_Thigh_piston_barrel_b",
                  "Leg_%s_Shin_keejoint"),
    "leg_shin": ("Leg_%s_Shin.002", "Leg_%s_Shin_lower_piston", "Leg_%s_Shin_upper_piston", "Leg_%s_Shin_upper_piston_b",
                 "Leg_%s_Shin_upper_piston_pivot"),
    "leg_foot": ("Leg_%s_Foot", "Leg_%s_Toe", "Leg_%s_Toe.008", "Leg_%s_Toe.009"),
}
# The bone whose head is the piece's joint and whose direction is its tilt (the mech's left side: ".R" bones).
# The foot hangs at the shin's tail with no tilt.
PIECE_BONE = {"arm_upper": "Bone.019.R", "arm_forearm": "Bone.020.R", "leg_thigh": "Bone.006.R", "leg_shin": "Bone.007.R"}
# Body (container units, origin at the Body pivot). The shoulder hardware is taken from the left and mirrored.
BODY_HARDWARE_L = ("BodyMountPlate_L", "Bridge_Backplate_L", "Bridge_Gusset_L", "Bridge_HingeBarrel_L", "Bridge_HingePlateA_L",
                   "Bridge_HingePlateB_L", "Bridge_LowerStrut_L", "Bridge_MainRail_L", "JointBallBody_L", "JointBracket_L")
HATCH_Y = -1.55  # Body parts wholly behind this (armature y) and within HATCH_X are the rear hatch door
HATCH_X = 0.40
# The pelvis (the shared leg unit, ADR 0008) turns under the body up to its top at 4.20 m: the box under the cockpit,
# which reached 3.91 m, is left out (faces whose centre is below BODY_FLOOR_Z, armature space).
BODY_FLOOR_Z = 4.25
# Triangles per piece, under frame shapes spec 4.5 (arm 2000 a side, leg 2500 a side, body 4000).
TRI_TARGET = {"arm_upper": 1050, "arm_forearm": 800, "leg_thigh": 900, "leg_shin": 850, "leg_foot": 650,
              "tub_shell": 3000, "seat_frame": 196, "hatch_door": 60, "CenterHUD": 12, "WaistCore": 160}
# Consolidated materials: source material name prefix -> (name, base colour, metallic, roughness).
MATERIALS = (
    ("DarkFrameSteel", ("StdFrame_Dark", (0.05, 0.06, 0.08, 1.0), 0.85, 0.3)),
    ("AccentBrass", ("StdFrame_Brass", (0.85, 0.65, 0.2, 1.0), 0.85, 0.25)),
    ("LINK_Ball_Brass", ("StdFrame_Brass", (0.85, 0.65, 0.2, 1.0), 0.85, 0.25)),
    ("ChromeHydraulic", ("StdFrame_Chrome", (0.88, 0.92, 0.96, 1.0), 0.95, 0.12)),
    ("Seat", ("StdFrame_Seat", (0.12, 0.12, 0.14, 1.0), 0.15, 0.65)),
    ("", ("StdFrame_White", (0.86, 0.87, 0.88, 1.0), 0.1, 0.45)),
)


def _bfm():
    """tools/frames/build_frame_models.py as a namespace (its frame_lib is `lib`)."""
    path = os.path.join(FRAMES_DIR, "build_frame_models.py")
    ns = {"__file__": path, "__name__": "build_frame_models"}
    exec(compile(open(path, encoding="utf-8").read(), path, "exec"), ns)
    return ns


def _material(src_name: str):
    for prefix, (name, rgba, metal, rough) in MATERIALS:
        if src_name.startswith(prefix):
            mat = bpy.data.materials.get(name)
            if mat is None:
                mat = bpy.data.materials.new(name)
                mat.use_nodes = True
                bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
                for sock in bsdf.inputs:
                    if sock.identifier == "Base Color":
                        sock.default_value = rgba
                    elif sock.identifier == "Metallic":
                        sock.default_value = metal
                    elif sock.identifier == "Roughness":
                        sock.default_value = rough
                mat.diffuse_color = rgba
            return mat
    raise AssertionError("unreachable")


def _gather(sources, to_local, keep=None):
    """(verts, faces, face materials) of the source objects' faces, each vertex through to_local (armature-space point ->
    piece space). keep(face centre in armature space) filters faces. Loose vertices are dropped."""
    verts, faces, mats = [], [], []
    for o in sources:
        m = _arm_space(o)
        pts = [m @ v.co for v in o.data.vertices]
        index = {}
        for p in o.data.polygons:
            if keep is not None and not keep(sum((pts[i] for i in p.vertices), Vector()) / len(p.vertices)):
                continue
            f = []
            for i in p.vertices:
                if i not in index:
                    index[i] = len(verts)
                    verts.append(to_local(pts[i]))
                f.append(index[i])
            faces.append(f)
            slot = o.material_slots[p.material_index].material if p.material_index < len(o.material_slots) else None
            mats.append(_material(slot.name if slot else ""))
    return verts, faces, mats


def _piece(lib, name: str, data, target: int):
    """One mesh object in the build scene from _gather data: welded, decimated to `target` triangles, faces outward,
    hard-surface shading."""
    verts, faces, mats = data
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    uniq = []
    for m in mats:
        if m not in uniq:
            uniq.append(m)
    for m in uniq:
        me.materials.append(m)
    for poly, m in zip(me.polygons, mats):
        poly.material_index = uniq.index(m)
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = lib._link(bpy.data.objects.new(name, me), name)
    tris = lib.tri_count(obj)
    if tris > target:
        mod = obj.modifiers.new("decimate", 'DECIMATE')
        mod.decimate_type = 'COLLAPSE'
        mod.ratio = target / tris
        mod.use_collapse_triangulate = True
        win = bpy.context.window or bpy.context.window_manager.windows[0]
        previous = win.scene
        try:
            win.scene = lib._scene  # evaluate in the build scene, which holds the object
            with bpy.context.temp_override(window=win):
                dg = bpy.context.evaluated_depsgraph_get()
                dg.update()
                new = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
        finally:
            win.scene = previous
        obj.modifiers.remove(mod)
        old = obj.data
        obj.data = new
        new.name = name
        bpy.data.meshes.remove(old)
    if lib.signed_volume(obj) < 0.0:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(obj.data)
        bm.free()
    lib._shade(obj)
    return obj


def _limb_local(lib, piece: str):
    """armature-space point -> the piece's container-unit space (joint at the origin, hanging straight down)."""
    arm = _arm()
    if piece == "leg_foot":
        joint, rot = Vector(arm.data.bones["Bone.007.R"].tail_local), Matrix.Identity(4)
    else:
        b = arm.data.bones[PIECE_BONE[piece]]
        joint, rot = Vector(b.head_local), _down_to(b.tail_local - b.head_local)
    inv = rot.inverted()
    return lambda p: (inv @ (Vector(p) - joint).to_4d()).to_3d() / lib.LIMB_WORLD_SCALE


def assemble_game(bfm) -> dict:
    """The Standard pieces in FRAME_BUILD on preview rigs, as build_frame_models._assemble lays out a recipe's pieces:
    {"recipe", "sections", "joints"} for its _violations()."""
    lib = bfm["lib"]
    arm = _arm()
    if not arm.get(FIT_FLAG):
        raise RuntimeError("fit() first")
    pose = arm.data.pose_position
    arm.data.pose_position = 'REST'
    bpy.context.view_layer.update()
    try:
        recipe = {"id": "standard", "body": {"shoulder_x": SHOULDER_X, "mesh_units": "container"},
                  "leg_unit": {"hip_x": HIP_X}}
        sections = {"body": [], "arm_left": [], "arm_right": [], "legs": []}
        joints = {}
        lib.new_build_scene()
        body_s, unit_s = bfm["_socket_positions"](recipe)
        body_pivot = unit_s["Socket_Waist"] - body_s["Socket_Waist"]

        def put(obj, section, parent, world):
            obj.parent = parent
            sections[section].append(obj)
            joints[obj.name] = world
            return obj

        # Body.
        rig_body = lib.add_empty("RIG_body", lib.gd(*body_pivot))
        rig_mesh = lib.add_empty("RIG_body_mesh", scale=lib.WORLD_SCALE, parent=rig_body)
        for name, pos in body_s.items():
            sections["body"].append(lib.add_socket(name, lib.gd(*pos)))
            sections["body"][-1].parent = rig_body
        pivot = Vector((0.0, 0.0, BODY_PIVOT_Y))
        to_body = lambda p: (Vector(p) - pivot) / lib.WORLD_SCALE  # noqa: E731
        is_door = lambda c: c.y < HATCH_Y and abs(c.x) < HATCH_X  # noqa: E731
        ob = bpy.data.objects
        hardware = [ob[n] for n in BODY_HARDWARE_L]
        tub = put(lib.add_empty("CockpitTub"), "body", rig_mesh, body_pivot)
        shell_l = _gather(hardware, to_body)
        mirrored = ([Vector((-v.x, v.y, v.z)) for v in shell_l[0]], [list(reversed(f)) for f in shell_l[1]], shell_l[2])
        body_data = _gather([ob["Body"]], to_body, keep=lambda c: not is_door(c) and c.z >= BODY_FLOOR_Z)
        merged = list(body_data[0]), list(body_data[1]), list(body_data[2])
        for part in (shell_l, mirrored):
            base = len(merged[0])
            merged[0].extend(part[0])
            merged[1].extend([[i + base for i in f] for f in part[1]])
            merged[2].extend(part[2])
        put(_piece(lib, "tub_shell", merged, TRI_TARGET["tub_shell"]), "body", tub, body_pivot)
        put(_piece(lib, "seat_frame", _gather([ob["CockpitSeat"]], to_body), TRI_TARGET["seat_frame"]), "body", tub, body_pivot)
        put(_piece(lib, "CenterHUD", _gather([ob["monitor"]], to_body), TRI_TARGET["CenterHUD"]), "body", tub, body_pivot)
        hatch = put(lib.add_empty("SlidingCarriage"), "body", rig_mesh, body_pivot)
        put(_piece(lib, "hatch_door", _gather([ob["Body"]], to_body, keep=is_door), TRI_TARGET["hatch_door"]), "body", hatch, body_pivot)
        put(_piece(lib, "WaistCore", _gather([ob["body_WaistRollSocket"], ob["body_WaistRollSpindle"]], to_body),
                   TRI_TARGET["WaistCore"]), "body", rig_mesh, body_pivot)

        # Limbs: container units, each piece at its joint; preview rigs chain the joints (as _assemble).
        rig_unit = lib.add_empty("RIG_leg_unit")
        lay = lib.LAYOUT
        down = lambda d: Vector((0.0, -d, 0.0))  # noqa: E731
        left = {piece: _piece(lib, piece + "_L", _gather([ob[n % "L"] for n in names], _limb_local(lib, piece)), TRI_TARGET[piece])
                for piece, names in LIMB_PIECES.items()}
        for obj in left.values():
            obj.parent = None
        for side in ("L", "R"):
            shoulder = body_s["Socket_Shoulder_" + side]
            rig_sh = lib.add_empty("RIG_shoulder_" + side, lib.gd(*shoulder), lib.LIMB_WORLD_SCALE, rig_body)
            rig_el = lib.add_empty("RIG_elbow_" + side, lib.gd(0.0, -lib.ELBOW_DROP_C, 0.0), parent=rig_sh)
            sh_world = body_pivot + shoulder
            hip = unit_s["Socket_Hip_" + side]
            rig_hip = lib.add_empty("RIG_hip_" + side, lib.gd(*hip), lib.LIMB_WORLD_SCALE, rig_unit)
            rig_knee = lib.add_empty("RIG_knee_" + side, lib.gd(0.0, -lib.KNEE_DROP_C, 0.0), parent=rig_hip)
            rig_ankle = lib.add_empty("RIG_ankle_" + side, lib.gd(0.0, -lib.ANKLE_DROP_C, 0.0), parent=rig_knee)
            knee_world = hip + down(lay["knee_drop"])
            rigs = {"arm_upper": (rig_sh, sh_world), "arm_forearm": (rig_el, sh_world + down(lay["elbow_drop"])),
                    "leg_thigh": (rig_hip, hip), "leg_shin": (rig_knee, knee_world),
                    "leg_foot": (rig_ankle, knee_world + down(lay["ankle_drop"]))}
            for piece, obj in left.items():
                if side == "R":
                    obj = lib.mirror_x(obj, piece + "_R")
                section = "legs" if piece.startswith("leg") else ("arm_left" if side == "L" else "arm_right")
                rig, world = rigs[piece]
                put(obj, section, rig, world)
        return {"recipe": recipe, "sections": sections, "joints": joints}
    finally:
        arm.data.pose_position = pose
        bpy.context.view_layer.update()


def build_game(out_dir: str) -> dict:
    """Builds the Standard pieces, checks them against the frame contract, writes standard_body_frame, standard_arm_left,
    standard_arm_right and standard_legs .glb to out_dir (relative: from the repo root), and reads each file back
    (build_frame_models.assert_glb). The leg unit is the shared pelvis (ADR 0008), built by build_frame_models."""
    bfm = _bfm()
    built = assemble_game(bfm)
    problems = bfm["_violations"](built)
    if problems:
        raise ValueError("the Standard pieces break the frame contract:\n  " + "\n  ".join(problems))
    out = os.path.normpath(out_dir if os.path.isabs(out_dir) else os.path.join(REPO_DIR, out_dir))
    paths = {}
    lib = bfm["lib"]
    for section, objs in built["sections"].items():
        path = os.path.join(out, "standard_%s.glb" % bfm["FILES"][section])
        lib.export_glb(objs, path)
        # Mesh resources take their node's name too (Blender may have suffixed the mesh data ".001").
        doc, rest = lib._read_glb(path)
        for node in doc.get("nodes", []):
            if "mesh" in node:
                doc["meshes"][node["mesh"]]["name"] = node["name"]
        lib._write_glb(path, doc, rest)
        bfm["assert_glb"](section, path, built["recipe"])
        paths[section] = (path, sum(lib.tri_count(o) for o in objs))
    # The rear-opening cockpit and the slim upper arm (tools/frames/standard_fixups.py), on the files just written.
    if FRAMES_DIR not in sys.path:
        sys.path.insert(0, FRAMES_DIR)
    sys.modules.pop("standard_fixups", None)
    import standard_fixups
    paths["fixups"] = standard_fixups.apply_all(out)
    return paths
