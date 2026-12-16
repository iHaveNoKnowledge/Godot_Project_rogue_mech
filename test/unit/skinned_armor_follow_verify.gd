extends Node
## SKINNED ARMOUR FOLLOW VERIFY — pivot armour on the Standard Frame's skinned model.
##  1. follow_armor puts an ArmorMesh on its bone's joint (the skinned elbow for the forearm).
##  2. A rotated pivot turns the armour by the bone's rotation away from rest (mech turned + scaled).
##  3. Repeated follows do not drift.
##  4. FitCavity armour is fitted to the skinned segment it covers (Arm_L_Forearm), not to the
##     hidden pivot frame: the cavity grows to the skinned forearm plus clearance.
##  5. Armour without FitCavity follows the bone but its own transforms are left alone.
##  6. hide_pivot_visuals hides the pivot frame but leaves the armour visible.
##  7. release_armor puts the armour back on its pivot and refits it to the pivot frame.
##  8. The plain pivot fit is idempotent: fitting twice equals fitting once.

const AttackRigDisplayScript := preload("res://scripts/mecha/attack_rig_display.gd")
const ArmorFrameFit := preload("res://scripts/mecha/armor_frame_fit.gd")

const WORLD_SCALE: float = MechaScaleSystem.WORLD_SCALE
const EPS := 0.001

var _fails := 0
var _checks := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("SKIN_ARMOR OK: " + test_name)
	else:
		_fails += 1
		printerr("SKIN_ARMOR FAIL: " + test_name)


func _ready() -> void:
	# No frame type ships a skinned model since ADR 0008; the display still supports one, so register it here.
	FrameVariantData.skinned_model_by_frame_type["Standard Frame"] = "res://scenes/mecha/animations/innerframe_attack_clips.glb"
	await get_tree().process_frame

	# Fake mech on Standard pivots, turned and scaled so the space conversions are exercised.
	var mecha := Node3D.new()
	add_child(mecha)
	mecha.rotation.y = 0.7
	mecha.scale = Vector3.ONE * 1.3
	mecha.position = Vector3(3.0, 0.5, -2.0)
	var pivots := {}
	for p in ["Head", "Body", "ArmLeft", "ArmRight", "LegLeft", "LegRight",
			"ArmLeft/ForearmLeft", "ArmRight/ForearmRight", "LegLeft/ShinLeft", "LegRight/ShinRight",
			"LegLeft/ShinLeft/FootLeft", "LegRight/ShinRight/FootRight"]:
		var n := Node3D.new()
		n.name = p.get_file()
		var parent: Node = mecha if p.get_base_dir() == "" else pivots[p.get_base_dir()]
		parent.add_child(n)
		n.position = FrameVariantData.STANDARD_REST[p]
		pivots[p] = n
	var display = AttackRigDisplayScript.new()
	mecha.add_child(display)
	var joints := {"original_body_pos": (pivots["Body"] as Node3D).position}
	_check(display.show_pivot_pose(mecha, joints), "pivot pose shows on the skinned model")
	var sk: Skeleton3D = display.get_skeleton()
	if sk == null:
		_check(false, "skinned model has a skeleton")
		_finish()
		return

	var forearm := pivots["ArmLeft/ForearmLeft"] as Node3D
	var elbow := sk.find_bone("Bone_LowerArm_L")

	# Pivot frame + FitCavity armour on the forearm, laid out like PartMeshManager builds a slot.
	var frame := _container("FrameMesh", forearm)
	frame.add_child(_box(Vector3(0.30, 0.90, 0.36), Vector3(0.0, -0.45, 0.0)))
	var armor := _container("ArmorMesh", forearm)
	var inst := Node3D.new()
	armor.add_child(inst)
	inst.add_child(_box(Vector3(0.40, 0.95, 0.46), Vector3(0.0, -0.47, 0.0)))

	# Skinned forearm bounds in the armour's rest space (the space the fit works in).
	var authored := armor.transform
	var rest_world: Transform3D = sk.global_transform * sk.get_bone_global_rest(elbow)
	var container_rest := Transform3D(mecha.global_transform.basis, rest_world.origin) * authored
	var seg_world := _skin_segment_world(display, "Arm_L_Forearm")
	_check(seg_world.size != Vector3.ZERO, "skinned model has an Arm_L_Forearm segment")
	var seg_local := ArmorFrameFit.xform_aabb(seg_world, container_rest.affine_inverse())
	# Cavity designed 10% small (scaled about the pivot), so the fit has to grow it.
	var cavity := AABB(seg_local.position * 0.9, seg_local.size * 0.9)
	var marker := Node3D.new()
	marker.name = ArmorFrameFit.FIT_CAVITY_NODE
	marker.position = cavity.get_center()
	marker.scale = cavity.size * 0.5
	inst.add_child(marker)

	# Plain armour (no FitCavity) on the right shin.
	var shin_r := pivots["LegRight/ShinRight"] as Node3D
	var plain := _container("ArmorMesh", shin_r)
	var plain_inst := Node3D.new()
	plain.add_child(plain_inst)
	plain_inst.add_child(_box(Vector3(0.4, 1.0, 0.4), Vector3(0.0, -0.5, 0.0)))
	var plain_inst_before := plain_inst.transform

	# 1. Armour sits on the skinned elbow.
	display.follow_armor(mecha)
	var elbow_world: Vector3 = (sk.global_transform * sk.get_bone_global_pose(elbow)).origin
	_check(armor.global_position.distance_to(elbow_world) < EPS,
		"forearm armour sits on the skinned elbow (%.4f m)" % armor.global_position.distance_to(elbow_world))

	# 4. Fitted to the skinned forearm, not to the pivot frame.
	var c := ArmorFrameFit.CLEARANCE
	var fitted := ArmorFrameFit.cavity_local_aabb(marker, armor)
	var want_size := seg_local.size + Vector3.ONE * 2.0 * c
	var size_ok := true
	for axis in 3:
		var s: float = clampf(want_size[axis] / cavity.size[axis], ArmorFrameFit.MIN_SCALE, ArmorFrameFit.MAX_SCALE)
		if absf(fitted.size[axis] - cavity.size[axis] * s) > EPS:
			size_ok = false
	_check(size_ok, "FitCavity armour is sized to the skinned forearm plus clearance")
	_check(plain_inst.transform.is_equal_approx(plain_inst_before), "armour without FitCavity keeps its own transform")

	# 2. Rotated pivot: armour turns with the bone.
	forearm.rotation = Vector3(-0.9, 0.2, 0.0)
	(pivots["ArmLeft"] as Node3D).rotation = Vector3(-0.6, 0.3, 0.4)
	display.show_pivot_pose(mecha, joints)
	display.follow_armor(mecha)
	var bone_world: Transform3D = sk.global_transform * sk.get_bone_global_pose(elbow)
	var bone_rest_world: Basis = (sk.global_transform * sk.get_bone_global_rest(elbow)).basis.orthonormalized()
	var d_bone: Basis = bone_world.basis.orthonormalized() * bone_rest_world.inverse()
	var d_armor: Basis = armor.global_transform.basis.orthonormalized() * mecha.global_transform.basis.orthonormalized().inverse()
	var aligned := d_bone.x.dot(d_armor.x) > 0.999 and d_bone.y.dot(d_armor.y) > 0.999 and d_bone.z.dot(d_armor.z) > 0.999
	_check(aligned, "armour turns by the bone's rotation away from rest")
	_check(armor.global_position.distance_to(bone_world.origin) < EPS, "turned armour stays on the elbow")

	# 3. No drift.
	var first := armor.global_transform
	display.follow_armor(mecha)
	_check(armor.global_transform.is_equal_approx(first), "repeated follow does not drift")
	_check(ArmorFrameFit.cavity_local_aabb(marker, armor).size.is_equal_approx(fitted.size), "repeated follow does not refit")

	# 6. Frame hides, armour stays.
	AttackRigDisplayScript.hide_pivot_visuals(mecha)
	_check(not frame.visible, "pivot frame hides on the skinned frame")
	_check(armor.visible and plain.visible, "pivot armour stays visible on the skinned frame")

	# 7. Release: back on the pivot, refitted to the pivot frame.
	display.release_armor(mecha)
	_check(armor.transform.is_equal_approx(authored) and not armor.has_meta("_skin_authored"),
		"release puts the armour back on its pivot")
	var pivot_frame := ArmorFrameFit.subtree_local_aabb(frame, armor)
	var back := ArmorFrameFit.cavity_local_aabb(marker, armor)
	var pivot_ok := true
	for axis in 3:
		var s2: float = clampf((pivot_frame.size[axis] + 2.0 * c) / cavity.size[axis], ArmorFrameFit.MIN_SCALE, ArmorFrameFit.MAX_SCALE)
		if absf(back.size[axis] - cavity.size[axis] * s2) > EPS:
			pivot_ok = false
	_check(pivot_ok, "release refits FitCavity armour to the pivot frame")

	# 8. Idempotent fit.
	var once := ArmorFrameFit.cavity_local_aabb(marker, armor)
	ArmorFrameFit.fit_container(armor, pivot_frame)
	_check(ArmorFrameFit.cavity_local_aabb(marker, armor).size.is_equal_approx(once.size), "fitting twice equals fitting once")

	_finish()


func _finish() -> void:
	print("SKIN_ARMOR SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _container(container_name: String, pivot: Node3D) -> Node3D:
	var n := Node3D.new()
	n.name = container_name
	n.scale = Vector3.ONE * WORLD_SCALE
	pivot.add_child(n)
	return n


func _box(size: Vector3, center: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = center
	return mi


func _skin_segment_world(n: Node, name_prefix: String) -> AABB:
	var box := AABB()
	var any := false
	var stack: Array = [n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var nm := String(cur.name)
			if nm == name_prefix or nm.begins_with(name_prefix + "_"):
				var b := ArmorFrameFit.xform_aabb((cur as MeshInstance3D).get_aabb(), (cur as MeshInstance3D).global_transform)
				box = b if not any else box.merge(b)
				any = true
		for ch in cur.get_children():
			stack.append(ch)
	return box
