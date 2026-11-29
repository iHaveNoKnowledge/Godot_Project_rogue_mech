class_name CampaignTerritoryVisualizer
extends RefCounted

## ---------------------------------------------------------------------------
## STRATEGIC TERRITORY MAP LAYER — Phase C5-B (pure visualization).
##
## Draws district boundaries on the strategic node map canvas. Each territory's
## site is the centroid of its member nodes as currently drawn; the district
## polygons come from CampaignTerritoryGeometry.generate_voronoi_from_sites.
##
## Authority boundaries:
##   - Ownership and control come only from CampaignTerritory (read-only).
##   - Faction colors come only from FactionSystem (read-only).
##   - Node positions are supplied by the caller (the map's rendered layout).
##   - Zero mutation of territory, node, route, or turn state.
##   - Territories with no drawn member nodes are skipped, never invented.
##
## Route lines stay in the node map; this layer only draws district fills
## and boundaries underneath them.
## ---------------------------------------------------------------------------

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTerritoryGeometry = preload("res://scripts/systems/campaign_territory_geometry.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

const NEUTRAL_BORDER := Color(0.45, 0.48, 0.52, 0.55)
const NEUTRAL_FILL := Color(0.45, 0.48, 0.52, 0.04)
const CONTESTED_BORDER := Color(0.95, 0.65, 0.20, 0.85)
const CONTESTED_FILL := Color(0.95, 0.65, 0.20, 0.10)
const CONTROLLED_FILL_ALPHA := 0.18
const CONTROLLED_BORDER_ALPHA := 0.90
const BORDER_WIDTH := 2.0


## Builds the district layout. node_positions maps node id -> Vector2 in canvas
## space. Returns {ok, errors, entries, skipped}; entries hold id, polygon,
## control, controller, fill and border. Pure: reads state, mutates nothing.
static func build_layout(bounds: Rect2, territories: Array, node_positions: Dictionary) -> Dictionary:
	var sites: Dictionary = {}
	var meta: Dictionary = {}
	var skipped: Array[String] = []
	for raw in territories:
		if not (raw is Dictionary):
			continue
		var tid := str(raw.get("id", "")).strip_edges()
		if tid == "":
			continue
		var sum := Vector2.ZERO
		var count := 0
		for member in raw.get("members", []):
			var mid := str(member)
			if node_positions.has(mid):
				sum += node_positions[mid]
				count += 1
		if count == 0:
			skipped.append(tid)
			continue
		sites[tid] = sum / float(count)
		meta[tid] = raw

	if sites.is_empty():
		return {"ok": true, "errors": [], "entries": [], "skipped": skipped}

	var result := CampaignTerritoryGeometry.generate_voronoi_from_sites(sites, bounds)
	if not bool(result.get("ok", false)):
		return {"ok": false, "errors": result.get("errors", []), "entries": [], "skipped": skipped}

	var entries: Array = []
	var regions: Dictionary = result.get("regions", {})
	var ids: Array = regions.keys()
	ids.sort()
	for tid in ids:
		var territory: Dictionary = meta[tid]
		var style := style_for(territory)
		entries.append({
			"id": tid,
			"polygon": PackedVector2Array(regions[tid]),
			"control": int(territory.get("control", CampaignTerritory.ControlState.UNCONTROLLED)),
			"controller": str(territory.get("controller", "")),
			"fill": style["fill"],
			"border": style["border"],
		})
	return {"ok": true, "errors": [], "entries": entries, "skipped": skipped}


## Colors for one territory. CONTROLLED uses the controller's faction color,
## CONTESTED uses a neutral warning amber, and UNCONTROLLED stays grey.
static func style_for(territory: Dictionary) -> Dictionary:
	var control := int(territory.get("control", CampaignTerritory.ControlState.UNCONTROLLED))
	if control == CampaignTerritory.ControlState.CONTROLLED:
		var controller := str(territory.get("controller", ""))
		if FactionSystem.has_faction(controller):
			var base: Color = FactionSystem.get_faction_paint(controller)["base"]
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
