extends Node
## Verifies the 3D Training Room: scene loads, the player mech is spawned in group "player",
## the AI-type and behaviour option tables are complete and resolvable, spawning places AI
## mechs with the right archetype and grid positions, clearing removes them, and GameManager
## exposes enter_training_room().

const TRAINING_SCENE := "res://scenes/training/training_room.tscn"
const TrainingRoomScript = preload("res://scripts/ui/training_room_controller.gd")

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("TRAINING_OK: " + test_name)
	else:
		_fails += 1
		printerr("TRAINING_FAIL: " + test_name)


func _ready() -> void:
	# Option tables (pure data, no scene needed).
	var archetypes: Array = TrainingRoomScript.archetype_options()
	var behaviors: Array = TrainingRoomScript.behavior_options()
	_check(archetypes.size() == 6, "six AI archetypes offered (matches Archetype enum 0..5)")
	var arch_ids_ok := true
	var scenes_ok := true
	for i in archetypes.size():
		var a: Dictionary = archetypes[i]
		if int(a["archetype"]) != i:
			arch_ids_ok = false
		if not ResourceLoader.exists(str(a["scene"])):
			scenes_ok = false
	_check(arch_ids_ok, "archetype ids are 0..5 in enum order")
	_check(scenes_ok, "every archetype scene resolves to an existing file")
	_check(behaviors.size() >= 2 and str(behaviors[0]["trait"]) == "Balanced",
		"behaviour list starts with Balanced and has alternatives")

	# Spawn grid is distinct and row-major.
	var p0 := TrainingRoomScript.spawn_position(0)
	var p1 := TrainingRoomScript.spawn_position(1)
	var p3 := TrainingRoomScript.spawn_position(3)
	_check(not p0.is_equal_approx(p1), "consecutive spawn slots differ")
	_check(is_equal_approx(p3.z, p0.z - TrainingRoomScript.SPAWN_SPACING), "fourth slot starts a new row toward -Z")

	var packed := load(TRAINING_SCENE) as PackedScene
	_check(packed != null, "training room scene loads")
	if packed:
		var room := packed.instantiate()
		add_child(room)
		_check(room.get("title_label") != null and room.get("status_label") != null,
			"HUD labels are built")
		_check(room.get("back_button") != null and room.back_button.text == "BACK  TO  MENU",
			"back button is built with the expected text")
		_check(room.get("archetype_pick") != null and room.archetype_pick.item_count == archetypes.size(),
			"AI type picker lists every archetype")
		_check(room.get("behavior_pick") != null and room.behavior_pick.item_count == behaviors.size(),
			"AI behaviour picker lists every trait")
		_check(room.get("player_mecha") != null and room.player_mecha.is_in_group("player"),
			"player mech is spawned in group player")

		var placed: Array = room.spawn_ai(2, 1, 2)
		_check(placed.size() == 2, "spawn_ai places the requested count")
		var arch_match := true
		for ai in placed:
			if int(ai.get("archetype")) != 2:
				arch_match = false
		_check(arch_match, "spawned AI carries the chosen archetype")
		_check(room.spawned_ai.size() == 2, "spawned AI is tracked by the room")

		var clamped: Array = room.spawn_ai(0, 0, 99)
		_check(clamped.size() == TrainingRoomScript.MAX_SPAWN_COUNT, "spawn count is clamped to MAX_SPAWN_COUNT")
		_check(room.spawn_ai(-1, 0, 1).is_empty(), "invalid archetype index is rejected")
		_check(room.spawn_ai(0, 99, 1).is_empty(), "invalid behaviour index is rejected")

		var cleared: int = room.clear_ai()
		_check(cleared == 2 + TrainingRoomScript.MAX_SPAWN_COUNT, "clear_ai reports every tracked mech")
		_check(room.spawned_ai.is_empty(), "clear_ai empties the tracked list")
		room.queue_free()

	_check(GameManager.has_method("enter_training_room"), "GameManager exposes enter_training_room()")

	print("TRAINING SUMMARY: %d checks, %d failed" % [_checks, _fails])
	print("TRAINING PASS" if _fails == 0 else "TRAINING FAIL")
	get_tree().quit(0 if _fails == 0 else 1)
