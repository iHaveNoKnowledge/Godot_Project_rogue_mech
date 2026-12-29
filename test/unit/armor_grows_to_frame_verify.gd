extends Node3D
## Every armour set on every frame of the catalog, and on frames blown up past any of them: "bare frames may look smaller, but in
## armour they must be equal" and "the armour must go on any frame" (owner, 2026-12-28).
##  1. Each shell is the size it was drawn on every frame it has room for: the same on frame 01 as on 03 and 04.
##  2. No shell is ever smaller than drawn.
##  3. Inside each shell's straight part no frame, not the thickest nor one 1.4 times thicker, comes through the armour.

const Fit := preload("res://scripts/mecha/armor_frame_fit.gd")
const SHELLS := {"ArmLeft": "UpperArmShell", "ArmLeft/ForearmLeft": "ForearmShell", "LegLeft": "ThighShell", "LegLeft/ShinLeft": "ShinShell"}

const SETS := ["wanzer_%s_001", "wanzer_%s", "wanzer_%s_002", "tankmech_%s"]

var _set := ""
var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("%s %s: %s" % ["PASS" if ok else "FAIL", _set.replace("_%s", ""), msg])


func _wear(frame_id: String) -> Node3D:
	var m: Node3D = load("res://scenes/mecha/mecha_base.tscn").instantiate()
	add_child(m)
	m.process_mode = Node.PROCESS_MODE_DISABLED
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var section := "leg_left" if slot == "leg" else String(slot)
		var frame: Dictionary = GlobalData.get_frame_catalog_entry("frame_%s_%s" % [section, frame_id]).duplicate()
		var armor: Dictionary = GlobalData.get_armor_catalog_entry(_set % section).duplicate()
		frame["equipped"] = true
		armor["equipped"] = true
		loadout[slot] = {"frame": frame, "armor": armor}
	m.get_node("PartMeshManager").refresh_from_loadout(loadout)
	return m


func _shell_size(joint: Node3D, shell: String) -> Vector3:
	var armor := joint.get_node("ArmorMesh") as Node3D
	return Fit.subtree_local_aabb(armor.find_child(shell, true, false), joint).size


## How far (metres) the frame comes through the shell's room on its worst side; under 0 is room to spare.
func _through(joint: Node3D) -> float:
	var armor := joint.get_node("ArmorMesh") as Node3D
	var room := Fit.cavity_local_aabb(Fit.find_room(armor), joint)
	var frame := Fit.surface_between(joint.get_node("FrameMesh"), joint, room.position.y, room.end.y)
	return maxf(maxf(room.position.x - frame.position.x, frame.end.x - room.end.x), maxf(room.position.z - frame.position.z, frame.end.z - room.end.z))


func _ready() -> void:
	for s in SETS:
		_set = s
		await _check_set()
	print("armor_grows_to_frame_verify: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _check_set() -> void:
	var drawn := {}
	for id in ["01", "02", "03", "04"]:
		var m := _wear(id)
		await get_tree().process_frame
		for path: String in SHELLS:
			var joint := m.get_node(path) as Node3D
			var size := _shell_size(joint, SHELLS[path])
			if id == "01":
				drawn[path] = size
			var over := size / (drawn[path] as Vector3)
			_check(over.x > 0.999 and over.z > 0.999, "frame %s %s is not smaller than drawn (x %.2f, z %.2f)" % [id, SHELLS[path], over.x, over.z])
			if id in ["03", "04"]:
				_check(over.is_equal_approx(Vector3.ONE), "frame %s wears %s at the same size as frame 01 (%.2f x %.2f m)" % [id, SHELLS[path], size.x, size.z])
			_check(_through(joint) < 0.002, "frame %s stays inside %s (%.3f m to spare)" % [id, SHELLS[path], -_through(joint)])
		m.queue_free()
		await get_tree().process_frame
	# A frame nobody has built yet: every member 1.4 times as thick as the thickest.
	var big := _wear("02")
	for path: String in SHELLS:
		var joint := big.get_node(path) as Node3D
		var frame := joint.get_node("FrameMesh") as Node3D
		frame.scale = frame.scale * Vector3(1.4, 1.0, 1.4)
		var before := _shell_size(joint, SHELLS[path])
		var armor := joint.get_node("ArmorMesh") as Node3D
		Fit.fit_container(armor, Fit.frame_box(armor, frame))
		var after := _shell_size(joint, SHELLS[path])
		_check(_through(joint) < 0.002, "a frame 1.4 times thicker still fits %s: it grew from %.2f x %.2f to %.2f x %.2f m" % [SHELLS[path], before.x, before.z, after.x, after.z])
		_check(is_equal_approx(before.y, after.y), "%s never changes length" % SHELLS[path])
	var pod := big.get_node("ArmLeft/ArmorMesh").find_child("PauldronPivot", true, false) as Node3D
	_check(pod != null and pod.get_meta(Fit.EXEMPT_META, false), "the level shoulder is left out of the arm's fit")
	big.queue_free()
	await get_tree().process_frame
