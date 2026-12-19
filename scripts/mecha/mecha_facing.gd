class_name MechFacing
extends RefCounted
## MECH FACING — the single definition of the mech yaw convention and of
## turning a body toward a target yaw.
##
## Convention: forward is -Z, so a direction maps to yaw via atan2(-x, -z).
## AI states and enemy/ally dummies call these helpers instead of repeating the
## formula or writing rotation.y themselves. Turn rates stay at the call site
## because each behaviour tunes its own speed; only the math lives here.

## Yaw that faces `dir` (only x and z are used).
static func yaw_toward(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


## Turns `node` toward `target_yaw` by one lerp step of `weight`.
## `weight` is the caller's own rate (per-second rates pre-multiplied by delta).
static func turn_toward(node: Node3D, target_yaw: float, weight: float) -> void:
	node.rotation.y = lerp_angle(node.rotation.y, target_yaw, weight)
