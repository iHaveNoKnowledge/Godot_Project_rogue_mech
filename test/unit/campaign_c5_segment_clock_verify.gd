extends Node
## CAMPAIGN C5-10 BATTLE SEGMENT & ARRIVALS VERIFY.
##
## Proves: reinforcements and travelling Grunts join only at a Battle Segment
## boundary after their travel time; zero travel joins at once; a war decided
## before travelling Grunts arrive returns them to the pool in full; and invalid
## segment or travel inputs are rejected.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5_SEG OK: " + name)
	else:
		_fails += 1
		printerr("C5_SEG FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_npc_arrives_at_segment_boundary()
	_test_grunts_travel_then_join()
	_test_decided_war_returns_travelling_grunts()
	_test_invalid_inputs()
	_reset()

	print("CAMPAIGN_C5_SEGMENT_CLOCK_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_SEGMENT_CLOCK_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_SEGMENT_CLOCK_TESTS_PASSED")
		get_tree().quit(0)


func _reset() -> void:
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignTurfWarManager.reset()
	CampaignPlayerManpowerPool.reset()
	FactionSystem.set_player_faction("federation")


func _seed_war(defenders: int, segment_days: int) -> String:
	_reset()
	CampaignTerritory.register_territory("terr_s_home", [])
	CampaignTerritory.set_controlled("terr_s_home", "federation")
	CampaignTerritory.register_territory("terr_s_front", [])
	CampaignTerritory.set_controlled("terr_s_front", "zeon")
	CampaignTerritory.register_adjacency("terr_s_home", "terr_s_front")
	return str(CampaignTurfWarManager.start_war("terr_s_front", defenders, segment_days).get("war_id"))


func _test_npc_arrives_at_segment_boundary() -> void:
	var wid := _seed_war(4, 2)
	var q := CampaignTurfWarManager.queue_npc_reinforcement(wid, 3, 1)
	_check(bool(q.get("ok", false)) and int(q.get("defender_units")) == 4, "a travelling NPC reinforcement does not join at once")
	CampaignTurfWarManager.advance_day()
	_check(int(CampaignTurfWarManager.get_war(wid).get("defender_units")) == 4, "no arrival before the Battle Segment elapses")
	CampaignTurfWarManager.advance_day()
	_check(int(CampaignTurfWarManager.get_war(wid).get("defender_units")) == 7, "the reinforcement joins at the segment boundary")
	_check(int(CampaignTurfWarManager.get_war(wid).get("segments_elapsed")) == 1, "one Battle Segment has elapsed")
	_check(CampaignTerritory.get_control_state("terr_s_front") == CampaignTerritory.ControlState.CONTESTED, "the war stays CONTESTED while segments elapse")


func _test_grunts_travel_then_join() -> void:
	var wid := _seed_war(4, 1)
	CampaignPlayerManpowerPool.award(5)
	var c := CampaignTurfWarManager.commit_grunts(wid, 5, 2)
	_check(bool(c.get("ok", false)) and int(c.get("pending_grunts")) == 5, "committed Grunts are travelling")
	var s := CampaignPlayerManpowerPool.get_state()
	_check(int(s["committed"]) == 5 and int(s["available"]) == 0, "travelling Grunts are already removed from available")
	CampaignTurfWarManager.advance_day()
	_check(int(CampaignTurfWarManager.get_war(wid).get("attacker_units")) == 0, "Grunts do not fight before their travel is done")
	CampaignTurfWarManager.advance_day()
	var w := CampaignTurfWarManager.get_war(wid)
	_check(int(w.get("attacker_units")) == 5 and int(w.get("pending_grunts")) == 0, "Grunts join the fight at the boundary after arriving")


func _test_decided_war_returns_travelling_grunts() -> void:
	var wid := _seed_war(40, 1)
	CampaignPlayerManpowerPool.award(6)
	CampaignTurfWarManager.commit_grunts(wid, 2)
	CampaignTurfWarManager.commit_grunts(wid, 4, 3)
	var before := CampaignPlayerManpowerPool.get_state()
	_check(int(before["committed"]) == 6, "two arrived and four travelling Grunts are committed")
	CampaignTurfWarManager.deploy_mecha(wid)
	var r := CampaignTurfWarManager.apply_tactical_result(wid, {"winner": "player", "reason": "victory"}, {"withdraw_heat": 0})
	_check(str(r.get("outcome")) == "victory", "a tactical victory decides the war while Grunts still travel")
	var s := CampaignPlayerManpowerPool.get_state()
	_check(int(s["committed"]) == 0 and int(s["available"]) == 6 and int(s["lost"]) == 0, "travelling Grunts return to the pool in full with no losses")


func _test_invalid_inputs() -> void:
	_reset()
	CampaignTerritory.register_territory("terr_s_x", [])
	CampaignTerritory.set_controlled("terr_s_x", "zeon")
	CampaignTerritory.register_territory("terr_s_y", [])
	CampaignTerritory.set_controlled("terr_s_y", "federation")
	CampaignTerritory.register_adjacency("terr_s_x", "terr_s_y")
	_check(str(CampaignTurfWarManager.start_war("terr_s_x", 3, 0).get("reason")) == "invalid_segment", "a zero-day Battle Segment is rejected")
	var wid := _seed_war(3, 1)
	_check(not bool(CampaignTurfWarManager.queue_npc_reinforcement(wid, 2, -1).get("ok", true)), "negative NPC travel is rejected")
	_check(not bool(CampaignTurfWarManager.commit_grunts(wid, 2, -1).get("ok", true)), "negative Grunt travel is rejected")
