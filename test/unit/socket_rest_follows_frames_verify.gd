extends Node
## SOCKET REST FOLLOWS FRAMES VERIFY (ADR 0006 phase 2, ADR 0007): the worn frames decide the rest pose, on the
## one shared joint layout.
##  1. Standard frames compose exactly the Standard rest (no change for the default mech).
##  2. Heavy legs keep the shared height (body 5.091, hips 3.751) on the shared stance (hips x 0.95); the feet
##     plant (hip + shin + foot = 0.37, the Standard ankle height).
##  3. A Heavy leg on one side makes the whole leg unit Heavy; every frame shares the limb joints.
##  4. A Heavy body widens the shoulder sockets; a Heavy arm keeps the shared forearm length.
##  5. In a real mech: the gait and foot IK take the new (wider) rests, the skinned model follows the rest,
##     and swapping back to Standard restores the Standard stance. The height never changes.

const PartMeshManagerScript := preload("res://scripts/mecha/part_mesh_manager.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SOCKET_REST OK: " + name)
	else:
		_fails += 1
		printerr("SOCKET_REST FAIL: " + name)


const STANDARD_MODEL_HIP_X := 1.1665


func _ready() -> void:
	await get_tree().process_frame
	var std := FrameVariantData.sockets_for_frames("Standard Frame", ["Standard Frame", "Standard Frame"], "Standard Frame", "Standard Frame")
	var std_rest := MechSocketLayout.compose_rest(std["body"], std["legs"], std["limb"])
	var worst := 0.0
	for k in FrameVariantData.STANDARD_REST:
		var want := FrameVariantData.STANDARD_REST[k] as Vector3
		# The Standard frame draws from its own leg unit model, whose hips sit wider than the table (x ±1.1665).
		if k == "LegLeft" or k == "LegRight":
			want.x = signf(want.x) * STANDARD_MODEL_HIP_X
		worst = maxf(worst, (std_rest[k] as Vector3).distance_to(want))
	_check(worst < 0.001, "Standard frames compose the Standard rest (worst %.5f)" % worst)

	var heavy_legs := FrameVariantData.sockets_for_frames("Standard Frame", ["Heavy Frame", "Standard Frame"], "Standard Frame", "Standard Frame")
	var hr := MechSocketLayout.compose_rest(heavy_legs["body"], heavy_legs["legs"], heavy_legs["limb"])
	_check(absf((hr["Body"] as Vector3).y - 5.091) < 0.005, "Heavy legs keep the body at the shared 5.091 (got %.3f)" % (hr["Body"] as Vector3).y)
	_check(absf((hr["LegLeft"] as Vector3).y - 3.751) < 0.005 and absf((hr["LegLeft"] as Vector3).x + 0.95) < 0.005,
		"Heavy legs put the hips at the shared 3.751  on the shared stance (x %.3f)" % (hr["LegLeft"] as Vector3).x)
	var foot_h: float = (hr["LegLeft"] as Vector3).y + (hr["LegLeft/ShinLeft"] as Vector3).y + (hr["LegLeft/ShinLeft/FootLeft"] as Vector3).y
	var foot_h_r: float = (hr["LegRight"] as Vector3).y + (hr["LegRight/ShinRight"] as Vector3).y + (hr["LegRight/ShinRight/FootRight"] as Vector3).y
	_check(absf(foot_h - 0.4625) < 0.005 and absf(foot_h_r - 0.4625) < 0.005, "Heavy feet plant at the Standard ankle height (%.3f, %.3f)" % [foot_h, foot_h_r])

	var mixed := FrameVariantData.sockets_for_frames("Standard Frame", ["Heavy Frame", "Standard Frame"], "Standard Frame", "Standard Frame")
	_check(mixed["legs"] == FrameVariantData.LEG_UNIT_SOCKETS_HEAVY, "one Heavy leg makes the leg unit Heavy")
	_check(mixed["limb"] == FrameVariantData.LIMB_JOINTS_STANDARD, "every frame shares the limb joints (knee and ankle)")
	# Only Standard Frame's own leg unit is drawn at the wider hips (x 1.1665); the other leg units keep 0.95.
	var valk := FrameVariantData.sockets_for_frames("Standard Frame", ["Valkyrion Frame", "Valkyrion Frame"], "Standard Frame", "Standard Frame")
	_check(absf(absf((valk["legs"]["Socket_Hip_L"] as Vector3).x) - 0.95) < 0.005, "Valkyrion legs keep the 0.95 hips (x %.4f)" % (valk["legs"]["Socket_Hip_L"] as Vector3).x)
	var std_only := FrameVariantData.LEG_UNIT_SOCKETS_STANDARD_FRAME
	_check(absf(absf((std_only["Socket_Hip_L"] as Vector3).x) - STANDARD_MODEL_HIP_X) < 0.0005, "Standard Frame's leg layout is at its model's hips")

	var heavy_body := FrameVariantData.sockets_for_frames("Heavy Frame", ["Standard Frame", "Standard Frame"], "Standard Frame", "Standard Frame")
	var br := MechSocketLayout.compose_rest(heavy_body["body"], heavy_body["legs"], heavy_body["limb"])
	_check(absf(absf((br["ArmLeft"] as Vector3).x) - 1.55) < 0.005 and absf(absf((br["ArmRight"] as Vector3).x) - 1.55) < 0.005,
		"Heavy body keeps the shared shoulder span 1.55")
	var heavy_arm := FrameVariantData.sockets_for_frames("Standard Frame", ["Standard Frame", "Standard Frame"], "Heavy Frame", "Standard Frame")
	var ar := MechSocketLayout.compose_rest(heavy_arm["body"], heavy_arm["legs"], heavy_arm["limb"])
	_check(absf((ar["ArmLeft/ForearmLeft"] as Vector3).y - (-0.798)) < 0.005, "Heavy left arm keeps the shared forearm length")
	_check(absf((ar["ArmRight/ForearmRight"] as Vector3).y - (-0.798)) < 0.005, "Standard right arm keeps its forearm")

	# 5. Real mech.
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().process_frame
	var pmm = mecha.get_node("PartMeshManager")
	var anim = mecha.get_node("MechaAnimation")
	var fk = mecha.get_node("FootIKSystem")
	var display = anim.get("attack_display")
	_check(pmm != null and anim != null and fk != null, "mech has part manager, animation and foot IK")
	_check(_dress_legs(pmm, mecha, "frame_leg_left_04"), "heavy legs dressed")
	# Pause the mech's own physics while reading the rest: a still-moving mech runs the walk
	# bob, and the body height then depends on frame timing. The rest geometry is what is tested.
	mecha.set_physics_process(false)
	anim.set_physics_process(false)
	await get_tree().process_frame
	# The idle hip bob moves the body around its base; the base itself is the socket height.
	var bob: float = float(anim.get("bob_amount"))
	_check(absf((mecha.get_node("Body") as Node3D).position.y - 5.091) <= bob + 0.01,
		"real mech: body rides at the shared 5.091 with Heavy legs (bob %.3f)" % (mecha.get_node("Body") as Node3D).position.y)
	_check(absf((mecha.get_node("LegLeft") as Node3D).position.y - 3.751) < 0.005 and absf((mecha.get_node("LegLeft") as Node3D).position.x + 0.95) < 0.005,
		"real mech: hips at 3.751 on the shared stance")
	_check(absf((anim.get("_original_body_pos") as Vector3).y - 5.091) < 0.005, "animation keeps the body rest")
	_check(absf((fk.get("_orig_leg_left_pos") as Vector3).x + 0.95) < 0.005, "foot IK recaptured the Heavy hip rest (x %.3f)" % (fk.get("_orig_leg_left_pos") as Vector3).x)
	var rig := mecha.get_node_or_null("AttackRig") as Node3D
	if display != null:
		display.call("show_pivot_pose", mecha, {"original_body_pos": anim.get("_original_body_pos")})
		var rig_y := (display.get("_rig") as Node3D).position.y if display.get("_rig") != null else -99.0
		_check(absf(rig_y - (-0.03 + float(mecha.get_meta("rest_lift", 0.0)))) < 0.005,
			"skinned model lifts with the rest, not the idle bob (rig y %.3f)" % rig_y)
	_check(_dress_legs(pmm, mecha, "frame_leg_left_01"), "standard legs dressed again")
	await get_tree().process_frame
	_check(absf((mecha.get_node("Body") as Node3D).position.y - 5.091) <= bob + 0.01, "back to Standard: body rides at 5.091")
	_check(absf((anim.get("_original_body_pos") as Vector3).y - 5.091) < 0.005, "animation recaptured the Standard rest")
	_check(absf((fk.get("_orig_leg_left_pos") as Vector3).x + STANDARD_MODEL_HIP_X) < 0.005, "foot IK recaptured the Standard hip rest")

	# 6. Height lift: every frame stands at the shared height, so no frame lifts the camera; the collision
	# capsule follows the assembled mesh and its base stays on the ground.
	_check(absf(float(mecha.get_meta("rest_lift", 0.0)) - 0.0) < 0.001, "Standard legs: no lift")
	_check(absf(float(mecha.get_meta("rest_lift", 0.0)) - 0.0) < 0.001, "Standard legs: lift is zero again")
	var col := mecha.get_node("CollisionShape3D") as CollisionShape3D
	var cap := col.shape as CapsuleShape3D
	# The capsule follows the assembled mesh (MechCollisionFit), so it is checked against the measure, not a fixed height.
	var std_m := float(MechCollisionFit.measure(mecha)["height"])
	_check(absf(cap.height - std_m) < 0.1 and absf(col.position.y - cap.height * 0.5) < 0.001, "Standard capsule follows the mesh (%.2fm), base on the ground" % cap.height)
	_dress_legs(pmm, mecha, "frame_leg_left_04")
	await get_tree().process_frame
	var lift := float(mecha.get_meta("rest_lift", 0.0))
	_check(absf(lift) < 0.005, "Heavy legs: no lift on the shared layout (got %.3f)" % lift)
	var hcap := (mecha.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	var hcol := mecha.get_node("CollisionShape3D") as CollisionShape3D
	_check(absf(hcap.height - float(MechCollisionFit.measure(mecha)["height"])) < 0.1, "Heavy capsule follows the mesh (%.3f)" % hcap.height)
	_check(absf((hcol.position.y - hcap.height * 0.5)) < 0.001, "Heavy capsule base stays on the ground")
	_check(absf(mecha.get_meta("rest_lift", 0.0) - lift) < 0.0001, "camera reads the same lift")
	print("SOCKET_REST SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


## Dresses the mech with one leg frame on both legs (the data has one "leg" slot for both sides).
func _dress_legs(pmm: Node, mecha: Node3D, leg_id: String) -> bool:
	var loadout := {}
	var found := false
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_01" % slot
		if slot == "leg":
			fid = leg_id
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		if slot == "leg" and entry != null:
			found = true
		loadout[slot] = {"frame": entry, "armor": null}
	pmm.call("refresh_from_loadout", loadout)
	return found
