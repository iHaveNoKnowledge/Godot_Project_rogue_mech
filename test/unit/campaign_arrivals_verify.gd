extends Node
## ARRIVALS VERIFY (squad tokens step 3: Outland squads enter on a set turn).
##
## User decision 2026-12-02: a small system may create NPC squads during play
## for scheduled arrivals. Proves, on the canonical block_frontier:
## A. Start: Outland has no squad; the schedule holds two arrivals (turn 3 at
##    blk_03, turn 6 at blk_10), all valid against the real map.
## B. END TURN: nothing arrives before its turn; on turn 3 and 6 exactly one
##    Outland squad (2 units, 20 strength, ACTIVE) appears on its block, the
##    turn receipt and the turn report say so, and nothing arrives twice.
## C. A counter-only turn (no day boundary) never brings an arrival.
## D. The new squad is an NPC token on the map (not pickable).
## E. Save/load mid-schedule keeps arrived squads and the rest of the schedule.
## F. load_schedule rejects bad specs; a refused registration is dropped.
## G. The scenario validator checks arrival specs.
## H. A new run clears the schedule; the turn calls the owner at one site.

const CampaignArrivals = preload("res://scripts/systems/campaign_arrivals.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignSquadTokens = preload("res://scripts/ui/campaign_squad_tokens.gd")
const CampaignNodeMapScene = preload("res://scenes/ui/campaign_node_map.tscn")
const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignForce = preload("res://scripts/systems/campaign_force.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const SaveGameIO = preload("res://scripts/systems/save_game_io.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const ScenarioSchemaValidator = preload("res://scripts/systems/scenario_schema_validator.gd")

const NORTH := "force_s1_outland_raiders_north"
const SOUTH := "force_s1_outland_raiders_south"

var _fails := 0
var _checks := 0
var _save_backup := ""
var _had_save := false


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("ARRIVALS OK: " + name)
	else:
		_fails += 1
		printerr("ARRIVALS FAIL: " + name)


func _ready() -> void:
	_had_save = FileAccess.file_exists(GlobalData.SAVE_PATH)
	if _had_save:
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame

	_start()
	_test_start_state()
	await _test_turns_and_map()
	_start()
	_test_counter_only_turn()
	_start()
	_test_save_load()
	_start()
	_test_bad_specs()
	_test_validator()
	_test_reset_and_guard()

	RunStartSystem._clear_campaign_runtime_state()
	FactionSystem.set_player_faction("federation")
	if _had_save:
		var f := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_save_backup)
			f.close()
	elif FileAccess.file_exists(GlobalData.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GlobalData.SAVE_PATH))

	print("CAMPAIGN_ARRIVALS_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_ARRIVALS_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_ARRIVALS_TESTS_PASSED")
		get_tree().quit(0)


func _start() -> void:
	var res := RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	_check(bool(res.get("ok", false)), "block_frontier starts")


func _outland() -> Array:
	var out: Array = []
	for f in CampaignForce.get_forces():
		if str(f.get("faction", "")) == "outland":
			out.append(f)
	return out


func _test_start_state() -> void:
	_check(_outland().is_empty(), "A: Outland starts with no squad")
	var pending := CampaignArrivals.get_pending()
	_check(pending.size() == 2, "A: two arrivals are scheduled")
	if pending.size() == 2:
		_check(int(pending[0]["turn"]) == 3 and str(pending[0]["node_id"]) == "blk_03" and str(pending[0]["force_id"]) == NORTH, "A: first arrival is turn 3 at blk_03")
		_check(int(pending[1]["turn"]) == 6 and str(pending[1]["node_id"]) == "blk_10" and str(pending[1]["force_id"]) == SOUTH, "A: second arrival is turn 6 at blk_10")
		_check(str(pending[0]["faction"]) == "outland" and str(pending[1]["faction"]) == "outland", "A: both arrivals are Outland")


func _test_turns_and_map() -> void:
	var map = CampaignNodeMapScene.instantiate()
	add_child(map)
	map.size = Vector2(1900, 1000)
	await get_tree().process_frame

	var r1: Dictionary = map.advance_turn()
	var r2: Dictionary = map.advance_turn()
	_check(_outland().is_empty(), "B: nothing arrives on turns 1 and 2")
	_check(Array(r1.get("arrivals", {}).get("arrived", [])).is_empty() and Array(r2.get("arrivals", {}).get("arrived", [])).is_empty(), "B: turn 1 and 2 receipts report no arrival")

	var r3: Dictionary = map.advance_turn()
	var arrived3: Array = r3.get("arrivals", {}).get("arrived", [])
	_check(arrived3.size() == 1 and str(arrived3[0]["force_id"]) == NORTH, "B: turn 3 brings exactly the north squad")
	var north := CampaignForce.get_force(NORTH)
	_check(str(north.get("node_id")) == "blk_03" and str(north.get("faction")) == "outland", "B: the north squad is Outland on blk_03")
	_check(int(north.get("unit_count", 0)) == 2 and int(north.get("strength", 0)) == 20 and CampaignForce.is_active(NORTH), "B: it has 2 units, 20 strength and is active")
	var lines: Array = map.build_turn_consequence_lines(r3)
	_check(lines.has("Outland squad (2 units) entered the map at blk_03."), "B: the turn report says the Outland squad entered at blk_03")
	_check(map._turn_status_label.text.contains("entered the map at blk_03"), "B: the turn status shows it to the player")
	_check(CampaignArrivals.get_pending().size() == 1, "B: one arrival is still pending")

	# D. The arrived squad is an NPC token on its block and cannot be picked.
	var tok := {}
	for t in map.get_squad_tokens():
		if str(t["id"]) == NORTH:
			tok = t
	_check(str(tok.get("kind", "")) == CampaignSquadTokens.KIND_NPC and str(tok.get("node_id", "")) == "blk_03", "D: the Outland squad is drawn as an NPC token on blk_03")
	_check(tok.get("color", Color.BLACK) == CampaignSquadTokens.color_for_faction("outland"), "D: the token has the Outland colour")
	if not tok.is_empty():
		var click: Dictionary = map.handle_map_click(tok["position"])
		_check(str(click.get("action")) == "selected" and map.get_picked_token_id() == "", "D: clicking the Outland token selects its block, never picks it")

	map.advance_turn()
	map.advance_turn()
	_check(_outland().size() == 1, "B: nothing new arrives on turns 4 and 5")
	var r6: Dictionary = map.advance_turn()
	var arrived6: Array = r6.get("arrivals", {}).get("arrived", [])
	_check(arrived6.size() == 1 and str(arrived6[0]["force_id"]) == SOUTH, "B: turn 6 brings exactly the south squad")
	_check(str(CampaignForce.get_force(SOUTH).get("node_id")) == "blk_10", "B: the south squad is on blk_10")
	map.advance_turn()
	map.advance_turn()
	_check(_outland().size() == 2 and CampaignArrivals.get_pending().is_empty(), "B: after turn 6 the schedule is empty and no squad arrives twice")

	map.queue_free()
	await get_tree().process_frame


func _test_counter_only_turn() -> void:
	for i in range(3):
		CampaignTurnExecutive.advance_campaign_turn("counter_only", {"day_boundary": false})
	_check(CampaignTurnExecutive.get_turn() == 3 and _outland().is_empty(), "C: a turn without a day boundary brings no arrival")
	var r := CampaignTurnExecutive.advance_campaign_turn("day", {})
	_check(Array(r.get("arrivals", {}).get("arrived", [])).size() == 1, "C: the next day-boundary turn brings the overdue squad")


func _test_save_load() -> void:
	for i in range(3):
		CampaignTurnExecutive.advance_campaign_turn("day", {})
	_check(CampaignForce.has_force(NORTH) and not CampaignForce.has_force(SOUTH), "E: after turn 3 only the north squad is on the map")
	_check(SaveGameIO.save_run(), "E: save succeeds")
	var data = JSON.parse_string(FileAccess.get_file_as_string(GlobalData.SAVE_PATH))
	_check(data is Dictionary and (data as Dictionary).has("campaign_arrivals"), "E: the save holds campaign_arrivals")
	CampaignArrivals.clear()
	CampaignForce.clear()
	_check(SaveGameIO.load_run(), "E: load succeeds")
	_check(CampaignForce.has_force(NORTH), "E: the arrived squad is still on the map after load")
	var pending := CampaignArrivals.get_pending()
	_check(pending.size() == 1 and str(pending[0]["force_id"]) == SOUTH, "E: the rest of the schedule survives the load")
	for i in range(3):
		CampaignTurnExecutive.advance_campaign_turn("day", {})
	_check(_outland().size() == 2 and CampaignForce.has_force(SOUTH), "E: the south squad still arrives on turn 6 after a load")

	var legacy: Dictionary = (data as Dictionary).duplicate(true)
	legacy.erase("campaign_arrivals")
	SaveGameIO.restore_from_dict(legacy)
	_check(CampaignArrivals.get_pending().is_empty(), "E: an old save without the key loads an empty schedule")


func _test_bad_specs() -> void:
	var good := {"slug": "ok_one", "turn": 2, "faction": "outland", "force_type": "PATROL",
		"node_id": "blk_05", "unit_count": 1, "strength": 5}
	var specs: Array = [
		good,
		_with(good, {"slug": "ok_one"}),
		_with(good, {"slug": ""}),
		_with(good, {"slug": "t0", "turn": 0}),
		_with(good, {"slug": "tf", "turn": 2.5}),
		_with(good, {"slug": "nf", "faction": "nobody"}),
		_with(good, {"slug": "nn", "node_id": "blk_99"}),
		_with(good, {"slug": "nt", "force_type": "TANK"}),
		_with(good, {"slug": "nu", "unit_count": 0}),
		_with(good, {"slug": "ns", "strength": -1}),
		"not a dictionary",
	]
	var res := CampaignArrivals.load_schedule(specs, 1)
	_check(res["accepted"] == ["force_s1_ok_one"], "F: only the valid spec is accepted")
	var reasons: Array = []
	for r in res["rejected"]:
		reasons.append(str(r["reason"]))
	_check(reasons == ["duplicate_slug", "missing_slug", "invalid_turn", "invalid_turn", "invalid_faction",
		"unknown_node", "invalid_force_type", "invalid_unit_count", "invalid_strength", "not_a_dictionary"],
		"F: each bad spec is rejected with its reason (%s)" % str(reasons))

	# The id is already taken by a different squad: refused, reported, dropped.
	CampaignForce.register_force("force_s1_ok_one", "PATROL", "zeon", "blk_05", "", 3, 9)
	var out := CampaignArrivals.process_turn(5)
	_check(Array(out["arrived"]).is_empty() and Array(out["failed"]).size() == 1, "F: a refused registration is reported as failed")
	_check(CampaignArrivals.get_pending().is_empty() and str(CampaignForce.get_force("force_s1_ok_one").get("faction")) == "zeon", "F: it is dropped, and the existing squad is untouched")
	var again := CampaignArrivals.process_turn(6)
	_check(Array(again["arrived"]).is_empty() and Array(again["failed"]).is_empty(), "F: a processed turn does nothing the second time")


func _test_validator() -> void:
	var base: Resource = load("res://resources/data/scenarios/block_frontier.tres")
	_check(bool(ScenarioSchemaValidator.validate_scenario(base).get("valid", false)), "G: block_frontier with its arrivals is valid")
	var cases := {
		"INVALID_ARRIVAL_TURN": {"turn": 0},
		"DUPLICATE_FORCE_SLUG": {"slug": "zeon_vanguard"},
		"FORBIDDEN_RUNTIME_FIELD": {"base_id": "base_x"},
		"DANGLING_NODE_REFERENCE": {"node_id": "blk_99"},
		"INVALID_FACTION_ID": {"faction": "nobody"},
	}
	for code in cases:
		var scn: Resource = base.duplicate(true)
		var specs: Array = scn.scheduled_arrival_specs.duplicate(true)
		specs[0] = _with(specs[0], cases[code])
		scn.scheduled_arrival_specs = specs
		var res := ScenarioSchemaValidator.validate_scenario(scn)
		var codes: Array = []
		for e in res.get("errors", []):
			codes.append(str(e.get("code", "")))
		_check(not bool(res.get("valid", true)) and codes.has(code), "G: the validator reports %s" % code)


func _test_reset_and_guard() -> void:
	_start()
	_check(CampaignArrivals.get_pending().size() == 2, "H: a fresh run reloads the schedule")
	RunStartSystem._clear_campaign_runtime_state()
	_check(CampaignArrivals.get_pending().is_empty(), "H: clearing the campaign empties the schedule")
	var code := FileAccess.get_file_as_string("res://scripts/systems/campaign_turn_executive.gd")
	_check(code.count("CampaignArrivals.process_turn(") == 1, "H: the turn calls the arrivals owner at exactly one site")
	_check(not code.contains("register_force("), "H: the turn itself never registers a squad")


func _with(spec: Dictionary, changes: Dictionary) -> Dictionary:
	var out := spec.duplicate(true)
	for k in changes:
		out[k] = changes[k]
	return out
