extends Node
## LEG FRAME MODEL VERIFY — a leg catalog entry with a model_path draws its legs from that model, like
## arms do. One file holds both sides: names ending _L / _R pick the side, shin names go to the shin
## container, foot / toe names to the foot container, the rest to the thigh container.
##  1. Each leg section holds exactly its own side's thigh, shin and foot meshes.
##  2. The other side's nodes are not left behind.
##  3. Destroying the leg slot hides the model; a repair (same loadout) shows it again.

const STUB := "res://test/fixtures/frame_shapes/stub_legs.tscn"

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("LEG_FRAME_MODEL OK: " + name)
	else:
		_fails += 1
		printerr("LEG_FRAME_MODEL FAIL: " + name)


func _loadout() -> Dictionary:
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_04" % slot
		if slot == "leg":
			fid = "frame_leg_left_04"
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		if slot == "leg" and entry != null:
			entry["model_path"] = STUB
		loadout[slot] = {"frame": entry, "armor": null}
	return loadout


func _meshes(mecha: Node, path: String) -> Array:
	var out: Array = []
	var holder := mecha.get_node_or_null(path)
	if holder == null:
		return out
	for c in holder.get_children():
		if c is MeshInstance3D:
			out.append(String(c.name))
	return out


func _ready() -> void:
	var mecha: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().process_frame
	var loadout := _loadout()
	var pmm: Node = mecha.get_node("PartMeshManager")
	pmm.call("refresh_from_loadout", loadout)
	var wm := mecha.get_node_or_null("WeaponManager")
	if wm != null:
		wm.set("left_hand", null)
		wm.set("right_hand", null)
	for i in 30:
		await get_tree().physics_frame

	_check(_meshes(mecha, "LegLeft/FrameMesh") == ["leg_thigh_L"], "left thigh holds only leg_thigh_L: %s" % [_meshes(mecha, "LegLeft/FrameMesh")])
	_check(_meshes(mecha, "LegLeft/ShinLeft/FrameMesh") == ["leg_shin_L"], "left shin holds only leg_shin_L: %s" % [_meshes(mecha, "LegLeft/ShinLeft/FrameMesh")])
	_check(_meshes(mecha, "LegLeft/ShinLeft/FootLeft/FrameMesh") == ["leg_foot_L"], "left foot holds only leg_foot_L: %s" % [_meshes(mecha, "LegLeft/ShinLeft/FootLeft/FrameMesh")])
	_check(_meshes(mecha, "LegRight/FrameMesh") == ["leg_thigh_R"], "right thigh holds only leg_thigh_R: %s" % [_meshes(mecha, "LegRight/FrameMesh")])
	_check(_meshes(mecha, "LegRight/ShinRight/FrameMesh") == ["leg_shin_R"], "right shin holds only leg_shin_R: %s" % [_meshes(mecha, "LegRight/ShinRight/FrameMesh")])
	_check(_meshes(mecha, "LegRight/ShinRight/FootRight/FrameMesh") == ["leg_foot_R"], "right foot holds only leg_foot_R: %s" % [_meshes(mecha, "LegRight/ShinRight/FootRight/FrameMesh")])
	var leftovers := 0
	for n in mecha.get_node("LegRight").find_children("*_L", "MeshInstance3D", true, false):
		leftovers += 1
	_check(leftovers == 0, "no _L node under LegRight")

	var thigh := mecha.get_node_or_null("LegLeft/FrameMesh/leg_thigh_L") as Node3D
	_check(thigh != null and thigh.is_visible_in_tree(), "thigh visible before destruction")
	pmm.call("hide_slot_completely", "leg_left")
	_check(thigh != null and not thigh.is_visible_in_tree(), "thigh hidden after hide_slot_completely")
	pmm.call("refresh_from_loadout", loadout)
	thigh = mecha.get_node_or_null("LegLeft/FrameMesh/leg_thigh_L") as Node3D
	_check(thigh != null and thigh.is_visible_in_tree(), "thigh visible again after repair")

	print("LEG_FRAME_MODEL SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
