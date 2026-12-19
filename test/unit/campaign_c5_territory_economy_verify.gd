extends Node
## CAMPAIGN C5-D TERRITORY ECONOMY VERIFY (Phase C5-D, passive income).
##
## Proves:
## 1. get_controlled_income sums yields only over territories the player controls.
##    CONTESTED, uncontrolled, and rival-controlled territories contribute nothing.
## 2. settle_territory_income credits credits and scrap exactly once per turn.
## 3. A second settlement in the same turn is a no-op (idempotency).
## 4. advance_campaign_turn settles income at the day boundary and records it
##    in the receipt. A non-day advance does not settle income.
## 5. Settlement with no income changes nothing but still records the turn.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const CampaignTerritoryIncome = preload("res://scripts/systems/campaign_territory_income.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5D_ECON OK: " + name)
	else:
		_fails += 1
		printerr("C5D_ECON FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_income_sum_rules()
	_test_settle_once_and_idempotent()
	_test_advance_settles_at_day_boundary()
	_test_no_income_is_noop()

	_reset()

	print("CAMPAIGN_C5_TERRITORY_ECONOMY_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_TERRITORY_ECONOMY_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_TERRITORY_ECONOMY_TESTS_PASSED")
		get_tree().quit(0)


func _reset() -> void:
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignTurnExecutive.reset()
	FactionSystem.set_player_faction("federation")
	GlobalData.reset_run_data()


func _seed() -> void:
	_reset()
	CampaignTerritory.register_territory("terr_e_home_a", [])
	CampaignTerritory.set_controlled("terr_e_home_a", "federation")
	CampaignTerritory.set_yield("terr_e_home_a", "industrial", 30, 2)

	CampaignTerritory.register_territory("terr_e_home_b", [])
	CampaignTerritory.set_controlled("terr_e_home_b", "federation")
	CampaignTerritory.set_yield("terr_e_home_b", "residential", 10, 0)

	CampaignTerritory.register_territory("terr_e_rival", [])
	CampaignTerritory.set_controlled("terr_e_rival", "zeon")
	CampaignTerritory.set_yield("terr_e_rival", "commercial", 99, 9)

	CampaignTerritory.register_territory("terr_e_contested", [])
	CampaignTerritory.set_contested("terr_e_contested", ["federation", "zeon"])
	CampaignTerritory.set_yield("terr_e_contested", "wasteland", 50, 5)

	CampaignTerritory.register_territory("terr_e_free", [])
	CampaignTerritory.set_yield("terr_e_free", "wasteland", 40, 4)


func _test_income_sum_rules() -> void:
	_seed()
	var inc := CampaignTerritory.get_controlled_income("federation")
	_check(int(inc.get("credits", -1)) == 40, "income credits sum only federation-controlled territories")
	_check(int(inc.get("scrap", -1)) == 2, "income scrap sums only federation-controlled territories")
	_check((inc.get("territory_ids", []) as Array) == ["terr_e_home_a", "terr_e_home_b"], "income lists exactly the controlled territories, sorted")
	var none := CampaignTerritory.get_controlled_income("")
	_check(int(none.get("credits", -1)) == 0, "empty faction id yields no income")


func _test_settle_once_and_idempotent() -> void:
	_seed()
	GlobalData.currency.credits = 100
	GlobalData.currency.scrap = 5
	var first := CampaignTerritoryIncome.settle_for_turn(CampaignTurnExecutive.get_turn())
	_check(bool(first.get("applied", false)) and int(first.get("credits", 0)) == 40, "settle applies the controlled income")
	_check(GlobalData.currency.credits == 140, "settle credits the player wallet exactly once")
	_check(GlobalData.currency.scrap == 7, "settle credits scrap exactly once")
	var second := CampaignTerritoryIncome.settle_for_turn(CampaignTurnExecutive.get_turn())
	_check(not bool(second.get("applied", true)) and str(second.get("reason")) == "already_settled", "second settlement in the same turn is a no-op")
	_check(GlobalData.currency.credits == 140 and GlobalData.currency.scrap == 7, "idempotent re-run leaves the wallet unchanged")


func _test_advance_settles_at_day_boundary() -> void:
	# Other turn phases may move credits on their own (random sources exist), so
	# the wallet is only bounded here. Exact payout is covered by the settlement
	# tests above, and the receipt is the authority for what this turn settled.
	_seed()
	GlobalData.currency.credits = 100
	var before := GlobalData.currency.credits
	var r := CampaignTurnExecutive.advance_campaign_turn("test_day_one", {})
	var ti: Dictionary = r.get("territory_income", {})
	_check(bool(ti.get("applied", false)) and int(ti.get("credits", 0)) == 40, "day-boundary advance settles territory income into the receipt")
	_check(int(ti.get("turn", -1)) == CampaignTurnExecutive.get_turn(), "settlement is stamped with the advanced campaign turn")
	_check(GlobalData.currency.credits >= before + 40, "day-boundary advance credits at least the settled income")

	var r2 := CampaignTurnExecutive.advance_campaign_turn("test_day_two", {})
	_check(bool((r2.get("territory_income", {}) as Dictionary).get("applied", false)), "next day boundary settles income again")
	_check(int((r2.get("territory_income", {}) as Dictionary).get("turn", -1)) == 2, "next settlement is stamped with turn 2")

	var r3 := CampaignTurnExecutive.advance_campaign_turn("test_no_day", {"day_boundary": false})
	_check(not r3.has("territory_income"), "non-day advance does not settle territory income")


func _test_no_income_is_noop() -> void:
	_reset()
	CampaignTerritory.register_territory("terr_e_bare", [])
	GlobalData.currency.credits = 60
	GlobalData.currency.scrap = 3
	var res := CampaignTerritoryIncome.settle_for_turn(CampaignTurnExecutive.get_turn())
	_check(bool(res.get("applied", false)) and int(res.get("credits", -1)) == 0, "settlement with no controlled yield applies with zero income")
	_check(GlobalData.currency.credits == 60 and GlobalData.currency.scrap == 3, "zero-income settlement leaves the wallet unchanged")
	_check(CampaignTerritory.validate().is_empty(), "territory registry validates after settlement")
