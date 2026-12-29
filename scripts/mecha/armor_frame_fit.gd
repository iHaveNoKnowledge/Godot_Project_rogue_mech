extends RefCounted
## Opt-in fit of an armour sleeve to the inner-frame segment it covers.
##
## Armour scenes opt in by shipping a marker node named FIT_CAVITY_NODE (in Blender: a cube
## empty sized to the designed inner volume). The marker's transform maps the unit cube
## [-1, 1]^3 onto that cavity. The cavity is matched to the frame segment's bounds plus
## CLEARANCE, one scale factor per axis, scaling about the joint pivot (the container origin)
## so shoulders, elbows, hips and knees stay aligned.
##
## On an axis where the cavity is centred on the joint pivot (width and depth of a limb), the armour is symmetric
## about the pivot, so it is fitted to the frame's furthest reach from the pivot on that axis: a frame offset to one
## side is still enclosed. Elsewhere (a cavity hanging below the joint) the sizes are matched.
##
## Factors are clamped to [MIN_SCALE, MAX_SCALE]: a frame far from the armour's design size
## needs a different armour class, not a stretched one. The range lets armour hug frames from thin to thick. Armour without the marker is never
## touched. fit_container always starts from the authored (pre-fit) transforms, so a fit can be
## redone against another frame (pivot frame <-> skinned frame) without compounding.
##
## ROOM (FIT_ROOM_NODE, owner 2026-12-28: "in armour they must be equal", on any frame): armour that ships this marker instead
## sets its own size. It is drawn 1:1 on every frame it has room for, and grows only on the axes where a frame needs more, just
## enough to hold it. The marker is the room inside the shell's straight part; the frame is measured on its real surface
## between the marker's lower and upper end (frame_box), so a ball joint above the shell does not swell it.
##
## Callers: PartMeshManager (pivot frame, when a slot is built) and AttackRigDisplay (skinned
## Standard Frame segment, and back to the pivot frame when leaving skinned mode).

const FIT_CAVITY_NODE: String = "FitCavity"
const FIT_ROOM_NODE: String = "FitRoom"
## A container child with this meta set to true is never scaled (a floating pauldron lives in the upper-arm
## container but follows the shoulder, not the arm frame).
const EXEMPT_META: String = "armor_fit_exempt"
## Gap kept between the frame surface and the armour cavity on each side (metres).
const CLEARANCE: float = 0.03
const MIN_SCALE: float = 0.6
const MAX_SCALE: float = 1.8
const _MIN_SIZE: float = 0.0001
## Pre-fit transform of each armour child, stored the first time the container is fitted.
const _AUTHORED_META: String = "_fit_authored"


## The cavity marker under `container`: a node named FIT_CAVITY_NODE, or starting with it (a GLB with several
## segments names them FitCavity_ForearmShell, FitCavity_ShinShell...). Null when the armour has none.
static func find_cavity(container: Node) -> Node3D:
	if container == null:
		return null
	var exact := container.find_child(FIT_CAVITY_NODE, true, false) as Node3D
	return exact if exact != null else container.find_child(FIT_CAVITY_NODE + "*", true, false) as Node3D


## The room marker of the segment under `container`, or null. A limb's armour also carries covers for the joint above it (the pauldron,
## the pelvis) until PartMeshManager hangs them elsewhere; those markers are only found with `covers`.
static func find_room(container: Node, covers: bool = false) -> Node3D:
	if container == null:
		return null
	for n in container.find_children(FIT_ROOM_NODE + "*", "Node3D", true, false):
		if covers or not (String(n.name).contains("pauldron") or String(n.name).contains("Pelvis")):
			return n as Node3D
	return null


## What a frame segment needs of the armour in `container`, in the container's space: its bounds, or, for armour with a room, its
## surface between the room's lower and upper end.
static func frame_box(container: Node3D, frame_root: Node3D) -> AABB:
	var room := find_room(container)
	if find_cavity(container) != null or room == null:
		return subtree_local_aabb(frame_root, container)
	var box := cavity_local_aabb(room, container)
	return surface_between(frame_root, container, box.position.y, box.end.y)


## Per-axis scale (about the origin), never under 1, that makes `room` hold `frame`. Each side is held on its own, so a room that
## is deeper behind than in front is used as it is. Axes where the room has no size keep scale 1, and so does the length (Y).
static func compute_grow_transform(room: AABB, frame: AABB, max_scale: float = MAX_SCALE) -> Transform3D:
	var s := Vector3.ONE
	for axis in [0, 2]:
		if room.size[axis] <= 0.001 or frame.size[axis] <= _MIN_SIZE:
			continue
		if room.end[axis] > 0.0:
			s[axis] = maxf(s[axis], frame.end[axis] / room.end[axis])
		if room.position[axis] < 0.0:
			s[axis] = maxf(s[axis], frame.position[axis] / room.position[axis])
		s[axis] = minf(s[axis], max_scale)
	return Transform3D(Basis.from_scale(s), Vector3.ZERO)


static var _surface_cache := {}


## Bounds of the mesh surfaces under `root` between two heights of `space`. Empty when nothing is there. Reads the triangles, so
## each mesh is measured once per placement and remembered (every mech of a mass-produced type wears the same).
static func surface_between(root: Node3D, space: Node3D, low: float, high: float) -> AABB:
	var out := AABB()
	var any := false
	var to_space := space.global_transform.affine_inverse()
	var nodes: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		nodes.append(root)
	for mi: MeshInstance3D in nodes:
		if mi.mesh == null or mi.is_queued_for_deletion():
			continue
		var t := to_space * mi.global_transform
		var key := "%d %.3v %.3v %.3v %.3v %.3f %.3f" % [mi.mesh.get_instance_id(), t.basis.x, t.basis.y, t.basis.z, t.origin, low, high]
		if not _surface_cache.has(key):
			if _surface_cache.size() > 2048:
				_surface_cache.clear()
			_surface_cache[key] = _mesh_between(mi.mesh, t, low, high)
		var b: Variant = _surface_cache[key]
		if b != null:
			out = out.merge(b) if any else b
			any = true
	return out


static func _mesh_between(mesh: Mesh, t: Transform3D, low: float, high: float) -> Variant:
	var whole := xform_aabb(mesh.get_aabb(), t)
	if whole.position.y > high or whole.end.y < low:
		return null
	var out := AABB()
	var any := false
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		for e in 3:
			var a := t * faces[i + e]
			var b := t * faces[i + (e + 1) % 3]
			if (a.y < low and b.y < low) or (a.y > high and b.y > high):
				continue
			var d := b.y - a.y
			for y: float in [clampf(a.y, low, high), clampf(b.y, low, high)]:
				var p := a if absf(d) < 0.00001 else a.lerp(b, (y - a.y) / d)
				out = out.expand(p) if any else AABB(p, Vector3.ZERO)
				any = true
	return out if any else null


## Per-axis scale (about the origin) that makes `cavity` hold `frame` with `clearance` on
## every side. Both boxes are in the same space, whose origin is the joint pivot.
## Axes where either box has no size keep scale 1.
static func compute_fit_transform(cavity: AABB, frame: AABB, clearance: float = CLEARANCE,
		min_scale: float = MIN_SCALE, max_scale: float = MAX_SCALE) -> Transform3D:
	var s := Vector3.ONE
	for axis in 3:
		var cavity_size: float = cavity.size[axis]
		var frame_size: float = frame.size[axis]
		if cavity_size > _MIN_SIZE and frame_size > _MIN_SIZE:
			if absf(cavity.get_center()[axis]) < 0.001:  # centred on the pivot: fit the furthest reach
				var frame_half := maxf(-frame.position[axis], frame.end[axis])
				s[axis] = clampf((frame_half + clearance) / (cavity_size * 0.5), min_scale, max_scale)
			else:
				s[axis] = clampf((frame_size + 2.0 * clearance) / cavity_size, min_scale, max_scale)
	return Transform3D(Basis.from_scale(s), Vector3.ZERO)


## The marker's cavity box expressed in `space`'s local coordinates.
static func cavity_local_aabb(marker: Node3D, space: Node3D) -> AABB:
	var to_space: Transform3D = space.global_transform.affine_inverse() * marker.global_transform
	return xform_aabb(AABB(-Vector3.ONE, Vector3.ONE * 2.0), to_space)


## Fits the armour under `container` to a frame box given in the container's local space.
## Returns false (and changes nothing) when the armour has neither marker or the frame box
## is empty. Children are reset to their authored transforms before the new fit is applied.
static func fit_container(container: Node3D, frame_local: AABB) -> bool:
	if container == null or frame_local.size == Vector3.ZERO:
		return false
	var marker := find_cavity(container)
	var room := find_room(container) if marker == null else null
	if marker == null and room == null:
		return false
	for child in container.get_children():
		if child is Node3D and not child.get_meta(EXEMPT_META, false):
			var n := child as Node3D
			if n.has_meta(_AUTHORED_META):
				n.transform = n.get_meta(_AUTHORED_META)
			else:
				n.set_meta(_AUTHORED_META, n.transform)
	var fit := compute_fit_transform(cavity_local_aabb(marker, container), frame_local) if marker != null \
			else compute_grow_transform(cavity_local_aabb(room, container), frame_local)
	for child in container.get_children():
		if child is Node3D and not child.get_meta(EXEMPT_META, false):
			var n := child as Node3D
			n.transform = fit * n.transform
	return true


## Union of the mesh bounds under `root`, expressed in `space`'s local coordinates.
## Empty AABB when there are no meshes. Uses global transforms, so both must be in the tree.
static func subtree_local_aabb(root: Node, space: Node3D) -> AABB:
	var to_space: Transform3D = space.global_transform.affine_inverse()
	var box := AABB()
	var any := false
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			var b := xform_aabb(mi.get_aabb(), to_space * mi.global_transform)
			box = b if not any else box.merge(b)
			any = true
		for c in cur.get_children():
			stack.append(c)
	return box


## Applies `t` to `aabb` corner-wise (exact under rotation).
static func xform_aabb(aabb: AABB, t: Transform3D) -> AABB:
	var out := AABB()
	for i in 8:
		var corner := Vector3(
			aabb.position.x + (aabb.size.x if (i & 1) else 0.0),
			aabb.position.y + (aabb.size.y if (i & 2) else 0.0),
			aabb.position.z + (aabb.size.z if (i & 4) else 0.0))
		var p: Vector3 = t * corner
		out = AABB(p, Vector3.ZERO) if i == 0 else out.expand(p)
	return out
