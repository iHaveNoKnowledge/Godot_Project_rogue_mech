extends Node
## HANGAR SKINNED FRAME VERIFY — the hangar showroom draws a Standard Frame mech with the same skinned
## model as battle (MechaAnimation is removed from the showroom mech, so the panel drives it).
##  1. Standard loadout: sync_showroom_frame() shows the skinned model and hides the pivot frame meshes.
##  2. The model takes the hangar stance: the skinned arm and leg follow the posed pivots.
##  3. A Heavy loadout keeps the pivot meshes (no skinned model for that frame type yet).
##  4. The realtime garage (live battle mech) is left to its MechaAnimation.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("HANGAR_SKIN OK: " + name)
	else:
		_fails += 1
		printerr("HANGAR_SKIN FAIL: " + name)


func _loadout(type_index: int) -> Dictionary:
	# frame_catalog[slot] is ordered [standard, valkyrion, medium, heavy] (run_start_system.gd).
	var out := {}
	for slot in GlobalData.MECHA_SLOTS:
		var frames: Array = GlobalData.frame_catalog.get(slot, [])
		out[slot] = {"frame": frames[type_index] if frames.size() > type_index else {}, "armor": {}}
	return out


func _ready() -> void:
	# No frame type ships a skinned model since ADR 0008; the display still supports one, so register it here.
	FrameVariantData.skinned_model_by_frame_type["Standard Frame"] = "res://scenes/mecha/animations/innerframe_attack_clips.glb"
	await get_tree().process_frame
	# Same build as HangarGaragePanel.build_garage: systems removed, processing off, hangar stance.
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	mecha.set_script(null)
	for sys_name in ["AnimationSystem", "MechaAnimation", "FootIKSystem", "MechaCombat", "MechaEject", "Hitbox", "AimRay"]:
		var sys := mecha.get_node_or_null(sys_name)
		if sys:
			sys.free()
	for c in mecha.get_children():
		c.set_process(false)
		c.set_physics_process(false)
	var panel := HangarGaragePanel.new()
	panel.apply_tactical_idle_pose(mecha)
	add_child(mecha)
	var display := AttackRigDisplay.new()
	display.name = "AttackRig"
	mecha.add_child(display)
	panel._skin_display = display
	var pmm = mecha.get_node("PartMeshManager")
	await get_tree().process_frame

	# 1. Standard loadout.
	pmm.refresh_from_loadout(_loadout(0))
	_check(pmm.skinned_frame_model() != "", "Standard loadout resolves the skinned model")
	_check(panel.sync_showroom_frame(), "showroom draws the skinned frame")
	_check(display.is_showing(), "skinned model is visible in the showroom")
	var arm_frame := mecha.get_node_or_null("ArmLeft/FrameMesh") as Node3D
	_check(arm_frame != null and not arm_frame.visible, "pivot frame mesh is hidden")

	# 2. Hangar stance on the model.
	var sk := display.get_skeleton()
	for s in [["ArmLeft", "Bone_UpperArm_L", "Bone_LowerArm_L"], ["LegRight", "Bone_Thigh_R", "Bone_Shin_R"]]:
		var pivot := mecha.get_node(s[0]) as Node3D
		var want: Vector3 = (pivot.global_transform.basis.orthonormalized() * Vector3.DOWN).normalized()
		var a: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(s[1]))).origin
		var b: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(s[2]))).origin
		var got := (b - a).normalized()
		# Both rigs rest with this segment hanging down; allow a little for the model's own rest lean.
		_check(got.dot(want) > 0.98, "%s takes the hangar stance of %s (dot %.3f)" % [s[1], s[0], got.dot(want)])

	# 3. Heavy loadout keeps the pivots.
	pmm.refresh_from_loadout(_loadout(3))
	_check(pmm.skinned_frame_model() == "", "Heavy loadout has no skinned model")
	_check(not panel.sync_showroom_frame(), "showroom keeps the pivot meshes for Heavy")
	_check(not display.is_showing(), "skinned model hides for Heavy")
	arm_frame = mecha.get_node_or_null("ArmLeft/FrameMesh") as Node3D
	_check(arm_frame != null and arm_frame.visible, "pivot frame mesh is visible for Heavy")

	# 4. Realtime garage: not the panel's job.
	pmm.refresh_from_loadout(_loadout(0))
	panel.is_realtime_world = true
	_check(not panel.sync_showroom_frame(), "realtime garage leaves the live mech to MechaAnimation")

	print("HANGAR_SKIN SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
