"""Rerunnable frame model build: one recipe per frame model -> five GLBs.

Run inside Blender 5.2 (e.g. through the Blender MCP), from any working directory:

    exec(open(r"<repo>/tools/frames/build_frame_models.py", encoding="utf-8").read())
    print(check("contract_probe"))                 # [] when the recipe meets the contract
    print(build("heavy", "assets/models/frames"))  # a relative out_dir is from the repo root

Both build the model in the scene FRAME_BUILD (emptied and reused on every run) and touch
no other scene. The pieces are assembled at the mech's joints there for viewing: preview-only
RIG_* empties place each section, and export_glb writes every piece in its own GLB space.
build() refuses to export a model that check() rejects, and raises when a written file breaks
the contract (assert_glb reads it back: sockets, piece transforms, wrist face and sole). For
model id M it writes:

    M_body_frame.glb  body-local metres, origin at the Body pivot: CockpitTub (an empty holding
                      the tub_shell mesh), SlidingCarriage (an empty holding the rear hatch: the
                      hatch_door mesh and any other hatch meshes), optional CockpitSeat (an empty
                      holding the seat_frame mesh; Godot seats the pilot at its origin), optional
                      WaistCore, Socket_Shoulder_L/R, Socket_Neck, Socket_Waist
    M_arm_left.glb    container units (metres / 2.1): arm_upper_L with its origin at the
    M_arm_right.glb   shoulder, arm_forearm_L with its origin at the elbow; _R mirrors _L
    M_leg_unit.glb    metres, origin on the ground: the pelvis pieces, Socket_Waist, Socket_Hip_L/R
    M_legs.glb        limb container units, both legs: leg_thigh_L/R at the hip, leg_shin_L/R at the
                      knee, leg_foot_L/R at the ankle

Recipe: tools/frames/recipes/<id>.py defines RECIPE, data the library interprets:

    RECIPE = {
        "id": "<id>", "thickness": 1.0,
        "body":     {"shoulder_x": 1.25, "mesh_units": "metres", "members": [...], "features": [...]},
        "arm":      {"members": [...], "features": [...]},
        "leg":      {"members": [...], "features": [...]},
        "leg_unit": {"hip_x": 0.70, "members": [...], "features": [...]},
        "files":    {"leg_unit": "roller_leg_unit", ...},   # optional: a section's file name (no .glb)
    }
    member:  {"piece", "name", "path": [(x, y, z), ...], "stations": [(t, half_width, half_depth), ...],
              optional "exponent" (2.5), "sides" (10), "mirror" (False)}     -> frame_lib.loft_member
             with "profile" ("box", "ibeam" or "channel"; optional "chamfer", "web", "flange", "roll")
                                                                             -> frame_lib.beam_member
             body members may name the mesh they join into with "mesh" (see body below)
    feature: ("strut",  {"piece", "name", "a", "b", "r", optional "sides" (6), "mirror"})
             ("piston", {"piece", "name", "a", "b", "r_outer", "r_inner", optional "mirror"})
                        -> parts "<name>_cylinder" and "<name>_rod"
             ("plate",  {"piece", "name", "pts": [(x, y, z), ...] planar, "thickness", optional "mirror"})
                                                                             -> frame_lib.prism
             ("bevel",  {"target": an earlier member or part name, "width", optional "segments" (1)})

Stations come already multiplied by the thickness. Coordinates are Blender axes (+X right,
+Y front, +Z up) in the section's units, relative to the piece's joint. "mirror" adds an
X-mirrored copy to the same piece. The members and parts of a piece join into one mesh.
  - arm / leg: the recipe draws the LEFT limb (outboard is -X); the right one is its mirror.
    A piece's joint follows Godot's split (part_mesh_manager._attach_frame_model): arm pieces
    named *forearm* or *hand* hang from the elbow, the rest from the shoulder; leg pieces named
    *shin* from the knee, *foot* or *toe* from the ankle, the rest from the hip. Required:
    arm_upper, arm_forearm, leg_thigh, leg_shin, leg_foot. GLB names get _L / _R.
  - leg_unit: metres from the ground; any piece names; "hip_x" is |x| of the hip sockets.
  - body: pieces CockpitTub, SlidingCarriage, optional CockpitSeat and optional WaistCore (Godot
    keeps only these); "shoulder_x" is |x| of the shoulder sockets. Sockets are body-local metres;
    "mesh_units" ("metres" or "container") only scales the meshes in the FRAME_BUILD preview.
    CockpitTub, SlidingCarriage and CockpitSeat are empties holding meshes: a member's "mesh"
    names the one it joins (defaults tub_shell, hatch_door, seat_frame). A body with a CockpitSeat
    opens at the rear (frame shapes spec 4.7) and gives "hatch_travel" and "seat_travel": how far
    the hatch and then the seat slide back (container units, Godot +Z), the values
    FrameVariantData.HATCH_TRAVEL_BY_MODEL / SEAT_TRAVEL_BY_MODEL carry for its GLB. check() then
    proves the cockpit (_cockpit_problems): the tub box sits in the cage, the hatch slides clear of
    the cage, and the seat with a seated pilot mannequin slides out clear of the cage and the open
    hatch and ends wholly behind the rest of the frame.
"""
import importlib
import math
import os
import re
import sys


def _frames_dir() -> str:
    """tools/frames. exec(open(path).read()) gives the code no __file__, so the path is then
    taken from the calling code, which holds it as a constant."""
    f = globals().get("__file__")
    if f and os.path.basename(f) == "build_frame_models.py":
        return os.path.dirname(os.path.abspath(f))
    frame = sys._getframe()
    while frame is not None:
        for c in (frame.f_code.co_filename,) + tuple(frame.f_code.co_consts):
            if isinstance(c, str) and os.path.basename(c) == "build_frame_models.py" and os.path.isfile(c):
                return os.path.dirname(os.path.abspath(c))
        frame = frame.f_back
    raise RuntimeError("cannot locate tools/frames: run this file with exec(open(<full path>).read())")


FRAMES_DIR = _frames_dir()
REPO_DIR = os.path.dirname(os.path.dirname(FRAMES_DIR))
if FRAMES_DIR not in sys.path:
    sys.path.insert(0, FRAMES_DIR)
# Fresh library and recipes on every run, so edits are picked up.
for _mod in [m for m in sys.modules if m in ("frame_lib", "recipes") or m.startswith("recipes.")]:
    del sys.modules[_mod]
import frame_lib as lib  # noqa: E402
from mathutils import Vector  # noqa: E402

FILES = {"body": "body_frame", "arm_left": "arm_left", "arm_right": "arm_right", "leg_unit": "leg_unit", "legs": "legs"}
BODY_PIECES = ("CockpitTub", "SlidingCarriage", "CockpitSeat", "WaistCore")
# Body pieces drawn as an empty holding named meshes, with the default mesh name.
BODY_HOLDERS = {"CockpitTub": "tub_shell", "SlidingCarriage": "hatch_door", "CockpitSeat": "seat_frame"}
BODY_SOCKETS = ("Socket_Shoulder_L", "Socket_Shoulder_R", "Socket_Neck", "Socket_Waist")
LEG_UNIT_SOCKETS = ("Socket_Waist", "Socket_Hip_L", "Socket_Hip_R")
REQUIRED = {
    "body": ("CockpitTub", "SlidingCarriage") + BODY_SOCKETS,
    "arm_left": ("arm_upper_L", "arm_forearm_L"),
    "arm_right": ("arm_upper_R", "arm_forearm_R"),
    "leg_unit": LEG_UNIT_SOCKETS,
    "legs": ("leg_thigh_L", "leg_shin_L", "leg_foot_L", "leg_thigh_R", "leg_shin_R", "leg_foot_R"),
}
BUDGETS = {"body": 4000, "arm": 2000, "leg": 2500, "leg_unit": 1500}  # triangles, max
TOL = 0.001  # socket and origin positions
JOINT_TOL = 0.02  # a piece's bounds around its joint, container units
FACE_TOL = 0.005  # wrist face and sole height, container units


def _recipe(model_id: str) -> dict:
    if not re.fullmatch(r"[a-z0-9_]+", model_id):
        raise ValueError("model id %r: use lower-case letters, digits and _" % model_id)
    for name in ("pelvis", model_id):
        sys.modules.pop("recipes." + name, None)
    recipe = importlib.import_module("recipes." + model_id).RECIPE
    if recipe.get("id") != model_id:
        raise ValueError("recipes/%s.py: RECIPE id is %r" % (model_id, recipe.get("id")))
    return recipe


def _limb_joint(kind: str, piece: str) -> str:
    p = piece.lower()
    if kind == "arm":
        return "elbow" if ("forearm" in p or "hand" in p) else "shoulder"
    if "shin" in p:
        return "knee"
    if "foot" in p or "toe" in p:
        return "ankle"
    return "hip"


def _socket_positions(recipe: dict):
    """(body sockets, leg-unit sockets) as the recipe places them, Godot axes, metres."""
    lay = lib.LAYOUT
    sx = float(recipe["body"]["shoulder_x"])
    hx = float(recipe["leg_unit"]["hip_x"])
    body = {
        "Socket_Shoulder_L": Vector((-sx, lay["shoulder_y"], lay["shoulder_z"])),
        "Socket_Shoulder_R": Vector((sx, lay["shoulder_y"], lay["shoulder_z"])),
        "Socket_Neck": Vector(lay["neck"]),
        "Socket_Waist": Vector(lay["body_waist"]),
    }
    unit = {
        "Socket_Waist": Vector(lay["leg_waist"]),
        "Socket_Hip_L": Vector((-hx, lay["hip_y"], lay["hip_z"])),
        "Socket_Hip_R": Vector((hx, lay["hip_y"], lay["hip_z"])),
    }
    return body, unit


def _build_parts(section: dict) -> dict:
    """Members and features of one recipe section -> {group: [objects]}. A group is the piece, or
    "piece/mesh" for a part that names its mesh ("mesh", body holder pieces only)."""
    parts = {}  # part name -> (group, object)
    mirrored = []

    def group(p):
        return p["piece"] + "/" + p["mesh"] if p.get("mesh") else p["piece"]

    def add(p, name, obj):
        if name in parts:
            raise ValueError("part name %r is used twice" % name)
        parts[name] = (group(p), obj)
        if p.get("mirror", False):
            mirrored.append(name)

    for m in section.get("members", []):
        if m.get("profile", "superellipse") == "superellipse":
            obj = lib.loft_member(m["name"], m["path"], m["stations"], m.get("exponent", 2.5), m.get("sides", 10))
        else:
            obj = lib.beam_member(m["name"], m["path"], m["stations"], m["profile"], m.get("chamfer", 0.3),
                                  m.get("web", 0.3), m.get("flange", 0.3), m.get("roll", 0.0))
        add(m, m["name"], obj)
    for kind, p in section.get("features", []):
        if kind == "strut":
            add(p, p["name"], lib.strut(p["name"], p["a"], p["b"], p["r"], p.get("sides", 6)))
        elif kind == "piston":
            cyl, rod = lib.piston(p["name"], p["a"], p["b"], p["r_outer"], p["r_inner"])
            add(p, p["name"] + "_cylinder", cyl)
            add(p, p["name"] + "_rod", rod)
        elif kind == "plate":
            add(p, p["name"], lib.prism(p["name"], p["pts"], p["thickness"]))
        elif kind == "bevel":
            if p["target"] not in parts:
                raise ValueError("bevel target %r is not an earlier member or part" % p["target"])
            lib.bevel(parts[p["target"]][1], p["width"], p.get("segments", 1))
        else:
            raise ValueError("unknown feature %r" % kind)
    for name in mirrored:
        piece, obj = parts[name]
        parts[name + "_mirror"] = (piece, lib.mirror_x(obj, name + "_mirror"))
    grouped = {}
    for piece, obj in parts.values():
        grouped.setdefault(piece, []).append(obj)
    return grouped


def _assemble(model_id: str) -> dict:
    """Builds the model in FRAME_BUILD. Returns the recipe, the export set of each GLB, and
    for each piece the world position of its joint (Godot axes, metres) from LAYOUT."""
    recipe = _recipe(model_id)
    lib.new_build_scene()
    mat = lib.frame_material()
    body_s, unit_s = _socket_positions(recipe)
    body_pivot = unit_s["Socket_Waist"] - body_s["Socket_Waist"]
    sections = {k: [] for k in FILES}
    joints = {}  # object name -> joint world position

    def piece(obj, section, parent, joint_world):
        if obj.type == 'MESH':
            obj.data.materials.clear()
            obj.data.materials.append(mat)
        obj.parent = parent
        sections[section].append(obj)
        joints[obj.name] = joint_world
        return obj

    # Leg unit: metres, origin on the ground.
    rig_unit = lib.add_empty("RIG_leg_unit")
    for name, pos in unit_s.items():
        sections["leg_unit"].append(lib.add_socket(name, lib.gd(*pos)))
        sections["leg_unit"][-1].parent = rig_unit
    for name, objs in _build_parts(recipe["leg_unit"]).items():
        piece(lib.join(objs, name), "leg_unit", rig_unit, Vector((0.0, 0.0, 0.0)))

    # Body: body-local, origin at the Body pivot (leg-unit waist minus body waist).
    rig_body = lib.add_empty("RIG_body", lib.gd(*body_pivot))
    container = recipe["body"].get("mesh_units", "metres") == "container"
    rig_body_mesh = lib.add_empty("RIG_body_mesh", scale=lib.WORLD_SCALE, parent=rig_body) if container else rig_body
    for name, pos in body_s.items():
        sections["body"].append(lib.add_socket(name, lib.gd(*pos)))
        sections["body"][-1].parent = rig_body
    holders = {}
    for key, objs in sorted(_build_parts(recipe["body"]).items()):
        name, _, mesh = key.partition("/")
        if name in BODY_HOLDERS:
            if name not in holders:
                holders[name] = piece(lib.add_empty(name), "body", rig_body_mesh, body_pivot)
            piece(lib.join(objs, mesh or BODY_HOLDERS[name]), "body", holders[name], body_pivot)
        elif mesh:
            raise ValueError("body piece %r cannot name a mesh (%r); only %s hold meshes" % (name, mesh, list(BODY_HOLDERS)))
        else:
            piece(lib.join(objs, name), "body", rig_body_mesh, body_pivot)

    # Limbs: container units, each piece at its joint; preview rigs chain the joints.
    lay = lib.LAYOUT
    down = lambda d: Vector((0.0, -d, 0.0))  # noqa: E731
    arm_parts = _build_parts(recipe["arm"])
    leg_parts = _build_parts(recipe["leg"])
    for key in list(arm_parts) + list(leg_parts):
        if "/" in key:
            raise ValueError("limb part group %r: only body holder pieces name a mesh" % key)
    left = {}  # (kind, piece) -> the left piece the right one mirrors
    for side in ("L", "R"):
        shoulder = body_s["Socket_Shoulder_" + side]
        rig_sh = lib.add_empty("RIG_shoulder_" + side, lib.gd(*shoulder), lib.LIMB_WORLD_SCALE, rig_body)
        rig_el = lib.add_empty("RIG_elbow_" + side, lib.gd(0.0, -lib.ELBOW_DROP_C, 0.0), parent=rig_sh)
        sh_world = body_pivot + shoulder
        arm_rigs = {"shoulder": (rig_sh, sh_world), "elbow": (rig_el, sh_world + down(lay["elbow_drop"]))}
        hip = unit_s["Socket_Hip_" + side]
        rig_hip = lib.add_empty("RIG_hip_" + side, lib.gd(*hip), lib.LIMB_WORLD_SCALE, rig_unit)
        rig_knee = lib.add_empty("RIG_knee_" + side, lib.gd(0.0, -lib.KNEE_DROP_C, 0.0), parent=rig_hip)
        rig_ankle = lib.add_empty("RIG_ankle_" + side, lib.gd(0.0, -lib.ANKLE_DROP_C, 0.0), parent=rig_knee)
        knee_world = hip + down(lay["knee_drop"])
        leg_rigs = {"hip": (rig_hip, hip), "knee": (rig_knee, knee_world),
                    "ankle": (rig_ankle, knee_world + down(lay["ankle_drop"]))}
        for kind, parts, rigs, section in (("arm", arm_parts, arm_rigs, "arm_" + ("left" if side == "L" else "right")),
                                           ("leg", leg_parts, leg_rigs, "legs")):
            for name, objs in parts.items():
                if side == "L":
                    obj = left[(kind, name)] = lib.join(objs, name + "_L")
                else:
                    obj = lib.mirror_x(left[(kind, name)], name + "_R")
                rig, world = rigs[_limb_joint(kind, name)]
                piece(obj, section, rig, world)
    return {"recipe": recipe, "sections": sections, "joints": joints}


def _node_matrix(obj, in_set):
    """The object's transform relative to the GLB root, as export_glb writes it."""
    m = obj.matrix_basis.copy()
    while obj.parent is not None and obj.parent in in_set:
        m = obj.parent.matrix_basis @ obj.matrix_parent_inverse @ m
        obj = obj.parent
    return m


def _world_matrix(obj):
    m = obj.matrix_basis.copy()
    while obj.parent is not None:
        m = obj.parent.matrix_basis @ obj.matrix_parent_inverse @ m
        obj = obj.parent
    return m


def _fmt(v) -> str:
    return "(%s)" % ", ".join("%.4f" % c for c in v)


def _socket_rules():
    """Socket name -> ((x min, x max), y, z), Godot axes, from LAYOUT alone."""
    lay = lib.LAYOUT
    hx, sx = lay["hip_x"], lay["shoulder_x"]
    return {
        "leg_unit": {
            "Socket_Waist": ((lay["leg_waist"][0],) * 2, lay["leg_waist"][1], lay["leg_waist"][2]),
            "Socket_Hip_L": ((-hx[1], -hx[0]), lay["hip_y"], lay["hip_z"]),
            "Socket_Hip_R": ((hx[0], hx[1]), lay["hip_y"], lay["hip_z"]),
        },
        "body": {
            "Socket_Waist": ((lay["body_waist"][0],) * 2, lay["body_waist"][1], lay["body_waist"][2]),
            "Socket_Neck": ((lay["neck"][0],) * 2, lay["neck"][1], lay["neck"][2]),
            "Socket_Shoulder_L": ((-sx[1], -sx[0]), lay["shoulder_y"], lay["shoulder_z"]),
            "Socket_Shoulder_R": ((sx[0], sx[1]), lay["shoulder_y"], lay["shoulder_z"]),
        },
    }


def _is_identity(m) -> bool:
    return all(abs(m[i][j] - (1.0 if i == j else 0.0)) <= 1e-6 for i in range(4) for j in range(4))


# --- Cockpit (bodies with a CockpitSeat; frame shapes spec 4.3 and 4.7) ---------------------------------------
# The cockpit tub box frame_models_verify seats (Godot body-local metres, min and max corners).
TUB_BOX_M = ((-0.402, -0.56, -0.805), (0.402, 0.56, 0.75))
# The seated pilot mannequin (part_mesh_manager._create_cockpit_pilot_mannequin), in its own metres: boxes as
# (size, position, rotation about X in degrees), and the head sphere (centre, radius). It hangs at the seat's origin
# scaled by 1 / WORLD_SCALE, so in body container units it is these metres / WORLD_SCALE.
PILOT_BOXES = (
    ((0.28, 0.42, 0.18), (0.0, -0.06, 0.16), 24.0),  # torso
    ((0.13, 0.04, 0.06), (0.0, 0.32, 0.20), 24.0),  # visor
    ((0.06, 0.06, 0.26), (-0.20, -0.08, -0.04), 18.0), ((0.06, 0.06, 0.26), (0.20, -0.08, -0.04), 18.0),  # arms
    ((0.08, 0.07, 0.38), (-0.12, -0.32, -0.24), -68.0), ((0.08, 0.07, 0.38), (0.12, -0.32, -0.24), -68.0),  # legs
)
PILOT_HEAD = ((0.0, 0.32, 0.28), 0.09)
COCKPIT_STEPS = 8  # samples along each slide
_RAY_DIRS = None


def _pilot_mesh():
    """The mannequin as (verts, polys) in body container units, Blender axes, seated at the origin."""
    from mathutils import Matrix
    k = 1.0 / lib.WORLD_SCALE
    verts, polys = [], []

    def add(local_pts, faces, xf):
        base = len(verts)
        verts.extend(lib.gd(*((xf @ Vector(p)) * k)) for p in local_pts)
        polys.extend(tuple(base + i for i in f) for f in faces)

    box_faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    for size, pos, rot in PILOT_BOXES:
        h = Vector(size) * 0.5
        corners = [(sx * h.x, sy * h.y, sz * h.z) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
        add(corners, box_faces, Matrix.Translation(pos) @ Matrix.Rotation(math.radians(rot), 4, 'X'))
    (cx, cy, cz), r = PILOT_HEAD
    seg, rings = 8, 6
    pts = [(0.0, r, 0.0)]
    for i in range(1, rings):
        a = math.pi * i / rings
        pts += [(r * math.sin(a) * math.cos(2 * math.pi * j / seg), r * math.cos(a), r * math.sin(a) * math.sin(2 * math.pi * j / seg))
                for j in range(seg)]
    pts.append((0.0, -r, 0.0))
    faces = [(0, 1 + (j + 1) % seg, 1 + j) for j in range(seg)]
    for i in range(rings - 2):
        a, b = 1 + i * seg, 1 + (i + 1) * seg
        faces += [(a + j, a + (j + 1) % seg, b + (j + 1) % seg, b + j) for j in range(seg)]
    last = len(pts) - 1
    faces += [(last, 1 + (rings - 2) * seg + j, 1 + (rings - 2) * seg + (j + 1) % seg) for j in range(seg)]
    add(pts, faces, Matrix.Translation((cx, cy, cz)))
    return verts, polys


def _mesh_data(objs, shift=Vector((0.0, 0.0, 0.0))):
    """(verts, polys) of mesh objects in body container units (their GLB transforms are identity), moved by shift."""
    verts, polys = [], []
    for o in objs:
        base = len(verts)
        verts.extend(v.co + shift for v in o.data.vertices)
        polys.extend(tuple(base + i for i in p.vertices) for p in o.data.polygons)
    return verts, polys


def _inside(bvh, p) -> bool:
    """Inside a closed mesh: odd crossings along at least two of three skewed rays (as the Godot tests count)."""
    global _RAY_DIRS
    if _RAY_DIRS is None:
        _RAY_DIRS = [Vector(d).normalized() for d in ((1.0, 0.013, 0.007), (0.011, 1.0, 0.017), (0.009, 0.015, 1.0))]
    odd = 0
    for d in _RAY_DIRS:
        hits, o = 0, p.copy()
        for _ in range(256):
            loc, _n, _i, _dist = bvh.ray_cast(o, d)
            if loc is None:
                break
            hits += 1
            o = loc + d * 1e-6
        odd += hits % 2
    return odd >= 2


def _clash(a, b) -> str:
    """'' when meshes a and b (verts, polys) are apart: no crossing triangles and neither has a vertex inside the
    other. Otherwise what clashes."""
    from mathutils.bvhtree import BVHTree
    ta, tb = BVHTree.FromPolygons(a[0], a[1]), BVHTree.FromPolygons(b[0], b[1])
    crossing = len(ta.overlap(tb))
    a_in = sum(1 for v in a[0] if _inside(tb, v))
    b_in = sum(1 for v in b[0] if _inside(ta, v))
    if crossing or a_in or b_in:
        return "%d crossing triangle pairs, %d and %d vertices inside" % (crossing, a_in, b_in)
    return ""


def _cockpit_problems(body: dict, objs: list, by_name: dict) -> list:
    """The cockpit of a rear-opening body (spec 4.3, 4.7), in body container units (Blender axes, the rear is -Y):
      - the tub box's eight corners lie in the cage (CockpitTub) bounds and outside its members;
      - the hatch (SlidingCarriage) slides back by hatch_travel clear of the cage, sampled along the slide;
      - with the hatch open, the seat (CockpitSeat) carrying the seated pilot slides back by seat_travel clear of the
        cage, the rest of the frame and the open hatch; closed it also clears the closed hatch; the pilot clears
        the seat it rides;
      - open, the pilot lies wholly behind the rest of the frame, and the hatch door clears its closed place."""
    out = []
    hatch_t, seat_t = body.get("hatch_travel"), body.get("seat_travel")
    if not hatch_t or not seat_t or hatch_t <= 0.0 or seat_t <= 0.0:
        return ["a body with a CockpitSeat needs hatch_travel and seat_travel > 0 (got %r, %r)" % (hatch_t, seat_t)]
    meshes = {}
    for o in objs:
        if o.type == 'MESH':
            parent = lib.export_name(o.parent) if o.parent is not None else ""
            top = parent if parent in BODY_HOLDERS else lib.export_name(o)
            meshes.setdefault(top, []).append(o)
    cage = meshes.get("CockpitTub", [])
    rest = [o for k, group in meshes.items() if k not in ("SlidingCarriage", "CockpitSeat") for o in group]
    hatch, seat = meshes.get("SlidingCarriage", []), meshes.get("CockpitSeat", [])
    if not cage or not hatch or not seat:
        return ["the cage, the hatch and the seat each need meshes (%d, %d, %d)" % (len(cage), len(hatch), len(seat))]
    from mathutils.bvhtree import BVHTree
    cage_d = _mesh_data(cage)
    rest_d = _mesh_data(rest)
    cage_bvh = BVHTree.FromPolygons(cage_d[0], cage_d[1])
    lo = Vector([min(v[i] for v in cage_d[0]) for i in range(3)])
    hi = Vector([max(v[i] for v in cage_d[0]) for i in range(3)])
    k = 1.0 / lib.WORLD_SCALE
    a, b = TUB_BOX_M
    for x in (a[0], b[0]):
        for y in (a[1], b[1]):
            for z in (a[2], b[2]):
                c = lib.gd(x * k, y * k, z * k)
                if not all(lo[i] <= c[i] <= hi[i] for i in range(3)):
                    out.append("tub corner %s lies outside the cage bounds %s..%s" % (_fmt(c), _fmt(lo), _fmt(hi)))
                elif _inside(cage_bvh, c):
                    out.append("tub corner %s lies inside a cage member" % _fmt(c))
    back = lambda d: Vector((0.0, -d, 0.0))  # noqa: E731  Godot +Z (the rear) is Blender -Y
    for i in range(COCKPIT_STEPS + 1):
        t = i / COCKPIT_STEPS
        why = _clash(_mesh_data(hatch, back(hatch_t * t)), rest_d)
        if why:
            out.append("the hatch %d%% open hits the frame: %s" % (round(t * 100), why))
    pilot = _pilot_mesh()
    seat_d = _mesh_data(seat)
    why = _clash(pilot, seat_d)
    if why:
        out.append("the seated pilot hits the seat: %s" % why)
    hatch_closed, hatch_open = _mesh_data(hatch), _mesh_data(hatch, back(hatch_t))
    for label, (verts, polys) in (("the seat", seat_d), ("the seated pilot", pilot)):
        why = _clash((verts, polys), hatch_closed)
        if why:
            out.append("%s hits the closed hatch: %s" % (label, why))
        for i in range(COCKPIT_STEPS + 1):
            t = i / COCKPIT_STEPS
            moved = ([v + back(seat_t * t) for v in verts], polys)
            for other, d in (("the frame", rest_d), ("the open hatch", hatch_open)):
                why = _clash(moved, d)
                if why:
                    out.append("%s %d%% out hits %s: %s" % (label, round(t * 100), other, why))
    pilot_front = max(v.y for v in pilot[0]) - seat_t
    rest_back = min(v.y for v in rest_d[0])
    if pilot_front >= rest_back:
        out.append("open, the pilot (front at y %.4f) is not wholly behind the frame (rear at y %.4f)" % (pilot_front, rest_back))
    door = [o for o in hatch if lib.export_name(o) == BODY_HOLDERS["SlidingCarriage"]]
    if not door:
        out.append("the hatch has no %s mesh" % BODY_HOLDERS["SlidingCarriage"])
    else:
        ys = [v.co.y for o in door for v in o.data.vertices]
        if max(ys) - hatch_t > min(ys):
            out.append("open, the hatch door (front y %.4f) still overlaps its closed place (back y %.4f)" % (max(ys) - hatch_t, min(ys)))
    return out


def _violations(built: dict) -> list:
    out = []
    rules = _socket_rules()
    for section, objs in built["sections"].items():
        in_set = set(objs)
        names = [lib.export_name(o) for o in objs]
        by_name = dict(zip(names, objs))
        for n in sorted(set(names)):
            if lib.has_duplicate_suffix(n):
                out.append("%s: node %r has a Blender duplicate suffix (Godot would drop it)" % (section, n))
            if names.count(n) > 1:
                out.append("%s: node name %r is used %d times" % (section, n, names.count(n)))
        missing = [n for n in REQUIRED[section] if n not in by_name]
        if missing:
            out.append("%s: missing nodes %s" % (section, missing))
        roots = [n for n, o in by_name.items() if o.parent not in in_set]
        if section == "legs":
            out += ["legs: root node %r does not end _L or _R (Godot drops it)" % n
                    for n in roots if not n.lower().endswith(("_l", "_r"))]
        if section == "body":
            out += ["body: root node %r is not one of %s or a socket (Godot drops it)" % (n, list(BODY_PIECES))
                    for n in roots if n not in BODY_PIECES and n not in BODY_SOCKETS]
            for holder in BODY_HOLDERS:
                h = by_name.get(holder)
                if h is not None and not any(c.type == 'MESH' and c in in_set for c in h.children):
                    out.append("body: %s holds no mesh" % holder)
            if "CockpitSeat" in by_name:
                out += ["body: " + p for p in _cockpit_problems(built["recipe"]["body"], objs, by_name)]

        # Sockets: positions Godot reads (relative to the GLB root), against LAYOUT.
        for name, (xr, y, z) in rules.get(section, {}).items():
            o = by_name.get(name)
            if o is None:
                continue
            if o.type != 'EMPTY':
                out.append("%s: %s is a %s, not an empty" % (section, name, o.type))
            p = lib.to_godot(_node_matrix(o, in_set).translation)
            if not (xr[0] - TOL <= p.x <= xr[1] + TOL):
                out.append("%s: %s x %.4f is outside %.2f..%.2f" % (section, name, p.x, xr[0], xr[1]))
            if abs(p.y - y) > TOL or abs(p.z - z) > TOL:
                out.append("%s: %s at %s, expected y %.4f z %.4f" % (section, name, _fmt(p), y, z))
        pairs = {"leg_unit": ("Socket_Hip_L", "Socket_Hip_R"), "body": ("Socket_Shoulder_L", "Socket_Shoulder_R")}
        if section in pairs and all(n in by_name for n in pairs[section]):
            xl, xr_ = (lib.to_godot(_node_matrix(by_name[n], in_set).translation).x for n in pairs[section])
            if abs(xl + xr_) > TOL:
                out.append("%s: %s / %s are not symmetric (x %.4f, %.4f)" % (section, pairs[section][0], pairs[section][1], xl, xr_))

        # Origins at their joints: every piece sits at its GLB origin (its joint), and in the
        # assembled preview its origin is the joint's world position from LAYOUT.
        for name, o in by_name.items():
            if name.startswith(lib.SOCKET_PREFIX):
                continue
            m = _node_matrix(o, in_set)
            if not _is_identity(m):
                out.append("%s: %s is off its joint: GLB transform is not identity (origin %s)" % (
                    section, name, _fmt(lib.to_godot(m.translation))))
            want = built["joints"].get(o.name)
            got = lib.to_godot(_world_matrix(o).translation)
            if want is not None and (got - want).length > TOL:
                out.append("%s: %s origin is at %s in the mech, its joint is at %s" % (section, name, _fmt(got), _fmt(want)))
            if o.type == 'MESH' and lib.signed_volume(o) <= 0.0:
                out.append("%s: %s faces point inward" % (section, name))

        # Limb geometry around the joints (container units, Godot axes).
        for name, o in by_name.items():
            base = name[:-2] if name.endswith(("_L", "_R")) else name
            if o.type != 'MESH' or base not in ("arm_upper", "arm_forearm", "leg_thigh", "leg_shin", "leg_foot"):
                continue
            pts = [lib.to_godot(v.co) for v in o.data.vertices]
            lo = Vector([min(p[i] for p in pts) for i in range(3)])
            hi = Vector([max(p[i] for p in pts) for i in range(3)])
            if any(lo[i] > JOINT_TOL or hi[i] < -JOINT_TOL for i in range(3)):
                out.append("%s: %s does not enclose its joint (bounds %s..%s)" % (section, name, _fmt(lo), _fmt(hi)))
            reach = {"arm_upper": ("the elbow", lib.ELBOW_DROP_C), "leg_thigh": ("the knee", lib.KNEE_DROP_C),
                     "leg_shin": ("the ankle", lib.ANKLE_DROP_C)}
            if base in reach and lo.y > -reach[base][1] + JOINT_TOL:
                out.append("%s: %s ends at y %.4f, short of %s at %.4f" % (section, name, lo.y, reach[base][0], -reach[base][1]))
            face = {"arm_forearm": ("wrist face", lib.WRIST_DROP_C), "leg_foot": ("sole", lib.SOLE_DROP_C)}
            if base in face and abs(lo.y + face[base][1]) > FACE_TOL:
                out.append("%s: %s lowest point y %.4f, the %s is at %.4f" % (section, name, lo.y, face[base][0], -face[base][1]))

        # Triangle budgets.
        if section == "legs":
            groups = {"leg L": [o for n, o in by_name.items() if n.endswith("_L")],
                      "leg R": [o for n, o in by_name.items() if n.endswith("_R")]}
            budget = BUDGETS["leg"]
        else:
            groups = {section: objs}
            budget = BUDGETS["arm" if section.startswith("arm") else section]
        for label, group in groups.items():
            tris = sum(lib.tri_count(o) for o in group)
            if tris > budget:
                out.append("%s: %d triangles, budget %d" % (label, tris, budget))
    return out


def glb_problems(section: str, path: str, recipe: dict) -> list:
    """What a written GLB breaks of the contract, read from the file itself (Godot axes):
    each Socket_* where LAYOUT and the recipe's x spans put it (to 0.001), every other node
    with no translation, rotation or scale, and the wrist face and sole heights."""
    spans = {"Socket_Hip_L": -recipe["leg_unit"]["hip_x"], "Socket_Hip_R": recipe["leg_unit"]["hip_x"]}
    if "body" in recipe:
        spans.update({"Socket_Shoulder_L": -recipe["body"]["shoulder_x"], "Socket_Shoulder_R": recipe["body"]["shoulder_x"]})
    rules = _socket_rules().get(section, {})
    nodes = lib.read_glb_nodes(path)
    out = []
    sockets = sorted(n["name"] for n in nodes if n["name"].startswith(lib.SOCKET_PREFIX))
    if sockets != sorted(rules):
        out.append("sockets %s, expected %s" % (sockets, sorted(rules)))
    for n in nodes:
        name = n["name"]
        if name in rules:
            xr, y, z = rules[name]
            want = Vector((float(spans.get(name, xr[0])), y, z))
            got = n["root"].translation
            if max(abs(got[i] - want[i]) for i in range(3)) > TOL:
                out.append("%s at %s, the contract puts it at %s" % (name, _fmt(got), _fmt(want)))
        elif not name.startswith(lib.SOCKET_PREFIX) and not _is_identity(n["local"]):
            t, r, s = n["local"].decompose()
            out.append("%s has a transform: translation %s, rotation %s, scale %s" % (name, _fmt(t), _fmt(r), _fmt(s)))
        base = name[:-2] if name.endswith(("_L", "_R")) else name
        face = {"arm_forearm": ("wrist face", lib.WRIST_DROP_C), "leg_foot": ("sole", lib.SOLE_DROP_C)}.get(base)
        if face and n["bounds"] is not None and abs(n["bounds"][0].y + face[1]) > FACE_TOL:
            out.append("%s lowest point y %.4f, the %s is at %.4f" % (name, n["bounds"][0].y, face[0], -face[1]))
    return out


def assert_glb(section: str, path: str, recipe: dict) -> None:
    """Raises when the written GLB breaks the contract (see glb_problems)."""
    problems = glb_problems(section, path, recipe)
    if problems:
        raise RuntimeError("%s breaks the frame contract:\n  %s" % (path, "\n  ".join(problems)))


def check(model_id: str) -> list:
    """Builds the model in FRAME_BUILD and returns its contract violations ([] when none)."""
    return _violations(_assemble(model_id))


def build(model_id: str, out_dir: str) -> dict:
    """Builds the model, checks it, exports its GLBs to out_dir, and reads each written file
    back against the contract (assert_glb), failing loudly. Returns section -> path."""
    built = _assemble(model_id)
    problems = _violations(built)
    if problems:
        raise ValueError("%s breaks the frame contract:\n  %s" % (model_id, "\n  ".join(problems)))
    out = os.path.normpath(out_dir if os.path.isabs(out_dir) else os.path.join(REPO_DIR, out_dir))
    paths = {}
    names = built["recipe"].get("files", {})
    for section, objs in built["sections"].items():
        path = os.path.join(out, "%s.glb" % names.get(section, "%s_%s" % (model_id, FILES[section])))
        lib.export_glb(objs, path)
        assert_glb(section, path, built["recipe"])
        paths[section] = path
    return paths


def build_leg_unit(model_id: str, out_dir: str) -> str:
    """Builds only the leg unit (the pelvis) of a recipe, for a model whose other sections do not exist yet."""
    recipe = _recipe(model_id)
    lib.new_build_scene()
    lay, hx = lib.LAYOUT, float(recipe["leg_unit"]["hip_x"])
    objs = [lib.add_socket(name, lib.gd(*pos)) for name, pos in (
        ("Socket_Waist", lay["leg_waist"]), ("Socket_Hip_L", (-hx, lay["hip_y"], lay["hip_z"])),
        ("Socket_Hip_R", (hx, lay["hip_y"], lay["hip_z"])))]
    mat = lib.frame_material()
    tris = 0
    for name, parts in _build_parts(recipe["leg_unit"]).items():
        obj = lib.join(parts, name)
        obj.data.materials.clear()
        obj.data.materials.append(mat)
        tris += lib.tri_count(obj)
        objs.append(obj)
    if tris > BUDGETS["leg_unit"]:
        raise ValueError("%s leg unit: %d triangles, the budget is %d" % (model_id, tris, BUDGETS["leg_unit"]))
    path = os.path.join(out_dir, "%s_leg_unit.glb" % model_id)
    lib.export_glb(objs, path)
    assert_glb("leg_unit", path, recipe)
    return path
