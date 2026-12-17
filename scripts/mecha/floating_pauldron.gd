extends Node3D
class_name FloatingPauldron
## Holds a shoulder pod close to level while the arm under it moves. A pod bolted to the upper arm
## tips up with the A-pose and stands on end when the arm aims, which hides the shoulder line.
## The pod turns about the shoulder joint and takes only ARM_SHARE of the arm's turn from the torso.

const ARM_SHARE := 0.2
const BODY_PATH := NodePath("Body")

var _body: Node3D = null


func setup(mecha: Node3D) -> void:
	_body = mecha.get_node_or_null(BODY_PATH) as Node3D
	# The hangar and training room freeze the mech; the pod must still be level there.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After the pose, which is written in the physics step.
	process_priority = 100


func _process(_delta: float) -> void:
	level()


func level() -> void:
	if not is_instance_valid(_body) or not _body.is_inside_tree() or not is_inside_tree():
		return
	var arm := (get_parent() as Node3D).global_transform.basis.get_rotation_quaternion()
	var torso := _body.global_transform.basis.get_rotation_quaternion()
	quaternion = arm.inverse() * torso.slerp(arm, ARM_SHARE)
