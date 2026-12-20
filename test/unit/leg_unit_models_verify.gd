extends Node
## LEG UNIT MODELS VERIFY — each leg frame type brings its own leg unit (pelvis and hip sockets), on the shared
## joint layout (ADR 0007, numbers of ADR 0008).
##  1. The leg unit model follows the leg frame type (Heavy and High-Mobility have their own; Standard, Valkyrion and
##     Pre-Cog the standard pelvis).
##  2. The roller (High-Mobility) leg unit is built on the layout: its own waist sits at 4.251 and its hips at 3.751, its
##     hips at x +-ROLLER_HIP_X (the shared pelvis, tools/frames/recipes/pelvis.py, at frame_lib.LAYOUT hip_x), and
##     sockets_for_frames reads them.
##  3. A real mech with roller legs mounts the roller leg unit and stands at the shared height.
##  4. Torso clearance (controller ruling 8): the roller pelvis's top sits below the lowest point of the drawn torso
##     (every visible mesh under Body, mech space) on each body drawn by its frame model: the Medium body
##     (frame_body_03, the roller legs' own set) and the Heavy body (frame_body_04). The Standard body has no body
##     model yet (ADR 0008: it shows the procedural frame); it joins this check with its model (frame shapes step 5).

const ROLLER_HIP_X := 0.95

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
	var roller := FrameVariantData.leg_unit_model_for(["High-Mobility", "High-Mobility"])
	_check(roller.ends_with("roller_leg_unit.glb"), "High-Mobility legs bring the roller leg unit")
	_check(FrameVariantData.leg_unit_model_for(["Heavy Frame", "Heavy Frame"]).ends_with("heavy_leg_unit.glb"),
		"Heavy legs bring the Heavy leg unit")
	_check(FrameVariantData.leg_unit_model_for(["Standard Frame", "Standard Frame"]).ends_with("standard_frame_leg_unit_table.glb"),
		"Standard legs bring their own leg unit")
	for type in ["Valkyrion Frame", "Pre-Cog Frame"]:
		_check(FrameVariantData.leg_unit_model_for([type, type]).ends_with("standard_leg_unit.glb"),
			"%s legs bring the standard pelvis" % type)

	# 2. The rebuilt roller leg unit carries the layout's heights itself.
	var own := FrameVariantData.sockets_from_model(roller, MechSocketLayout.LEG_UNIT_REQUIRED)
	_check(not own.is_empty(), "the roller leg unit carries every leg-unit socket")
	if not own.is_empty():
		var waist: Vector3 = own["Socket_Waist"]
		var hip_l: Vector3 = own["Socket_Hip_L"]
		var hip_r: Vector3 = own["Socket_Hip_R"]
		_check(waist.distance_to(Vector3(0, 4.251, 0)) < 0.002, "the roller model's waist socket is on the layout (%s)" % str(waist))
		_check(hip_l.distance_to(Vector3(-ROLLER_HIP_X, 3.751, 0)) < 0.002 and hip_r.distance_to(Vector3(ROLLER_HIP_X, 3.751, 0)) < 0.002,
			"the roller model's hips sit at 3.751, x +-%.2f (%s, %s)" % [ROLLER_HIP_X, str(hip_l), str(hip_r)])
	var s := FrameVariantData.sockets_for_frames("Standard Frame", ["High-Mobility", "High-Mobility"], "Standard Frame", "Standard Frame")
	var legs: Dictionary = s["legs"]
	_check(absf((legs["Socket_Waist"] as Vector3).y - 4.251) < 0.005, "roller waist socket on the shared layout (%.3f)" % (legs["Socket_Waist"] as Vector3).y)
	_check(absf((legs["Socket_Hip_L"] as Vector3).x + ROLLER_HIP_X) < 0.005 and absf((legs["Socket_Hip_L"] as Vector3).y - 3.751) < 0.005,
		"sockets_for_frames takes the roller stance from its model (hip L %s)" % str(legs["Socket_Hip_L"]))

	# A floor, so the mech stands (falling, it takes an airborne pose with the body lowered and pitched).
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	add_child(ground)
	var mecha: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().process_frame
	await _dress(mecha, "frame_body_01")
	_check(mecha.get_node_or_null("LegUnit/LegUnitModel") != null, "the roller leg unit is mounted on the mech")
	var body_rest := (mecha.get_node("MechaAnimation").get("_original_body_pos") as Vector3).y
	_check(absf(body_rest - 5.091) < 0.005, "the mech on roller legs stands at the shared height (body rest %.3f)" % body_rest)
	_check(absf(float(mecha.get_meta("rest_lift", 0.0))) < 0.005, "roller legs add no rest lift (%.3f)" % float(mecha.get_meta("rest_lift", 0.0)))

	# 4. Ruling 8: the roller pelvis stays below the drawn torso of each model body.
	for body_id in ["frame_body_03", "frame_body_04"]:
		await _dress(mecha, body_id)
		_check(FrameVariantData.has_body_model(String(GlobalData.get_frame_catalog_entry(body_id).get("type", ""))),
			"%s is drawn by its body model" % body_id)
		_check_torso_clearance(mecha, body_id)
	mecha.queue_free()
	await get_tree().process_frame
	print("LEG_UNIT SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


## Standard frames, roller legs (frame_leg_left_03) and the given body, then settle.
func _dress(mecha: CharacterBody3D, body_id: String) -> void:
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_01" % slot
		if slot == "body":
			fid = body_id
		elif slot == "leg":
			fid = "frame_leg_left_03"
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		loadout[slot] = {"frame": entry, "armor": null}
	mecha.get_node("PartMeshManager").call("refresh_from_loadout", loadout)
	for i in 60:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame


## Highest pelvis point (visible LegUnit/LegUnitModel meshes) against the lowest drawn torso point (visible meshes
## under Body), both in mech space.
func _check_torso_clearance(mecha: Node3D, label: String) -> void:
	var inv := mecha.global_transform.affine_inverse()
	var body := mecha.get_node("Body") as Node3D
	_check(absf(body.position.y - 5.091) < 0.1 and absf(body.rotation.x) < deg_to_rad(5.0),
		"%s: the mech stands (body y %.3f, pitch %.1f deg)" % [label, body.position.y, rad_to_deg(body.rotation.x)])
	var unit := mecha.get_node_or_null("LegUnit/LegUnitModel")
	var pelvis_top := -INF
	var torso_low := INF
	if unit != null:
		for p in _visible_points(unit, inv):
			pelvis_top = maxf(pelvis_top, p.y)
	for p in _visible_points(mecha.get_node("Body"), inv):
		torso_low = minf(torso_low, p.y)
	_check(unit != null and pelvis_top > -INF and torso_low < INF and pelvis_top < torso_low,
		"%s: the roller pelvis top (%.3f m) sits below the lowest torso point (%.3f m)" % [label, pelvis_top, torso_low])


func _visible_points(root: Node, inv: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var xf: Transform3D = inv * mi.global_transform
		for v in mi.mesh.get_faces():
			out.append(xf * v)
	return out
