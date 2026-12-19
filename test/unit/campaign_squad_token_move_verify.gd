extends Node
## SQUAD TOKEN MOVE VERIFY (block map, squad tokens step 2: click to move).
##
## Proves through the real node map scene on the canonical block_frontier:
## 1. Clicking your squad picks it (and selects it in the detachment panel);
##    clicking it again drops it; a right click drops it.
## 2. A picked squad can move only to blocks one route away; a far block is
##    refused (the click just selects that block) and nothing moves.
## 3. Clicking a green block moves the squad there through the existing
##    detachment action; its token follows; the pick is cleared.
##    One move per unit per turn: the squad is then spent (greyed out, no
##    green blocks, the order refuses) until END TURN frees it again.
## 4. The convoy marker works the same way and travels through travel_to_node,
##    also once per turn.
## 5. Clicking a Zeon token never picks it.
## 6. A move from the detachment panel's own buttons notifies the map.
## 7. With a squad picked, the sidebar still fits without horizontal scroll.

const CampaignSquadTokens = preload("res://scripts/ui/campaign_squad_tokens.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignNodeMapScene = preload("res://scenes/ui/campaign_node_map.tscn")
const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignForce = preload("res://scripts/systems/campaign_force.gd")
const CampaignPlayerMovement = preload("res://scripts/systems/campaign_player_movement.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const CampaignPlayerForceAction = preload("res://scripts/systems/campaign_player_force_action.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")

const GARRISON := "player_force_home_garrison"

var _fails := 0
var _checks := 0
var _save_backup := ""
var _refreshed := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("TOKEN_MOVE OK: " + name)
	else:
		_fails += 1
		printerr("TOKEN_MOVE FAIL: " + name)


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	var res := RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	_check(bool(res.get("ok", false)), "block_frontier starts")
	_check(CampaignPlayerForce.get_detachment(GARRISON).get("node_id", "") == "blk_01", "the player squad starts on blk_01")

	var map = CampaignNodeMapScene.instantiate()
	add_child(map)
	map.size = Vector2(1900, 1000)
	await get_tree().process_frame
	await get_tree().process_frame

	_test_pick_and_drop(map)
	_test_far_block_refused(map)
	_test_move_squad(map)
	_test_convoy(map)
	_test_enemy_token(map)
	_test_panel_notifies(map)

	# Picking a squad fills the detachment panel; the sidebar must still fit
	# (a long header and territory line used to force a horizontal scrollbar).
	# blk_01 is federation-controlled, which gives the longest territory line.
	map.pick_token(GARRISON)
	map.select_node("blk_01")
	await get_tree().process_frame
	await get_tree().process_frame
	var panel: Control = map._player_force_panel
	var side: Control = panel.get_parent()
	var scroll: Control = side.get_parent()
	_check(side.get_combined_minimum_size().x <= scroll.size.x, "with a squad picked the sidebar fits its scroll area (no horizontal scroll)")
	var panel_root: Control = panel.get_node("PlayerForceRoot")
	_check(panel_root.get_combined_minimum_size().x <= panel.size.x, "the detachment panel content fits its width (no clipped header)")

	map.queue_free()
	await get_tree().process_frame
	RunStartSystem._clear_campaign_runtime_state()
	FactionSystem.set_player_faction("federation")
	if _save_backup != "":
		var f := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_save_backup)
			f.close()

	print("CAMPAIGN_SQUAD_TOKEN_MOVE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_SQUAD_TOKEN_MOVE_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_SQUAD_TOKEN_MOVE_TESTS_PASSED")
		get_tree().quit(0)


func _token_pos(map, token_id: String) -> Vector2:
	for t in map.get_squad_tokens():
		if str(t["id"]) == token_id:
			return t["position"]
	return Vector2(-100, -100)


func _node_pos(node_id: String) -> Vector2:
	return CampaignNodeRegistry.get_node(node_id).get("map_position", Vector2.ZERO)


func _click(map, pos: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = pos
	map._on_map_canvas_gui_input(ev)


func _neighbours(node_id: String) -> Array:
	var out: Array = []
	for n in CampaignNodeRegistry.get_connected_node_ids(node_id):
		out.append(str(n))
	out.sort()
	return out


func _test_pick_and_drop(map) -> void:
	var r: Dictionary = map.handle_map_click(_token_pos(map, GARRISON))
	_check(str(r.get("action")) == "picked" and map.get_picked_token_id() == GARRISON, "clicking your squad picks it")
	_check(map._player_force_panel.get_selected_detachment() == GARRISON, "picking a squad selects it in the detachment panel")
	_check(map.get_move_targets() == _neighbours("blk_01"), "the move targets are exactly the blocks one route away")
	_check(not map.get_move_targets().has("blk_24"), "a far block is not a move target")
	r = map.handle_map_click(_token_pos(map, GARRISON))
	_check(str(r.get("action")) == "unpicked" and map.get_picked_token_id() == "", "clicking the picked squad again drops it")
	map.handle_map_click(_token_pos(map, GARRISON))
	_click(map, Vector2(5, 5), MOUSE_BUTTON_RIGHT)
	_check(map.get_picked_token_id() == "", "a right click drops the pick")
	_check(map.get_move_targets().is_empty(), "with nothing picked there are no move targets")


func _test_far_block_refused(map) -> void:
	map.handle_map_click(_token_pos(map, GARRISON))
	var r: Dictionary = map.handle_map_click(_node_pos("blk_24"))
	_check(str(r.get("action")) == "selected" and str(r.get("block_id")) == "blk_24", "a click on a far block just selects it")
	_check(CampaignPlayerForce.get_detachment(GARRISON).get("node_id", "") == "blk_01", "the squad did not move to a far block")
	_check(map.get_picked_token_id() == "", "the pick is dropped after clicking a non-target block")


func _test_move_squad(map) -> void:
	var dest := str(_neighbours("blk_01")[0])
	_click(map, _token_pos(map, GARRISON))
	_click(map, _node_pos(dest))
	_check(str(CampaignPlayerForce.get_detachment(GARRISON).get("node_id", "")) == dest, "clicking a green block moves the squad there (%s)" % dest)
	_check(map.get_picked_token_id() == "", "the pick clears after a move")
	_check(_token_pos(map, GARRISON).is_equal_approx(_node_pos(dest)), "the squad token is now drawn on its new block")
	_check(str(map._selected_block_id) == dest, "the destination block is selected after the move")
	_check(CampaignPlayerMovement.get_current_node_id() == "blk_01", "moving a squad does not move the convoy")
	var receipt: Dictionary = map._player_force_panel.get_last_result()
	_check(str(receipt.get("reason")) == "detachment_moved", "the move went through CampaignPlayerForceAction (detachment_moved)")

	# One move per turn: the squad that just moved is spent until END TURN.
	_check(_token_spent(map, GARRISON), "the squad that moved is marked spent (drawn greyed out)")
	var again: Dictionary = map.handle_map_click(_token_pos(map, GARRISON))
	_check(str(again.get("action")) == "picked" and int(again.get("moves_left", -1)) == 0, "a spent squad can still be picked (it has 0 moves left)")
	_check(map.get_move_targets().is_empty(), "a spent squad has no green blocks")
	_check(map._feedback_label.text.contains("already moved this turn"), "picking a spent squad says it already moved this turn")
	var refused: Dictionary = map.handle_map_click(_node_pos("blk_01"))
	_check(str(refused.get("action")) == "selected" and str(CampaignPlayerForce.get_detachment(GARRISON).get("node_id", "")) == dest, "a spent squad cannot move again this turn")
	var direct: Dictionary = CampaignPlayerForceAction.order_move(GARRISON, "blk_01")
	_check(str(direct.get("reason")) == "already_moved_this_turn", "the order itself refuses a second move this turn (already_moved_this_turn)")

	map.advance_turn()
	_check(not _token_spent(map, GARRISON), "after END TURN the squad is no longer spent")
	map.handle_map_click(_token_pos(map, GARRISON))
	var back: Dictionary = map.handle_map_click(_node_pos("blk_01"))
	_check(str(back.get("action")) == "moved" and str(CampaignPlayerForce.get_detachment(GARRISON).get("node_id", "")) == "blk_01", "after END TURN the squad can move back")


func _test_convoy(map) -> void:
	var r: Dictionary = map.handle_map_click(_token_pos(map, CampaignSquadTokens.CONVOY_ID))
	_check(str(r.get("action")) == "picked" and map.get_picked_token_id() == CampaignSquadTokens.CONVOY_ID, "clicking the convoy marker picks the convoy")
	_check(map.get_move_targets() == _neighbours("blk_01"), "the convoy's targets are the blocks one route away")
	var far: Dictionary = map.handle_map_click(_node_pos("blk_24"))
	_check(str(far.get("action")) == "selected" and CampaignPlayerMovement.get_current_node_id() == "blk_01", "the convoy cannot jump to a far block")
	var dest := str(_neighbours("blk_01")[-1])
	map.handle_map_click(_token_pos(map, CampaignSquadTokens.CONVOY_ID))
	var mv: Dictionary = map.handle_map_click(_node_pos(dest))
	_check(str(mv.get("action")) == "moved" and CampaignPlayerMovement.get_current_node_id() == dest, "clicking a green block moves the convoy there (%s)" % dest)
	_check(_token_pos(map, CampaignSquadTokens.CONVOY_ID).is_equal_approx(_node_pos(dest) + CampaignSquadTokens.CONVOY_OFFSET), "the convoy marker follows the convoy")
	_check(map.get_selected_node_id() == dest, "the convoy's new block is selected")
	# ADR 0004: the convoy (the pilot) pays one action point per hop, 4 per turn.
	_check(not _token_spent(map, CampaignSquadTokens.CONVOY_ID), "after one hop the convoy still has points and is not spent")
	_check(map._header_turn_label.text.contains("PILOT AP 3/4"), "the header shows 3 of 4 pilot points left")
	for target in ["blk_01", dest, "blk_01"]:
		map.travel_to_node(target)
	_check(CampaignPlayerMovement.get_current_node_id() == "blk_01" and CampaignPilotPoints.points_left() == 0, "four hops use all 4 pilot points")
	_check(_token_spent(map, CampaignSquadTokens.CONVOY_ID), "a convoy with no points left is marked spent")
	var fifth: Dictionary = map.travel_to_node(dest)
	_check(str(fifth.get("reason")) == "no_action_points" and CampaignPlayerMovement.get_current_node_id() == "blk_01", "a fifth hop in one turn is refused")
	_check(map._feedback_label.text.contains("no action points"), "the refused travel says the pilot has no action points left")
	map.handle_map_click(_token_pos(map, CampaignSquadTokens.CONVOY_ID))
	_check(map.get_move_targets().is_empty(), "a convoy with no points left shows no green blocks")
	map.cancel_token_pick()


func _test_enemy_token(map) -> void:
	var zeon_id := ""
	for f in CampaignForce.get_forces():
		if str(f.get("faction")) == "zeon":
			zeon_id = str(f.get("id"))
	var before := JSON.stringify(CampaignForce.serialize())
	var r: Dictionary = map.handle_map_click(_token_pos(map, zeon_id))
	_check(str(r.get("action")) == "selected" and str(r.get("block_id")) == "blk_24", "clicking a zeon token selects its block, it is never picked")
	_check(map.get_picked_token_id() == "", "an enemy squad cannot be picked")
	_check(JSON.stringify(CampaignForce.serialize()) == before, "clicking an enemy token changes no NPC squad")


func _test_panel_notifies(map) -> void:
	map.advance_turn() # the garrison moved last turn; give it a fresh move
	_check(CampaignTurnExecutive.get_turn() == 2 and map._turn_label.text == "Turn: 2", "the sidebar turn line follows the campaign turn (was stuck on Turn: 1)")
	map._player_force_panel.refreshed.connect(func() -> void: _refreshed += 1)
	var panel = map._player_force_panel
	panel.select_detachment(GARRISON)
	var dest := str(panel.get_destinations()[0])
	_refreshed = 0
	panel.select_destination(dest)
	var r: Dictionary = panel.execute_move()
	_check(bool(r.get("ok", false)) and _refreshed > 0, "a move from the panel's own button notifies the map (refreshed)")
	_check(_token_pos(map, GARRISON).is_equal_approx(_node_pos(dest)), "the token follows a move made from the panel")
	_check(panel._move_button.disabled and panel._info_label.text.contains("moved this turn"), "after its move the panel disables MOVE and says the squad moved this turn")
	panel.select_destination(str(panel.get_destinations()[0]))
	var r2: Dictionary = panel.execute_move()
	_check(str(r2.get("reason")) == "already_moved_this_turn", "the panel cannot move the same squad twice in one turn")


func _token_spent(map, token_id: String) -> bool:
	for t in map.get_squad_tokens():
		if str(t["id"]) == token_id:
			return bool(t.get("spent", false))
	return false
