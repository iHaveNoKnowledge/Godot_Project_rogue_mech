class_name CampaignArrivals
extends RefCounted

## ---------------------------------------------------------------------------
## SCHEDULED SQUAD ARRIVALS — C5 squad tokens step 3 (user-approved 2026-12-02).
##
## Owns the scenario's pending arrival schedule: NPC squads that enter the map
## on a given campaign turn (Outland on block_frontier, which owns no territory
## and starts with no squad).
##   - load_schedule() reads ScenarioDefinition.scheduled_arrival_specs once,
##     at scenario start (CampaignScenarioInitializer).
##   - process_turn(turn) runs once per day boundary from the campaign turn. It
##     registers every due squad through CampaignForce.register_force (the NPC
##     force authority) and drops it from the schedule, so a squad arrives at
##     most once, even across save/load.
## Runtime callers of register_force are therefore: CampaignBaseDefense
## (assault attackers) and this file (scheduled arrivals).
##
## Not a general strategic event system (that is C9): no conditions, choices,
## rewards, movement or AI. Arrived squads belong to CampaignForce; this file
## never edits them afterwards.
##
## Stored under `campaign_arrivals` ({pending: [...]}); a missing key (old
## saves) restores an empty schedule.
## ---------------------------------------------------------------------------

const DEFAULT_FORCE_TYPE := "PATROL"

## Pending arrivals sorted by (turn, force_id). Each row:
## {force_id, slug, turn, faction, force_type, node_id, unit_count, strength}
static var _pending: Array = []


## Replaces the schedule with the authored specs. Spec shape:
##   {slug, turn, faction, force_type, node_id, unit_count, strength}
## `turn` is the campaign turn the squad appears on (>= 1). Invalid specs are
## skipped and reported. Returns {accepted: [force_id...], rejected: [{index, reason}]}.
static func load_schedule(specs: Array, sector: int = 1) -> Dictionary:
	clear()
	var accepted: Array = []
	var rejected: Array = []
	var seen := {}
	for i in range(specs.size()):
		var row := _normalise(specs[i], sector)
		var reason := str(row.get("reason", ""))
		if reason == "" and seen.has(str(row["force_id"])):
			reason = "duplicate_slug"
		if reason != "":
			rejected.append({"index": i, "reason": reason})
			continue
		seen[str(row["force_id"])] = true
		row.erase("reason")
		_pending.append(row)
		accepted.append(str(row["force_id"]))
	_pending.sort_custom(_row_order)
	return {"accepted": accepted, "rejected": rejected}


## Pending arrivals (deep copy, sorted by turn then id).
static func get_pending() -> Array:
	return _pending.duplicate(true)


## Pending arrivals due exactly on `turn` (read-only, e.g. for a forecast).
static func get_due_on(turn: int) -> Array:
	var out: Array = []
	for row in _pending:
		if int((row as Dictionary).get("turn", 0)) == turn:
			out.append((row as Dictionary).duplicate(true))
	return out


## Registers every pending squad whose turn has come (turn <= `turn`) and
## removes it from the schedule. Returns {turn, arrived: [{force_id, faction,
## node_id, unit_count, strength}], failed: [{force_id, reason}]}. A squad
## CampaignForce refuses (unknown node, id taken by a different squad) is
## dropped and reported, never retried.
static func process_turn(turn: int) -> Dictionary:
	var arrived: Array = []
	var failed: Array = []
	var keep: Array = []
	for row in _pending:
		var r: Dictionary = row
		if int(r.get("turn", 0)) > turn:
			keep.append(r)
			continue
		var fid := str(r.get("force_id", ""))
		var got := CampaignForce.register_force(
			fid,
			str(r.get("force_type", DEFAULT_FORCE_TYPE)),
			str(r.get("faction", "")),
			str(r.get("node_id", "")),
			"",
			int(r.get("unit_count", 0)),
			int(r.get("strength", 0)))
		if got == "":
			failed.append({"force_id": fid, "reason": "register_rejected"})
			continue
		arrived.append({
			"force_id": got,
			"faction": str(r.get("faction", "")),
			"node_id": str(r.get("node_id", "")),
			"unit_count": int(r.get("unit_count", 0)),
			"strength": int(r.get("strength", 0)),
		})
	_pending = keep
	return {"turn": turn, "arrived": arrived, "failed": failed}


static func serialize() -> Dictionary:
	return {"pending": _pending.duplicate(true)}


## Restores the schedule. Malformed rows are skipped (same checks as
## load_schedule, except node and faction existence, which are checked
## again when the squad arrives).
static func deserialize(data: Variant) -> void:
	clear()
	if not (data is Dictionary):
		return
	var rows = (data as Dictionary).get("pending", [])
	if not (rows is Array):
		return
	var seen := {}
	for raw in rows:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw
		var fid := str(d.get("force_id", "")).strip_edges()
		var turn_raw = d.get("turn", null)
		var units_raw = d.get("unit_count", null)
		var str_raw = d.get("strength", null)
		if fid == "" or seen.has(fid):
			continue
		if not (turn_raw is int or turn_raw is float) or int(turn_raw) < 1:
			continue
		if not (units_raw is int or units_raw is float) or int(units_raw) <= 0:
			continue
		if not (str_raw is int or str_raw is float) or int(str_raw) < 0:
			continue
		var ftype := str(d.get("force_type", DEFAULT_FORCE_TYPE))
		if not CampaignForce.is_valid_type(ftype):
			continue
		seen[fid] = true
		_pending.append({
			"force_id": fid,
			"slug": str(d.get("slug", "")),
			"turn": int(turn_raw),
			"faction": str(d.get("faction", "")),
			"force_type": ftype,
			"node_id": str(d.get("node_id", "")),
			"unit_count": int(units_raw),
			"strength": int(str_raw),
		})
	_pending.sort_custom(_row_order)


static func clear() -> void:
	_pending.clear()


## One authored spec -> a pending row, or {"reason": ...} when invalid.
static func _normalise(spec: Variant, sector: int) -> Dictionary:
	if not (spec is Dictionary):
		return {"reason": "not_a_dictionary"}
	var d: Dictionary = spec
	var slug := str(d.get("slug", "")).strip_edges()
	var fid := CampaignForce.make_force_id(sector, slug)
	if slug == "" or fid == "":
		return {"reason": "missing_slug"}
	var turn_raw = d.get("turn", null)
	if not (turn_raw is int or turn_raw is float) or float(turn_raw) != floor(float(turn_raw)) or int(turn_raw) < 1:
		return {"reason": "invalid_turn"}
	var ftype := str(d.get("force_type", DEFAULT_FORCE_TYPE)).strip_edges().to_upper()
	if not CampaignForce.is_valid_type(ftype):
		return {"reason": "invalid_force_type"}
	var faction := str(d.get("faction", "")).strip_edges()
	if faction == "" or not FactionSystem.has_faction(faction):
		return {"reason": "invalid_faction"}
	var nid := str(d.get("node_id", "")).strip_edges()
	if nid == "" or not CampaignNodeRegistry.has_node(nid):
		return {"reason": "unknown_node"}
	var units_raw = d.get("unit_count", null)
	if not (units_raw is int or units_raw is float) or int(units_raw) <= 0:
		return {"reason": "invalid_unit_count"}
	var str_raw = d.get("strength", null)
	if not (str_raw is int or str_raw is float) or int(str_raw) < 0:
		return {"reason": "invalid_strength"}
	return {
		"force_id": fid,
		"slug": slug,
		"turn": int(turn_raw),
		"faction": faction,
		"force_type": ftype,
		"node_id": nid,
		"unit_count": int(units_raw),
		"strength": int(str_raw),
		"reason": "",
	}


static func _row_order(a: Dictionary, b: Dictionary) -> bool:
	if int(a["turn"]) != int(b["turn"]):
		return int(a["turn"]) < int(b["turn"])
	return str(a["force_id"]) < str(b["force_id"])
