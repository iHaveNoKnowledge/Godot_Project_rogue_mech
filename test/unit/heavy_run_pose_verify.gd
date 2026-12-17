extends Node
## HEAVY SWING POSE VERIFY — during a melee swing, a pivot-drawn frame turns with the attack clip's
## bones, and its joints stay connected. Same for a mixed mech: its pivot-drawn sections turn like the
## skinned Standard sections next to them (the torso turns, it does not only lean).
##  1. The swing does not show the skinned model for an all-Heavy mech.
##  2. Each frame turns with its bone's turn from rest (worst error under 0.5 deg).
##  3. Child frames start at their parent joints (the chain is connected).
##  4. Mixed mechs (Heavy upper body on Standard legs, Standard upper body on Heavy legs): the skinned
##     model shows, and each pivot-drawn frame turns with its bone.

const MechaActionAnimatorScript := preload("res://scripts/mecha/mecha_action_animator.gd")
const AttackRigDisplayScript := preload("res://scripts/mecha/attack_rig_display.gd")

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


## Slots in `heavy_slots` wear the Heavy frame ("04"), the others the Standard frame ("01").
func _spawn(heavy_slots: Array) -> CharacterBody3D:
	var mecha: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().process_frame
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var suffix := "04" if heavy_slots.has(slot) else "01"
		var fid := "frame_%s_%s" % [slot, suffix]
		if slot == "leg":
			fid = "frame_leg_left_%s" % suffix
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
	return mecha


## Plays one swing and returns [rig shown, worst turn error in deg, worst joint gap in m, pivot-drawn
## rows measured]. Only pivot-drawn rows are measured; skinned sections are drawn by the model.
func _swing(mecha: CharacterBody3D) -> Array:
	var anim: Node = mecha.get_node("MechaAnimation")
	var display: Node = anim.get("attack_display")
	MechaActionAnimatorScript.use_retargeted_attack = true
	var ao: Node = anim.get("action_animator")
	ao.call("play_action", "Mech_Attack1_L", 1.0, 0.06, 0.14)
	var skinned: Array = AttackRigDisplayScript.skinned_sections_of(mecha)
	var rows: Array = []
	for row in CARRIED:
		if not skinned.has(AttackRigDisplayScript.section_of_pivot(String(row[0]))):
			rows.append(row)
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
		for row in rows:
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
			if skinned.has(AttackRigDisplayScript.section_of_pivot(String(pair[1]))):
				continue
			var parent := mecha.get_node(String(pair[0])) as Node3D
			var joint := mecha.get_node(String(pair[1])) as Node3D
			var child := mecha.get_node(String(pair[2])) as Node3D
			var expected := parent.global_position + parent.global_transform.basis.orthonormalized() * (joint.position * scale)
			gap = maxf(gap, child.global_position.distance_to(expected))
	return [rig_seen, worst, gap, rows.size()]


func _ready() -> void:
	# No frame type ships a skinned model since ADR 0008; the display still supports one, so register it here.
	FrameVariantData.skinned_model_by_frame_type["Standard Frame"] = "res://scenes/mecha/animations/innerframe_attack_clips.glb"
	await get_tree().process_frame
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	add_child(ground)

	var mecha: CharacterBody3D = await _spawn(GlobalData.MECHA_SLOTS)
	var r: Array = await _swing(mecha)
	_check(not bool(r[0]), "the skinned model stays hidden for an all-Heavy mech")
	_check(float(r[1]) < 0.5, "each frame turns with the attack clip's bone (worst %.3f deg)" % float(r[1]))
	_check(float(r[2]) < 0.01, "child frames start at their parent joints (worst gap %.4f m)" % float(r[2]))
	mecha.queue_free()
	await get_tree().process_frame

	var mixes := [
		["Heavy body, head and arms on Standard legs", ["body", "head", "arm_left", "arm_right"]],
		["Standard upper body on Heavy legs", ["leg"]],
	]
	for mix in mixes:
		mecha = await _spawn(mix[1])
		r = await _swing(mecha)
		_check(bool(r[0]), "%s: the skinned sections still show" % mix[0])
		_check(int(r[3]) > 0 and float(r[1]) < 0.5,
			"%s: each pivot-drawn frame turns with its bone (%d frames, worst %.3f deg)" % [mix[0], int(r[3]), float(r[1])])
		_check(float(r[2]) < 0.01, "%s: child frames start at their parent joints (worst gap %.4f m)" % [mix[0], float(r[2])])
		mecha.queue_free()
		await get_tree().process_frame

	print("HEAVY_SWING SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
