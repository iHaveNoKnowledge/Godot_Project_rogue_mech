class_name CampaignMissionRegistry
extends RefCounted

## ---------------------------------------------------------------------------
## NODE MISSION REGISTRY — Phase C5-I (plan §4.7, §4.8).
##
## Owns daily node missions and long-term missions.
##
## Daily missions:
##   - Rotate at the campaign day boundary. Each node gets one template chosen
##     from the configured list by (turn + node index) mod template count.
##   - Single claim: completing a daily mission records a receipt keyed by
##     (turn, node_id, mission_id). The mission then disappears from the node
##     for the rest of that cycle.
##   - Next day boundary: rotation replaces the mission and clears completion.
##   - Receipts survive serialize/deserialize, so reload cannot re-claim.
##
## Long-term missions:
##   - Persist across days and track progress toward a target.
##   - Reward once when complete, then are flagged RESOLVED permanently.
##
## Authority boundaries:
##   - Rewards go only through GlobalData.currency (credits, scrap) and
##     CampaignPlayerManpowerPool.award (bonus Grunts).
##   - Mission rewards never touch territory income (C5-D).
##   - Templates and reward amounts are configuration, supplied by the caller.
##     The defaults are PLACEHOLDER values marked as unbalanced.
## ---------------------------------------------------------------------------

const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")

## PLACEHOLDER templates (unbalanced). Callers may replace them with
## configuration via set_daily_templates().
const DEFAULT_DAILY_TEMPLATES := [
	{"id": "daily_patrol", "reward_credits": 20, "reward_scrap": 0, "reward_grunts": 0},
	{"id": "daily_cache", "reward_credits": 0, "reward_scrap": 5, "reward_grunts": 0},
	{"id": "daily_recruit", "reward_credits": 0, "reward_scrap": 0, "reward_grunts": 1},
]

static var _daily_templates: Array = []
static var _daily: Dictionary = {}          # node_id -> {mission_id, turn, completed}
static var _receipts: Array = []            # {turn, node_id, mission_id}
static var _long: Dictionary = {}           # mission_id -> record
static var _rotated_turn: int = -1


static func reset() -> void:
	_daily_templates = DEFAULT_DAILY_TEMPLATES.duplicate(true)
	_daily.clear()
	_receipts.clear()
	_long.clear()
	_rotated_turn = -1


static func set_daily_templates(templates: Array) -> void:
	_daily_templates = templates.duplicate(true) if not templates.is_empty() else DEFAULT_DAILY_TEMPLATES.duplicate(true)


## Rotates daily missions for campaign turn `turn`. Idempotent per turn.
static func rotate_daily(turn: int) -> Dictionary:
	if turn <= _rotated_turn or _daily_templates.is_empty():
		return {"ok": true, "applied": false, "turn": turn, "assigned": 0}
	var nodes := CampaignNodeRegistry.get_nodes()
	var ids: Array = []
	for n in nodes:
		ids.append(str((n as Dictionary).get("id", "")))
	ids.sort()
	_daily.clear()
	for i in range(ids.size()):
		var template: Dictionary = _daily_templates[(turn + i) % _daily_templates.size()]
		_daily[ids[i]] = {"mission_id": str(template.get("id", "")), "turn": turn, "completed": false}
	_rotated_turn = turn
	return {"ok": true, "applied": true, "turn": turn, "assigned": ids.size()}


## Returns the active daily mission at a node, or {} if none or completed.
static func get_daily_for_node(node_id: String) -> Dictionary:
	if not _daily.has(node_id):
		return {}
	var d: Dictionary = _daily[node_id]
	if bool(d.get("completed", false)):
		return {}
	return d.duplicate(true)


## Completes the daily mission at `node_id` for `turn` and pays its reward once.
static func complete_daily(node_id: String, turn: int) -> Dictionary:
	if not _daily.has(node_id):
		return {"ok": false, "reason": "no_daily_mission"}
	var d: Dictionary = _daily[node_id]
	if int(d.get("turn", -1)) != turn:
		return {"ok": false, "reason": "stale_mission"}
	if bool(d.get("completed", false)):
		return {"ok": false, "reason": "already_claimed"}
	var mission_id := str(d.get("mission_id", ""))
	var template := _template(mission_id)
	if template.is_empty():
		return {"ok": false, "reason": "unknown_mission"}
	_pay(template)
	d["completed"] = true
	var receipt := {"turn": turn, "node_id": node_id, "mission_id": mission_id}
	_receipts.append(receipt)
	return {"ok": true, "reason": "", "receipt": receipt.duplicate(true), "reward": _reward_summary(template)}


static func get_receipts() -> Array:
	return _receipts.duplicate(true)


## Declares a long-term mission (persists across days). Idempotent for the same
## definition. Returns false on conflicting re-definition or invalid target.
static func register_long_term(mission_id: String, target: int, reward: Dictionary) -> bool:
	if mission_id == "" or target <= 0:
		return false
	if _long.has(mission_id):
		var existing: Dictionary = _long[mission_id]
		return int(existing.get("target", 0)) == target
	_long[mission_id] = {"id": mission_id, "target": target, "progress": 0, "reward": reward.duplicate(true), "state": "active"}
	return true


## Adds progress. Completing the target pays the reward exactly once.
static func add_progress(mission_id: String, amount: int) -> Dictionary:
	if not _long.has(mission_id):
		return {"ok": false, "reason": "unknown_mission"}
	if amount <= 0:
		return {"ok": false, "reason": "invalid_amount"}
	var m: Dictionary = _long[mission_id]
	if str(m.get("state", "")) == "resolved":
		return {"ok": false, "reason": "already_resolved"}
	m["progress"] = mini(int(m.get("progress", 0)) + amount, int(m.get("target", 0)))
	var paid := false
	if int(m["progress"]) >= int(m.get("target", 0)):
		m["state"] = "resolved"
		_pay(m.get("reward", {}))
		paid = true
	return {"ok": true, "reason": "", "progress": int(m["progress"]), "resolved": paid}


static func get_long_term(mission_id: String) -> Dictionary:
	if not _long.has(mission_id):
		return {}
	return (_long[mission_id] as Dictionary).duplicate(true)


static func serialize() -> Dictionary:
	return {
		"daily": _daily.duplicate(true),
		"receipts": _receipts.duplicate(true),
		"long": _long.duplicate(true),
		"rotated_turn": _rotated_turn,
	}


static func deserialize(data: Variant) -> void:
	reset()
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	if d.get("daily") is Dictionary:
		_daily = (d["daily"] as Dictionary).duplicate(true)
	if d.get("receipts") is Array:
		_receipts = (d["receipts"] as Array).duplicate(true)
	if d.get("long") is Dictionary:
		_long = (d["long"] as Dictionary).duplicate(true)
	_rotated_turn = int(d.get("rotated_turn", -1))


static func _template(mission_id: String) -> Dictionary:
	for t in _daily_templates:
		if str((t as Dictionary).get("id", "")) == mission_id:
			return t
	return {}


static func _pay(reward: Dictionary) -> void:
	var credits := int(reward.get("reward_credits", reward.get("credits", 0)))
	var scrap := int(reward.get("reward_scrap", reward.get("scrap", 0)))
	var grunts := int(reward.get("reward_grunts", reward.get("grunts", 0)))
	if credits > 0:
		GlobalData.currency.gain_credits(credits)
	if scrap > 0:
		GlobalData.currency.gain_scrap(scrap)
	if grunts > 0:
		CampaignPlayerManpowerPool.award(grunts)


static func _reward_summary(template: Dictionary) -> Dictionary:
	return {
		"credits": int(template.get("reward_credits", 0)),
		"scrap": int(template.get("reward_scrap", 0)),
		"grunts": int(template.get("reward_grunts", 0)),
	}
