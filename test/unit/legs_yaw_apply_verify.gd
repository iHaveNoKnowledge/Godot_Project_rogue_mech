extends Node
## LEGS YAW APPLY VERIFY — the lower-body offset added to each hip must not
## accumulate across frames, whether or not the gait rewrote the hip yaw.
##  1. Offset is added on top of a gait-written base.
##  2. A gait that rewrites the hip each frame does not stack the offset.
##  3. A frame where the gait leaves the hip alone removes the old offset.
##  4. Zero offset restores the gait's own yaw exactly.

const MechaAnimationScript := preload("res://scripts/mecha/mecha_animation.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("LEGS_YAW_APPLY OK: " + name)
	else:
		_fails += 1
		printerr("LEGS_YAW_APPLY FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame

	var anim = MechaAnimationScript.new()
	var left := Node3D.new()
	var right := Node3D.new()
	anim.leg_left = left
	anim.leg_right = right
	add_child(left)
	add_child(right)

	# 1. Gait writes base 0.3, offset 0.5 is added on top.
	left.rotation.y = 0.3
	right.rotation.y = 0.3
	anim._apply_leg_yaw(0.5)
	_check(is_equal_approx(left.rotation.y, 0.8) and is_equal_approx(right.rotation.y, 0.8),
		"offset is added on top of the gait yaw")

	# 2. Gait rewrites base 0.3 again next frame; offset must not stack to 1.3.
	left.rotation.y = 0.3
	right.rotation.y = 0.3
	anim._apply_leg_yaw(0.5)
	_check(is_equal_approx(left.rotation.y, 0.8) and is_equal_approx(right.rotation.y, 0.8),
		"gait rewriting the hip each frame does not stack the offset")

	# 3. Gait leaves the hip alone (value still equals what we wrote): the old
	#    offset is removed, then the new one applied.
	anim._apply_leg_yaw(0.2)
	_check(is_equal_approx(left.rotation.y, 0.3 + 0.2) and is_equal_approx(right.rotation.y, 0.3 + 0.2),
		"untouched hip swaps the old offset for the new one")

	# 4. Zero offset restores the gait base exactly.
	anim._apply_leg_yaw(0.0)
	_check(is_equal_approx(left.rotation.y, 0.3) and is_equal_approx(right.rotation.y, 0.3),
		"zero offset restores the gait yaw")

	anim.free()
	print("LEGS_YAW_APPLY SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
