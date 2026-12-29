"""Blender building blocks for the frame models (Blender 5.2, run inside Blender).

Coordinates are Blender axes: +X right, +Y forward (front features face +Y), +Z up.
The glTF export (export_yup) maps Blender (x, y, z) to Godot (x, z, -y), so +Y
becomes Godot forward (-Z). `gd()` and `to_godot()` convert between the two.

LAYOUT holds the shared joint layout in Godot mecha-local metres, as the Global
Constraints write it. Limb GLBs use container units (metres / LIMB_WORLD_SCALE); the
*_C constants are the limb joint drops in those units.

Every object the builders make is linked into the build scene (FRAME_BUILD) only.
An object's name in the GLB is `export_name(obj)`: the exact name it was asked
for, even when Blender had to give the object a ".001" suffix because another
scene already uses the name. export_glb writes those exact names into the file.
"""
import json
import math
import os
import re
import struct

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

WORLD_SCALE = 1.68  # body containers
LIMB_WORLD_SCALE = 2.1  # arm and leg containers (MechaScaleSystem.LIMB_WORLD_SCALE, ADR 0008)
SOCKET_PREFIX = "Socket_"  # Godot reads every node named Socket_* as a socket

LAYOUT = {
    # Leg unit: mecha-local metres, origin on the ground under the leg unit.
    "leg_waist": (0.0, 4.251, 0.0),  # Socket_Waist
    "hip_y": 3.751,
    "hip_z": 0.0,
    "hip_x": (0.74, 0.74),  # allowed |x| of Socket_Hip_L / Socket_Hip_R
    "knee_drop": 1.675,  # knee below the hip
    "ankle_drop": 1.6135,  # ankle below the knee
    "ankle_height": 0.4625,  # ankle above the ground (sole of the foot)
    # Body: body-local metres, origin at the Body pivot.
    "body_waist": (0.0, -0.84, 0.0),  # Socket_Waist
    "shoulder_y": 0.231,
    "shoulder_z": 0.0,
    "shoulder_x": (1.42, 1.42),  # allowed |x| of Socket_Shoulder_L / Socket_Shoulder_R
    "elbow_drop": 1.05,  # elbow below the shoulder
    "neck": (0.0, 0.330, -0.16),  # Socket_Neck, an invisible marker
}


def to_container(v: float) -> float:
    """Mech metres to limb container units."""
    return v / LIMB_WORLD_SCALE


# Limb joints in container units, each below its parent joint.
ELBOW_DROP_C = to_container(LAYOUT["elbow_drop"])  # 0.3800
KNEE_DROP_C = to_container(LAYOUT["knee_drop"])  # 0.7976
ANKLE_DROP_C = to_container(LAYOUT["ankle_drop"])  # 0.7685
SOLE_DROP_C = to_container(LAYOUT["ankle_height"])  # 0.2202, sole below the ankle
WRIST_DROP_C = 0.465 + 0.15 / LIMB_WORLD_SCALE  # arm_length.py; wrist cuff face below the elbow (part_mesh_manager FRAME_MODEL_WRIST_Y)

# One frame colour for every model (gunmetal, as the Heavy GLBs).
FRAME_MATERIAL = "FrameBuild_Gunmetal"
FRAME_RGBA = (0.09, 0.10, 0.12, 1.0)
FRAME_METALLIC = 0.6
FRAME_ROUGHNESS = 0.45

SHARP_ANGLE = math.radians(40.0)  # edges sharper than this shade hard
BEVEL_ANGLE = math.radians(45.0)  # bevel() rounds edges sharper than this

_DUPLICATE_SUFFIX = re.compile(r"\.\d{3,}$")
_scene = None  # the build scene new_build_scene() made; builders link into it


def gd(x: float, y: float, z: float) -> Vector:
    """A Godot-axes point as Blender coordinates."""
    return Vector((x, -z, y))


def to_godot(v) -> Vector:
    """A Blender-axes point as Godot coordinates (what the GLB holds)."""
    return Vector((v[0], v[2], -v[1]))


def has_duplicate_suffix(name: str) -> bool:
    return bool(_DUPLICATE_SUFFIX.search(name))


def export_name(obj) -> str:
    """The node name this object gets in the GLB."""
    return str(obj.get("frame_name", obj.name))


def new_build_scene(name: str = "FRAME_BUILD"):
    """Empties and reuses the scene `name` (creating it once). Touches no other scene:
    an object also linked to another scene is only unlinked from this one."""
    global _scene
    scene = bpy.data.scenes.get(name) or bpy.data.scenes.new(name)
    data = set()
    own = [scene.collection] + list(scene.collection.children_recursive)
    for obj in list(scene.objects):
        if all(s == scene for s in obj.users_scene):
            if obj.data is not None:
                data.add(obj.data)
            bpy.data.objects.remove(obj)
        else:
            for coll in list(obj.users_collection):
                if coll in own:
                    coll.objects.unlink(obj)
    for coll in list(scene.collection.children_recursive):
        if coll.users <= 1:
            bpy.data.collections.remove(coll)
    for d in data:
        if d.users == 0 and isinstance(d, bpy.types.Mesh):
            bpy.data.meshes.remove(d)
    _scene = scene
    return scene


def _link(obj, name: str):
    obj["frame_name"] = name
    if _scene is None:
        raise RuntimeError("call new_build_scene() before building")
    _scene.collection.objects.link(obj)
    return obj


def _signed_volume(verts, faces) -> float:
    vol = 0.0
    for f in faces:
        a = verts[f[0]]
        for i in range(1, len(f) - 1):
            vol += a.dot(verts[f[i]].cross(verts[f[i + 1]]))
    return vol / 6.0


def _mesh_object(name: str, verts, faces):
    """A closed mesh object with outward faces (Godot culls and lights by winding)."""
    verts = [Vector(v) for v in verts]
    if _signed_volume(verts, faces) < 0.0:
        faces = [tuple(reversed(f)) for f in faces]
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    me.update()
    return _link(bpy.data.objects.new(name, me), name)


def _superellipse(sides: int, exponent: float):
    pts = []
    for k in range(sides):
        a = 2.0 * math.pi * k / sides
        c, s = math.cos(a), math.sin(a)
        pts.append((math.copysign(abs(c) ** (2.0 / exponent), c), math.copysign(abs(s) ** (2.0 / exponent), s)))
    return pts


def _along(pts, t: float):
    """Point and unit tangent at fraction t of the polyline's length."""
    lengths = [(pts[i + 1] - pts[i]).length for i in range(len(pts) - 1)]
    total = sum(lengths)
    if total <= 0.0:
        raise ValueError("path has no length")
    s = min(max(t, 0.0), 1.0) * total
    for i, seg in enumerate(lengths):
        if s <= seg or i == len(lengths) - 1:
            u = 0.0 if seg == 0.0 else min(s / seg, 1.0)
            tan = (pts[i + 1] - pts[i]).normalized()
            if u >= 1.0 - 1e-9 and i + 1 < len(lengths):  # on a bend: average both segments
                tan = (tan + (pts[i + 2] - pts[i + 1]).normalized()).normalized()
            elif u <= 1e-9 and i > 0:
                tan = (tan + (pts[i] - pts[i - 1]).normalized()).normalized()
            return pts[i].lerp(pts[i + 1], u), tan
        s -= seg
    raise AssertionError("unreachable")


def _loft(name: str, path: list, stations: list, ring):
    """A capped tube along `path` (a polyline) whose section at each station is ring(hw, hd): a list
    of (w, d) offsets in the section plane, the same count at every station."""
    pts = [Vector(p) for p in path]
    if len(pts) < 2 or len(stations) < 2:
        raise ValueError("%s: a member needs 2+ path points and 2+ stations" % name)
    span = pts[-1] - pts[0]
    ref = Vector((0.0, 0.0, 1.0)) if span.length > 0 and abs(span.normalized().x) > 0.7 else Vector((1.0, 0.0, 0.0))
    verts = []
    sides = None
    for t, hw, hd in sorted(stations, key=lambda s: s[0]):
        pos, tan = _along(pts, t)
        w = ref - ref.dot(tan) * tan
        if w.length < 1e-6:
            w = Vector((0.0, 1.0, 0.0)) - Vector((0.0, 1.0, 0.0)).dot(tan) * tan
        w.normalize()
        d = tan.cross(w)
        section = ring(hw, hd)
        if sides is not None and len(section) != sides:
            raise ValueError("%s: every station needs the same section point count" % name)
        sides = len(section)
        verts.extend(pos + w * cx + d * cy for cx, cy in section)
    rings = len(stations)
    faces = []
    for r in range(rings - 1):
        for k in range(sides):
            a, b = r * sides + k, r * sides + (k + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple(range((rings - 1) * sides, rings * sides)))
    return _mesh_object(name, verts, faces)


def loft_member(name: str, path: list, stations: list, exponent: float = 2.5, sides: int = 10):
    """A capped tube along `path` (a polyline). Each station is (t along the path 0..1,
    half-width, half-depth); the section between stations is linear, so add stations
    for waists and curves. The section is a superellipse (2 = ellipse, higher = boxier).
    Half-width runs along world X, or along Z for a member running mostly along X;
    half-depth runs along the remaining axis."""
    unit = _superellipse(sides, exponent)
    return _loft(name, path, stations, lambda hw, hd: [(cx * hw, cy * hd) for cx, cy in unit])


PROFILES = ("box", "ibeam", "channel")


def section_points(profile: str, hw: float, hd: float, chamfer: float = 0.3, web: float = 0.3,
                   flange: float = 0.3, roll: float = 0.0) -> list:
    """Steel sections as (w, d) points, counter-clockwise, for a section hw by hd (half sizes):
      box      a box section with 45-degree chamfered corners (chamfer x the smaller half size);
      ibeam    an I-beam: flanges at +-d over the full width, a web of half-thickness web x hw;
      channel  a C-channel: the web on the -w side (thickness 2 x web x hw), flanges at +-d
               (thickness flange x hd), open toward +w.
    roll turns the section in its plane (degrees)."""
    if profile == "box":
        c = chamfer * min(hw, hd)
        pts = [(hw, -(hd - c)), (hw, hd - c), (hw - c, hd), (-(hw - c), hd),
               (-hw, hd - c), (-hw, -(hd - c)), (-(hw - c), -hd), (hw - c, -hd)]
    elif profile == "ibeam":
        tf, tw = flange * hd, web * hw
        pts = [(hw, -hd), (hw, -hd + tf), (tw, -hd + tf), (tw, hd - tf), (hw, hd - tf), (hw, hd),
               (-hw, hd), (-hw, hd - tf), (-tw, hd - tf), (-tw, -hd + tf), (-hw, -hd + tf), (-hw, -hd)]
    elif profile == "channel":
        tf, tw = flange * hd, 2.0 * web * hw
        pts = [(-hw, -hd), (hw, -hd), (hw, -hd + tf), (-hw + tw, -hd + tf),
               (-hw + tw, hd - tf), (hw, hd - tf), (hw, hd), (-hw, hd)]
    else:
        raise ValueError("unknown profile %r (use one of %s)" % (profile, PROFILES))
    if roll:
        c, s = math.cos(math.radians(roll)), math.sin(math.radians(roll))
        pts = [(x * c - y * s, x * s + y * c) for x, y in pts]
    return pts


def beam_member(name: str, path: list, stations: list, profile: str = "box", chamfer: float = 0.3,
                web: float = 0.3, flange: float = 0.3, roll: float = 0.0):
    """A steel member along `path` with a section_points() profile; stations as loft_member (the
    section scales with each station's half-width and half-depth, chamfers stay at 45 degrees)."""
    return _loft(name, path, stations,
                 lambda hw, hd: section_points(profile, hw, hd, chamfer, web, flange, roll))


def prism(name: str, pts: list, thickness: float):
    """A flat plate (gusset, bracket, claw blade): the planar polygon `pts` (3+ points, in order)
    thickened by `thickness` along its normal, centred on the polygon."""
    p = [Vector(v) for v in pts]
    if len(p) < 3:
        raise ValueError("%s: a plate needs 3+ points" % name)
    n = Vector((0.0, 0.0, 0.0))
    for i, a in enumerate(p):  # Newell normal
        b = p[(i + 1) % len(p)]
        n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
    if n.length < 1e-9:
        raise ValueError("%s: plate points are collinear" % name)
    off = n.normalized() * (thickness * 0.5)
    k = len(p)
    verts = [v - off for v in p] + [v + off for v in p]
    faces = [tuple(reversed(range(k))), tuple(range(k, 2 * k))]
    faces += [(i, (i + 1) % k, k + (i + 1) % k, k + i) for i in range(k)]
    return _mesh_object(name, verts, faces)


def strut(name: str, a, b, r: float, sides: int = 6):
    """A round bar from a to b."""
    return loft_member(name, [a, b], [(0.0, r, r), (1.0, r, r)], exponent=2.0, sides=sides)


def piston(name: str, a, b, r_outer: float, r_inner: float) -> list:
    """A hydraulic: a cylinder from a over 55% of the way, a rod from 45% on to b."""
    a, b = Vector(a), Vector(b)
    return [
        strut(name + "_cylinder", a, a.lerp(b, 0.55), r_outer, sides=8),
        strut(name + "_rod", a.lerp(b, 0.45), b, r_inner, sides=8),
    ]


def bevel(obj, width: float, segments: int = 1) -> None:
    """Chamfers (segments 1) or rounds the object's edges sharper than BEVEL_ANGLE."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    edges = [e for e in bm.edges if e.is_manifold and e.calc_face_angle(0.0) >= BEVEL_ANGLE]
    bmesh.ops.bevel(bm, geom=edges, offset=width, segments=segments, affect='EDGES', profile=0.5, clamp_overlap=True)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def _shade(obj) -> None:
    """Smooth faces with hard edges above SHARP_ANGLE (normals the GLB carries)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = not (e.is_manifold and e.calc_face_angle(0.0) > SHARP_ANGLE)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def mirror_x(obj, name: str):
    """A copy mirrored across X (left <-> right), faces kept outward."""
    me = obj.data.copy()
    me.name = name
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.scale(bm, vec=(-1.0, 1.0, 1.0), verts=bm.verts)
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.update()
    out = _link(bpy.data.objects.new(name, me), name)
    out.location = (-obj.location.x, obj.location.y, obj.location.z)
    return out


def join(objs: list, name: str):
    """One mesh object from `objs` (each placed by its own transform); the sources are
    removed. The result has an identity transform and hard-surface shading."""
    verts, faces = [], []
    for o in objs:
        m = o.matrix_basis
        base = len(verts)
        verts.extend(m @ v.co for v in o.data.vertices)
        faces.extend(tuple(base + i for i in p.vertices) for p in o.data.polygons)
    for o in objs:
        me = o.data
        bpy.data.objects.remove(o)
        if me.users == 0:
            bpy.data.meshes.remove(me)
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    out = _link(bpy.data.objects.new(name, me), name)
    _shade(out)
    return out


def add_socket(name: str, pos):
    """A plain Empty Godot reads as a socket (MechSocketLayout.sockets_from_scene)."""
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_type = 'PLAIN_AXES'
    obj.empty_display_size = 0.15
    obj.location = Vector(pos)
    return _link(obj, name)


def add_empty(name: str, pos=(0.0, 0.0, 0.0), scale: float = 1.0, parent=None):
    """A plain Empty (a node such as CockpitTub, or a preview rig)."""
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_type = 'PLAIN_AXES'
    obj.empty_display_size = 0.1
    obj.location = Vector(pos)
    obj.scale = (scale, scale, scale)
    obj.parent = parent
    return _link(obj, name)


def frame_material():
    """The shared frame material (made once; reused on later runs)."""
    mat = bpy.data.materials.get(FRAME_MATERIAL)
    if mat is None:
        mat = bpy.data.materials.new(FRAME_MATERIAL)
        mat.use_nodes = True
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        for sock in bsdf.inputs:
            if sock.identifier == "Base Color":
                sock.default_value = FRAME_RGBA
            elif sock.identifier == "Metallic":
                sock.default_value = FRAME_METALLIC
            elif sock.identifier == "Roughness":
                sock.default_value = FRAME_ROUGHNESS
        mat.diffuse_color = FRAME_RGBA
        mat.use_backface_culling = False
    return mat


def tri_count(obj) -> int:
    if obj.type != 'MESH':
        return 0
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def signed_volume(obj) -> float:
    """Positive when the mesh's faces point outward."""
    return _signed_volume([v.co.copy() for v in obj.data.vertices], [tuple(p.vertices) for p in obj.data.polygons])


def _read_glb(path: str):
    with open(path, "rb") as f:
        data = f.read()
    magic, _version, _length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF":
        raise ValueError("%s is not a GLB" % path)
    json_len, json_type = struct.unpack_from("<I4s", data, 12)
    if json_type != b"JSON":
        raise ValueError("%s: first chunk is not JSON" % path)
    doc = json.loads(data[20:20 + json_len])
    rest = data[20 + json_len:]
    return doc, rest


def _write_glb(path: str, doc, rest: bytes) -> None:
    js = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    js += b" " * (-len(js) % 4)
    body = struct.pack("<I4s", len(js), b"JSON") + js + rest
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)


def _node_local(node) -> Matrix:
    if "matrix" in node:  # column-major
        return Matrix([node["matrix"][i::4] for i in range(4)])
    x, y, z, w = node.get("rotation", (0.0, 0.0, 0.0, 1.0))
    return Matrix.LocRotScale(Vector(node.get("translation", (0.0, 0.0, 0.0))), Quaternion((w, x, y, z)),
                              Vector(node.get("scale", (1.0, 1.0, 1.0))))


def read_glb_nodes(path: str) -> list:
    """Every node of a GLB as written, in its own axes (glTF = Godot axes). Each is a dict:
    name; local (its transform as stored); root (relative to the scene root, as Godot's
    MechSocketLayout.sockets_from_scene composes it); is_root; bounds ((min, max) of its
    mesh positions, None for an empty)."""
    doc, _ = _read_glb(path)
    nodes = doc.get("nodes", [])
    parent = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
    out = []
    for i, n in enumerate(nodes):
        local = _node_local(n)
        root, j = local.copy(), i
        while j in parent:
            j = parent[j]
            root = _node_local(nodes[j]) @ root
        bounds = None
        if "mesh" in n:
            accs = [doc["accessors"][p["attributes"]["POSITION"]] for p in doc["meshes"][n["mesh"]]["primitives"]]
            bounds = (Vector([min(a["min"][k] for a in accs) for k in range(3)]),
                      Vector([max(a["max"][k] for a in accs) for k in range(3)]))
        out.append({"name": n.get("name", ""), "local": local, "root": root, "is_root": i not in parent, "bounds": bounds})
    return out


def export_glb(objs: list, path: str) -> None:
    """Writes exactly `objs` to a GLB (export_yup). Each object whose parent is not
    exported (a preview rig) is written with its local transform, so a piece built
    at its joint lands at the GLB origin. Node names are the exact export names."""
    objs = list(objs)
    scene = _scene
    if scene is None or any(scene not in o.users_scene for o in objs):
        raise RuntimeError("export_glb exports objects of the build scene only")
    wm = bpy.context.window_manager
    win = bpy.context.window or wm.windows[0]
    previous = win.scene
    in_set = set(objs)
    detached = [(o, o.parent) for o in objs if o.parent is not None and o.parent not in in_set]
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    try:
        win.scene = scene
        view_layer = win.view_layer
        for o, _ in detached:
            o.parent = None
        for o in view_layer.objects:
            o.select_set(False, view_layer=view_layer)
        for o in objs:
            o.select_set(True, view_layer=view_layer)
        view_layer.update()
        with bpy.context.temp_override(window=win):
            bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_yup=True, export_format='GLB',
                                      use_active_scene=True, export_animations=False)
    finally:
        for o, parent in detached:
            o.parent = parent
        win.scene = previous
    names = {o.name: export_name(o) for o in objs}
    doc, rest = _read_glb(path)
    for node in doc.get("nodes", []):
        node["name"] = names.get(node.get("name", ""), node.get("name", ""))
    _write_glb(path, doc, rest)
    written = sorted(n["name"] for n in read_glb_nodes(path))
    if written != sorted(names.values()):
        raise RuntimeError("%s: nodes %s, expected %s" % (path, written, sorted(names.values())))
