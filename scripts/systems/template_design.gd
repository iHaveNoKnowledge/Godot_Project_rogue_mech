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
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")

static var _open: bool = false

## Keys of a snapshot that make up a design.
const DESIGN_KEYS := ["chassis_id", "frames", "parts", "damage", "equipped_backpack", "frame_modules", "attachments", "weapon_loadout", "scrap_patches"]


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
	return {"ok": true, "reason": ""}


## Captures the live working set as a design snapshot (the design keys only).
static func capture_live() -> Dictionary:
	var full: Dictionary = HangarManager._capture_snapshot("design", "Design", "", 0)
	var out := {}
	for key in DESIGN_KEYS:
		out[key] = full.get(key, null)
	return out


## Closes the workspace: keeps the draft and loads the fielded mech back.
static func close_design() -> Dictionary:
	if not _open:
		return {"ok": true, "reason": "not_open"}
	CampaignTemplates.set_draft(capture_live())
	var active := str(HangarManager.get_active_mech().get("id", ""))
	if active != "" and not HangarManager.load_mech_state(active):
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
static func save_live_as_template(template_name: String) -> Dictionary:
	return save_template(template_name, capture_live())


## Catalog frame type names that count as each frame family, in order of preference per slot.
## The medium family's leg is called High-Mobility in the catalog.
const FRAME_TYPE_NAMES := {
	"standard": ["Standard Frame"],
	"medium": ["Medium Frame", "High-Mobility"],
	"heavy": ["Heavy Frame"],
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
	return {"ok": true, "reason": "", "slots": picked.keys()}


static func _frame_entry_of_family(slot: String, family: String) -> Dictionary:
	var entries: Array = GlobalData.frame_catalog.get(slot, [])
	for type_name in FRAME_TYPE_NAMES[family]:
		for e in entries:
			if str((e as Dictionary).get("type", "")) == type_name:
				return (e as Dictionary).duplicate(true)
	return {}
