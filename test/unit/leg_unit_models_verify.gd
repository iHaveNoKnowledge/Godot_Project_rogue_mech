extends Node
## LEG UNIT MODELS VERIFY — each leg frame type brings its own leg unit (pelvis and hip sockets), on the shared
## joint layout (ADR 0007).
##  1. The leg unit model follows the leg frame type (Heavy and High-Mobility have one, Standard none).
##  2. The roller (High-Mobility) leg unit gives its hip stance from its model; its waist and hip heights
##     conform to the shared layout (the model's waist socket says 3.60, the layout 3.001).
##  3. A real mech with roller legs mounts the roller leg unit and stands at the shared height.
##     (Until the roller leg unit is rebuilt on the layout, its pelvis turret reaches into the torso.)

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
	_check(absf((legs["Socket_Waist"] as Vector3).y - 3.001) < 0.005, "roller waist socket on the shared layout (%.3f)" % (legs["Socket_Waist"] as Vector3).y)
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
	var body_rest := (mecha.get_node("MechaAnimation").get("_original_body_pos") as Vector3).y
	_check(absf(body_rest - 3.841) < 0.005, "the mech on roller legs stands at the shared height (body rest %.3f)" % body_rest)
	_check(absf(float(mecha.get_meta("rest_lift", 0.0))) < 0.005, "roller legs add no rest lift (%.3f)" % float(mecha.get_meta("rest_lift", 0.0)))
	mecha.queue_free()
	await get_tree().process_frame
	print("LEG_UNIT SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
