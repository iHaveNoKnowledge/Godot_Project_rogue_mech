extends Node
## PILOT ROUND VERIFY (ADR 0005 step 4).
## A. The pure round: shots hit the mech first; a defender at 0 HP is removed; same
##    seed, same result.
## B. A round with the pilots in a war damages defenders and/or pilots and settles the
##    war's counts; the squad's units match its crew afterwards.
## C. Repeated rounds end the war (victory, defeat or mutual) and the squad is freed.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignPilotCombat = preload("res://scripts/systems/campaign_pilot_combat.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("ROUND OK: " + name)
	else:
		_fails += 1
		printerr("ROUND FAIL: " + name)


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame

	# A: the pure round.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var one := CampaignPilotCombat.run_round([{"id": "p1", "mech": 100, "hp": 100}], [40], 1, 40, rng)
	_check(int((one["defenders"] as Array).size()) == 0 and int(one["defender_deaths"]) == 1, "A: one shot of 40 kills a 40-HP defender and it is removed")
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 99
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 99
	var a1 := CampaignPilotCombat.run_round([{"id": "p1", "mech": 100, "hp": 100}, {"id": "p2", "mech": 100, "hp": 100}], [200, 200], 3, 40, rng_a)
	var a2 := CampaignPilotCombat.run_round([{"id": "p1", "mech": 100, "hp": 100}, {"id": "p2", "mech": 100, "hp": 100}], [200, 200], 3, 40, rng_b)
	_check(str(a1) == str(a2), "A: the same seed gives the same round")

	# B/C: a real war with a squad of pilots.
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	GlobalData.currency.credits = 2000
	CampaignPilotPool.reset()
	CampaignPilotPool.hire(5)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	var fid := str(CampaignHiring.form_squad(base_id, ids).get("force_id", ""))
	CampaignTerritory.set_controlled("terr_blk_05", "zeon")
	var wid := str(CampaignTurfWarManager.start_war("terr_blk_05", 4, 1).get("war_id", ""))
	CampaignPlayerForce.set_node(fid, "blk_05")
	CampaignSquadPhase.set_parts(fid, 100, 100, 100)
	CampaignSquadPhase.set_threshold(fid, 0)
	CampaignSquadPhase.run(99)
	_check(CampaignTurfWarManager.squad_war(fid) == wid, "B: the squad of five pilots joins the war")
	var r := CampaignSquadPhase.resolve_war_round(wid)
	_check(bool(r.get("ok", false)), "B: a round runs")
	var still_here := CampaignPlayerForce.has_detachment(fid) and int(CampaignPlayerForce.get_detachment(fid).get("unit_count", 0)) > 0
	_check(not still_here or CampaignSquadPhase.crew(fid).size() == int(CampaignPlayerForce.get_detachment(fid).get("unit_count", 0)), "B: the squad's units match its living pilots")
	var rounds := 0
	var outcome := str(r.get("outcome", "ongoing"))
	while outcome == "ongoing" and rounds < 30:
		r = CampaignSquadPhase.resolve_war_round(wid)
		outcome = str(r.get("outcome", "ongoing"))
		rounds += 1
	_check(outcome != "ongoing", "C: repeated rounds end the war (%s after %d more)" % [outcome, rounds])
	_check(CampaignTurfWarManager.squad_war(fid) == "", "C: the squad is freed when the war ends")
	_check(CampaignTurfWarManager.get_war(wid).get("state", "") != CampaignTurfWarManager.STATE_ACTIVE, "C: the war is no longer active")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_PILOT_ROUND_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
