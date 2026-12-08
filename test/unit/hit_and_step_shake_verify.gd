extends Node
## HIT & STEP SHAKE VERIFY — a landed melee strike and each planted foot shake the camera.
##
## 1. A landed strike kicks the camera, harder for heavier weapons (fist < heat blade).
## 2. A foot touching down thumps the camera by a small, fixed amount.
## 3. With no camera rig in the scene, both are silent and do not crash.

const WeaponManagerScript = preload("res://scripts/mecha/weapon_manager.gd")
const MechaAnimationScript = preload("res://scripts/mecha/mecha_animation.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SHAKE OK: " + name)
	else:
		_fails += 1
		printerr("SHAKE FAIL: " + name)


class FakeRig extends Node:
	var last: float = -1.0
	var calls: int = 0
	func add_shake(amount: float) -> void:
		last = amount
		calls += 1


func _ready() -> void:
	var rig := FakeRig.new()
	rig.add_to_group("camera_rig")
	add_child(rig)

	var fist := WeaponManagerScript.hit_shake_for_damage(8.0)
	var blade := WeaponManagerScript.hit_shake_for_damage(50.0)
	_check(fist > 0.0, "a bare-fist hit shakes the camera (%.2f)" % fist)
	_check(blade > fist, "a heat blade hit shakes harder than a fist (%.2f > %.2f)" % [blade, fist])
	_check(WeaponManagerScript.hit_shake_for_damage(500.0) <= 0.4, "hit shake is capped")

	WeaponManagerScript.shake_camera_on_hit(get_tree(), 50.0)
	_check(rig.calls == 1 and is_equal_approx(rig.last, blade), "a landed hit adds its shake to the camera rig")

	MechaAnimationScript.shake_camera_on_step(get_tree())
	_check(rig.calls == 2 and is_equal_approx(rig.last, MechaAnimationScript.STEP_SHAKE), "a footfall adds the step shake to the camera rig")
	_check(MechaAnimationScript.STEP_SHAKE > 0.0 and MechaAnimationScript.STEP_SHAKE < 0.15, "footfall shake is a light thump (%.2f)" % MechaAnimationScript.STEP_SHAKE)

	rig.remove_from_group("camera_rig")
	WeaponManagerScript.shake_camera_on_hit(get_tree(), 50.0)
	MechaAnimationScript.shake_camera_on_step(get_tree())
	_check(rig.calls == 2, "with no camera rig, hits and steps are silent")

	print("HIT_AND_STEP_SHAKE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
