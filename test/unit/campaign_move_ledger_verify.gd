extends Node
## MOVE LEDGER VERIFY (one strategic move per unit per campaign turn).
##
## User decision 2026-12-02: each squad may move one block per turn, and moving
## costs nothing. The convoy (the pilot) pays action points instead (ADR 0004,
## CampaignPilotPoints). Proves, on the canonical block_frontier:
## A. CampaignMoveLedger alone: allowance, recording, a new turn frees units,
##    spent ids, serialize keeps current-turn rows only, malformed rows skipped.
## B. Convoy order (CampaignPlayerMovement.order_move): bad hops keep their own
##    reason and spend nothing; each hop costs a pilot point (4 per turn); the
##    ledger never records the convoy; the primitive is unchanged.
## C. Detachment order (CampaignPlayerForceAction.order_move): same rules;
##    units are independent (the convoy and each squad have their own move).
## D. Moving costs nothing (credits, supply, convoy fuel, board MP unchanged).
## E. Save/load keeps a spent unit spent within the turn; a new run clears it.
## F. Guard: player UI scripts call the orders, never the unlimited primitives.

const CampaignMoveLedger = preload("res://scripts/systems/campaign_move_ledger.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignPlayerMovement = preload("res://scripts/systems/campaign_player_movement.gd")
const CampaignPlayerForceAction = preload("res://scripts/systems/campaign_player_force_action.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const CampaignSupply = preload("res://scripts/systems/campaign_supply.gd")
const SaveGameIO = preload("res://scripts/systems/save_game_io.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

const GARRISON := "player_force_home_garrison"
const CONVOY := "convoy"

var _fails := 0
var _checks := 0
var _save_backup := ""
var _had_save := false


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MOVE_LEDGER OK: " + name)
	else:
		_fails += 1
		printerr("MOVE_LEDGER FAIL: " + name)


func _ready() -> void:
	_had_save = FileAccess.file_exists(GlobalData.SAVE_PATH)
	if _had_save:
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame

	_test_ledger_alone()
	_start()
	_test_convoy_order()
	_start()
	_test_detachment_order()
	_start()
	_test_no_cost()
	_start()
	_test_persistence_and_reset()
	_test_ui_uses_orders()

	RunStartSystem._clear_campaign_runtime_state()
	FactionSystem.set_player_faction("federation")
	if _had_save:
		var f := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_save_backup)
			f.close()
	elif FileAccess.file_exists(GlobalData.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GlobalData.SAVE_PATH))

	print("CAMPAIGN_MOVE_LEDGER_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_MOVE_LEDGER_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_MOVE_LEDGER_TESTS_PASSED")
		get_tree().quit(0)


func _start() -> void:
	var res := RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	_check(bool(res.get("ok", false)) and CampaignMoveLedger.get_spent_ids().is_empty(), "block_frontier starts with every unit free to move")


func _neighbours(node_id: String) -> Array:
	var out: Array = []
	for n in CampaignNodeRegistry.get_connected_node_ids(node_id):
		out.append(str(n))
	out.sort()
	return out


func _far_from(node_id: String) -> String:
	var near := _neighbours(node_id)
	for n in CampaignNodeRegistry.get_nodes():
		var nid := str(n.get("id", ""))
		if nid != node_id and not near.has(nid):
			return nid
	return ""


func _test_ledger_alone() -> void:
	RunStartSystem._clear_campaign_runtime_state()
	_check(CampaignMoveLedger.MOVES_PER_TURN == 1, "A: the limit is one move per turn")
	_check(CampaignMoveLedger.can_move("u1") and CampaignMoveLedger.moves_left("u1") == 1, "A: a unit that has not moved has one move")
	_check(not CampaignMoveLedger.can_move(""), "A: an empty id never moves")
	_check(CampaignMoveLedger.record_move("u1"), "A: recording the first move succeeds")
	_check(not CampaignMoveLedger.can_move("u1") and CampaignMoveLedger.moves_used("u1") == 1, "A: after one move the unit has none left")
	_check(not CampaignMoveLedger.record_move("u1") and CampaignMoveLedger.moves_used("u1") == 1, "A: a second record in the same turn is refused and changes nothing")
	_check(CampaignMoveLedger.can_move("u2"), "A: units are independent")
	_check(CampaignMoveLedger.get_spent_ids() == ["u1"], "A: spent ids list only units with no move left")

	var saved := CampaignMoveLedger.serialize()
	_check(saved == {"used": {"u1": {"turn": 0, "used": 1}}}, "A: serialize keeps the current-turn record")

	CampaignTurnExecutive.advance_campaign_turn("ledger_test")
	_check(CampaignMoveLedger.can_move("u1") and CampaignMoveLedger.moves_used("u1") == 0, "A: a new campaign turn frees the unit with no turn phase")
	_check(CampaignMoveLedger.get_spent_ids().is_empty(), "A: nothing is spent in the new turn")
	_check(CampaignMoveLedger.serialize() == {"used": {}}, "A: old-turn records are not saved")

	CampaignMoveLedger.deserialize({"used": {
		"ok_row": {"turn": 1.0, "used": 1.0},
		"": {"turn": 1, "used": 1},
		"neg_turn": {"turn": -1, "used": 1},
		"neg_used": {"turn": 1, "used": -2},
		"text": {"turn": "1", "used": 1},
		"not_dict": 5,
	}})
	_check(CampaignMoveLedger.get_spent_ids() == ["ok_row"], "A: deserialize keeps valid rows (JSON floats too) and skips malformed ones")
	CampaignMoveLedger.deserialize(null)
	_check(CampaignMoveLedger.get_spent_ids().is_empty(), "A: a missing key (old save) restores an empty ledger")
	CampaignMoveLedger.clear()


func _test_convoy_order() -> void:
	CampaignPilotPoints.clear()
	var home := CampaignPlayerMovement.get_current_node_id()
	_check(home == "blk_01", "B: the convoy starts on blk_01")
	var far := _far_from(home)
	var r_far := CampaignPlayerMovement.order_move(far)
	_check(str(r_far.get("reason")) == "no_route" and CampaignPilotPoints.points_left() == 4, "B: a far block is refused as no_route and spends nothing")
	var r_unknown := CampaignPlayerMovement.order_move("blk_nope")
	_check(str(r_unknown.get("reason")) == "unknown_destination" and CampaignPilotPoints.points_left() == 4, "B: an unknown block is refused and spends nothing")
	var r_same := CampaignPlayerMovement.order_move(home)
	_check(bool(r_same.get("ok", false)) and not bool(r_same.get("changed", true)) and CampaignPilotPoints.points_left() == 4, "B: an order to stay put changes nothing and spends nothing")

	var dest := str(_neighbours(home)[0])
	var r1 := CampaignPlayerMovement.order_move(dest)
	_check(bool(r1.get("ok", false)) and str(r1.get("reason")) == "moved" and CampaignPlayerMovement.get_current_node_id() == dest, "B: the first hop this turn moves the convoy")
	_check(CampaignPilotPoints.points_left() == 3, "B: the hop cost one pilot point")
	_check(CampaignMoveLedger.can_move(CONVOY), "B: the ledger never records the convoy (ADR 0004)")
	var r2 := CampaignPlayerMovement.order_move(home)
	_check(bool(r2.get("ok", false)) and CampaignPilotPoints.points_left() == 2, "B: a second hop in the same turn is allowed and costs another point")
	CampaignPlayerMovement.order_move(dest)
	CampaignPlayerMovement.order_move(home)
	_check(CampaignPilotPoints.points_left() == 0, "B: four hops use all 4 points")
	var r5 := CampaignPlayerMovement.order_move(dest)
	_check(not bool(r5.get("ok", true)) and str(r5.get("reason")) == "no_action_points", "B: a fifth hop is refused (no_action_points)")
	_check(CampaignPlayerMovement.get_current_node_id() == home, "B: the refused hop leaves the convoy where it is")
	var r_bad_after := CampaignPlayerMovement.order_move(_far_from(home))
	_check(str(r_bad_after.get("reason")) == "no_route", "B: a convoy out of points still gets the route reason for a bad hop")
	_check(CampaignPlayerForceAction.get_moves_left(GARRISON) == 1, "B: moving the convoy does not spend the squad's move")

	CampaignTurnExecutive.advance_campaign_turn("ledger_test")
	var r3 := CampaignPlayerMovement.order_move(dest)
	_check(bool(r3.get("ok", false)) and CampaignPlayerMovement.get_current_node_id() == dest, "B: next turn the convoy can move again")
	CampaignPlayerMovement.order_move(home)

	# The one-hop primitive is unchanged and stays unlimited (internal callers).
	var p1 := CampaignPlayerMovement.move_player_to_node(dest)
	var p2 := CampaignPlayerMovement.move_player_to_node(home)
	_check(bool(p1.get("ok", false)) and bool(p2.get("ok", false)), "B: move_player_to_node itself is not limited")


func _test_detachment_order() -> void:
	var home := str(CampaignPlayerForce.get_detachment(GARRISON).get("node_id", ""))
	var far := _far_from(home)
	var r_far := CampaignPlayerForceAction.order_move(GARRISON, far)
	_check(str(r_far.get("reason")) == "no_route" and CampaignPlayerForceAction.get_moves_left(GARRISON) == 1, "C: a far block is refused as no_route and spends nothing")
	var r_same := CampaignPlayerForceAction.order_move(GARRISON, home)
	_check(str(r_same.get("reason")) == "same_node" and CampaignPlayerForceAction.get_moves_left(GARRISON) == 1, "C: an order to its own block is refused and spends nothing")
	var r_missing := CampaignPlayerForceAction.order_move("player_force_missing", home)
	_check(str(r_missing.get("reason")) == "unknown_detachment", "C: an unknown detachment is refused")

	var dest := str(_neighbours(home)[0])
	var r1 := CampaignPlayerForceAction.order_move(GARRISON, dest)
	_check(bool(r1.get("ok", false)) and str(r1.get("reason")) == "detachment_moved", "C: the first hop this turn moves the squad")
	_check(str(CampaignPlayerForce.get_detachment(GARRISON).get("node_id", "")) == dest, "C: the squad is on its new block")
	var r2 := CampaignPlayerForceAction.order_move(GARRISON, home)
	_check(str(r2.get("reason")) == "already_moved_this_turn" and str(CampaignPlayerForce.get_detachment(GARRISON).get("node_id", "")) == dest, "C: a second hop in the same turn is refused and the squad stays")
	_check(CampaignMoveLedger.can_move(CONVOY), "C: moving a squad does not spend the convoy's move")

	CampaignPlayerForce.set_state(GARRISON, CampaignPlayerForce.ForceState.DISABLED)
	CampaignTurnExecutive.advance_campaign_turn("ledger_test")
	var r_dis := CampaignPlayerForceAction.order_move(GARRISON, home)
	_check(str(r_dis.get("reason")) == "detachment_not_active" and CampaignPlayerForceAction.get_moves_left(GARRISON) == 1, "C: a disabled squad is refused and keeps its move")
	CampaignPlayerForce.set_state(GARRISON, CampaignPlayerForce.ForceState.ACTIVE)
	var r3 := CampaignPlayerForceAction.order_move(GARRISON, home)
	_check(bool(r3.get("ok", false)), "C: next turn the squad can move again")

	var p1 := CampaignPlayerForceAction.move_player_detachment(GARRISON, dest)
	var p2 := CampaignPlayerForceAction.move_player_detachment(GARRISON, home)
	_check(bool(p1.get("ok", false)) and bool(p2.get("ok", false)), "C: move_player_detachment itself is not limited")


func _test_no_cost() -> void:
	var credits := int(GlobalData.currency.credits)
	var supply := CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY)
	var fuel := float(GlobalData.fuel.convoy_fuel)
	var mp := int(GlobalData.board.board_mp)
	CampaignPlayerMovement.order_move(str(_neighbours("blk_01")[0]))
	CampaignPlayerForceAction.order_move(GARRISON, str(_neighbours("blk_01")[-1]))
	_check(int(GlobalData.currency.credits) == credits, "D: moving costs no credits")
	_check(CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY) == supply, "D: moving costs no supply")
	_check(is_equal_approx(float(GlobalData.fuel.convoy_fuel), fuel), "D: moving costs no convoy fuel")
	_check(int(GlobalData.board.board_mp) == mp, "D: moving costs no board MP")
	_check(CampaignTurnExecutive.get_turn() == 0, "D: moving never advances the turn")


func _test_persistence_and_reset() -> void:
	var dest := str(_neighbours("blk_01")[0])
	CampaignPlayerForceAction.order_move(GARRISON, dest)
	_check(SaveGameIO.save_run(), "E: save succeeds")
	var data = JSON.parse_string(FileAccess.get_file_as_string(GlobalData.SAVE_PATH))
	_check(data is Dictionary and (data as Dictionary).has("campaign_move_ledger"), "E: the save holds campaign_move_ledger")
	CampaignMoveLedger.clear()
	_check(CampaignPlayerForceAction.get_moves_left(GARRISON) == 1, "E: (cleared in memory)")
	_check(SaveGameIO.load_run(), "E: load succeeds")
	_check(CampaignPlayerForceAction.get_moves_left(GARRISON) == 0, "E: after load the squad is still spent this turn (no save-scum free move)")
	_check(CampaignMoveLedger.can_move(CONVOY), "E: after load the convoy keeps its unused move")

	var legacy: Dictionary = (data as Dictionary).duplicate(true)
	legacy.erase("campaign_move_ledger")
	SaveGameIO.restore_from_dict(legacy)
	_check(CampaignMoveLedger.get_spent_ids().is_empty(), "E: an old save without the key loads with every unit free")

	CampaignPlayerForceAction.order_move(GARRISON, "blk_01")
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	_check(CampaignMoveLedger.get_spent_ids().is_empty(), "E: starting a new run clears the ledger")


func _test_ui_uses_orders() -> void:
	var dir := DirAccess.open("res://scripts/ui")
	var offenders: Array = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.get_extension() == "gd":
			var code := _code_of("res://scripts/ui/" + entry)
			if code.contains("move_player_to_node(") or code.contains("move_player_detachment("):
				offenders.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	_check(offenders.is_empty(), "F: no player UI script calls the unlimited move primitives (found: %s)" % str(offenders))
	_check(_code_of("res://scripts/ui/campaign_node_map.gd").contains("CampaignPlayerMovement.order_move("), "F: the map's TRAVEL uses the convoy order")
	_check(_code_of("res://scripts/ui/campaign_player_force_panel.gd").contains("CampaignPlayerForceAction.order_move("), "F: the panel's MOVE uses the detachment order")


func _code_of(path: String) -> String:
	var kept: PackedStringArray = []
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var cut := line.find("#")
		kept.append(line if cut == -1 else line.substr(0, cut))
	return "\n".join(kept)
