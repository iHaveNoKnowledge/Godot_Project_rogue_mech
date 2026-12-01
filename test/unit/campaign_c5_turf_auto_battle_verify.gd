extends Node
## CAMPAIGN C5-11 TURF WAR AUTO-BATTLE VERIFY (plan §4.4 Mode 3).
##
## Proves, using the authoritative CampaignAutoBattle formula:
## 1. A clear attacker win transfers the territory and books survivors/losses.
## 2. A clear defender win leaves the territory with the defender.
## 3. Mutual destruction leaves the territory empty.
## 4. A stalemate keeps the war active with the surviving counts carried over.
## 5. Auto-resolution is refused for a deployed Mecha, with no arrived Grunts,
##    for a finished war, and for an invalid ratio.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

const CFG := {"ratio": 0.2, "max_rounds": 5}

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5_AUTO OK: " + name)
	else:
		_fails += 1
		printerr("C5_AUTO FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_attacker_wins()
	_test_defender_wins()
	_test_mutual_destruction()
	_test_stalemate_carries_counts()
	_test_refusals()
	_reset()

	print("CAMPAIGN_C5_TURF_AUTO_BATTLE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_TURF_AUTO_BATTLE_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_TURF_AUTO_BATTLE_TESTS_PASSED")
		get_tree().quit(0)


func _reset() -> void:
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignTurfWarManager.reset()
	CampaignPlayerManpowerPool.reset()
	FactionSystem.set_player_faction("federation")


func _seed_war(defenders: int) -> String:
	_reset()
	CampaignTerritory.register_territory("terr_a_home", [])
	CampaignTerritory.set_controlled("terr_a_home", "federation")
	CampaignTerritory.register_territory("terr_a_front", [])
	CampaignTerritory.set_controlled("terr_a_front", "zeon")
	CampaignTerritory.register_adjacency("terr_a_home", "terr_a_front")
	return str(CampaignTurfWarManager.start_war("terr_a_front", defenders).get("war_id"))


func _test_attacker_wins() -> void:
	var wid := _seed_war(2)
	CampaignPlayerManpowerPool.award(10)
	CampaignTurfWarManager.commit_grunts(wid, 10)
	var r := CampaignTurfWarManager.auto_resolve(wid, CFG)
	_check(bool(r.get("ok", false)) and str(r.get("outcome")) == "victory", "10 Grunts auto-win against 2 defenders")
	_check(int(r.get("attacker_remaining")) == 9 and int(r.get("attacker_loss")) == 1, "the formula books 1 attacker loss, leaving 9")
	_check(CampaignTerritory.get_controller("terr_a_front") == "federation", "auto-win transfers the territory to the attacker")
	var s := CampaignPlayerManpowerPool.get_state()
	_check(int(s["committed"]) == 0 and int(s["available"]) == 9 and int(s["lost"]) == 1, "auto-win applies survivors and losses to the pool")
	_check(str(CampaignTurfWarManager.get_war(wid).get("state")) == CampaignTurfWarManager.STATE_RESOLVED_WON, "war is resolved_won")


func _test_defender_wins() -> void:
	var wid := _seed_war(30)
	CampaignPlayerManpowerPool.award(2)
	CampaignTurfWarManager.commit_grunts(wid, 2)
	var r := CampaignTurfWarManager.auto_resolve(wid, CFG)
	_check(str(r.get("outcome")) == "defeat", "2 Grunts auto-lose against 30 defenders")
	_check(CampaignTerritory.get_controller("terr_a_front") == "zeon", "auto-loss leaves the territory with the defender")
	var s := CampaignPlayerManpowerPool.get_state()
	_check(int(s["committed"]) == 0 and int(s["available"]) == 0 and int(s["lost"]) == 2, "auto-loss books every committed Grunt as a loss")


func _test_mutual_destruction() -> void:
	var wid := _seed_war(1)
	CampaignPlayerManpowerPool.award(1)
	CampaignTurfWarManager.commit_grunts(wid, 1)
	var r := CampaignTurfWarManager.auto_resolve(wid, {"ratio": 1.0, "max_rounds": 5})
	_check(str(r.get("outcome")) == "mutual", "1 vs 1 at full ratio is mutual destruction")
	_check(CampaignTerritory.get_control_state("terr_a_front") == CampaignTerritory.ControlState.UNCONTROLLED, "mutual destruction leaves the territory empty")


func _test_stalemate_carries_counts() -> void:
	var wid := _seed_war(10)
	CampaignPlayerManpowerPool.award(10)
	CampaignTurfWarManager.commit_grunts(wid, 10)
	var r := CampaignTurfWarManager.auto_resolve(wid, {"ratio": 0.01, "max_rounds": 1})
	_check(str(r.get("outcome")) == "stalemate", "an even engagement capped at one round is a stalemate")
	var w := CampaignTurfWarManager.get_war(wid)
	_check(str(w.get("state")) == CampaignTurfWarManager.STATE_ACTIVE, "a stalemate keeps the war active")
	_check(int(w.get("attacker_units")) == 9 and int(w.get("defender_units")) == 9, "a stalemate carries surviving counts forward")
	var again := CampaignTurfWarManager.auto_resolve(wid, CFG)
	_check(bool(again.get("ok", false)), "the stalemated war can be auto-resolved again")


func _test_refusals() -> void:
	var wid := _seed_war(5)
	_check(str(CampaignTurfWarManager.auto_resolve(wid, CFG).get("reason")) == "no_attackers", "no arrived Grunts means auto-resolution is refused")

	var wid2 := _seed_war(5)
	CampaignPlayerManpowerPool.award(4)
	CampaignTurfWarManager.commit_grunts(wid2, 4, 2)
	_check(str(CampaignTurfWarManager.auto_resolve(wid2, CFG).get("reason")) == "no_attackers", "Grunts still travelling do not count for auto-resolution")

	var wid3 := _seed_war(5)
	CampaignPlayerManpowerPool.award(3)
	CampaignTurfWarManager.commit_grunts(wid3, 3)
	CampaignTurfWarManager.deploy_mecha(wid3)
	_check(str(CampaignTurfWarManager.auto_resolve(wid3, CFG).get("reason")) == "mecha_engaged", "a deployed Mecha blocks auto-resolution")

	var wid5 := _seed_war(5)
	CampaignPlayerManpowerPool.award(3)
	CampaignTurfWarManager.commit_grunts(wid5, 3)
	_check(str(CampaignTurfWarManager.auto_resolve(wid5, {"ratio": 0.0, "max_rounds": 5}).get("reason")) == "invalid_ratio", "a zero ratio is refused")

	var wid4 := _seed_war(1)
	CampaignPlayerManpowerPool.award(5)
	CampaignTurfWarManager.commit_grunts(wid4, 5)
	CampaignTurfWarManager.auto_resolve(wid4, CFG)
	_check(str(CampaignTurfWarManager.auto_resolve(wid4, CFG).get("reason")) == "war_not_active", "a finished war cannot be auto-resolved again")
