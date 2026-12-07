extends Node
## LEG UNIT MODELS VERIFY — each leg frame type brings its own leg unit (pelvis and hip sockets), and the
## torso clears the hips of every leg unit.
##  1. The leg unit model follows the leg frame type (Heavy and High-Mobility have one, Standard none).
##  2. The roller (High-Mobility) leg unit gives its waist and hip sockets from its model.
##  3. A real mech with roller legs mounts the roller leg unit, and its Standard torso clears the hip joints.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("LEG_UNIT OK: " + name)
	else:
		_fails += 1
		printerr("LEG_UNIT FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_check(FrameVariantData.leg_unit_model_for(["High-Mobility", "High-Mobility"]).ends_with("roller_leg_unit.glb"),
		"High-Mobility legs bring the roller leg unit")
	_check(FrameVariantData.leg_unit_model_for(["Heavy Frame", "Heavy Frame"]).ends_with("heavy_leg_unit.glb"),
		"Heavy legs bring the Heavy leg unit")
	_check(FrameVariantData.leg_unit_model_for(["Standard Frame", "Standard Frame"]) == "",
		"Standard legs bring no leg unit model")

	var s := FrameVariantData.sockets_for_frames("Standard Frame", ["High-Mobility", "High-Mobility"], "Standard Frame", "Standard Frame")
	var legs: Dictionary = s["legs"]
	_check(absf((legs["Socket_Waist"] as Vector3).y - 3.6) < 0.005, "roller waist socket from its model (%.3f)" % (legs["Socket_Waist"] as Vector3).y)
	_check(absf((legs["Socket_Hip_L"] as Vector3).x + 0.638) < 0.005 and absf((legs["Socket_Hip_L"] as Vector3).y - 3.001) < 0.005,
		"roller hip sockets sit at the Standard hip height and stance")

	var mecha: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().process_frame
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_01" % slot
		if slot == "body":
			fid = "frame_body_01"
		elif slot == "leg":
			fid = "frame_leg_left_03"
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		loadout[slot] = {"frame": entry, "armor": null}
	mecha.get_node("PartMeshManager").call("refresh_from_loadout", loadout)
	for i in 60:
		await get_tree().physics_frame
	_check(mecha.get_node_or_null("LegUnit/LegUnitModel") != null, "the roller leg unit is mounted on the mech")
	var inv := mecha.global_transform.affine_inverse()
	var disp: Node = mecha.get_node("MechaAnimation").get("attack_display")
	var low := INF
	for mi in disp.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi as MeshInstance3D
		var nm := String(mesh.name)
		if not mesh.is_visible_in_tree() or nm.begins_with("pelvis") or nm.begins_with("Arm_") or nm.begins_with("Leg_") or nm.begins_with("Head"):
			continue
		var b := mesh.get_aabb()
		for k in 8:
			var c: Vector3 = b.position + b.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1)
			low = minf(low, (inv * (mesh.global_transform * c)).y)
	_check(low > 3.001 + 0.2, "the Standard torso clears the roller hip joints (lowest %.3f, hip top %.3f)" % [low, 3.001 + 0.2])
	mecha.queue_free()
	await get_tree().process_frame
	print("LEG_UNIT SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
