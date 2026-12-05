extends Node
## TEMPLATE DESIGN VERIFY (ADR 0006 hangar design workspace, logic only).
## A. A design must fill every required frame slot before it is saved as a template.
## B. A complete design is saved; the template keeps the design keys and its HP.
## C. A draft survives a save round trip, so the design can be picked up again.

const TemplateDesign = preload("res://scripts/systems/template_design.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("TEMPLATE_DESIGN OK: " + name)
	else:
		_fails += 1
		printerr("TEMPLATE_DESIGN FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	CampaignTemplates.reset()
	# Real catalog frame ids of the Heavy frame: body 110, arms 48 + 48, leg 60 = 266.
	var frames := {"body": {"id": "frame_body_04"}, "arm_left": {"id": "frame_arm_left_04"}, "arm_right": {"id": "frame_arm_right_04"}, "leg": {"id": "frame_leg_left_04"}}
	var partial := {"frames": {"body": {"id": "frame_body_04"}}, "parts": {}}
	_check(TemplateDesign.missing_slots(partial).size() == TemplateDesign.required_slots().size() - 1, "A: a partial design reports the missing frame slots")
	var refused := TemplateDesign.save_template("Half", partial)
	_check(str(refused.get("reason")) == "missing_slots" and CampaignTemplates.list().is_empty(), "A: a partial design is refused and nothing is saved")

	var complete := {"chassis_id": "standard", "frames": frames, "parts": {}, "damage": {}, "equipped_backpack": {}, "frame_modules": {}, "attachments": [], "weapon_loadout": {}, "scrap_patches": {}}
	var ok := TemplateDesign.save_template("Full Frame", complete)
	_check(bool(ok.get("ok", false)) and CampaignTemplates.list().size() == 1, "B: a complete design is saved as a template")
	_check(int(CampaignTemplates.list()[0].get("hp", 0)) == 266, "B: the template's HP is the sum of its catalog frames (266)")

	CampaignTemplates.set_draft({"frames": {"body": {"id": "frame_body_04"}}})
	var data := CampaignTemplates.serialize()
	CampaignTemplates.reset()
	CampaignTemplates.deserialize(data)
	_check(CampaignTemplates.get_draft().get("frames", {}).has("body"), "C: the draft survives a save round trip")
	CampaignTemplates.reset()

	print("TEMPLATE_DESIGN_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
