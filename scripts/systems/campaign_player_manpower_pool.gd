class_name CampaignPlayerManpowerPool
extends RefCounted

## ---------------------------------------------------------------------------
## PLAYER GRUNT MANPOWER POOL — Phase C5-E.
##
## Single source of truth for the player's Grunt personnel (plan §4.5).
## Five-state accounting:
##   total      = available + committed        (derived, never stored)
##   available  = ready for Turf Wars, garrisons, or missions
##   committed  = assigned to an ongoing engagement
##   lost       = permanent casualties (lifetime)
##   survivors / casualties = last resolution (reporting)
##
## Invariant: total == available + committed at all times outside a
## transaction. Every mutator is atomic: a rejected call changes nothing.
##
## Authority boundaries:
##   - Hiring spends credits only through GlobalData.currency. The price per
##     Grunt is a parameter supplied by configuration, never hardcoded here.
##   - This pool never touches NPC CampaignForce records.
## ---------------------------------------------------------------------------

static var _available: int = 0
static var _committed: int = 0
static var _lost: int = 0
static var _last_survivors: int = 0
static var _last_casualties: int = 0


static func reset() -> void:
	_available = 0
	_committed = 0
	_lost = 0
	_last_survivors = 0
	_last_casualties = 0


## Returns the five-state snapshot plus the derived total.
static func get_state() -> Dictionary:
	return {
		"total": _available + _committed,
		"available": _available,
		"committed": _committed,
		"lost": _lost,
		"last_survivors": _last_survivors,
		"last_casualties": _last_casualties,
	}


static func is_invariant_ok() -> bool:
	return _available >= 0 and _committed >= 0 and _lost >= 0


## Hires `count` Grunts at `cost_per_grunt` credits each. Atomic: the spend
## happens first, and a failed spend changes nothing. Free grants (cost 0) skip
## the wallet.
static func hire(count: int, cost_per_grunt: int) -> Dictionary:
	if count <= 0 or cost_per_grunt < 0:
		return {"ok": false, "reason": "invalid_amount", "cost": 0}
	var cost := count * cost_per_grunt
	if cost > 0 and not GlobalData.currency.try_spend_credits(cost):
		return {"ok": false, "reason": "insufficient_credits", "cost": cost}
	_available += count
	return {"ok": true, "reason": "", "cost": cost, "hired": count}


## Grants bonus Grunts from a reward table (no cost). Used by territory captures
## and mission rewards.
static func award(count: int) -> Dictionary:
	if count <= 0:
		return {"ok": false, "reason": "invalid_amount"}
	_available += count
	return {"ok": true, "reason": "", "awarded": count}


## Takes `count` available Grunts out of the pool to form a squad (ADR 0004).
## Atomic. The squad owns them from then on (CampaignHiring counts them).
static func assign_to_squad(count: int) -> Dictionary:
	if count <= 0:
		return {"ok": false, "reason": "invalid_amount"}
	if count > _available:
		return {"ok": false, "reason": "insufficient_available"}
	_available -= count
	return {"ok": true, "reason": "", "assigned": count}


## Moves `count` Grunts from available to committed. Atomic.
static func commit(count: int) -> Dictionary:
	if count <= 0:
		return {"ok": false, "reason": "invalid_amount"}
	if count > _available:
		return {"ok": false, "reason": "insufficient_available"}
	_available -= count
	_committed += count
	return {"ok": true, "reason": "", "committed": count}


## Returns `count` committed Grunts to available with no losses (for example, a
## battle decided before they arrived). Atomic.
static func return_committed(count: int) -> Dictionary:
	if count <= 0:
		return {"ok": false, "reason": "invalid_amount"}
	if count > _committed:
		return {"ok": false, "reason": "insufficient_committed"}
	_committed -= count
	_available += count
	return {"ok": true, "reason": "", "returned": count}


## Resolves a committed engagement of `committed_count` Grunts with `survivors`
## alive. Casualties = committed_count - survivors. Atomic:
##   committed -= (S + C); available += S; lost += C.
static func resolve(committed_count: int, survivors: int) -> Dictionary:
	if committed_count <= 0 or survivors < 0 or survivors > committed_count:
		return {"ok": false, "reason": "invalid_resolution"}
	if committed_count > _committed:
		return {"ok": false, "reason": "insufficient_committed"}
	var casualties := committed_count - survivors
	_committed -= committed_count
	_available += survivors
	_lost += casualties
	_last_survivors = survivors
	_last_casualties = casualties
	return {"ok": true, "reason": "", "survivors": survivors, "casualties": casualties}


static func serialize() -> Dictionary:
	return {
		"available": _available,
		"committed": _committed,
		"lost": _lost,
		"last_survivors": _last_survivors,
		"last_casualties": _last_casualties,
	}


## Restores a pool from save data. Missing or wrong-typed fields restore as 0,
## and negative counts are rejected by resetting to zero.
static func deserialize(data: Variant) -> void:
	reset()
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	var avail := int(d.get("available", 0))
	var comm := int(d.get("committed", 0))
	var lost := int(d.get("lost", 0))
	if avail < 0 or comm < 0 or lost < 0:
		return
	_available = avail
	_committed = comm
	_lost = lost
	_last_survivors = maxi(int(d.get("last_survivors", 0)), 0)
	_last_casualties = maxi(int(d.get("last_casualties", 0)), 0)
