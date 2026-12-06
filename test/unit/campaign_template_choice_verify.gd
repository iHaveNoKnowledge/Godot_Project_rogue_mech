extends Node
## TEMPLATE CHOICE VERIFY (ADR 0006: a squad uses a saved template at a base).
## A. A template can be chosen at a held base; its HP becomes every mech's HP.
## B. Away from a base, an unknown template, or a short purse, nothing changes.
## C. The last choice applies: a model choice replaces the template, and a template replaces the model.
## D. A deleted template falls back to the squad's model HP.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")
const CampaignPlayerForcePanel = preload("res://scripts/ui/campaign_player_force_panel.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("TEMPLATE_CHOICE OK: " + name)
	else:
		_fails += 1
		printerr("TEMPLATE_CHOICE FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var per := int(CampaignC5Balance.load_default().model_switch_cost_per_pilot)
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignResearch.reset()
	CampaignTemplates.reset()
	GlobalData.currency.credits = 5000
	GlobalData.currency.data_cores = 50
	CampaignPilotPool.reset()
	CampaignPilotPool.hire(3)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	var fid := str(CampaignHiring.form_squad(base_id, ids).get("force_id", ""))
	CampaignResearch.research("bastion_1")
	CampaignSquadPhase.set_model(fid, "standard")
	var tpl := str(CampaignTemplates.create("Test Heavy", {"frames": {"body": {"id": "frame_body_04"}}, "parts": {}}).get("template_id", ""))
	var tpl_hp := int(CampaignTemplates.get_template(tpl).get("hp", -1))
	_check(tpl_hp == 110, "setup: the template's HP is its frame body (110)")

	CampaignPlayerForce.set_node(fid, "blk_05")
	_check(str(CampaignSquadPhase.set_template(fid, tpl).get("reason")) == "not_at_base", "B: away from a base a template cannot be chosen")
	CampaignPlayerForce.set_node(fid, "blk_01")
	_check(str(CampaignSquadPhase.set_template(fid, "template_nope").get("reason")) == "unknown_template", "B: an unknown template is refused")
	GlobalData.currency.credits = 0
	_check(str(CampaignSquadPhase.set_template(fid, tpl).get("reason")) == "insufficient_credits" and CampaignSquadPhase.template_of(fid) == "", "B: a short purse changes nothing")
	GlobalData.currency.credits = 5000

	var before := GlobalData.currency.credits
	var r := CampaignSquadPhase.set_template(fid, tpl)
	_check(bool(r.get("ok", false)) and CampaignSquadPhase.template_of(fid) == tpl, "A: at the base, the template is chosen")
	_check(int(r.get("cost", -1)) == 3 * per and GlobalData.currency.credits == before - 3 * per, "A: the change costs %d credits per pilot (3 pilots)" % per)
	_check(CampaignSquadPhase.mech_hp_of(fid) == tpl_hp, "A: the squad's mechs have the template's HP")
	var crew_ok := true
	for c in CampaignSquadPhase.crew(fid):
		if int((c as Dictionary).get("mech_hp", 0)) != tpl_hp:
			crew_ok = false
	_check(crew_ok, "A: every mech in the squad is refitted to the template's HP")

	CampaignSquadPhase.set_model(fid, "standard")
	_check(CampaignSquadPhase.template_of(fid) == "" and CampaignSquadPhase.mech_hp_of(fid) == 300, "C: a model choice replaces the template (Standard, 300 HP)")
	CampaignSquadPhase.set_template(fid, tpl)
	_check(CampaignSquadPhase.template_of(fid) == tpl and CampaignSquadPhase.mech_hp_of(fid) == tpl_hp, "C: a template choice replaces the model (the template HP applies)")

	# The MODEL button never shows a model the squad is not fielding while a template is used.
	CampaignSquadPhase.set_template(fid, tpl)
	_check(CampaignPlayerForcePanel.model_label_for(fid).begins_with("MODEL: NONE, TEMPLATE IN USE"), "E: with a template in use the MODEL button reads NONE, TEMPLATE IN USE")
	CampaignSquadPhase.set_model(fid, "standard")
	_check(CampaignPlayerForcePanel.model_label_for(fid).begins_with("MODEL: Standard"), "E: with a model in use the MODEL button names the model")
	CampaignSquadPhase.set_template(fid, tpl)

	CampaignTemplates.remove(tpl)
	_check(CampaignSquadPhase.mech_hp_of(fid) == CampaignResearch.mech_hp(CampaignResearch.default_model()), "D: with the template deleted, the squad falls back to the research default model (BASTION I, 566)")

	print("CAMPAIGN_TEMPLATE_CHOICE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
