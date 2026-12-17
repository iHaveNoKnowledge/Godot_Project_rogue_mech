extends Node
## TEMPLATE ARMOUR VERIFY (ADR 0006 factory armour, charged at save).
## A. An armour preset is refused when no design is open, or for a locked model.
## B. An unlocked model fills the armour slots with stock pieces (not yet paid).
## C. Saving with too few credits is refused and changes nothing.
## D. Saving pays per stock piece, marks them owned and creates the template.
## E. Stock that no part uses is dropped when the template is saved.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")
const TemplateDesign = preload("res://scripts/systems/template_design.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")
const ArmorSystem = preload("res://scripts/systems/armor_system.gd")
const HangarManager = preload("res://scripts/systems/hangar_manager.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("TEMPLATE_ARMOUR OK: " + name)
	else:
		_fails += 1
		printerr("TEMPLATE_ARMOUR FAIL: " + name)


func _stock_count() -> int:
	var n := 0
	for inst in GlobalData.weapons.armor_inventory:
		if bool((inst as Dictionary).get("design_stock", false)):
			n += 1
	return n


func _fielded_uids() -> Dictionary:
	var out := {}
	var entry := HangarManager.get_active_mech()
	var parts: Dictionary = entry.get("parts", {})
	for slot in ARMOUR_SLOTS_CHECK:
		var p: Variant = parts.get(slot, null)
		if p is Dictionary and (p as Dictionary).has("uid"):
			out[slot] = str((p as Dictionary)["uid"])
	return out


func _live_uids() -> Dictionary:
	var out := {}
	for slot in ARMOUR_SLOTS_CHECK:
		var p: Variant = GlobalData.weapons.equipped_parts.get(slot, null)
		if p is Dictionary and (p as Dictionary).has("uid"):
			out[slot] = str((p as Dictionary)["uid"])
	return out


const ARMOUR_SLOTS_CHECK := ["body", "arm_left", "arm_right", "leg"]


func _ready() -> void:
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignResearch.reset()
	CampaignTemplates.reset()
	var price := int(CampaignC5Balance.load_default().factory_armour_cost_per_piece)
	GlobalData.currency.data_cores = 10
	_check(str(TemplateDesign.apply_armour_preset("standard").get("reason")) == "not_open", "A: an armour preset is refused when no design is open")
	TemplateDesign._open = true
	_check(str(TemplateDesign.apply_armour_preset("bastion_1").get("reason")) == "model_locked", "A: a locked model is refused")
	CampaignResearch.research("bastion_1")
	var r := TemplateDesign.apply_armour_preset("bastion_1")
	_check(bool(r.get("ok", false)) and _stock_count() == 4, "B: BASTION I fills four armour slots with four stock pieces")

	# Frames too, so the design is complete for a save.
	TemplateDesign.apply_frame_preset("bastion_1")
	GlobalData.currency.credits = 1
	var refused := TemplateDesign.save_live_as_template("Short")
	_check(str(refused.get("reason")) == "insufficient_credits" and _stock_count() == 4 and CampaignTemplates.list().is_empty(), "C: a save without credits is refused; the stock stays, nothing is saved")

	GlobalData.currency.credits = 1000
	var saved := TemplateDesign.save_live_as_template("Heavy Shield")
	_check(bool(saved.get("ok", false)) and CampaignTemplates.list().size() == 1, "D: with credits the template is saved")
	_check(GlobalData.currency.credits == 1000 - 4 * price and int(saved.get("paid", -1)) == 4 * price, "D: the save pays %d credits (4 pieces x %d)" % [4 * price, price])
	_check(_stock_count() == 0, "D: the pieces are owned after payment (no stock flags left)")
	# The template built from BASTION I's presets has the same HP as the BASTION I model.
	var from_model: Dictionary = CampaignTemplates.list()[0]
	_check(int(from_model.get("hp", 0)) == CampaignResearch.mech_hp("bastion_1") and int(from_model.get("hp", 0)) == 566, "D: a BASTION I template's HP equals the BASTION I model's mech HP (566)")

	# E: a stray stock piece nobody uses is dropped on save.
	var stray := ArmorSystem_make_stray()
	TemplateDesign.apply_frame_preset("bastion_1")
	TemplateDesign.apply_armour_preset("bastion_1")
	GlobalData.currency.credits = 1000
	var again := TemplateDesign.save_live_as_template("Second")
	var stray_left := false
	for inst in GlobalData.weapons.armor_inventory:
		if str((inst as Dictionary).get("uid", "")) == str(stray.get("uid", "")):
			stray_left = true
	_check(bool(again.get("ok", false)) and not stray_left, "E: a stray stock piece no part uses is dropped on save")

	# F: closing the design without saving leaves nothing behind (ADR 0006: a preview adds
	# nothing to the inventory and costs nothing).
	TemplateDesign._open = false
	var credits_before_close := GlobalData.currency.credits
	_check(bool(TemplateDesign.open_design().get("ok", false)), "F: the design opens")
	TemplateDesign.apply_frame_preset("bastion_1")
	TemplateDesign.apply_armour_preset("bastion_1")
	var stock_uids: Array = []
	for inst in GlobalData.weapons.armor_inventory:
		if bool((inst as Dictionary).get("design_stock", false)):
			stock_uids.append(str((inst as Dictionary).get("uid", "")))
	_check(stock_uids.size() == 4, "F: the preset makes four stock pieces (%d)" % stock_uids.size())
	var closed := TemplateDesign.close_design()
	_check(bool(closed.get("ok", false)) and _stock_count() == 0, "F: closing without saving leaves no stock in the inventory")
	var kept_in_draft := false
	var draft_parts: Dictionary = CampaignTemplates.get_draft().get("parts", {})
	for slot in draft_parts:
		var p: Variant = draft_parts[slot]
		if p is Dictionary and stock_uids.has(str((p as Dictionary).get("uid", ""))):
			kept_in_draft = true
	_check(not kept_in_draft, "F: the draft keeps no unpaid stock piece")
	var fielded_stock := false
	for slot in GlobalData.weapons.equipped_parts:
		var q: Variant = GlobalData.weapons.equipped_parts[slot]
		if q is Dictionary and bool((q as Dictionary).get("design_stock", false)):
			fielded_stock = true
	_check(not fielded_stock, "F: the fielded mech wears no stock piece after the close")
	_check(GlobalData.currency.credits == credits_before_close, "F: closing without saving costs nothing")

	# G: while a design is open, nothing writes the draft into the fielded mech's roster entry
	# (the menu sync, equip saves and roster switches all go through HangarManager).
	var fielded_before := _fielded_uids()
	_check(fielded_before.size() == 4, "G: the fielded mech has four armour pieces to protect (%d)" % fielded_before.size())
	_check(bool(TemplateDesign.open_design().get("ok", false)) and HangarManager.is_design_frozen(), "G: the design opens and freezes roster writes")
	TemplateDesign.apply_armour_preset("bastion_1")
	_check(not HangarManager.save_active() and not HangarManager.save_mech_state(GlobalData.hangar.active_hangar_mech_id), "G: roster saves are refused while the design is open")
	_check(_fielded_uids() == fielded_before, "G: the fielded mech's roster entry is unchanged by the design")
	_check(bool(TemplateDesign.close_design().get("ok", false)) and not HangarManager.is_design_frozen(), "G: closing releases the freeze")
	_check(_live_uids() == fielded_before, "G: closing puts the fielded mech's own pieces back on")

	TemplateDesign._open = false
	print("TEMPLATE_ARMOUR_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func ArmorSystem_make_stray() -> Dictionary:
	var inst := ArmorSystem.make_armor_instance_from_catalog("line_body")
	inst["design_stock"] = true
	inst["equipped"] = false
	return inst
