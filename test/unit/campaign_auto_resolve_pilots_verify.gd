extends Node
## AUTO-RESOLVE WITH PILOTS VERIFY (ADR 0005 step 5).
## A. A war with a squad auto-resolves with the pilots' own rounds: a real outcome, the war is
##    settled, the squad is freed, and the reported survivors are the living pilots.
## B. Twelve defenders cannot be beaten in one round by five pilots (3 volleys x 40 = 600 of
##    2400 HP), so with max_rounds 1 the war is a stalemate: it stays active and the counts hold.
## C. A deployed mecha blocks AUTO-RESOLVE, and an unknown war is refused.
## D. A war with no squad left in it has no attackers, so AUTO-RESOLVE refuses (no_attackers).

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("AUTO_PILOTS OK: " + name)
	else:
		_fails += 1
		printerr("AUTO_PILOTS FAIL: " + name)


## Hires `size` pilots and forms a squad from them at the home base.
func _form_squad(size: int) -> String:
	CampaignPilotPool.hire(size)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	return str(CampaignHiring.form_squad(base_id, ids).get("force_id", ""))


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	var cfg := CampaignC5Balance.load_default().auto_config()

	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	GlobalData.currency.credits = 5000
	CampaignPilotPool.reset()

	# A: five pilots against four defenders.
	var squad_a := _form_squad(5)
	CampaignTerritory.set_controlled("terr_blk_05", "zeon")
	var war_a := str(CampaignTurfWarManager.start_war("terr_blk_05", 4, 1).get("war_id", ""))
	CampaignPlayerForce.set_node(squad_a, "blk_05")
	CampaignSquadPhase.set_parts(squad_a, 100, 100, 100)
	CampaignSquadPhase.set_threshold(squad_a, 0)
	CampaignSquadPhase.run(99)
	_check(CampaignTurfWarManager.squad_war(squad_a) == war_a, "A: the squad joins the war")
	var r := CampaignSquadPhase.auto_resolve_war(war_a, cfg)
	_check(bool(r.get("ok", false)) and str(r.get("outcome", "")) == "victory", "A: five pilots beat four defenders by auto-resolve (%s)" % str(r.get("outcome", "")))
	_check(int(r.get("rounds", 0)) >= 1 and int(r.get("rounds", 0)) <= int(cfg["max_rounds"]), "A: the rounds run are within max_rounds (%d)" % int(r.get("rounds", 0)))
	_check(str(CampaignTurfWarManager.get_war(war_a).get("state", "")) != CampaignTurfWarManager.STATE_ACTIVE, "A: the war is settled")
	_check(CampaignTurfWarManager.squad_war(squad_a) == "", "A: the squad is freed when the war ends")
	_check(int(r.get("attacker_remaining", -1)) == CampaignSquadPhase.crew(squad_a).size(), "A: the reported survivors are the squad's living pilots (%d)" % CampaignSquadPhase.crew(squad_a).size())

	# B: a stalemate with one round allowed. Squad B is a fresh five-pilot squad.
	CampaignPlayerForce.set_node(squad_a, "blk_01")
	var squad_b := _form_squad(5)
	CampaignTerritory.set_controlled("terr_blk_05", "zeon")
	var war_b := str(CampaignTurfWarManager.start_war("terr_blk_05", 12, 1).get("war_id", ""))
	_check(war_b != "", "B: a twelve-defender war starts on blk_05")
	CampaignPlayerForce.set_node(squad_b, "blk_05")
	CampaignSquadPhase.set_threshold(squad_b, 0)
	CampaignSquadPhase.run(99)
	_check(CampaignTurfWarManager.squad_war(squad_b) == war_b, "B: the five-pilot squad joins the war")
	var stalled := CampaignSquadPhase.auto_resolve_war(war_b, {"ratio": 0.2, "max_rounds": 1})
	_check(bool(stalled.get("ok", false)) and str(stalled.get("outcome", "")) == "stalemate", "B: one round is not enough, so the outcome is a stalemate")
	_check(str(CampaignTurfWarManager.get_war(war_b).get("state", "")) == CampaignTurfWarManager.STATE_ACTIVE, "B: the war stays active after a stalemate")
	_check(int(stalled.get("attacker_remaining", -1)) == int(CampaignTurfWarManager.get_war(war_b).get("attacker_units", -2)), "B: the reported attacker count is the war's own count")
	_check(CampaignTurfWarManager.squad_war(squad_b) == war_b, "B: the squad is still in the war after a stalemate")

	# C: a deployed mecha blocks it, and an unknown war is refused.
	_check(str(CampaignSquadPhase.auto_resolve_war("war_missing", cfg).get("reason", "")) == "war_not_active", "C: an unknown war is refused")
	CampaignTurfWarManager._wars[war_b]["mecha_status"] = "deployed"
	_check(str(CampaignSquadPhase.auto_resolve_war(war_b, cfg).get("reason", "")) == "mecha_engaged", "C: a deployed mecha blocks AUTO-RESOLVE")
	CampaignTurfWarManager._wars[war_b]["mecha_status"] = "none"

	# D: the squad withdraws, the war has no squad and no attackers left.
	var wd := CampaignTurfWarManager.withdraw_squad(war_b, squad_b)
	_check(bool(wd.get("ok", false)) and CampaignTurfWarManager.squads_in_war(war_b).is_empty(), "D: the squad withdraws, so the war has no squad")
	var empty_war := CampaignSquadPhase.auto_resolve_war(war_b, cfg)
	_check(not bool(empty_war.get("ok", true)) and str(empty_war.get("reason", "")) == "no_attackers", "D: a war with no squad refuses AUTO-RESOLVE (no_attackers)")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_AUTO_RESOLVE_PILOTS_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
