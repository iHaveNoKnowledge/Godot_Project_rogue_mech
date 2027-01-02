extends Node
## MECH CAMERA FRAMING VERIFY — one camera owns the follow target, and its framing depends only on the target.
##  1. Mech preset is at most 9.4 m and puts the mech left of the crosshair (offset x > 0).
##  2. Close-combat preset is closer than the mech preset.
##  3. Every entry point (target change, combat mode, pilot) frames the same mecha identically.
##  4. Close combat is read from the target's MechaCombat, so re-targeting keeps the punch-in.

const CameraRigScript := preload("res://scripts/camera/camera_rig.gd")
const MechaCombatScript := preload("res://scripts/mecha/mecha_combat.gd")
const CameraScene := preload("res://scenes/camera/mecha_camera.tscn")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("CAM_FRAMING OK: " + name)
	else:
		_fails += 1
		printerr("CAM_FRAMING FAIL: " + name)


func _framing(rig: Node) -> Array:
	return [rig._target_spring_length, rig._target_offset_x, rig._target_offset_y, rig._target_fov]


func _is_mech_framing(rig: Node) -> bool:
	return _framing(rig) == [CameraRigScript.MECHA_SPRING_LENGTH, CameraRigScript.MECHA_OFFSET_X, CameraRigScript.MECHA_OFFSET_Y, CameraRigScript.MECHA_FOV]


func _is_close_framing(rig: Node) -> bool:
	return _framing(rig) == [CameraRigScript.CLOSE_COMBAT_SPRING_LENGTH, CameraRigScript.CLOSE_COMBAT_OFFSET_X, CameraRigScript.CLOSE_COMBAT_OFFSET_Y, CameraRigScript.CLOSE_COMBAT_FOV]


func _make_mecha(node_name: String) -> CharacterBody3D:
	var mecha := CharacterBody3D.new()
	mecha.name = node_name
	mecha.add_to_group("mecha")
	add_child(mecha)
	var combat := Node.new()
	combat.name = "MechaCombat"
	combat.set_script(MechaCombatScript)
	mecha.add_child(combat)
	return mecha


func _ready() -> void:
	var rig: Node3D = CameraScene.instantiate()
	add_child(rig)
	await get_tree().process_frame
	await get_tree().process_frame

	var spring: float = CameraRigScript.MECHA_SPRING_LENGTH
	_check(spring <= 9.4, "mech camera spring is at most 9.4 m (got %.2f)" % spring)
	_check(CameraRigScript.MECHA_OFFSET_X > 0.0, "camera offset puts the mech left of the crosshair")
	_check(CameraRigScript.CLOSE_COMBAT_SPRING_LENGTH < spring, "close-combat preset stays closer than the default")

	var mecha := _make_mecha("VerifyMecha")
	var combat: Node = mecha.get_node("MechaCombat")
	var pilot := CharacterBody3D.new()
	pilot.name = "VerifyPilot"
	pilot.add_to_group("pilot")
	add_child(pilot)
	GameManager.active_player_mecha = mecha
	await get_tree().process_frame

	# Entry 1: the mech is boarded (camera_target_changed).
	EventBus.camera_target_changed.emit(mecha)
	_check(_is_mech_framing(rig), "boarding the mech frames it with the mech preset")

	# Entry 2: the pilot is on foot, then combat mode starts with the mech as target. Must not keep pilot framing.
	EventBus.camera_target_changed.emit(pilot)
	_check(_framing(rig)[0] == CameraRigScript.PILOT_SPRING_LENGTH, "pilot target uses the pilot preset")
	EventBus.camera_mode_changed.emit("combat")
	_check(_is_mech_framing(rig), "combat-mode entry with the mech frames it, same as boarding")

	# Entry 3: close combat toggled on the mech itself.
	combat.set_combat_mode(MechaCombatScript.Mode.CLOSE_COMBAT)
	_check(_is_close_framing(rig), "close combat on the mech uses the close-combat preset")
	_check(rig.shake_amount > 0.0, "entering close combat gives the camera its punch-in shake")

	# Entry 4: re-boarding while still in close combat must keep the punch-in (the mech's state decides).
	EventBus.camera_target_changed.emit(mecha)
	_check(_is_close_framing(rig), "re-targeting a mech already in close combat keeps close-combat framing")

	# Entry 5: back to ranged restores the mech preset.
	combat.set_combat_mode(MechaCombatScript.Mode.RANGED)
	_check(_is_mech_framing(rig), "leaving close combat restores the mech preset")

	# Pilot framing must stay unchanged.
	EventBus.camera_target_changed.emit(pilot)
	_check(_framing(rig)[0] == CameraRigScript.PILOT_SPRING_LENGTH and _framing(rig)[3] == CameraRigScript.PILOT_FOV, "pilot preset is unchanged")

	print("CAM_FRAMING SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
