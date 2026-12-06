extends Node
## SQUAD PILOTS VERIFY (ADR 0005: the player chooses who is in a squad and who leads it).
## A. A pilot from the pool joins a squad at a held base; the squad's units and strength follow.
## B. A pilot who leaves goes back to the pool with his own record.
## C. The leader leaving hands the lead to the first pilot left; the squad takes that pilot's trait.
## D. A squad keeps at least one pilot; a squad of ten is full.
## E. Choosing a leader from the squad changes the trait that sets the break point.
## F. Changing people needs a held base.
## G. A dead leader is replaced, and the squad's people survive a save round-trip.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const AIPilotTraits = preload("res://scripts/mecha/ai/ai_pilot_traits.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SQUAD_PILOTS OK: " + name)
	else:
		_fails += 1
		printerr("SQUAD_PILOTS FAIL: " + name)


func _pool_ids() -> Array:
	var out: Array = []
	for p in CampaignPilotPool.get_pool():
		out.append(str((p as Dictionary).get("id", "")))
	return out


func _crew_ids(fid: String) -> Array:
	var out: Array = []
	for c in CampaignSquadPhase.crew(fid):
		out.append(str((c as Dictionary).get("id", "")))
	return out


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	GlobalData.currency.credits = 9000
	CampaignPilotPool.reset()
	CampaignPilotPool.hire(12)
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	var ids := _pool_ids()
	var first_three: Array = [ids[0], ids[1], ids[2]]
	var fid := str(CampaignHiring.form_squad(base_id, first_three).get("force_id", ""))
	_check(fid != "", "setup: a three-pilot squad forms at the home base")
	var leader_before := CampaignSquadPhase.leader_id_of(fid)

	# A: a pooled pilot joins at the base.
	var joined := CampaignSquadPhase.add_pilot(fid, ids[3])
	_check(bool(joined.get("ok", false)) and _crew_ids(fid).has(ids[3]), "A: a pooled pilot joins the squad at the base")
	_check(int(CampaignPlayerForce.get_detachment(fid).get("unit_count", 0)) == 4, "A: the unit count follows the crew (4)")
	_check(int(CampaignPlayerForce.get_detachment(fid).get("strength", 0)) == 4 * int(CampaignC5Balance.load_default().grunt_strength), "A: the strength is four pilots times the per-pilot strength (40)")
	_check(not _pool_ids().has(ids[3]), "A: the pilot leaves the pool")

	# B: a pilot who leaves goes back to the pool with his record.
	var record_before: Dictionary = {}
	for p in CampaignSquadPhase.pilots_of(fid):
		if str((p as Dictionary).get("id", "")) == ids[1]:
			record_before = p
	var left := CampaignSquadPhase.remove_pilot(fid, ids[1])
	_check(bool(left.get("ok", false)) and _pool_ids().has(ids[1]) and not _crew_ids(fid).has(ids[1]), "B: a pilot who leaves returns to the pool")
	_check(int(CampaignPlayerForce.get_detachment(fid).get("unit_count", 0)) == 3, "B: the unit count drops with the crew (3)")
	var returned: Dictionary = {}
	for p in CampaignPilotPool.get_pool():
		if str((p as Dictionary).get("id", "")) == ids[1]:
			returned = p
	_check(str(returned.get("trait", "")) == str(record_before.get("trait", "")) and str(returned.get("name", "")) == str(record_before.get("name", "")), "B: the returning pilot keeps his name and trait")

	# C: the leader leaves; the first pilot left leads.
	var lead_out := CampaignSquadPhase.remove_pilot(fid, leader_before)
	_check(bool(lead_out.get("ok", false)), "C: the leader can leave the squad")
	var new_lead := CampaignSquadPhase.leader_id_of(fid)
	_check(new_lead != "" and new_lead != leader_before and _crew_ids(fid).has(new_lead), "C: the lead goes to a pilot who is still in the squad")
	var lead_trait := str(CampaignSquadPhase.get_parts(fid)["leader"])
	var want := int(round(float(AIPilotTraits.get_personality_profile(lead_trait).get("flee_hp_threshold", 0.25)) * 100.0))
	_check(CampaignSquadPhase.break_point(fid) == want, "C: the break point follows the new leader's trait")

	# D: at least one pilot stays; a squad of ten is full.
	while (_crew_ids(fid)).size() > 1:
		CampaignSquadPhase.remove_pilot(fid, str(_crew_ids(fid)[-1]))
	_check(str(CampaignSquadPhase.remove_pilot(fid, _crew_ids(fid)[0]).get("reason", "")) == "last_pilot", "D: the last pilot cannot leave")
	var pool_now := _pool_ids()
	while (_crew_ids(fid)).size() < 10 and not _pool_ids().is_empty():
		CampaignSquadPhase.add_pilot(fid, _pool_ids()[0])
	_check((_crew_ids(fid)).size() == 10, "D: the squad grows to ten pilots")
	_check(not pool_now.is_empty() and str(CampaignSquadPhase.add_pilot(fid, "pilot_not_here").get("reason", "")) == "squad_full", "D: a full squad takes no more pilots")
	var crew_now := _crew_ids(fid)

	# E: choosing another leader from the squad changes the break point.
	var challenger := str(crew_now[-1])
	_check(bool(CampaignSquadPhase.set_leader(fid, challenger).get("ok", false)) and CampaignSquadPhase.leader_id_of(fid) == challenger, "E: a squad pilot can be chosen as leader")
	_check(str(CampaignSquadPhase.set_leader(fid, "pilot_nobody").get("reason", "")) == "not_in_crew", "E: a pilot outside the squad cannot lead it")

	# F: changing people needs a held base.
	CampaignPlayerForce.set_node(fid, CampaignNodeRegistry.get_connected_node_ids("blk_01")[0])
	var away := CampaignSquadPhase.add_pilot(fid, _pool_ids()[0]) if not _pool_ids().is_empty() else {}
	_check(str(away.get("reason", "")) == "not_at_base", "F: a squad off its base cannot take a pilot")
	CampaignPlayerForce.set_node(fid, "blk_01")

	# G: a dead leader is replaced; the people survive a save round-trip.
	var dying := CampaignSquadPhase.leader_id_of(fid)
	CampaignSquadPhase.damage_pilot(fid, dying, 100000)
	_check(not _crew_ids(fid).has(dying) and CampaignSquadPhase.leader_id_of(fid) != dying and CampaignSquadPhase.leader_id_of(fid) != "", "G: a dead leader is replaced by a living pilot")
	var squad_data := CampaignSquadPhase.serialize()
	var pool_data := CampaignPilotPool.serialize()
	var before_people := str(CampaignSquadPhase.pilots_of(fid))
	CampaignSquadPhase.reset()
	CampaignPilotPool.reset()
	CampaignSquadPhase.deserialize(squad_data)
	CampaignPilotPool.deserialize(pool_data)
	_check(str(CampaignSquadPhase.pilots_of(fid)) == before_people, "G: the squad's people survive a save round-trip")

	# H: a squad that has units but no crew (the starting garrison) gets pilots for them first.
	var legacy := CampaignPlayerForce.register_detachment("player_force_legacy_garrison", "blk_01", base_id, 2, 20)
	_check(legacy != "" and (CampaignSquadPhase.crew(legacy) as Array).is_empty(), "H: a squad with units and no crew is set up")
	CampaignPilotPool.hire(1)
	var added := CampaignSquadPhase.add_pilot(legacy, _pool_ids()[0])
	_check(bool(added.get("ok", false)) and CampaignSquadPhase.crew(legacy).size() == 3, "H: the two units become two pilots, and the third joins (3 pilots)")
	_check(int(CampaignPlayerForce.get_detachment(legacy).get("unit_count", 0)) == 3, "H: the unit count is three after the join, not two or one")
	_check(CampaignSquadPhase.leader_id_of(legacy) != "", "H: the first pilot of a garrison leads it")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_SQUAD_PILOTS_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
