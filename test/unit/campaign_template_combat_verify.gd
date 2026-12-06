extends Node
## TEMPLATE COMBAT VERIFY (ADR 0005 step 4 with ADR 0006 templates).
## A. A squad that uses a template fights with the template's HP: every mech starts a
##    war at the template's HP, not the model's.
## B. In a real war the template mechs take damage (the round's shots reach them), and no
##    mech is ever above the template's HP afterwards, round after round.
## C. The template stays on the squad for the whole war and the war still ends.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("TEMPLATE_COMBAT OK: " + name)
	else:
		_fails += 1
		printerr("TEMPLATE_COMBAT FAIL: " + name)


func _mech_hps(fid: String) -> Array:
	var out: Array = []
	for c in CampaignSquadPhase.crew(fid):
		out.append(int((c as Dictionary).get("mech_hp", -1)))
	return out


func _max_of(values: Array) -> int:
	var m := -1
	for v in values:
		m = maxi(m, int(v))
	return m


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame

	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignResearch.reset()
	CampaignTemplates.reset()
	GlobalData.currency.credits = 5000
	CampaignPilotPool.reset()
	CampaignPilotPool.hire(5)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	var fid := str(CampaignHiring.form_squad(base_id, ids).get("force_id", ""))
	CampaignSquadPhase.set_model(fid, "standard")

	# A template with a body and one arm: its HP is well below the Standard model's 300.
	var made: Dictionary = CampaignTemplates.create("Combat Test", {"frames": {"body": {"id": "frame_body_04"}, "arm_left": {"id": "frame_arm_left_01"}}, "parts": {}})
	_check(bool(made.get("ok", false)), "setup: the template is saved")
	var tpl := str(made.get("template_id", ""))
	var tpl_hp := int(made.get("hp", -1))
	_check(tpl_hp > 0 and tpl_hp < CampaignResearch.mech_hp("standard"), "setup: the template is weaker than the Standard model (%d < 300)" % tpl_hp)

	# A: the squad takes the template at the base, then marches to the war.
	_check(bool(CampaignSquadPhase.set_template(fid, tpl).get("ok", false)), "A: the squad takes the template at its base")
	var hps := _mech_hps(fid)
	_check(hps.size() == 5 and _max_of(hps) == tpl_hp and hps.count(tpl_hp) == 5, "A: all five mechs start at the template's HP (%d)" % tpl_hp)

	CampaignTerritory.set_controlled("terr_blk_05", "zeon")
	var wid := str(CampaignTurfWarManager.start_war("terr_blk_05", 4, 1).get("war_id", ""))
	CampaignPlayerForce.set_node(fid, "blk_05")
	CampaignSquadPhase.set_parts(fid, 100, 100, 100)
	CampaignSquadPhase.set_threshold(fid, 0)
	CampaignSquadPhase.run(99)
	_check(CampaignTurfWarManager.squad_war(fid) == wid, "A: the template squad joins the war")

	# B: the first round damages the template mechs, and none goes above the template HP.
	var r := CampaignSquadPhase.resolve_war_round(wid)
	_check(bool(r.get("ok", false)), "B: a round runs")
	var after := _mech_hps(fid)
	var taken := 0
	for hp in hps:
		taken += int(hp)
	for hp in after:
		taken -= int(hp)
	_check(_max_of(after) <= tpl_hp, "B: after round 1 no mech is above the template HP (max %d)" % _max_of(after))
	_check(after.is_empty() or taken > 0, "B: round 1 damages the template mechs (%d HP taken)" % taken)

	# C: the template stays on the squad through the war, and the war ends.
	var rounds := 0
	var outcome := str(r.get("outcome", "ongoing"))
	var stays := true
	var ever_above := false
	while outcome == "ongoing" and rounds < 30:
		r = CampaignSquadPhase.resolve_war_round(wid)
		outcome = str(r.get("outcome", "ongoing"))
		rounds += 1
		if CampaignSquadPhase.template_of(fid) != tpl:
			stays = false
		var now := _mech_hps(fid)
		if not now.is_empty() and _max_of(now) > tpl_hp:
			ever_above = true
	_check(not ever_above, "C: no mech is ever above the template HP during the war")
	_check(stays, "C: the template stays on the squad during the war")
	_check(outcome != "ongoing", "C: the war ends (%s after %d more rounds)" % [outcome, rounds])

	# D: a squad that loses. One pilot on a template against twelve defenders cannot win:
	# three volleys of 40 do not bring down twelve 200-HP defenders.
	CampaignPilotPool.hire(1)
	var lone_pool: Array = CampaignPilotPool.get_pool()
	var lone_id := str((lone_pool[0] as Dictionary).get("id", "")) if not lone_pool.is_empty() else ""
	var lone := str(CampaignHiring.form_squad(base_id, [lone_id]).get("force_id", ""))
	_check(lone != "", "D: a one-pilot squad forms at the base")
	_check(bool(CampaignSquadPhase.set_template(lone, tpl).get("ok", false)), "D: the one-pilot squad takes the template")
	CampaignTerritory.set_controlled("terr_blk_05", "zeon")
	var wid2 := str(CampaignTurfWarManager.start_war("terr_blk_05", 12, 1).get("war_id", ""))
	CampaignPlayerForce.set_node(lone, "blk_05")
	CampaignSquadPhase.set_parts(lone, 100, 100, 100)
	CampaignSquadPhase.set_threshold(lone, 0)
	CampaignSquadPhase.run(99)
	_check(CampaignTurfWarManager.squad_war(lone) == wid2, "D: the lone squad joins the war")
	var lost := ""
	var n := 0
	while n < 30 and lost == "":
		var rr := CampaignSquadPhase.resolve_war_round(wid2)
		n += 1
		var o := str(rr.get("outcome", "ongoing"))
		if o != "ongoing":
			lost = o
	_check(lost == "defeat", "D: twelve defenders beat the lone template squad (%s after %d rounds)" % [lost, n])
	_check(CampaignTurfWarManager.squad_war(lone) == "", "D: the lone squad is freed after its defeat")
	_check(CampaignSquadPhase.crew(lone).is_empty(), "D: the lone pilot is gone after the defeat (no crew left)")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_TEMPLATE_COMBAT_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
