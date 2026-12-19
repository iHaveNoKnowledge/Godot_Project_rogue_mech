extends Node
## STANDARD LEG PIVOTS VERIFY: a Standard mech's legs are the leg unit model alone (LegUnit, pelvis included).
## No procedural leg frame is drawn under the leg pivots, so the only visible leg meshes come from the model.

var _checks := 0
var _fails := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("STANDARD_LEG_PIVOTS OK: " + name)
	else:
		_fails += 1
		printerr("STANDARD_LEG_PIVOTS FAIL: " + name)


func _visible_meshes(root: Node) -> Array:
	var out: Array = []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).is_visible_in_tree() and (mi as MeshInstance3D).mesh != null:
			out.append(mi)
	return out


func _ready() -> void:
	var m: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(m)
	await get_tree().process_frame
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_01" % (slot if slot != "leg" else "leg_left")
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		loadout[slot] = {"frame": entry, "armor": null}
	m.get_node("PartMeshManager").call("refresh_from_loadout", loadout)
	await get_tree().process_frame
	for leg in ["LegLeft", "LegRight"]:
		var pivot := m.get_node(leg)
		var frame_meshes := 0
		for mi in _visible_meshes(pivot):
			if String(pivot.get_path_to(mi)).begins_with("FrameMesh") or "/FrameMesh/" in String(pivot.get_path_to(mi)):
				frame_meshes += 1
		_check(frame_meshes == 0, "%s draws no procedural frame (%d meshes)" % [leg, frame_meshes])
	var unit_meshes := _visible_meshes(m.get_node("LegUnit"))
	_check(unit_meshes.size() > 0, "LegUnit draws the leg unit model (%d meshes)" % unit_meshes.size())
	# Without a leg unit model for the frame type, the legs fall back to the procedural leg frame.
	var m2: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(m2)
	await get_tree().process_frame
	var loadout2 := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid2 := "frame_%s_01" % (slot if slot != "leg" else "leg_left")
		var entry2 = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid2:
				entry2 = (e as Dictionary).duplicate()
		if slot == "leg_left" or slot == "leg_right" or slot == "leg":
			if entry2 != null:
				(entry2 as Dictionary)["type"] = "Medium Frame"
		loadout2[slot] = {"frame": entry2, "armor": null}
	m2.get_node("PartMeshManager").call("refresh_from_loadout", loadout2)
	await get_tree().process_frame
	var procedural := 0
	for leg in ["LegLeft", "LegRight"]:
		procedural += _visible_meshes(m2.get_node(leg)).size()
	_check(procedural > 0, "a frame type with no leg unit model draws procedural legs (%d meshes)" % procedural)
	print("STANDARD_LEG_PIVOTS_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
