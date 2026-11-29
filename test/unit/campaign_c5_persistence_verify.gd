extends Node
## CAMPAIGN C5-J PERSISTENCE VERIFY (Phase C5-J).
##
## Proves, through the real SaveGameIO save_run/load_run path:
## 1. Territory yields and claim cost survive a save/load (closes OPEN_ISSUES C5-1).
## 2. Territory income marker, claim receipts, manpower pool, Turf Wars, and
##    node missions round-trip exactly.
## 3. A reloaded world cannot re-settle income or re-claim a daily mission.
## 4. Missing keys (old saves) restore every C5 owner to empty.
## The real save file is backed up on entry and restored on exit.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTerritoryIncome = preload("res://scripts/systems/campaign_territory_income.gd")
const CampaignTerritoryClaimAction = preload("res://scripts/systems/campaign_territory_claim_action.gd")
const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignMissionRegistry = preload("res://scripts/systems/campaign_mission_registry.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const SaveGameIO = preload("res://scripts/systems/save_game_io.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0
var _backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5J_PERSIST OK: " + name)
	else:
		_fails += 1
		printerr("C5J_PERSIST FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	_test_round_trip()
	_test_reload_cannot_repeat_effects()
	_test_legacy_missing_keys()
	_reset_all()
	if _backup != "":
		var f := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		f.store_string(_backup)
		f.flush()
		f.close()
	else:
		if FileAccess.file_exists(GlobalData.SAVE_PATH):
			DirAccess.remove_absolute(GlobalData.SAVE_PATH)

	print("CAMPAIGN_C5_PERSISTENCE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_PERSISTENCE_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_PERSISTENCE_TESTS_PASSED")
		get_tree().quit(0)


func _reset_all() -> void:
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignTurnExecutive.reset()
	CampaignTerritoryIncome.reset()
	CampaignTerritoryClaimAction.clear_receipts()
	CampaignPlayerManpowerPool.reset()
	CampaignTurfWarManager.reset()
	CampaignMissionRegistry.reset()
	FactionSystem.set_player_faction("federation")
	GlobalData.reset_run_data()


## Parsed snapshots, so JSON integer/float differences do not count as changes.
func _snapshot() -> Dictionary:
	return {
		"territories": JSON.parse_string(JSON.stringify(CampaignTerritory.serialize())),
		"income": JSON.parse_string(JSON.stringify(CampaignTerritoryIncome.serialize())),
		"receipts": JSON.parse_string(JSON.stringify(CampaignTerritoryClaimAction.serialize())),
		"manpower": JSON.parse_string(JSON.stringify(CampaignPlayerManpowerPool.serialize())),
		"wars": JSON.parse_string(JSON.stringify(CampaignTurfWarManager.serialize())),
		"missions": JSON.parse_string(JSON.stringify(CampaignMissionRegistry.serialize())),
	}


func _build_world() -> void:
	_reset_all()
	CampaignNodeRegistry.register_node(1, Vector2i(1, 1), "city", "node_p_home")
	CampaignNodeRegistry.register_node(1, Vector2i(2, 2), "city", "node_p_mine")
	CampaignNodeRegistry.register_node(1, Vector2i(3, 3), "city", "node_p_front")
	CampaignTerritory.register_territory("terr_p_home", ["node_p_home"])
	CampaignTerritory.set_controlled("terr_p_home", "federation")
	CampaignTerritory.set_yield("terr_p_home", "industrial", 30, 2)
	CampaignTerritory.register_territory("terr_p_mine", ["node_p_mine"])
	CampaignTerritory.set_yield("terr_p_mine", "wasteland", 15, 4)
	CampaignTerritory.set_claim_cost("terr_p_mine", 60)
	CampaignTerritory.register_territory("terr_p_front", ["node_p_front"])
	CampaignTerritory.set_controlled("terr_p_front", "zeon")
	CampaignTerritory.register_adjacency("terr_p_home", "terr_p_mine")
	CampaignTerritory.register_adjacency("terr_p_home", "terr_p_front")
	CampaignTerritory.register_adjacency("terr_p_mine", "terr_p_front")

	GlobalData.currency.credits = 500
	CampaignTerritoryClaimAction.claim("terr_p_mine")
	CampaignTerritoryIncome.settle_for_turn(4)
	CampaignPlayerManpowerPool.award(6)
	CampaignPlayerManpowerPool.commit(3)
	CampaignPlayerManpowerPool.resolve(3, 2)
	var wid := str(CampaignTurfWarManager.start_war("terr_p_front", 9).get("war_id"))
	CampaignTurfWarManager.commit_grunts(wid, 2)
	CampaignTurfWarManager.resolve_round(wid, {"loss_rate": 0.1})
	CampaignMissionRegistry.set_daily_templates([{"id": "t_p", "reward_credits": 10, "reward_scrap": 0, "reward_grunts": 0}])
	CampaignMissionRegistry.rotate_daily(5)
	CampaignMissionRegistry.complete_daily("node_p_home", 5)
	CampaignMissionRegistry.register_long_term("lt_p", 9, {"reward_credits": 1})
	CampaignMissionRegistry.add_progress("lt_p", 2)


func _test_round_trip() -> void:
	_build_world()
	var before := _snapshot()
	_check(SaveGameIO.save_run(), "save_run writes the C5 world")
	_reset_all()
	_check(SaveGameIO.load_run(), "load_run restores the C5 world")
	var after := _snapshot()
	for k in before.keys():
		_check(before[k] == after[k], "round-trip restores %s exactly" % str(k))
	# Home 30 + claimed mine 15 = 45 credits per settlement.
	_check(CampaignTerritory.get_controlled_income("federation")["credits"] == 45, "restored territories keep their yields (home 30 + claimed mine 15)")
	_check(CampaignTerritory.get_claim_cost("terr_p_mine") == 60, "restored territories keep their claim cost")


func _test_reload_cannot_repeat_effects() -> void:
	_build_world()
	_check(SaveGameIO.save_run(), "save for the repeat-effect check")
	_reset_all()
	_check(SaveGameIO.load_run(), "load for the repeat-effect check")
	GlobalData.currency.credits = 100
	var settled := CampaignTerritoryIncome.settle_for_turn(4)
	_check(not bool(settled.get("applied", true)), "reloaded world does not re-settle income for a settled turn")
	var again := CampaignMissionRegistry.complete_daily("node_p_home", 5)
	_check(not bool(again.get("ok", true)), "reloaded world does not re-claim a completed daily mission")
	var reclaim := CampaignTerritoryClaimAction.claim("terr_p_mine")
	_check(not bool(reclaim.get("ok", true)), "reloaded world does not re-claim an owned territory")
	_check(CampaignTerritoryClaimAction.get_receipts().size() == 1, "reloaded claim receipt is intact and not duplicated")


func _test_legacy_missing_keys() -> void:
	_reset_all()
	CampaignTerritoryIncome.deserialize({})
	CampaignTerritoryClaimAction.deserialize({})
	CampaignPlayerManpowerPool.deserialize({})
	CampaignTurfWarManager.deserialize({})
	CampaignMissionRegistry.deserialize({})
	_check(CampaignTerritoryClaimAction.get_receipts().is_empty(), "legacy save restores no claim receipts")
	_check(CampaignPlayerManpowerPool.get_state()["total"] == 0, "legacy save restores an empty manpower pool")
	_check(CampaignTurfWarManager.get_wars().is_empty(), "legacy save restores no Turf Wars")
	_check(CampaignMissionRegistry.get_receipts().is_empty(), "legacy save restores no mission receipts")
	_check(bool(CampaignTerritoryIncome.settle_for_turn(0).get("applied", false)), "legacy save allows settlement on turn 0 again")
