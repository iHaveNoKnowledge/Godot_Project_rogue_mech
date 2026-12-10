class_name MechCollisionFit
extends RefCounted

## ---------------------------------------------------------------------------
## MECH COLLISION FIT — sizes a mech's capsule from what is assembled on it.
##
## Height is the visible mesh height in mech-local units. Radius is the torso
## half-width: the widest visible part in the torso band that stays within
## TORSO_MAX_HALF of the centre line. Pauldrons and arm assemblies sit outside
## that band, so they do not widen the capsule. The pilot is excluded.
##
## Call apply() after a loadout is built. Rest pivots are not touched, so it is
## safe in the tree. The variant capsule (FrameVariantResolver.apply_collision)
## is only the fallback when nothing is measurable.
## ---------------------------------------------------------------------------

const CAPSULE_NODE := "CollisionShape3D"
const TORSO_BAND_LO := 0.50   # fraction of total height, hip line
const TORSO_BAND_HI := 0.85   # fraction of total height, shoulder base
const TORSO_MAX_HALF := 1.0   # metres either side of the centre line
const EXCLUDED_NAME_PARTS := ["Weapon", "Visor", "CockpitPilot"]


## Returns {"height": float, "radius": float} in mech-local units, or {} when the
## mech has no visible mesh parts.
static func measure(mech: Node3D) -> Dictionary:
	if mech == null:
		return {}
	var inv := mech.global_transform.affine_inverse()
	var boxes: Array = []
	var stack: Array = [mech]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.push_back(c)
		if not (n is MeshInstance3D) or n.mesh == null or not n.is_visible_in_tree():
			continue
		if _excluded(n, mech):
			continue
		var mi := n as MeshInstance3D
		boxes.append(inv * (mi.global_transform * mi.get_aabb()))
	if boxes.is_empty():
		return {}
	var lo := INF
	var hi := -INF
	for b in boxes:
		lo = minf(lo, b.position.y)
		hi = maxf(hi, b.end.y)
	var height := hi - lo
	if height <= 0.0:
		return {}
	var band_lo := lo + height * TORSO_BAND_LO
	var band_hi := lo + height * TORSO_BAND_HI
	var half := 0.0
	for b in boxes:
		var mid_y: float = b.position.y + b.size.y * 0.5
		if mid_y < band_lo or mid_y > band_hi:
			continue
		if b.position.x < -TORSO_MAX_HALF or b.end.x > TORSO_MAX_HALF:
			continue
		half = maxf(half, maxf(absf(b.position.x), absf(b.end.x)))
	return {"height": height, "radius": half}


## Sizes mech's CollisionShape3D from its assembled meshes. Returns true when applied.
static func apply(mech: Node3D) -> bool:
	if mech == null:
		return false
	var col := mech.get_node_or_null(CAPSULE_NODE) as CollisionShape3D
	if col == null or not (col.shape is CapsuleShape3D):
		return false
	var m := measure(mech)
	if m.is_empty() or float(m["radius"]) <= 0.0:
		return false
	var cap := (col.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
	cap.height = float(m["height"])
	cap.radius = float(m["radius"])
	col.shape = cap
	col.position.y = cap.height * 0.5
	return true


static func _excluded(n: Node, root: Node) -> bool:
	var p: Node = n
	while p != null and p != root:
		var nm := String(p.name)
		for part in EXCLUDED_NAME_PARTS:
			if nm.contains(part):
				return true
		p = p.get_parent()
	return false
