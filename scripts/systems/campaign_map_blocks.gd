class_name CampaignMapBlocks
extends RefCounted

## ---------------------------------------------------------------------------
## STRATEGIC MAP BLOCK LAYOUT — Phase C5-B revision (hand-authored blocks).
##
## The strategic map is a grid of city blocks separated by streets. A territory
## controls whole blocks, never part of one. Block borders follow the streets.
## The layout is fixed geometry in canvas space. Ownership comes from
## CampaignTerritory, and block-to-territory assignment is data supplied per
## scenario.
##
## Authority boundaries:
##   - Pure geometry. Holds no ownership state.
##   - Territory adjacency stays explicit in CampaignTerritory (plan C5-A).
##     Block sharing is NOT used to derive adjacency.
## ---------------------------------------------------------------------------

const MAP_SIZE := Vector2(1400, 900)
const COLS := 6
const ROWS := 4
const MARGIN := 60.0
const STREET := 30.0

## PLACEHOLDER assignment for the frontier_skirmish scenario only. Other
## scenarios must supply their own mapping. Blocks not listed stay unowned.
const FRONTIER_ASSIGNMENTS := {
	"blk_01": "terr_frontier_sector_alpha",
	"blk_02": "terr_frontier_sector_alpha",
	"blk_07": "terr_frontier_sector_alpha",
	"blk_09": "terr_frontier_sector_beta",
	"blk_10": "terr_frontier_sector_beta",
	"blk_16": "terr_frontier_sector_beta",
}


## Returns the 24 blocks as {id, rect} in row-major order.
static func get_blocks() -> Array:
	var out: Array = []
	var bw := (MAP_SIZE.x - 2.0 * MARGIN - float(COLS - 1) * STREET) / float(COLS)
	var bh := (MAP_SIZE.y - 2.0 * MARGIN - float(ROWS - 1) * STREET) / float(ROWS)
	for r in range(ROWS):
		for c in range(COLS):
			var idx := r * COLS + c + 1
			var rect := Rect2(
				MARGIN + float(c) * (bw + STREET),
				MARGIN + float(r) * (bh + STREET),
				bw, bh)
			out.append({"id": "blk_%02d" % idx, "rect": rect})
	return out


static func get_block_count() -> int:
	return COLS * ROWS


## Returns the four corners of a block, clockwise from the top-left.
static func block_polygon(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])


## Default block-to-territory assignment for the current scenario data.
static func assignments_for_scenario(scenario_id: String) -> Dictionary:
	if scenario_id == "frontier_skirmish":
		return FRONTIER_ASSIGNMENTS.duplicate()
	return {}
