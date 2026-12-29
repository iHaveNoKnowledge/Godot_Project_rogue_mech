extends Node
## FRAME VARIANT RESOLVER VERIFY (audit follow-up implementation)
##
## Proves the data-driven variant layer without touching Standard behavior:
##  A. Standard parity: variant data reproduces production constants/pivots.
##  B. Heavy: same JSON clip -> identical rotations, own rest (wider, at the shared height of ADR 0007),
##     mounts follow.
##  D. Lifecycle: pre-tree variant rest survives live driver initialization.
##  E. Aux joint: unmapped joints idle rigidly while animation runs.

const JSON_CLIP := "res://tools/kimodo/samples/valkren_sprint_run.json"
## Standard's default shoulder span (ADR 0008, per-frame default span): a mech wearing the Standard body frame
## stands its arms here, not on the 1.42 minimum of the variant rest.
const STANDARD_SPAN := 1.42

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("VARIANT OK: " + name)
	else:
		_fails += 1
		printerr("VARIANT FAIL: " + name)


func _freeze(n: Node) -> void:
	n.set_process(false)
	n.set_physics_process(false)
	for c in n.get_children():
		_freeze(c)


## Dresses a mech in one catalog model's frames ("04" = Heavy). Since ADR 0006 phase 2 the worn frames decide the
## rest (PartMeshManager._apply_composed_rest), so a Heavy variant mech wears Heavy frames to keep its rest.
func _wear(mecha: Node3D, suffix: String) -> void:
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var id := "frame_leg_left_%s" % suffix if slot == "leg" else "frame_%s_%s" % [slot, suffix]
		loadout[slot] = {"frame": GlobalData.get_frame_catalog_entry(id).duplicate(), "armor": null}
	mecha.get_node("PartMeshManager").call("refresh_from_loadout", loadout)


func _joints(mecha: Node3D) -> Dictionary:
	return {
		"body": mecha.get_node_or_null("Body"),
		"head": mecha.get_node_or_null("Head"),
		"arm_left": mecha.get_node_or_null("ArmLeft"),
		"arm_right": mecha.get_node_or_null("ArmRight"),
		"forearm_left": mecha.get_node_or_null("ArmLeft/ForearmLeft"),
		"forearm_right": mecha.get_node_or_null("ArmRight/ForearmRight"),
		"leg_left": mecha.get_node_or_null("LegLeft"),
		"leg_right": mecha.get_node_or_null("LegRight"),
		"shin_left": mecha.get_node_or_null("LegLeft/ShinLeft"),
		"shin_right": mecha.get_node_or_null("LegRight/ShinRight"),
	}


func _bases(j: Dictionary) -> Dictionary:
	return {
		"body_y": (j["body"] as Node3D).position.y,
		"leg_l_y": (j["leg_left"] as Node3D).position.y,
		"leg_r_y": (j["leg_right"] as Node3D).position.y,
	}


func _make_ground() -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	var plane := WorldBoundaryShape3D.new()
	plane.plane = Plane(Vector3.UP, 0.14)
	col.shape = plane
	ground.add_child(col)
	add_child(ground)


func _ready() -> void:
	await get_tree().process_frame
	_make_ground()
	var scene: PackedScene = load("res://scenes/mecha/mecha_base.tscn")
	_check(scene != null and scene.can_instantiate(), "mecha_base.tscn loads")

	_test_standard_parity(scene)
	await _test_heavy(scene)
	await _test_lifecycle(scene)
	await _test_aux_joint(scene)

	print("FRAME_VARIANT_RESOLVER_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("FRAME_VARIANT_RESOLVER_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_FRAME_VARIANT_RESOLVER_TESTS_PASSED")
		get_tree().quit(0)


# --- A. Standard parity -------------------------------------------------------
func _test_standard_parity(scene: PackedScene) -> void:
	var std := FrameVariantData.get_variant("standard")
	_check(std["id"] == "standard", "standard variant resolves")
	# Rest reproduces the production tscn pivots exactly.
	var mech: Node3D = scene.instantiate()
	_freeze(mech)
	add_child(mech)
	_freeze(mech) # catch _ready-spawned drivers before any frame
	await get_tree().process_frame
	var rest: Dictionary = std["rest"]
	var match_all := true
	for path in rest:
		var n := mech.get_node_or_null(String(path)) as Node3D
		var want: Vector3 = rest[path]
		if String(path) in ["ArmLeft", "ArmRight"]:
			want.x = signf(want.x) * (STANDARD_SPAN + ShoulderSpan.of(mech))  # the player's Standard body frame: its own default span, and the worn armour's push
		if n == null or not (n.position as Vector3).is_equal_approx(want):
			match_all = false
			print("VARIANT rest-mismatch %s live=%s data=%s" % [String(path), str(n.position) if n != null else "NULL", str(rest[path])])
	_check(match_all, "standard rest == production tscn pivots")
	# Mount defaults: the Standard grip is the closed fist (ADR 0008, OPEN_ISSUES Issue 6), not the palm constant.
	_check(FrameVariantResolver.hand_mount_local_for(mech).is_equal_approx(Vector3(0.0, -1.66, 0.0)), "standard hand mount == the channel between palm and fingers (-1.66)")
	_check(FrameVariantResolver.shoulder_mount_local_for(mech).is_equal_approx(WeaponVisualFactory.SHOULDER_ARM_POS), "standard shoulder mount == SHOULDER_ARM_POS")
	# FootIK / locomotion / collar defaults reproduce production constants.
	var fk = mech.get_node_or_null("FootIKSystem")
	_check(fk != null and absf(float(fk.get("foot_spacing_x")) - 0.475) < 0.0001 and absf(float(fk.get("ray_height")) - 3.0) < 0.0001 and absf(float(fk.get("ray_length")) - 4.125) < 0.0001, "standard footik == 0.475/3.0/4.125")
	_check(absf(FrameVariantResolver.natural_speed_for(mech) - MechaClipRetarget.NATURAL_SPEED) < 0.0001, "standard natural_speed == 10.625")
	_check(FrameVariantResolver.head_collar_for(mech).is_equal_approx(MechaRig.HEAD_COLLAR_LOCAL), "standard collar == HEAD_COLLAR_LOCAL")
	_check(absf(FrameVariantResolver.lift_scale_for(mech) - 1.0) < 0.0001, "standard lift_scale == 1.0")
	# Hangar derivation reproduces the hardcoded table exactly.
	var hp := FrameVariantResolver.hangar_pose_for("standard")
	var hp_match := true
	for k in MechaScaleSystem.HANGAR_POSE:
		if not (hp.get(k, Vector3.ZERO) as Vector3).is_equal_approx(MechaScaleSystem.HANGAR_POSE[k]):
			hp_match = false
	_check(hp_match, "standard hangar pose == HANGAR_POSE")
	# Real mounts land on the constants.
	var w := WeaponPart.new()
	var mh = WeaponVisualFactory.mount_hand(mech, "left", w, "ParityHand")
	var ms = WeaponVisualFactory.mount_shoulder(mech, "left", w, "ParityShoulder")
	_check((mh as Node3D).position.is_equal_approx(FrameVariantResolver.hand_mount_local_for(mech)), "mounted hand at the variant hand mount")
	_check((ms as Node3D).position.is_equal_approx(WeaponVisualFactory.SHOULDER_ARM_POS), "mounted shoulder at SHOULDER_ARM_POS")
	mech.queue_free()
	await get_tree().process_frame


# --- B. Heavy ------------------------------------------------------------------
func _test_heavy(scene: PackedScene) -> void:
	var std_m: Node3D = scene.instantiate()
	_freeze(std_m)
	add_child(std_m)
	_freeze(std_m)
	var hvy_m: Node3D = scene.instantiate()
	FrameVariantResolver.apply_variant(hvy_m, "heavy")
	_freeze(hvy_m)
	add_child(hvy_m)
	_freeze(hvy_m)
	_wear(hvy_m, "04")
	await get_tree().process_frame
	await get_tree().process_frame
	var js := _joints(std_m)
	var jh := _joints(hvy_m)
	# Rest differs per data.
	_check(absf((jh["arm_left"] as Node3D).position.x + 1.42) < 0.0001, "heavy shoulders on the shared span (-1.42)")
	_check(absf((jh["leg_left"] as Node3D).position.y - 3.751) < 0.0001 and absf((jh["leg_left"] as Node3D).position.x + 0.74) < 0.0001,
		"heavy hips at the shared height on the shared stance (-0.74, 3.751)")
	# Same JSON clip -> identical rotations on every joint, own bases.
	var clip: MechaJsonClip = MechaJsonClip.load_file(JSON_CLIP)
	_check(clip.is_loaded(), "sprint JSON clip loads")
	var w := WeaponPart.new()
	var ms = WeaponVisualFactory.mount_hand(std_m, "left", w, "HeavyStd")
	var mh = WeaponVisualFactory.mount_hand(hvy_m, "left", w, "HeavyHvy")
	_check((mh as Node3D).position.is_equal_approx(Vector3(0, -1.15, 0)), "heavy hand mount local == variant offset")
	for f in [0, 15, 30, 43]:
		clip.cursor = float(f)
		clip.apply_to_joints(js, _bases(js))
		clip.apply_to_joints(jh, _bases(jh))
		await get_tree().process_frame
		var same := true
		for k in js:
			if not ((js[k] as Node3D).rotation as Vector3).is_equal_approx((jh[k] as Node3D).rotation):
				same = false
		_check(same, "heavy frame %d: same clip -> identical rotations" % f)
	_check(not (ms as Node3D).global_position.is_equal_approx((mh as Node3D).global_position), "heavy mount world follows variant pivot")
	# FootIK + collision resolved per variant; shape edit does not leak.
	var fk = hvy_m.get_node_or_null("FootIKSystem")
	_check(fk != null and absf(float(fk.get("foot_spacing_x")) - 0.5625) < 0.0001, "heavy footik spacing 0.5625")
	var col_s := std_m.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var col_h := hvy_m.get_node_or_null("CollisionShape3D") as CollisionShape3D
	# apply_variant on an in-tree mech does not refit the capsule (production applies the variant before
	# the tree, then refits). Refit here, then check the capsule matches its own fitted mesh.
	MechCollisionFit.apply(hvy_m)
	MechCollisionFit.apply(std_m)
	var hm := MechCollisionFit.measure(hvy_m)
	var sm := MechCollisionFit.measure(std_m)
	_check(absf((col_h.shape as CapsuleShape3D).height - float(hm["height"])) < 0.05 and absf((col_h.shape as CapsuleShape3D).radius - float(hm["radius"])) < 0.05, "heavy capsule matches its fitted mesh")
	_check(absf((col_s.shape as CapsuleShape3D).height - float(sm["height"])) < 0.05, "standard capsule matches its fitted mesh")
	_check(absf((col_h.shape as CapsuleShape3D).height - (col_s.shape as CapsuleShape3D).height) < 0.1, "heavy capsule stands as tall as standard (shared height)")
	_check(absf(FrameVariantResolver.natural_speed_for(hvy_m) - 8.75) < 0.0001, "heavy natural_speed 8.75")
	std_m.queue_free()
	hvy_m.queue_free()
	await get_tree().process_frame


# --- D. Lifecycle: pre-tree rest survives live drivers --------------------------
func _test_lifecycle(scene: PackedScene) -> void:
	var std_m: Node3D = scene.instantiate()
	add_child(std_m) # live drivers, grounded idle
	var hvy_m: Node3D = scene.instantiate()
	FrameVariantResolver.apply_variant(hvy_m, "heavy")
	add_child(hvy_m) # live drivers capture VARIANT rest at their _ready
	_wear(hvy_m, "04")
	for i in range(90):
		await get_tree().physics_frame
	var s_arm: float = (std_m.get_node_or_null("ArmLeft") as Node3D).position.x
	var h_arm: float = (hvy_m.get_node_or_null("ArmLeft") as Node3D).position.x
	var s_leg: float = (std_m.get_node_or_null("LegLeft") as Node3D).position.y
	var h_leg: float = (hvy_m.get_node_or_null("LegLeft") as Node3D).position.y
	var s_hip_x: float = (std_m.get_node_or_null("LegLeft") as Node3D).position.x
	var h_hip_x: float = (hvy_m.get_node_or_null("LegLeft") as Node3D).position.x
	print("VARIANT lifecycle std arm=%.4f leg=%.4f | hvy arm=%.4f leg=%.4f" % [s_arm, s_leg, h_arm, h_leg])
	_check(absf(h_arm + 1.42) < 0.001, "heavy shoulder rest intact after 90 live frames")
	_check(absf(h_leg - s_leg) < 0.06 and absf(h_hip_x - s_hip_x) < 0.02,
		"heavy hip keeps the shared stance and height")
	# The two mechs stand in one spot and turn away from each other: the arm must sit on the torso's own shoulder socket.
	var s_body := std_m.get_node("Body") as Node3D
	var socket := (s_body.get_node("Socket_Shoulder_L") as Node3D).position
	print("VARIANT body rot ", s_body.rotation_degrees, " socket ", socket, " on body ", s_body.transform * socket, " arm ", (std_m.get_node("ArmLeft") as Node3D).position)
	_check(absf(socket.x + STANDARD_SPAN + ShoulderSpan.of(std_m)) < 0.001 and absf(s_arm - (s_body.transform * socket).x) < 0.02,
		"standard shoulder stays on its default span under live drivers (%.4f)" % s_arm)
	# Drivers actually ran (not a frozen null test): idle posture rotates limbs.
	var moved := ((hvy_m.get_node_or_null("ArmLeft") as Node3D).rotation as Vector3).length() > 0.01
	_check(moved, "live drivers posed the variant (rotations active, positions stable)")
	std_m.queue_free()
	hvy_m.queue_free()
	await get_tree().process_frame


# --- E. Auxiliary joint ----------------------------------------------------------
func _test_aux_joint(scene: PackedScene) -> void:
	var mech: Node3D = scene.instantiate()
	FrameVariantResolver.apply_variant(mech, "heavy")
	add_child(mech) # live drivers
	await get_tree().process_frame
	var elbow := mech.get_node_or_null("ArmLeft/ForearmLeft") as Node3D
	var aux := Node3D.new()
	aux.name = "HydraulicSupportJoint"
	aux.position = Vector3(0, -0.30, 0.15)
	elbow.add_child(aux)
	var rest_pos: Vector3 = aux.position
	var clip: MechaJsonClip = MechaJsonClip.load_file(JSON_CLIP)
	var j := _joints(mech)
	for f in range(0, 44, 4):
		clip.cursor = float(f)
		clip.apply_to_joints(j, _bases(j))
		await get_tree().physics_frame
	_check((aux.position as Vector3).is_equal_approx(rest_pos), "unmapped aux joint keeps rest (no driver writes it)")
	_check((aux.rotation as Vector3).is_equal_approx(Vector3.ZERO), "unmapped aux joint never rotates")
	_check(aux.global_position.distance_to((elbow as Node3D).global_position) > 0.01, "aux joint rides its parent rigidly")
	mech.queue_free()
	await get_tree().process_frame
