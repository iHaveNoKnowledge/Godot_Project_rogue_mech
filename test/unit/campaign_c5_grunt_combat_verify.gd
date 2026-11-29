extends Node
## CAMPAIGN C5-G GRUNT-LED COMBAT VERIFY (Phase C5-G).
##
## Proves: Grunt commitment through the manpower pool, Force Count carry-over
## across rounds, victory transfers control to the attacker, defeat (including
## a tie) leaves control with the defender, casualties are applied to the pool
## atomically at resolution, and loss_rate is validated configuration input.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5G_COMBAT OK: " + name)
	else:
		_fails += 1
		printerr("C5G_COMBAT FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_commit_rules()
	_test_victory()
	_test_defeat_keeps_defender()
	_test_ongoing_carries_counts_across_day()
	_test_tie_is_defeat()
	_test_invalid_inputs()
	_reset()

	print("CAMPAIGN_C5_GRUNT_COMBAT_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_GRUNT_COMBAT_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_GRUNT_COMBAT_TESTS_PASSED")
		get_tree().quit(0)


const CFG := {"loss_rate": 0.5}


func _reset() -> void:
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignTurnExecutive.reset()
	CampaignTurfWarManager.reset()
	CampaignPlayerManpowerPool.reset()
	FactionSystem.set_player_faction("federation")
	GlobalData.reset_run_data()


func _seed_war(defenders: int) -> String:
	_reset()
	CampaignTerritory.register_territory("terr_g_home", [])
	CampaignTerritory.set_controlled("terr_g_home", "federation")
	CampaignTerritory.register_territory("terr_g_front", [])
	CampaignTerritory.set_controlled("terr_g_front", "zeon")
	CampaignTerritory.register_adjacency("terr_g_home", "terr_g_front")
	return str(CampaignTurfWarManager.start_war("terr_g_front", defenders).get("war_id"))


func _test_commit_rules() -> void:
	var wid := _seed_war(5)
	CampaignPlayerManpowerPool.award(6)
	_check(bool(CampaignTurfWarManager.commit_grunts(wid, 4).get("ok", false)), "commit 4 of 6 available Grunts to the war")
	var s := CampaignPlayerManpowerPool.get_state()
	_check(int(s["committed"]) == 4 and int(s["available"]) == 2, "commit moves Grunts through the pool")
	_check(not bool(CampaignTurfWarManager.commit_grunts(wid, 3).get("ok", true)), "committing more than available is rejected")
	_check(int(CampaignTurfWarManager.get_war(wid).get("committed_grunts")) == 4, "rejected commit leaves the war unchanged")


func _test_victory() -> void:
	var wid := _seed_war(4)
	CampaignPlayerManpowerPool.award(10)
	CampaignTurfWarManager.commit_grunts(wid, 10)
	var r := CampaignTurfWarManager.resolve_round(wid, CFG)
	_check(str(r.get("outcome")) == "victory", "attacker wins when defenders reach 0 with Grunts left")
	_check(int(r.get("attacker_losses")) == 2 and int(r.get("defender_losses")) == 4, "round losses use ceil(opposing count * rate)")
	_check(CampaignTerritory.get_controller("terr_g_front") == "federation", "victory transfers control to the attacker")
	_check(CampaignTerritory.get_control_state("terr_g_front") == CampaignTerritory.ControlState.CONTROLLED, "won territory is CONTROLLED")
	var war := CampaignTurfWarManager.get_war(wid)
	_check(str(war.get("state")) == CampaignTurfWarManager.STATE_RESOLVED_WON, "war is marked resolved_won")
	var s := CampaignPlayerManpowerPool.get_state()
	_check(int(s["committed"]) == 0 and int(s["available"]) == 8 and int(s["lost"]) == 2, "victory applies survivors and casualties to the pool atomically")
	_check(not bool(CampaignTurfWarManager.resolve_round(wid, CFG).get("ok", true)), "a resolved war cannot be resolved again")


func _test_defeat_keeps_defender() -> void:
	var wid := _seed_war(20)
	CampaignPlayerManpowerPool.award(4)
	CampaignTurfWarManager.commit_grunts(wid, 4)
	var r := CampaignTurfWarManager.resolve_round(wid, CFG)
	_check(str(r.get("outcome")) == "defeat", "attacker is defeated when its count reaches 0")
	_check(CampaignTerritory.get_controller("terr_g_front") == "zeon", "defeat leaves the territory with the defender")
	_check(str(CampaignTurfWarManager.get_war(wid).get("state")) == CampaignTurfWarManager.STATE_RESOLVED_LOST, "war is marked resolved_lost")
	var s := CampaignPlayerManpowerPool.get_state()
	_check(int(s["committed"]) == 0 and int(s["available"]) == 0 and int(s["lost"]) == 4, "defeat books all committed Grunts as losses")


func _test_ongoing_carries_counts_across_day() -> void:
	var wid := _seed_war(10)
	CampaignPlayerManpowerPool.award(10)
	CampaignTurfWarManager.commit_grunts(wid, 10)
	var cfg := {"loss_rate": 0.2}
	var r1 := CampaignTurfWarManager.resolve_round(wid, cfg)
	_check(str(r1.get("outcome")) == "ongoing" and int(r1.get("defender_units")) == 8 and int(r1.get("attacker_units")) == 8, "round 1 ongoing with carried counts")
	CampaignTurnExecutive.advance_campaign_turn("combat_day", {})
	_check(CampaignTerritory.get_control_state("terr_g_front") == CampaignTerritory.ControlState.CONTESTED, "ongoing war stays CONTESTED across the day boundary")
	_check(CampaignPlayerManpowerPool.get_state()["committed"] == 10, "ongoing war keeps its Grunts committed")
	var r2 := CampaignTurfWarManager.resolve_round(wid, cfg)
	_check(int(r2.get("round")) == 2 and int(r2.get("defender_units")) == 6, "round 2 continues from the carried Force Count")


func _test_tie_is_defeat() -> void:
	var wid := _seed_war(2)
	CampaignPlayerManpowerPool.award(2)
	CampaignTurfWarManager.commit_grunts(wid, 2)
	var r := CampaignTurfWarManager.resolve_round(wid, {"loss_rate": 1.0})
	_check(str(r.get("outcome")) == "mutual", "simultaneous zero is a mutual wipe, not a transfer")
	_check(CampaignTerritory.get_control_state("terr_g_front") == CampaignTerritory.ControlState.UNCONTROLLED, "mutual wipe leaves the territory empty (UNCONTROLLED)")
	_check(str(CampaignTurfWarManager.get_war(wid).get("state")) == CampaignTurfWarManager.STATE_RESOLVED_MUTUAL, "war is marked resolved_mutual")


func _test_invalid_inputs() -> void:
	var wid := _seed_war(3)
	CampaignPlayerManpowerPool.award(3)
	CampaignTurfWarManager.commit_grunts(wid, 3)
	_check(not bool(CampaignTurfWarManager.resolve_round(wid, {"loss_rate": 0.0}).get("ok", true)), "loss_rate of 0 is rejected")
	_check(not bool(CampaignTurfWarManager.resolve_round(wid, {"loss_rate": 1.5}).get("ok", true)), "loss_rate above 1 is rejected")
	_check(not bool(CampaignTurfWarManager.resolve_round("war_missing", CFG).get("ok", true)), "unknown war is rejected")
	var wid2 := _seed_war(3)
	_check(str(CampaignTurfWarManager.resolve_round(wid2, CFG).get("reason")) == "no_attackers", "resolving a war with no committed Grunts is rejected")
