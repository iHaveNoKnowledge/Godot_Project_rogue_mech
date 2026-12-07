extends Node
## HEAVY SWING POSE VERIFY — during a melee swing, a pivot-drawn Heavy frame turns with the attack clip's
## bones, and its joints stay connected.
##  1. The swing does not show the skinned model for an all-Heavy mech.
##  2. Each frame turns with its bone's turn from rest (worst error under 0.5 deg).
##  3. Child frames start at their parent joints (the chain is connected).

const MechaActionAnimatorScript := preload("res://scripts/mecha/mecha_action_animator.gd")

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
		print("HEAVY_SWING OK: " + name)
	else:
		_fails += 1
		printerr("HEAVY_SWING FAIL: " + name)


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
	MechaActionAnimatorScript.use_retargeted_attack = true
	var ao: Node = anim.get("action_animator")
	ao.call("play_action", "Mech_Attack1_L", 1.0, 0.06, 0.14)
	var rig_seen := false
	var worst := 0.0
	var gap := 0.0
	var scale := mecha.global_transform.basis.get_scale().y
	for i in 40:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
		if i < 15:
			continue
		rig_seen = rig_seen or bool(display.call("is_showing"))
		var rig: Skeleton3D = display.call("get_skeleton")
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
			worst = maxf(worst, rad_to_deg(carried.angle_to(turn)))
		for pair in [["ArmLeft/FrameMesh", "ArmLeft/ForearmLeft", "ArmLeft/ForearmLeft/FrameMesh"],
				["LegLeft/FrameMesh", "LegLeft/ShinLeft", "LegLeft/ShinLeft/FrameMesh"]]:
			var parent := mecha.get_node(String(pair[0])) as Node3D
			var joint := mecha.get_node(String(pair[1])) as Node3D
			var child := mecha.get_node(String(pair[2])) as Node3D
			var expected := parent.global_position + parent.global_transform.basis.orthonormalized() * (joint.position * scale)
			gap = maxf(gap, child.global_position.distance_to(expected))

	_check(not rig_seen, "the skinned model stays hidden for an all-Heavy mech")
	_check(worst < 0.5, "each frame turns with the attack clip's bone (worst %.3f deg)" % worst)
	_check(gap < 0.01, "child frames start at their parent joints (worst gap %.4f m)" % gap)
	mecha.queue_free()
	await get_tree().process_frame
	print("HEAVY_SWING SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
