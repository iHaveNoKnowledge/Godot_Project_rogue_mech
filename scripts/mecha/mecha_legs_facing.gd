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
# A pure strafe (A or D) is exactly 90 deg off the aim, the forward/reverse boundary. Without a
# dead band, a one-degree wobble flips the target between +90 and -90 every frame, so the legs
# whirl and the gait switches between the run clip and the procedural reverse each frame.
# Reverse is decided by the forward component of travel (cos of the angle off aim), not by an
# angle band, so a pure strafe (cos ~ 0) is always forward and a held A or D after A+S / D+S
# clears reverse. Enter past ~98.6 deg, leave back inside ~92.9 deg.
const REVERSE_ENTER: float = -0.15
const REVERSE_LEAVE: float = -0.05

var leg_yaw: float = 0.0
var is_reverse: bool = false


## Travel yaw of a horizontal velocity, in the controller's convention
## (forward is -Z, so yaw 0 faces -Z).
static func travel_yaw(h_velocity: Vector3) -> float:
	return MechFacing.yaw_toward(h_velocity)


## Splits travel relative to aim into the legs' target yaw and a reverse flag.
## Result yaw is always within [-PI/2, PI/2].
static func split(aim_yaw: float, travel: float) -> Dictionary:
	var rel := wrapf(travel - aim_yaw, -PI, PI)
	if absf(rel) <= PI * 0.5:
		return {"yaw": rel, "reverse": false}
	return {"yaw": rel - signf(rel) * PI, "reverse": true}


## Same split, but the reverse flag only changes once travel is clearly past the 90 deg
## boundary (see REVERSE_ENTER / REVERSE_LEAVE). Inside the band the previous mode is kept and the yaw is
## clamped to the front half, so legs never point more than 90 deg from the aim.
static func split_stable(aim_yaw: float, travel: float, was_reverse: bool) -> Dictionary:
	var rel := wrapf(travel - aim_yaw, -PI, PI)
	var fwd := cos(rel)
	var reverse := fwd < REVERSE_ENTER if not was_reverse else fwd <= REVERSE_LEAVE
	var yaw := rel - signf(rel) * PI if reverse else rel
	return {"yaw": clampf(yaw, -PI * 0.5, PI * 0.5), "reverse": reverse}


## Advances the smoothed leg yaw one physics step and returns it.
func step(delta: float, aim_yaw: float, h_velocity: Vector3) -> float:
	var target := 0.0
	var rate := RECENTRE_RATE
	if h_velocity.length() > MIN_SPEED:
		var parts := split_stable(aim_yaw, travel_yaw(h_velocity), is_reverse)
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
