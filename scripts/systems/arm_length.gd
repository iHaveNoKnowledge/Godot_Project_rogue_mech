class_name ArmLength
extends RefCounted

## ---------------------------------------------------------------------------
## ARM LENGTH (ADR 0008, "Longer arms", 2026-12-22) — the elbow hangs 1.05 m below the shoulder (was 0.798) and the
## wrist 0.15 m further below the elbow than before, so a mech can cup its crotch between its legs.
##
## The procedural arms are drawn at the first lengths; lengthen() stretches them the way tools/frames/arm_length.py
## stretches the frame models and the armour: joints keep their shape, the member between them gets longer.
## Limb container units (metres / MechaScaleSystem.LIMB_WORLD_SCALE).
## ---------------------------------------------------------------------------

const UPPER_ADD := (1.05 - 0.798) / MechaScaleSystem.LIMB_WORLD_SCALE
const LOWER_ADD := 0.15 / MechaScaleSystem.LIMB_WORLD_SCALE
## Heights between top (x) and bottom (y) stretch; those below move down whole.
const UPPER := Vector2(-0.10, -0.30)
const LOWER := Vector2(-0.08, -0.38)
## Arms are drawn this much slimmer than first (ADR 0009, with the narrower shoulders).
const ARM_WIDTH := 0.86
## Pieces lower than this move whole.
const SMALL := 0.05


static func stretch(y: float, band: Vector2, add: float) -> float:
	if y >= band.x:
		return y
	if y <= band.y:
		return y - add
	return band.x + (y - band.x) * (band.x - band.y + add) / (band.x - band.y)


## Lengthens a freshly built procedural arm: the upper arm's container and the forearm's.
static func lengthen(upper: Node3D, lower: Node3D) -> void:
	_lengthen(upper, UPPER, UPPER_ADD)
	_lengthen(lower, LOWER, LOWER_ADD)


static func _lengthen(container: Node3D, band: Vector2, add: float) -> void:
	if container == null:
		return
	for child in container.get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or mi.is_queued_for_deletion():
			continue
		mi.transform = Transform3D(Basis.from_scale(Vector3(ARM_WIDTH, 1.0, ARM_WIDTH)), Vector3.ZERO) * mi.transform
		var box := mi.transform * mi.mesh.get_aabb()
		var mid := box.get_center().y
		if mid >= band.x or box.size.y < SMALL:
			mi.position.y += stretch(mid, band, add) - mid
			continue
		var low := stretch(box.position.y, band, add)
		var high := stretch(box.end.y, band, add)
		var k := (high - low) / box.size.y
		mi.transform = Transform3D(Basis.from_scale(Vector3(1.0, k, 1.0)), Vector3(0.0, low - box.position.y * k, 0.0)) * mi.transform
