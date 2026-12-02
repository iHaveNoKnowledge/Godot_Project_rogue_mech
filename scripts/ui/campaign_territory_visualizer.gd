class_name CampaignTerritoryVisualizer
extends RefCounted

## ---------------------------------------------------------------------------
## STRATEGIC TERRITORY MAP LAYER — Phase C5-B (block-based, read-only).
##
## Fills each city block with the colour of the territory that owns it. A
## territory controls whole blocks, and borders follow the streets between them.
## Unowned blocks stay neutral grey.
##
## Authority boundaries:
##   - Geometry comes from CampaignMapBlocks (fixed layout).
##   - Ownership and control come only from CampaignTerritory (read-only).
##   - Faction colours come only from FactionSystem (read-only).
##   - Block assignment is supplied by the caller (per-scenario data).
##   - Zero mutation of any campaign state.
## ---------------------------------------------------------------------------

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const CampaignMapColors = preload("res://scripts/ui/campaign_map_colors.gd")

const NEUTRAL_BORDER := Color(0.45, 0.48, 0.52, 0.55)
const NEUTRAL_FILL := Color(0.45, 0.48, 0.52, 0.08)
const CONTESTED_BORDER := Color(0.95, 0.65, 0.20, 0.85)
const CONTESTED_FILL := Color(0.95, 0.65, 0.20, 0.22)
const CONTROLLED_FILL_ALPHA := 0.45
const CONTROLLED_BORDER_ALPHA := 0.90
const BORDER_WIDTH := 2.0


## Builds the block layout. assignments maps block id -> territory id.
## Returns {ok, errors, entries, unassigned}. Each entry: id, territory_id,
## polygon, control, controller, fill, border. Pure: reads state, mutates nothing.
static func build_layout(blocks: Array, territories: Array, assignments: Dictionary) -> Dictionary:
	var by_id: Dictionary = {}
	for t in territories:
		if t is Dictionary:
			by_id[str((t as Dictionary).get("id", ""))] = t
	var entries: Array = []
	var unassigned: Array[String] = []
	for b in blocks:
		var block: Dictionary = b
		var bid := str(block.get("id", ""))
		var tid := str(assignments.get(bid, ""))
		var territory: Dictionary = by_id.get(tid, {})
		if territory.is_empty():
			unassigned.append(bid)
			var neutral := {"fill": NEUTRAL_FILL, "border": NEUTRAL_BORDER}
			entries.append(_entry(bid, "", CampaignTerritory.ControlState.UNCONTROLLED, "", block.get("polygon", PackedVector2Array()), neutral))
			continue
		var style := style_for(territory)
		entries.append(_entry(bid, tid,
			int(territory.get("control", CampaignTerritory.ControlState.UNCONTROLLED)),
			str(territory.get("controller", "")),
			block.get("polygon", PackedVector2Array()), style))
	return {"ok": true, "errors": [], "entries": entries, "unassigned": unassigned}


static func _entry(bid: String, tid: String, control: int, controller: String, poly: PackedVector2Array, style: Dictionary) -> Dictionary:
	return {
		"id": bid,
		"territory_id": tid,
		"polygon": poly,
		"control": control,
		"controller": controller,
		"fill": style["fill"],
		"border": style["border"],
	}


## Colours for one territory. CONTROLLED uses the controller's faction colour,
## CONTESTED uses a neutral warning amber, and UNCONTROLLED stays grey.
static func style_for(territory: Dictionary) -> Dictionary:
	var control := int(territory.get("control", CampaignTerritory.ControlState.UNCONTROLLED))
	if control == CampaignTerritory.ControlState.CONTROLLED:
		var controller := str(territory.get("controller", ""))
		if FactionSystem.has_faction(controller):
			# Map slot colour (player blue, then red/green/yellow), not battle paint.
			var base: Color = CampaignMapColors.color_for(controller)
			return {
				"fill": Color(base.r, base.g, base.b, CONTROLLED_FILL_ALPHA),
				"border": Color(base.r, base.g, base.b, CONTROLLED_BORDER_ALPHA),
			}
	if control == CampaignTerritory.ControlState.CONTESTED:
		return {"fill": CONTESTED_FILL, "border": CONTESTED_BORDER}
	return {"fill": NEUTRAL_FILL, "border": NEUTRAL_BORDER}


## Draws a layout produced by build_layout onto a Control's canvas. Call from
## the canvas draw callback only.
static func draw(canvas: Control, layout: Dictionary) -> void:
	if canvas == null or not bool(layout.get("ok", false)):
		return
	for entry in layout.get("entries", []):
		var poly: PackedVector2Array = entry["polygon"]
		if poly.size() < 3:
			continue
		canvas.draw_colored_polygon(poly, entry["fill"])
		var outline := poly.duplicate()
		outline.append(poly[0])
		canvas.draw_polyline(outline, entry["border"], BORDER_WIDTH, true)
