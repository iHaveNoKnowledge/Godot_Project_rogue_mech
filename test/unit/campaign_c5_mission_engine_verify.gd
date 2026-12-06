extends Node
## CAMPAIGN C5-I MISSION ENGINE VERIFY (Phase C5-I).
##
## Proves: daily rotation keyed to the campaign turn, single claim per daily
## mission (disappears from its node), reward paid exactly once, the claim
## cannot repeat after a serialize round-trip, next-day rotation clears
## completion, long-term missions persist across days and pay once on
## completion, and mission rewards never touch territory income.

const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignMissionRegistry = preload("res://scripts/systems/campaign_mission_registry.gd")
const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5I_MISSION OK: " + name)
	else:
		_fails += 1
		printerr("C5I_MISSION FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_rotation_and_single_claim()
	_test_reward_paid_once()
	_test_next_day_rotation()
	_test_reload_cannot_reclaim()
	_test_long_term_missions()
	_test_rewards_do_not_touch_territory_income()
	_reset()

	print("CAMPAIGN_C5_MISSION_ENGINE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_MISSION_ENGINE_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_MISSION_ENGINE_TESTS_PASSED")
		get_tree().quit(0)


func _reset() -> void:
	CampaignNodeRegistry.clear()
	CampaignTerritory.clear()
	CampaignTurnExecutive.reset()
	CampaignMissionRegistry.reset()
	CampaignPlayerManpowerPool.reset()
	CampaignPilotPool.reset()
	GlobalData.reset_run_data()


func _seed_nodes() -> void:
	_reset()
	CampaignNodeRegistry.register_node(1, Vector2i(1, 1), "city", "node_m_a")
	CampaignNodeRegistry.register_node(1, Vector2i(2, 2), "city", "node_m_b")
	CampaignNodeRegistry.register_node(1, Vector2i(3, 3), "city", "node_m_c")


func _test_rotation_and_single_claim() -> void:
	_seed_nodes()
	var r := CampaignMissionRegistry.rotate_daily(1)
	_check(bool(r.get("applied", false)) and int(r.get("assigned")) == 3, "daily rotation assigns one mission per node")
	var m := CampaignMissionRegistry.get_daily_for_node("node_m_a")
	_check(str(m.get("mission_id", "")) != "", "node has an active daily mission after rotation")
	_check(not bool(CampaignMissionRegistry.rotate_daily(1).get("applied", true)), "rotation is idempotent for the same turn")
	var c := CampaignMissionRegistry.complete_daily("node_m_a", 1)
	_check(bool(c.get("ok", false)), "completing an active daily mission succeeds")
	_check(CampaignMissionRegistry.get_daily_for_node("node_m_a").is_empty(), "completed mission disappears from its node")
	_check(str(CampaignMissionRegistry.complete_daily("node_m_a", 1).get("reason")) == "no_daily_mission" or str(CampaignMissionRegistry.complete_daily("node_m_a", 1).get("reason")) == "already_claimed", "a second claim in the same cycle is rejected")
	_check(not bool(CampaignMissionRegistry.complete_daily("node_m_missing", 1).get("ok", true)), "completing a mission on an unknown node is rejected")


func _test_reward_paid_once() -> void:
	_seed_nodes()
	CampaignMissionRegistry.set_daily_templates([{"id": "t_credit", "reward_credits": 25, "reward_scrap": 2, "reward_pilots": 1}])
	# A pilot needs room under the cap, which is 20 per held base: the player holds one here.
	CampaignBase.register_base("base_m_b", "node_m_b", "OUTPOST", FactionSystem.get_player_faction())
	CampaignMissionRegistry.rotate_daily(1)
	GlobalData.currency.credits = 10
	GlobalData.currency.scrap = 0
	CampaignMissionRegistry.complete_daily("node_m_b", 1)
	_check(GlobalData.currency.credits == 35 and GlobalData.currency.scrap == 2, "daily reward pays credits and scrap once")
	_check(CampaignPilotPool.get_pool().size() == 1, "daily reward gives one free pilot once (ADR 0005: pilots replace Grunts)")
	CampaignMissionRegistry.complete_daily("node_m_b", 1)
	_check(GlobalData.currency.credits == 35 and CampaignPilotPool.get_pool().size() == 1, "repeat claim pays nothing")


func _test_next_day_rotation() -> void:
	_seed_nodes()
	CampaignMissionRegistry.rotate_daily(1)
	CampaignMissionRegistry.complete_daily("node_m_c", 1)
	CampaignMissionRegistry.rotate_daily(2)
	var m := CampaignMissionRegistry.get_daily_for_node("node_m_c")
	_check(not m.is_empty() and int(m.get("turn", -1)) == 2, "next day boundary rotates a fresh mission onto the node")
	_check(bool(CampaignMissionRegistry.complete_daily("node_m_c", 2).get("ok", false)), "the new cycle's mission can be claimed")
	_check(not bool(CampaignMissionRegistry.complete_daily("node_m_c", 1).get("ok", true)), "a stale turn cannot claim an old mission")


func _test_reload_cannot_reclaim() -> void:
	_seed_nodes()
	CampaignMissionRegistry.rotate_daily(3)
	CampaignMissionRegistry.complete_daily("node_m_a", 3)
	var saved := CampaignMissionRegistry.serialize()
	var before := JSON.stringify(saved)
	CampaignMissionRegistry.reset()
	CampaignMissionRegistry.deserialize(saved)
	_check(JSON.stringify(CampaignMissionRegistry.serialize()) == before, "serialize/deserialize round-trips missions and receipts")
	GlobalData.currency.credits = 0
	var again := CampaignMissionRegistry.complete_daily("node_m_a", 3)
	_check(not bool(again.get("ok", true)) and GlobalData.currency.credits == 0, "reload cannot re-claim a completed daily mission")
	CampaignMissionRegistry.deserialize("junk")
	_check(CampaignMissionRegistry.get_receipts().is_empty(), "wrong-typed save data restores to no receipts")


func _test_long_term_missions() -> void:
	_reset()
	_check(CampaignMissionRegistry.register_long_term("lt_salvage", 5, {"reward_credits": 100}), "long-term mission registers")
	_check(CampaignMissionRegistry.register_long_term("lt_salvage", 5, {"reward_credits": 100}), "identical long-term definition is idempotent")
	_check(not CampaignMissionRegistry.register_long_term("lt_salvage", 9, {}), "conflicting long-term target is rejected")
	CampaignTurnExecutive.advance_campaign_turn("lt_day_one", {})
	CampaignMissionRegistry.add_progress("lt_salvage", 3)
	CampaignTurnExecutive.advance_campaign_turn("lt_day_two", {})
	_check(int(CampaignMissionRegistry.get_long_term("lt_salvage").get("progress", -1)) == 3, "long-term progress persists across day boundaries")
	# Other turn phases may move credits on their own, so measure the delta.
	var before := GlobalData.currency.credits
	var r := CampaignMissionRegistry.add_progress("lt_salvage", 2)
	_check(bool(r.get("resolved", false)) and GlobalData.currency.credits == before + 100, "completing the target pays the reward once")
	var after_done := GlobalData.currency.credits
	_check(not bool(CampaignMissionRegistry.add_progress("lt_salvage", 1).get("ok", true)), "a resolved long-term mission cannot progress again")
	_check(GlobalData.currency.credits == after_done, "resolved long-term mission pays nothing more")


func _test_rewards_do_not_touch_territory_income() -> void:
	_seed_nodes()
	CampaignTerritory.register_territory("terr_m_x", ["node_m_a"])
	CampaignTerritory.set_controlled("terr_m_x", "federation")
	CampaignTerritory.set_yield("terr_m_x", "industrial", 30, 2)
	var before := CampaignTerritory.get_controlled_income("federation")
	CampaignMissionRegistry.set_daily_templates([{"id": "t_big", "reward_credits": 500, "reward_scrap": 50, "reward_pilots": 0}])
	CampaignMissionRegistry.rotate_daily(1)
	CampaignMissionRegistry.complete_daily("node_m_a", 1)
	var after := CampaignTerritory.get_controlled_income("federation")
	_check(JSON.stringify(before) == JSON.stringify(after), "mission rewards do not change territory income yields")
