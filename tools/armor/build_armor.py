"""Builds the WA-45 Bulwark, WA-38 Drover, WA-52 Sentry and TM-71 Anvil (tankmech) armour GLBs.

    pip install bpy==5.3.1
    python tools/armor/build_armor.py [bulwark|drover|sentry|tankmech] [body|head|arm_left|arm_right|leg_left] [--nobake] [--out DIR]

Geometry: one file per set (bulwark.py, drover.py, sentry.py, tankmech.py); what their limbs share, the size rule included, is
in limbs.py. Colour, wear, occlusion and edge normals are baked to one atlas per GLB. Output replaces the model files behind
wanzer_*_001 (Bulwark), wanzer_* (Drover), wanzer_*_002 (Sentry) and tankmech_*.
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.append(os.path.join(HERE, "..", "frames"))  # after this folder: both hold a "recipes"
import bulwark  # noqa: E402
import drover  # noqa: E402
import proportions  # noqa: E402
import sentry  # noqa: E402
import tankmech  # noqa: E402
from armor_kit import MATS  # noqa: E402

PARTS_DIR = os.path.join(HERE, "..", "..", "scenes", "mecha", "parts")
# limbs.as_drawn() hands the limbs over at 0.8 of their size; files are written in true metres (ADR 0008).
LIMB_DRAWN_AT = 0.8
FILE = {"bulwark": "wanzer_%s_001", "drover": "wanzer_%s", "sentry": "wanzer_%s_002", "tankmech": "tankmech_%s"}
VARIANTS = tuple(FILE)
## Grey-only sets: no camo, no tinted dirt or glass. The dye system gives the colour.
GREY = {"sentry"}
## Camo in square blocks lined up with the plates (the others' cells are turned). Grey tones, so the dye system can tint them.
SQUARE_CAMO = {"tankmech"}
PALETTE = {  # linear-ish sRGB triples: main camo x3, secondary paint, ochre
    "bulwark": [(0.235, 0.265, 0.165), (0.40, 0.425, 0.345), (0.62, 0.60, 0.50), (0.17, 0.19, 0.135), (0.50, 0.35, 0.13)],
    "drover": [(0.43, 0.385, 0.285), (0.60, 0.555, 0.44), (0.29, 0.285, 0.235), (0.235, 0.24, 0.225), (0.44, 0.31, 0.13)],
    # three greys, paint2 (pale panels), ochre (rust panels)
    "tankmech": [(0.375, 0.39, 0.405), (0.475, 0.49, 0.50), (0.29, 0.305, 0.325), (0.505, 0.495, 0.46), (0.36, 0.20, 0.13)],
    # paint, -, -, paint2 (mid grey), ochre (used as the white accent)
    "sentry": [(0.62, 0.62, 0.62), (0.62, 0.62, 0.62), (0.62, 0.62, 0.62), (0.34, 0.34, 0.34), (0.80, 0.80, 0.80)],
}
FIXED_GREY = {"steel": ((0.20, 0.20, 0.20), 0.48), "dark": ((0.055, 0.055, 0.055), 0.75),
              "lens": ((0.12, 0.12, 0.12), 0.12), "stencil": ((0.10, 0.10, 0.10), 0.75)}
FIXED = {"steel": ((0.20, 0.20, 0.195), 0.48), "dark": ((0.055, 0.057, 0.06), 0.75),
         "lens": ((0.10, 0.17, 0.16), 0.15), "stencil": ((0.78, 0.77, 0.70), 0.75)}


def lin(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (1.0,)


def make_mats(v):
    """One node material per paint type; `mode` nodes let the bake switch between colour and ORM."""
    pal = PALETTE[v]
    grey = v in GREY
    fixed = FIXED_GREY if grey else FIXED
    out = []
    for name in MATS:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        N, L = nt.nodes, nt.links
        N.clear()
        new = lambda t, **k: _node(N, t, **k)
        geo = new("ShaderNodeNewGeometry")
        paint = name in ("paint", "paint2", "ochre")

        # --- colour ---
        if name == "paint" and not grey:  # hard-edged camo cells, three tones
            mp = new("ShaderNodeMapping")
            mp.inputs["Rotation"].default_value = (0.0, 0.0, 0.0) if v in SQUARE_CAMO else (0.5, 0.35, 0.6)
            L.new(geo.outputs["Position"], mp.inputs["Vector"])
            vo = new("ShaderNodeTexVoronoi", distance="CHEBYCHEV")
            vo.inputs["Scale"].default_value = 1.9 if v in SQUARE_CAMO else 2.3
            L.new(mp.outputs[0], vo.inputs["Vector"])
            sep = new("ShaderNodeSeparateColor")
            L.new(vo.outputs["Color"], sep.inputs[0])
            rp = new("ShaderNodeValToRGB")
            rp.color_ramp.interpolation = "CONSTANT"
            e = rp.color_ramp.elements
            e[0].color, e[1].color = lin(pal[0]), lin(pal[1])
            e[1].position = 0.46
            x = e.new(0.78)
            x.color = lin(pal[2])
            L.new(sep.outputs[0], rp.inputs[0])
            col = rp.outputs[0]
        else:
            rgb = new("ShaderNodeRGB")
            rgb.outputs[0].default_value = lin({"paint": pal[0], "paint2": pal[3], "ochre": pal[4]}.get(name) or fixed[name][0])
            col = rgb.outputs[0]

        # Dirt: large soft noise plus darkening in crevices.
        nz = new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 3.0
        nz.inputs["Detail"].default_value = 8.0
        L.new(geo.outputs["Position"], nz.inputs["Vector"])
        ao = new("ShaderNodeAmbientOcclusion", samples=8)
        ao.inputs["Distance"].default_value = 0.22
        col = mix(nt, col, (0.09, 0.09, 0.09, 1) if grey else (0.10, 0.085, 0.06, 1), ramp(nt, nz.outputs[0], 0.48, 0.78, 0.0, 0.32))
        col = mix(nt, col, (0.02, 0.02, 0.02, 1) if grey else (0.022, 0.020, 0.016, 1), ramp(nt, ao.outputs["AO"], 0.15, 0.85, 0.72, 0.0))

        # Edge wear: where the bevel normal leaves the face normal, broken up by fine noise.
        wear = None
        if paint:
            bv = new("ShaderNodeBevel", samples=6)
            bv.inputs["Radius"].default_value = 0.016
            dot = new("ShaderNodeVectorMath", operation="DOT_PRODUCT")
            L.new(bv.outputs[0], dot.inputs[0])
            L.new(geo.outputs["True Normal"], dot.inputs[1])
            edge = ramp(nt, dot.outputs["Value"], 0.90, 0.985, 1.0, 0.0)
            n2 = new("ShaderNodeTexNoise")
            n2.inputs["Scale"].default_value = 17.0
            n2.inputs["Detail"].default_value = 6.0
            L.new(geo.outputs["Position"], n2.inputs["Vector"])
            mul = new("ShaderNodeMath", operation="MULTIPLY")
            L.new(edge, mul.inputs[0])
            L.new(ramp(nt, n2.outputs[0], 0.50, 0.60, 0.0, 0.85), mul.inputs[1])
            wear = mul.outputs[0]
            col = mix(nt, col, lin((0.50, 0.50, 0.50) if grey else (0.50, 0.49, 0.45)), wear)
        em_col = new("ShaderNodeEmission", name="EM_COL")
        L.new(col, em_col.inputs[0])

        # --- occlusion / roughness / metallic ---
        ao2 = new("ShaderNodeAmbientOcclusion", samples=8)
        ao2.inputs["Distance"].default_value = 0.6
        comb = new("ShaderNodeCombineColor")
        L.new(ramp(nt, ao2.outputs["AO"], 0.0, 0.9, 0.25, 1.0), comb.inputs[0])
        rough = 0.72 if paint else fixed[name][1]
        L.new(ramp(nt, nz.outputs[0], 0.3, 0.7, max(0.05, rough - 0.07), min(1.0, rough + 0.10)), comb.inputs[1])
        comb.inputs[2].default_value = {"steel": 0.7, "dark": 0.3}.get(name, 0.0)
        em_orm = new("ShaderNodeEmission", name="EM_ORM")
        L.new(comb.outputs[0], em_orm.inputs[0])

        # --- normal: rounded edges plus faint cast-plate grain ---
        bs = new("ShaderNodeBsdfDiffuse", name="BS")
        bn = new("ShaderNodeBevel", samples=8)
        bn.inputs["Radius"].default_value = 0.014
        bp = new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = 0.10
        bp.inputs["Distance"].default_value = 0.01
        n3 = new("ShaderNodeTexNoise")
        n3.inputs["Scale"].default_value = 45.0
        L.new(geo.outputs["Position"], n3.inputs["Vector"])
        L.new(n3.outputs[0], bp.inputs["Height"])
        L.new(bn.outputs[0], bp.inputs["Normal"])
        L.new(bp.outputs[0], bs.inputs["Normal"])
        new("ShaderNodeOutputMaterial", name="OUT")
        new("ShaderNodeTexImage", name="TARGET")
        out.append(m)
    return out


def _node(N, t, name=None, **k):
    n = N.new(t)
    if name:
        n.name = name
    for a, b in k.items():
        setattr(n, a, b)
    return n


def ramp(nt, sock, a, b, oa, ob):
    n = nt.nodes.new("ShaderNodeMapRange")
    for i, x in enumerate((a, b, oa, ob)):
        n.inputs[i + 1].default_value = x
    nt.links.new(sock, n.inputs[0])
    return n.outputs[0]


def mix(nt, a, b, fac):
    n = nt.nodes.new("ShaderNodeMixRGB")
    nt.links.new(fac, n.inputs[0])
    nt.links.new(a, n.inputs[1])
    n.inputs[2].default_value = b
    return n.outputs[0]


def bake(objs, mats, size, stem):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.use_denoising = False
    sc.render.bake.margin = 6
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.002, area_weight=0.0)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.002, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    # Parts share joint space: spread them out so occlusion only sees each part's own mesh.
    for i, o in enumerate(objs):
        o.location.x = i * 20.0
    img = {}
    for kind, src, btype, spp in (("basecolor", "EM_COL", "EMIT", 8), ("orm", "EM_ORM", "EMIT", 8), ("normal", "BS", "NORMAL", 12)):
        im = bpy.data.images.new(kind, size, size)
        if kind != "basecolor":
            im.colorspace_settings.name = "Non-Color"
        img[kind] = im
        for m in mats:
            nt = m.node_tree
            t = nt.nodes["TARGET"]
            t.image = im
            nt.nodes.active = t
            nt.links.new(nt.nodes[src].outputs[0], nt.nodes["OUT"].inputs[0])
        sc.cycles.samples = spp
        bpy.ops.object.bake(type=btype)
        im.pack()
    for o in objs:
        o.location.x = 0.0
    return img


def final_mat(stem, img):
    m = bpy.data.materials.new(stem)
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes["Principled BSDF"]
    tx = {}
    for k, im in img.items():
        tx[k] = nt.nodes.new("ShaderNodeTexImage")
        tx[k].image = im
    nt.links.new(tx["basecolor"].outputs[0], bs.inputs["Base Color"])
    sp = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tx["orm"].outputs[0], sp.inputs[0])
    nt.links.new(sp.outputs[1], bs.inputs["Roughness"])
    nt.links.new(sp.outputs[2], bs.inputs["Metallic"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tx["normal"].outputs[0], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], bs.inputs["Normal"])
    grp = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    grp.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    g = nt.nodes.new("ShaderNodeGroup")
    g.node_tree = grp
    nt.links.new(sp.outputs[0], g.inputs[0])
    return m


def build(v, do_bake, out_dir):
    own = {"bulwark": bulwark, "drover": drover, "sentry": sentry, "tankmech": tankmech}[v]
    jobs = [("body", own.body, 2048), ("head", own.head, 1024), ("arm_left", lambda: own.arm(-1), 1024), ("arm_right", lambda: own.arm(1), 1024),
            ("leg_left", own.leg, 2048)]
    only = {j[0] for j in jobs} & set(sys.argv)
    for slot, make, size in jobs:
        if only and slot not in only:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.scene.world = bpy.data.worlds.new("w")
        mats = make_mats(v)
        parts = make()
        rooms = [(p.name, p.fit_room) for p in parts if p.fit_room]
        objs = [p.finish(mats) for p in parts]
        for o in objs:  # the plates were drawn round the first torso and limbs
            proportions.refit(o, slot, LIMB_DRAWN_AT)
        stem = FILE[v] % slot
        tris = sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons)
        if do_bake:
            m = final_mat(stem, bake(objs, mats, size, stem))
        for o in objs:
            if do_bake:
                o.data.materials.clear()
                o.data.materials.append(m)
                for p in o.data.polygons:
                    p.material_index = 0
        if not do_bake:
            for m, name in zip(mats, MATS):
                nt = m.node_tree
                nt.nodes.clear()
                o_ = nt.nodes.new("ShaderNodeOutputMaterial")
                b = nt.nodes.new("ShaderNodeBsdfPrincipled")
                c = {"paint": PALETTE[v][0], "paint2": PALETTE[v][3], "ochre": PALETTE[v][4]}.get(name) or (FIXED_GREY if v in GREY else FIXED)[name][0]
                b.inputs["Base Color"].default_value = lin(c)
                nt.links.new(b.outputs[0], o_.inputs[0])
        if slot.startswith(("arm", "leg")):
            for o in objs:
                if o.name.startswith("Pelvis"):
                    continue  # drawn at full size
                for vert in o.data.vertices:
                    vert.co /= LIMB_DRAWN_AT
        for name, (at, half) in rooms:
            e = bpy.data.objects.new("FitRoom_" + name, None)
            e.empty_display_type = "CUBE"
            e.location = (at[0], -at[2], at[1])
            e.scale = (half[0], half[2], half[1])
            bpy.context.collection.objects.link(e)
            e.parent = bpy.data.objects[name]
        slots = [slot] if slot != "leg_left" else ["leg_left", "leg_right"]
        for s in slots:
            d = os.path.join(out_dir, s)
            os.makedirs(d, exist_ok=True)
            path = os.path.join(d, FILE[v] % s + ".glb")
            bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True,
                                      export_image_format="JPEG" if do_bake else "AUTO", export_jpeg_quality=90,
                                      export_tangents=False, export_animations=False)
            print(f"BUILT {path} tris={tris} kb={os.path.getsize(path) // 1024}")


if __name__ == "__main__":
    a = sys.argv[1:]
    out = os.path.abspath(a[a.index("--out") + 1] if "--out" in a else PARTS_DIR)
    for v in VARIANTS:
        if v in a or not set(VARIANTS) & set(a):
            build(v, "--nobake" not in a, out)
