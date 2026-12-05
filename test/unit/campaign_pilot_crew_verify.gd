extends Node
## PILOT CREW VERIFY (ADR 0005 step 3).
## A. A squad formed from pilots has one crew member per pilot, each with full HP and mech.
## B. The mech takes damage first; the pilot's HP drops only after the mech is destroyed.
## C. A pilot at 0 HP dies: he leaves the crew and the squad loses one unit.
## D. Squad HP is the average of living pilots' HP.
## E. The crew survives a save and load round trip.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("CREW OK: " + name)
	else:
		_fails += 1
		printerr("CREW FAIL: " + name)


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	GlobalData.currency.credits = 2000
	CampaignPilotPool.reset()
	CampaignPilotPool.hire(3)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	var f := CampaignHiring.form_squad(base_id, ids)
	var fid := str(f.get("force_id", ""))
	_check(bool(f.get("ok", false)), "A: a squad of 3 pilots forms")
	var crew := CampaignSquadPhase.crew(fid)
	_check(crew.size() == 3, "A: the squad has one crew member per pilot")
	_check(int((crew[0] as Dictionary).get("hp", 0)) == 100 and int((crew[0] as Dictionary).get("mech_hp", 0)) == 430, "A: each crew member starts with the pilot max HP (100) and the Standard model mech (430)")

	var first: String = ids[0]
	var r := CampaignSquadPhase.damage_pilot(fid, first, 60)
	_check(int(r["mech_hp"]) == 370 and int(r["pilot_hp"]) == 100, "B: 60 damage takes the mech to 370; the pilot is untouched")
	r = CampaignSquadPhase.damage_pilot(fid, first, 370 + 20)
	_check(int(r["mech_hp"]) == 0 and int(r["pilot_hp"]) == 80, "B: the rest of the mech's HP is taken, and 20 goes to the pilot")

	# C: kill the pilot outright.
	var units_before := int(CampaignPlayerForce.get_detachment(fid).get("unit_count", 0))
	r = CampaignSquadPhase.damage_pilot(fid, first, 500)
	_check(bool(r["dead"]), "C: a pilot at 0 HP dies")
	_check(CampaignSquadPhase.crew(fid).size() == 2, "C: the dead pilot leaves the crew")
	_check(int(CampaignPlayerForce.get_detachment(fid).get("unit_count", 0)) == units_before - 1, "C: the squad loses one unit")

	# D: the squad's HP is the average of the living pilots.
	var second: String = ids[1]
	CampaignSquadPhase.damage_pilot(fid, second, 430)  # mech gone, pilot untouched
	CampaignSquadPhase.damage_pilot(fid, second, 50)   # pilot to 50
	var hp := int(CampaignSquadPhase.get_parts(fid)["hp"])
	_check(hp == 75, "D: squad HP is the average of the living pilots (50 and 100 gives 75; now %d)" % hp)

	# E: save and load.
	var data := CampaignSquadPhase.serialize()
	CampaignSquadPhase.reset()
	CampaignSquadPhase.deserialize(data)
	_check(CampaignSquadPhase.crew(fid).size() == 2, "E: the crew survives a save round trip")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_PILOT_CREW_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
