extends SceneTree
## Generates resources/data/scenarios/block_frontier.tres from the block layout.
##
## One city block = one strategic node (its centre is the node position).
## Adjacent blocks (shared street edge) = explicit routes and neighbours.
## Each block is its own territory. Starting ownership: federation holds the
## safehouse block, zeon holds the far block, and outland owns nothing (its
## squads arrive later as tokens). Run with:
##   Godot --headless -s res://tools/gen_block_scenario.gd

const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const OUT_PATH := "res://resources/data/scenarios/block_frontier.tres"
const START_CONTROL := {"blk_01": "federation", "blk_24": "zeon"}
const START_NODE_TYPE := {"blk_01": "safehouse"}
const COLS := 6


func _init() -> void:
	var err := _generate()
	quit(err)


static func build_definition() -> Resource:
	var blocks := CampaignMapBlocks.get_blocks()
	var pairs := CampaignMapBlocks.adjacency_pairs(blocks)
	var neighbours := {}
	for b in blocks:
		neighbours[str(b["id"])] = []
	for p in pairs:
		neighbours[p[0]].append(CampaignMapBlocks.territory_id_for_block(p[1]))
		neighbours[p[1]].append(CampaignMapBlocks.territory_id_for_block(p[0]))

	var nodes: Array = []
	var territories: Array = []
	for i in range(blocks.size()):
		var b: Dictionary = blocks[i]
		var bid := str(b["id"])
		var rect: Rect2 = b["rect"]
		nodes.append({
			"id": bid,
			"tile": Vector2i(i % COLS, i / COLS),
			"node_type": str(START_NODE_TYPE.get(bid, "city")),
			"sector": 1,
			"map_position": rect.get_center(),
			"strategic_importance": 1,
		})
		var terr := {
			"id": CampaignMapBlocks.territory_id_for_block(bid),
			"members": [bid],
			"neighbors": (neighbours[bid] as Array).duplicate(),
			"sector": 1,
		}
		if START_CONTROL.has(bid):
			terr["controller"] = START_CONTROL[bid]
		territories.append(terr)

	var routes: Array = []
	for p in pairs:
		routes.append({"a": p[0], "b": p[1]})

	var scn: Resource = load("res://resources/data/scenario_definition.gd").new()
	scn.scenario_id = CampaignMapBlocks.BLOCK_SCENARIO_ID
	scn.display_name = "Block Frontier"
	scn.description = "Three factions, one block each. Blocks are the strategic map: streets are routes."
	scn.faction_setup = ["federation", "zeon", "outland"]
	scn.initial_node_specs = nodes
	scn.initial_route_specs = routes
	scn.initial_territory_specs = territories
	scn.initial_base_specs = []
	scn.initial_force_specs = []
	scn.initial_relationships = {"federation:outland": 1, "federation:zeon": 0, "zeon:outland": 1}
	return scn


func _generate() -> int:
	var scn := build_definition()
	var err := ResourceSaver.save(scn, OUT_PATH)
	print("GEN_BLOCK_SCENARIO save_err=%d path=%s nodes=%d routes=%d" % [
		err, OUT_PATH, (scn.initial_node_specs as Array).size(), (scn.initial_route_specs as Array).size()])
	return err
