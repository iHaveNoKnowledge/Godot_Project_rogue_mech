extends Node
## CAMPAIGN C5-K END-TO-END ACCEPTANCE VERIFY (Phase C5-K, plan §5 step list).
##
## Serial gameplay loop across every C5 owner, in one run:
##  1. Foothold: player owns home; front is enemy; mine is unowned and adjacent.
##  2. Claim the adjacent unowned mine through the dispatch path (player stands there).
##  3. Day boundary: income settles once; a repeat settlement in the same turn is a no-op.
##  4. Hire Grunts into the manpower pool (priced by configuration).
##  5. Start a Turf War on the adjacent enemy front and commit Grunts.
##  6. Resolve rounds to victory: territory transfers, pool survivors and losses applied.
##  7. Complete a daily node mission once; the reward is not repeatable.
##  8. Next day boundary: daily mission rotates; income settles for the new turn.
##  9. Save, reset every owner, reload: state reconstructs exactly, and the reloaded
##     world does not repeat settlement or the completed mission.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTerritoryIncome = preload("res://scripts/systems/campaign_territory_income.gd")
const CampaignTerritoryClaimAction = preload("res://scripts/systems/campaign_territory_claim_action.gd")
const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignMissionRegistry = preload("res://scripts/systems/campaign_mission_registry.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignPlayerDispatch = preload("res://scripts/systems/campaign_player_dispatch.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const SaveGameIO = preload("res://scripts/systems/save_game_io.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

const HIRE_COST_PER_GRUNT := 15
const LOSS_RATE := {"loss_rate": 0.5}

var _fails := 0
var _checks := 0
var _backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5K_E2E OK: " + name)
	else:
		_fails += 1
		printerr("C5K_E2E FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	_run_loop()
	_reset_all()
	if _backup != "":
		var f := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		f.store_string(_backup)
		f.flush()
		f.close()
	else:
		if FileAccess.file_exists(GlobalData.SAVE_PATH):
			DirAccess.remove_absolute(GlobalData.SAVE_PATH)

	print("CAMPAIGN_C5_END_TO_END_ACCEPTANCE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_END_TO_END_ACCEPTANCE_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_END_TO_END_ACCEPTANCE_TESTS_PASSED")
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


func _snapshot() -> Dictionary:
	return {
		"territories": JSON.parse_string(JSON.stringify(CampaignTerritory.serialize())),
		"income": JSON.parse_string(JSON.stringify(CampaignTerritoryIncome.serialize())),
		"receipts": JSON.parse_string(JSON.stringify(CampaignTerritoryClaimAction.serialize())),
		"manpower": JSON.parse_string(JSON.stringify(CampaignPlayerManpowerPool.serialize())),
		"wars": JSON.parse_string(JSON.stringify(CampaignTurfWarManager.serialize())),
		"missions": JSON.parse_string(JSON.stringify(CampaignMissionRegistry.serialize())),
	}


func _foothold() -> void:
	_reset_all()
	CampaignNodeRegistry.register_node(1, Vector2i(1, 1), "city", "node_e_home")
	CampaignNodeRegistry.register_node(1, Vector2i(2, 2), "city", "node_e_mine")
	CampaignNodeRegistry.register_node(1, Vector2i(3, 3), "city", "node_e_front")
	CampaignTerritory.register_territory("terr_e_home", ["node_e_home"])
	CampaignTerritory.set_controlled("terr_e_home", "federation")
	CampaignTerritory.set_yield("terr_e_home", "industrial", 30, 2)
	CampaignTerritory.register_territory("terr_e_mine", ["node_e_mine"])
	CampaignTerritory.set_yield("terr_e_mine", "wasteland", 15, 4)
	CampaignTerritory.set_claim_cost("terr_e_mine", 40)
	CampaignTerritory.register_territory("terr_e_front", ["node_e_front"])
	CampaignTerritory.set_controlled("terr_e_front", "zeon")
	CampaignTerritory.set_yield("terr_e_front", "commercial", 20, 1)
	CampaignTerritory.register_adjacency("terr_e_home", "terr_e_mine")
	CampaignTerritory.register_adjacency("terr_e_mine", "terr_e_front")
	CampaignMissionRegistry.set_daily_templates([
		{"id": "e_patrol", "reward_credits": 12, "reward_scrap": 0, "reward_pilots": 0},
		{"id": "e_salvage", "reward_credits": 0, "reward_scrap": 6, "reward_pilots": 0},
	])
	GlobalData.currency.credits = 300
	GlobalData.currency.scrap = 0


func _run_loop() -> void:
	_foothold()

	# 1-2. Claim the adjacent unowned mine through dispatch (player stands at it).
	GlobalData.current_campaign_player_node_id = "node_e_mine"
	var claim := CampaignPlayerDispatch.dispatch_intent(CampaignPlayerDispatch.create_intent("claim", "node_e_mine"))
	_check(bool(claim.get("ok", false)), "dispatch claim takes the adjacent unowned mine")
	_check(CampaignTerritory.get_controller("terr_e_mine") == "federation", "claimed mine is federation-controlled")
	_check(GlobalData.currency.credits == 260, "claim spends its 40 credit cost once")

	# 3. Day boundary: income settles once; repeat in the same turn is a no-op.
	CampaignTurnExecutive.advance_campaign_turn("e2e_day_one", {})
	var t1 := CampaignTurnExecutive.get_turn()
	_check(CampaignTerritoryIncome.settle_for_turn(t1).get("reason", "") == "already_settled", "a same-turn repeat settlement is a no-op")
	_check(int(CampaignTerritoryIncome.serialize()["last_settled_turn"]) == t1, "income settled for the current turn")
	var income := CampaignTerritory.get_controlled_income("federation")
	_check(int(income["credits"]) == 45, "controlled income sums home 30 + mine 15")

	# 4. Hire Grunts through the pool, priced by configuration.
	var hire := CampaignPlayerManpowerPool.hire(6, HIRE_COST_PER_GRUNT)
	_check(bool(hire.get("ok", false)) and int(hire.get("cost", 0)) == 90, "hiring 6 Grunts at configured price costs 90")

	# 5. Turf War on the adjacent enemy front; commit Grunts.
	var start := CampaignTurfWarManager.start_war("terr_e_front", 4)
	_check(bool(start.get("ok", false)), "Turf War starts on an adjacent enemy territory")
	var wid := str(start.get("war_id", ""))
	_check(bool(CampaignTurfWarManager.commit_grunts(wid, 6).get("ok", false)), "six Grunts commit to the war")

	# 6. Resolve to victory.
	var r := CampaignTurfWarManager.resolve_round(wid, LOSS_RATE)
	_check(str(r.get("outcome")) == "ongoing" and int(r.get("defender_units")) == 1 and int(r.get("attacker_units")) == 4, "round 1 is ongoing with carried counts (defenders 1, Grunts 4)")
	r = CampaignTurfWarManager.resolve_round(wid, LOSS_RATE)
	_check(str(r.get("outcome")) == "victory" and int(r.get("round")) == 2, "combat resolves to victory in round 2")
	_check(CampaignTerritory.get_controller("terr_e_front") == "federation", "victory transfers the front to the player")
	var pool := CampaignPlayerManpowerPool.get_state()
	_check(int(pool["committed"]) == 0 and int(pool["lost"]) == 3 and int(pool["available"]) == 3, "survivors and losses apply to the pool atomically (3 survive, 3 lost)")

	# 7. Complete today's daily mission once; the reward is not repeatable.
	var mission_node := "node_e_home"
	var cm := CampaignMissionRegistry.complete_daily(mission_node, t1)
	_check(bool(cm.get("ok", false)), "completing today's daily mission pays its reward")
	var before := GlobalData.currency.credits
	var again := CampaignMissionRegistry.complete_daily(mission_node, t1)
	_check(not bool(again.get("ok", true)) and GlobalData.currency.credits == before, "the same daily mission cannot be claimed twice")

	# 8. Next day: mission rotates, income settles for the new turn only.
	CampaignTurnExecutive.advance_campaign_turn("e2e_day_two", {})
	var t2 := CampaignTurnExecutive.get_turn()
	_check(not CampaignMissionRegistry.get_daily_for_node(mission_node).is_empty() and int(CampaignMissionRegistry.get_daily_for_node(mission_node).get("turn", -1)) == t2, "daily mission rotates on the new day")
	var settled_day_two: Dictionary = CampaignTurnExecutive.get_last_receipt().get("territory_income", {})
	_check(bool(settled_day_two.get("applied", false)), "income settles for the new campaign turn")

	# 9. Save, reset every owner, reload: exact reconstruction and no repeated effects.
	var before_save := _snapshot()
	_check(SaveGameIO.save_run(), "save_run writes the full C5 world")
	_reset_all()
	_check(SaveGameIO.load_run(), "load_run restores the full C5 world")
	var after_save := _snapshot()
	for k in before_save.keys():
		_check(before_save[k] == after_save[k], "reload restores %s exactly" % str(k))
	var reloaded_credits := GlobalData.currency.credits
	_check(bool(CampaignTerritoryIncome.settle_for_turn(t2).get("reason", "") == "already_settled"), "reloaded world does not re-settle the current turn")
	_check(not bool(CampaignMissionRegistry.complete_daily(mission_node, t1).get("ok", true)), "reloaded world does not repeat yesterday's completed mission")
	_check(GlobalData.currency.credits == reloaded_credits, "reloaded world leaves the wallet unchanged by repeat calls")
