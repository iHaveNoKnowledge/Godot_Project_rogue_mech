extends Node
## LEGS FACING STRAFE STABILITY VERIFY — a pure strafe (A or D) sits exactly on the
## 90 deg forward/reverse boundary. Travel that wobbles a degree either side of it
## must not flip the legs between +90 and -90 every frame (legs spinning like a top)
## or toggle between the clip run and the procedural reverse gait.
##  1. Strafe right with +-1 deg wobble: reverse flag toggles at most once.
##  2. Same wobble: legs settle near -90 deg and hold still once settled.
##  3. Strafe left with wobble: same, mirrored.
##  4. Travel well behind the aim still switches to reverse (hysteresis is not a lock).
##  5. Travel back in front switches reverse off again.
##  6. Legs stay within 90 deg of aim the whole time.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("LEGS_STRAFE OK: " + name)
	else:
		_fails += 1
		printerr("LEGS_STRAFE FAIL: " + name)


## Velocity whose travel yaw is `rel` radians from an aim of 0 (yaw 0 faces -Z).
func _vel_at(rel: float) -> Vector3:
	return Vector3(-sin(rel), 0.0, -cos(rel)) * 6.0


func _wobble_run(base_rel: float, steps: int) -> Dictionary:
	var legs := MechaLegsFacing.new()
	var toggles := 0
	var max_jump := 0.0
	var max_abs := 0.0
	var prev_rev := legs.is_reverse
	var prev_yaw := legs.leg_yaw
	for i in range(steps):
		var wobble := deg_to_rad(1.0) * (1.0 if i % 2 == 0 else -1.0)
		legs.step(1.0 / 60.0, 0.0, _vel_at(base_rel + wobble))
		if legs.is_reverse != prev_rev:
			toggles += 1
		prev_rev = legs.is_reverse
		# Skip the first half second: that is the normal turn from 0 toward 90 deg. After it, a
		# steady strafe must hold still (the bug kept jumping ~0.37 rad every step).
		if i >= 30:
			max_jump = maxf(max_jump, absf(wrapf(legs.leg_yaw - prev_yaw, -PI, PI)))
		prev_yaw = legs.leg_yaw
		max_abs = maxf(max_abs, absf(legs.leg_yaw))
	return {"toggles": toggles, "max_jump": max_jump, "final": legs.leg_yaw, "max_abs": max_abs}


func _ready() -> void:
	await get_tree().process_frame

	# Strafe right (D): travel yaw -90 deg relative to aim.
	var right := _wobble_run(-PI * 0.5, 120)
	_check(int(right["toggles"]) <= 1, "strafe right wobble toggles reverse at most once (got %d)" % int(right["toggles"]))
	_check(absf(float(right["final"]) + PI * 0.5) < 0.2, "strafe right legs settle near -90 deg (got %.3f)" % float(right["final"]))
	_check(float(right["max_jump"]) < 0.05, "strafe right legs hold still once settled (max step %.3f rad)" % float(right["max_jump"]))

	# Strafe left (A): travel yaw +90 deg relative to aim.
	var left := _wobble_run(PI * 0.5, 120)
	_check(int(left["toggles"]) <= 1, "strafe left wobble toggles reverse at most once (got %d)" % int(left["toggles"]))
	_check(absf(float(left["final"]) - PI * 0.5) < 0.2, "strafe left legs settle near +90 deg (got %.3f)" % float(left["final"]))
	_check(float(left["max_jump"]) < 0.05, "strafe left legs hold still once settled (max step %.3f rad)" % float(left["max_jump"]))

	# Clearly behind the aim still reverses; clearly in front switches back.
	var legs := MechaLegsFacing.new()
	for i in range(60):
		legs.step(1.0 / 60.0, 0.0, _vel_at(deg_to_rad(135.0)))
	_check(legs.is_reverse, "travel 135 deg off aim is reverse")
	for i in range(60):
		legs.step(1.0 / 60.0, 0.0, _vel_at(deg_to_rad(45.0)))
	_check(not legs.is_reverse, "travel 45 deg off aim is forward again")

	# Release regression: A+S (reverse) then pure A / D+S then pure D must leave reverse, so the
	# forward run clip (not the procedural backward gait) is chosen.
	for side in [1.0, -1.0]:
		var rl := MechaLegsFacing.new()
		for i in range(60):
			rl.step(1.0 / 60.0, 0.0, _vel_at(side * deg_to_rad(135.0)))
		_check(rl.is_reverse, "diagonal back (side %+d) is reverse" % int(side))
		for i in range(60):
			rl.step(1.0 / 60.0, 0.0, _vel_at(side * PI * 0.5))
		_check(not rl.is_reverse, "pure strafe after diagonal back (side %+d) is forward / run clip" % int(side))
		_check(absf(rl.leg_yaw - side * PI * 0.5) < 0.2, "pure strafe legs at %+d x 90 deg" % int(side))
	var back_only := MechaLegsFacing.new()
	for i in range(120):
		back_only.step(1.0 / 60.0, 0.0, _vel_at(PI))
	_check(back_only.is_reverse, "S alone stays reverse")

	var max_abs := maxf(float(right["max_abs"]), float(left["max_abs"]))
	_check(max_abs <= PI * 0.5 + 0.001, "legs stay within 90 deg of aim (max %.3f)" % max_abs)

	print("LEGS_STRAFE SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
