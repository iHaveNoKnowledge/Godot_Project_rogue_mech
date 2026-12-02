extends Node
## PILOT ACTION POINTS VERIFY (ADR 0004).
##
## A. Budget: 4 points per turn, costs from the balance file, a new turn
##    restores the full budget with no turn hook.
## B. run_order: refuses with no_action_points, charges only on success.
## C. Convoy move order: each hop costs a point; the 5th hop in a turn is
##    refused; bad destinations keep their own reason and cost nothing.
## D. Map orders: dispatch_order pays; dispatch_intent stays unlimited.
## E. Save/load keeps the current turn's spend; a stale turn loads as unspent.
## F. Guard: no UI script calls the unlimited dispatcher directly.

const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("PILOT_POINTS OK: " + name)
	else:
		_fails += 1
		printerr("PILOT_POINTS FAIL: " + name)


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	var res := RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	_check(bool(res.get("ok", false)), "block_frontier starts")

	_test_a_budget()
	_test_b_run_order()
	_test_c_convoy_moves()
	_test_d_map_orders()
	_test_e_save_load()
	_test_f_ui_guard()

	if _save_backup != "":
		var f := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_save_backup)
			f.close()
	print("PILOT_POINTS_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _test_a_budget() -> void:
	CampaignPilotPoints.clear()
	_check(CampaignPilotPoints.points_per_turn() == 4, "A: the pilot gets 4 points per turn")
	_check(CampaignPilotPoints.points_left() == 4, "A: a fresh run starts with 4 points")
	for action in ["move", "investigate", "claim", "start_turf_war", "attack", "capture", "defend", "resupply", "trade", "send_mecha"]:
		_check(CampaignPilotPoints.cost_of(action) == 1, "A: %s costs 1 point" % action)
	_check(CampaignPilotPoints.cost_of("recover") == 0, "A: an unlisted order is free")
	_check(bool(CampaignPilotPoints.spend("investigate").get("ok", false)), "A: a point can be spent")
	_check(CampaignPilotPoints.points_left() == 3, "A: 3 points are left")
	CampaignTurnExecutive.advance_campaign_turn("pilot_points_test")
	_check(CampaignPilotPoints.points_left() == 4, "A: a new turn restores all 4 points")


func _test_b_run_order() -> void:
	CampaignPilotPoints.clear()
	var calls := [0]
	var ok_order := func() -> Dictionary:
		calls[0] += 1
		return {"ok": true, "reason": "done"}
	var bad_order := func() -> Dictionary:
		calls[0] += 1
		return {"ok": false, "reason": "refused_by_domain"}
	var r := CampaignPilotPoints.run_order("trade", bad_order)
	_check(not bool(r.get("ok", true)) and str(r.get("reason")) == "refused_by_domain", "B: a failed order keeps its own reason")
	_check(CampaignPilotPoints.points_left() == 4, "B: a failed order costs nothing")
	for i in range(4):
		CampaignPilotPoints.run_order("trade", ok_order)
	_check(CampaignPilotPoints.points_left() == 0, "B: four paid orders use all 4 points")
	var before: int = calls[0]
	r = CampaignPilotPoints.run_order("trade", ok_order)
	_check(str(r.get("reason")) == "no_action_points" and calls[0] == before, "B: at 0 points the order is refused and never runs")
	r = CampaignPilotPoints.run_order("recover", ok_order)
	_check(bool(r.get("ok", false)), "B: a free order still runs at 0 points")
	CampaignTurnExecutive.advance_campaign_turn("pilot_points_test")


func _test_c_convoy_moves() -> void:
	CampaignPilotPoints.clear()
	var start := CampaignPlayerMovement.get_current_node_id()
	_check(start == "blk_01", "C: the convoy starts on blk_01")
	var r := CampaignPlayerMovement.order_move("blk_24")
	_check(str(r.get("reason")) == "no_route" and CampaignPilotPoints.points_left() == 4, "C: a move with no route keeps its reason and costs nothing")
	# Walk back and forth between two neighbours: four hops in one turn.
	var nbr := "blk_05"
	var hops := 0
	for i in range(4):
		var dest := nbr if i % 2 == 0 else start
		if bool(CampaignPlayerMovement.order_move(dest).get("ok", false)):
			hops += 1
	_check(hops == 4, "C: the convoy can make 4 hops in one turn")
	_check(CampaignPilotPoints.points_left() == 0, "C: four hops use all 4 points")
	r = CampaignPlayerMovement.order_move(nbr)
	_check(not bool(r.get("ok", true)) and str(r.get("reason")) == "no_action_points", "C: the 5th hop is refused (no_action_points)")
	_check(CampaignPlayerMovement.get_current_node_id() == start, "C: the refused hop does not move the convoy")
	CampaignTurnExecutive.advance_campaign_turn("pilot_points_test")
	_check(bool(CampaignPlayerMovement.order_move(nbr).get("ok", false)), "C: after END TURN the convoy moves again")
	CampaignPlayerMovement.order_move(start)


func _test_d_map_orders() -> void:
	CampaignPilotPoints.clear()
	var node := CampaignPlayerMovement.get_current_node_id()
	var intent := CampaignPlayerDispatch.create_intent("investigate", node)
	var r := CampaignPlayerDispatch.dispatch_order(intent)
	_check(bool(r.get("ok", false)), "D: INVESTIGATE as an order succeeds")
	_check(CampaignPilotPoints.points_left() == 3, "D: INVESTIGATE costs 1 point")
	var bad := CampaignPlayerDispatch.dispatch_order(CampaignPlayerDispatch.create_intent("investigate", "blk_24"))
	_check(str(bad.get("reason")) == "player_not_at_node" and CampaignPilotPoints.points_left() == 3, "D: an invalid order keeps its reason and costs nothing")
	for i in range(3):
		CampaignPlayerDispatch.dispatch_order(intent)
	_check(CampaignPilotPoints.points_left() == 0, "D: orders use up the points")
	r = CampaignPlayerDispatch.dispatch_order(intent)
	_check(str(r.get("reason")) == "no_action_points", "D: at 0 points the order is refused")
	r = CampaignPlayerDispatch.dispatch_intent(intent)
	_check(bool(r.get("ok", false)), "D: the unlimited dispatch_intent still works for internal callers")
	CampaignTurnExecutive.advance_campaign_turn("pilot_points_test")


func _test_e_save_load() -> void:
	CampaignPilotPoints.clear()
	CampaignPilotPoints.spend("move")
	CampaignPilotPoints.spend("move")
	var data := CampaignPilotPoints.serialize()
	_check(int(data.get("spent", -1)) == 2 and int(data.get("turn", -1)) == CampaignTurnExecutive.get_turn(), "E: the current turn's spend is saved")
	CampaignPilotPoints.clear()
	CampaignPilotPoints.deserialize(data)
	_check(CampaignPilotPoints.points_left() == 2, "E: loading restores the spend (2 points left)")
	CampaignPilotPoints.deserialize({"turn": CampaignTurnExecutive.get_turn() - 1, "spent": 4})
	_check(CampaignPilotPoints.points_left() == 4, "E: a spend from an old turn loads as a full budget")
	CampaignPilotPoints.deserialize({"turn": "x", "spent": 2})
	_check(CampaignPilotPoints.points_left() == 4, "E: a malformed save loads as a full budget")
	CampaignPilotPoints.deserialize({"turn": float(CampaignTurnExecutive.get_turn()), "spent": 3.0})
	_check(CampaignPilotPoints.points_left() == 1, "E: JSON floats load correctly")
	CampaignPilotPoints.clear()


func _test_f_ui_guard() -> void:
	var offenders: Array = []
	var dir := DirAccess.open("res://scripts/ui")
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.get_extension() == "gd":
			var code := FileAccess.get_file_as_string("res://scripts/ui/" + entry)
			if code.contains("dispatch_intent("):
				offenders.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	_check(offenders.is_empty(), "F: no UI script calls the unlimited dispatch_intent (offenders: %s)" % str(offenders))
