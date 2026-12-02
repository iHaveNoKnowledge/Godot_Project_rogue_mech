extends Node
## LEGS YAW APPLY VERIFY — the lower-body offset added to each hip must not
## accumulate across frames, whether or not the gait rewrote the hip yaw.
##  1. Offset is added on top of a gait-written base.
##  2. A gait that rewrites the hip each frame does not stack the offset.
##  3. A frame where the gait leaves the hip alone removes the old offset.
##  4. Zero offset restores the gait's own yaw exactly.
##  5. A gait that eases from the current hip yaw (procedural reverse walk) does not stack it.
##  6. _animate_pose strips the old offset before the gait and applies the new one after.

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

	# 5. The procedural gait (backward walking) eases the hip yaw from its CURRENT value. If last
	#    frame's offset is still on the hip when the gait reads it, the offset stacks every frame
	#    (steady state = swivel + offset / lerp weight) and the legs spin. A frame is strip -> gait ->
	#    apply, so the gait only ever sees its own value.
	var swivel := 0.1
	var offset := deg_to_rad(45.0) # diagonal backward travel
	for i in range(240):
		anim._strip_leg_yaw()
		left.rotation.y = lerp_angle(left.rotation.y, swivel, 0.2)
		right.rotation.y = lerp_angle(right.rotation.y, swivel, 0.2)
		anim._apply_leg_yaw(offset)
	_check(absf(wrapf(left.rotation.y - (swivel + offset), -PI, PI)) < 0.02
		and absf(wrapf(right.rotation.y - (swivel + offset), -PI, PI)) < 0.02,
		"easing gait settles at swivel + offset, no stacking (got %.3f, want %.3f)" % [left.rotation.y, swivel + offset])

	# 6. _animate_pose strips the offset before any gait runs and applies it after.
	var src: String = (MechaAnimationScript as GDScript).source_code
	var body_start := src.find("func _animate_pose(")
	var body_end := src.find("\nfunc ", body_start + 1)
	var body := src.substr(body_start, body_end - body_start)
	var i_strip := body.find("_strip_leg_yaw()")
	var i_gait := body.find("_update_clip_animation(")
	var i_apply := body.find("_apply_leg_yaw(")
	_check(i_strip >= 0 and i_gait > i_strip and i_apply > i_gait,
		"_animate_pose order is strip -> gait -> apply")

	# 7. The lower body is one unit: with leg yaw +90 deg both hips yaw equally AND swing around the
	#    waist (midpoint), so the feet move sideways together instead of rotating in place.
	var unit_anim = MechaAnimationScript.new()
	var ul := Node3D.new()
	var ur := Node3D.new()
	ul.position = Vector3(-1.0, 0.5, 0.2)
	ur.position = Vector3(1.0, 0.5, 0.2)
	add_child(ul)
	add_child(ur)
	unit_anim.leg_left = ul
	unit_anim.leg_right = ur
	unit_anim._apply_leg_yaw(0.0)
	unit_anim._apply_leg_yaw(PI * 0.5)
	_check(is_equal_approx(ul.rotation.y, ur.rotation.y), "both hips get the same yaw")
	# Rotating (-1,0) and (+1,0) by +90 deg about Y puts them at (0,+1) and (0,-1) in x/z
	# (Y rotation: x' = x cos + z sin, z' = -x sin + z cos), i.e. left foot behind/front swapped.
	var want_l := Vector3(-1.0, 0.0, 0.0).rotated(Vector3.UP, PI * 0.5)
	var want_r := Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, PI * 0.5)
	_check(absf(ul.position.x - want_l.x) < 0.001 and absf(ul.position.z - (0.2 + want_l.z)) < 0.001
		and absf(ur.position.x - want_r.x) < 0.001 and absf(ur.position.z - (0.2 + want_r.z)) < 0.001,
		"hip positions swing around the waist point")
	_check(absf(ul.position.x) < 0.001 and absf(ur.position.x) < 0.001 and is_equal_approx(ul.position.y, 0.5),
		"at +90 deg the hips line up front to back, not side by side")
	var gap_before := 2.0
	_check(is_equal_approx(ul.position.distance_to(ur.position), gap_before), "hip spacing is preserved (rigid unit)")
	unit_anim._apply_leg_yaw(0.0)
	_check(ul.position.is_equal_approx(Vector3(-1.0, 0.5, 0.2)) and ur.position.is_equal_approx(Vector3(1.0, 0.5, 0.2)),
		"zero yaw restores the rest hip positions")
	unit_anim.free()

	anim.free()
	print("LEGS_YAW_APPLY SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
