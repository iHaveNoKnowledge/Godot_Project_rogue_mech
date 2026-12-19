extends Node
## PILOT POOL VERIFY (2026-12-04 decision).
## A. Hiring needs a held base; the cost is pilot_hire_cost per pilot.
## B. The cap is pilot_cap_per_base per held base; over it is refused, no charge.
## C. Hired pilots are generated (name, trait) and wait in the pool.
## D. Assigning a pilot as leader sets the squad's trait and so its break point.
## E. Pool survives save and load; a reset clears it.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const AIPilotTraits = preload("res://scripts/mecha/ai/ai_pilot_traits.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("PILOT_POOL OK: " + name)
	else:
		_fails += 1
		printerr("PILOT_POOL FAIL: " + name)


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	var bal := CampaignC5Balance.load_default()
	var price := int(bal.pilot_hire_cost)

	# A: no base held.
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignBase.clear()
	GlobalData.currency.credits = 1000
	CampaignPilotPool.reset()
	var no_base := CampaignPilotPool.hire(1)
	_check(str(no_base.get("reason")) == "no_base_held" and GlobalData.currency.credits == 1000, "A: with no base held, hiring a pilot is refused and free")

	# A: hire 2 with the block scenario's home base.
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	GlobalData.currency.credits = 1000
	CampaignPilotPool.reset()
	var r := CampaignPilotPool.hire(2)
	_check(bool(r.get("ok", false)) and GlobalData.currency.credits == 1000 - 2 * price, "A: hiring 2 pilots spends 2 x the price")

	# B: the cap is 2 per held base.
	_check(CampaignPilotPool.capacity() == int(bal.pilot_cap_per_base) and int(bal.pilot_cap_per_base) == 20, "B: one held base gives room for 20 pilots")
	var before := GlobalData.currency.credits
	var over := CampaignPilotPool.hire(CampaignPilotPool.capacity() + 1)
	_check(str(over.get("reason")) == "over_capacity" and GlobalData.currency.credits == before, "B: a hire past the cap is refused and costs nothing")

	# C: generated pilots.
	var pool: Array = CampaignPilotPool.get_pool()
	_check(pool.size() == 2, "C: two pilots wait in the pool")
	if pool.size() >= 1:
		var first: Dictionary = pool[0]
		_check(str(first.get("name", "")) != "" and str(first.get("trait", "")) != "", "C: each pilot has a name and a trait")

	# F: every hired pilot is given the faction's mass-production frame.
	_check(str((pool[0] as Dictionary).get("mech_frame", "")) == CampaignPilotPool.frame_for_faction("federation") and str((pool[0] as Dictionary).get("mech_frame", "")) != "", "F: a hired pilot gets the faction's mass-production frame")
	_check(CampaignPilotPool.frame_for_faction("zeon") == "heavy", "F: zeon also fields a mass-production frame")

	# D: assign the first pilot as leader of a squad on the home base.
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	var fid := "player_force_pilot_probe"
	CampaignPlayerForce.register_detachment(fid, "blk_01", "", 2, 20)
	GlobalData.currency.credits = 1000
	CampaignPilotPool.reset()
	CampaignPilotPool.hire(2)
	var pool2: Array = CampaignPilotPool.get_pool()
	var lead: Dictionary = pool2[0]
	var pid := str(lead.get("id", ""))
	var trait_name := str(lead.get("trait", ""))
	var assigned := CampaignPilotPool.assign_leader(fid, pid)
	_check(bool(assigned.get("ok", false)), "D: a pooled pilot can lead a squad")
	_check(str(CampaignSquadPhase.get_parts(fid)["leader"]) == trait_name, "D: the squad takes the pilot's trait")
	var want_break := int(round(float(AIPilotTraits.get_personality_profile(trait_name).get("flee_hp_threshold", 0.25)) * 100.0))
	_check(CampaignSquadPhase.break_point(fid) == want_break, "D: the break point follows that trait")
	_check(CampaignPilotPool.get_pool().size() == 1, "D: the pilot leaves the pool")
	_check(str(CampaignPilotPool.assign_leader(fid, pid).get("reason")) == "unknown_pilot", "D: the same pilot cannot be assigned twice")

	# E: save and load.
	var data := CampaignPilotPool.serialize()
	CampaignPilotPool.reset()
	CampaignPilotPool.deserialize(data)
	_check(CampaignPilotPool.get_pool().size() == 1, "E: the pool survives a save round trip")
	CampaignPilotPool.reset()
	_check(CampaignPilotPool.get_pool().is_empty(), "E: a reset clears the pool")

	if _save_backup != "":
		var f := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_save_backup)
			f.close()
	print("CAMPAIGN_PILOT_POOL_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
