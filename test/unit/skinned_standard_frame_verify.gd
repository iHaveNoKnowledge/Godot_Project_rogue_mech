extends Node
## SKINNED STANDARD FRAME VERIFY — the Standard Frame is drawn by the skinned innerframe model all the
## time (not only during a swing); other frame types keep the pivot meshes.
##  1. FrameVariantData maps "Standard Frame" to the skinned model, other types to none.
##  2. PartMeshManager picks the model only when every section carries a frame of that type.
##  3. Pose copy: at rest the skinned limbs hang like the pivots; every rotated pivot (arm, forearm,
##     thigh, shin, torso) turns its bone segment by the same rotation (mech turned and scaled).
##  4. Hip bob: the body pivot's offset moves the hip bone by the same amount in world space.
##  5. A hand weapon mount follows the skinned hand, stays put on repeated follows, re-reads a mount
##     that was re-placed, and goes back to its pivot on release.
##  6. Pivot frame visuals hide; the armour (carried onto the bones) and weapon mounts stay visible.
##  7. A lost arm hides that arm's meshes on the model; a lost body hides the whole model.

const AttackRigDisplayScript := preload("res://scripts/mecha/attack_rig_display.gd")
const MechaAnimationScript := preload("res://scripts/mecha/mecha_animation.gd")
const PartMeshManagerScript := preload("res://scripts/mecha/part_mesh_manager.gd")
const ALL_SECTIONS_TEST: Array = ["body", "head", "arm_left", "arm_right", "leg_left", "leg_right"]

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SKIN_FRAME OK: " + name)
	else:
		_fails += 1
		printerr("SKIN_FRAME FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame

	# 1. Data.
	var path := FrameVariantData.skinned_model_for_frame_type("Standard Frame")
	_check(path == AttackRigDisplayScript.ATTACK_GLB, "Standard Frame maps to the skinned innerframe model")
	_check(FrameVariantData.skinned_model_for_frame_type("Heavy Frame") == "", "Heavy Frame has no skinned model yet")

	# 2. Decision.
	var pmm = PartMeshManagerScript.new()
	for s in GlobalData.VISUAL_SECTIONS:
		pmm.slot_frame_types[s] = "Standard Frame"
	_check(pmm.skinned_frame_model() == path, "all-Standard mech uses the skinned model")
	pmm.slot_frame_types["leg_left"] = "Heavy Frame"
	_check(pmm.skinned_frame_model() == path, "one Heavy section keeps the model for the Standard sections")
	_check(not pmm.skinned_sections().has("leg_left") and pmm.skinned_sections().size() == 5,
		"the Heavy section is left out of the skinned sections")
	pmm.slot_frame_types["leg_left"] = ""
	_check(pmm.skinned_frame_model() == path and not pmm.skinned_sections().has("leg_left"),
		"a section without a frame is left out, the others stay skinned")
	for s2 in GlobalData.VISUAL_SECTIONS:
		pmm.slot_frame_types[s2] = "Heavy Frame"
	_check(pmm.skinned_frame_model() == "" and pmm.skinned_sections().is_empty(),
		"no Standard section at all leaves the whole mech on pivots")
	pmm.free()

	# Fake mech: Standard pivots, turned and scaled so the space conversions are exercised.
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
	_check(sk != null, "skinned model has a skeleton")
	if sk == null:
		_finish()
		return

	# 3a. Rest: limbs hang down like the pivots.
	var mech_basis := mecha.global_transform.basis.orthonormalized()
	var down_world := mech_basis * Vector3.DOWN
	_check(_seg_world(sk, "Bone_UpperArm_L", "Bone_LowerArm_L").dot(down_world) > 0.95, "rest upper arm hangs down")
	_check(_seg_world(sk, "Bone_Thigh_R", "Bone_Shin_R").dot(down_world) > 0.95, "rest thigh hangs down")

	# 3b. Rotated pivots turn their segments by the same rotation.
	var rest_dirs := {}
	var segs := [
		["ArmLeft", "Bone_UpperArm_L", "Bone_LowerArm_L"],
		["ArmLeft/ForearmLeft", "Bone_LowerArm_L", "Bone_Hand_L"],
		["LegRight", "Bone_Thigh_R", "Bone_Shin_R"],
		["LegRight/ShinRight", "Bone_Shin_R", "Bone_Ankle_R"],
		["Body", "Bone_Torso", "Bone_Neck"],
	]
	for s in segs:
		rest_dirs[s[1]] = _seg_world(sk, s[1], s[2])
	(pivots["ArmLeft"] as Node3D).rotation = Vector3(-1.1, 0.3, 0.4)
	(pivots["ArmLeft/ForearmLeft"] as Node3D).rotation = Vector3(-0.9, 0.0, 0.0)
	(pivots["LegRight"] as Node3D).rotation = Vector3(-0.7, 0.5, 0.1)
	(pivots["LegRight/ShinRight"] as Node3D).rotation = Vector3(1.0, 0.0, 0.0)
	(pivots["Body"] as Node3D).rotation = Vector3(0.3, -0.2, 0.05)
	(pivots["Body"] as Node3D).position += Vector3(0.0, -0.4, 0.0)
	display.show_pivot_pose(mecha, joints)
	for s in segs:
		var pivot := pivots[s[0]] as Node3D
		var d_world: Basis = pivot.global_transform.basis.orthonormalized() * mech_basis.inverse()
		var want: Vector3 = (d_world * (rest_dirs[s[1]] as Vector3)).normalized()
		var got := _seg_world(sk, s[1], s[2])
		_check(got.dot(want) > 0.995, "%s segment follows pivot %s (dot %.4f)" % [s[1], s[0], got.dot(want)])

	# 4. Hip bob: -0.4 mech-local on the body pivot moves the hip by -0.4 * root scale in world.
	var hip := sk.find_bone("Bone_Hip")
	var hip_rest_world: Vector3 = (sk.global_transform * sk.get_bone_global_rest(hip)).origin
	var hip_now_world: Vector3 = (sk.global_transform * sk.get_bone_global_pose(hip)).origin
	var want_drop: Vector3 = mecha.global_transform.basis * Vector3(0.0, -0.4, 0.0)
	_check((hip_now_world - hip_rest_world).distance_to(want_drop) < 0.01, "body pivot drop moves the hip the same amount")

	# 4b. Waist swing: the leg pivots move around the waist when the legs yaw (MechaAnimation), and the
	# drawn thighs follow the pivots' x/z, not just turn in place.
	var anim = MechaAnimationScript.new()
	anim.leg_left = pivots["LegLeft"]
	anim.leg_right = pivots["LegRight"]
	var rest_l: Vector3 = (pivots["LegLeft"] as Node3D).position
	var rest_r: Vector3 = (pivots["LegRight"] as Node3D).position
	joints["original_leg_left_pos"] = rest_l
	joints["original_leg_right_pos"] = rest_r
	anim._apply_leg_yaw(0.0)
	display.show_pivot_pose(mecha, joints)
	var thigh_l0: Vector3 = _bone_world(sk, "Bone_Thigh_L")
	var thigh_r0: Vector3 = _bone_world(sk, "Bone_Thigh_R")
	anim._apply_leg_yaw(deg_to_rad(90.0))
	display.show_pivot_pose(mecha, joints)
	_check((pivots["LegLeft"] as Node3D).position.distance_to(rest_l) > 0.1, "setup: a 90 degree waist swing moves the left leg pivot")
	# The lower body swings as ONE rigid unit about the rig's own waist (the hip bone): the thighs and the
	# hip bridge bones they hang from (Bone.003.*, Bone.008.*) all rotate by the same yaw about the hip.
	var bridges := ["Bone.003.L", "Bone.003.R", "Bone.008.L", "Bone.008.R", "Bone_Thigh_L", "Bone_Thigh_R"]
	var swung := {}
	for b in bridges:
		swung[b] = _bone_world(sk, b)
	anim._apply_leg_yaw(0.0)
	display.show_pivot_pose(mecha, joints)
	var rest_w := {}
	for b in bridges:
		rest_w[b] = _bone_world(sk, b)
	var waist_w: Vector3 = _bone_world(sk, "Bone_Hip")
	var yaw_w := Basis(mech_basis * Vector3.UP, deg_to_rad(90.0))
	for b in bridges:
		var want: Vector3 = waist_w + yaw_w * ((rest_w[b] as Vector3) - waist_w)
		_check((swung[b] as Vector3).distance_to(want) < 0.02,
			"%s swings rigidly about the rig waist (err %.3f)" % [b, (swung[b] as Vector3).distance_to(want)])
	# The thigh's ball joint sits on its hip pivot (the joint contract, see show_pivot_pose). The hip bridge
	# bones do not follow it yet, so only the thigh is checked here.
	for pair in [["LegLeft", "Bone_Thigh_L"], ["LegRight", "Bone_Thigh_R"]]:
		var th: int = sk.find_bone(pair[1])
		var joint: Vector3 = (mecha.get_node(pair[0]) as Node3D).global_position
		_check((sk.global_transform * sk.get_bone_global_pose(th)).origin.distance_to(joint) < 0.002,
			"%s sits on its hip pivot" % pair[1])
	# Each hip bridge's far end meets its thigh (the bridge reaches the hip joint).
	for pair in [["Bone.003.R", "Bone_Thigh_L"], ["Bone.003.L", "Bone_Thigh_R"]]:
		var br: int = sk.find_bone(pair[0])
		var th: int = sk.find_bone(pair[1])
		var far: Vector3 = (sk.get_bone_global_rest(br).affine_inverse() * sk.get_bone_global_rest(th)).origin
		var far_w: Vector3 = (sk.global_transform * sk.get_bone_global_pose(br) * Transform3D(Basis.IDENTITY, far)).origin
		_check(far_w.distance_to(_bone_world(sk, pair[1])) < 0.01,
			"%s reaches %s (gap %.3f)" % [pair[0], pair[1], far_w.distance_to(_bone_world(sk, pair[1]))])
	# The thighs span exactly the leg pivots (they ride the hip joints now), so the lower body turns with them.
	var span1: Vector3 = _bone_world(sk, "Bone_Thigh_L") - _bone_world(sk, "Bone_Thigh_R")
	var pivot_span: Vector3 = (mecha.get_node("LegLeft") as Node3D).global_position - (mecha.get_node("LegRight") as Node3D).global_position
	_check(absf(span1.angle_to(pivot_span)) < 0.02, "thighs span the leg pivots (%.2f deg off)" % rad_to_deg(span1.angle_to(pivot_span)))
	anim._apply_leg_yaw(0.0)
	display.show_pivot_pose(mecha, joints)
	var back_ok := true
	for b in bridges:
		back_ok = back_ok and _bone_world(sk, b).distance_to(rest_w[b]) < 0.01
	_check(back_ok and _bone_world(sk, "Bone_Thigh_L").distance_to(thigh_l0) < 0.01
		and _bone_world(sk, "Bone_Thigh_R").distance_to(thigh_r0) < 0.01, "zero yaw returns thighs and bridge bones to rest")
	_check_pelvis_turns_with_legs(display, sk, mecha, joints, pivots, anim)
	anim.free()

	# 5. Weapon mount follows the skinned hand.
	var mount := Node3D.new()
	mount.name = "WeaponMesh_left"
	(pivots["ArmLeft/ForearmLeft"] as Node3D).add_child(mount)
	mount.position = Vector3(0.0, -0.72, 0.0)
	mount.rotation_degrees = Vector3(-80.0, 0.0, 0.0)
	display.follow_mounts(mecha)
	var hand_world: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bone_Hand_L"))).origin
	var d1 := mount.global_position.distance_to(hand_world)
	_check(d1 < 0.25 * 1.3, "hand mount sits at the skinned wrist (%.3f m)" % d1)
	var first := mount.global_transform
	display.follow_mounts(mecha)
	_check(mount.global_transform.is_equal_approx(first), "repeated follow does not drift")
	mount.position = Vector3(0.0, -0.5, 0.0) # re-equipped by WeaponVisualFactory
	display.follow_mounts(mecha)
	var elbow_world: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bone_LowerArm_L"))).origin
	_check(absf(mount.global_position.distance_to(elbow_world) - 0.5 * 1.3) < 0.01, "a re-placed mount is re-read as authored")
	display.release_mounts(mecha)
	_check(mount.position.is_equal_approx(Vector3(0.0, -0.5, 0.0)) and not mount.has_meta("_skin_authored"),
		"release puts the mount back on its pivot")

	# 6. Pivot frame hides; armour (it rides the bones) and mounts stay.
	var frame_mesh := Node3D.new()
	frame_mesh.name = "FrameMesh"
	(pivots["ArmLeft"] as Node3D).add_child(frame_mesh)
	var armor_mesh := Node3D.new()
	armor_mesh.name = "ArmorMesh"
	(pivots["LegRight/ShinRight"] as Node3D).add_child(armor_mesh)
	AttackRigDisplayScript.hide_pivot_visuals(mecha)
	_check(not frame_mesh.visible, "pivot frame meshes hide")
	_check(armor_mesh.visible, "pivot armour stays visible (it follows the bones)")
	_check(mount.visible, "weapon mount stays visible")

	# 7. Lost sections.
	var hidden := {"arm_left": true}
	display.sync_sections(func(s): return bool(hidden.get(s, false)), ALL_SECTIONS_TEST)
	var arm_l := _find_mesh(display, "Arm_L_")
	var arm_r := _find_mesh(display, "Arm_R_")
	_check(arm_l != null and not arm_l.visible, "lost left arm hides Arm_L_ meshes")
	_check(arm_r != null and arm_r.visible, "right arm stays visible")
	hidden = {"body": true}
	display.sync_sections(func(s): return bool(hidden.get(s, false)), ALL_SECTIONS_TEST)
	var body_mesh := _find_mesh(display, "Body")
	_check(body_mesh != null and not body_mesh.visible and not arm_r.visible, "lost body hides the whole model")

	_finish()


## 4c. The pelvis (Bone_Hip) turns with the legs: its skinned collar brackets/pins, the bridges they
## hold, and the pelvis shell are one rigid unit; the spine counter-rotates so the chest keeps its aim.
func _check_pelvis_turns_with_legs(display, sk: Skeleton3D, mecha: Node3D, joints: Dictionary, pivots: Dictionary, anim) -> void:
	var mech_up: Vector3 = mecha.global_transform.basis.orthonormalized() * Vector3.UP
	var yaw_w := Basis(mech_up, deg_to_rad(90.0))
	var tracked := ["Bone_Hip", "Bone.003.L", "Bone.003.R", "Bone.008.L", "Bone.008.R", "Bone_Thigh_L", "Bone_Thigh_R"]
	anim._apply_leg_yaw(0.0)
	display.show_pivot_pose(mecha, joints)
	var hip_rest: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bone_Hip"))
	var rest_w := {}
	for b in tracked:
		rest_w[b] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b))
	var torso_fwd_rest: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bone_Torso"))).basis.orthonormalized() * Vector3.FORWARD
	var torso_o_rest := _bone_world(sk, "Bone_Torso")
	anim._apply_leg_yaw(deg_to_rad(90.0))
	display.show_pivot_pose(mecha, joints)
	# (a) Bone_Hip itself turns by the leg yaw about its own origin (pelvis, brackets, pins skin to it).
	var hip_now: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bone_Hip"))
	_check(hip_now.origin.distance_to(hip_rest.origin) < 0.01, "hip origin stays put under the waist swing")
	var want_basis: Basis = yaw_w * hip_rest.basis.orthonormalized()
	var basis_err: float = (hip_now.basis.orthonormalized() * Vector3.FORWARD).angle_to(want_basis * Vector3.FORWARD)
	_check(basis_err < 0.02 and (hip_now.basis.orthonormalized() * Vector3.RIGHT).angle_to(want_basis * Vector3.RIGHT) < 0.02,
		"pelvis bone turns with the legs (err %.3f rad)" % basis_err)
	# The collar brackets and pins hang under a BoneAttachment3D bound to Bone_Hip, so they turn with that bone.
	var meshes_ok := true
	for prefix in ["Leg_L_hip_bridge_collar_bracket", "Leg_R_hip_bridge_collar_bracket", "Leg_L_hip_bridge_collar_pin", "Leg_R_hip_bridge_collar_pin"]:
		var mi := _find_mesh(display, prefix)
		meshes_ok = meshes_ok and mi != null
	_check(meshes_ok, "collar brackets and pins exist on the model (they follow Bone_Hip)")
	# Where the collar meshes hang under a BoneAttachment3D, that attachment must be bound to Bone_Hip.
	var bound_ok := true
	var attached := 0
	for prefix in ["Leg_L_hip_bridge_collar_bracket", "Leg_R_hip_bridge_collar_bracket", "Leg_L_hip_bridge_collar_pin", "Leg_R_hip_bridge_collar_pin"]:
		var node: Node = _find_mesh(display, prefix)
		while node != null and node != display and not (node is BoneAttachment3D):
			node = node.get_parent()
		if node is BoneAttachment3D:
			attached += 1
			bound_ok = bound_ok and (node as BoneAttachment3D).bone_name == "Bone_Hip"
	print("collar meshes under a BoneAttachment3D: ", attached)
	_check(attached == 4 and bound_ok, "all 4 collar bracket/pin meshes sit under a BoneAttachment3D bound to Bone_Hip")
	# (b) Bridge inner ends stay attached to the hip: distance hip -> bridge bone is unchanged.
	for b in ["Bone.003.L", "Bone.003.R", "Bone.008.L", "Bone.008.R"]:
		var d0: float = (rest_w[b] as Transform3D).origin.distance_to(hip_rest.origin)
		var d1: float = _bone_world(sk, b).distance_to(hip_now.origin)
		var rel0: Vector3 = hip_rest.basis.orthonormalized().inverse() * ((rest_w[b] as Transform3D).origin - hip_rest.origin)
		var rel1: Vector3 = hip_now.basis.orthonormalized().inverse() * (_bone_world(sk, b) - hip_now.origin)
		_check(absf(d0 - d1) < 0.02 and rel0.distance_to(rel1) < 0.02,
			"%s stays attached to the pelvis frame (gap %.3f)" % [b, rel0.distance_to(rel1)])
	# (c) The torso keeps its aim and place.
	var torso_fwd: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bone_Torso"))).basis.orthonormalized() * Vector3.FORWARD
	_check(torso_fwd.angle_to(torso_fwd_rest) < 0.02, "torso keeps its aim at 90 degree yaw (%.3f rad)" % torso_fwd.angle_to(torso_fwd_rest))
	_check(_bone_world(sk, "Bone_Torso").distance_to(torso_o_rest) < 0.01, "torso stays in place at 90 degree yaw")
	# (d) Zero yaw restores everything.
	anim._apply_leg_yaw(0.0)
	display.show_pivot_pose(mecha, joints)
	var back := true
	for b in tracked:
		var t: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b))
		back = back and t.origin.distance_to((rest_w[b] as Transform3D).origin) < 0.01 \
				and t.basis.orthonormalized().get_rotation_quaternion().angle_to((rest_w[b] as Transform3D).basis.orthonormalized().get_rotation_quaternion()) < 0.01
	_check(back, "zero yaw restores the pelvis and lower-body bones")


func _finish() -> void:
	print("SKIN_FRAME SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _seg_world(sk: Skeleton3D, a: String, b: String) -> Vector3:
	var pa: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(a))).origin
	var pb: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b))).origin
	return (pb - pa).normalized()


func _find_mesh(n: Node, prefix: String) -> MeshInstance3D:
	for c in n.get_children():
		if c is MeshInstance3D and String(c.name).begins_with(prefix):
			return c
		var f := _find_mesh(c, prefix)
		if f != null:
			return f
	return null


func _bone_world(sk: Skeleton3D, bone: String) -> Vector3:
	return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone))).origin
