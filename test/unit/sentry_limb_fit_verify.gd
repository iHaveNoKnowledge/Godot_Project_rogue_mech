extends Node
## SENTRY LIMB FIT VERIFY (ArmorFrameFit) — the WA-52 Sentry's arm and leg armour encloses every frame's limb
## segment in width and depth, thin or thick:
##  1. Each segment ships a FitCavity marker and is fitted (scaled) in width and depth only, never in length.
##  2. On every frame the shell (with its liner) is at least as wide and deep as the frame segment it covers.
##  3. The arms hug the frame: their outside is only a little past it. The legs keep their drawn size on the Medium
##     frame, which their plates were drawn round.
##  4. The floating pauldron is never scaled by the fit.

const ArmorFrameFit = preload("res://scripts/mecha/armor_frame_fit.gd")
const FRAMES := ["01", "02", "03", "04", "05"]
const SEGMENTS := {"ArmLeft": "UpperArmShell", "ArmLeft/ForearmLeft": "ForearmShell", "LegLeft": "ThighShell",
	"LegLeft/ShinLeft": "ShinShell", "LegLeft/ShinLeft/FootLeft": "FootShell"}

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FIT FAIL: " + msg)


func _mech(frame: String) -> Node3D:
	var m: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(m)
	m.process_mode = Node.PROCESS_MODE_DISABLED
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var section := "leg_left" if slot == "leg" else String(slot)
		var f: Dictionary = GlobalData.get_frame_catalog_entry("frame_%s_%s" % [section, frame]).duplicate()
		f["equipped"] = true
		var a: Dictionary = GlobalData.get_armor_catalog_entry("wanzer_%s_002" % section).duplicate()
		if not a.is_empty():
			a["equipped"] = true
		loadout[slot] = {"frame": f, "armor": a}
	m.get_node("PartMeshManager").refresh_from_loadout(loadout)
	return m


func _shell_box(armor: Node3D, shell_name: String) -> AABB:
	var shell := armor.find_child(shell_name, true, false)
	return ArmorFrameFit.subtree_local_aabb(shell, armor) if shell != null else AABB()


func _ready() -> void:
	for f in FRAMES:
		if GlobalData.get_frame_catalog_entry("frame_arm_left_" + f).is_empty():
			continue
		var m := _mech(f)
		await get_tree().process_frame
		for seg in SEGMENTS:
			var node := m.get_node_or_null(seg) as Node3D
			if node == null:
				continue
			var armor := node.get_node("ArmorMesh") as Node3D
			var frame_box := ArmorFrameFit.subtree_local_aabb(node.get_node("FrameMesh"), armor)
			var shell_box := _shell_box(armor, SEGMENTS[seg])
			var what := "frame %s %s" % [f, SEGMENTS[seg]]
			_check(ArmorFrameFit.find_cavity(armor) != null, what + " ships a fit cavity")
			var root: Node = armor.find_child(SEGMENTS[seg], true, false)
			while root.get_parent() != armor:
				root = root.get_parent()
			var s := (root as Node3D).transform.basis.get_scale() * MechaScaleSystem.LIMB_WORLD_SCALE
			_check(absf(s.y - 1.0) < 0.001, what + " keeps its length (y %.3f)" % s.y)
			for axis in [0, 2]:
				var lo: float = shell_box.position[axis] - frame_box.position[axis]
				var hi: float = frame_box.end[axis] - shell_box.end[axis]
				_check(lo <= 0.005 and hi <= 0.005,
					"%s encloses the frame on %s (frame %.2f..%.2f, armour %.2f..%.2f)" % [what, "xz"[axis / 2],
					frame_box.position[axis], frame_box.end[axis], shell_box.position[axis], shell_box.end[axis]])
			if seg.begins_with("Arm"):
				for axis in [0, 2]:
					var over := maxf(-shell_box.position[axis], shell_box.end[axis]) - maxf(-frame_box.position[axis], frame_box.end[axis])
					_check(over <= 0.08, "%s hugs the frame on %s (%.3f past it)" % [what, "xz"[axis / 2], over])
			elif f == "03":
				_check(absf(s.x - 1.0) < 0.06 and absf(s.z - 1.0) < 0.06, what + " keeps its drawn size on Medium (%s)" % str(s))
		var pivot := m.get_node("ArmLeft/ArmorMesh").find_child("PauldronPivot", true, false) as Node3D
		_check(pivot != null and pivot.get_meta(ArmorFrameFit.EXEMPT_META, false), "frame %s pauldron is exempt from the fit" % f)
		m.queue_free()
		await get_tree().process_frame
	print("FIT SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
