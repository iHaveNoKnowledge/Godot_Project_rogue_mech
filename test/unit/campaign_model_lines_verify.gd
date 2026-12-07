extends Node
## MODEL LINES VERIFY (ADR 0006: BASTION costs more, RAPTOR moves 2 hops).
## A. Hops per turn: RAPTOR 2, BASTION and Standard 1; a template squad walks as Standard.
## B. Switching to a BASTION model costs more per pilot than switching to Standard.
## C. Repairing a BASTION squad costs more supply than the same repair for a Standard squad.
## D. On the map a RAPTOR squad walks two hops toward its base in one turn; a Standard squad one.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const MechStats = preload("res://scripts/systems/mech_stats.gd")
const CampaignSupply = preload("res://scripts/systems/campaign_supply.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MODEL_LINES OK: " + name)
	else:
		_fails += 1
		printerr("MODEL_LINES FAIL: " + name)


func _squad_of(size: int) -> String:
	CampaignPilotPool.hire(size)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	var take: Array = []
	for i in range(mini(size, ids.size())):
		take.append(ids[i])
	return str(CampaignHiring.form_squad(base_id, take).get("force_id", ""))


## Hop distance between two nodes (breadth-first over the node graph).
func _distance(a: String, b: String) -> int:
	var dist := {a: 0}
	var queue: Array = [a]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if cur == b:
			return int(dist[cur])
		for nb in CampaignNodeRegistry.get_connected_node_ids(cur):
			var n := str(nb)
			if not dist.has(n):
				dist[n] = int(dist[cur]) + 1
				queue.append(n)
	return -1


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignResearch.reset()
	CampaignTemplates.reset()
	CampaignPilotPool.reset()
	GlobalData.currency.credits = 9000
	GlobalData.currency.data_cores = 10
	CampaignResearch.research("bastion_1")
	CampaignResearch.research("raptor_1")

	# A: the hop rules.
	_check(MechStats.squad_hops("raptor_1", "") == 2 and MechStats.squad_hops("raptor_3", "") == 2, "A: RAPTOR models move 2 hops per turn")
	_check(MechStats.squad_hops("bastion_1", "") == 1 and MechStats.squad_hops("standard", "") == 1, "A: BASTION and Standard models move 1 hop per turn")

	var std := _squad_of(2)
	var bas := _squad_of(2)
	var rap := _squad_of(2)
	CampaignSquadPhase.set_model(std, "standard")
	_check(CampaignSquadPhase.hops_of(std) == 1, "A: a Standard squad walks 1 hop")
	CampaignSquadPhase.set_model(rap, "raptor_1")
	_check(CampaignSquadPhase.hops_of(rap) == 2, "A: a RAPTOR squad walks 2 hops")
	var tpl := str(CampaignTemplates.create("Walker", {"frames": {"body": {"id": "frame_body_04"}}, "parts": {}}).get("template_id", ""))
	CampaignSquadPhase.set_template(rap, tpl)
	_check(CampaignSquadPhase.hops_of(rap) == 1, "A: a template squad walks as Standard (1 hop)")
	CampaignSquadPhase.set_model(rap, "raptor_1")

	# B: switching costs. Three pilots to a Standard target and to a BASTION target.
	CampaignSquadPhase.set_model(bas, "standard")
	var before := GlobalData.currency.credits
	var to_bastion := CampaignSquadPhase.set_model(bas, "bastion_1")
	var bastion_cost := before - GlobalData.currency.credits
	var per := int(CampaignC5Balance.load_default().model_switch_cost_per_pilot)
	_check(bool(to_bastion.get("ok", false)) and bastion_cost == int(ceil(2.0 * per * 2.0)), "B: a switch to BASTION costs 2x per pilot (%d)" % bastion_cost)
	var std2 := _squad_of(2)
	CampaignSquadPhase.set_model(std2, "bastion_1")
	before = GlobalData.currency.credits
	CampaignSquadPhase.set_model(std2, "standard")
	var to_std := before - GlobalData.currency.credits
	_check(to_std == 2 * per and to_std < bastion_cost, "B: a switch to Standard costs the plain per-pilot rate (%d)" % to_std)

	# C: repairs. The same damage on a Standard squad and on a BASTION squad at base. A locked
	# squad is skipped, so each repair is measured on its own.
	CampaignSupply.set_amount(CampaignSupply.KEY_SUPPLY, 500)
	var std3 := _squad_of(2)
	var bas3 := _squad_of(2)
	CampaignSquadPhase.set_model(std3, "standard")
	CampaignSquadPhase.set_model(bas3, "bastion_1")
	CampaignSquadPhase.set_threshold(std3, 100)
	CampaignSquadPhase.set_threshold(bas3, 100)
	CampaignSquadPhase.set_locked(bas3, true)
	CampaignSquadPhase.set_parts(std3, 40, 40, 40)
	var s0 := CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY)
	CampaignSquadPhase.run(1)
	var std_cost := s0 - CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY)
	CampaignSquadPhase.set_locked(bas3, false)
	CampaignSquadPhase.set_locked(std3, true)
	CampaignSquadPhase.set_parts(bas3, 40, 40, 40)
	var s1 := CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY)
	CampaignSquadPhase.run(2)
	var bas_cost := s1 - CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY)
	_check(std_cost > 0 and bas_cost > std_cost, "C: a BASTION repair costs more supply than a Standard repair (%d vs %d)" % [bas_cost, std_cost])
	_check(bas_cost == int(ceil(float(std_cost) * 1.5)) or bas_cost == 2 * std_cost, "C: the BASTION repair is the Standard repair times the repair multiplier (%d)" % bas_cost)
	CampaignSquadPhase.set_locked(std3, false)

	# D: map walking. Put a squad three hops from the base and see how far it walks in one turn.
	var base_node := "blk_01"
	var far := ""
	for nd in CampaignNodeRegistry.get_nodes():
		var n := str((nd as Dictionary).get("id", ""))
		if _distance(base_node, str(n)) == 3:
			far = str(n)
			break
	_check(far != "", "D: a node three hops from the base exists")
	if far != "":
		var walker_rap := _squad_of(2)
		var walker_std := _squad_of(2)
		CampaignSquadPhase.set_model(walker_rap, "raptor_1")
		CampaignSquadPhase.set_model(walker_std, "standard")
		for w in [walker_rap, walker_std]:
			CampaignPlayerForce.set_node(w, far)
			CampaignSquadPhase.set_parts(w, 10, 10, 10)
			CampaignSquadPhase.set_threshold(w, 100)
		CampaignSquadPhase.run(3)
		var rap_at := str(CampaignPlayerForce.get_detachment(walker_rap).get("node_id", ""))
		var std_at := str(CampaignPlayerForce.get_detachment(walker_std).get("node_id", ""))
		_check(_distance(base_node, rap_at) == 1, "D: a RAPTOR squad walks two hops in one turn (now %d hops from the base)" % _distance(base_node, rap_at))
		_check(_distance(base_node, std_at) == 2, "D: a Standard squad walks one hop in one turn (now %d hops from the base)" % _distance(base_node, std_at))

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_MODEL_LINES_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
