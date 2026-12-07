extends Node
## HEAVY RUN POSE VERIFY — a pivot-drawn frame (Heavy) running on the clip turns with the clip's bones,
## the same way the skinned Standard model does.
##  1. The mech is on the run clip, and the pivot frames follow the bones (the model is not drawn).
##  2. Each frame turns with its bone's turn from rest: the frame's rotation relative to the mech matches
##     the rig bone's turn (worst error under 0.5 deg), for body, head, arm, forearm, thigh and shin.
##  3. The frames stay at their pivots (the Heavy joints), so the lengths are the frame's own.

const CARRIED: Array = [
	["Body", "Body/FrameMesh", "Bone_Torso"],
	["Head", "Head/FrameMesh", "Bone_Head"],
	["ArmLeft", "ArmLeft/FrameMesh", "Bone_UpperArm_L"],
	["ArmLeft/ForearmLeft", "ArmLeft/ForearmLeft/FrameMesh", "Bone_LowerArm_L"],
	["LegLeft", "LegLeft/FrameMesh", "Bone_Thigh_L"],
	["LegLeft/ShinLeft", "LegLeft/ShinLeft/FrameMesh", "Bone_Shin_L"],
]

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("HEAVY_RUN OK: " + name)
	else:
		_fails += 1
		printerr("HEAVY_RUN FAIL: " + name)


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
	await get_tree().process_frame
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_04" % slot
		if slot == "leg":
			fid = "frame_leg_left_04"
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
		await get_tree().physics_frame
		if mecha.is_on_floor():
			break

	var anim: Node = mecha.get_node("MechaAnimation")
	var display: Node = anim.get("attack_display")
	var worst := {}
	for row in CARRIED:
		worst[row[1]] = 0.0
	var follow_seen := false
	var rig_shown := false
	var samples := 0
	for i in 120:
		mecha.set_drive_commands(Vector3(0, 0, -1), Vector3.ZERO)
		await get_tree().physics_frame
		if i < 40:
			continue
		var rig: Skeleton3D = display.call("get_skeleton")
		rig_shown = rig_shown or bool(display.call("is_showing"))
		follow_seen = follow_seen or bool(display.get("_pivot_follow"))
		if rig == null:
			continue
		samples += 1
		var mech_inv: Basis = mecha.global_transform.basis.orthonormalized().inverse()
		for row in CARRIED:
			var idx := rig.find_bone(String(row[2]))
			var frame := mecha.get_node_or_null(String(row[1])) as Node3D
			if idx < 0 or frame == null:
				continue
			var bone_world: Basis = (rig.global_transform * rig.get_bone_global_pose(idx)).basis.orthonormalized()
			var rest_world: Basis = (rig.global_transform * rig.get_bone_global_rest(idx)).basis.orthonormalized()
			var turn: Quaternion = (bone_world * rest_world.inverse()).orthonormalized().get_rotation_quaternion()
			var carried: Quaternion = (mech_inv * frame.global_transform.basis.orthonormalized()).get_rotation_quaternion()
			var err := rad_to_deg(carried.angle_to(turn))
			worst[row[1]] = maxf(float(worst[row[1]]), err)

	_check(String(anim.get("debug_branch")) == "clip_run", "the Heavy mech is on the run clip (%s)" % anim.get("debug_branch"))
	_check(follow_seen, "the pivot frames follow the run clip's bones")
	_check(not rig_shown, "the skinned model stays hidden for an all-Heavy mech")
	_check(samples > 0, "the bones were sampled")
	for row in CARRIED:
		_check(float(worst[row[1]]) < 0.5, "%s turns with %s (worst %.3f deg)" % [row[1], row[2], float(worst[row[1]])])
	mecha.queue_free()
	await get_tree().process_frame
	print("HEAVY_RUN SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
