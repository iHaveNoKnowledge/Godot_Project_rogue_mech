extends Node3D
## WA-45 Bulwark (wanzer_*_001) and WA-38 Drover (wanzer_*): the sets load, stay light, are in the
## catalog, really draw on the mech (not the procedural stand-in), split at the joints, and keep
## the torso shell fixed while the front hatch slides.

const SECTIONS := ["body", "head", "arm_left", "arm_right", "leg_left", "leg_right"]
const MAX_TRIS := {"body": 8000, "head": 1500, "arm_left": 4000, "arm_right": 4000, "leg_left": 5000, "leg_right": 5000}
const EXPECTED := {
	"Body/ArmorMesh": ["BodySideL", "BodySideR", "BodyTop", "BodyWaist", "HatchFront", "HatchRear"],
	"ArmLeft/ArmorMesh": ["pauldron_shell"],
	"ArmLeft/ForearmLeft/ArmorMesh": ["ForearmShell"],
	"ArmRight/ArmorMesh": ["pauldron_shell"],
	"ArmRight/ForearmRight/ArmorMesh": ["ForearmShell"],
	"LegLeft/ArmorMesh": ["ThighShell"],
	"LegLeft/ShinLeft/ArmorMesh": ["ShinShell"],
	"LegLeft/ShinLeft/FootLeft/ArmorMesh": ["FootShell"],
	"LegRight/ArmorMesh": ["ThighShell"],
	"LegRight/ShinRight/ArmorMesh": ["ShinShell"],
	"LegRight/ShinRight/FootRight/ArmorMesh": ["FootShell"],
}
const FIXED_SHELL := ["BodySideL", "BodySideR", "BodyTop", "BodyWaist"]

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("%s %s" % ["PASS" if ok else "FAIL", msg])


func _ready() -> void:
	for suffix in ["_001", ""]:
		_check_files(suffix)
		await _check_on_mech(suffix)
	print("wanzer_armor_sets_verify: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _part_path(section: String, suffix: String) -> String:
	return "res://resources/mech/parts/%s/wanzer_%s%s.tres" % [section, section, suffix]


func _check_files(suffix: String) -> void:
	for section in SECTIONS:
		var id := "wanzer_%s%s" % [section, suffix]
		var part := load(_part_path(section, suffix)) as ArmorPart
		_check(part != null and part.mesh_scene != null and part.use_authored_mesh, "%s loads its authored mesh" % id)
		_check(not GlobalData.get_armor_catalog_entry(id).is_empty(), "%s is in the catalog" % id)
		if part == null or part.mesh_scene == null:
			continue
		var inst := part.mesh_scene.instantiate()
		var tris := 0
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			tris += (mi as MeshInstance3D).mesh.get_faces().size() / 3
		inst.free()
		_check(tris > 100 and tris <= int(MAX_TRIS[section]), "%s triangle budget (%d)" % [id, tris])


func _check_on_mech(suffix: String) -> void:
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().process_frame
	var pmm: Node = mecha.get_node("PartMeshManager")
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var section := "leg_left" if slot == "leg" else String(slot)
		var frame: Dictionary = GlobalData.get_frame_catalog_entry("frame_%s_01" % section).duplicate()
		frame["equipped"] = true
		var armor: Dictionary = GlobalData.get_armor_catalog_entry("wanzer_%s%s" % [section, suffix]).duplicate()
		armor["equipped"] = true
		loadout[slot] = {"frame": frame, "armor": armor}
	pmm.refresh_from_loadout(loadout)
	for i in 3:
		await get_tree().process_frame
	for path in EXPECTED:
		var names: Array = []
		for mi in mecha.get_node(path).find_children("*", "MeshInstance3D", true, false):
			names.append(String(mi.name))
		names.sort()
		_check(names == EXPECTED[path], "set '%s' %s draws %s" % [suffix, path, names])
	var armor_root: Node = mecha.get_node("Body/ArmorMesh")
	var carriage: Node = armor_root.find_child("SlidingCarriage", true, false)
	for shell in FIXED_SHELL:
		var mesh := armor_root.find_child(shell, true, false)
		_check(mesh != null and (carriage == null or not carriage.is_ancestor_of(mesh)), "set '%s' %s stays on the torso" % [suffix, shell])
	var door := armor_root.find_child("HatchFront", true, false)
	_check(carriage != null and door != null and carriage.is_ancestor_of(door), "set '%s' front door rides the hatch" % suffix)
	mecha.queue_free()
	await get_tree().process_frame
