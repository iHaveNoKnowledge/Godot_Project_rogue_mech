extends Node
## SQUAD FORMATION VERIFY (ADR 0005 step 1: pilots only).
##
## A. No held base: a squad cannot be formed.
## B. Forming takes pilots out of the pool onto a held base's block.
## C. The first pilot is the leader; the squad takes the leader's trait.
## D. Size 1..10; unknown, duplicate and missing pilots are refused, nothing changes.
## E. A base the player does not hold cannot form a squad.
## F. Strength is pilots x grunt_strength (balance file).

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("HIRING OK: " + name)
	else:
		_fails += 1
		printerr("HIRING FAIL: " + name)


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame

	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignBase.clear()
	GlobalData.currency.credits = 2000
	CampaignPilotPool.reset()
	CampaignPilotPool.hire(5)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	_check(CampaignHiring.form_squad("base_federation_home", ["pilot_any"]).get("reason") == "unknown_base", "A: with no base held, no squad can be formed")

	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignPilotPool.reset()
	GlobalData.currency.credits = 2000
	CampaignPilotPool.hire(5)
	ids = []
	var traits := {}
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
		traits[str((p as Dictionary).get("id", ""))] = str((p as Dictionary).get("trait", ""))
	var base := CampaignBase.get_base_at_node("blk_01")
	var bid := str(base.get("id", ""))

	# D first, while the pool is full.
	_check(str(CampaignHiring.form_squad(bid, []).get("reason")) == "invalid_squad_size", "D: a squad of 0 is refused")
	_check(str(CampaignHiring.form_squad(bid, ["pilot_nope"]).get("reason")) == "unknown_pilot", "D: an unknown pilot is refused")
	_check(str(CampaignHiring.form_squad(bid, [ids[0], ids[0]]).get("reason")) == "duplicate_pilot", "D: the same pilot named twice is refused")
	_check(CampaignPilotPool.get_pool().size() == 5, "D: refused orders take no pilots")

	# B, C, F: a squad of 3, first pilot leads.
	var leader_id: String = ids[0]
	var f := CampaignHiring.form_squad(bid, [ids[0], ids[1], ids[2]])
	_check(bool(f.get("ok", false)), "B: a squad of 3 pilots forms on the home base")
	var squad: Dictionary = CampaignPlayerForce.get_detachment(str(f.get("force_id", "")))
	_check(str(squad.get("node_id")) == "blk_01" and int(squad.get("unit_count")) == 3, "B: the squad stands on the base's block with 3 pilots")
	_check(CampaignPilotPool.get_pool().size() == 2, "B: the three pilots leave the pool")
	_check(str(f.get("leader_id", "")) == leader_id, "C: the first pilot named is the leader")
	_check(str(CampaignSquadPhase.get_parts(str(f.get("force_id", "")))["leader"]) == traits[leader_id], "C: the squad takes the leader's trait")
	_check(int(squad.get("strength")) == 3 * int(CampaignC5Balance.load_default().grunt_strength), "F: strength is pilots x grunt_strength")

	# E: a base the player does not hold.
	var zeon := CampaignBase.get_base_at_node("blk_24")
	_check(str(CampaignHiring.form_squad(str(zeon.get("id")), [ids[3]]).get("reason")) == "base_not_held", "E: a base the player does not hold cannot form a squad")

	# D: size limit (11 pilots, 10 is the max).
	var eleven := []
	for i in range(11):
		eleven.append("x%d" % i)
	_check(str(CampaignHiring.form_squad(bid, eleven).get("reason")) == "invalid_squad_size", "D: a squad of 11 is refused (max 10)")
	_check(bool(CampaignHiring.form_squad(bid, [ids[3], ids[4]]).get("ok", false)), "D: a second squad of 2 forms from the rest of the pool")
	_check(CampaignPilotPool.get_pool().is_empty(), "D: the pool is empty after two squads")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_HIRING_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
