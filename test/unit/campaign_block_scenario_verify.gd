extends Node
## BLOCK FRONTIER SCENARIO VERIFY.
##
## Proves: the generated block_frontier scenario validates and applies; each of
## the 24 blocks is one node and one territory; routes match street adjacency
## exactly; the graph is connected; territory neighbours are symmetric; the
## starting ownership is one block per faction; zeon's one starting squad is
## authored on its block; and the saved file matches a
## fresh generation (no drift between the layout and the data).

const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const GenBlockScenario = preload("res://tools/gen_block_scenario.gd")
const ScenarioSchemaValidator = preload("res://scripts/systems/scenario_schema_validator.gd")
const CampaignScenarioInitializer = preload("res://scripts/systems/campaign_scenario_initializer.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const CampaignForce = preload("res://scripts/systems/campaign_force.gd")

const SCENARIO_PATH := "res://resources/data/scenarios/block_frontier.tres"

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5_BLOCK_SCN OK: " + name)
	else:
		_fails += 1
		printerr("C5_BLOCK_SCN FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var scn: Resource = load(SCENARIO_PATH)
	_check(scn != null and str(scn.get("scenario_id")) == CampaignMapBlocks.BLOCK_SCENARIO_ID, "block_frontier scenario loads from disk")
	var verdict := ScenarioSchemaValidator.validate_scenario(scn)
	_check(bool(verdict.get("valid", false)), "block_frontier passes scenario validation")

	var fresh: Resource = GenBlockScenario.build_definition()
	_check(JSON.stringify(_nodes_of(scn)) == JSON.stringify(_nodes_of(fresh)), "saved node data matches a fresh generation (no drift)")
	_check(JSON.stringify(scn.get("initial_route_specs")) == JSON.stringify(fresh.get("initial_route_specs")), "saved routes match a fresh generation")

	CampaignNodeRegistry.clear()
	CampaignTerritory.clear()
	CampaignForce.clear()
	CampaignTurnExecutive.reset()
	var res := CampaignScenarioInitializer.apply_scenario(scn)
	_check(bool(res.get("applied", false)), "block_frontier applies to a fresh world")
	var nodes := CampaignNodeRegistry.get_nodes()
	_check(nodes.size() == 24, "24 blocks become 24 nodes")
	_check(CampaignTerritory.get_territories().size() == 24, "24 blocks become 24 territories")

	var routes := CampaignNodeRegistry.get_routes()
	var expected_pairs := CampaignMapBlocks.adjacency_pairs(CampaignMapBlocks.get_blocks())
	_check(routes.size() == expected_pairs.size(), "one route per street-adjacent pair (%d)" % expected_pairs.size())
	var has_all := true
	for p in expected_pairs:
		if not CampaignNodeRegistry.has_route(CampaignNodeRegistry.make_route_id(p[0], p[1])):
			has_all = false
	_check(has_all, "every street-adjacent pair has a route")
	_check(not CampaignNodeRegistry.has_route(CampaignNodeRegistry.make_route_id("blk_01", "blk_24")), "distant blocks have no route between them")

	_check(_connected(expected_pairs, 24), "all 24 blocks are reachable from each other")

	var symmetric := true
	for t in CampaignTerritory.get_territories():
		for n in t.get("neighbors", []):
			if not CampaignTerritory.get_neighbors(str(n)).has(str(t.get("id"))):
				symmetric = false
	_check(symmetric, "territory neighbours are symmetric")

	_check(CampaignTerritory.get_controller("terr_blk_01") == "federation", "federation starts with one block (blk_01)")
	_check(CampaignTerritory.get_controller("terr_blk_24") == "zeon", "zeon starts with one block (blk_24)")
	var owned := 0
	for t in CampaignTerritory.get_territories():
		if str(t.get("controller", "")) != "":
			owned += 1
	_check(owned == 2, "only the two faction starting blocks are owned; outland owns none")
	_check(CampaignTerritory.validate().is_empty(), "the starting territory registry validates")
	var forces := CampaignForce.get_forces()
	_check(forces.size() == 1 and str(forces[0].get("faction")) == "zeon" and str(forces[0].get("node_id")) == "blk_24", "the scenario authors one zeon squad on blk_24 (the player squad comes from the run start)")

	var assign := CampaignMapBlocks.assignments_for_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	_check(assign.size() == 24 and str(assign.get("blk_07")) == "terr_blk_07", "every block maps to its own territory")
	_check(FactionSystem.has_faction("federation") and FactionSystem.has_faction("zeon"), "the block scenario uses registered factions")

	# Bases (ADR 0004): a home base per side and three unowned forward bases.
	_check(CampaignBase.get_bases().size() == 5, "the block scenario has five bases")
	var fed_home := CampaignBase.get_base_at_node("blk_01")
	_check(str(fed_home.get("id")) == "base_federation_home" and str(fed_home.get("controller")) == "federation", "federation has a home base on blk_01")
	var zeon_home := CampaignBase.get_base_at_node("blk_24")
	_check(str(zeon_home.get("id")) == "base_zeon_home" and str(zeon_home.get("controller")) == "zeon", "zeon has a home base on blk_24")
	var fwd_ok := true
	for nid in ["blk_12", "blk_21", "blk_09"]:
		var fb := CampaignBase.get_base_at_node(nid)
		if fb.is_empty() or str(fb.get("controller", "x")) != "" or not str(fb.get("id")).begins_with("base_forward_"):
			fwd_ok = false
	_check(fwd_ok, "three unowned forward bases sit on blk_12, blk_21 and blk_09")
	_check(JSON.stringify(scn.get("initial_base_specs")) == JSON.stringify(fresh.get("initial_base_specs")), "saved bases match a fresh generation")
	CampaignBase.clear()

	CampaignNodeRegistry.clear()
	CampaignTerritory.clear()
	CampaignForce.clear()
	CampaignTurnExecutive.reset()
	print("CAMPAIGN_C5_BLOCK_SCENARIO_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_BLOCK_SCENARIO_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_BLOCK_SCENARIO_TESTS_PASSED")
		get_tree().quit(0)


func _nodes_of(scn: Resource) -> Array:
	var out: Array = []
	for n in scn.get("initial_node_specs"):
		out.append({"id": str(n["id"]), "pos": str(n["map_position"]), "type": str(n["node_type"])})
	return out


func _connected(pairs: Array, count: int) -> bool:
	var adj := {}
	for i in range(count):
		adj["blk_%02d" % (i + 1)] = []
	for p in pairs:
		adj[p[0]].append(p[1])
		adj[p[1]].append(p[0])
	var seen := {"blk_01": true}
	var queue := ["blk_01"]
	while not queue.is_empty():
		var cur: String = queue.pop_back()
		for nb in adj[cur]:
			if not seen.has(nb):
				seen[nb] = true
				queue.append(nb)
	return seen.size() == count
