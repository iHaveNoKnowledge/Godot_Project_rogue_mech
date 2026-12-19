extends Node
## CAMPAIGN C5-C TERRITORY CLAIM VERIFY (Phase C5-C, adjacent unowned claim).
##
## Proves:
## 1. Claimable = UNCONTROLLED, adjacent to a player-controlled territory.
## 2. Rejections: unknown, already controlled, contested, not adjacent.
## 3. A successful claim spends credits once, sets control to the player's
##    faction, appends one receipt, and leaves members/neighbors unchanged.
## 4. Insufficient credits rejects with zero mutation (credits, control, receipts).
## 5. A zero-cost claim succeeds without touching credits.
## 6. Dispatch "claim" intent routes to the handler and requires the player at the node.
## 7. check_claim is read-only.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTerritoryClaimAction = preload("res://scripts/systems/campaign_territory_claim_action.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignPlayerDispatch = preload("res://scripts/systems/campaign_player_dispatch.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const ScenarioDefinition = preload("res://resources/data/scenario_definition.gd")
const ScenarioSchemaValidator = preload("res://scripts/systems/scenario_schema_validator.gd")
const CampaignScenarioInitializer = preload("res://scripts/systems/campaign_scenario_initializer.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5C_CLAIM OK: " + name)
	else:
		_fails += 1
		printerr("C5C_CLAIM FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_seed()

	_test_rejections()
	_test_successful_claim()
	_test_insufficient_credits_is_atomic()
	_test_zero_cost_claim()
	_test_dispatch_route()
	_test_read_only_check()
	_test_scenario_claim_cost()

	_reset()

	print("CAMPAIGN_C5_TERRITORY_CLAIM_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_TERRITORY_CLAIM_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_TERRITORY_CLAIM_TESTS_PASSED")
		get_tree().quit(0)


func _reset() -> void:
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignTerritoryClaimAction.clear_receipts()
	GlobalData.reset_run_data()


func _check_setup(cond: bool, name: String) -> void:
	if not cond:
		printerr("C5C_CLAIM SETUP FAIL: " + name)


func _seed() -> void:
	_reset()
	FactionSystem.set_player_faction("federation")
	CampaignNodeRegistry.register_node(1, Vector2i(1, 1), "safehouse", "node_c_a", Vector2(100, 200))
	CampaignNodeRegistry.register_node(1, Vector2i(3, 2), "city", "node_c_b", Vector2(300, 200))
	CampaignNodeRegistry.register_node(1, Vector2i(5, 3), "fuel_depot", "node_c_c", Vector2(500, 300))
	CampaignNodeRegistry.register_node(1, Vector2i(7, 4), "enemy_base", "node_c_d", Vector2(700, 300))
	var e_id := CampaignNodeRegistry.register_node(1, Vector2i(9, 5), "city", "node_c_e", Vector2(900, 100))
	_check_setup(e_id == "node_c_e", "setup: node_c_e registers")

	CampaignTerritory.register_territory("terr_c_alpha", ["node_c_a"])
	CampaignTerritory.set_controlled("terr_c_alpha", "federation")
	CampaignTerritory.register_territory("terr_c_beta", ["node_c_b"])
	CampaignTerritory.register_territory("terr_c_gamma", ["node_c_c"])
	CampaignTerritory.register_territory("terr_c_delta", ["node_c_d"])
	CampaignTerritory.set_controlled("terr_c_delta", "zeon")
	CampaignTerritory.register_territory("terr_c_eps", ["node_c_e"])
	CampaignTerritory.set_contested("terr_c_eps", ["federation", "zeon"])

	CampaignTerritory.register_adjacency("terr_c_alpha", "terr_c_beta")
	CampaignTerritory.register_adjacency("terr_c_beta", "terr_c_gamma")
	CampaignTerritory.register_adjacency("terr_c_gamma", "terr_c_delta")
	CampaignTerritory.register_adjacency("terr_c_alpha", "terr_c_eps")

	CampaignTerritory.set_claim_cost("terr_c_beta", 50)
	CampaignTerritory.set_claim_cost("terr_c_gamma", 30)
	CampaignTerritory.set_claim_cost("terr_c_eps", 20)
	GlobalData.currency.credits = 100


func _test_rejections() -> void:
	_check(str(CampaignTerritoryClaimAction.check_claim("nope").get("reason")) == "unknown_territory", "unknown territory is rejected")
	_check(str(CampaignTerritoryClaimAction.check_claim("terr_c_alpha").get("reason")) == "already_controlled", "player-controlled territory is rejected as already controlled")
	var eps_reason := str(CampaignTerritoryClaimAction.check_claim("terr_c_eps").get("reason"))
	_check(eps_reason == "territory_contested", "contested territory is rejected (got '%s', state %d)" % [eps_reason, CampaignTerritory.get_control_state("terr_c_eps")])
	_check(str(CampaignTerritoryClaimAction.check_claim("terr_c_gamma").get("reason")) == "not_adjacent", "unowned territory not adjacent to player control is rejected")
	var ok := CampaignTerritoryClaimAction.check_claim("terr_c_beta")
	_check(bool(ok.get("ok", false)) and int(ok.get("cost", -1)) == 50, "adjacent unowned territory is claimable with its cost")


func _test_successful_claim() -> void:
	var members_before: Array = CampaignTerritory.get_members("terr_c_beta").duplicate()
	var neighbors_before: Array = CampaignTerritory.get_neighbors("terr_c_beta").duplicate()
	var res := CampaignTerritoryClaimAction.claim("terr_c_beta")
	_check(bool(res.get("ok", false)), "claim of adjacent unowned territory succeeds")
	_check(GlobalData.currency.credits == 50, "claim spends exactly its cost once")
	_check(CampaignTerritory.get_controller("terr_c_beta") == "federation", "claimed territory is controlled by the player faction")
	_check(CampaignTerritory.get_control_state("terr_c_beta") == CampaignTerritory.ControlState.CONTROLLED, "claimed territory is CONTROLLED")
	_check(CampaignTerritory.get_members("terr_c_beta") == members_before, "claim does not change members")
	_check(CampaignTerritory.get_neighbors("terr_c_beta") == neighbors_before, "claim does not change neighbors")
	var receipts := CampaignTerritoryClaimAction.get_receipts()
	_check(receipts.size() == 1, "one receipt appended")
	if receipts.size() == 1:
		var r: Dictionary = receipts[0]
		_check(int(r.get("id", 0)) == 1 and int(r.get("cost_credits", -1)) == 50 and str(r.get("faction_id", "")) == "federation", "receipt records id, cost, and faction")
		_check(int(r.get("campaign_turn", -1)) == CampaignTurnExecutive.get_turn(), "receipt records the live campaign turn")
	_check(CampaignTerritory.validate().is_empty(), "territory registry validates after claim")
	_check(bool(CampaignTerritoryClaimAction.check_claim("terr_c_gamma").get("ok", false)), "newly adjacent territory becomes claimable after a claim")
	_check(CampaignTerritoryClaimAction.get_claimable_territory_for_node("node_c_b") == "", "claimed node no longer yields a claimable territory")


func _test_insufficient_credits_is_atomic() -> void:
	GlobalData.currency.credits = 10
	var receipts_before := CampaignTerritoryClaimAction.get_receipts().size()
	var res := CampaignTerritoryClaimAction.claim("terr_c_gamma")
	_check(str(res.get("reason")) == "insufficient_credits", "claim with insufficient credits is rejected")
	_check(GlobalData.currency.credits == 10, "rejected claim does not spend credits")
	_check(CampaignTerritory.get_control_state("terr_c_gamma") == CampaignTerritory.ControlState.UNCONTROLLED, "rejected claim does not change control")
	_check(CampaignTerritoryClaimAction.get_receipts().size() == receipts_before, "rejected claim appends no receipt")


func _test_zero_cost_claim() -> void:
	CampaignTerritory.set_claim_cost("terr_c_gamma", 0)
	GlobalData.currency.credits = 10
	var res := CampaignTerritoryClaimAction.claim("terr_c_gamma")
	_check(bool(res.get("ok", false)), "zero-cost claim succeeds")
	_check(GlobalData.currency.credits == 10, "zero-cost claim leaves credits unchanged")
	_check(CampaignTerritory.get_controller("terr_c_gamma") == "federation", "zero-cost claim sets the controller")


func _test_dispatch_route() -> void:
	# Reset claim state so the dispatch path can be exercised on a fresh territory.
	CampaignTerritoryClaimAction.clear_receipts()
	CampaignTerritory.set_uncontrolled("terr_c_beta")
	GlobalData.currency.credits = 100
	GlobalData.current_campaign_player_node_id = "node_c_a"
	var away := CampaignPlayerDispatch.dispatch_intent(CampaignPlayerDispatch.create_intent("claim", "node_c_b"))
	_check(not bool(away.get("ok", true)) and str(away.get("reason")) == "player_not_at_node", "dispatch claim requires the player to be at the node")

	GlobalData.current_campaign_player_node_id = "node_c_b"
	var res := CampaignPlayerDispatch.dispatch_intent(CampaignPlayerDispatch.create_intent("claim", "node_c_b"))
	_check(bool(res.get("ok", false)), "dispatch claim succeeds when the player stands at an adjacent unowned node (got '%s')" % str(res.get("reason", "")))
	_check(CampaignTerritory.get_controller("terr_c_beta") == "federation", "dispatch claim sets the controller")

	var none := CampaignPlayerDispatch.dispatch_intent(CampaignPlayerDispatch.create_intent("claim", "node_c_d"))
	_check(not bool(none.get("ok", true)), "dispatch claim on a non-claimable node is rejected")


func _test_read_only_check() -> void:
	_reset()
	_seed()
	var before := JSON.stringify(CampaignTerritory.serialize())
	CampaignTerritoryClaimAction.check_claim("terr_c_beta")
	CampaignTerritoryClaimAction.get_claimable_territory_for_node("node_c_b")
	_check(JSON.stringify(CampaignTerritory.serialize()) == before, "check_claim and lookup leave territory state unchanged")
	_check(GlobalData.currency.credits == 100, "check_claim leaves credits unchanged")


func _test_scenario_claim_cost() -> void:
	_reset()
	var scn: Resource = ScenarioDefinition.new()
	scn.set("scenario_id", "test_c5c_claim_cost_scn")
	scn.set("display_name", "Test C5-C Claim Cost Scenario")
	scn.set("description", "Valid C5-C claim cost scenario description.")
	scn.set("faction_setup", ["federation", "zeon"])
	scn.set("initial_node_specs", [
		{"id": "n1", "tile": Vector2i(1, 1), "node_type": "city", "sector": 1},
		{"id": "n2", "tile": Vector2i(2, 2), "node_type": "safehouse", "sector": 1}
	])
	scn.set("initial_territory_specs", [
		{"id": "t1", "members": ["n1"], "controller": "federation", "claim_cost": 25},
		{"id": "t2", "members": ["n2"], "controller": "zeon"}
	])
	var res := ScenarioSchemaValidator.validate_scenario(scn)
	_check(res.valid, "scenario with a non-negative claim_cost validates")

	scn.set("initial_territory_specs", [
		{"id": "t1", "members": ["n1"], "controller": "federation", "claim_cost": -1}
	])
	res = ScenarioSchemaValidator.validate_scenario(scn)
	_check((res.errors as Array).any(func(e): return e.get("code") == "INVALID_TERRITORY_CLAIM_COST"),
		"negative claim_cost reports INVALID_TERRITORY_CLAIM_COST")

	scn.set("initial_territory_specs", [
		{"id": "t1", "members": ["n1"], "controller": "federation", "claim_cost": 25},
		{"id": "t2", "members": ["n2"], "controller": "zeon"}
	])
	var init_res := CampaignScenarioInitializer.apply_scenario(scn)
	_check(init_res.ok and init_res.applied, "scenario with claim_cost applies")
	_check(CampaignTerritory.get_claim_cost("t1") == 25, "initializer applies declared claim_cost")
	_check(CampaignTerritory.get_claim_cost("t2") == 0, "territory without claim_cost declaration defaults to 0")
	_reset()
