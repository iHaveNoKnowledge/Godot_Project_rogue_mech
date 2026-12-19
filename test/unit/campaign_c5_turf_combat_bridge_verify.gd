extends Node
## CAMPAIGN C5-14 TURF WAR LIVE COMBAT BRIDGE VERIFY.
##
## Proves the production wiring between a Turf War Mecha engagement and its
## tactical result (OPEN_ISSUES C5-14):
## 1. Entry deploys the Mecha once and records exactly one pending slot.
## 2. The combat_ended / combat_escaped hooks are registered on EventBus.
## 3. Victory resolves the war for the player; defeat costs the Mecha only.
## 4. Escape and abandon are withdrawals: Strategic Heat at the member node.
## 5. Results without a live slot change nothing; a settled slot is consumed.
## 6. Mutual exclusion with attack and defence engagements, both directions.
## 7. A deployed war with no live slot is recovered as a withdrawal.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignTurfCombatBridge = preload("res://scripts/systems/campaign_turf_combat_bridge.gd")
const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")
const CampaignStrategicHeat = preload("res://scripts/systems/campaign_strategic_heat.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const CampaignAttackBridge = preload("res://scripts/systems/campaign_attack_bridge.gd")
const CampaignBaseDefense = preload("res://scripts/systems/campaign_base_defense.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")

const CFG := {"withdraw_heat": 3}

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5_TURF_BRIDGE OK: " + name)
	else:
		_fails += 1
		printerr("C5_TURF_BRIDGE FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_entry_and_hooks()
	_test_victory()
	_test_defeat_continues()
	_test_escape_withdraws_with_heat()
	_test_abandon_and_stale_results()
	_test_mutual_exclusion()
	_test_recover_stranded()
	_test_balance_config()
	_reset()

	print("CAMPAIGN_C5_TURF_COMBAT_BRIDGE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_TURF_COMBAT_BRIDGE_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_TURF_COMBAT_BRIDGE_TESTS_PASSED")
		get_tree().quit(0)


func _reset() -> void:
	CampaignTurfCombatBridge.clear_live_state()
	CampaignAttackBridge.reset_attack_state()
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignTurnExecutive.reset()
	CampaignTurfWarManager.reset()
	CampaignPlayerManpowerPool.reset()
	CampaignStrategicHeat.reset()
	FactionSystem.set_player_faction("federation")
	GlobalData.reset_run_data()


func _seed_war(defenders: int) -> String:
	_reset()
	CampaignNodeRegistry.register_node(1, Vector2i(3, 3), "city", "node_t_front")
	CampaignTerritory.register_territory("terr_t_home", [])
	CampaignTerritory.set_controlled("terr_t_home", "federation")
	CampaignTerritory.register_territory("terr_t_front", ["node_t_front"])
	CampaignTerritory.set_controlled("terr_t_front", "zeon")
	CampaignTerritory.register_adjacency("terr_t_home", "terr_t_front")
	return str(CampaignTurfWarManager.start_war("terr_t_front", defenders).get("war_id"))


func _test_entry_and_hooks() -> void:
	var wid := _seed_war(10)
	var r := CampaignTurfCombatBridge.begin_engagement(wid, CFG)
	_check(bool(r.get("ok", false)), "a valid war accepts a Mecha engagement")
	_check(CampaignTurfCombatBridge.get_pending_war_id() == wid, "entry records exactly one pending slot for the war")
	_check(str(CampaignTurfWarManager.get_war(wid).get("mecha_status")) == "deployed", "entry deploys the Mecha in the manager")
	_check(int(CampaignTurfWarManager.get_war(wid).get("attacker_units")) == 1, "the deployed Mecha counts as one attacker unit")
	_check(EventBus.combat_ended.is_connected(Callable(CampaignTurfCombatBridge, "_on_turf_combat_ended")), "combat_ended hook is registered")
	_check(EventBus.combat_escaped.is_connected(Callable(CampaignTurfCombatBridge, "_on_turf_combat_escaped")), "combat_escaped hook is registered")
	var again := CampaignTurfCombatBridge.begin_engagement(wid, CFG)
	_check(str(again.get("reason")) == "engagement_already_live", "a second engagement is refused while one is live")
	var missing := CampaignTurfCombatBridge.begin_engagement("war_does_not_exist", CFG)
	_check(not bool(missing.get("ok", true)), "an unknown war is refused")
	CampaignTurfCombatBridge.clear_live_state()
	_check(CampaignTurfCombatBridge.get_pending_war_id() == "", "clear_live_state clears the live slot")


func _test_victory() -> void:
	var wid := _seed_war(50)
	CampaignTurfCombatBridge.begin_engagement(wid, CFG)
	CampaignTurfCombatBridge._on_turf_combat_ended(true)
	var w := CampaignTurfWarManager.get_war(wid)
	_check(str(w.get("state")) == CampaignTurfWarManager.STATE_RESOLVED_WON, "tactical victory resolves the war for the attacker")
	_check(CampaignTerritory.get_controller("terr_t_front") == "federation", "tactical victory transfers the territory")
	_check(CampaignTurfCombatBridge.get_pending_war_id() == "", "victory consumes the live slot")


func _test_defeat_continues() -> void:
	var wid := _seed_war(3)
	CampaignPlayerManpowerPool.award(5)
	CampaignTurfWarManager.commit_grunts(wid, 5)
	CampaignTurfCombatBridge.begin_engagement(wid, CFG)
	CampaignTurfCombatBridge._on_turf_combat_ended(false)
	var w := CampaignTurfWarManager.get_war(wid)
	_check(str(w.get("mecha_status")) == "lost", "a Mecha defeat marks the Mecha lost")
	_check(int(w.get("attacker_units")) == 5, "a Mecha defeat removes only the Mecha unit")
	_check(str(w.get("state")) == CampaignTurfWarManager.STATE_ACTIVE, "the war continues after a Mecha defeat")
	_check(CampaignStrategicHeat.get_node_heat("node_t_front") == 0, "a defeat adds no Strategic Heat")
	_check(CampaignTurfCombatBridge.get_pending_war_id() == "", "defeat consumes the live slot")


func _test_escape_withdraws_with_heat() -> void:
	var wid := _seed_war(50)
	CampaignTurfCombatBridge.begin_engagement(wid, CFG)
	CampaignTurfCombatBridge._on_turf_combat_escaped()
	_check(str(CampaignTurfWarManager.get_war(wid).get("mecha_status")) == "lost", "escape marks the Mecha lost (withdrawal)")
	_check(CampaignStrategicHeat.get_node_heat("node_t_front") == 3, "escape adds withdrawal Strategic Heat at the member node")
	_check(CampaignTurfCombatBridge.get_pending_war_id() == "", "escape consumes the live slot")


func _test_abandon_and_stale_results() -> void:
	var wid := _seed_war(50)
	CampaignTurfCombatBridge.begin_engagement(wid, CFG)
	_check(CampaignTurfCombatBridge.abandon_engagement(), "abandon settles a live engagement")
	_check(int(CampaignStrategicHeat.get_node_heat("node_t_front")) == 3, "abandon is a withdrawal with heat")
	_check(not CampaignTurfCombatBridge.abandon_engagement(), "a second abandon is a no-op")
	var before := CampaignTurfWarManager.get_war(wid).duplicate(true)
	CampaignTurfCombatBridge._on_turf_combat_ended(true)
	CampaignTurfCombatBridge._on_turf_combat_escaped()
	_check(CampaignTurfWarManager.get_war(wid) == before, "results without a live slot change nothing")


func _test_mutual_exclusion() -> void:
	var wid := _seed_war(50)
	CampaignTurfCombatBridge.begin_engagement(wid, CFG)
	_check(not CampaignAttackBridge.record_attack_engagement("battle_any", []), "an attack cannot record while a Turf Mecha engagement is live")
	var d := CampaignBaseDefense.intervene("battle_any")
	_check(str(d.get("reason")) == "turf_engagement_active", "a defence intervention is refused while a Turf Mecha engagement is live")
	CampaignTurfCombatBridge.abandon_engagement()


func _test_recover_stranded() -> void:
	var wid := _seed_war(50)
	CampaignTurfWarManager.deploy_mecha(wid)
	_check(CampaignTurfCombatBridge.recover_stranded() == 1, "a deployed war with no live slot is recovered")
	var w := CampaignTurfWarManager.get_war(wid)
	_check(str(w.get("mecha_status")) == "lost", "recovery settles the Mecha as a withdrawal")
	_check(CampaignStrategicHeat.get_node_heat("node_t_front") == 3, "recovery applies withdrawal heat")
	_check(CampaignTurfCombatBridge.recover_stranded() == 0, "recovery is idempotent")
	var live := _seed_war(50)
	CampaignTurfCombatBridge.begin_engagement(live, CFG)
	_check(CampaignTurfCombatBridge.recover_stranded() == 0, "recovery never touches a war with a live slot")
	CampaignTurfCombatBridge.abandon_engagement()


func _test_balance_config() -> void:
	var balance := CampaignC5Balance.load_default()
	_check(int(balance.tactical_config().get("withdraw_heat", -1)) == balance.withdraw_heat, "the balance resource supplies withdrawal heat to the bridge")
	_check(balance.withdraw_heat >= 0, "withdrawal heat is non-negative")
