extends Node
## MODEL CHOICE VERIFY (ADR 0006: a squad picks its model at a base).
## A. A squad uses the research default until it chooses a model.
## B. A change works only at a held base, only to an unlocked model.
## C. A change costs credits per pilot; a short purse changes nothing.
## D. Choosing the model a squad already uses costs nothing.
## E. The chosen model survives a save round trip.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MODEL_CHOICE OK: " + name)
	else:
		_fails += 1
		printerr("MODEL_CHOICE FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var per := int(CampaignC5Balance.load_default().model_switch_cost_per_pilot)
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignResearch.reset()
	GlobalData.currency.credits = 2000
	GlobalData.currency.data_cores = 50
	CampaignPilotPool.reset()
	CampaignPilotPool.hire(3)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	var fid := str(CampaignHiring.form_squad(base_id, ids).get("force_id", ""))

	_check(CampaignSquadPhase.model_of(fid) == "standard", "A: a new squad uses the research default (Standard)")

	CampaignPlayerForce.set_node(fid, "blk_05")
	CampaignResearch.research("bastion_1")
	_check(str(CampaignSquadPhase.set_model(fid, "bastion_1").get("reason")) == "not_at_base", "B: a squad away from a base cannot change model")
	CampaignPlayerForce.set_node(fid, "blk_01")
	_check(str(CampaignSquadPhase.set_model(fid, "raptor_2").get("reason")) == "model_locked", "B: a model not unlocked cannot be chosen")
	_check(str(CampaignSquadPhase.set_model(fid, "nonsense").get("reason")) == "unknown_model", "B: an unknown model is refused")

	# The default is now BASTION (highest tier unlocked), so the squad changes to Standard.
	var before := GlobalData.currency.credits
	var r := CampaignSquadPhase.set_model(fid, "standard")
	_check(bool(r.get("ok", false)) and CampaignSquadPhase.model_of(fid) == "standard", "B: at the base, an unlocked model is chosen")
	_check(int(r.get("cost", -1)) == 3 * per and GlobalData.currency.credits == before - 3 * per, "C: the change costs %d credits per pilot (3 pilots)" % per)

	GlobalData.currency.credits = 0
	var short := CampaignSquadPhase.set_model(fid, "bastion_1")
	_check(str(short.get("reason")) == "insufficient_credits" and CampaignSquadPhase.model_of(fid) == "standard", "C: a short purse changes nothing")
	GlobalData.currency.credits = 2000

	var same := CampaignSquadPhase.set_model(fid, "standard")
	_check(bool(same.get("ok", false)) and int(same.get("cost", -1)) == 0, "D: choosing the model the squad already uses costs nothing")

	var data := CampaignSquadPhase.serialize()
	CampaignSquadPhase.reset()
	CampaignSquadPhase.deserialize(data)
	_check(CampaignSquadPhase.model_of(fid) == "standard", "E: the chosen model survives a save round trip")

	print("CAMPAIGN_MODEL_CHOICE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
