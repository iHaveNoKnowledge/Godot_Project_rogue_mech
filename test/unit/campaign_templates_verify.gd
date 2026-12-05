extends Node
## TEMPLATES DATA VERIFY (ADR 0006 data layer).
## A. A template's HP is the sum of its installed frames and armour from the catalog.
## B. A template needs a name and a design; a bad one is refused and saved nothing.
## C. Templates are stored for the player, listed, fetched and removed.
## D. Templates survive a save round trip.

const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("TEMPLATES OK: " + name)
	else:
		_fails += 1
		printerr("TEMPLATES FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	CampaignTemplates.reset()
	var design := {
		"frames": {
			"body": {"id": "frame_body_04"}, "arm_left": {"id": "frame_arm_left_04"}, "arm_right": {"id": "frame_arm_right_04"},
			"leg": {"id": "frame_leg_left_04"},
		},
		"parts": {
			"body": {"uid": "u1", "db_id": "vanguard_body"},
			"arm_left": {"uid": "u2", "db_id": "vanguard_arm_left"},
		},
	}
	var frame_hp := 110 + 48 + 48 + 60
	var armour_hp := 130 + 50
	var made := CampaignTemplates.create("Shield Heavy", design)
	_check(bool(made.get("ok", false)) and int(made.get("hp", 0)) == frame_hp + armour_hp, "A: HP is the installed frames (%d) plus armour (%d) = %d" % [frame_hp, armour_hp, frame_hp + armour_hp])
	_check(CampaignTemplates.create("   ", design).get("reason") == "invalid_name", "B: a blank name is refused")
	_check(CampaignTemplates.create("No frames", {"frames": {}}).get("reason") == "empty_design", "B: a design with no frames is refused")
	_check(CampaignTemplates.list().size() == 1, "B: refused templates save nothing")

	var second := CampaignTemplates.create("Light", {"frames": {"body": {"id": "frame_body_01"}}})
	_check(CampaignTemplates.list().size() == 2 and int(second.get("hp", 0)) == 40, "C: a second template is listed (frame_body_01 = 40 HP)")
	_check(str(CampaignTemplates.get_template(str(made["template_id"])).get("name", "")) == "Shield Heavy", "C: a template can be fetched by id")
	_check(CampaignTemplates.remove(str(second["template_id"])) and CampaignTemplates.list().size() == 1, "C: a template can be removed")

	var data := CampaignTemplates.serialize()
	CampaignTemplates.reset()
	CampaignTemplates.deserialize(data)
	_check(CampaignTemplates.list().size() == 1 and int(CampaignTemplates.list()[0].get("hp", 0)) == frame_hp + armour_hp, "D: templates survive a save round trip with their HP")
	CampaignTemplates.reset()

	print("CAMPAIGN_TEMPLATES_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
