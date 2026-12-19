extends Node
## Unit test for MechLoadRules (plan Step 3): weight vs Leg Unit capacity.

const MechLoadRulesScript = preload("res://scripts/systems/mech_load_rules.gd")

var _checks := 0
var _fails := 0


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("LOAD_RULES OK: %s" % message)
	else:
		_fails += 1
		push_error("LOAD_RULES FAIL: %s" % message)


func _ready() -> void:
	_test_speed_curve()
	_test_hard_limit()
	print("LOAD_RULES SUMMARY: %d checks, %d failed" % [_checks, _fails])
	if _fails == 0:
		print("LOAD_RULES PASS")
	else:
		print("LOAD_RULES FAIL")
	get_tree().quit(0 if _fails == 0 else 1)


func _test_speed_curve() -> void:
	_check(is_equal_approx(MechLoadRulesScript.speed_multiplier(50.0, 100.0), 1.0),
		"under capacity keeps full speed")
	_check(is_equal_approx(MechLoadRulesScript.speed_multiplier(100.0, 100.0), 1.0),
		"exactly at capacity keeps full speed")
	_check(is_equal_approx(MechLoadRulesScript.speed_multiplier(120.0, 100.0), 0.7),
		"120% load gives 0.7 (1 - 0.2 * 1.5)")
	_check(is_equal_approx(MechLoadRulesScript.speed_multiplier(150.0, 100.0), 0.3),
		"150% load gives 0.25 before floor, clamped up to 0.3")
	_check(is_equal_approx(MechLoadRulesScript.speed_multiplier(500.0, 100.0), 0.3),
		"heavy overload is floored at 0.3")
	_check(is_equal_approx(MechLoadRulesScript.speed_multiplier(80.0, 0.0), 1.0),
		"no leg capacity returns 1.0 so caller falls back")


func _test_hard_limit() -> void:
	_check(not MechLoadRulesScript.is_over_hard_limit(149.0, 100.0),
		"149% is not blocked")
	_check(not MechLoadRulesScript.is_over_hard_limit(150.0, 100.0),
		"exactly 150% is not blocked")
	_check(MechLoadRulesScript.is_over_hard_limit(151.0, 100.0),
		"151% is blocked from deploying")
	_check(not MechLoadRulesScript.is_over_hard_limit(999.0, 0.0),
		"no leg capacity never blocks (caller decides)")
