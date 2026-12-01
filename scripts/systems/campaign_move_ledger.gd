class_name CampaignMoveLedger
extends RefCounted

## ---------------------------------------------------------------------------
## PLAYER MOVE LEDGER — one strategic move per unit per campaign turn.
##
## Owns one fact: how many strategic moves each player unit has used in the
## current campaign turn. A unit is a player detachment (its CampaignPlayerForce
## id) or the convoy (CONVOY_ID). Each record stamps the campaign turn it was
## made in, so a new turn frees every unit by itself: no turn phase runs here
## and the turn never calls this file.
##
## The limit is enforced by the two player move ORDERS, never by the one-hop
## primitives:
##   CampaignPlayerMovement.order_move       (convoy)
##   CampaignPlayerForceAction.order_move    (detachments)
## Each order validates the hop with its own primitive first, then asks this
## ledger, then records the move here. The primitives (move_player_to_node,
## move_player_detachment) stay unlimited for internal callers; player-facing
## UI must go through the orders.
##
## Firewalls: no movement, no topology reads, no turn advance, no cost.
## Stored under `campaign_move_ledger`; a missing key (old saves) restores
## empty, so every unit can move.
## ---------------------------------------------------------------------------

const CONVOY_ID := "convoy"
## Strategic moves each unit may make per campaign turn. User decision
## (2026-12-02): one block per turn, and moving costs nothing.
const MOVES_PER_TURN := 1

## mover_id -> {"turn": int, "used": int}
static var _used: Dictionary = {}


## Moves this unit has made in the current campaign turn.
static func moves_used(mover_id: String) -> int:
	var rec = _used.get(mover_id, null)
	if not (rec is Dictionary):
		return 0
	if int((rec as Dictionary).get("turn", -1)) != CampaignTurnExecutive.get_turn():
		return 0
	return int((rec as Dictionary).get("used", 0))


static func moves_left(mover_id: String) -> int:
	return maxi(MOVES_PER_TURN - moves_used(mover_id), 0)


static func can_move(mover_id: String) -> bool:
	return mover_id != "" and moves_left(mover_id) > 0


## Uses one move of this unit's allowance. False (and nothing recorded) when
## the unit has none left this turn.
static func record_move(mover_id: String) -> bool:
	if not can_move(mover_id):
		return false
	_used[mover_id] = {
		"turn": CampaignTurnExecutive.get_turn(),
		"used": moves_used(mover_id) + 1,
	}
	return true


## Units with no move left this turn, sorted.
static func get_spent_ids() -> Array:
	var out: Array = []
	for mid in _used.keys():
		if not can_move(str(mid)):
			out.append(str(mid))
	out.sort()
	return out


## Current-turn records only (older ones no longer limit anything).
static func serialize() -> Dictionary:
	var rows := {}
	var ids := _used.keys()
	ids.sort()
	for mid in ids:
		var used := moves_used(str(mid))
		if used > 0:
			rows[str(mid)] = {"turn": CampaignTurnExecutive.get_turn(), "used": used}
	return {"used": rows}


## Restores records. Rows with an empty id, a negative turn or a negative or
## non-numeric count are skipped. Call after the campaign turn is restored.
static func deserialize(data: Variant) -> void:
	clear()
	if not (data is Dictionary):
		return
	var rows = (data as Dictionary).get("used", {})
	if not (rows is Dictionary):
		return
	for key in rows:
		var mid := str(key).strip_edges()
		var row = rows[key]
		if mid == "" or not (row is Dictionary):
			continue
		var turn_raw = (row as Dictionary).get("turn", null)
		var used_raw = (row as Dictionary).get("used", null)
		if not (turn_raw is int or turn_raw is float) or not (used_raw is int or used_raw is float):
			continue
		if int(turn_raw) < 0 or int(used_raw) < 0:
			continue
		_used[mid] = {"turn": int(turn_raw), "used": int(used_raw)}


static func clear() -> void:
	_used.clear()
