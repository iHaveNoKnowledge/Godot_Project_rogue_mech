extends Node
## AUTHORED RUN ARMS VERIFY — while running, the skinned model's arms move exactly as the run clip
## has them (the pivot round trip cannot carry an arm's twist, forearm and hand).
##  1. arms_still_owned: an arm is the clip's only while neither of its pivots moved after the clip.
##  2. step_arm_weight eases toward 1 (owned) or 0 (taken by aim/handling/shield) and clamps.
##  3. Display: weight 1 copies the clip's arm chain (collar to fingers) exactly, relative to the
##     torso; weight 0 leaves the pivot pose; weight 0.5 lands between the two.
##  4. In game: a mech running with free hands reaches weight 1 on both arms and its skinned arms
##     match the run clip within half a degree.
##  5. Every arm part moves the same: the arm and forearm PIVOTS (which carry pivot-drawn arms of any
##     frame type) turn exactly as the clip's upper-arm and lower-arm bones, twist included.
##  6. Gunpla sockets: while the body leans and bobs, each arm pivot stays on its body shoulder socket
##     and the head on the neck socket.

const MechaAnimationScript := preload("res://scripts/mecha/mecha_animation.gd")
const ARM_BONES: Array = ["Bone_Collar_L", "Bone_UpperArm_L", "Bone_LowerArm_L", "Bone_Hand_L",
	"Bone_Collar_R", "Bone_UpperArm_R", "Bone_LowerArm_R", "Bone_Hand_R"]

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("AUTH_ARMS OK: " + name)
	else:
		_fails += 1
		printerr("AUTH_ARMS FAIL: " + name)


func _ready() -> void:
	# No frame type ships a skinned model since ADR 0008; the display still supports one, so register it here.
	FrameVariantData.skinned_model_by_frame_type["Standard Frame"] = "res://scenes/mecha/animations/innerframe_attack_clips.glb"
	await get_tree().process_frame

	# 1. Ownership.
	var t := Transform3D.IDENTITY
	var before := {"arm_left": t, "forearm_left": t, "arm_right": t, "forearm_right": t}
	var same: Dictionary = MechaAnimationScript.arms_still_owned(before, before.duplicate())
	_check(same["left"] and same["right"], "untouched pivots: both arms stay the clip's")
	var moved := before.duplicate()
	moved["forearm_left"] = t.rotated(Vector3.RIGHT, 0.2)
	var after_move: Dictionary = MechaAnimationScript.arms_still_owned(before, moved)
	_check(not after_move["left"] and after_move["right"], "aim moving the left forearm takes only the left arm")
	var missing := before.duplicate()
	missing.erase("arm_right")
	_check(not MechaAnimationScript.arms_still_owned(before, missing)["right"], "a missing pivot is never owned")

	# 2. Weight easing.
	var w: float = MechaAnimationScript.step_arm_weight(0.0, true, 0.1)
	_check(is_equal_approx(w, 0.6), "weight eases in at 6/s (0.1 s -> %.2f)" % w)
	_check(is_equal_approx(MechaAnimationScript.step_arm_weight(0.9, true, 0.1), 1.0), "weight clamps at 1")
	_check(is_equal_approx(MechaAnimationScript.step_arm_weight(0.3, false, 0.1), 0.0), "weight eases out and clamps at 0")

	# 3. Display copy (real mech, frozen; the clip is sampled by hand).
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	mecha.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(mecha)
	await get_tree().process_frame
	await get_tree().process_frame
	var anim: Node = mecha.get_node("MechaAnimation")
	var rt: Node = anim.get("clip_retarget")
	var display: Node = anim.get("attack_display")
	_check(rt != null and display != null, "mech has a clip retarget and a skinned display")
	if rt == null or display == null:
		_finish()
		return
	var joints: Dictionary = anim.call("_build_joints_dict")
	var body_y: float = (anim.get("_original_body_pos") as Vector3).y
	rt.call("sample_clip_at", MechaRig.CLIP_RUN, 0.25, joints, body_y)
	var src: Skeleton3D = rt.get("skeleton")
	var rig: Skeleton3D = display.call("get_skeleton")
	_check(src != null and rig != null, "clip and rig skeletons present")
	if src == null or rig == null:
		_finish()
		return

	display.call("set_authored_arms", src, 1.0, 1.0)
	display.call("show_pivot_pose", mecha, joints)
	var err_full := _worst_arm_error(rig, src)
	_check(err_full < 0.1, "weight 1: arm chain matches the clip relative to the torso (worst %.3f deg)" % err_full)

	display.call("set_authored_arms", null, 0.0, 0.0)
	display.call("show_pivot_pose", mecha, joints)
	var err_pivot := _worst_arm_error(rig, src)
	_check(err_pivot > 5.0, "weight 0: the pivot pose is left as it was (differs from the clip by %.1f deg)" % err_pivot)

	display.call("set_authored_arms", src, 0.5, 0.5)
	display.call("show_pivot_pose", mecha, joints)
	var err_half := _worst_arm_error(rig, src)
	_check(err_half > err_full and err_half < err_pivot, "weight 0.5 lands between pivot and clip (%.1f deg)" % err_half)
	display.call("set_authored_arms", null, 0.0, 0.0)
	mecha.queue_free()
	await get_tree().process_frame

	# 4. In game: a running mech with free hands.
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	add_child(ground)
	var runner: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(runner)
	for i in 90:
		await get_tree().physics_frame
		if runner.is_on_floor():
			break
	var wm := runner.get_node_or_null("WeaponManager")
	if wm != null:
		wm.set("left_hand", null)
		wm.set("right_hand", null)
	var run_anim: Node = runner.get_node("MechaAnimation")
	var run_display: Node = run_anim.get("attack_display")
	var worst := 0.0
	for i in 120:
		runner.set_drive_commands(Vector3(0, 0, -1), Vector3.ZERO)
		await get_tree().physics_frame
		if i >= 40:
			worst = maxf(worst, _worst_arm_error(run_display.call("get_skeleton"), run_anim.get("clip_retarget").get("skeleton")))
	var weights: Dictionary = run_anim.get("_authored_arm_w")
	_check(String(run_anim.get("debug_branch")) == "clip_run", "running mech is on the run clip (%s)" % run_anim.get("debug_branch"))
	_check(is_equal_approx(float(weights["left"]), 1.0) and is_equal_approx(float(weights["right"]), 1.0),
		"free hands: both arms reach weight 1 (%s)" % str(weights))
	_check(worst < 0.5, "running skinned arms match the clip (worst %.3f deg over 80 frames)" % worst)

	# 5 + 6. Pivots follow the clip exactly and stay on the body sockets.
	var rt2: Node = run_anim.get("clip_retarget")
	var worst_pivot := 0.0
	var worst_socket := 0.0
	var max_lean := 0.0
	var body := runner.get_node("Body") as Node3D
	for i in 60:
		runner.set_drive_commands(Vector3(0, 0, -1), Vector3.ZERO)
		await get_tree().physics_frame
		for side in [["ArmLeft", "ArmLeft/ForearmLeft", "Bone_UpperArm_L", "Bone_LowerArm_L"],
				["ArmRight", "ArmRight/ForearmRight", "Bone_UpperArm_R", "Bone_LowerArm_R"]]:
			var arm_q := (runner.get_node(String(side[0])) as Node3D).quaternion
			var fore_q := (runner.get_node(String(side[1])) as Node3D).quaternion
			var up_d: Basis = rt2.call("_bone_delta", String(side[2]))
			var lo_d: Basis = rt2.call("_bone_delta", String(side[3]))
			worst_pivot = maxf(worst_pivot, rad_to_deg(arm_q.angle_to(up_d.get_rotation_quaternion())))
			worst_pivot = maxf(worst_pivot, rad_to_deg(fore_q.angle_to((up_d.inverse() * lo_d).get_rotation_quaternion())))
		for pair in [["ArmLeft", "Socket_Shoulder_L"], ["ArmRight", "Socket_Shoulder_R"], ["Head", "Socket_Neck"]]:
			var limb := runner.get_node(String(pair[0])) as Node3D
			var sock := body.get_node(String(pair[1])) as Node3D
			worst_socket = maxf(worst_socket, limb.global_position.distance_to(sock.global_position))
		max_lean = maxf(max_lean, rad_to_deg(body.quaternion.angle_to(Quaternion.IDENTITY)))
	_check(worst_pivot < 0.5, "arm and forearm pivots turn exactly as the clip bones (worst %.3f deg)" % worst_pivot)
	_check(max_lean > 5.0, "the body leans while running (max %.1f deg), so the socket check means something" % max_lean)
	_check(worst_socket < 0.001, "arms and head stay on the body sockets (worst %.5f m)" % worst_socket)
	_finish()


## Worst rotation difference over the arm bones, each measured relative to its own skeleton's torso.
func _worst_arm_error(a: Skeleton3D, b: Skeleton3D) -> float:
	var worst := 0.0
	var at := a.get_bone_global_pose(a.find_bone("Bone_Torso")).basis.orthonormalized().inverse()
	var bt := b.get_bone_global_pose(b.find_bone("Bone_Torso")).basis.orthonormalized().inverse()
	for n in ARM_BONES:
		var ai := a.find_bone(String(n))
		var bi := b.find_bone(String(n))
		if ai < 0 or bi < 0:
			return 999.0
		var aq := (at * a.get_bone_global_pose(ai).basis.orthonormalized()).get_rotation_quaternion()
		var bq := (bt * b.get_bone_global_pose(bi).basis.orthonormalized()).get_rotation_quaternion()
		worst = maxf(worst, rad_to_deg(aq.angle_to(bq)))
	return worst


func _finish() -> void:
	print("AUTH_ARMS SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
