extends Node
## CAMPAIGN C5-E PLAYER MANPOWER POOL VERIFY (Phase C5-E).
##
## Proves: five-state accounting, atomic hire/commit/return/resolve, rejection
## leaves no partial change, bonus awards, and serialize round-trip with
## legacy-safe restore.

const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5E_POOL OK: " + name)
	else:
		_fails += 1
		printerr("C5E_POOL FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_reset()
	_test_hire_spends_and_adds()
	_test_hire_rejects_without_partial_change()
	_test_commit_and_return()
	_test_resolve_accounting()
	_test_award_is_free()
	_test_serialize_round_trip()
	_test_legacy_restore()
	_reset()

	print("CAMPAIGN_C5_PLAYER_MANPOWER_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_PLAYER_MANPOWER_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_PLAYER_MANPOWER_TESTS_PASSED")
		get_tree().quit(0)


func _reset() -> void:
	CampaignPlayerManpowerPool.reset()
	GlobalData.reset_run_data()


func _state() -> Dictionary:
	return CampaignPlayerManpowerPool.get_state()


func _test_hire_spends_and_adds() -> void:
	_reset()
	GlobalData.currency.credits = 200
	var r := CampaignPlayerManpowerPool.hire(3, 40)
	_check(bool(r.get("ok", false)) and int(r.get("cost", 0)) == 120, "hire 3 at 40 costs 120")
	_check(GlobalData.currency.credits == 80, "hire spends exactly the cost through the wallet")
	_check(int(_state()["available"]) == 3 and int(_state()["total"]) == 3, "hired Grunts become available and total")


func _test_hire_rejects_without_partial_change() -> void:
	_reset()
	GlobalData.currency.credits = 10
	var r := CampaignPlayerManpowerPool.hire(3, 40)
	_check(str(r.get("reason")) == "insufficient_credits", "hire without enough credits is rejected")
	_check(GlobalData.currency.credits == 10 and int(_state()["total"]) == 0, "rejected hire leaves wallet and pool unchanged")
	_check(not bool(CampaignPlayerManpowerPool.hire(0, 40).get("ok", true)), "hire of zero is rejected")
	_check(not bool(CampaignPlayerManpowerPool.hire(1, -5).get("ok", true)), "negative price is rejected")


func _test_commit_and_return() -> void:
	_reset()
	CampaignPlayerManpowerPool.award(10)
	_check(bool(CampaignPlayerManpowerPool.commit(4).get("ok", false)), "commit 4 of 10 succeeds")
	var s := _state()
	_check(int(s["available"]) == 6 and int(s["committed"]) == 4 and int(s["total"]) == 10, "commit moves available to committed, total unchanged")
	_check(not bool(CampaignPlayerManpowerPool.commit(7).get("ok", true)), "commit beyond available is rejected")
	_check(int(_state()["committed"]) == 4, "rejected commit leaves committed unchanged")
	_check(bool(CampaignPlayerManpowerPool.return_committed(4).get("ok", false)), "returning all committed succeeds")
	_check(int(_state()["available"]) == 10 and int(_state()["lost"]) == 0, "returned Grunts come back in full with no losses")


func _test_resolve_accounting() -> void:
	_reset()
	CampaignPlayerManpowerPool.award(10)
	CampaignPlayerManpowerPool.commit(6)
	var r := CampaignPlayerManpowerPool.resolve(6, 4)
	_check(bool(r.get("ok", false)) and int(r.get("casualties", -1)) == 2, "resolve 6 with 4 survivors reports 2 casualties")
	var s := _state()
	_check(int(s["committed"]) == 0, "resolution clears the committed engagement")
	_check(int(s["available"]) == 8, "survivors return to available (4 + untouched 4)")
	_check(int(s["lost"]) == 2 and int(s["total"]) == 8, "casualties are permanent and reduce total")
	_check(int(s["last_survivors"]) == 4 and int(s["last_casualties"]) == 2, "last resolution is recorded")
	_check(not bool(CampaignPlayerManpowerPool.resolve(1, 2).get("ok", true)), "survivors above committed are rejected")
	_check(not bool(CampaignPlayerManpowerPool.resolve(3, 1).get("ok", true)), "resolving more than committed is rejected")


func _test_award_is_free() -> void:
	_reset()
	GlobalData.currency.credits = 50
	CampaignPlayerManpowerPool.award(5)
	_check(int(_state()["available"]) == 5, "award adds bonus Grunts")
	_check(GlobalData.currency.credits == 50, "award costs nothing")
	_check(not bool(CampaignPlayerManpowerPool.award(0).get("ok", true)), "award of zero is rejected")


func _test_serialize_round_trip() -> void:
	_reset()
	CampaignPlayerManpowerPool.award(9)
	CampaignPlayerManpowerPool.commit(5)
	CampaignPlayerManpowerPool.resolve(5, 3)
	var before := JSON.stringify(CampaignPlayerManpowerPool.serialize())
	var saved := CampaignPlayerManpowerPool.serialize()
	CampaignPlayerManpowerPool.reset()
	CampaignPlayerManpowerPool.deserialize(saved)
	_check(JSON.stringify(CampaignPlayerManpowerPool.serialize()) == before, "serialize/deserialize round-trips the pool")
	_check(int(_state()["total"]) == 7, "restored total matches before save")


func _test_legacy_restore() -> void:
	_reset()
	CampaignPlayerManpowerPool.deserialize({})
	_check(int(_state()["total"]) == 0, "legacy save without the pool restores to zero")
	CampaignPlayerManpowerPool.deserialize({"available": -4, "committed": 2})
	_check(int(_state()["total"]) == 0, "negative saved counts are rejected to zero")
	CampaignPlayerManpowerPool.deserialize("garbage")
	_check(int(_state()["total"]) == 0, "wrong-typed save data restores to zero")
