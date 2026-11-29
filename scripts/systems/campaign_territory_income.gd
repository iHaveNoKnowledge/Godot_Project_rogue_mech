class_name CampaignTerritoryIncome
extends RefCounted

## ---------------------------------------------------------------------------
## TERRITORY INCOME OWNER — Phase C5-D (passive income settlement).
##
## Sole owner of passive territory income settlement. The campaign turn calls
## settle_for_turn() once per day boundary, the same way CampaignSupply owns
## the supply phase. This owner reads territory yields, credits the wallet, and
## records the settled turn.
##
## Authority boundaries:
##   - Territory yields and control are read through CampaignTerritory (read-only).
##   - The player faction comes only from FactionSystem.
##   - Credits are applied only through GlobalData.currency.
##   - Mission rewards are never paid here. CONTESTED and uncontrolled
##     territories yield nothing.
##   - Idempotent per campaign turn. Persistence of the settled turn is C5-J.
## ---------------------------------------------------------------------------

static var _last_settled_turn: int = -1


## Clears the idempotency marker. Called on campaign turn reset.
static func reset() -> void:
	_last_settled_turn = -1


## Settles passive income for campaign turn `turn`. A repeat settlement for the
## same or an earlier turn is a no-op.
static func settle_for_turn(turn: int) -> Dictionary:
	if turn <= _last_settled_turn:
		return {"ok": true, "applied": false, "reason": "already_settled", "turn": turn,
			"credits": 0, "scrap": 0, "territory_ids": []}
	var faction := FactionSystem.get_player_faction()
	var income := CampaignTerritory.get_controlled_income(faction)
	var credits := int(income.get("credits", 0))
	var scrap := int(income.get("scrap", 0))
	if credits > 0:
		GlobalData.currency.gain_credits(credits)
	if scrap > 0:
		GlobalData.currency.gain_scrap(scrap)
	_last_settled_turn = turn
	return {"ok": true, "applied": true, "reason": "", "turn": turn, "faction_id": faction,
		"credits": credits, "scrap": scrap, "territory_ids": income.get("territory_ids", [])}


## Save payload (C5-J): the last settled campaign turn.
static func serialize() -> Dictionary:
	return {"last_settled_turn": _last_settled_turn}


## Restores the settlement marker. Missing or wrong-typed data restores to -1.
static func deserialize(data: Variant) -> void:
	reset()
	if data is Dictionary:
		_last_settled_turn = int((data as Dictionary).get("last_settled_turn", -1))
