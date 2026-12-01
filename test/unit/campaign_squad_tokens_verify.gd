extends Node
## SQUAD TOKENS VERIFY (block map, squad tokens step 1: show).
##
## Proves:
## A. CampaignSquadTokens.build_tokens is a pure, stable layout: only ACTIVE
##    squads on known nodes become tokens; player squads use the player
##    faction colour, NPC squads their own; squads sharing a block sit side by
##    side without overlapping; the convoy marker sits above its block; clicks
##    resolve to the right token; inputs are never changed.
## B. The canonical block_frontier start gives one squad per side (player
##    garrison on blk_01, zeon squad on blk_24, no outland squad).
## C. The real node map: block nodes get no old button, squads appear as
##    tokens at their block centre, and block / node selection stay together.

const CampaignSquadTokens = preload("res://scripts/ui/campaign_squad_tokens.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignNodeMapScene = preload("res://scenes/ui/campaign_node_map.tscn")
const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignForce = preload("res://scripts/systems/campaign_force.gd")
const CampaignPlayerMovement = preload("res://scripts/systems/campaign_player_movement.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SQUAD_TOKENS OK: " + name)
	else:
		_fails += 1
		printerr("SQUAD_TOKENS FAIL: " + name)


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	_test_pure_layout()
	_test_crowded_block()
	_test_block_start()
	await _test_node_map()
	_restore()

	print("CAMPAIGN_SQUAD_TOKENS_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_SQUAD_TOKENS_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_SQUAD_TOKENS_TESTS_PASSED")
		get_tree().quit(0)


func _restore() -> void:
	RunStartSystem._clear_campaign_runtime_state()
	FactionSystem.set_player_faction("federation")
	if _save_backup != "":
		var f := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_save_backup)
			f.close()


func _test_pure_layout() -> void:
	var positions := {"n1": Vector2(100, 100), "n2": Vector2(300, 100)}
	var detachments: Array = [
		{"id": "pd_a", "node_id": "n1", "unit_count": 2, "strength": 20, "state": 0},
		{"id": "pd_down", "node_id": "n1", "unit_count": 1, "strength": 0, "state": 1},
		{"id": "pd_lost", "node_id": "nowhere", "unit_count": 1, "strength": 5, "state": 0},
	]
	var npc: Array = [
		{"id": "f_zeon", "faction": "zeon", "node_id": "n1", "unit_count": 3, "strength": 30, "state": 0},
		{"id": "f_dead", "faction": "zeon", "node_id": "n2", "unit_count": 1, "strength": 0, "state": 2},
		{"id": "f_out", "faction": "outland", "node_id": "n2", "unit_count": 1, "strength": 10, "state": 0},
	]
	var before := JSON.stringify([positions, detachments, npc])
	var tokens := CampaignSquadTokens.build_tokens(positions, npc, detachments, "federation", "n1")
	_check(JSON.stringify([positions, detachments, npc]) == before, "build_tokens never changes its inputs")
	_check(tokens.size() == 4, "3 active squads on known nodes + 1 convoy marker = 4 tokens (got %d)" % tokens.size())
	var by_id := {}
	for t in tokens:
		by_id[str(t["id"])] = t
	_check(not by_id.has("pd_down") and not by_id.has("f_dead"), "disabled and destroyed squads get no token")
	_check(not by_id.has("pd_lost"), "a squad on an unknown node gets no token")

	var mine: Dictionary = by_id.get("pd_a", {})
	var zeon: Dictionary = by_id.get("f_zeon", {})
	var outl: Dictionary = by_id.get("f_out", {})
	_check(str(mine.get("kind")) == CampaignSquadTokens.KIND_PLAYER, "a detachment is a player token")
	_check(mine.get("color") == CampaignSquadTokens.color_for_faction("federation"), "a player token uses the player faction colour")
	_check(str(zeon.get("kind")) == CampaignSquadTokens.KIND_NPC and zeon.get("color") == CampaignSquadTokens.color_for_faction("zeon"), "an NPC squad uses its own faction colour")
	_check(mine.get("color") != zeon.get("color"), "player and zeon tokens are different colours")
	_check(str(zeon.get("label")) == "3", "the token label is the squad's unit count")

	var step := CampaignSquadTokens.RADIUS * 2.0 + CampaignSquadTokens.GAP
	var mp: Vector2 = mine.get("position", Vector2.ZERO)
	var zp: Vector2 = zeon.get("position", Vector2.ZERO)
	_check(mp.is_equal_approx(Vector2(100 - step * 0.5, 100)) and zp.is_equal_approx(Vector2(100 + step * 0.5, 100)), "two squads on a block sit side by side, centred, player first")
	_check(mp.distance_to(zp) >= CampaignSquadTokens.RADIUS * 2.0, "tokens on the same block do not overlap")
	_check((outl.get("position", Vector2.ZERO) as Vector2).is_equal_approx(Vector2(300, 100)), "a lone squad sits on its block centre")

	var convoy: Dictionary = by_id.get("convoy", {})
	_check(str(convoy.get("kind")) == CampaignSquadTokens.KIND_CONVOY and (convoy.get("position", Vector2.ZERO) as Vector2).is_equal_approx(Vector2(100, 100) + CampaignSquadTokens.CONVOY_OFFSET), "the convoy marker sits above the player's block")

	_check(str(CampaignSquadTokens.token_at(zp + Vector2(4, -3), tokens).get("id", "")) == "f_zeon", "a click inside a token finds that token")
	_check(CampaignSquadTokens.token_at(Vector2(200, 300), tokens).is_empty(), "a click on empty ground finds no token")
	_check(CampaignSquadTokens.tokens_on_node(tokens, "n1").size() == 2, "tokens_on_node lists the squads on a block (convoy excluded)")

	var only_convoy := CampaignSquadTokens.build_tokens(positions, [], [], "federation", "n2")
	_check(only_convoy.size() == 1 and str(only_convoy[0]["kind"]) == CampaignSquadTokens.KIND_CONVOY, "with no squads only the convoy marker is shown")
	_check(CampaignSquadTokens.build_tokens(positions, [], [], "federation", "nowhere").is_empty(), "a convoy on an unknown node is not drawn")
	var again := CampaignSquadTokens.build_tokens(positions, npc, detachments, "federation", "n1")
	_check(JSON.stringify(again) == JSON.stringify(tokens), "the layout is stable between calls")


func _test_crowded_block() -> void:
	var npc: Array = []
	for i in range(6):
		npc.append({"id": "f_%d" % i, "faction": "zeon", "node_id": "n1", "unit_count": 1, "strength": 5, "state": 0})
	var tokens := CampaignSquadTokens.build_tokens({"n1": Vector2(500, 500)}, npc, [], "federation", "")
	_check(tokens.size() == 6, "six squads on one block give six tokens")
	var rows := {}
	var overlap := false
	for i in range(tokens.size()):
		var p: Vector2 = tokens[i]["position"]
		rows[p.y] = true
		for j in range(i + 1, tokens.size()):
			if p.distance_to(tokens[j]["position"]) < CampaignSquadTokens.RADIUS * 2.0:
				overlap = true
	_check(rows.size() == 2, "a crowded block wraps its tokens into two rows")
	_check(not overlap, "no two tokens on a crowded block overlap")


func _test_block_start() -> void:
	var res := RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	_check(bool(res.get("ok", false)), "the canonical block_frontier scenario starts")
	var zeon_at_24 := 0
	var outland := 0
	for f in CampaignForce.get_forces():
		if str(f.get("faction")) == "zeon" and str(f.get("node_id")) == "blk_24":
			zeon_at_24 += 1
		if str(f.get("faction")) == "outland":
			outland += 1
	_check(CampaignForce.get_forces().size() == 1 and zeon_at_24 == 1, "zeon starts with exactly one squad, on its home block blk_24")
	_check(outland == 0, "outland starts with no squad (it arrives later)")
	var garrison := CampaignPlayerForce.get_detachment(CampaignPlayerForce.START_GARRISON_ID)
	_check(str(garrison.get("node_id", "")) == "blk_01" and CampaignPlayerForce.get_detachments().size() == 1, "the player starts with one squad, on the home block blk_01")
	_check(CampaignPlayerMovement.get_current_node_id() == "blk_01", "the player's convoy starts on blk_01")


func _test_node_map() -> void:
	var map = CampaignNodeMapScene.instantiate()
	add_child(map)
	map.size = Vector2(1900, 1000)
	await get_tree().process_frame
	await get_tree().process_frame

	_check(map._map_nodes_container.get_child_count() == 0, "block nodes get no old node button")
	_check(map.get_rendered_nodes().size() == 24, "all 24 block nodes are still known to the map")

	var forces_before := JSON.stringify(CampaignForce.serialize())
	var player_before := JSON.stringify(CampaignPlayerForce.serialize())
	var tokens: Array = map.get_squad_tokens()
	_check(JSON.stringify(CampaignForce.serialize()) == forces_before and JSON.stringify(CampaignPlayerForce.serialize()) == player_before, "building tokens leaves both squad owners unchanged")
	_check(tokens.size() == 3, "the map shows 2 squad tokens + the convoy (got %d)" % tokens.size())
	var blk01: Vector2 = CampaignNodeRegistry.get_node("blk_01").get("map_position", Vector2.ZERO)
	var blk24: Vector2 = CampaignNodeRegistry.get_node("blk_24").get("map_position", Vector2.ZERO)
	var player_tok := {}
	var zeon_tok := {}
	for t in tokens:
		if str(t["kind"]) == CampaignSquadTokens.KIND_PLAYER:
			player_tok = t
		elif str(t["kind"]) == CampaignSquadTokens.KIND_NPC:
			zeon_tok = t
	_check(str(player_tok.get("node_id")) == "blk_01" and (player_tok.get("position", Vector2.ZERO) as Vector2).is_equal_approx(blk01), "the player squad token is drawn at the centre of blk_01")
	_check(str(zeon_tok.get("node_id")) == "blk_24" and (zeon_tok.get("position", Vector2.ZERO) as Vector2).is_equal_approx(blk24), "the zeon squad token is drawn at the centre of blk_24")
	_check(CampaignMapBlocks.block_at(player_tok.get("position", Vector2.ZERO), CampaignMapBlocks.get_blocks()).get("id", "") == "blk_01", "the player token lies inside its block")

	_check(map.get_selected_node_id() == "blk_01" and str(map._selected_block_id) == "blk_01", "on open the map selects the player's block and its node together")
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = blk24
	map._on_map_canvas_gui_input(ev)
	_check(str(map._selected_block_id) == "blk_24" and map.get_selected_node_id() == "blk_24", "clicking a block selects both the block and its node")
	map.select_node("blk_07")
	_check(str(map._selected_block_id) == "blk_07", "selecting a node selects its block too")

	var neighbours := CampaignNodeRegistry.get_connected_node_ids("blk_01")
	var all_reachable := not neighbours.is_empty()
	for nb in neighbours:
		if not map.is_node_reachable(str(nb)):
			all_reachable = false
	_check(all_reachable, "every block next to the convoy is reachable (outlined)")
	_check(not map.is_node_reachable("blk_24"), "a far block is not reachable")

	map.queue_free()
	await get_tree().process_frame
