extends Node
## CAMPAIGN SOURCE PICKER VERIFY (ADR 0006: the squad's one source list, in the panel).
## A. The source button opens a list: unlocked models, then saved templates; the current source is checked.
## B. Picking a template in the list changes the squad to that template, at a held base.
## C. Picking a model in the list changes the squad back to the model.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")
const CampaignPlayerForcePanel = preload("res://scripts/ui/campaign_player_force_panel.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SOURCE_PICKER OK: " + name)
	else:
		_fails += 1
		printerr("SOURCE_PICKER FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignResearch.reset()
	CampaignTemplates.reset()
	GlobalData.currency.credits = 9000
	GlobalData.currency.data_cores = 50
	CampaignPilotPool.reset()
	CampaignPilotPool.hire(3)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	var fid := str(CampaignHiring.form_squad(base_id, ids).get("force_id", ""))
	var tpl := str(CampaignTemplates.create("Picker Ghost", {"frames": {"body": {"type": "Thanatos Frame"}}, "parts": {}}).get("template_id", ""))

	var panel := CampaignPlayerForcePanel.new()
	panel.name = "SourcePickerPanel"
	add_child(panel)
	await get_tree().process_frame
	panel.select_detachment(fid)
	panel.refresh()
	await get_tree().process_frame

	panel._on_source_pressed()
	var menu: PopupMenu = panel._source_menu
	var labels: Array = []
	for i in menu.item_count:
		labels.append(menu.get_item_text(i))
	_check(labels.any(func(t): return str(t).begins_with("MODEL: Standard")), "A: the list offers the unlocked Standard model")
	_check(labels.any(func(t): return str(t).find("Picker Ghost") >= 0 and str(t).find("THANATOS line") >= 0), "A: the list offers the saved template with its line")
	_check(not labels.any(func(t): return str(t).begins_with("MODEL: THANATOS")), "A: a locked model is not offered")
	var tpl_index := -1
	for i in _source_count(panel):
		if str(panel._source_options[i]["id"]) == tpl:
			tpl_index = i
	_check(tpl_index >= 0, "A: the template has a slot in the list")

	panel._on_source_selected(tpl_index)
	_check(CampaignSquadPhase.template_of(fid) == tpl, "B: picking the template in the list chooses it")
	_check(panel._model_button.text.begins_with("MODEL: NONE"), "B: the button shows NONE while the template is used")

	var std_index := -1
	for i in _source_count(panel):
		if str(panel._source_options[i]["id"]) == "standard" and str(panel._source_options[i]["kind"]) == "model":
			std_index = i
	panel._on_source_selected(std_index)
	_check(CampaignSquadPhase.template_of(fid) == "" and CampaignSquadPhase.model_of(fid) == "standard", "C: picking Standard in the list returns the squad to the model")

	panel.queue_free()
	print("CAMPAIGN_SOURCE_PICKER_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _source_count(panel) -> int:
	return panel._source_options.size()
