class_name CampaignFieldMechRule
extends RefCounted

## ---------------------------------------------------------------------------
## CHANGING A FIELDED MECH NEEDS A BASE (ADR 0006, owner decision 2026-12-06).
##
## During a campaign, the player may change the mech they fight with (install or
## remove parts, upgrade the frame) only while standing at a block where they hold
## a base. Designing a template is not covered: it changes no mech in the field.
## Outside a campaign there is no restriction.
## ---------------------------------------------------------------------------

const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerMovement = preload("res://scripts/systems/campaign_player_movement.gd")

const MESSAGE := "Change the mech at a held base only."


## {ok, reason}. ok is true outside a campaign, or when the player stands at a held base.
static func check() -> Dictionary:
	if GlobalData == null or str(GlobalData.current_campaign_scenario_id) == "":
		return {"ok": true, "reason": ""}
	var node := CampaignPlayerMovement.get_current_node_id()
	for base in CampaignHiring.held_bases():
		if str((base as Dictionary).get("node_id", "")) == node and node != "":
			return {"ok": true, "reason": ""}
	return {"ok": false, "reason": MESSAGE}
