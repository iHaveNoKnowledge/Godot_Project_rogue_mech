class_name LegTwoBoneIK
extends RefCounted

## Two-bone leg solver in the leg's sagittal plane (thigh, then shin). Coordinates are measured from the
## hip: u = forward, v = down. A bone angle is measured from straight down, tilted toward forward, which
## is the pivot's rotation.x (positive tilts the leg toward -Z, the mech's forward; the kneel uses +85 for
## the thigh and -95 for the shin). The knee bends with the shin's angle relative to the thigh, negative.
## Pure math: no nodes, so it can be tested without a mech.


## Thigh angle and shin angle relative to the thigh that put the ankle at (target_u, target_v) from the hip.
## Out-of-reach targets clamp to a straight (or fully folded) leg along the hip-to-target line.
static func solve(target_u: float, target_v: float, l1: float, l2: float) -> Vector2:
	var d := sqrt(target_u * target_u + target_v * target_v)
	var lo := absf(l1 - l2) + 0.0001
	var hi := l1 + l2 - 0.0001
	d = clampf(d, lo, hi)
	var phi := atan2(target_u, target_v)
	var alpha := acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
	var beta := acos(clampf((l2 * l2 + d * d - l1 * l1) / (2.0 * l2 * d), -1.0, 1.0))
	var thigh := phi + alpha
	var shin_abs := phi - beta
	return Vector2(thigh, shin_abs - thigh)


## Where the ankle is (u, v from the hip) for a thigh angle and a shin angle relative to it.
static func ankle(thigh: float, shin_rel: float, l1: float, l2: float) -> Vector2:
	var knee := Vector2(sin(thigh), cos(thigh)) * l1
	var s := thigh + shin_rel
	return knee + Vector2(sin(s), cos(s)) * l2


## The angles that keep the foot where it stands when the hip rises (positive `hip_rise`, the mech's
## +Y). The foot's rest position is `foot_u`, `foot_v` below the rest hip; with the hip raised, the foot
## is that much further down from the hip, so the leg bends to hold it.
static func planted_for_hip_rise(foot_u: float, foot_v: float, hip_rise: float, l1: float, l2: float) -> Vector2:
	return solve(foot_u, foot_v - hip_rise, l1, l2)
