extends Node
## CAMPAIGN C5-H TACTICAL MECHA BRIDGE VERIFY (Phase C5-H).
##
## Proves: one Mecha deployment per war (counts as one unit), tactical victory
## overrides Grunt odds and transfers the territory, a Mecha loss continues the
## war as a Grunt-led fight, the Mecha never re-enters, withdrawal adds Strategic
## Heat at the territory's member node, and invalid results are rejected.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")
const CampaignStrategicHeat = preload("res://scripts/systems/campaign_strategic_heat.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5H_BRIDGE OK: " + name)
	else:
		_fails += 1
		printerr("C5H_BRIDGE FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_deploy_rules()
	_test_tactical_victory_overrides_odds()
	_test_mecha_loss_continues_as_grunt()
	_test_withdrawal_heat_and_no_reentry()
	_test_invalid_results()
	_reset()

	print("CAMPAIGN_C5_MECHA_COMBAT_BRIDGE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_MECHA_COMBAT_BRIDGE_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_MECHA_COMBAT_BRIDGE_TESTS_PASSED")
		get_tree().quit(0)


const CFG := {"withdraw_heat": 3}


func _reset() -> void:
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignTurnExecutive.reset()
	CampaignTurfWarManager.reset()
	CampaignPlayerManpowerPool.reset()
	CampaignStrategicHeat.reset()
	FactionSystem.set_player_faction("federation")
	GlobalData.reset_run_data()


func _seed_war(defenders: int, with_member: bool) -> String:
	_reset()
	CampaignNodeRegistry.register_node(1, Vector2i(3, 3), "city", "node_h_front")
	CampaignTerritory.register_territory("terr_h_home", [])
	CampaignTerritory.set_controlled("terr_h_home", "federation")
	CampaignTerritory.register_territory("terr_h_front", ["node_h_front"] if with_member else [])
	CampaignTerritory.set_controlled("terr_h_front", "zeon")
	CampaignTerritory.register_adjacency("terr_h_home", "terr_h_front")
	return str(CampaignTurfWarManager.start_war("terr_h_front", defenders).get("war_id"))


func _test_deploy_rules() -> void:
	var wid := _seed_war(10, true)
	var r := CampaignTurfWarManager.deploy_mecha(wid)
	_check(bool(r.get("ok", false)) and int(r.get("attacker_units")) == 1, "deploying the Mecha adds one attacker unit")
	_check(not bool(CampaignTurfWarManager.deploy_mecha(wid).get("ok", true)), "the Mecha cannot be deployed twice in one war")
	var w2 := _seed_war(10, true)
	_check(not bool(CampaignTurfWarManager.apply_tactical_result(w2, {"winner": "enemy", "reason": "destroyed"}, CFG).get("ok", true)), "a tactical result needs a deployed Mecha")


func _test_tactical_victory_overrides_odds() -> void:
	var wid := _seed_war(50, true)
	CampaignPlayerManpowerPool.award(2)
	CampaignTurfWarManager.commit_grunts(wid, 2)
	CampaignTurfWarManager.deploy_mecha(wid)
	var r := CampaignTurfWarManager.apply_tactical_result(wid, {"winner": "player", "reason": "victory"}, CFG)
	_check(str(r.get("outcome")) == "victory", "tactical victory wins despite 50 defenders vs 3 attackers")
	_check(CampaignTerritory.get_controller("terr_h_front") == "federation", "tactical victory transfers the territory")
	_check(str(CampaignTurfWarManager.get_war(wid).get("state")) == CampaignTurfWarManager.STATE_RESOLVED_WON, "war is resolved_won")
	var s := CampaignPlayerManpowerPool.get_state()
	_check(int(s["committed"]) == 0 and int(s["available"]) == 2 and int(s["lost"]) == 0, "Grunts survive a tactical victory with no casualties")


func _test_mecha_loss_continues_as_grunt() -> void:
	var wid := _seed_war(3, true)
	CampaignPlayerManpowerPool.award(5)
	CampaignTurfWarManager.commit_grunts(wid, 5)
	CampaignTurfWarManager.deploy_mecha(wid)
	var r := CampaignTurfWarManager.apply_tactical_result(wid, {"winner": "enemy", "reason": "destroyed"}, CFG)
	_check(str(r.get("outcome")) == "ongoing", "Mecha loss does not end the war")
	var w := CampaignTurfWarManager.get_war(wid)
	_check(int(w.get("attacker_units")) == 5 and str(w.get("mecha_status")) == "lost", "Mecha loss removes one unit and marks it lost")
	_check(CampaignTerritory.get_control_state("terr_h_front") == CampaignTerritory.ControlState.CONTESTED, "war stays CONTESTED after Mecha loss")
	var g := CampaignTurfWarManager.resolve_round(wid, {"loss_rate": 0.5})
	_check(bool(g.get("ok", false)), "the war continues as a Grunt-led round after Mecha loss")


func _test_withdrawal_heat_and_no_reentry() -> void:
	var wid := _seed_war(40, true)
	CampaignPlayerManpowerPool.award(4)
	CampaignTurfWarManager.commit_grunts(wid, 4)
	CampaignTurfWarManager.deploy_mecha(wid)
	var r := CampaignTurfWarManager.apply_tactical_result(wid, {"winner": "enemy", "reason": "withdrew"}, CFG)
	_check(int(r.get("heat_applied", -1)) == 3, "withdrawal adds the configured Strategic Heat")
	_check(CampaignStrategicHeat.get_node_heat("node_h_front") == 3, "heat lands on the territory's member node")
	_check(not bool(CampaignTurfWarManager.deploy_mecha(wid).get("ok", true)), "a withdrawn Mecha cannot re-enter the same battle")

	var wid2 := _seed_war(40, false)
	CampaignTurfWarManager.deploy_mecha(wid2)
	var r2 := CampaignTurfWarManager.apply_tactical_result(wid2, {"winner": "enemy", "reason": "withdrew"}, CFG)
	_check(int(r2.get("heat_applied", -1)) == 0, "withdrawal in a territory with no member nodes adds no heat")

	var wid3 := _seed_war(40, true)
	CampaignTurfWarManager.deploy_mecha(wid3)
	var r3 := CampaignTurfWarManager.apply_tactical_result(wid3, {"winner": "enemy", "reason": "withdrew"}, CFG)
	_check(str(r3.get("outcome")) == "defeat" and CampaignTerritory.get_controller("terr_h_front") == "zeon", "Mecha-only withdrawal with no Grunts is a defeat and the defender keeps the territory")


func _test_invalid_results() -> void:
	var wid := _seed_war(5, true)
	CampaignTurfWarManager.deploy_mecha(wid)
	_check(not bool(CampaignTurfWarManager.apply_tactical_result(wid, {"winner": "player", "reason": "destroyed"}, CFG).get("ok", true)), "player win without victory is rejected")
	_check(not bool(CampaignTurfWarManager.apply_tactical_result(wid, {"winner": "enemy", "reason": "victory"}, CFG).get("ok", true)), "enemy victory label is rejected")
	_check(not bool(CampaignTurfWarManager.apply_tactical_result(wid, {"winner": "enemy", "reason": "destroyed"}, {"withdraw_heat": -1}).get("ok", true)), "negative heat configuration is rejected")
	_check(CampaignTerritory.get_control_state("terr_h_front") == CampaignTerritory.ControlState.CONTESTED, "rejected results change nothing")
