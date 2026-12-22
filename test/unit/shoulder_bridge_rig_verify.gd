extends Node
## SHOULDER BRIDGE RIG VERIFY — the Standard frame's shoulder bridges are bones from the body to the upper arms:
##  1. Two bridges, hinged at the cockpit wall; seen from the side each lies on the shoulder axis, over the hips.
##  2. Each one's end stays the same distance short of its arm's shoulder joint at the default span and when the
##     shoulders slide out for wide armour (ShoulderSpan).
##  3. It rolls with the arm's swing and comes back when the arm does.

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("BRIDGE FAIL: " + msg)


## The bridge's vertices in Body space: [min z, max z, outer |x| end].
func _span(bridge: MeshInstance3D, body: Node3D) -> Array:
	var t := body.global_transform.affine_inverse() * bridge.global_transform
	var lo := INF
	var hi := -INF
	var reach := 0.0
	for v in bridge.mesh.get_faces():
		var p: Vector3 = t * v
		lo = minf(lo, p.z)
		hi = maxf(hi, p.z)
		reach = maxf(reach, absf(p.x))
	return [lo, hi, reach]


func _ready() -> void:
	var m: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(m)
	m.process_mode = Node.PROCESS_MODE_DISABLED
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var section := "leg_left" if slot == "leg" else String(slot)
		var f: Dictionary = GlobalData.get_frame_catalog_entry("frame_%s_01" % section).duplicate()
		f["equipped"] = true
		loadout[slot] = {"frame": f, "armor": {}}
	var pmm: Node = m.get_node("PartMeshManager")
	pmm.refresh_from_loadout(loadout)
	await get_tree().process_frame
	var body := m.get_node("Body") as Node3D
	var rig := body.get_node_or_null(ShoulderBridgeRig.NODE_NAME) as ShoulderBridgeRig
	_check(rig != null, "the Standard body has a bridge rig")
	var gaps := {}
	for side in ["L", "R"]:
		var bridge := body.find_child("shoulder_bridge_" + side, true, false) as MeshInstance3D
		_check(bridge != null, "bridge %s exists" % side)
		if bridge == null:
			continue
		var arm := m.get_node("ArmLeft" if side == "L" else "ArmRight") as Node3D
		var s := _span(bridge, body)
		var hip_z: float = (body.global_transform.affine_inverse() * (m.get_node("LegLeft") as Node3D).global_position).z
		_check(s[0] < hip_z and s[1] > hip_z, "bridge %s lies across the hip line from the side (z %.2f..%.2f)" % [side, s[0], s[1]])
		var joint_x := absf((body.global_transform.affine_inverse() * arm.global_position).x)
		gaps[side] = joint_x - float(s[2])
		_check(gaps[side] > 0.0 and gaps[side] < 0.45, "bridge %s ends just short of its shoulder joint (gap %.3f)" % [side, gaps[side]])
	# Wide armour pushes the shoulders out: the bridges follow.
	var wide := ArmorPart.new()
	wide.shoulder_push = 0.25
	pmm.initialize_slot("body", wide)
	pmm.fit_shoulders_to_preview("body", wide)
	await get_tree().process_frame
	rig = body.get_node_or_null(ShoulderBridgeRig.NODE_NAME) as ShoulderBridgeRig
	if rig != null:
		rig.update()
	for side in gaps:
		var bridge := body.find_child("shoulder_bridge_" + side, true, false) as MeshInstance3D
		var arm := m.get_node("ArmLeft" if side == "L" else "ArmRight") as Node3D
		var joint_x := absf((body.global_transform.affine_inverse() * arm.global_position).x)
		var gap := joint_x - float(_span(bridge, body)[2])
		_check(absf(gap - float(gaps[side])) < 0.06, "bridge %s follows the pushed shoulder (gap %.3f, was %.3f)" % [side, gap, gaps[side]])
	# The arm swings: the bridge rolls with it, then comes back.
	var arm_l := m.get_node("ArmLeft") as Node3D
	var bl := body.find_child("shoulder_bridge_L", true, false) as Node3D
	var before := bl.transform.basis
	arm_l.rotation.x = 0.6
	rig.update()
	_check(not bl.transform.basis.is_equal_approx(before), "the bridge rolls with the arm's swing")
	arm_l.rotation.x = 0.0
	rig.update()
	_check(bl.transform.basis.is_equal_approx(before), "and comes back with it")
	print("BRIDGE SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
