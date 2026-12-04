extends Node
## HIRING AND SQUAD FORMATION VERIFY (ADR 0004 step 1).
##
## A. No held base: hiring is refused and costs nothing.
## B. Hiring from anywhere with a held base adds Grunts and spends credits.
## C. Capacity: total Grunts (pool + squads) may not exceed 20 per held base.
## D. Forming a squad moves Grunts from the pool onto a held base's block and
##    keeps the total unchanged.
## E. Squad size 1..10; a squad needs enough pool Grunts; a base the player
##    does not hold cannot form a squad.
## F. Strength per Grunt comes from the balance file.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")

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

	# A: no base at all.
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignBase.clear()
	GlobalData.currency.credits = 1000
	var r := CampaignHiring.hire(5)
	_check(str(r.get("reason")) == "no_base_held" and GlobalData.currency.credits == 1000, "A: with no base held, hiring is refused and costs nothing")

	# Back to the block scenario, which has the player's home base on blk_01.
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	GlobalData.currency.credits = 1000
	_check(CampaignHiring.held_bases().size() == 1, "the block scenario gives the player one held base (blk_01)")

	# B: hire from anywhere.
	r = CampaignHiring.hire(5)
	var price := int(CampaignC5Balance.load_default().hire_cost_per_grunt)
	_check(bool(r.get("ok", false)) and int(CampaignPlayerManpowerPool.get_state()["available"]) == 5, "B: hiring 5 adds 5 Grunts to the pool")
	_check(GlobalData.currency.credits == 1000 - 5 * price, "B: hiring 5 spends 5 x the price in credits")

	# C: capacity is 20 per held base. Grunts in player squads count too, so the
	# starting garrison's 2 Grunts use up part of the room.
	_check(CampaignHiring.capacity() == 20, "C: one held base gives capacity 20")
	var room := CampaignHiring.capacity() - CampaignHiring.total_grunts()
	r = CampaignHiring.hire(room + 1)
	_check(str(r.get("reason")) == "over_capacity", "C: a hire that would pass the cap is refused")
	_check(int(CampaignPlayerManpowerPool.get_state()["available"]) == 5, "C: the refused hire changes nothing")
	r = CampaignHiring.hire(room)
	_check(bool(r.get("ok", false)) and CampaignHiring.total_grunts() == 20, "C: hiring up to the cap works (garrison counts)")

	# D + E: form a squad of 5 on the home base.
	var total_before := CampaignHiring.total_grunts()
	var base := CampaignBase.get_base_at_node("blk_01")
	var f := CampaignHiring.form_squad(str(base.get("id")), 5)
	_check(bool(f.get("ok", false)), "D: a squad of 5 forms on the home base")
	var squad: Dictionary = CampaignPlayerForce.get_detachment(str(f.get("force_id", "")))
	_check(str(squad.get("node_id")) == "blk_01" and int(squad.get("unit_count")) == 5, "D: the squad stands on the base's block with 5 Grunts")
	_check(CampaignHiring.total_grunts() == total_before, "D: forming a squad keeps the total Grunts unchanged")
	_check(int(CampaignPlayerManpowerPool.get_state()["available"]) == room + 5 - 5, "D: the pool gives up the 5 Grunts")
	_check(int(squad.get("strength")) == 5 * int(CampaignC5Balance.load_default().grunt_strength), "F: strength is Grunts x the balance strength per Grunt")
	_check(str(CampaignHiring.form_squad(str(base.get("id")), 11).get("reason")) == "invalid_squad_size", "E: a squad of 11 is refused (max 10)")
	_check(str(CampaignHiring.form_squad(str(base.get("id")), 0).get("reason")) == "invalid_squad_size", "E: a squad of 0 is refused")
	_check(str(CampaignHiring.form_squad(str(base.get("id")), 16).get("reason")) == "invalid_squad_size", "E: a squad of 16 is refused (over the size limit)")
	_check(str(CampaignHiring.form_squad("base_nope", 2).get("reason")) == "unknown_base", "E: an unknown base is refused")
	var zeon := CampaignBase.get_base_at_node("blk_24")
	_check(str(CampaignHiring.form_squad(str(zeon.get("id")), 2).get("reason")) == "base_not_held", "E: a base the player does not hold cannot form a squad")
	# Pool has room Grunts left: a squad of 10 forms, then only room - 10 remain, so another 10 fails.
	var left := room
	_check(bool(CampaignHiring.form_squad(str(base.get("id")), 10).get("ok", false)), "E: a second squad of 10 forms from the pool")
	left -= 10
	_check(left < 10 and str(CampaignHiring.form_squad(str(base.get("id")), 10).get("reason")) == "not_enough_grunts", "E: a squad larger than the pool has is refused")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_HIRING_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
