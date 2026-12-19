extends Node
## MODEL STATS VERIFY (ADR 0006: each model's mech HP from catalog parts).
## A. Each model has the HP computed from its frame and armour.
## B. Standard is the weakest; BASTION MKIII is the strongest of the lines.
## C. A change of model refits every mech in the squad to the new model's full HP.

const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MODEL_STATS OK: " + name)
	else:
		_fails += 1
		printerr("MODEL_STATS FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var expect := {"standard": 300, "bastion_1": 566, "bastion_2": 581, "bastion_3": 606, "raptor_1": 389, "raptor_2": 479, "raptor_3": 519}
	var all_ok := true
	for m in expect:
		if CampaignResearch.mech_hp(m) != expect[m]:
			all_ok = false
			printerr("  %s is %d, expected %d" % [m, CampaignResearch.mech_hp(m), expect[m]])
	_check(all_ok, "A: every model's mech HP matches the catalog sums")
	_check(CampaignResearch.mech_hp("standard") < CampaignResearch.mech_hp("raptor_1") and CampaignResearch.mech_hp("raptor_1") < CampaignResearch.mech_hp("bastion_1"), "B: Standard < RAPTOR I < BASTION I")
	_check(CampaignResearch.mech_hp("bastion_3") == max(CampaignResearch.mech_hp("bastion_3"), CampaignResearch.mech_hp("bastion_2")), "B: BASTION MKIII is the strongest of BASTION")

	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignResearch.reset()
	GlobalData.currency.credits = 2000
	GlobalData.currency.data_cores = 50
	CampaignResearch.research("bastion_1")
	CampaignPilotPool.reset()
	CampaignPilotPool.hire(2)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	var fid := str(CampaignHiring.form_squad(str(CampaignBase.get_base_at_node("blk_01").get("id", "")), ids).get("force_id", ""))
	var crew := CampaignSquadPhase.crew(fid)
	_check(int((crew[0] as Dictionary).get("mech_hp", 0)) == 566, "C: a new squad uses the default model (BASTION I, 566, since BASTION is researched)")
	CampaignSquadPhase.damage_pilot(fid, str((crew[0] as Dictionary).get("id", "")), 200)
	var r := CampaignSquadPhase.set_model(fid, "standard")
	_check(bool(r.get("ok", false)), "C: the squad changes to Standard at a base")
	var refit := true
	for c in CampaignSquadPhase.crew(fid):
		if int((c as Dictionary).get("mech_hp", 0)) != 300:
			refit = false
	_check(refit, "C: every mech in the squad is refitted to the new model's full HP (300)")

	print("CAMPAIGN_MODEL_STATS_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
