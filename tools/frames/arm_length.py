"""The arm lengths of 2026-12-22 (ADR 0009): the elbow drops from 0.798 to 1.05 m below the shoulder
and the wrist by a further 0.15 m below the elbow, so a mech can cup its crotch between its legs.

Every arm part was drawn at the old lengths. stretch() is the one map from old to new heights, shared by the frame
models, the armour and (as scripts/systems/arm_length.gd) the procedural arms: a segment's joint ends keep their
shape and only the member between them gets longer. Plain Python, limb container units (metres / 2.1)."""

LIMB_WORLD_SCALE = 2.1
OLD_ELBOW_M, ELBOW_M = 0.798, 1.05
OLD_WRIST_C = 0.465
UPPER_ADD = (ELBOW_M - OLD_ELBOW_M) / LIMB_WORLD_SCALE
LOWER_ADD = 0.15 / LIMB_WORLD_SCALE
ARM_WIDTH = 0.86  # arms are this much slimmer than first drawn (ADR 0009, with the narrower shoulders)
WRIST_DROP_C = OLD_WRIST_C + LOWER_ADD
# (top, bottom, added length): heights between top and bottom stretch, those below move down whole.
UPPER = (-0.10, -0.30, UPPER_ADD)
LOWER = (-0.08, -0.38, LOWER_ADD)


def stretch(y: float, band) -> float:
    """The new height of old height `y` on a segment (`band`: UPPER or LOWER)."""
    top, bottom, add = band
    if y >= top:
        return y
    if y <= bottom:
        return y - add
    return top + (y - top) * (top - bottom + add) / (top - bottom)


def stretch_part(ys, band, small: float):
    """New heights for one connected part: a part above the band or lower than `small` (a bolt, a pin) moves whole,
    a longer one stretches."""
    lo, hi = min(ys), max(ys)
    mid = (lo + hi) / 2.0
    if mid >= band[0] or hi - lo < small:
        d = stretch(mid, band) - mid
        return [y + d for y in ys]
    return [stretch(y, band) for y in ys]


def lengthen_recipe(items):
    """A frame recipe's arm members and features (Blender axes: z is the height), drawn at the old lengths, at the new
    ones. Joint drums sit above the bands and keep their place; rails, struts and pistons reach further."""
    out = []
    for item in items:
        kind, e = item if isinstance(item, tuple) else (None, item)
        band = LOWER if e["piece"] == "arm_forearm" else UPPER
        e = dict(e)
        w = ARM_WIDTH
        for key in ("path", "pts"):
            if key in e:
                e[key] = [(x * w, y * w, stretch(z, band)) for x, y, z in e[key]]
        for key in ("a", "b"):
            if key in e:
                x, y, z = e[key]
                e[key] = (x * w, y * w, stretch(z, band))
        for key in ("r", "r_outer", "r_inner", "thickness"):
            if key in e:
                e[key] *= w
        if "stations" in e:
            e["stations"] = [(t, a * w, b * w) for t, a, b in e["stations"]]
        out.append((kind, e) if kind else e)
    return out


def lengthen_object(obj, metres_per_unit: float, small_m: float = 0.08) -> None:
    """Lengthens a Blender mesh object of arm armour (UpperArmShell or ForearmShell; others are left alone)."""
    band = {"UpperArmShell": UPPER, "ForearmShell": LOWER}.get(obj.name)
    if band is None:
        return
    me = obj.data
    root = list(range(len(me.vertices)))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i

    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            root[a] = b
    parts = {}
    for i in range(len(root)):
        parts.setdefault(find(i), []).append(i)
    k = metres_per_unit / LIMB_WORLD_SCALE
    for part in parts.values():
        ys = stretch_part([me.vertices[i].co.z * k for i in part], band, small_m / LIMB_WORLD_SCALE)
        for i, y in zip(part, ys):
            me.vertices[i].co.z = y / k
