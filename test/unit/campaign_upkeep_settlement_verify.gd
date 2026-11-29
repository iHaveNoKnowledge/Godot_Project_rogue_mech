extends Node
## CAMPAIGN UPKEEP SETTLEMENT VERIFY (C6-B owner extraction).
##
## Proves:
## 1. No player bases: zero cost, nothing spent.
## 2. One player base: charges one upkeep unit from SUPPLY, once.
## 3. Enemy-controlled bases are not charged to the player.
## 4. Shortfall: rejected with a shortfall, SUPPLY unchanged, and no base is
##    destroyed or disabled (spec §11: crisis, not game over).

const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignSupply = preload("res://scripts/systems/campaign_supply.gd")
const CampaignUpkeepSettlement = preload("res://scripts/systems/campaign_upkeep_settlement.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("UPKEEP OK: " + name)
	else:
		_fails += 1
		printerr("UPKEEP FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_reset()
	_test_no_bases()
	_test_player_base_charged_once()
	_test_enemy_base_not_charged()
	_test_shortfall_is_crisis_not_destruction()
	_reset()

	print("CAMPAIGN_UPKEEP_SETTLEMENT_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_UPKEEP_SETTLEMENT_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_UPKEEP_SETTLEMENT_TESTS_PASSED")
		get_tree().quit(0)


func _reset() -> void:
	CampaignBase.clear()
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignSupply.reset()
	FactionSystem.set_player_faction("federation")


func _seed_world() -> void:
	_reset()
	CampaignNodeRegistry.register_node(1, Vector2i(1, 1), "city", "node_up_a")
	CampaignNodeRegistry.register_node(1, Vector2i(2, 2), "city", "node_up_b")
	CampaignTerritory.register_territory("terr_up_a", [])
	CampaignTerritory.set_controlled("terr_up_a", "federation")
	CampaignTerritory.register_territory("terr_up_b", [])
	CampaignTerritory.set_controlled("terr_up_b", "zeon")


func _test_no_bases() -> void:
	_seed_world()
	CampaignSupply.set_amount(CampaignSupply.KEY_SUPPLY, 50)
	var r := CampaignUpkeepSettlement.settle_base_upkeep()
	_check(int(r.get("cost", -1)) == 0 and bool(r.get("ok", false)), "no bases means zero upkeep cost and ok")
	_check(CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY) == 50, "no bases leaves SUPPLY unchanged")


func _test_player_base_charged_once() -> void:
	_seed_world()
	var bid := CampaignBase.register_base("base_up_a", "node_up_a", "OUTPOST", "federation", "terr_up_a")
	_check(bid == "base_up_a", "setup: player base registers")
	CampaignSupply.set_amount(CampaignSupply.KEY_SUPPLY, 50)
	var cost := CampaignBase.SUPPLY_UPKEEP_PER_BASE
	var r := CampaignUpkeepSettlement.settle_base_upkeep()
	_check(bool(r.get("ok", false)) and int(r.get("bases", -1)) == 1, "one player base is counted")
	_check(int(r.get("paid", -1)) == cost, "one player base is charged exactly one upkeep unit")
	_check(CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY) == 50 - cost, "SUPPLY decreases by the upkeep cost")


func _test_enemy_base_not_charged() -> void:
	_seed_world()
	CampaignBase.register_base("base_up_z", "node_up_b", "OUTPOST", "zeon", "terr_up_b")
	CampaignSupply.set_amount(CampaignSupply.KEY_SUPPLY, 50)
	var r := CampaignUpkeepSettlement.settle_base_upkeep()
	_check(int(r.get("cost", -1)) == 0, "enemy-controlled base is not charged to the player")
	_check(CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY) == 50, "enemy base leaves SUPPLY unchanged")


func _test_shortfall_is_crisis_not_destruction() -> void:
	_seed_world()
	CampaignBase.register_base("base_up_s", "node_up_a", "OUTPOST", "federation", "terr_up_a")
	CampaignSupply.set_amount(CampaignSupply.KEY_SUPPLY, 0)
	var r := CampaignUpkeepSettlement.settle_base_upkeep()
	_check(not bool(r.get("ok", true)), "shortfall is reported as not ok")
	_check(int(r.get("shortfall", -1)) == CampaignBase.SUPPLY_UPKEEP_PER_BASE, "shortfall equals the unpaid upkeep")
	_check(CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY) == 0, "shortfall leaves SUPPLY as-is")
	var base := CampaignBase.get_base("base_up_s")
	_check(int(base.get("state", -1)) != CampaignBase.BaseState.DESTROYED, "shortfall never destroys a base")
