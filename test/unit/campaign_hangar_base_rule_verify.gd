extends Node
## HANGAR BASE RULE VERIFY (ADR 0006 / owner 2026-12-06).
## A. Outside a campaign the rule allows changes.
## B. In a campaign, away from a held base, changes are refused with the message.
## C. In a campaign at a held base, changes are allowed.
## D. The hangar's equip, remove and upgrade entry points all check the rule (source guard).

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignFieldMechRule = preload("res://scripts/systems/campaign_field_mech_rule.gd")
const CampaignPlayerMovement = preload("res://scripts/systems/campaign_player_movement.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("HANGAR_RULE OK: " + name)
	else:
		_fails += 1
		printerr("HANGAR_RULE FAIL: " + name)


func _code_of(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _ready() -> void:
	await get_tree().process_frame
	GlobalData.current_campaign_scenario_id = ""
	_check(bool(CampaignFieldMechRule.check().get("ok", false)), "A: outside a campaign the hangar allows changes")

	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignPlayerMovement.set_current_node_id("blk_05")
	var away := CampaignFieldMechRule.check()
	_check(not bool(away.get("ok", true)) and str(away.get("reason")) == CampaignFieldMechRule.MESSAGE, "B: away from a held base the change is refused with the message")

	CampaignPlayerMovement.set_current_node_id("blk_01")
	_check(bool(CampaignFieldMechRule.check().get("ok", false)), "C: at the held home base (blk_01) the change is allowed")

	var src := _code_of("res://scripts/ui/hangar/hangar_equip_panel.gd")
	var guards := src.count("CampaignFieldMechRule.check()")
	_check(guards >= 3, "D: the hangar's equip, remove and upgrade entry points call the rule (%d guards)" % guards)

	GlobalData.current_campaign_scenario_id = ""
	print("HANGAR_BASE_RULE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
