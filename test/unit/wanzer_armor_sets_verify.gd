extends Node3D
## WA-45 Bulwark (wanzer_*_001), WA-38 Drover (wanzer_*), WA-52 Sentry (wanzer_*_002) and TM-71 Anvil (tankmech_*): the sets load, stay light, are in the
## catalog, really draw on the mech (not the procedural stand-in), split at the joints, and keep
## the torso shell fixed while the rear hatch slides.

const SECTIONS := ["body", "head", "arm_left", "arm_right", "leg_left", "leg_right"]
## The leg budget includes the pelvis armour, which both leg files carry (drawn once).
const MAX_TRIS := {"body": 8000, "head": 1500, "arm_left": 4000, "arm_right": 4000, "leg_left": 5500, "leg_right": 5500}
const EXPECTED := {
	"Body/ArmorMesh": ["BodySideL", "BodySideR", "BodyTop", "BodyWaist", "HatchFront", "HatchRear"],
	"ArmLeft/ArmorMesh": ["UpperArmShell", "pauldron_shell"],
	"ArmLeft/ForearmLeft/ArmorMesh": ["ForearmShell"],
	"ArmRight/ArmorMesh": ["UpperArmShell", "pauldron_shell"],
	"ArmRight/ForearmRight/ArmorMesh": ["ForearmShell"],
	"LegUnit/PelvisArmor": ["PelvisShell"],
	"LegLeft/ArmorMesh": ["ThighShell"],
	"LegLeft/ShinLeft/ArmorMesh": ["ShinShell"],
	"LegLeft/ShinLeft/FootLeft/ArmorMesh": ["FootShell", "ToeShell"],
	"LegRight/ArmorMesh": ["ThighShell"],
	"LegRight/ShinRight/ArmorMesh": ["ShinShell"],
	"LegRight/ShinRight/FootRight/ArmorMesh": ["FootShell", "ToeShell"],
}
## The ADR 0008 minimum: the sets fit it with daylight beside the upper arm.
const SHOULDER_SPAN := 1.42
## Standard's own default span (ADR 0008, per-frame default span).
const STANDARD_SPAN := 1.42
## ArmorPart.shoulder_push of each set's arms: room for limbs in the reference's proportion (ADR 0015).
const PUSH := {"_001": 0.25, "": 0.2, "_002": 0.15, "tankmech": 0.25}
const HIP_SPAN := 0.74
const FIXED_SHELL := ["BodySideL", "BodySideR", "BodyTop", "BodyWaist", "HatchFront"]

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("%s %s" % ["PASS" if ok else "FAIL", msg])


func _ready() -> void:
	for suffix in ["_001", "", "_002", "tankmech"]:
		_check_files(suffix)
		await _check_on_mech(suffix)
	print("wanzer_armor_sets_verify: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _part_id(section: String, suffix: String) -> String:
	return "tankmech_" + section if suffix == "tankmech" else "wanzer_%s%s" % [section, suffix]


func _part_path(section: String, suffix: String) -> String:
	return "res://resources/mech/parts/%s/%s.tres" % [section, _part_id(section, suffix)]


func _check_files(suffix: String) -> void:
	for section in SECTIONS:
		var id := _part_id(section, suffix)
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
	# A weapon already in hand while the mech still wears its default parts.
	var gun := WeaponVisualFactory.mount_hand(mecha, "right", load("res://resources/mech/stock/weapon_machine_gun.tres"), "WeaponMesh_right")
	for i in 3:
		await get_tree().physics_frame
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var section := "leg_left" if slot == "leg" else String(slot)
		var frame: Dictionary = GlobalData.get_frame_catalog_entry("frame_%s_01" % section).duplicate()
		frame["equipped"] = true
		var armor: Dictionary = GlobalData.get_armor_catalog_entry(_part_id(section, suffix)).duplicate()
		armor["equipped"] = true
		loadout[slot] = {"frame": frame, "armor": armor}
	pmm.refresh_from_loadout(loadout)
	# Several physics frames: leaving the skinned frame puts stored transforms back (AttackRigDisplay).
	for i in 6:
		await get_tree().physics_frame
	for path in EXPECTED:
		var names: Array = []
		for mi in mecha.get_node(path).find_children("*", "MeshInstance3D", true, false):
			if not String(mi.name).begins_with(SideLamp.LAMP_NODE):  # a set may carry a team lamp
				names.append(String(mi.name))
		names.sort()
		var expected: Array = EXPECTED[path]
		_check(names == expected, "set '%s' %s draws %s" % [suffix, path, names])
	# Silhouette: the joints stand wide and daylight stays between torso, arms and legs.
	var push: float = PUSH[suffix]
	_check(is_equal_approx(absf(mecha.get_node("Body/Socket_Shoulder_L").position.x), STANDARD_SPAN + push) and is_equal_approx(ShoulderSpan.of(mecha), push),
		"set '%s' shoulders at Standard's default 1.42, pushed out %.2f" % [suffix, push])
	_check(is_equal_approx(absf(mecha.get_node("LegRight").position.x), HIP_SPAN), "set '%s' hips at 0.74" % suffix)
	_check(pmm.skinned_sections().is_empty(), "set '%s' draws on the pivot frames" % suffix)
	for leg in ["LegLeft/ArmorMesh", "LegLeft/ShinLeft/ArmorMesh"]:
		_check(_half_width(mecha.get_node(leg)) <= HIP_SPAN - 0.15, "set '%s' %s leaves a gap between the legs (%.2f m half width)" % [suffix, leg, _half_width(mecha.get_node(leg))])
	var torso_half := maxf(_half_width(mecha.get_node("Body/ArmorMesh/").find_child("BodySideL", true, false)), 0.0)
	_check(SHOULDER_SPAN - 0.39 - torso_half >= 0.1, "set '%s' upper arm clears the torso" % suffix)
	# ADR 0008: models are authored in metres on the shared layout and drawn 1:1.
	var shin_mesh := mecha.get_node("LegLeft/ShinLeft/ArmorMesh").find_child("ShinShell", true, false) as Node3D
	var drawn := shin_mesh.global_transform.basis.get_scale() / mecha.scale
	_check(drawn.is_equal_approx(Vector3.ONE), "set '%s' limb armour is drawn at scale 1.0" % suffix)
	_check(is_equal_approx(mecha.get_node("ArmLeft/ForearmLeft").position.y, -1.05), "set '%s' elbow spacing" % suffix)
	_check(is_equal_approx(mecha.get_node("LegLeft/ShinLeft").position.y, -1.675), "set '%s' knee spacing" % suffix)
	_check(is_equal_approx(mecha.get_node("LegUnit/Socket_Waist").position.y, 4.251), "set '%s' the legs carry the waist" % suffix)
	for limb in ["ArmLeft", "ArmRight/ForearmRight", "LegLeft", "LegRight/ShinRight", "LegLeft/ShinLeft/FootLeft"]:
		for box in ["FrameMesh", "ArmorMesh"]:
			var k: float = mecha.get_node("%s/%s" % [limb, box]).transform.basis.get_scale().y
			_check(absf(k - MechaScaleSystem.LIMB_WORLD_SCALE) < 0.001, "set '%s' %s/%s uses the limb unit" % [suffix, limb, box])
	for box in ["FrameMesh", "ArmorMesh"]:
		_check(absf(mecha.get_node("Body/" + box).transform.basis.get_scale().y - MechaScaleSystem.WORLD_SCALE) < 0.001, "set '%s' Body/%s keeps its size" % [suffix, box])
	var fist := FrameVariantResolver.hand_mount_local_for(mecha)
	_check(gun.position.distance_to(fist) < 0.01 and absf(gun.scale.y - WeaponVisualFactory.ARM_MOUNT_SCALE) < 0.001, "set '%s' the held gun sits in the fist" % suffix)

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
	# The pelvis armour stands between torso and thighs and goes with the leg armour.
	var shell := mecha.get_node("LegUnit/PelvisArmor").find_child("PelvisShell", true, false) as MeshInstance3D
	var hips_y: float = (mecha.get_node("LegUnit/Socket_Hip_L") as Node3D).position.y
	var waist_y: float = (mecha.get_node("LegUnit/Socket_Waist") as Node3D).position.y
	_check(hips_y + shell.mesh.get_aabb().end.y < waist_y, "set '%s' pelvis armour stays below the waist (%.2f m to spare)" % [suffix, waist_y - hips_y - shell.mesh.get_aabb().end.y])
	pmm.call("_show_inner_frame", "leg_left")
	_check(not shell.is_visible_in_tree(), "set '%s' broken leg armour takes the pelvis armour with it" % suffix)
	loadout["leg"]["armor"] = null
	pmm.refresh_from_loadout(loadout)
	await get_tree().process_frame
	_check(mecha.get_node("LegUnit/PelvisArmor").get_child_count() == 0, "set '%s' no leg armour, no pelvis armour" % suffix)
	# Every set carries its main team lamp on the head (SideLamp), lit.
	await get_tree().process_frame
	_check(SideLamp.has_main_lamp(mecha), "set '%s' shows its main lamp on the head" % suffix)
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
