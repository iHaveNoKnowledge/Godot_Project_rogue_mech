extends Node
## HEAVY FRAME FIXES VERIFY — four problems seen in game with an all-Heavy mech.
##  1. Kneel (pilot out): the kneeling knee and the planted foot both touch the ground.
##  2. Heavy hands carry the Standard articulated hand (palm, 4 fingers, thumb) at the model's wrist, the
##     procedural arm (Valkyrion; Standard's until it got its model) still builds the same hand, and the Standard
##     model arm carries its own hand (four fingers and a thumb) instead.
##  3. A swing never hides a pivot-drawn mech: sockets and frame meshes stay, the skinned rig stays
##     hidden and the arm pivot carries the clip pose.
##  4. Pelvis (Leg Unit): waist and hip sockets on the shared joint layout (4.251 and 3.751, ADR 0008), the hips on its
##     flanks (x 0.74); the torso clears the hip joints by its own shape. When the legs turn away from the
##     body, the pelvis turns with them and the hips stay on its sockets.

const MechaActionAnimatorScript := preload("res://scripts/mecha/mecha_action_animator.gd")
## Horizontal reach (mech-local metres) around a hip joint inside which the torso must stay above the joint:
## the hip ball (0.2) and the thigh's hip housing around it.
const HIP_REACH := 0.4

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("HEAVY_FIX OK: " + name)
	else:
		_fails += 1
		printerr("HEAVY_FIX FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	add_child(ground)

	# 2b. The procedural arm (the Valkyrion arm, which has no model; the Standard arm had it until it got its model)
	# still builds the same hand.
	var std := await _spawn("frame_body_02", "frame_leg_left_02", "frame_arm_left_02", "frame_arm_right_02")
	_check(std.get_node_or_null("ArmLeft/ForearmLeft/FrameMesh/HandFinger1") != null
		and std.get_node_or_null("ArmLeft/ForearmLeft/FrameMesh/HandThumb") != null,
		"the procedural arm still builds its fingers and thumb")
	var std_finger := std.get_node_or_null("ArmLeft/ForearmLeft/FrameMesh/HandFinger1") as Node3D
	_check(std_finger != null and std_finger.position.is_equal_approx(Vector3(-0.066 * ArmLength.ARM_WIDTH, -0.76 - ArmLength.LOWER_ADD, -0.035 * ArmLength.ARM_WIDTH)),
		"the procedural finger keeps its place")
	std.queue_free()
	await get_tree().physics_frame
	# 2c. The Standard model arm carries its own hand (the owner's hand-made hand, tools/frames/standard_hand.py): four
	# fingers and a thumb, and no procedural hand (standard_hand_verify pins the rest).
	var std_model := await _spawn("frame_body_01", "frame_leg_left_01", "frame_arm_left_01", "frame_arm_right_01")
	var std_hand := std_model.get_node_or_null("ArmLeft/ForearmLeft/FrameMesh/hand_L") as Node3D
	var std_fingers := 0
	if std_hand != null:
		for f in ["index", "middle", "ring", "pinky"]:
			if std_hand.get_node_or_null("hand_%s_1_L/hand_%s_2_L" % [f, f]) != null:
				std_fingers += 1
	_check(std_fingers == 4 and std_hand.get_node_or_null("hand_thumb_1_L/hand_thumb_2_L") != null
		and std_model.get_node_or_null("ArmLeft/ForearmLeft/FrameMesh/ManipulatorHand") == null,
		"the Standard model hand is its own, with four fingers and a thumb (%d)" % std_fingers)
	std_model.queue_free()
	await get_tree().physics_frame

	var mecha := await _spawn("frame_body_04", "frame_leg_left_04", "frame_arm_left_04", "frame_arm_right_04")
	var anim: Node = mecha.get_node("MechaAnimation")

	# 4. Pelvis sockets.
	var waist := mecha.get_node("LegUnit/Socket_Waist") as Node3D
	var hip_l := mecha.get_node("LegUnit/Socket_Hip_L") as Node3D
	_check(absf(waist.position.y - 4.251) < 0.005 and absf(hip_l.position.y - 3.751) < 0.005 and absf(hip_l.position.x + 0.74) < 0.005,
		"pelvis: waist socket (%.3f) and hips on its flanks (%.3f, x %.2f) on the shared layout" % [waist.position.y, hip_l.position.y, hip_l.position.x])
	# The rest height comes from the waist socket; standing, the grounding lowers the whole pelvis from it.
	_check(absf((mecha.get_node("MechaAnimation").get("_original_body_pos") as Vector3).y - 5.091) < 0.005,
		"the body's rest rides the waist socket (5.091)")
	# The torso's lowest geometry over the hip joints (mech-local) clears the hip joints' tops (hip height +
	# 0.2 ball radius). On the shared layout the body sits just above the hips, so this is measured on the
	# torso's vertices within HIP_REACH of a hip joint (not its bounding box, and not the hatch hanging open in
	# front of the mech).
	var inv := mecha.global_transform.affine_inverse()
	var hips: Array = []
	for h in [hip_l, mecha.get_node("LegUnit/Socket_Hip_R") as Node3D]:
		hips.append(inv * (h as Node3D).global_position)
	var body_low := INF
	for mi in mecha.get_node("Body/FrameMesh").find_children("*", "MeshInstance3D", true, false):
		var mesh := mi as MeshInstance3D
		if not mesh.is_visible_in_tree() or mesh.mesh == null:
			continue
		var xf: Transform3D = inv * mesh.global_transform
		for v in mesh.mesh.get_faces():
			var p: Vector3 = xf * v
			for hp in hips:
				if Vector2(p.x - (hp as Vector3).x, p.z - (hp as Vector3).z).length() <= HIP_REACH:
					body_low = minf(body_low, p.y)
	# Measured where the hip joint is now (the grounding moves the hips and the torso together).
	var hip_top: float = (inv * hip_l.global_position).y + 0.2
	_check(body_low > hip_top, "the torso clears the hip joints (lowest over the hips %.3f, hip top %.3f)" % [body_low, hip_top])

	# 2a. Heavy hands.
	var hand := mecha.get_node_or_null("ArmLeft/ForearmLeft/FrameMesh/ManipulatorHand") as Node3D
	var fingers := 0
	if hand != null:
		for i in range(1, 5):
			if hand.get_node_or_null("HandFinger%d" % i) != null:
				fingers += 1
	_check(fingers == 4 and hand.get_node_or_null("HandThumb") != null, "Heavy hand has four fingers and a thumb (%d)" % fingers)
	_check(mecha.get_node_or_null("ArmRight/ForearmRight/FrameMesh/ManipulatorHand/HandThumb") != null, "the right Heavy hand too")
	if hand != null:
		var palm := hand.get_node("HandPalm") as MeshInstance3D
		var palm_top: float = hand.position.y + (palm.position.y + palm.get_aabb().end.y) * hand.scale.y
		_check(absf(palm_top - (-0.465 - ArmLength.LOWER_ADD)) < 0.01, "the palm meets the wrist cuff (%.3f)" % palm_top)

	# 4b. Legs turned from the body (the hip yaw MechaLegsFacing gives a player running sideways):
	# the pelvis turns with them and the hips stay on its sockets, while the body keeps the root yaw.
	var worst_hip := 0.0
	var worst_yaw_err := 0.0
	var unit := mecha.get_node("LegUnit") as Node3D
	var body_yaw := (mecha.get_node("Body") as Node3D).global_rotation.y
	for yaw in [0.6, -0.9, 1.4, 0.0]:
		for i in 4:
			mecha.set_drive_commands(Vector3(0, 0, -1), Vector3.ZERO)
			await get_tree().physics_frame
			anim.call("_apply_leg_yaw", float(yaw))
			worst_yaw_err = maxf(worst_yaw_err, absf(unit.rotation.y - float(yaw)))
			for pair in [["LegLeft", "LegUnit/Socket_Hip_L"], ["LegRight", "LegUnit/Socket_Hip_R"]]:
				var leg := mecha.get_node(String(pair[0])) as Node3D
				var sock := mecha.get_node(String(pair[1])) as Node3D
				var d := leg.global_position - sock.global_position
				worst_hip = maxf(worst_hip, Vector2(d.x, d.z).length())
	_check(worst_yaw_err < 0.001, "the pelvis turns with the legs (worst %.4f rad)" % worst_yaw_err)
	_check(worst_hip < 0.001, "each hip stays on its pelvis socket while turned (worst %.4f)" % worst_hip)
	_check(absf(wrapf((mecha.get_node("Body") as Node3D).global_rotation.y - body_yaw, -PI, PI)) < 0.2,
		"the body does not turn with the legs")
	for i in 60:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame

	# 3. Swing on an all-Heavy mech.
	var ao: Node = anim.get("action_animator")
	MechaActionAnimatorScript.use_retargeted_attack = true
	var arm := mecha.get_node("ArmLeft") as Node3D
	var arm_before := arm.quaternion
	ao.call("play_action", "Mech_Attack1_L", 1.0, 0.06, 0.14)
	var all_shown := true
	var rig_seen := false
	var max_arm := 0.0
	for i in 20:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
		for path in ["Body", "Head", "ArmLeft", "ArmRight", "LegLeft", "LegRight", "Body/FrameMesh", "ArmLeft/FrameMesh", "LegLeft/FrameMesh"]:
			var n := mecha.get_node_or_null(path) as Node3D
			if n != null and not n.is_visible_in_tree():
				all_shown = false
		if anim.get("attack_display") != null and anim.get("attack_display").call("is_showing"):
			rig_seen = true
		max_arm = maxf(max_arm, arm.quaternion.angle_to(arm_before))
	_check(all_shown, "swing: every Heavy section stays drawn")
	_check(not rig_seen, "swing: the skinned Standard model never stands in for the Heavy mech")
	_check(max_arm > 0.2, "swing: the Heavy arm pivot swings (%.2f rad)" % max_arm)
	for i in 60:
		await get_tree().physics_frame

	# 1. Kneel on the ground: the kneeling (right) knee and the planted (left) foot.
	anim.call("set_kneeling", true)
	for i in 120:
		await get_tree().physics_frame
	var low_r := _lowest(mecha, ["LegRight"]) - mecha.global_position.y
	var low_l := _lowest(mecha, ["LegLeft"]) - mecha.global_position.y
	_check(absf(low_r) < 0.02 and absf(low_l) < 0.02,
		"kneeling Heavy: knee and planted foot on the ground (right %.3f, left %.3f m)" % [low_r, low_l])
	var pelvis_low := _lowest(mecha, ["LegUnit"])
	_check(pelvis_low > mecha.global_position.y, "the pelvis stays above the floor while kneeling (%.3f)" % (pelvis_low - mecha.global_position.y))
	_finish()


func _spawn(body_id: String, leg_id: String, arm_l_id: String, arm_r_id: String) -> CharacterBody3D:
	var mecha: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().process_frame
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_01" % slot
		match slot:
			"body": fid = body_id
			"leg": fid = leg_id
			"arm_left": fid = arm_l_id
			"arm_right": fid = arm_r_id
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		loadout[slot] = {"frame": entry, "armor": null}
	mecha.get_node("PartMeshManager").call("refresh_from_loadout", loadout)
	var wm := mecha.get_node_or_null("WeaponManager")
	if wm != null:
		wm.set("left_hand", null)
		wm.set("right_hand", null)
	for i in 90:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
	return mecha


## Lowest world y of the visible meshes under the given nodes.
func _lowest(mecha: Node3D, roots: Array) -> float:
	var low := INF
	for r in roots:
		var root := mecha.get_node_or_null(String(r))
		if root == null:
			continue
		for m in root.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if not mi.is_visible_in_tree() or mi.mesh == null:
				continue
			var box := mi.get_aabb()
			for i in 8:
				var c: Vector3 = box.position + box.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)
				low = minf(low, (mi.global_transform * c).y)
	return low


func _finish() -> void:
	print("HEAVY_FIX SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
