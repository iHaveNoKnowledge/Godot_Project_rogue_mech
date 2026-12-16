extends Node
## RESEARCH PANEL VERIFY (ADR 0006 screen).
## A. The map shows one research button per line (the first step of each).
## B. Pressing a button with enough data cores unlocks that step and spends the cost.
## C. Pressing with too few data cores unlocks nothing and says why.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignNodeMapScene = preload("res://scenes/ui/campaign_node_map.tscn")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("RESEARCH_PANEL OK: " + name)
	else:
		_fails += 1
		printerr("RESEARCH_PANEL FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignResearch.reset()
	GlobalData.currency.data_cores = 10
	var map = CampaignNodeMapScene.instantiate()
	add_child(map)
	map.size = Vector2(1900, 1000)
	await get_tree().process_frame
	await get_tree().process_frame

	var texts: Array = []
	for c in map._research_buttons.get_children():
		texts.append((c as Button).text)
	_check(texts.filter(func(t): return str(t).begins_with("RESEARCH ")).size() == 3, "A: the research section has one line button per line (BASTION, RAPTOR, THANATOS)")
	_check(texts.any(func(t): return str(t).begins_with("RESEARCH BASTION")) and texts.any(func(t): return str(t).begins_with("RESEARCH RAPTOR")) and texts.any(func(t): return str(t).begins_with("RESEARCH THANATOS")), "A: the buttons are the first steps of BASTION and RAPTOR")

	map._on_research_pressed("bastion_1")
	_check(CampaignResearch.is_unlocked("bastion_1") and GlobalData.currency.data_cores == 9, "B: pressing BASTION unlocks it and spends 1 data core")

	GlobalData.currency.data_cores = 0
	map._on_research_pressed("raptor_1")
	_check(not CampaignResearch.is_unlocked("raptor_1"), "C: a short purse unlocks nothing")
	_check(str(map._feedback_label.text).contains("insufficient_data_cores"), "C: the feedback says the data cores are short")

	# B: a genuine module's blueprint is bought in the panel, then the genuine module can be fabricated.
	CampaignResearch.reset()
	GlobalData.currency.data_cores = 10
	map._refresh_research_panel()
	var blueprint_texts: Array = []
	for c in map._research_buttons.get_children():
		blueprint_texts.append((c as Button).text)
	_check(blueprint_texts.any(func(t): return str(t).begins_with("BLUEPRINT ")), "B: the panel offers a blueprint for each genuine module")
	map._on_blueprint_pressed("stride_servo_l", false)
	_check(CampaignResearch.has_blueprint("stride_servo_l") and GlobalData.currency.data_cores == 9, "B: buying the blueprint spends a data core and owns it")
	map._refresh_research_panel()
	var fab_texts: Array = []
	for c in map._research_buttons.get_children():
		fab_texts.append((c as Button).text)
	_check(fab_texts.any(func(t): return str(t).begins_with("FABRICATE ")), "B: with the blueprint the panel offers FABRICATE")
	GlobalData.currency.credits = 1000
	map._on_blueprint_pressed("stride_servo_l", true)
	_check(FrameModuleSystem.owned_count("stride_servo_l") == 1, "B: fabricating puts the genuine module in the inventory")

	map.queue_free()
	print("CAMPAIGN_RESEARCH_PANEL_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
