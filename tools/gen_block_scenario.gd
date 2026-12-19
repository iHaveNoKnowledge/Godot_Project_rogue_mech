extends SceneTree
## Generates resources/data/scenarios/block_frontier.tres from the block layout.
##
## One city block = one strategic node (its centre is the node position).
## Adjacent blocks (shared street edge) = explicit routes and neighbours.
## Each block is its own territory. Starting ownership: federation holds the
## safehouse block, zeon holds the far block, and outland owns nothing (its
## squads arrive later as tokens). Each side starts with one squad on its home
## block (see START_FORCES); Outland squads arrive later (see ARRIVALS). Run with:
##   Godot --headless -s res://tools/gen_block_scenario.gd

const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const OUT_PATH := "res://resources/data/scenarios/block_frontier.tres"
const START_CONTROL := {"blk_01": "federation", "blk_24": "zeon"}
const START_NODE_TYPE := {"blk_01": "safehouse"}
## One starting squad per side. The player's side (federation) already gets its
## squad from RunStartSystem.seed_player_garrison (player_force_home_garrison,
## 2 units / 20 strength on the start block), so only the NPC side is authored
## here, mirroring that size. Outland has none: it arrives later from events.
## PROVISIONAL values.
const START_FORCES := [
	{"slug": "zeon_vanguard", "faction": "zeon", "force_type": "PATROL",
		"node_id": "blk_24", "unit_count": 2, "strength": 20},
]
## Bases (ADR 0004): each side has a home base on its starting block, and three
## unowned forward bases sit between them for anyone to capture. Holding a base
## lets a faction hire and refill there. blk_12 is two hops from both homes,
## blk_21 is the map centre, blk_09 is next to where Outland enters. Base type
## OUTPOST for all; "home"/"forward" is in the id.
const BASES := [
	{"id": "base_federation_home", "node_id": "blk_01", "controller": "federation"},
	{"id": "base_zeon_home", "node_id": "blk_24", "controller": "zeon"},
	{"id": "base_forward_west", "node_id": "blk_12", "controller": ""},
	{"id": "base_forward_centre", "node_id": "blk_21", "controller": ""},
	{"id": "base_forward_east", "node_id": "blk_09", "controller": ""},
]
## Outland owns no block and starts with no squad: its squads enter the map
## from the east edge on a set campaign turn (CampaignArrivals). blk_03 is the
## top-right block and blk_10 the bottom-right one, the two blocks furthest
## from both starting sides (federation blk_01 bottom-centre, zeon blk_24
## top-left). Same size as the starting squads. PROVISIONAL values.
const ARRIVALS := [
	{"slug": "outland_raiders_north", "turn": 3, "faction": "outland",
		"force_type": "PATROL", "node_id": "blk_03", "unit_count": 2, "strength": 20},
	{"slug": "outland_raiders_south", "turn": 6, "faction": "outland",
		"force_type": "PATROL", "node_id": "blk_10", "unit_count": 2, "strength": 20},
]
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
	scn.description = "Federation and Zeon start with one block, a home base and one squad each; three unowned forward bases sit between them; Outland squads, hostile to everyone, enter from the east on turns 3 and 6. Blocks are the strategic map: streets are routes."
	scn.faction_setup = ["federation", "zeon", "outland"]
	scn.initial_node_specs = nodes
	scn.initial_route_specs = routes
	scn.initial_territory_specs = territories
	var base_specs: Array = []
	for b in BASES:
		base_specs.append({
			"id": b["id"],
			"node_id": b["node_id"],
			"base_type": "OUTPOST",
			"controller": b["controller"],
			"faction": b["controller"],
			"territory_id": CampaignMapBlocks.territory_id_for_block(str(b["node_id"])),
		})
	scn.initial_base_specs = base_specs
	scn.initial_force_specs = START_FORCES.duplicate(true)
	scn.scheduled_arrival_specs = ARRIVALS.duplicate(true)
	# Outland is hostile to everyone (user decision 2026-12-02). 0 = HOSTILE.
	scn.initial_relationships = {"federation:outland": 0, "federation:zeon": 0, "zeon:outland": 0}
	return scn


func _generate() -> int:
	var scn := build_definition()
	var err := ResourceSaver.save(scn, OUT_PATH)
	print("GEN_BLOCK_SCENARIO save_err=%d path=%s nodes=%d routes=%d" % [
		err, OUT_PATH, (scn.initial_node_specs as Array).size(), (scn.initial_route_specs as Array).size()])
	return err
