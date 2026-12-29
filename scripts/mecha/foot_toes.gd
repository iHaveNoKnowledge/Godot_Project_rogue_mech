class_name FootToes
extends RefCounted
## The toe joint of a mech's foot: one hinge across the ball of the foot, the same on every mech.
##
## A model part under the ankle whose name holds "toe" (the frame's leg_toe_L/R, an armour set's ToeShell) hangs from
## this hinge instead of the ankle (mount(), called where PartMeshManager attaches a foot). Each frame MechaAnimation
## asks for a bend: while the ball is on the ground the toes stay flat on it as the heel comes up, so the foot rolls off
## its ball. A foot in one stiff piece turned about its claw tips instead, which drove them into the floor and pushed
## the pelvis up a second time in every step of the run.
## Armour whose foot is one piece (no toe part) keeps the frame's toes straight inside it.

## The hinge, metres from the ankle: the Standard frame's toe drum. Every frame shares it, like the other limb joints.
const HINGE := Vector3(0.0, -0.31, -0.31)
## The sole under the hinge (metres from the ankle).
const BALL := Vector3(0.0, -0.4625, -0.31)
const BEND_MAX := deg_to_rad(62.0)    # toes up against the foot: the heel is off the ground
const RELAXED := deg_to_rad(-10.0)    # toes hang a little: in the air, and reaching for the ground
const TOE_LENGTH := 1.1      # metres from the hinge to the tips (the longest set's)
const BEND_SPEED := 20.0     # rad/s, rolling off the ball in the run
const SETTLE_SPEED := 5.0    # rad/s, standing: the legs are solved onto the toes, and quick toes made them twitch
const HINGE_NODE := "ToeHinge"
const JOINT_NODE := "ToeJoint"


## Hangs every toe part that lies directly in a foot container (FrameMesh or ArmorMesh under the ankle) on the hinge.
static func mount(container: Node3D) -> void:
	if container == null:
		return
	var at := HINGE / maxf(container.scale.y, 0.0001)
	for child in container.get_children():
		if not (child is Node3D) or child.name == HINGE_NODE or not String(child.name).to_lower().contains("toe"):
			continue
		var joint := container.get_node_or_null(HINGE_NODE + "/" + JOINT_NODE) as Node3D
		if joint == null:
			var hinge := Node3D.new()
			hinge.name = HINGE_NODE
			hinge.position = at
			container.add_child(hinge)
			joint = Node3D.new()
			joint.name = JOINT_NODE
			hinge.add_child(joint)
		container.remove_child(child)
		child.owner = null
		(child as Node3D).position -= at
		joint.add_child(child)


## The toe joints under an ankle pivot: [armour's, frame's], without the missing ones.
static func joints(foot: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for box in ["ArmorMesh", "FrameMesh"]:
		var joint := foot.get_node_or_null("%s/%s/%s" % [box, HINGE_NODE, JOINT_NODE]) as Node3D
		if joint != null:
			out.append(joint)
	return out


## False when the foot wears armour in one piece: its toes cannot move.
static func can_bend(foot: Node3D) -> bool:
	var armor := foot.get_node_or_null("ArmorMesh") as Node3D
	if armor == null or not armor.is_visible_in_tree() or armor.has_node(HINGE_NODE):
		return true
	return armor.find_children("*", "MeshInstance3D", true, false).is_empty()


## The bend for a foot pitched `pitch` against the ground (rad, + toes up) with its ball `height` metres above it: the
## toes hang relaxed until their tips would go into the ground, and then lie on it. Ball down, they are flat; as the
## ball lifts off, the tips are the last to leave.
static func bend_for(pitch: float, height: float) -> float:
	var tips_down := asin(clampf(height / TOE_LENGTH, 0.0, 1.0))
	return clampf(maxf(RELAXED, -pitch - tips_down), RELAXED, BEND_MAX)


## Turns the toes of `foot` toward `bend` (rad, + up).
static func turn(foot: Node3D, bend: float, delta: float, speed: float = BEND_SPEED) -> void:
	if not can_bend(foot):
		bend = 0.0
	for joint in joints(foot):
		joint.rotation.x = move_toward(joint.rotation.x, bend, speed * delta)
