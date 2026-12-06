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

	TemplateDesign._open = false
	print("TEMPLATE_ARMOUR_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func ArmorSystem_make_stray() -> Dictionary:
	var inst := ArmorSystem.make_armor_instance_from_catalog("line_body")
	inst["design_stock"] = true
	inst["equipped"] = false
	return inst
