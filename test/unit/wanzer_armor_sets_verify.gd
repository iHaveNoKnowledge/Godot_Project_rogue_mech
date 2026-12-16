extends Node3D
## WA-45 Bulwark (wanzer_*_001) and WA-38 Drover (wanzer_*): the sets load, stay light, are in the
## catalog, really draw on the mech (not the procedural stand-in), split at the joints, and keep
## the torso shell fixed while the rear hatch slides.

const SECTIONS := ["body", "head", "arm_left", "arm_right", "leg_left", "leg_right"]
const MAX_TRIS := {"body": 8000, "head": 1500, "arm_left": 4000, "arm_right": 4000, "leg_left": 5000, "leg_right": 5000}
const EXPECTED := {
	"Body/ArmorMesh": ["BodySideL", "BodySideR", "BodyTop", "BodyWaist", "HatchFront", "HatchRear"],
	"ArmLeft/ArmorMesh": ["UpperArmShell", "pauldron_shell"],
	"ArmLeft/ForearmLeft/ArmorMesh": ["ForearmShell"],
	"ArmRight/ArmorMesh": ["UpperArmShell", "pauldron_shell"],
	"ArmRight/ForearmRight/ArmorMesh": ["ForearmShell"],
	"LegLeft/ArmorMesh": ["ThighShell"],
	"LegLeft/ShinLeft/ArmorMesh": ["ShinShell"],
	"LegLeft/ShinLeft/FootLeft/ArmorMesh": ["FootShell"],
	"LegRight/ArmorMesh": ["ThighShell"],
	"LegRight/ShinRight/ArmorMesh": ["ShinShell"],
	"LegRight/ShinRight/FootRight/ArmorMesh": ["FootShell"],
}
const FIXED_SHELL := ["BodySideL", "BodySideR", "BodyTop", "BodyWaist", "HatchFront"]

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
	# Silhouette: the joints stand wide and daylight stays between torso, arms and legs.
	_check(is_equal_approx(absf(mecha.get_node("Body/Socket_Shoulder_L").position.x), 1.4), "set '%s' shoulders at 1.40" % suffix)
	_check(is_equal_approx(absf(mecha.get_node("LegRight").position.x), 0.8), "set '%s' hips at 0.80" % suffix)
	_check(pmm.skinned_sections().is_empty(), "set '%s' draws on the pivot frames" % suffix)
	for leg in ["LegLeft/ArmorMesh", "LegLeft/ShinLeft/ArmorMesh"]:
		_check(_half_width(mecha.get_node(leg)) <= 0.5, "set '%s' %s leaves a gap between the legs" % [suffix, leg])
	var torso_half := maxf(_half_width(mecha.get_node("Body/ArmorMesh/").find_child("BodySideL", true, false)), 0.0)
	_check(1.4 - 0.31 - torso_half >= 0.1, "set '%s' upper arm clears the torso (%.2f)" % [suffix, 1.4 - 0.31 - torso_half])
	# The shoulder pod stays near level while the arm aims straight ahead.
	mecha.process_mode = Node.PROCESS_MODE_DISABLED
	var arm: Node3D = mecha.get_node("ArmLeft")
	arm.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	var pod: FloatingPauldron = arm.find_child("PauldronPivot", true, false)
	pod.level()
	var tilt := rad_to_deg(pod.global_transform.basis.orthonormalized().y.angle_to((mecha.get_node("Body") as Node3D).global_transform.basis.orthonormalized().y))
	_check(tilt < 25.0, "set '%s' pod stays near level when aiming (%.0f deg)" % [suffix, tilt])
	mecha.process_mode = Node.PROCESS_MODE_INHERIT

	var armor_root: Node = mecha.get_node("Body/ArmorMesh")
	var carriage: Node = armor_root.find_child("SlidingCarriage", true, false)
	for shell in FIXED_SHELL:
		var mesh := armor_root.find_child(shell, true, false)
		_check(mesh != null and (carriage == null or not carriage.is_ancestor_of(mesh)), "set '%s' %s stays on the torso" % [suffix, shell])
	var door := armor_root.find_child("HatchRear", true, false)
	_check(carriage != null and door != null and carriage.is_ancestor_of(door), "set '%s' rear door rides the hatch" % suffix)
	mecha.queue_free()
	await get_tree().process_frame


## Largest |x| of the meshes under `node` in their own joint space, metres before the mech root scale.
func _half_width(node: Node) -> float:
	var half := 0.0
	var list: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		list.append(node)
	for mi in list:
		var b: AABB = (mi as MeshInstance3D).mesh.get_aabb()
		half = maxf(half, maxf(absf(b.position.x), absf(b.end.x)))
	return half
