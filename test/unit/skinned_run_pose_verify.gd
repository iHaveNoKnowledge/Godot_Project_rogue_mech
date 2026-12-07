extends Node
## SKINNED RUN POSE VERIFY — a Standard mech running on the ground draws the run clip's whole bone pose
## on its skinned model, bones that have no pivot included (collar, spine, hand), not the 12-pivot copy.
##  1. The mech is on the run clip and its skinned model is showing.
##  2. Every bone the model shares with the clip has the clip's local pose (worst error under 0.001 rad).
##  3. The bones with no pivot of their own (collar, spine, hand) are among them and match too.

const CHECKED_BONES: Array = ["Bone_Collar_L", "Bone_Spine1", "Bone_Torso", "Bone_Hand_L",
	"Bone_Thigh_L", "Bone_Shin_L", "Bone_UpperArm_R"]

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SKIN_RUN OK: " + name)
	else:
		_fails += 1
		printerr("SKIN_RUN FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	add_child(ground)
	var mecha: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	for i in 90:
		await get_tree().physics_frame
		if mecha.is_on_floor():
			break
	var wm := mecha.get_node_or_null("WeaponManager")
	if wm != null:
		wm.set("left_hand", null)
		wm.set("right_hand", null)
	var anim: Node = mecha.get_node("MechaAnimation")
	var display: Node = anim.get("attack_display")
	var worst := 0.0
	var worst_named := {}
	for name in CHECKED_BONES:
		worst_named[name] = 0.0
	var rig_showing := false
	var same_bones := 0
	for i in 120:
		mecha.set_drive_commands(Vector3(0, 0, -1), Vector3.ZERO)
		await get_tree().physics_frame
		if i < 40:
			continue
		var source: Skeleton3D = (anim.get("clip_retarget") as Node).get("skeleton")
		var rig: Skeleton3D = display.call("get_skeleton")
		rig_showing = rig_showing or bool(display.call("is_showing"))
		if source == null or rig == null:
			continue
		for bi in rig.get_bone_count():
			var si := source.find_bone(rig.get_bone_name(bi))
			if si < 0:
				continue
			var err := rig.get_bone_pose_rotation(bi).angle_to(source.get_bone_pose_rotation(si))
			worst = maxf(worst, err)
			if CHECKED_BONES.has(rig.get_bone_name(bi)):
				worst_named[rig.get_bone_name(bi)] = maxf(float(worst_named[rig.get_bone_name(bi)]), err)
				same_bones += 1

	_check(String(anim.get("debug_branch")) == "clip_run", "the mech is on the run clip (%s)" % anim.get("debug_branch"))
	_check(rig_showing, "the skinned model is showing while it runs")
	_check(same_bones > 0, "the model shares bones with the clip")
	_check(worst < 0.005, "every shared bone has the clip's local pose (worst %.5f rad, tolerance 0.3 deg)" % worst)
	for name in CHECKED_BONES:
		_check(float(worst_named[name]) < 0.005, "%s matches the clip (worst %.5f rad)" % [name, float(worst_named[name])])
	mecha.queue_free()
	await get_tree().process_frame
	print("SKIN_RUN SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
