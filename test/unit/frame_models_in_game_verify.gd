extends Node
## FRAME MODELS IN GAME VERIFY — the Heavy frame models are drawn on the mech, not only read for sockets.
##  1. A Heavy body frame draws its shell as the cockpit (Body/FrameMesh/CockpitTub), with a dark frame material.
##  2. Heavy legs draw the leg unit (pelvis and hip plates) under LegUnit.
##  3. Standard legs swap it for the standard pelvis.
##  4. The Heavy body is wide (2.4 m across its shoulder sockets, 2.8 m with the shoulder drums its arms carry)
##     and the mech stands at the shared height (ADR 0008: body pivot 5.091).
##  5. The Heavy cockpit opens at the rear (spec 4.7): its hatch carries a door (SlidingCarriage/hatch_door, with
##     geometry: a hatch without one fails), slides straight back by the model's travel, its door clear of its
##     opening (open, the door no longer overlaps where it was closed; the guide rails it carries stay on the
##     cage), the front (FrontCowl, the old chest plate) stays closed, and the hatch closes back over the opening.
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
		# The shoulder drum rides on the upper arm, so the piece reaches a little above the shoulder joint.
		_check(local_min_y < shoulder_y - 0.6 and local_max_y < shoulder_y + 0.40,
			"the Heavy upper arm hangs from the shoulder (y %.2f..%.2f, shoulder %.2f)" % [local_min_y, local_max_y, shoulder_y])
	var tub := mecha.get_node_or_null("Body/FrameMesh/CockpitTub")
	var shell: MeshInstance3D = null
	if tub != null:
		for c in tub.find_children("*", "MeshInstance3D", true, false):
			if String(c.name) == "tub_shell":
				shell = c as MeshInstance3D
	_check(shell != null, "Heavy body frame draws its shell as the cockpit")
	if shell != null:
		var gunmetal := false
		for s in shell.mesh.get_surface_count():
			var mat := shell.get_active_material(s)
			gunmetal = gunmetal or (mat != null and String(mat.resource_name) == "FrameBuild_Gunmetal")
		_check(gunmetal, "the shell carries the frame's gunmetal material from its model")
		_check(shell.get_aabb().size.x * MechaScaleSystem.WORLD_SCALE >= 0.86, "the shell is the cabin's 0.86 m across in mecha units (%.2f)" % (shell.get_aabb().size.x * MechaScaleSystem.WORLD_SCALE))
	var span := 0.0
	var inv_m: Transform3D = mecha.global_transform.affine_inverse()
	for path in ["ArmLeft/FrameMesh/arm_upper_L", "ArmRight/FrameMesh/arm_upper_R"]:
		var piece := mecha.get_node_or_null(path) as MeshInstance3D
		if piece == null:
			continue
		var b: AABB = piece.get_aabb()
		for i in 8:
			var corner: Vector3 = b.position + b.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)
			span = maxf(span, absf((inv_m * (piece.global_transform * corner)).x))
	_check(span * 2.0 >= 2.8, "the shoulders are 2.8 m across with the arms' shoulder drums (%.2f)" % (span * 2.0))
	# Cockpit: it opens at the rear. The hatch slides straight back clear of the opening and closes back over it;
	# the front stays closed.
	var hatch := mecha.get_node_or_null("Body/FrameMesh/SlidingCarriage") as Node3D
	var cowl := mecha.get_node_or_null("Body/FrameMesh/FrontCowl") as Node3D
	_check(hatch != null, "the Heavy cockpit has a hatch (SlidingCarriage)")
	if hatch != null:
		mecha.get_node("PartMeshManager").call("set_cockpit_open", false, false)
		var door := hatch.find_child("hatch_door", true, false) as Node3D
		_check(door != null and _local_box(door, hatch.get_parent() as Node3D).size.length() > 0.0,
			"the Heavy hatch carries its door (SlidingCarriage/hatch_door, with geometry)")
		var closed_box := _local_box(door if door != null else hatch, hatch.get_parent() as Node3D)
		var cowl_closed: Vector3 = cowl.position if cowl != null else Vector3.ZERO
		mecha.get_node("PartMeshManager").call("set_cockpit_open", true, false)
		var open_p := hatch.position
		var open_box := _local_box(door if door != null else hatch, hatch.get_parent() as Node3D)
		var travel := FrameVariantData.hatch_travel_for_model("res://assets/models/frames/heavy_body_frame.glb", Vector3.ZERO)
		_check(open_p.distance_to(travel) < 0.01 and open_p.z > 0.0 and absf(open_p.x) < 0.001 and absf(open_p.y) < 0.001,
			"the hatch slides straight back by the model's travel (%s)" % str(open_p))
		_check(door != null and open_box.position.z >= closed_box.end.z,
			"the open hatch door clears its opening (open z %.3f..%.3f, closed z %.3f..%.3f)" % [open_box.position.z, open_box.end.z, closed_box.position.z, closed_box.end.z])
		_check(cowl == null or cowl.position.distance_to(cowl_closed) < 0.001, "the front stays closed when the cockpit opens")
		mecha.get_node("PartMeshManager").call("set_cockpit_open", false, false)
		_check(hatch.position.length() < 0.01, "the hatch closes back over the opening")
	_check(mecha.get_node_or_null("Body/FrameMesh/CockpitTub/tub_shell") != null, "the cockpit tub holds the Heavy shell")
	var unit := mecha.get_node_or_null("LegUnit/LegUnitModel")
	_check(unit != null and unit.find_child("leg_pelvis", true, false) != null, "Heavy legs draw the leg unit (pelvis)")
	_check(absf((mecha.get_node("Body") as Node3D).position.y - 5.091) < 0.005, "Heavy body and legs stand at the shared 5.091")

	_dress(pmm, "frame_body_01", "frame_leg_left_01", "frame_arm_left_01", "frame_arm_right_01")
	await get_tree().process_frame
	var std_unit := mecha.get_node_or_null("LegUnit/LegUnitModel")
	_check(std_unit != null and std_unit != unit and std_unit.find_child("leg_pelvis", true, false) != null, "Standard legs swap it for the standard pelvis")
	_check(absf((mecha.get_node("Body") as Node3D).position.y - 5.091) < 0.005, "back to Standard height")

	print("IN_GAME SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


## Bounding box of the meshes under `node`, in `space` (the hatch's container, so open and closed compare).
func _local_box(node: Node3D, space: Node3D) -> AABB:
	var inv := space.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	var meshes: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for m in meshes:
		var mi := m as MeshInstance3D
		var b := mi.get_aabb()
		for i in 8:
			var p: Vector3 = inv * (mi.global_transform * (b.position + b.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)))
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else:
				box = box.expand(p)
	return box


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
