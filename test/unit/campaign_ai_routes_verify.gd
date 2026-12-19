extends Node
## AI ROUTES VERIFY (ADR 0004: safe routes for AI-moved squads, and the ambush roll).
## A. A block's route cost: own 1, unowned 2, enemy with no garrison 3, enemy with a garrison 6.
## B. The AI's route avoids a garrisoned enemy block when another route of the same length exists.
## C. Stepping into a garrisoned enemy block can spring an ambush: the squad's parts take the wear.
## D. An unguarded block never springs an ambush.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignForce = preload("res://scripts/systems/campaign_force.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("AI_ROUTES OK: " + name)
	else:
		_fails += 1
		printerr("AI_ROUTES FAIL: " + name)


func _neighbours(n: String) -> Array:
	var out: Array = []
	for x in CampaignNodeRegistry.get_connected_node_ids(n):
		out.append(str(x))
	return out


## Two nodes two hops apart with two different middle nodes: (start, target, middle_a, middle_b).
func _find_fork() -> Array:
	for nd in CampaignNodeRegistry.get_nodes():
		var s := str((nd as Dictionary).get("id", ""))
		var mids := _neighbours(s)
		for m in mids:
			for t in _neighbours(m):
				if t == s:
					continue
				var common: Array = []
				for x in _neighbours(t):
					if mids.has(x) and not common.has(x):
						common.append(x)
				if common.size() >= 2 and not _neighbours(s).has(t):
					return [s, str(t), str(common[0]), str(common[1])]
	return []


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignPilotPool.reset()
	GlobalData.currency.credits = 2000
	var player := FactionSystem.get_player_faction()
	var fork := _find_fork()
	_check(fork.size() == 4, "setup: the block map has a fork (two routes of equal length)")
	if fork.size() != 4:
		get_tree().quit(1)
		return
	var s: String = fork[0]
	var t: String = fork[1]
	var m_a: String = fork[2]
	var m_b: String = fork[3]

	# A: the route costs.
	var terr_a: Variant = CampaignTerritory.get_territories_for_node(m_a)[0]
	var tid_a := str((terr_a as Dictionary).get("id", "")) if terr_a is Dictionary else str(terr_a)
	CampaignTerritory.set_controlled(tid_a, player)
	_check(CampaignSquadPhase.route_cost(m_a, player) == 1, "A: an own block costs 1")
	CampaignTerritory.set_uncontrolled(tid_a)
	_check(CampaignSquadPhase.route_cost(m_a, player) == 2, "A: an unowned block costs 2")
	CampaignTerritory.set_controlled(tid_a, "zeon")
	_check(CampaignSquadPhase.route_cost(m_a, player) == 3, "A: an enemy block with no garrison costs 3")
	var garrison := CampaignForce.register_force("ai_test_garrison_a", "PATROL", "zeon", m_a, "", 2, 20)
	_check(garrison != "" and CampaignSquadPhase.route_cost(m_a, player) == 6, "A: an enemy block with a garrison costs 6")

	# B: the route avoids the garrisoned block, the other middle is the same length.
	var step := CampaignSquadPhase._next_hop(s, t)
	_check(step == m_b, "B: the AI's route takes the unguarded middle block, not the garrisoned one (%s)" % step)
	CampaignForce.set_node(garrison, m_b)
	CampaignTerritory.set_uncontrolled(tid_a)
	var step2 := CampaignSquadPhase._next_hop(s, t)
	_check(step2 != "", "B: with the garrison gone the route is still found")

	# C: stepping into the garrisoned block can spring an ambush.
	CampaignTerritory.set_controlled(tid_a, "zeon")
	CampaignForce.set_node(garrison, m_a)
	var pool_ids: Array = []
	CampaignPilotPool.hire(2)
	for p in CampaignPilotPool.get_pool():
		pool_ids.append(str((p as Dictionary).get("id", "")))
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	var fid := str(CampaignHiring.form_squad(base_id, pool_ids).get("force_id", ""))
	var wear := int(CampaignC5Balance.load_default().ambush_wear)
	var sprang := false
	for seed_value in range(1, 400):
		CampaignSquadPhase.set_ambush_seed(seed_value)
		CampaignPlayerForce.set_node(fid, s)
		CampaignSquadPhase.set_parts(fid, 100, 100, 100)
		var walked := CampaignSquadPhase._walk(fid, s, m_a)
		if (walked.get("ambushed", []) as Array).size() > 0:
			sprang = true
			break
	_check(sprang, "C: an ambush springs on a garrisoned block within a few rolls")
	if sprang:
		var parts := CampaignSquadPhase.get_parts(fid)
		_check(int(parts["hp"]) == 100 - wear and int(parts["ammo"]) == 100 - wear and int(parts["energy"]) == 100 - wear, "C: the ambush wears every part by %d" % wear)

	# D: an unguarded block never springs an ambush.
	CampaignForce.set_node(garrison, "")
	CampaignTerritory.set_uncontrolled(tid_a)
	var quiet := true
	for seed_value in range(1, 60):
		CampaignSquadPhase.set_ambush_seed(seed_value)
		CampaignPlayerForce.set_node(fid, s)
		CampaignSquadPhase.set_parts(fid, 100, 100, 100)
		var walked2 := CampaignSquadPhase._walk(fid, s, m_a)
		if (walked2.get("ambushed", []) as Array).size() > 0:
			quiet = false
	_check(quiet, "D: an unguarded block never springs an ambush")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_AI_ROUTES_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
