class_name CampaignTerritoryClaimAction
extends RefCounted

## ---------------------------------------------------------------------------
## TERRITORY CLAIM ACTION — Phase C5-C (adjacent unowned claim).
##
## Lets the player claim an UNCONTROLLED territory that is adjacent to a
## territory the player already controls, paying the territory's claim cost.
##
## Authority boundaries:
##   - Control state is written only through CampaignTerritory.set_controlled.
##   - Faction identity comes only from FactionSystem.get_player_faction().
##   - Credits are spent only through GlobalData.currency (atomic try_spend_credits).
##   - Claiming does not advance the campaign turn, touch members/nodes/routes,
##     or resolve any battle. Enemy-held land is rejected (needs Turf War, C5-F).
##
## Receipts: successful claims append an in-memory receipt. They are not
## serialized until C5-J, so they are lost on save and load until then.
## ---------------------------------------------------------------------------

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

static var _receipts: Array = []
static var _next_receipt_id: int = 1


## Read-only check. Returns {ok, reason, territory_id, faction_id, cost}.
static func check_claim(territory_id: String) -> Dictionary:
	var tid := territory_id.strip_edges()
	var faction := FactionSystem.get_player_faction()
	var base := {"ok": false, "reason": "", "territory_id": tid, "faction_id": faction, "cost": 0}
	if tid == "" or not CampaignTerritory.has_territory(tid):
		base["reason"] = "unknown_territory"
		return base
	var state := CampaignTerritory.get_control_state(tid)
	if state == CampaignTerritory.ControlState.CONTROLLED:
		base["reason"] = "already_controlled"
		return base
	if state == CampaignTerritory.ControlState.CONTESTED:
		base["reason"] = "territory_contested"
		return base
	if not _is_adjacent_to_player_control(tid, faction):
		base["reason"] = "not_adjacent"
		return base
	base["ok"] = true
	base["cost"] = CampaignTerritory.get_claim_cost(tid)
	return base


## Executes a claim. Validation runs first; credits are spent before control
## changes, and refunded if the control write were ever rejected.
static func claim(territory_id: String) -> Dictionary:
	var check := check_claim(territory_id)
	if not bool(check.get("ok", false)):
		return check
	var tid: String = check["territory_id"]
	var faction: String = check["faction_id"]
	var cost: int = int(check["cost"])

	if cost > 0 and not GlobalData.currency.try_spend_credits(cost):
		check["ok"] = false
		check["reason"] = "insufficient_credits"
		return check

	if not CampaignTerritory.set_controlled(tid, faction):
		if cost > 0:
			GlobalData.currency.gain_credits(cost)
		check["ok"] = false
		check["reason"] = "control_update_failed"
		return check

	var receipt := {
		"id": _next_receipt_id,
		"territory_id": tid,
		"faction_id": faction,
		"cost_credits": cost,
		"campaign_turn": CampaignTurnExecutive.get_turn(),
	}
	_next_receipt_id += 1
	_receipts.append(receipt)
	return {"ok": true, "reason": "", "territory_id": tid, "faction_id": faction, "cost": cost, "receipt": receipt.duplicate(true)}


## Returns the first claimable territory containing the node, or "" if none.
## Read-only; used by the node inspection UI and the dispatch handler.
static func get_claimable_territory_for_node(node_id: String) -> String:
	for t in CampaignTerritory.get_territories_for_node(node_id):
		var tid := str((t as Dictionary).get("id", ""))
		if bool(check_claim(tid).get("ok", false)):
			return tid
	return ""


static func get_receipts() -> Array:
	return _receipts.duplicate(true)


static func clear_receipts() -> void:
	_receipts.clear()
	_next_receipt_id = 1


## Dispatch handler for the "claim" intent. Payload is unused; the territory is
## resolved from the target node.
static func handle_claim(intent: Dictionary) -> Dictionary:
	var action_id := str(intent.get("action_id", "")).strip_edges()
	var node_id := str(intent.get("node_id", "")).strip_edges()
	if action_id != "claim":
		return {"ok": false, "reason": "invalid_action_for_handler", "action_id": action_id, "node_id": node_id}
	if node_id == "" or not CampaignNodeRegistry.has_node(node_id):
		return {"ok": false, "reason": "unknown_node", "action_id": action_id, "node_id": node_id}
	var tid := get_claimable_territory_for_node(node_id)
	if tid == "":
		return {"ok": false, "reason": "no_claimable_territory", "action_id": action_id, "node_id": node_id}
	var result := claim(tid)
	result["action_id"] = action_id
	result["node_id"] = node_id
	return result


static func _is_adjacent_to_player_control(territory_id: String, faction: String) -> bool:
	for n in CampaignTerritory.get_neighbors(territory_id):
		var nid := str(n)
		if CampaignTerritory.is_controlled(nid) and CampaignTerritory.get_controller(nid) == faction:
			return true
	return false


## Save payload (C5-J): receipts and the next receipt id.
static func serialize() -> Dictionary:
	return {"receipts": _receipts.duplicate(true), "next_id": _next_receipt_id}


## Restores receipts. Missing or wrong-typed data restores to none.
static func deserialize(data: Variant) -> void:
	clear_receipts()
	if not (data is Dictionary):
		return
	var raw = (data as Dictionary).get("receipts", [])
	if raw is Array:
		for r in raw:
			if r is Dictionary:
				_receipts.append((r as Dictionary).duplicate(true))
	_next_receipt_id = maxi(int((data as Dictionary).get("next_id", 1)), 1)
