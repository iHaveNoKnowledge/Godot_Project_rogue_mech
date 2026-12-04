class_name CampaignResearch
extends RefCounted

## ---------------------------------------------------------------------------
## RESEARCH LINES — ADR 0006 (skeleton: lines, steps, unlocks, data-core cost).
##
## Standard is unlocked from the start. Two lines grow from Standard, each with
## three steps: BASTION (armour) and RAPTOR (mobility). The first step of a line
## is named after the line; later steps are revisions (MKII, MKIII).
## Each step costs data cores, rising with the step (cheap first, expensive later).
##
## Not decided yet (see ADR 0006): model stats, base-level gating, and the
## research screen. This file owns only which models are unlocked and what each
## step costs. Data cores are spent through CurrencyManager.
## ---------------------------------------------------------------------------

const STANDARD := "standard"

## model id -> {name, line, tier, cost}. Tier 0 is Standard; cost is data cores.
const MODELS := {
	"standard": {"name": "Standard", "line": "", "tier": 0, "cost": 0},
	"bastion_1": {"name": "BASTION", "line": "bastion", "tier": 1, "cost": 1},
	"bastion_2": {"name": "BASTION MKII", "line": "bastion", "tier": 2, "cost": 2},
	"bastion_3": {"name": "BASTION MKIII", "line": "bastion", "tier": 3, "cost": 3},
	"raptor_1": {"name": "RAPTOR", "line": "raptor", "tier": 1, "cost": 1},
	"raptor_2": {"name": "RAPTOR MKII", "line": "raptor", "tier": 2, "cost": 2},
	"raptor_3": {"name": "RAPTOR MKIII", "line": "raptor", "tier": 3, "cost": 3},
}

## Each line in order; a step needs the step before it in the same line.
const LINES := {
	"bastion": ["bastion_1", "bastion_2", "bastion_3"],
	"raptor": ["raptor_1", "raptor_2", "raptor_3"],
}

## Unlocked model ids in unlock order (Standard first).
static var _unlocked: Array = [STANDARD]


static func reset() -> void:
	_unlocked = [STANDARD]


static func is_unlocked(model_id: String) -> bool:
	return _unlocked.has(model_id)


static func get_unlocked() -> Array:
	return _unlocked.duplicate()


## Next step of a line that is not yet unlocked, or "" when the line is complete.
static func next_step(line: String) -> String:
	if not LINES.has(line):
		return ""
	for m in LINES[line]:
		if not is_unlocked(str(m)):
			return str(m)
	return ""


## Can this model be researched now? Returns {ok, reason}.
static func can_research(model_id: String) -> Dictionary:
	if not MODELS.has(model_id):
		return {"ok": false, "reason": "unknown_model"}
	if is_unlocked(model_id):
		return {"ok": false, "reason": "already_unlocked"}
	var line := str(MODELS[model_id].get("line", ""))
	if next_step(line) != model_id:
		return {"ok": false, "reason": "previous_step_missing"}
	return {"ok": true, "reason": ""}


## Researches one step, paying its data-core cost. Atomic.
static func research(model_id: String) -> Dictionary:
	var check := can_research(model_id)
	if not bool(check.get("ok", false)):
		return check
	var cost := int(MODELS[model_id].get("cost", 0))
	if not GlobalData.currency.try_spend_data_cores(cost):
		return {"ok": false, "reason": "insufficient_data_cores", "cost": cost}
	_unlocked.append(model_id)
	return {"ok": true, "reason": "", "model_id": model_id, "cost": cost}


## The model a squad uses by default: the highest tier unlocked. Among equal tiers
## the one unlocked first wins (a tie-break assumption, see ADR 0006).
static func default_model() -> String:
	var best := STANDARD
	var best_tier := 0
	for m in _unlocked:
		var tier := int(MODELS[m].get("tier", 0))
		if tier > best_tier:
			best = str(m)
			best_tier = tier
	return best


static func serialize() -> Dictionary:
	return {"unlocked": _unlocked.duplicate()}


static func deserialize(data: Variant) -> void:
	reset()
	if not (data is Dictionary) or not ((data as Dictionary).get("unlocked") is Array):
		return
	var out: Array = [STANDARD]
	for m in (data as Dictionary)["unlocked"]:
		var id := str(m)
		if not MODELS.has(id) or out.has(id):
			continue
		# Only a step whose previous steps in its line are already unlocked is accepted.
		var line := str(MODELS[id].get("line", ""))
		if line == "" or not LINES.has(line):
			continue
		var prior_ok := true
		for step in LINES[line]:
			if str(step) == id:
				break
			if not out.has(str(step)):
				prior_ok = false
				break
		if prior_ok:
			out.append(id)
	_unlocked = out
