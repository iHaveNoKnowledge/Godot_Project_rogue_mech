extends Node
## DATA CORE POINTS VERIFY (ADR 0006: data cores come from points on blocks).
## A. A new block_frontier run places its points on the authored blocks; another scenario has none.
## B. An arrival rolls each open point once; a point that pays is used up and pays its cores.
## C. A block held by another faction guards its points: nothing is rolled until it is taken.
## D. A player's squad move and a convoy move both report the arrival (data_cores in the receipt).
## E. The points survive a save round-trip.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignDataCorePoints = preload("res://scripts/systems/campaign_data_core_points.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignPlayerForceAction = preload("res://scripts/systems/campaign_player_force_action.gd")
const CampaignPlayerMovement = preload("res://scripts/systems/campaign_player_movement.gd")
const CampaignPilotPoints = preload("res://scripts/systems/campaign_pilot_points.gd")
const CampaignMoveLedger = preload("res://scripts/systems/campaign_move_ledger.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("DATA_CORE OK: " + name)
	else:
		_fails += 1
		printerr("DATA_CORE FAIL: " + name)


func _open_count() -> int:
	var n := 0
	for p in CampaignDataCorePoints.get_points():
		if str((p as Dictionary).get("state", "")) == "open":
			n += 1
	return n


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame

	# A: placements.
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	var points := CampaignDataCorePoints.get_points()
	_check(points.size() == 6, "A: block_frontier starts with six data core points (%d)" % points.size())
	var on_blk_12 := 0
	for p in points:
		if str((p as Dictionary).get("block_id", "")) == "blk_12":
			on_blk_12 += 1
	_check(on_blk_12 == 2, "A: a block can hold two points (blk_12 has %d)" % on_blk_12)
	CampaignDataCorePoints.reset_for_scenario("some_other_scenario")
	_check(CampaignDataCorePoints.get_points().is_empty(), "A: a scenario with no placements has no points")
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)

	# B: each open point is rolled once; every collected point pays its cores and is used up.
	CampaignDataCorePoints.set_rng_seed(12345)
	var cores_before := GlobalData.currency.data_cores
	var open_before := _open_count()
	var r := CampaignDataCorePoints.on_arrival("blk_12")
	var collected: Array = r.get("collected", [])
	_check(int(r.get("rolled", -1)) == 2, "B: an arrival at blk_12 rolls its two open points")
	_check(_open_count() == open_before - collected.size(), "B: every collected point is used up (%d collected)" % collected.size())
	_check(GlobalData.currency.data_cores == cores_before + collected.size(), "B: the collected points pay one data core each")
	var again := CampaignDataCorePoints.on_arrival("blk_12")
	_check(int(again.get("rolled", -1)) == 2 - collected.size(), "B: a second arrival rolls only the points still open")
	_check(CampaignDataCorePoints.on_arrival("blk_01").get("rolled", -1) == 0, "B: a block with no points rolls nothing")

	# C: a block held by another faction guards its points.
	CampaignTerritory.set_controlled("terr_blk_04", "zeon")
	var guarded := CampaignDataCorePoints.on_arrival("blk_04")
	_check(int(guarded.get("guarded", 0)) == 1 and int(guarded.get("rolled", -1)) == 0, "C: a point on a Zeon block is guarded and not rolled")
	_check(CampaignDataCorePoints.open_points_at("blk_04").size() == 1, "C: the guarded point stays open")
	CampaignTerritory.set_controlled("terr_blk_04", "federation")
	var taken_block := CampaignDataCorePoints.on_arrival("blk_04")
	_check(int(taken_block.get("rolled", -1)) == 1 and int(taken_block.get("guarded", -1)) == 0, "C: once the block is the player's, its point is rolled")

	# D: player moves report the arrival.
	var nbrs := CampaignNodeRegistry.get_connected_node_ids("blk_01")
	_check(nbrs.size() > 0, "D: blk_01 has a neighbour to move to")
	if nbrs.size() > 0:
		var dest := str(nbrs[0])
		var expected := CampaignDataCorePoints.open_points_at(dest).size()
		CampaignMoveLedger.clear()
		var squad_move := CampaignPlayerForceAction.order_move("player_force_home_garrison", dest)
		_check(bool(squad_move.get("ok", false)) and int((squad_move.get("data_cores", {}) as Dictionary).get("rolled", -1)) == expected, "D: a squad move reports the arrival (rolled %d)" % expected)
		CampaignPilotPoints.clear()
		# The convoy is still on blk_01, one hop from dest.
		var convoy_move := CampaignPlayerMovement.order_move(dest)
		_check(bool(convoy_move.get("ok", false)) and (convoy_move.get("data_cores", {}) as Dictionary).has("rolled"), "D: a convoy move reports the arrival")

	# E: the save round-trip keeps the points exactly.
	var before_save := CampaignDataCorePoints.get_points()
	var data := CampaignDataCorePoints.serialize()
	CampaignDataCorePoints.clear()
	_check(CampaignDataCorePoints.get_points().is_empty(), "E: clearing removes the points")
	CampaignDataCorePoints.deserialize(data)
	_check(str(CampaignDataCorePoints.get_points()) == str(before_save), "E: the points survive a save round-trip")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_DATA_CORE_POINTS_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
