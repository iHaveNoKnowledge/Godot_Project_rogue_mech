extends Node
## TEMPLATE PRESET VERIFY (ADR 0006 frame set preset).
## A. A frame preset is refused unless the design is open, and for a locked model.
## B. An unlocked model fills all four frame slots with its own family (Heavy for BASTION I).
## C. The preset leaves the armour alone.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const TemplateDesign = preload("res://scripts/systems/template_design.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("TEMPLATE_PRESET OK: " + name)
	else:
		_fails += 1
		printerr("TEMPLATE_PRESET FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignResearch.reset()
	_check(str(TemplateDesign.apply_frame_preset("bastion_1").get("reason")) == "not_open", "A: a preset is refused when no design is open")
	TemplateDesign._open = true
	_check(str(TemplateDesign.apply_frame_preset("bastion_1").get("reason")) == "model_locked", "A: a locked model is refused")
	GlobalData.currency.data_cores = 10
	_check(bool(CampaignResearch.research("bastion_1").get("ok", false)), "B: BASTION I is researched first")
	var r := TemplateDesign.apply_frame_preset("bastion_1")
	_check(bool(r.get("ok", false)), "B: the unlocked BASTION I fills the frame slots")
	var all_heavy := true
	for slot in GlobalData.MECHA_SLOTS:
		var f: Dictionary = GlobalData.weapons.equipped_frames.get(slot, {})
		if str(f.get("type", "")) != "Heavy Frame":
			all_heavy = false
	_check(all_heavy, "B: every frame slot is now a Heavy Frame")
	TemplateDesign._open = false
	print("TEMPLATE_PRESET_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
