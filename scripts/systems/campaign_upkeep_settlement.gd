class_name CampaignUpkeepSettlement
extends RefCounted

## ---------------------------------------------------------------------------
## BASE UPKEEP SETTLEMENT OWNER — Phase C6-B (moved out of the turn executive).
##
## Sole owner of the day-boundary base upkeep charge. The campaign turn calls
## settle_base_upkeep() once per day boundary, after supply income is collected.
## This owner reads the player's live bases and charges SUPPLY through
## CampaignSupply. The turn executive holds no base authority.
##
## Authority boundaries:
##   - Base authority is read through CampaignBase.get_player_upkeep (read-only).
##   - SUPPLY is spent only through CampaignSupply.try_spend (atomic).
##   - A shortfall never destroys or disables a base (spec §11: crisis, not game
##     over). It is reported in the receipt and leaves the pool as-is.
## ---------------------------------------------------------------------------


## Charges day-boundary base upkeep. Returns the upkeep receipt:
## {cost, bases, paid, ok, shortfall?}.
static func settle_base_upkeep() -> Dictionary:
	var upkeep := CampaignBase.get_player_upkeep()
	var upkeep_cost := int(upkeep.get("cost", 0))
	var upkeep_receipt: Dictionary = {
		"cost": upkeep_cost,
		"bases": int(upkeep.get("bases", 0)),
		"paid": 0,
	}
	if upkeep_cost > 0:
		var paid := CampaignSupply.try_spend(CampaignSupply.KEY_SUPPLY, upkeep_cost)
		if bool(paid.get("ok", false)):
			upkeep_receipt["ok"] = true
			upkeep_receipt["paid"] = upkeep_cost
		else:
			upkeep_receipt["ok"] = false
			upkeep_receipt["shortfall"] = maxi(
				upkeep_cost - CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY), 0)
	else:
		upkeep_receipt["ok"] = true
	return upkeep_receipt
