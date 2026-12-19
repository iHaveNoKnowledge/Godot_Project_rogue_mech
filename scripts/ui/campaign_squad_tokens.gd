class_name CampaignSquadTokens
extends RefCounted

## ---------------------------------------------------------------------------
## SQUAD TOKENS — strategic map view (squad tokens, step 1: show).
##
## Squads appear as tokens on the block they stand on, G-Gen / SRW style.
## Read-only view over existing owners; it owns no state of its own:
##   - CampaignPlayerForce detachments -> the player's tokens (player colour,
##     white ring so they read as "yours")
##   - CampaignForce (NPC squads)      -> faction-coloured tokens
##   - CampaignPlayerMovement node     -> the convoy marker (player-colour diamond)
## Colours come from CampaignMapColors (map slot colours: the player is always
## blue). Every token has a drop shadow and a dark outline so it never blends
## into the tint of the block under it.
## build_tokens() is pure (arrays in, layout out) so it is testable headless;
## draw() only paints. Nothing here moves, creates or changes a squad: movement
## stays with CampaignPlayerForceAction / CampaignForceMovement. A unit that
## already moved this turn (CampaignMoveLedger) is drawn greyed out.
## ---------------------------------------------------------------------------

const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const CampaignMapColors = preload("res://scripts/ui/campaign_map_colors.gd")

const KIND_PLAYER := "player"
const KIND_NPC := "npc"
const KIND_CONVOY := "convoy"
const CONVOY_ID := "convoy"

const RADIUS := 13.0
const GAP := 6.0
const PER_ROW := 4
const CONVOY_OFFSET := Vector2(0, -30)
const CONVOY_SIZE := 10.0
const COLOR_UNATTRIBUTED := CampaignMapColors.COLOR_UNKNOWN
const COLOR_SHADOW := Color(0, 0, 0, 0.5)
const COLOR_OUTLINE := Color(0.03, 0.03, 0.04, 0.95)
const SHADOW_OFFSET := Vector2(2.0, 2.5)
const ACTIVE_STATE := 0 # ACTIVE in both CampaignForce and CampaignPlayerForce
## How far a spent token's colour is pulled towards grey (0 = none, 1 = grey).
const SPENT_GREY := 0.6


## node_positions: {node_id: Vector2} (where a squad on that node is drawn).
## npc_forces: CampaignForce.get_forces(). detachments: CampaignPlayerForce
## .get_detachments(). Only ACTIVE squads on known nodes become tokens.
## Squads sharing a node are laid out in rows of PER_ROW, centred on the node,
## player squads first, each group sorted by id so the layout is stable.
## spent: {token_id: true} for units that used their move this turn (the
## convoy as CONVOY_ID); those tokens get "spent": true and are drawn dimmed.
static func build_tokens(node_positions: Dictionary, npc_forces: Array, detachments: Array,
		player_faction: String, convoy_node_id: String, spent: Dictionary = {}) -> Array:
	var per_node := {}
	for d in detachments:
		var t := _squad_token(d, KIND_PLAYER, player_faction, node_positions)
		if not t.is_empty():
			_push(per_node, t)
	for f in npc_forces:
		var t := _squad_token(f, KIND_NPC, str((f as Dictionary).get("faction", "")), node_positions)
		if not t.is_empty():
			_push(per_node, t)

	var out: Array = []
	var node_ids := per_node.keys()
	node_ids.sort()
	for nid in node_ids:
		var group: Array = per_node[nid]
		group.sort_custom(_token_order)
		var centre: Vector2 = node_positions[nid]
		var step := RADIUS * 2.0 + GAP
		for i in range(group.size()):
			var row := i / PER_ROW
			var in_row := mini(PER_ROW, group.size() - row * PER_ROW)
			var col := i % PER_ROW
			var x := (float(col) - float(in_row - 1) * 0.5) * step
			var y := float(row) * step
			var t: Dictionary = group[i]
			t["position"] = centre + Vector2(x, y)
			t["spent"] = spent.has(str(t["id"]))
			out.append(t)

	if convoy_node_id != "" and node_positions.has(convoy_node_id):
		out.append({
			"id": CONVOY_ID,
			"kind": KIND_CONVOY,
			"node_id": convoy_node_id,
			"faction": player_faction,
			"position": (node_positions[convoy_node_id] as Vector2) + CONVOY_OFFSET,
			"color": color_for_faction(player_faction),
			"label": "",
			"radius": CONVOY_SIZE,
			"spent": spent.has(CONVOY_ID),
		})
	return out


## Topmost token under a point, or {} when none. Used for clicks (step 2).
static func token_at(point: Vector2, tokens: Array) -> Dictionary:
	for i in range(tokens.size() - 1, -1, -1):
		var t: Dictionary = tokens[i]
		if point.distance_to(t["position"]) <= float(t.get("radius", RADIUS)):
			return t
	return {}


## Tokens standing on one node (convoy excluded).
static func tokens_on_node(tokens: Array, node_id: String) -> Array:
	var out: Array = []
	for t in tokens:
		if str(t.get("node_id", "")) == node_id and str(t.get("kind", "")) != KIND_CONVOY:
			out.append(t)
	return out


## Map colour of a faction (slot colours; battle paint is not used here).
static func color_for_faction(faction_id: String) -> Color:
	return CampaignMapColors.color_for(faction_id)


static func draw(canvas: CanvasItem, tokens: Array, font: Font) -> void:
	for t in tokens:
		var pos: Vector2 = t["position"]
		var col: Color = t["color"]
		var r := float(t.get("radius", RADIUS))
		if bool(t.get("spent", false)):
			# Used its move this turn: greyed out, like a unit that has acted.
			col = col.lerp(Color(0.35, 0.36, 0.38, 1.0), SPENT_GREY)
		if str(t.get("kind", "")) == KIND_CONVOY:
			# The convoy is yours: player colour, white edge, dark outline, shadow.
			var diamond := _diamond(pos, r)
			canvas.draw_colored_polygon(_diamond(pos + SHADOW_OFFSET, r), COLOR_SHADOW)
			canvas.draw_polyline(_closed(_diamond(pos, r + 1.5)), COLOR_OUTLINE, 3.0, true)
			canvas.draw_colored_polygon(diamond, col)
			canvas.draw_polyline(_closed(diamond), Color(1, 1, 1, 0.95), 2.0, true)
			continue
		canvas.draw_circle(pos + SHADOW_OFFSET, r + 1.5, COLOR_SHADOW)
		canvas.draw_circle(pos, r + 2.5, COLOR_OUTLINE)
		canvas.draw_circle(pos, r, col)
		var ring := Color(1, 1, 1, 0.95) if str(t.get("kind", "")) == KIND_PLAYER else COLOR_OUTLINE
		canvas.draw_arc(pos, r, 0.0, TAU, 32, ring, 2.5, true)
		var label := str(t.get("label", ""))
		if font != null and label != "":
			var fs := 12
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			canvas.draw_string(font, pos + Vector2(-w * 0.5, fs * 0.35), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 1))


static func _diamond(pos: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([pos + Vector2(0, -r), pos + Vector2(r, 0), pos + Vector2(0, r), pos + Vector2(-r, 0)])


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out := points.duplicate()
	out.append(points[0])
	return out


static func _squad_token(rec: Variant, kind: String, faction_id: String, node_positions: Dictionary) -> Dictionary:
	if not (rec is Dictionary):
		return {}
	var d: Dictionary = rec
	if int(d.get("state", -1)) != ACTIVE_STATE:
		return {}
	var nid := str(d.get("node_id", ""))
	if nid == "" or not node_positions.has(nid):
		return {}
	return {
		"id": str(d.get("id", "")),
		"kind": kind,
		"node_id": nid,
		"faction": faction_id,
		"color": color_for_faction(faction_id),
		"label": str(int(d.get("unit_count", 0))),
		"units": int(d.get("unit_count", 0)),
		"strength": int(d.get("strength", 0)),
		"radius": RADIUS,
	}


static func _push(per_node: Dictionary, t: Dictionary) -> void:
	var nid := str(t["node_id"])
	if not per_node.has(nid):
		per_node[nid] = []
	(per_node[nid] as Array).append(t)


static func _token_order(a: Dictionary, b: Dictionary) -> bool:
	var ka := 0 if str(a["kind"]) == KIND_PLAYER else 1
	var kb := 0 if str(b["kind"]) == KIND_PLAYER else 1
	if ka != kb:
		return ka < kb
	return str(a["id"]) < str(b["id"])
