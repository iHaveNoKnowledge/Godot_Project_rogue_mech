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

## Frame type names (the hangar's frame type strings) for each frame family.
const FRAME_TYPE_NAMES := {
	"standard": ["Standard Frame"],
	"medium": ["Medium Frame", "High-Mobility"],
	"heavy": ["Heavy Frame"],
	"thanatos": ["Thanatos Frame"],
}


## The model a frame type stands for ("" when unknown): Standard, RAPTOR (Medium), BASTION (Heavy), THANATOS.
static func model_for_frame_type(frame_type: String) -> String:
	var family := ""
	for f in FRAME_TYPE_NAMES:
		if frame_type in FRAME_TYPE_NAMES[f]:
			family = str(f)
	match family:
		"heavy":
			return "bastion_1"
		"medium":
			return "raptor_1"
		"standard":
			return "standard"
		"thanatos":
			return "thanatos_1"
	return ""
const FrameModuleSystem = preload("res://scripts/systems/frame_module_system.gd")

## Data cores to research one module blueprint (PROVISIONAL).
const BLUEPRINT_CORE_COST := 1
## Credits to fabricate one genuine module from its blueprint (PROVISIONAL).
const FABRICATION_CREDIT_COST := 150

## The generic counterpart of a genuine module (a drop without its blueprint becomes this).
const GENERIC_COUNTERPART := {
	"stride_servo_l": "stride_servo_basic_l", "stride_servo_r": "stride_servo_basic_r",
	"raptor_stride_drive": "raptor_stride_basic", "bastion_plate_servos": "bastion_plate_basic",
}

## Genuine (level 2) modules can only be fabricated from a blueprint the base owns. Owned blueprints: module ids.
static var _blueprints: Array = []

## model id -> {name, line, tier, cost}. Tier 0 is Standard; cost is data cores.
## Each model has base stats (its identity, ADR 0006 stats direction, PROVISIONAL): speed on the Standard = 100
## scale and load (kg-equivalent). "factory_module" is the module a model's frame comes with from the factory: a
## default, not a lock. It can be removed and swapped like any module.
const MODELS := {
	"standard": {"name": "Standard", "line": "", "tier": 0, "cost": 0, "speed": 100.0, "max_load": 100.0, "factory_module": ""},
	"bastion_1": {"name": "BASTION", "line": "bastion", "tier": 1, "cost": 1, "speed": 85.0, "max_load": 140.0, "factory_module": "bastion_plate_servos"},
	"bastion_2": {"name": "BASTION MKII", "line": "bastion", "tier": 2, "cost": 2, "speed": 88.0, "max_load": 150.0, "factory_module": "bastion_plate_servos"},
	"bastion_3": {"name": "BASTION MKIII", "line": "bastion", "tier": 3, "cost": 3, "speed": 90.0, "max_load": 160.0, "factory_module": "bastion_plate_servos"},
	"raptor_1": {"name": "RAPTOR", "line": "raptor", "tier": 1, "cost": 1, "speed": 150.0, "max_load": 70.0, "factory_module": "raptor_stride_drive"},
	"raptor_2": {"name": "RAPTOR MKII", "line": "raptor", "tier": 2, "cost": 2, "speed": 155.0, "max_load": 75.0, "factory_module": "raptor_stride_drive"},
	"raptor_3": {"name": "RAPTOR MKIII", "line": "raptor", "tier": 3, "cost": 3, "speed": 160.0, "max_load": 80.0, "factory_module": "raptor_stride_drive"},
	# THANATOS (own line, PROVISIONAL stats): a light, fast frame with a core servo as its factory module.
	"thanatos_1": {"name": "THANATOS", "line": "thanatos", "tier": 1, "cost": 1, "speed": 120.0, "max_load": 110.0, "factory_module": "thanatos_core_servo"},
}

## Mech HP of each model = frame HP + armour HP over the four mech slots (body, arms, leg).
## The head is part of the body (ADR 0001) and the legs are one slot, as in the hangar
## (checked in the running game: BODY+HEAD, LEGS). Sums of catalog parts (PROVISIONAL).
##   frame: standard 90 (body 40, arms 15+15, leg 20), medium 179 (body 75, arms 32+32, leg 40),
##          heavy 266 (body 110, arms 48+48, leg 60).
##   armour: line 210 (body 90, arms 35+35, leg 50), vanguard 300 (body 130, arms 50+50, leg 70),
##           hero3 315 (body 140, arms 50+50, leg 75), tankhead 340 (body 150, arms 55+55, leg 80).
const FRAME_HP := {"standard": 90, "medium": 179, "heavy": 266, "thanatos": 150}
const ARMOUR_HP := {"line": 210, "vanguard": 300, "hero3": 315, "tankhead": 340}
const MODEL_PARTS := {
	"standard": {"frame": "standard", "armour": "line"},
	"bastion_1": {"frame": "heavy", "armour": "vanguard"},
	"bastion_2": {"frame": "heavy", "armour": "hero3"},
	"bastion_3": {"frame": "heavy", "armour": "tankhead"},
	"raptor_1": {"frame": "medium", "armour": "line"},
	"raptor_2": {"frame": "medium", "armour": "vanguard"},
	"raptor_3": {"frame": "medium", "armour": "tankhead"},
	"thanatos_1": {"frame": "thanatos", "armour": "line"},
}

## Each line in order; a step needs the step before it in the same line.
const LINES := {
	"bastion": ["bastion_1", "bastion_2", "bastion_3"],
	"raptor": ["raptor_1", "raptor_2", "raptor_3"],
	"thanatos": ["thanatos_1"],
}


## The line a model belongs to ("" for Standard).
static func line_of(model_id: String) -> String:
	return str(MODELS.get(model_id, {}).get("line", ""))


## Credit multiplier for switching a squad to this model (ADR 0006: BASTION costs more).
static func switch_multiplier(model_id: String) -> float:
	if line_of(model_id) == "bastion":
		return CampaignC5Balance.load_default().bastion_switch_multiplier
	return 1.0


## Supply multiplier for repairing a squad of this model (ADR 0006: BASTION costs more to repair).
static func repair_multiplier(model_id: String) -> float:
	if line_of(model_id) == "bastion":
		return CampaignC5Balance.load_default().bastion_repair_multiplier
	return 1.0

## Unlocked model ids in unlock order (Standard first).
static var _unlocked: Array = [STANDARD]


static func reset() -> void:
	_unlocked = [STANDARD]
	_blueprints = []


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
	# A model's factory module comes with its blueprint (its genuine copy is known from the start of the line).
	_grant_blueprint(str(MODELS[model_id].get("factory_module", "")))
	return {"ok": true, "reason": "", "model_id": model_id, "cost": cost}


static func _grant_blueprint(module_id: String) -> void:
	if module_id != "" and not _blueprints.has(module_id) and FrameModuleSystem.MODULE_CATALOG.has(module_id):
		_blueprints.append(module_id)


## True when the base owns the blueprint of this module.
static func has_blueprint(module_id: String) -> bool:
	return _blueprints.has(module_id)


static func blueprints() -> Array:
	return _blueprints.duplicate()


## True for a genuine (level 2) module. Generic (level 1) modules are bought or salvaged, with no blueprint.
static func is_genuine(module_id: String) -> bool:
	return int(FrameModuleSystem.get_module(module_id).get("level", 1)) >= 2


## Researches a module's blueprint for BLUEPRINT_CORE_COST data cores.
static func research_blueprint(module_id: String) -> Dictionary:
	if not FrameModuleSystem.MODULE_CATALOG.has(module_id):
		return {"ok": false, "reason": "unknown_module"}
	if has_blueprint(module_id):
		return {"ok": false, "reason": "already_owned"}
	if not GlobalData.currency.try_spend_data_cores(BLUEPRINT_CORE_COST):
		return {"ok": false, "reason": "insufficient_data_cores", "cost": BLUEPRINT_CORE_COST}
	_blueprints.append(module_id)
	return {"ok": true, "reason": "", "module_id": module_id, "cost": BLUEPRINT_CORE_COST}


## The module salvage or loot gives for a dropped module. A genuine module needs its blueprint: without it the drop
## becomes its generic counterpart, or "" when there is none (nothing is given).
static func loot_module_id(module_id: String) -> String:
	if not FrameModuleSystem.MODULE_CATALOG.has(module_id):
		return ""
	if not is_genuine(module_id) or has_blueprint(module_id):
		return module_id
	return str(GENERIC_COUNTERPART.get(module_id, ""))


## Makes a genuine module from its blueprint into the module inventory. Generic modules are not fabricated here.
static func fabricate_genuine(module_id: String) -> Dictionary:
	if not FrameModuleSystem.MODULE_CATALOG.has(module_id):
		return {"ok": false, "reason": "unknown_module"}
	if not is_genuine(module_id):
		return {"ok": false, "reason": "not_genuine"}
	if not has_blueprint(module_id):
		return {"ok": false, "reason": "no_blueprint"}
	if not GlobalData.currency.try_spend_credits(FABRICATION_CREDIT_COST):
		return {"ok": false, "reason": "insufficient_credits", "cost": FABRICATION_CREDIT_COST}
	GlobalData.weapons.module_inventory.append(module_id)
	return {"ok": true, "reason": "", "module_id": module_id, "cost": FABRICATION_CREDIT_COST}


## Full mech HP of a model (frame + armour).
static func mech_hp(model_id: String) -> int:
	var parts: Dictionary = MODEL_PARTS.get(model_id, MODEL_PARTS[STANDARD])
	return int(FRAME_HP[str(parts["frame"])]) + int(ARMOUR_HP[str(parts["armour"])])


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
	return {"unlocked": _unlocked.duplicate(), "blueprints": _blueprints.duplicate()}


static func deserialize(data: Variant) -> void:
	reset()
	if data is Dictionary and (data as Dictionary).get("blueprints") is Array:
		for b in (data as Dictionary)["blueprints"]:
			var bid := str(b)
			if FrameModuleSystem.MODULE_CATALOG.has(bid) and not _blueprints.has(bid):
				_blueprints.append(bid)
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
