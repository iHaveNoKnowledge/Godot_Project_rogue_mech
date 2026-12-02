class_name CampaignPilotPoints
extends RefCounted

## ---------------------------------------------------------------------------
## PILOT ACTION POINTS — ADR 0004 (user decisions 2026-12-02).
##
## The pilot has a budget of action points each campaign turn (4 by default).
## Moving the convoy one block and each listed map order cost points
## (CampaignC5Balance.pilot_points_per_turn / pilot_action_costs). Squads never
## spend them. At 0 points the pilot can do nothing more until END TURN, but
## the turn never ends by itself.
##
## Single owner of the points. The spend is stamped with the campaign turn, so
## a new turn restores the full budget with no turn hook (same pattern as
## CampaignMoveLedger). run_order() is the one gate every paid player order goes
## through: check, run the order, spend only if it succeeded. Primitives the
## order wraps stay unlimited for internal callers and tests.
##
## Firewalls: never advances turns, never runs an order itself except through
## run_order's callable, never touches credits, supply or forces.
## ---------------------------------------------------------------------------

static var _turn: int = -1
static var _spent: int = 0


static func _balance() -> CampaignC5Balance:
	return CampaignC5Balance.load_default()


## Points the pilot gets every turn.
static func points_per_turn() -> int:
	return maxi(_balance().pilot_points_per_turn, 0)


## Points one order costs (0 for orders that are not listed).
static func cost_of(action_id: String) -> int:
	return maxi(int(_balance().pilot_action_costs.get(action_id, 0)), 0)


## Points already spent in the current campaign turn.
static func points_spent() -> int:
	if _turn != CampaignTurnExecutive.get_turn():
		return 0
	return _spent


## Points the pilot still has this turn.
static func points_left() -> int:
	return maxi(points_per_turn() - points_spent(), 0)


static func can_afford(action_id: String) -> bool:
	return points_left() >= cost_of(action_id)


## Spends the cost of one order. Fails (and spends nothing) when the pilot
## cannot afford it.
static func spend(action_id: String) -> Dictionary:
	var cost := cost_of(action_id)
	if points_left() < cost:
		return {"ok": false, "reason": "no_action_points", "cost": cost, "points_left": points_left()}
	var turn := CampaignTurnExecutive.get_turn()
	if _turn != turn:
		_turn = turn
		_spent = 0
	_spent += cost
	return {"ok": true, "reason": "", "cost": cost, "points_left": points_left()}


## The gate for every paid player order: refuses with "no_action_points" when
## the pilot cannot afford it, otherwise runs `order` (a Callable returning a
## receipt Dictionary) and spends the cost only when the receipt says ok. The
## receipt is returned with "points_left" added.
static func run_order(action_id: String, order: Callable) -> Dictionary:
	if not can_afford(action_id):
		return {
			"ok": false,
			"reason": "no_action_points",
			"action_id": action_id,
			"cost": cost_of(action_id),
			"points_left": points_left(),
		}
	var receipt: Variant = order.call()
	var result: Dictionary = receipt if receipt is Dictionary else {"ok": false, "reason": "invalid_receipt"}
	if bool(result.get("ok", false)):
		spend(action_id)
	result["points_left"] = points_left()
	return result


## Current-turn spend only; a stale turn saves as nothing spent.
static func serialize() -> Dictionary:
	if _turn != CampaignTurnExecutive.get_turn() or _spent <= 0:
		return {}
	return {"turn": _turn, "spent": _spent}


static func deserialize(data: Variant) -> void:
	clear()
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	var t: Variant = d.get("turn", null)
	var s: Variant = d.get("spent", null)
	if not (t is int or t is float) or not (s is int or s is float):
		return
	if int(s) < 0:
		return
	_turn = int(t)
	_spent = int(s)


static func clear() -> void:
	_turn = -1
	_spent = 0
