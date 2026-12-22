class_name ShoulderBridgeRig
extends Node3D

## ---------------------------------------------------------------------------
## SHOULDER BRIDGE RIG — the Standard frame's shoulder bridges as bones from the body to the upper arms.
##
## Each bridge (shoulder_bridge_L / _R, split by tools/frames/standard_fixups.split_bridge) is hinged at the
## cockpit wall at shoulder height, on the shoulder axis. Every frame it is aimed at its arm's shoulder joint and
## stretched to it, so it stays joined to the arm when the shoulders slide out for wide armour (ShoulderSpan), and it
## rolls with part of the arm's swing, so it works with the arm when the mech runs.
## ---------------------------------------------------------------------------

const NODE_NAME := "ShoulderBridgeRig"
const BRIDGE_PREFIX := "shoulder_bridge_"
## Share of the upper arm's forward/back swing the bridge rolls with.
const ROLL_SHARE := 0.35
## Root to joint at the Standard default span, in the bridge's parent's units: the length the mesh was made for.
const REST_SPAN_M := 2.014
const BODY_UNIT := 1.68

var _bridges: Array = []  # [{node, arm, side, root}]


## Adds the rig to `mecha` when its body frame has hinged bridges; removes a stale one otherwise. Returns it or null.
static func attach(mecha: Node3D) -> ShoulderBridgeRig:
	var body := mecha.get_node_or_null("Body") as Node3D
	if body == null:
		return null
	var old := body.get_node_or_null(NODE_NAME)
	if old != null:
		body.remove_child(old)
		old.queue_free()
	var frame := body.get_node_or_null("FrameMesh")
	if frame == null:
		return null
	var rig := ShoulderBridgeRig.new()
	rig.name = NODE_NAME
	for side in [-1.0, 1.0]:
		var bridge := frame.find_child(BRIDGE_PREFIX + ("L" if side < 0.0 else "R"), true, false) as Node3D
		var arm := mecha.get_node_or_null("ArmLeft" if side < 0.0 else "ArmRight") as Node3D
		if bridge != null and arm != null:
			# Only the hinge point is kept: update() never moves it, and a stale rig may have turned the bridge.
			var reach := 0.0  # how far the mesh runs out from its hinge, in its own units
			var mi := bridge as MeshInstance3D
			if mi != null and mi.mesh != null:
				var box := mi.mesh.get_aabb()
				reach = maxf(absf(box.position.x), absf(box.end.x))
			rig._bridges.append({"node": bridge, "arm": arm, "side": side, "root": Transform3D(Basis(), bridge.position), "reach": reach})
	if rig._bridges.is_empty():
		rig.free()
		return null
	body.add_child(rig)
	rig.update()
	return rig


func _process(_delta: float) -> void:
	update()


## Aims, stretches and rolls each bridge for the arms as they stand now.
func update() -> void:
	for b in _bridges:
		var node: Node3D = b["node"]
		var arm: Node3D = b["arm"]
		if not is_instance_valid(node) or not is_instance_valid(arm) or node.get_parent() == null:
			continue
		var rest: Transform3D = b["root"]
		var side: float = b["side"]
		var parent := node.get_parent() as Node3D
		var joint: Vector3 = parent.global_transform.affine_inverse() * arm.global_position
		var dir := joint - rest.origin
		var length := dir.length()
		if length < 0.001:
			continue
		# Stretch so the end keeps the gap it was made with to the joint (the shoulder ball's inner surface).
		var rest_len := REST_SPAN_M / BODY_UNIT - absf(rest.origin.x)
		var reach: float = b["reach"]
		var stretch := (length - (rest_len - reach)) / reach if reach > 0.001 else length / rest_len
		var x := dir / length * side  # the mesh runs along +x (right) or -x (left) from its root
		var up := Vector3.UP - x * x.dot(Vector3.UP)
		up = up.normalized() if up.length() > 0.001 else Vector3.UP
		var basis := Basis(x, up, x.cross(up).normalized())
		basis = basis.rotated(x, arm.rotation.x * ROLL_SHARE * side) if absf(arm.rotation.x) > 0.0001 else basis
		node.transform = Transform3D(basis * Basis.from_scale(Vector3(maxf(stretch, 0.1), 1.0, 1.0)), rest.origin)
