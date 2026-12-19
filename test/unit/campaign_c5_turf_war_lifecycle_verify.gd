extends Node
## CAMPAIGN C5-F TURF WAR LIFECYCLE VERIFY (Phase C5-F).
##
## Proves: start prerequisites (enemy-controlled, adjacent, not contested,
## defenders > 0) with atomic rejection, CONTESTED on start, persistence across
## day boundaries without any ownership flip, read-only queries, and
## serialize round-trip.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5F_WAR OK: " + name)
	else:
		_fails += 1
		printerr("C5F_WAR FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_start_prerequisites()
	_test_persistence_across_day_boundary()
	_test_serialize_round_trip()
	_reset()

	print("CAMPAIGN_C5_TURF_WAR_LIFECYCLE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_TURF_WAR_LIFECYCLE_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_TURF_WAR_LIFECYCLE_TESTS_PASSED")
		get_tree().quit(0)


func _reset() -> void:
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignTurnExecutive.reset()
	CampaignTurfWarManager.reset()
	FactionSystem.set_player_faction("federation")
	GlobalData.reset_run_data()


func _seed() -> void:
	_reset()
	CampaignTerritory.register_territory("terr_w_home", [])
	CampaignTerritory.set_controlled("terr_w_home", "federation")
	CampaignTerritory.register_territory("terr_w_front", [])
	CampaignTerritory.set_controlled("terr_w_front", "zeon")
	CampaignTerritory.register_territory("terr_w_deep", [])
	CampaignTerritory.set_controlled("terr_w_deep", "zeon")
	CampaignTerritory.register_territory("terr_w_empty", [])
	CampaignTerritory.register_territory("terr_w_mine", [])
	CampaignTerritory.set_controlled("terr_w_mine", "federation")
	CampaignTerritory.register_adjacency("terr_w_home", "terr_w_front")
	CampaignTerritory.register_adjacency("terr_w_front", "terr_w_deep")
	CampaignTerritory.register_adjacency("terr_w_home", "terr_w_empty")
	CampaignTerritory.register_adjacency("terr_w_home", "terr_w_mine")


func _test_start_prerequisites() -> void:
	_seed()
	_check(not bool(CampaignTurfWarManager.start_war("terr_w_front", 0).get("ok", true)), "zero defenders is rejected")
	_check(str(CampaignTurfWarManager.start_war("terr_w_home", 3).get("reason")) == "not_enemy_controlled", "own territory cannot be attacked")
	_check(str(CampaignTurfWarManager.start_war("terr_w_empty", 3).get("reason")) == "not_enemy_controlled", "unowned territory cannot be attacked (use claim)")
	_check(str(CampaignTurfWarManager.start_war("terr_w_deep", 3).get("reason")) == "not_adjacent", "enemy territory not adjacent to player control is rejected")
	_check(str(CampaignTurfWarManager.start_war("terr_w_missing", 3).get("reason")) == "unknown_territory", "unknown territory is rejected")

	var r := CampaignTurfWarManager.start_war("terr_w_front", 4)
	_check(bool(r.get("ok", false)) and str(r.get("war_id")) != "", "adjacent enemy territory starts a Turf War")
	_check(CampaignTerritory.get_control_state("terr_w_front") == CampaignTerritory.ControlState.CONTESTED, "starting a war sets the territory CONTESTED")
	_check(CampaignTerritory.get_controller("terr_w_front") == "", "CONTESTED has no single controller (ownership not flipped)")
	_check(str(CampaignTurfWarManager.start_war("terr_w_front", 4).get("reason")) == "already_contested", "a second war on the same territory is rejected")
	var war := CampaignTurfWarManager.get_war(str(r.get("war_id")))
	_check(str(war.get("defender_faction")) == "zeon" and int(war.get("defender_units")) == 4, "war records defender faction and Force Count")
	_check(str(war.get("state")) == CampaignTurfWarManager.STATE_ACTIVE, "new war is active")


func _test_persistence_across_day_boundary() -> void:
	_seed()
	var wid := str(CampaignTurfWarManager.start_war("terr_w_front", 4).get("war_id"))
	var r := CampaignTurnExecutive.advance_campaign_turn("war_day_one", {})
	_check(bool(r.get("ok", false)), "day boundary executes with an active war")
	var war := CampaignTurfWarManager.get_war(wid)
	_check(int(war.get("elapsed_days")) == 1, "active war ages one day at the boundary")
	_check(CampaignTerritory.get_control_state("terr_w_front") == CampaignTerritory.ControlState.CONTESTED, "war persists and territory stays CONTESTED")
	_check(CampaignTerritory.get_controller("terr_w_front") == "", "day boundary never flips ownership")
	_check(CampaignTurfWarManager.get_active_wars().size() == 1, "active war list still contains the war")
	CampaignTurnExecutive.advance_campaign_turn("war_day_two", {})
	_check(int(CampaignTurfWarManager.get_war(wid).get("elapsed_days")) == 2, "war keeps aging across more day boundaries")


func _test_serialize_round_trip() -> void:
	_seed()
	CampaignTurfWarManager.start_war("terr_w_front", 4)
	CampaignTurfWarManager.advance_day()
	var saved := CampaignTurfWarManager.serialize()
	var before := JSON.stringify(saved)
	CampaignTurfWarManager.reset()
	CampaignTurfWarManager.deserialize(saved)
	_check(JSON.stringify(CampaignTurfWarManager.serialize()) == before, "serialize/deserialize round-trips wars")
	CampaignTurfWarManager.deserialize("junk")
	_check(CampaignTurfWarManager.get_wars().is_empty(), "wrong-typed save data restores to no wars")
	CampaignTurfWarManager.deserialize({})
	_check(CampaignTurfWarManager.get_wars().is_empty(), "legacy save without wars restores to none")
