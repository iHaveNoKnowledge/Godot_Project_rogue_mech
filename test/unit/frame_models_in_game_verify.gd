extends Node
## FRAME MODELS IN GAME VERIFY — the Heavy frame models are drawn on the mech, not only read for sockets.
##  1. A Heavy body frame draws its shell as the cockpit (Body/FrameMesh/CockpitTub), with a dark frame material.
##  2. Heavy legs draw the leg unit (pelvis and hip plates) under LegUnit.
##  3. Standard legs remove the leg unit model again.
##  4. The Heavy shell is wide enough for the seat (2.82 m with pauldrons) and the mech stands at the Heavy height.
##  5. The Heavy cockpit has a hatch that opens forward and down and closes back over the opening.
##  6. Heavy arms draw an upper arm from the shoulder and a forearm from the elbow.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("IN_GAME OK: " + name)
	else:
		_fails += 1
		printerr("IN_GAME FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	mecha.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(mecha)
	await get_tree().process_frame
	var pmm = mecha.get_node("PartMeshManager")

	_dress(pmm, "frame_body_04", "frame_leg_left_04", "frame_arm_left_04", "frame_arm_right_04")
	await get_tree().process_frame
	# 6. Heavy arms: the upper arm hangs from the shoulder, the forearm from the elbow.
	var upper_l := mecha.get_node_or_null("ArmLeft/FrameMesh/arm_upper_L") as Node3D
	var fore_l := mecha.get_node_or_null("ArmLeft/ForearmLeft/FrameMesh/arm_forearm_L") as Node3D
	var upper_r := mecha.get_node_or_null("ArmRight/FrameMesh/arm_upper_R") as Node3D
	_check(upper_l != null and fore_l != null and upper_r != null, "Heavy arms draw their upper arm and forearm under each pivot")
	if upper_l != null:
		var inv: Transform3D = mecha.global_transform.affine_inverse()
		var box: AABB = (upper_l as MeshInstance3D).get_aabb()
		var local_min_y := INF
		var local_max_y := -INF
		for i in 8:
			var corner: Vector3 = box.position + box.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)
			var m: Vector3 = inv * (upper_l.global_transform * corner)
			local_min_y = minf(local_min_y, m.y)
			local_max_y = maxf(local_max_y, m.y)
		var shoulder_y := (inv * (mecha.get_node("ArmLeft") as Node3D).global_position).y
		_check(local_min_y < shoulder_y - 0.6 and local_max_y < shoulder_y + 0.35,
			"the Heavy upper arm hangs from the shoulder (y %.2f..%.2f, shoulder %.2f)" % [local_min_y, local_max_y, shoulder_y])
	var tub := mecha.get_node_or_null("Body/FrameMesh/CockpitTub")
	var shell: MeshInstance3D = null
	if tub != null:
		for c in tub.find_children("*", "MeshInstance3D", true, false):
			if String(c.name) == "Heavy_Body":
				shell = c as MeshInstance3D
	_check(shell != null, "Heavy body frame draws its shell as the cockpit")
	if shell != null:
		var mat := shell.get_active_material(0)
		_check(mat != null and String(mat.resource_name) == "HeavyFrame_Gunmetal", "the shell carries the frame's gunmetal material from its model")
		_check(shell.get_aabb().size.x * MechaScaleSystem.WORLD_SCALE >= 2.8, "the shell is 2.8 m across in mecha units with pauldrons (%.2f)" % (shell.get_aabb().size.x * MechaScaleSystem.WORLD_SCALE))
	# Cockpit: the chest plate is the hatch. It opens forward and down, and closes back over the opening.
	var hatch := mecha.get_node_or_null("Body/FrameMesh/SlidingCarriage") as Node3D
	_check(hatch != null, "the Heavy cockpit has a hatch (SlidingCarriage)")
	if hatch != null:
		mecha.get_node("PartMeshManager").call("set_cockpit_open", true, false)
		var open_p := hatch.position
		_check(open_p.distance_to(Vector3(0.0, -0.536, -0.149)) < 0.01, "the hatch slides clear of the opening, down and forward (%s)" % str(open_p))
		mecha.get_node("PartMeshManager").call("set_cockpit_open", false, false)
		_check(hatch.position.length() < 0.01, "the hatch closes back over the opening")
	_check(mecha.get_node_or_null("Body/FrameMesh/CockpitTub/Heavy_Body") != null, "the cockpit tub holds the Heavy shell")
	var unit := mecha.get_node_or_null("LegUnit/LegUnitModel")
	_check(unit != null and unit.find_child("leg_pelvis", true, false) != null, "Heavy legs draw the leg unit (pelvis)")
	_check(absf((mecha.get_node("Body") as Node3D).position.y - 4.14) < 0.005, "Heavy body and legs stand at 4.14")

	_dress(pmm, "frame_body_01", "frame_leg_left_01", "frame_arm_left_01", "frame_arm_right_01")
	await get_tree().process_frame
	_check(mecha.get_node_or_null("LegUnit/LegUnitModel") == null, "Standard legs remove the leg unit model")
	_check(absf((mecha.get_node("Body") as Node3D).position.y - 3.841) < 0.005, "back to Standard height")

	print("IN_GAME SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _dress(pmm: Node, body_id: String, leg_id: String, arm_l_id: String, arm_r_id: String) -> void:
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_01" % slot
		if slot == "body":
			fid = body_id
		if slot == "leg":
			fid = leg_id
		if slot == "arm_left":
			fid = arm_l_id
		if slot == "arm_right":
			fid = arm_r_id
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		loadout[slot] = {"frame": entry, "armor": null}
	pmm.call("refresh_from_loadout", loadout)
