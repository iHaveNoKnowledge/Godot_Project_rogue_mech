extends RefCounted
## Opt-in fit of an armour sleeve to the inner-frame segment it covers.
##
## Armour scenes opt in by shipping a marker node named FIT_CAVITY_NODE (in Blender: a cube
## empty sized to the designed inner volume). The marker's transform maps the unit cube
## [-1, 1]^3 onto that cavity. At equip time PartMeshManager matches the cavity to the frame
## segment's bounds plus CLEARANCE, one scale factor per axis, scaling about the joint pivot
## (the container origin) so shoulders, elbows, hips and knees stay aligned.
##
## Factors are clamped to [MIN_SCALE, MAX_SCALE]: a frame far from the armour's design size
## needs a different armour class, not a stretched one. Armour without the marker is never
## touched. Pure helpers only: no state, no scene mutation.

const FIT_CAVITY_NODE: String = "FitCavity"
## Gap kept between the frame surface and the armour cavity on each side (metres).
const CLEARANCE: float = 0.03
const MIN_SCALE: float = 0.85
const MAX_SCALE: float = 1.25
const _MIN_SIZE: float = 0.0001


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
			s[axis] = clampf((frame_size + 2.0 * clearance) / cavity_size, min_scale, max_scale)
	return Transform3D(Basis.from_scale(s), Vector3.ZERO)


## The marker's cavity box expressed in `space`'s local coordinates.
static func cavity_local_aabb(marker: Node3D, space: Node3D) -> AABB:
	var to_space: Transform3D = space.global_transform.affine_inverse() * marker.global_transform
	var box := AABB()
	for i in 8:
		var corner := Vector3(
			1.0 if (i & 1) else -1.0,
			1.0 if (i & 2) else -1.0,
			1.0 if (i & 4) else -1.0)
		var p: Vector3 = to_space * corner
		box = AABB(p, Vector3.ZERO) if i == 0 else box.expand(p)
	return box
