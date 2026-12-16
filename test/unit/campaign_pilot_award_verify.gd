extends Node
## PILOT AWARD VERIFY (ADR 0005: pilots replace Grunts, rewards are pilots).
## A. With no held base the cap is 0: a reward grants no pilot and reports all as lost.
## B. With a held base the reward grants pilots up to the room under the cap, and the rest are lost.
## C. A reward is free: no credits are spent.

const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("PILOT_AWARD OK: " + name)
	else:
		_fails += 1
		printerr("PILOT_AWARD FAIL: " + name)


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignPilotPool.reset()
	var cap_per_base := int(CampaignC5Balance.load_default().pilot_cap_per_base)

	# A: the scenario's home base is held, so to test the no-base case the player must lose
	# every base first. Set the home base to another faction for this check.
	var home := CampaignBase.get_base_at_node("blk_01")
	CampaignBase.set_controller(str(home.get("id", "")), "zeon")
	var with_none := CampaignPilotPool.award(3)
	_check(int(with_none.get("granted", -1)) == 0 and int(with_none.get("lost", -1)) == 3, "A: with no held base a reward grants nothing and loses all 3")
	_check(CampaignPilotPool.get_pool().is_empty(), "A: the pool stays empty")
	CampaignBase.set_controller(str(home.get("id", "")), FactionSystem.get_player_faction())

	# B: with the home base held, the room is the cap per base.
	# The starting garrison's pilots already count toward the cap, so the room is what is left.
	var room := cap_per_base - CampaignPilotPool.total_pilots()
	var credits_before := GlobalData.currency.credits
	var big := CampaignPilotPool.award(room + 5)
	_check(int(big.get("granted", -1)) == room and int(big.get("lost", -1)) == 5, "B: the reward grants the room under the cap (%d) and loses the rest" % room)
	_check(CampaignPilotPool.get_pool().size() == room, "B: the pool holds the granted pilots")
	_check(int(CampaignPilotPool.award(1).get("granted", -1)) == 0, "B: once the cap is full, a reward grants nothing")

	# C: the reward is free.
	_check(GlobalData.currency.credits == credits_before, "C: rewards spend no credits")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_PILOT_AWARD_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
