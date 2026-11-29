extends Node
## Frame set system verification, rewritten for ADR 0001 (leg unit + body merge).
##
## Pieces are now 4 slots: body (includes head), arm_left, arm_right, leg (one unit).
## Set tiers are 2 / 3 / 4 pieces (full set = 4). Legacy leg_left/leg_right keys still
## count as the single leg piece so unmigrated data keeps working.

const FrameSetSys = preload("res://scripts/systems/frame_set_system.gd")
const SaveGameIO = preload("res://scripts/systems/save_game_io.gd")

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("FRAME_SET_OK: " + test_name)
	else:
		_fails += 1
		printerr("FRAME_SET_FAIL: " + test_name)


func _ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

	print("\n=== FRAME SET SYSTEM VERIFICATION (ADR 0001, 4 pieces) ===")
	_test_empty_and_single_piece()
	_test_tiers_2_3_4()
	_test_leg_unit_counts_once()
	_test_destroyed_piece_reduces_count()
	_test_multiple_sets()
	_test_save_load_round_trip()
	_test_stats_not_mutated()
	_test_non_standard_thresholds()
	_test_bbcode_summary()

	print("\n=== FRAME SET TEST SUMMARY ===")
	print("Checks: %d, Failures: %d" % [_checks, _fails])
	if _fails == 0:
		print("ALL_FRAME_SET_TESTS_PASSED")
		get_tree().quit(0)
	else:
		printerr("FRAME_SET_TESTS_FAILED")
		get_tree().quit(1)


func _clear() -> void:
	GlobalData.reset_run_data()
	for slot in GlobalData.MECHA_SLOTS:
		GlobalData.weapons.equipped_frames[slot] = {}
	GlobalData.weapons.part_damage.clear()


func _frame(set_id: String) -> Dictionary:
	return {"id": "f_" + set_id, "frame_set_id": set_id, "hp": 20.0, "weight": 2.0}


func _test_empty_and_single_piece() -> void:
	print("\n-- [1-2] Empty and single piece --")
	_clear()
	_check(FrameSetSys.get_equipped_set_counts().is_empty(), "[1a] empty frames -> no counts")
	_check(FrameSetSys.get_active_set_tiers("valkyrion").is_empty(), "[1b] empty frames -> no tiers")
	GlobalData.weapons.equipped_frames["body"] = _frame("valkyrion")
	_check(FrameSetSys.get_set_piece_count("valkyrion") == 1, "[2a] one body piece counts 1")
	_check(FrameSetSys.get_active_set_tiers("valkyrion").is_empty(), "[2b] 1 piece is below the 2-piece tier")


func _test_tiers_2_3_4() -> void:
	print("\n-- [3] Tiers at 2, 3, 4 pieces --")
	_clear()
	GlobalData.weapons.equipped_frames["body"] = _frame("valkyrion")
	GlobalData.weapons.equipped_frames["arm_left"] = _frame("valkyrion")
	_check(FrameSetSys.get_active_set_tiers("valkyrion") == [2], "[3a] 2 pieces -> tier [2]")
	GlobalData.weapons.equipped_frames["arm_right"] = _frame("valkyrion")
	_check(FrameSetSys.get_active_set_tiers("valkyrion") == [2, 3], "[3b] 3 pieces -> tiers [2, 3]")
	GlobalData.weapons.equipped_frames["leg"] = _frame("valkyrion")
	_check(FrameSetSys.get_set_piece_count("valkyrion") == 4, "[3c] full set is 4 pieces")
	_check(FrameSetSys.get_active_set_tiers("valkyrion") == [2, 3, 4], "[3d] 4 pieces -> tiers [2, 3, 4]")
	_check(FrameSetSys.is_set_bonus_active("valkyrion", 4), "[3e] full-set bonus active")
	_check("valkyrion_overdrive" in FrameSetSys.get_active_capabilities(),
		"[3f] full-set capability unlocked")


func _test_leg_unit_counts_once() -> void:
	print("\n-- [4] Leg unit counts as one piece --")
	_clear()
	GlobalData.weapons.equipped_frames["body"] = _frame("valkyrion")
	GlobalData.weapons.equipped_frames["arm_left"] = _frame("valkyrion")
	# Legacy unmigrated data: both legs present under the old keys
	GlobalData.weapons.equipped_frames["leg_left"] = _frame("valkyrion")
	GlobalData.weapons.equipped_frames["leg_right"] = _frame("valkyrion")
	_check(FrameSetSys.get_set_piece_count("valkyrion") == 3,
		"[4a] two legacy legs count as ONE piece (body + arm + leg = 3)")


func _test_destroyed_piece_reduces_count() -> void:
	print("\n-- [5] Destroyed piece leaves the count --")
	_clear()
	for slot in ["body", "arm_left", "arm_right", "leg"]:
		GlobalData.weapons.equipped_frames[slot] = _frame("valkyrion")
	_check(FrameSetSys.get_set_piece_count("valkyrion") == 4, "[5a] pristine set is 4/4")
	GlobalData.weapons.part_damage["arm_left_frame"] = 1.0
	_check(FrameSetSys.get_set_piece_count("valkyrion") == 3, "[5b] destroyed arm frame -> 3/4")
	_check(not FrameSetSys.is_set_bonus_active("valkyrion", 4), "[5c] full-set bonus drops when a piece is lost")
	_check(FrameSetSys.is_set_bonus_active("valkyrion", 3), "[5d] 3-piece bonus still active at 3/4")


func _test_multiple_sets() -> void:
	print("\n-- [6] Multiple simultaneous sets --")
	_clear()
	GlobalData.weapons.equipped_frames["body"] = _frame("valkyrion")
	GlobalData.weapons.equipped_frames["arm_left"] = _frame("valkyrion")
	GlobalData.weapons.equipped_frames["arm_right"] = _frame("vagrant")
	GlobalData.weapons.equipped_frames["leg"] = _frame("vagrant")
	var counts := FrameSetSys.get_equipped_set_counts()
	_check(counts.get("valkyrion", 0) == 2, "[6a] valkyrion count 2")
	_check(counts.get("vagrant", 0) == 2, "[6b] vagrant count 2")
	_check(FrameSetSys.get_active_set_tiers("valkyrion") == [2], "[6c] valkyrion tier [2]")
	_check(FrameSetSys.get_active_set_tiers("vagrant") == [2], "[6d] vagrant tier [2]")


func _test_save_load_round_trip() -> void:
	print("\n-- [7] Save/load round trip --")
	_clear()
	GlobalData.weapons.equipped_frames["body"] = _frame("valkyrion")
	GlobalData.weapons.equipped_frames["arm_left"] = _frame("valkyrion")
	GlobalData.weapons.equipped_frames["arm_right"] = _frame("valkyrion")
	GlobalData.weapons.equipped_frames["leg"] = _frame("vagrant")
	var serialized := SaveGameIO.serialize_frames()
	_check(serialized.size() == 4, "[7a] all 4 frame slots serialized")
	_clear()
	_check(FrameSetSys.get_equipped_set_counts().is_empty(), "[7b] cleared before restore")
	for slot in serialized:
		GlobalData.weapons.equipped_frames[slot] = SaveGameIO.resolve_frame_value(serialized[slot])
	var restored := FrameSetSys.get_equipped_set_counts()
	_check(restored.get("valkyrion", 0) == 3, "[7c] restored valkyrion == 3")
	_check(restored.get("vagrant", 0) == 1, "[7d] restored vagrant == 1")
	_check(FrameSetSys.is_set_bonus_active("valkyrion", 3), "[7e] restored valkyrion 3P active")


func _test_stats_not_mutated() -> void:
	print("\n-- [8] Stat derivation does not mutate base --")
	_clear()
	GlobalData.weapons.equipped_frames["body"] = _frame("standard")
	GlobalData.weapons.equipped_frames["arm_left"] = _frame("standard")
	GlobalData.weapons.equipped_frames["arm_right"] = _frame("standard")
	var base_stats := {"hp": 90.0, "carry_capacity": 40.0}
	var derived := FrameSetSys.apply_set_bonuses_to_stats(base_stats)
	_check(base_stats["hp"] == 90.0, "[8a] base stats dictionary not mutated")
	_check(derived["hp"] == 100.0, "[8b] +10 HP from the 2-piece standard bonus")
	_check(derived["carry_capacity"] == 45.0, "[8c] +5 carry from the 3-piece standard bonus")


func _test_non_standard_thresholds() -> void:
	print("\n-- [9] Non-standard thresholds --")
	_clear()
	FrameSetSys.register_set_definition({
		"id": "experimental_assault",
		"name": "Experimental",
		"description": "test set",
		"bonuses": {3: {"description": "test 3", "stats": {}}},
	})
	GlobalData.weapons.equipped_frames["body"] = _frame("experimental_assault")
	GlobalData.weapons.equipped_frames["arm_left"] = _frame("experimental_assault")
	_check(FrameSetSys.get_active_set_tiers("experimental_assault").is_empty(),
		"[9a] 2 pieces does not activate a 3-piece-only set")
	GlobalData.weapons.equipped_frames["arm_right"] = _frame("experimental_assault")
	_check(FrameSetSys.get_active_set_tiers("experimental_assault") == [3],
		"[9b] 3 pieces activates the custom 3-piece tier")
	FrameSetSys.reset_set_definitions()


func _test_bbcode_summary() -> void:
	print("\n-- [10] UI summary --")
	_clear()
	for slot in ["body", "arm_left", "arm_right", "leg"]:
		GlobalData.weapons.equipped_frames[slot] = _frame("valkyrion")
	var summary := FrameSetSys.format_set_summary_bbcode()
	_check(summary.contains("(4/4)"), "[10a] summary shows 4/4")
	_check(summary.contains("4-Piece"), "[10b] summary marks the 4-piece tier")
