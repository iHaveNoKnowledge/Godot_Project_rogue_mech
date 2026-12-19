extends Node
## CAMPAIGN C5 BALANCE DATA VERIFY.
##
## Proves: the default balance resource loads from disk, its values are valid,
## the config helpers feed the owners the right keys, and out-of-range values are
## detected so a bad tuning edit cannot pass silently.

const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5_BAL OK: " + name)
	else:
		_fails += 1
		printerr("C5_BAL FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var bal := CampaignC5Balance.load_default()
	_check(bal != null and bal is CampaignC5Balance, "default balance resource loads from disk")
	_check(bal.is_valid(), "default balance values are in a playable range")
	_check(bal.hire_cost_per_grunt == 15 and is_equal_approx(bal.grunt_loss_rate, 0.5), "placeholder hire price and loss rate match the resource file")
	_check(bal.segment_days >= 1, "Battle Segment has at least one day")
	_check(is_equal_approx(float(bal.round_config()["loss_rate"]), bal.grunt_loss_rate), "round_config carries the loss rate")
	_check(int(bal.tactical_config()["withdraw_heat"]) == bal.withdraw_heat, "tactical_config carries the withdrawal heat")

	var bad := CampaignC5Balance.new()
	bad.grunt_loss_rate = 0.0
	_check(not bad.is_valid(), "a zero loss rate is rejected")
	bad.grunt_loss_rate = 0.5
	bad.segment_days = 0
	_check(not bad.is_valid(), "a zero-day Battle Segment is rejected")
	bad.segment_days = 2
	bad.hire_cost_per_grunt = -1
	_check(not bad.is_valid(), "a negative hire price is rejected")

	print("CAMPAIGN_C5_BALANCE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_BALANCE_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_BALANCE_TESTS_PASSED")
		get_tree().quit(0)
