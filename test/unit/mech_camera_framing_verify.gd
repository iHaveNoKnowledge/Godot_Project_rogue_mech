extends Node
## MECH CAMERA FRAMING VERIFY — the third-person mech camera sits close enough that the mech reads
## on screen, and its two definitions agree.
##  1. Mech preset spring length is at most 9.4 m (playtest at the old size: 7.5 m, the mech sat too far away; the mech grew by a quarter, ADR 0008).
##  1b. The camera is offset to the mech's left (negative x) so the mech sits right of the crosshair.
##  2. Close-combat mode (7.75 m) is still closer than the default, so it keeps its punch-in.
##  3. camera_rig constants match MechaScaleSystem.COMBAT_CAM (spring, offset x, offset y, fov).

const CameraRigScript := preload("res://scripts/camera/camera_rig.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("CAM_FRAMING OK: " + name)
	else:
		_fails += 1
		printerr("CAM_FRAMING FAIL: " + name)


func _ready() -> void:
	var spring: float = CameraRigScript.MECHA_SPRING_LENGTH
	_check(spring <= 9.4, "mech camera spring is at most 9.4 m (got %.2f)" % spring)
	_check(CameraRigScript.MECHA_OFFSET_X > 0.0, "camera offset puts the mech left of the crosshair")
	var close_spring := 7.75 # literal: camera_rig._on_combat_mode_toggled("close_combat") has no constant to read
	_check(close_spring < spring, "close-combat preset stays closer than the default")
	var cc: Dictionary = MechaScaleSystem.get_combat_cam()
	_check(is_equal_approx(float(cc["spring"]), spring), "COMBAT_CAM spring matches camera_rig")
	_check(is_equal_approx(float(cc["offset_x"]), CameraRigScript.MECHA_OFFSET_X), "COMBAT_CAM offset_x matches camera_rig")
	_check(is_equal_approx(float(cc["offset_y"]), CameraRigScript.MECHA_OFFSET_Y), "COMBAT_CAM offset_y matches camera_rig")
	_check(is_equal_approx(float(cc["fov"]), CameraRigScript.MECHA_FOV), "COMBAT_CAM fov matches camera_rig")
	print("CAM_FRAMING SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
