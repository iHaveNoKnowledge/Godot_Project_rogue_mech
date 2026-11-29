extends Node
## Unit test for RepairSystem.get_sell_price (plan Step 4, pure helper).

var _checks := 0
var _fails := 0


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("SELL_PRICE OK: %s" % message)
	else:
		_fails += 1
		push_error("SELL_PRICE FAIL: %s" % message)


func _ready() -> void:
	_check(RepairSystem.get_sell_price(100, 0.0) == 40,
		"pristine part sells for 40% of base")
	_check(RepairSystem.get_sell_price(100, 1.0) == 12,
		"wrecked part sells for 30% of that (12 of 100)")
	_check(RepairSystem.get_sell_price(100, 0.5) == 26,
		"half damage gives 26 (0.4 * (0.3 + 0.7*0.5) * 100)")
	_check(RepairSystem.get_sell_price(100, 2.0) == 12,
		"damage above 1.0 is clamped to wrecked")
	_check(RepairSystem.get_sell_price(100, -1.0) == 40,
		"negative damage is clamped to pristine")
	_check(RepairSystem.get_sell_price(0, 0.0) == 0,
		"zero base price sells for 0")
	_check(RepairSystem.get_sell_price(-50, 0.0) == 0,
		"negative base price sells for 0")
	_check(RepairSystem.get_sell_price(100, 0.2) >= RepairSystem.get_sell_price(100, 0.8),
		"more damage never sells for more")
	print("SELL_PRICE SUMMARY: %d checks, %d failed" % [_checks, _fails])
	print("SELL_PRICE PASS" if _fails == 0 else "SELL_PRICE FAIL")
	get_tree().quit(0 if _fails == 0 else 1)
