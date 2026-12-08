class_name TemplateDesign
extends RefCounted

## ---------------------------------------------------------------------------
## TEMPLATE DESIGN WORKSPACE — ADR 0006 (hangar design mode).
##
## The player designs a mech in the hangar without touching the mech they fight
## with. Opening the design saves the fielded mech's live state first, then loads
## the draft into the live working set. Closing the design saves the draft and
## loads the fielded mech back. Saving a template needs every required frame slot.
##
## Owns only the open/closed flag. The draft lives in CampaignTemplates. The live
## working set is HangarManager's; this file only calls it.
## ---------------------------------------------------------------------------

const HangarManager = preload("res://scripts/systems/hangar_manager.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")
const FrameSetSystem = preload("res://scripts/systems/frame_set_system.gd")
const ArmorSystem = preload("res://scripts/systems/armor_system.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")

static var _open: bool = false

## Keys of a snapshot that make up a design.
const DESIGN_KEYS := ["chassis_id", "frames", "parts", "damage", "equipped_backpack", "frame_modules", "module_placements", "weapon_loadout", "scrap_patches"]


static func is_open() -> bool:
	return _open


## Frame slots a template must fill.
static func required_slots() -> Array:
	return FrameSetSystem.SLOTS.duplicate()


## Missing required frame slots in a snapshot. Empty array means complete.
static func missing_slots(snapshot: Dictionary) -> Array:
	var frames: Variant = snapshot.get("frames", {})
	var missing: Array = []
	for slot in required_slots():
		var f: Variant = (frames as Dictionary).get(slot, null) if frames is Dictionary else null
		if not (f is Dictionary) or str((f as Dictionary).get("id", "")) == "":
			missing.append(str(slot))
	return missing


## Opens the design workspace. Saves the fielded mech first, then loads the draft (or a blank design).
static func open_design() -> Dictionary:
	if _open:
		return {"ok": true, "reason": "already_open"}
	HangarManager.save_active()
	var draft := CampaignTemplates.get_draft()
	var target: Dictionary = draft if not draft.is_empty() else {"chassis_id": "standard", "frames": {}, "parts": {}}
	if not HangarManager.apply_snapshot_to_live(target):
		return {"ok": false, "reason": "load_failed"}
	_open = true
	HangarManager.set_design_frozen(true)
	return {"ok": true, "reason": ""}


## Captures the live working set as a design snapshot (the design keys only).
static func capture_live() -> Dictionary:
	var full: Dictionary = HangarManager._capture_snapshot("design", "Design", "", 0)
	var out := {}
	for key in DESIGN_KEYS:
		out[key] = full.get(key, null)
	return out


## Closes the workspace: keeps the draft and loads the fielded mech back. Unpaid stock is
## never kept: a preview adds nothing to the inventory (ADR 0006), so the stock pieces are
## dropped from the inventory and out of the draft. Presets are applied again on reopen.
static func close_design() -> Dictionary:
	if not _open:
		return {"ok": true, "reason": "not_open"}
	var stock_uids := {}
	for inst in GlobalData.weapons.armor_inventory:
		if bool((inst as Dictionary).get("design_stock", false)):
			stock_uids[str((inst as Dictionary).get("uid", ""))] = true
	var draft := capture_live()
	var parts: Dictionary = draft.get("parts", {})
	for slot in parts.keys():
		var p: Variant = parts[slot]
		if p is Dictionary and stock_uids.has(str((p as Dictionary).get("uid", ""))):
			parts.erase(slot)
	draft["parts"] = parts
	CampaignTemplates.set_draft(draft)
	_drop_all_stock()
	var active := str(HangarManager.get_active_mech().get("id", ""))
	HangarManager.set_design_frozen(false)
	if active != "" and not HangarManager.load_mech_state(active):
		HangarManager.set_design_frozen(true)
		return {"ok": false, "reason": "restore_failed"}
	_open = false
	return {"ok": true, "reason": ""}


## Saves a snapshot as a template. Refused when a required frame slot is empty.
static func save_template(template_name: String, snapshot: Dictionary) -> Dictionary:
	var missing := missing_slots(snapshot)
	if not missing.is_empty():
		return {"ok": false, "reason": "missing_slots", "missing": missing}
	var design := {}
	for key in DESIGN_KEYS:
		design[key] = snapshot.get(key, null)
	return CampaignTemplates.create(template_name, design)


## Saves the live working set as a template (used by the hangar's SAVE button).


## Catalog frame type names that count as each frame family, in order of preference per slot.
## The medium family's leg is called High-Mobility in the catalog.
const FRAME_TYPE_NAMES := {
	"standard": ["Standard Frame"],
	"medium": ["Medium Frame", "High-Mobility"],
	"heavy": ["Heavy Frame"],
	"thanatos": ["Thanatos Frame"],
}


## Fills the four frame slots of the open design with the catalog frames of an
## unlocked model's frame family (a factory frame set). Armour is not touched.
static func apply_frame_preset(model_id: String) -> Dictionary:
	if not _open:
		return {"ok": false, "reason": "not_open"}
	if not CampaignResearch.MODELS.has(model_id) or not CampaignResearch.is_unlocked(model_id):
		return {"ok": false, "reason": "model_locked"}
	var family := str(CampaignResearch.MODEL_PARTS.get(model_id, {}).get("frame", ""))
	if not FRAME_TYPE_NAMES.has(family):
		return {"ok": false, "reason": "no_frame_family"}
	var picked := {}
	var missing: Array = []
	for slot in GlobalData.MECHA_SLOTS:
		var entry := _frame_entry_of_family(str(slot), family)
		if entry.is_empty():
			missing.append(str(slot))
		else:
			picked[str(slot)] = entry
	if not missing.is_empty():
		return {"ok": false, "reason": "no_catalog_frame", "missing": missing}
	for slot in picked:
		GlobalData.weapons.equipped_frames[slot] = GlobalData.ensure_frame_data_schema(picked[slot].duplicate(true), slot)
	var factory := _install_factory_module(model_id)
	return {"ok": true, "reason": "", "slots": picked.keys(), "factory": factory}


## A model's frame comes with the model's factory module (ADR 0006): a default fit in the first free socket of a
## section that takes it. It can be taken out and swapped like any module. A module already fitted is not doubled.
## Returns "fitted", "present" (already on the mech), "no_module" (the model has none) or "no_free_socket".
## The factory modules of the other models that are still fitted are taken out first (they are defaults of the
## previous model, not owned modules, so they do not go to the inventory). Modules the player fitted stay.
static func _install_factory_module(model_id: String) -> String:
	return fit_factory_module(str(CampaignResearch.MODELS.get(model_id, {}).get("factory_module", "")))


## The factory module of a frame family (the family's tier-1 model), chosen by the frame's type name.
## Standard frames have none. Used when a frame is fitted in the hangar (ADR 0006: a frame comes with its factory module).
static func factory_for_frame_type(frame_type: String) -> String:
	var model := model_for_frame_type(frame_type)
	return str(CampaignResearch.MODELS[model].get("factory_module", "")) if model != "" else ""


## The model a frame type stands for ("" when unknown): Heavy is BASTION, Medium is RAPTOR, Standard is Standard.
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


## Fits a factory module ("" for none) and takes out the other models' factory modules first.
## Returns "fitted", "present", "no_module" or "no_free_socket".
static func fit_factory_module(mod_id: String) -> String:
	FrameModuleSystem.init_slots_if_needed()
	for other in CampaignResearch.MODELS:
		var other_mod := str(CampaignResearch.MODELS[other].get("factory_module", ""))
		if other_mod == "" or other_mod == mod_id:
			continue
		for slot in ["body", "leg", "arm_left", "arm_right"]:
			var found := FrameModuleSystem.find_fitted(other_mod, slot)
			if found >= 0:
				GlobalData.weapons.frame_modules[slot][found] = ""
				FrameModuleSystem.clear_placement(slot, found)
	if mod_id == "":
		return "no_module"
	for slot in ["body", "leg", "arm_left", "arm_right"]:
		if FrameModuleSystem.find_fitted(mod_id, slot) >= 0:
			return "present"
	var category := str(FrameModuleSystem.get_module(mod_id).get("category", ""))
	for slot in ["body", "leg", "arm_left", "arm_right"]:
		if not FrameModuleSystem.is_slot_compatible(category, slot):
			continue
		var arr: Array = GlobalData.weapons.frame_modules.get(slot, [])
		for i in range(arr.size()):
			if str(arr[i]) == "":
				FrameModuleSystem.install_module(slot, i, mod_id)
				return "fitted"
	return "no_free_socket"


static func _frame_entry_of_family(slot: String, family: String) -> Dictionary:
	var entries: Array = GlobalData.frame_catalog.get(slot, [])
	for type_name in FRAME_TYPE_NAMES[family]:
		for e in entries:
			if str((e as Dictionary).get("type", "")) == type_name:
				return (e as Dictionary).duplicate(true)
	return {}


## Armour slots of the mech (weapons are separate). Each armour family names its parts with a prefix.
# The head is part of the body (ADR 0001) and the legs are one leg slot, so four pieces.
const ARMOUR_SLOTS := ["body", "arm_left", "arm_right", "leg"]
const ARMOUR_FAMILY_PREFIX := {"line": "line_", "vanguard": "vanguard_", "hero3": "hero3_", "tankhead": "tankhead_"}


## Fills the armour slots of the open design with the factory armour of an unlocked model.
## Each piece is a stock instance flagged design_stock until the template is saved and paid.
static func apply_armour_preset(model_id: String) -> Dictionary:
	if not _open:
		return {"ok": false, "reason": "not_open"}
	if not CampaignResearch.MODELS.has(model_id) or not CampaignResearch.is_unlocked(model_id):
		return {"ok": false, "reason": "model_locked"}
	var family := str(CampaignResearch.MODEL_PARTS.get(model_id, {}).get("armour", ""))
	if not ARMOUR_FAMILY_PREFIX.has(family):
		return {"ok": false, "reason": "no_armour_family"}
	var prefix: String = ARMOUR_FAMILY_PREFIX[family]
	var ids := {}
	var missing: Array = []
	for slot in ARMOUR_SLOTS:
		var found := ""
		for entry in GlobalData.armor_catalog.get(slot, []):
			var pid := str((entry as Dictionary).get("id", ""))
			if pid.begins_with(prefix):
				found = pid
				break
		if found == "":
			missing.append(slot)
		else:
			ids[slot] = found
	if not missing.is_empty():
		return {"ok": false, "reason": "no_catalog_armour", "missing": missing}
	for slot in ids:
		var old: Variant = GlobalData.weapons.equipped_parts.get(slot, null)
		if old is Dictionary and old.has("uid"):
			var old_inst := ArmorSystem.get_armor_instance(str(old["uid"]))
			if not old_inst.is_empty():
				old_inst["equipped"] = false
		var inst := ArmorSystem.make_armor_instance_from_catalog(str(ids[slot]))
		inst["design_stock"] = true
		inst["equipped"] = true
		GlobalData.weapons.equipped_parts[slot] = inst
	return {"ok": true, "reason": "", "slots": ids.keys()}


## Frame set and armour set together (a full set of an unlocked model).
static func apply_full_preset(model_id: String) -> Dictionary:
	var f := apply_frame_preset(model_id)
	if not bool(f.get("ok", false)):
		return f
	var r := apply_armour_preset(model_id)
	r["factory"] = str(f.get("factory", ""))
	return r


## Stock armour instances that a snapshot's parts refer to.
static func _stock_in_snapshot(snapshot: Dictionary) -> Array:
	var out: Array = []
	var parts: Variant = snapshot.get("parts", {})
	if not (parts is Dictionary):
		return out
	for slot in parts:
		var p: Variant = (parts as Dictionary)[slot]
		if p is Dictionary and (p as Dictionary).has("uid"):
			var inst := ArmorSystem.get_armor_instance(str((p as Dictionary)["uid"]))
			if not inst.is_empty() and bool(inst.get("design_stock", false)):
				out.append(inst)
	return out


## Removes every unpaid stock piece from the inventory (closing a design without saving).
static func _drop_all_stock() -> int:
	var removed := 0
	var inv: Array = GlobalData.weapons.armor_inventory
	for i in range(inv.size() - 1, -1, -1):
		if bool((inv[i] as Dictionary).get("design_stock", false)):
			inv.remove_at(i)
			removed += 1
	return removed


## Removes stock armour that no part refers to any more (previews not saved).
static func _drop_unused_stock() -> int:
	var live_uids := {}
	for slot in GlobalData.weapons.equipped_parts:
		var p: Variant = GlobalData.weapons.equipped_parts[slot]
		if p is Dictionary and (p as Dictionary).has("uid"):
			live_uids[str((p as Dictionary)["uid"])] = true
	var removed := 0
	var inv: Array = GlobalData.weapons.armor_inventory
	for i in range(inv.size() - 1, -1, -1):
		var inst: Dictionary = inv[i]
		if bool(inst.get("design_stock", false)) and not live_uids.has(str(inst.get("uid", ""))):
			inv.remove_at(i)
			removed += 1
	return removed


## Saves the live design as a template. The stock pieces in it are paid now (credits per piece);
## unused stock is dropped; a refused save keeps everything as it was.
static func save_live_as_template(template_name: String) -> Dictionary:
	var snapshot := capture_live()
	var missing := missing_slots(snapshot)
	if not missing.is_empty():
		return {"ok": false, "reason": "missing_slots", "missing": missing}
	var stock := _stock_in_snapshot(snapshot)
	var cost := stock.size() * maxi(CampaignC5Balance.load_default().factory_armour_cost_per_piece, 0)
	if cost > 0 and not GlobalData.currency.try_spend_credits(cost):
		return {"ok": false, "reason": "insufficient_credits", "cost": cost}
	var made := save_template(template_name, snapshot)
	if not bool(made.get("ok", false)):
		if cost > 0:
			GlobalData.currency.gain_credits(cost)
		return made
	for inst in stock:
		inst["design_stock"] = false
	_drop_unused_stock()
	made["paid"] = cost
	return made
