"""ADR 0009's proportions for the armour sets. recipes.py and sentry.py stay drawn round the first torso (shoulders 1.55 m
out, the cockpit in the middle); build_armor.py runs every finished object through refit(), in true metres, before the bake.

  body    narrower (WIDTH), lower in front (about the waist), shallower in front; behind, it keeps its height and reaches
          over the cabin, which stands behind the spine
  head    the sensor block grows (grow_head, before the body is refitted) so it reads between the narrower shoulders
  arms    shoulder boxes shrink about the joint; arm plates slim with the frame's arms (arm_length.ARM_WIDTH) and take
          their lengths (arm_length.lengthen_object)
  thighs  the plates reach up over the hip joint
  feet    three-clawed covers narrow, the hips stand closer
  pelvis  narrows with the hips"""
import bmesh

import arm_length

WAIST = -0.84
WIDTH, FRONT_HEIGHT, FRONT_DEPTH, REAR_DEPTH = 0.72, 0.85, 0.62, 1.09
HATCH_WIDTH, HATCH_BACK = 0.80, 0.14  # the rear hatch covers the cabin door: a little wider, moved back behind the side walls
REAR_FROM, REAR_FULL = 0.0, 0.40  # metres behind the body axis over which the full height returns
POD = 0.86
HIP = 0.74 / 0.95
THIGH_TOP = 0.09  # the plates' new top, above the hip joint
FOOT_WIDTH = {"bulwark": 0.80, "drover": 0.80, "sentry": 1.0}


def _body(x, y, z):
    t = min(max((z - REAR_FROM) / (REAR_FULL - REAR_FROM), 0.0), 1.0)
    h = FRONT_HEIGHT + (1.0 - FRONT_HEIGHT) * t
    return x * WIDTH, WAIST + (y - WAIST) * h, z * (FRONT_DEPTH if z < 0 else REAR_DEPTH)


def grow_head(parts, before, centre, scale):
    """Scales what a head drawing just added to `parts` (Godot axes, about `centre`); `before` holds each part's vertices from before it."""
    for p, old in zip(parts, before):
        for v in p.bm.verts:
            if v not in old:
                v.co = type(v.co)(centre[k] + (v.co[k] - centre[k]) * scale[k] for k in range(3))


def refit(obj, slot, variant, drawn_at):
    """`obj`: a finished Blender object (Blender axes); limbs are drawn at `drawn_at` of true size."""
    name = obj.name
    k = 1.0 if slot in ("body", "head") or name.startswith("Pelvis") else 1.0 / drawn_at
    if slot.startswith("arm"):
        arm_length.lengthen_object(obj, k)
    if slot == "body" and name != "HatchRear":  # _body() bends at these depths: a plate crossing one needs an edge there
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        for z in (0.0, REAR_FULL):
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, -z, 0), plane_no=(0, 1, 0), dist=1e-5)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(obj.data)
        bm.free()
    verts = obj.data.vertices
    if name == "ThighShell":
        hi = max(v.co.z for v in verts) * k
        lo = min(v.co.z for v in verts) * k
        s = (THIGH_TOP - lo) / (hi - lo)
    for v in verts:
        x, y, z = v.co.x * k, v.co.z * k, -v.co.y * k
        if name == "HatchRear":
            x, y, z = x * HATCH_WIDTH, y, z * 0.97 + HATCH_BACK
        elif slot == "body":
            x, y, z = _body(x, y, z)
        elif name.startswith("Pelvis"):
            x *= HIP
        elif name == "pauldron_shell":
            x, y, z = x * POD, y * POD, z * POD
        elif slot.startswith("arm"):
            x, z = x * arm_length.ARM_WIDTH, z * arm_length.ARM_WIDTH
        elif name == "ThighShell":
            y = lo + (y - lo) * s
        elif name == "FootShell":
            x *= FOOT_WIDTH[variant]
        v.co.x, v.co.z, v.co.y = x / k, y / k, -z / k
    obj.data.update()


def cavity(name, half):
    """A fit cavity's half width and depth, slimmed with the arm plates it measures."""
    w = arm_length.ARM_WIDTH if name in ("UpperArmShell", "ForearmShell") else 1.0
    return half[0] * w, half[1] * w
