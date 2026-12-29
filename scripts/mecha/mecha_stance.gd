class_name MechaStance
extends RefCounted
## The mechs' standing poses, one table for every mech and every place that draws one (MechaAnimation in play,
## HangarGaragePanel in the showroom). Keys are MechaAnimation._apply_pose's; angles in degrees here, read in radians
## through pose(). Left and right mirror each other: a pose lists the right side only.
##
## COMBAT is the owner's reference picture (2026-12-28: "make the pose exactly like it, add nothing"). Its angles were
## measured, not drawn by eye: a jointed skeleton fitted to the picture's two views (front and rear) at once. The mech sits
## low on wide, bent legs with its feet turned out, stands upright from the waist, and holds its forearms ahead of it,
## turned out a little, with closed fists (FrameHandPose).

const COMBAT := {
	"thigh": Vector3(35.0, 23.5, 21.0),    # forward, turned out, spread
	"shin": Vector3(-38.0, 0.0, 0.0),
	"arm": Vector3(-13.5, 4.0, 28.0),
	"forearm": Vector3(61.5, 0.0, 0.0),
	"body_tilt": 0.0,
	"head_tilt": 0.0,
}


## `stance` for both sides as _apply_pose targets (radians).
static func pose(stance: Dictionary) -> Dictionary:
	var out := {"drop": 0.0, "leg_left_drop": 0.0, "leg_right_drop": 0.0}
	for key: String in stance:
		if stance[key] is Vector3:
			var v := (stance[key] as Vector3) * (PI / 180.0)
			# Turned out and spread point away from the middle: -Y and +Z on the right, the reverse on the left.
			out[key + "_right"] = v.x
			out[key + "_right_yaw"] = -v.y
			out[key + "_right_roll"] = v.z
			out[key + "_left"] = v.x
			out[key + "_left_yaw"] = v.y
			out[key + "_left_roll"] = -v.z
		else:
			out[key] = deg_to_rad(float(stance[key]))
	return out


## One joint of a stance as a node rotation (radians): `joint` as in the table, `side` "left" or "right".
static func rotation_of(stance: Dictionary, joint: String, side: String) -> Vector3:
	var v := (stance[joint] as Vector3) * (PI / 180.0)
	return Vector3(v.x, -v.y, v.z) if side == "right" else Vector3(v.x, v.y, -v.z)


## Turns every joint of a mech that nothing animates (the hangar's mannequin) into `stance`, feet flat.
static func apply(mecha: Node3D, stance: Dictionary) -> void:
	var tilt := deg_to_rad(float(stance["body_tilt"]))
	_turn(mecha, "Body", Vector3(tilt, 0.0, 0.0))
	_turn(mecha, "Head", Vector3(tilt + deg_to_rad(float(stance["head_tilt"])), 0.0, 0.0))
	for side: String in ["Left", "Right"]:
		var s := side.to_lower()
		_turn(mecha, "Arm" + side, rotation_of(stance, "arm", s))
		_turn(mecha, "Arm%s/Forearm%s" % [side, side], rotation_of(stance, "forearm", s))
		_turn(mecha, "Leg" + side, rotation_of(stance, "thigh", s))
		_turn(mecha, "Leg%s/Shin%s" % [side, side], rotation_of(stance, "shin", s))
		var level := MechaFootIK.level_ankle(Basis.from_euler(rotation_of(stance, "thigh", s)), Basis.from_euler(rotation_of(stance, "shin", s)))
		_turn(mecha, "Leg%s/Shin%s/Foot%s" % [side, side, side], Vector3(level.x, 0.0, level.y))


static func _turn(mecha: Node3D, path: String, angles: Vector3) -> void:
	var n := mecha.get_node_or_null(path) as Node3D
	if n != null:
		n.rotation = angles


## How far (mecha space) the soles of a posed mech hang above its own floor: what bending the legs lifted them.
static func soles_above_floor(mecha: Node3D) -> float:
	var low := INF
	for side: String in ["Left", "Right"]:
		var leg := mecha.get_node_or_null("Leg" + side) as Node3D
		var shin := mecha.get_node_or_null("Leg%s/Shin%s" % [side, side]) as Node3D
		var foot := mecha.get_node_or_null("Leg%s/Shin%s/Foot%s" % [side, side, side]) as Node3D
		if leg == null or shin == null or foot == null:
			return 0.0
		var ankle := (leg.transform * shin.transform * foot.transform).origin.y
		var straight := leg.position.y + shin.position.y + foot.position.y
		low = minf(low, ankle - straight)
	return low
