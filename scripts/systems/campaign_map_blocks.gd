class_name CampaignMapBlocks
extends RefCounted

## ---------------------------------------------------------------------------
## STRATEGIC MAP BLOCK LAYOUT — city blocks with random sizes and shapes.
##
## The map is split into 24 city blocks by a guillotine partition: the largest
## region is cut at a random ratio, repeatedly, so block sizes vary. Each cut
## leaves exactly one STREET between the two blocks on either side. Blocks are
## rectangles, squares, or trapezoids (one edge narrowed). Because every block
## lies inside its own cell, blocks can never overlap.
##
## The layout is generated from a fixed seed, so the same map is produced on
## every run. Change MAP_SEED to get another layout.
##
## Authority boundaries:
##   - Pure geometry. Holds no ownership state.
##   - Territory adjacency stays explicit in CampaignTerritory (plan C5-A).
##     Shared block edges are NOT used to derive adjacency.
## ---------------------------------------------------------------------------

const MAP_SIZE := Vector2(1400, 900)
const BLOCK_COUNT := 24
const MARGIN := 60.0
const STREET := 30.0
const MAP_SEED := 1130
const TRAPEZOID_CHANCE := 0.25
const SQUARE_TOLERANCE := 0.1
const MIN_SHARED_EDGE := 40.0
const BLOCK_SCENARIO_ID := "block_frontier"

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


## Returns BLOCK_COUNT blocks as {id, shape, rect, polygon} in a stable order.
## rect is the bounding box. polygon is the actual outline used for drawing.
static func get_blocks() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = MAP_SEED
	var inner := Rect2(Vector2(MARGIN, MARGIN), MAP_SIZE - Vector2(2.0 * MARGIN, 2.0 * MARGIN))
	var cells: Array = [inner]
	while cells.size() < BLOCK_COUNT:
		var big := 0
		for i in range(cells.size()):
			if _area(cells[i]) > _area(cells[big]):
				big = i
		var cell: Rect2 = cells[big]
		cells.remove_at(big)
		var halves := _split(cell, rng)
		cells.append(halves[0])
		cells.append(halves[1])

	var out: Array = []
	for i in range(cells.size()):
		var rect: Rect2 = cells[i]
		var shape := _shape_for(rect, rng)
		out.append({
			"id": "blk_%02d" % (i + 1),
			"shape": shape,
			"rect": rect,
			"polygon": _outline(rect, shape, rng),
		})
	return out


## Returns the block whose outline contains `point`, or {} when none does.
static func block_at(point: Vector2, blocks: Array) -> Dictionary:
	for b in blocks:
		var block: Dictionary = b
		if Geometry2D.is_point_in_polygon(point, block.get("polygon", PackedVector2Array())):
			return block
	return {}


static func get_block_count() -> int:
	return BLOCK_COUNT


## Splits a cell along its longer side at a random ratio, leaving one street
## between the two halves.
static func _split(cell: Rect2, rng: RandomNumberGenerator) -> Array:
	var ratio := rng.randf_range(0.3, 0.7)
	var half := STREET * 0.5
	if cell.size.x >= cell.size.y:
		var cut := cell.size.x * ratio
		var a := Rect2(cell.position, Vector2(cut - half, cell.size.y))
		var b := Rect2(cell.position + Vector2(cut + half, 0.0), Vector2(cell.size.x - cut - half, cell.size.y))
		return [a, b]
	var cut_y := cell.size.y * ratio
	var top := Rect2(cell.position, Vector2(cell.size.x, cut_y - half))
	var bottom := Rect2(cell.position + Vector2(0.0, cut_y + half), Vector2(cell.size.x, cell.size.y - cut_y - half))
	return [top, bottom]


static func _shape_for(rect: Rect2, rng: RandomNumberGenerator) -> String:
	if rng.randf() < TRAPEZOID_CHANCE:
		return "trapezoid"
	var longer := maxf(rect.size.x, rect.size.y)
	if absf(rect.size.x - rect.size.y) / longer < SQUARE_TOLERANCE:
		return "square"
	return "rectangle"


## Outline for a block. A trapezoid narrows its top or bottom edge by 15 to 35
## percent, chosen by the seeded RNG, and stays inside its own rectangle.
static func _outline(rect: Rect2, shape: String, rng: RandomNumberGenerator) -> PackedVector2Array:
	var tl := rect.position
	var tr := Vector2(rect.end.x, rect.position.y)
	var br := rect.end
	var bl := Vector2(rect.position.x, rect.end.y)
	if shape != "trapezoid":
		return PackedVector2Array([tl, tr, br, bl])
	var inset := rect.size.x * rng.randf_range(0.15, 0.35)
	if rng.randf() < 0.5:
		return PackedVector2Array([tl + Vector2(inset, 0.0), tr - Vector2(inset, 0.0), br, bl])
	return PackedVector2Array([tl, tr, br - Vector2(inset, 0.0), bl + Vector2(inset, 0.0)])


static func _area(rect: Variant) -> float:
	var r: Rect2 = rect
	return r.size.x * r.size.y


## Block-to-territory assignment for the current scenario data.
## block_frontier: every block is its own territory (terr_<block id>).
static func assignments_for_scenario(scenario_id: String) -> Dictionary:
	if scenario_id == BLOCK_SCENARIO_ID:
		var out := {}
		for b in get_blocks():
			var bid := str(b["id"])
			out[bid] = territory_id_for_block(bid)
		return out
	if scenario_id == "frontier_skirmish":
		return FRONTIER_ASSIGNMENTS.duplicate()
	return {}


## Territory id that owns a block in the block scenario.
static func territory_id_for_block(block_id: String) -> String:
	return "terr_" + block_id


## Pairs of block ids that share a street edge. Two blocks are adjacent when
## one edge lies exactly one STREET away from the other and the two edges
## overlap by at least MIN_SHARED_EDGE. Returns [[a, b], ...] with a < b.
static func adjacency_pairs(blocks: Array) -> Array:
	var pairs: Array = []
	for i in range(blocks.size()):
		for j in range(i + 1, blocks.size()):
			var a: Rect2 = blocks[i]["rect"]
			var b: Rect2 = blocks[j]["rect"]
			var side_by_side := absf(a.end.x + STREET - b.position.x) < 0.5 or absf(b.end.x + STREET - a.position.x) < 0.5
			var stacked := absf(a.end.y + STREET - b.position.y) < 0.5 or absf(b.end.y + STREET - a.position.y) < 0.5
			var linked := false
			if side_by_side and _overlap(a.position.y, a.end.y, b.position.y, b.end.y) >= MIN_SHARED_EDGE:
				linked = true
			elif stacked and _overlap(a.position.x, a.end.x, b.position.x, b.end.x) >= MIN_SHARED_EDGE:
				linked = true
			if linked:
				var ida := str(blocks[i]["id"])
				var idb := str(blocks[j]["id"])
				pairs.append([ida, idb] if ida < idb else [idb, ida])
	return pairs


## Drawing path for a route between two blocks (C5-18): from block A's centre
## straight to its edge, across the street the two blocks share (at the middle
## of the shared stretch), then to block B's centre. Each leg stays inside A, the
## street, or B, so the line never crosses a third block. Blocks that do not
## share a street fall back to a straight centre-to-centre line. Pure geometry.
static func route_path(a: Dictionary, b: Dictionary) -> PackedVector2Array:
	var ra: Rect2 = a["rect"]
	var rb: Rect2 = b["rect"]
	var ca := ra.get_center()
	var cb := rb.get_center()
	var my := (maxf(ra.position.y, rb.position.y) + minf(ra.end.y, rb.end.y)) * 0.5
	var mx := (maxf(ra.position.x, rb.position.x) + minf(ra.end.x, rb.end.x)) * 0.5
	if absf(ra.end.x + STREET - rb.position.x) < 0.5:
		return PackedVector2Array([ca, Vector2(ra.end.x, my), Vector2(rb.position.x, my), cb])
	if absf(rb.end.x + STREET - ra.position.x) < 0.5:
		return PackedVector2Array([ca, Vector2(ra.position.x, my), Vector2(rb.end.x, my), cb])
	if absf(ra.end.y + STREET - rb.position.y) < 0.5:
		return PackedVector2Array([ca, Vector2(mx, ra.end.y), Vector2(mx, rb.position.y), cb])
	if absf(rb.end.y + STREET - ra.position.y) < 0.5:
		return PackedVector2Array([ca, Vector2(mx, ra.position.y), Vector2(mx, rb.end.y), cb])
	return PackedVector2Array([ca, cb])


static func _overlap(a0: float, a1: float, b0: float, b1: float) -> float:
	return maxf(0.0, minf(a1, b1) - maxf(a0, b0))
