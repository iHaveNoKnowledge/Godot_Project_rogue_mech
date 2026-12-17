extends Node
## PER-SECTION SKINNED FRAME VERIFY — changing one section's frame changes only that section.
##  1. A Standard section is drawn by the skinned model, a Heavy section keeps its pivot frame.
##  2. Mixed mech: the skinned rig shows only the Standard sections' meshes; the Heavy arm's rig meshes
##     hide, its pivot FrameMesh shows, the Standard pivots' FrameMesh hide.
##  3. Swapping the Heavy arm back to Standard moves only the arm back onto the skinned model.
##  4. No Standard section at all: the whole mech draws on pivots (every pivot FrameMesh visible).

const AttackRigDisplayScript := preload("res://scripts/mecha/attack_rig_display.gd")
const PartMeshManagerScript := preload("res://scripts/mecha/part_mesh_manager.gd")

const STANDARD := "Standard Frame"
const HEAVY := "Heavy Frame"
const PIVOT_PATHS: Array = [
	"Head", "Body", "ArmLeft", "ArmRight", "LegLeft", "LegRight",
	"ArmLeft/ForearmLeft", "ArmRight/ForearmRight", "LegLeft/ShinLeft", "LegRight/ShinRight",
	"LegLeft/ShinLeft/FootLeft", "LegRight/ShinRight/FootRight",
]

var _fails := 0
var _checks := 0
var _pmm: Node = null


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("PER_SECTION OK: " + name)
	else:
		_fails += 1
		printerr("PER_SECTION FAIL: " + name)


func _ready() -> void:
	# No frame type ships a skinned model since ADR 0008; the display still supports one, so register it here.
	FrameVariantData.skinned_model_by_frame_type["Standard Frame"] = "res://scenes/mecha/animations/innerframe_attack_clips.glb"
	await get_tree().process_frame
	var mecha := Node3D.new()
	add_child(mecha)
	var pivots := {}
	for p in PIVOT_PATHS:
		var n := Node3D.new()
		n.name = p.get_file()
		var parent: Node = mecha if p.get_base_dir() == "" else pivots[p.get_base_dir()]
		parent.add_child(n)
		n.position = FrameVariantData.STANDARD_REST[p]
		pivots[p] = n
		var frame := Node3D.new()
		frame.name = "FrameMesh"
		n.add_child(frame)
	_pmm = PartMeshManagerScript.new()
	_pmm.name = "PartMeshManager"
	mecha.add_child(_pmm)
	for s in GlobalData.VISUAL_SECTIONS:
		_pmm.slot_frame_types[s] = STANDARD
	_pmm.slot_frame_types["arm_left"] = HEAVY
	var display = AttackRigDisplayScript.new()
	mecha.add_child(display)
	var joints := {"original_body_pos": (pivots["Body"] as Node3D).position}

	# 1. Decision.
	_check(_pmm.skinned_sections() == ["body", "head", "arm_right", "leg_left", "leg_right"],
		"the Heavy left arm is the only section left off the skinned model")

	# 2. Mixed mech.
	_check(display.sync_skinned_frame(mecha, joints, false), "mixed mech still shows the skinned model")
	_check(_mesh_visible(display, "Arm_L_") == false, "Heavy arm's rig meshes hide")
	_check(_mesh_visible(display, "Arm_R_") == true, "Standard right arm's rig meshes show")
	_check(_mesh_visible(display, "Leg_L_") == true, "Standard left leg's rig meshes show")
	_check(_mesh_visible(display, "Body") == true, "Standard body's rig meshes show")
	_check(_frame_visible(mecha, "ArmLeft") == true, "Heavy arm keeps its pivot FrameMesh")
	_check(_frame_visible(mecha, "ArmRight") == false, "Standard right arm hides its pivot FrameMesh")
	_check(_frame_visible(mecha, "Body") == false, "Standard body hides its pivot FrameMesh")
	_check(_frame_visible(mecha, "LegLeft/ShinLeft/FootLeft") == false, "Standard foot hides its pivot FrameMesh")

	# 3. Swap the Heavy arm back to Standard.
	_pmm.slot_frame_types["arm_left"] = STANDARD
	_check(display.sync_skinned_frame(mecha, joints, false), "all-Standard mech is skinned again")
	_check(_mesh_visible(display, "Arm_L_") == true, "left arm meshes come back on the model")
	_check(_frame_visible(mecha, "ArmLeft") == false, "left arm pivot FrameMesh hides again")

	# 4. No Standard section: pivots draw the whole mech.
	for s in GlobalData.VISUAL_SECTIONS:
		_pmm.slot_frame_types[s] = HEAVY
	_check(display.sync_skinned_frame(mecha, joints, false) == false, "no Standard section leaves the skinned model")
	var all_on := true
	for p in ["Head", "Body", "ArmLeft", "ArmRight", "LegLeft", "LegRight"]:
		all_on = all_on and _frame_visible(mecha, p)
	_check(all_on, "every pivot FrameMesh is visible when nothing is skinned")

	print("PER_SECTION SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _frame_visible(mecha: Node3D, pivot: String) -> bool:
	var n := mecha.get_node_or_null(pivot + "/FrameMesh") as Node3D
	return n != null and n.visible


func _mesh_visible(display: Node, prefix: String) -> bool:
	var m := _find_mesh(display, prefix)
	return m != null and m.visible


func _find_mesh(node: Node, prefix: String) -> MeshInstance3D:
	for c in node.get_children():
		if c is MeshInstance3D and String(c.name).begins_with(prefix):
			return c
		var f := _find_mesh(c, prefix)
		if f != null:
			return f
	return null
