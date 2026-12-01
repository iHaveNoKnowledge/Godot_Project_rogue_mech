class_name MechaLegsFacing
extends RefCounted
## LEGS FACING — lower-body yaw relative to the aimed upper body.
##
## The root (torso, arms, weapons) faces the aim direction. The legs turn to
## the travel direction, but never more than 90 deg away from the aim, so the
## lower body never needs a full turn. Travel that would need more than 90 deg
## is backward locomotion: the legs stay in the front half and `is_reverse`
## is true, which routes locomotion to the procedural gait.
##
## Pure math plus smoothing. It owns no nodes; MechaAnimation applies
## `leg_yaw` to the hip joints.

const MIN_SPEED: float = 0.8        # same threshold MechaAnimation uses for "moving"
const TURN_RATE: float = 12.0       # smoothing weight per second while travelling
const RECENTRE_RATE: float = 6.0    # smoothing weight per second back to aim when still

var leg_yaw: float = 0.0
var is_reverse: bool = false


## Travel yaw of a horizontal velocity, in the controller's convention
## (forward is -Z, so yaw 0 faces -Z).
static func travel_yaw(h_velocity: Vector3) -> float:
	return atan2(-h_velocity.x, -h_velocity.z)


## Splits travel relative to aim into the legs' target yaw and a reverse flag.
## Result yaw is always within [-PI/2, PI/2].
static func split(aim_yaw: float, travel: float) -> Dictionary:
	var rel := wrapf(travel - aim_yaw, -PI, PI)
	if absf(rel) <= PI * 0.5:
		return {"yaw": rel, "reverse": false}
	return {"yaw": rel - signf(rel) * PI, "reverse": true}


## Advances the smoothed leg yaw one physics step and returns it.
func step(delta: float, aim_yaw: float, h_velocity: Vector3) -> float:
	var target := 0.0
	var rate := RECENTRE_RATE
	if h_velocity.length() > MIN_SPEED:
		var parts := split(aim_yaw, travel_yaw(h_velocity))
		target = float(parts["yaw"])
		is_reverse = bool(parts["reverse"])
		rate = TURN_RATE
	else:
		is_reverse = false
	leg_yaw = lerp_angle(leg_yaw, target, clampf(rate * delta, 0.0, 1.0))
	return leg_yaw


func reset() -> void:
	leg_yaw = 0.0
	is_reverse = false
