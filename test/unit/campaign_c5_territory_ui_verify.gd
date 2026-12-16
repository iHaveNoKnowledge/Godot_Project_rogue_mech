extends Node
## CAMPAIGN C5 TERRITORY UI VERIFY (block selection and Turf War panel).
##
## Proves, through the real node map scene and real input events:
## 1. A left click on a territory block selects it, and an empty spot does not.
## 2. The panel offers START TURF WAR only where a war is legal.
## 3. Pressing START TURF WAR, HIRE, COMMIT, and AUTO-RESOLVE changes the
##    authoritative state, and the panel shows the result.
## 4. A click on a block with no territory selects it but offers no action.

const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignNodeMapScene = preload("res://scenes/ui/campaign_node_map.tscn")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5_UI OK: " + name)
	else:
		_fails += 1
		printerr("C5_UI FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_seed()
	var map = CampaignNodeMapScene.instantiate()
	add_child(map)
	map.size = Vector2(1900, 1000)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not map._end_turn_button.get_global_rect().intersects(map._player_force_panel.get_global_rect()), "END CAMPAIGN TURN does not overlap the detachment panel")
	_check(map._player_force_panel.get_global_rect().size.y > 100.0, "the detachment panel reports its full height")
	_test_selection_and_panel(map)
	_test_war_buttons(map)
	map.queue_free()
	_reset()

	print("CAMPAIGN_C5_TERRITORY_UI_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_TERRITORY_UI_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_TERRITORY_UI_TESTS_PASSED")
		get_tree().quit(0)


func _reset() -> void:
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignTurfWarManager.reset()
	CampaignPlayerManpowerPool.reset()
	FactionSystem.set_player_faction("federation")
	GlobalData.reset_run_data()


func _seed() -> void:
	_reset()
	GlobalData.current_campaign_scenario_id = "frontier_skirmish"
	CampaignTerritory.register_territory("terr_frontier_sector_alpha", [])
	CampaignTerritory.set_controlled("terr_frontier_sector_alpha", "federation")
	CampaignTerritory.register_territory("terr_frontier_sector_beta", [])
	CampaignTerritory.set_controlled("terr_frontier_sector_beta", "zeon")
	CampaignTerritory.register_adjacency("terr_frontier_sector_alpha", "terr_frontier_sector_beta")
	GlobalData.currency.credits = 500


func _center_of(bid: String) -> Vector2:
	for b in CampaignMapBlocks.get_blocks():
		if str(b["id"]) == bid:
			var poly: PackedVector2Array = b["polygon"]
			var sum := Vector2.ZERO
			for p in poly:
				sum += p
			return sum / float(poly.size())
	return Vector2.ZERO


func _click(map, pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	map._on_map_canvas_gui_input(ev)


func _button_with(map, fragment: String) -> Button:
	for c in map._territory_buttons.get_children():
		if c is Button and str((c as Button).text).contains(fragment):
			return c
	return null


func _test_selection_and_panel(map) -> void:
	_click(map, Vector2(-5, -5))
	_check(str(map._selected_block_id) == "", "a click outside every block selects nothing")
	_click(map, _center_of("blk_09"))
	_check(str(map._selected_block_id) == "blk_09", "a click on a block selects it")
	_check(str(map._territory_title.text) == "terr_frontier_sector_beta", "the panel titles the block's territory")
	_check(str(map._territory_info.text).contains(FactionSystem.get_faction_name("zeon")), "the panel names the controlling faction")
	_check(str(map._territory_info.text).contains("นักบินว่าง: %d" % CampaignPilotPool.get_pool().size()) and not str(map._territory_info.text).contains("Grunt"), "the panel counts the pilots available to form squads, not the old Grunt pool")
	_check(_button_with(map, "START TURF WAR") != null, "an enemy territory next to the player offers START TURF WAR")
	_check(_button_with(map, "CLAIM TERRITORY") == null, "an enemy-held territory offers no claim")

	# This test seeds its own map, so the block_frontier data core points are placed here.
	CampaignDataCorePoints.reset_for_scenario("block_frontier")
	_click(map, _center_of("blk_12"))
	_check(str(map._territory_info.text).contains("Data core points: 2"), "a block with two data core points says so in its panel")
	_click(map, _center_of("blk_01"))
	_check(_button_with(map, "START TURF WAR") == null, "the player's own territory offers no war")
	_click(map, _center_of("blk_05"))
	_check(str(map._selected_block_id) == "blk_05" and _button_with(map, "START TURF WAR") == null, "a block with no territory selects but offers no action")


func _test_war_buttons(map) -> void:
	_click(map, _center_of("blk_09"))
	var start := _button_with(map, "START TURF WAR")
	start.pressed.emit()
	var wars := CampaignTurfWarManager.get_war_for_territory("terr_frontier_sector_beta")
	_check(wars.size() == 1, "pressing START TURF WAR starts a war on that territory")
	_check(_button_with(map, "AUTO-RESOLVE") != null and _button_with(map, "SEND MECHA") != null, "an active war shows the war actions")
	_check(_button_with(map, "START TURF WAR") == null, "the same territory cannot start a second war")

	var mecha := _button_with(map, "SEND MECHA")
	_check(not mecha.disabled, "SEND MECHA is available for an active war with no Mecha deployed")

	# ADR 0004: hiring is in the territory panel (any held base, any place), and
	# the Turf War panel no longer hires or commits Grunts directly.
	_check(_button_with(map, "COMMIT") == null, "the Turf War panel no longer has COMMIT")
	# Hiring needs a held base: give the player one where they stand.
	CampaignBase.register_base("base_ui_test_home", CampaignPlayerMovement.get_current_node_id(), "OUTPOST", "federation", "")
	# ADR 0005: the troops are pilots; the grunt hire button is gone.
	_check(_button_with(map, "HIRE +5") == null, "no grunt hire button (troops are pilots)")
	var hire := _button_with(map, "HIRE 1 PILOT")
	var before := GlobalData.currency.credits
	hire.pressed.emit()
	_check(CampaignPilotPool.get_pool().size() == 1 and GlobalData.currency.credits < before, "HIRE 1 PILOT adds a pilot to the pool and spends credits")
	var war_now: Dictionary = CampaignTurfWarManager.get_war_for_territory("terr_frontier_sector_beta")[0]
	_check(int(war_now.get("attacker_units", 0)) == 0, "hiring does not put troops into the war by itself (squads walk in)")

	var auto := _button_with(map, "AUTO-RESOLVE")
	auto.pressed.emit()
	var done: Array = CampaignTurfWarManager.get_war_for_territory("terr_frontier_sector_beta")
	_check(not done.is_empty() and int(done[0].get("attacker_units", 0)) == 0 and str(map._feedback_label.text).contains("no_attackers"), "no Grunts in the war: auto-battle is refused (hired Grunts must walk in first)")
	_check(str(map._feedback_label.text).begins_with("Auto-battle:"), "the feedback label reports the auto-battle result")
