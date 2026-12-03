extends Node
## Verifies the 3D Training Room: option tables, spawn grid, terrain layout (walls, cover,
## ledge, raised platform + ramp, start area kept clear), fall-respawn rule, catalog filters,
## loadout building, live armor/frame changes that actually dress the player mech, and
## GameManager.enter_training_room().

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


func _overlaps_start(entry: Dictionary) -> bool:
	# Start clearance rectangle: x in [-3, 3], z in [4, 11] around PLAYER_START (0, 8).
	var pos: Vector3 = entry["pos"]
	var size: Vector3 = entry["size"]
	var x_gap := absf(pos.x) - size.x * 0.5
	var z_gap := absf(pos.z - 7.5) - size.z * 0.5
	return x_gap < 3.0 and z_gap < 3.5


func _ready() -> void:
	# --- Option tables ---------------------------------------------------------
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

	# --- Spawn grid ------------------------------------------------------------
	var p0 := TrainingRoomScript.spawn_position(0)
	var p1 := TrainingRoomScript.spawn_position(1)
	var p3 := TrainingRoomScript.spawn_position(3)
	_check(not p0.is_equal_approx(p1), "consecutive spawn slots differ")
	_check(is_equal_approx(p3.z, p0.z - TrainingRoomScript.SPAWN_SPACING), "fourth slot starts a new row toward -Z")

	# --- Terrain layout --------------------------------------------------------
	var layout: Array = TrainingRoomScript.obstacle_layout()
	var kinds := {}
	var in_bounds := true
	var start_clear := true
	var ramp_rises := false
	for entry in layout:
		var k := str(entry["kind"])
		kinds[k] = int(kinds.get(k, 0)) + 1
		var pos: Vector3 = entry["pos"]
		if absf(pos.x) > 61.0 or absf(pos.z) > 61.0:
			in_bounds = false
		if float(entry["pitch"]) == 0.0 and float(entry["yaw"]) == 0.0 and _overlaps_start(entry):
			start_clear = false
		if k == "ramp":
			var rot_basis := Basis.from_euler(Vector3(deg_to_rad(float(entry["pitch"])), 0.0, 0.0))
			var top := rot_basis * Vector3(0.0, 0.0, 4.5)
			ramp_rises = top.y > 0.0 and top.z > 0.0
	_check(int(kinds.get("wall", 0)) >= 5, "walls: four boundary walls plus inner walls")
	_check(int(kinds.get("cover", 0)) >= 3, "at least three cover blocks")
	_check(int(kinds.get("ledge", 0)) >= 1, "at least one low ledge")
	_check(int(kinds.get("platform", 0)) >= 1 and int(kinds.get("ramp", 0)) >= 1, "raised platform has a ramp")
	_check(in_bounds, "all obstacles lie inside the 120m range")
	_check(start_clear, "start area around the player spawn is clear of obstacles")
	_check(ramp_rises, "ramp slope rises toward the platform (+Z)")
	var tall_walls := 0
	var platform_top := 0.0
	for entry in layout:
		var size: Vector3 = entry["size"]
		var pos_y: float = (entry["pos"] as Vector3).y
		if str(entry["kind"]) == "wall" and size.y >= 15.0:
			tall_walls += 1
		if str(entry["kind"]) == "platform":
			platform_top = pos_y + size.y * 0.5
	_check(tall_walls >= 4, "boundary walls are tall (>= 15m), not knee-high")
	_check(platform_top >= 6.0, "raised platform top is above the mech height (>= 6m)")

	# --- Fall-respawn rule ------------------------------------------------------
	_check(TrainingRoomScript.needs_respawn(-7.0), "mech below the fall limit triggers respawn")
	_check(not TrainingRoomScript.needs_respawn(0.2), "mech on the ground does not trigger respawn")

	# --- Catalog filters -------------------------------------------------------
	var armor_in := [{"name": "ok"}, {"name": "bp", "blueprint_only": true}, "junk"]
	_check(TrainingRoomScript.eligible_armor(armor_in).size() == 1, "eligible_armor drops blueprint-only and non-dict entries")
	var frame_in := [{"name": "std", "type": "Standard"}, {"name": "vk", "type": "Valkyrion Tier"}]
	_check(TrainingRoomScript.eligible_frames(frame_in).size() == 1, "eligible_frames drops Valkyrion-tier frames")

	# --- Loadout building -------------------------------------------------------
	var loadout: Dictionary = TrainingRoomScript.build_loadout(
		{"body": {"name": "plate", "color": Color.RED}}, {"body": {"name": "frame"}})
	_check(loadout.size() == GlobalData.MECHA_SLOTS.size(), "build_loadout covers every mech slot")
	var body: Dictionary = loadout["body"]
	_check(bool((body["armor"] as Dictionary).get("equipped", false)), "chosen armor is marked equipped")
	_check((body["armor"] as Dictionary)["color"] == TrainingRoomScript.STEEL_PAINT, "armor paint is the sandbox steel")
	_check((loadout["arm_left"]["armor"] as Dictionary).is_empty(), "unchosen slot stays bare")

	# --- Scene: spawn, dress, customise, respawn --------------------------------
	var packed := load(TRAINING_SCENE) as PackedScene
	_check(packed != null, "training room scene loads")
	if packed:
		var room := packed.instantiate()
		add_child(room)
		_check(room.get("title_label") != null and room.get("status_label") != null, "HUD labels are built")
		_check(room.get("back_button") != null and room.back_button.text == "BACK  TO  MENU", "back button text is correct")
		_check(room.archetype_pick.item_count == archetypes.size(), "AI type picker lists every archetype")
		_check(room.behavior_pick.item_count == behaviors.size(), "AI behaviour picker lists every trait")
		_check(room.player_mecha != null and room.player_mecha.is_in_group("player"), "player mech is spawned in group player")

		# --- Frozen UI mode still draws the Standard Frame's skinned model ---------
		# The mech does not process in UI mode, so MechaAnimation cannot switch to the skinned
		# model itself; the room draws the frame once after dressing the mech (deferred).
		await get_tree().process_frame
		await get_tree().process_frame
		var pmm_t = room.player_mecha.get_node_or_null("PartMeshManager")
		var skinned_model: String = pmm_t.skinned_frame_model() if pmm_t != null else ""
		_check(skinned_model != "", "training default frames are all Standard (skinned model)")
		var rig_t = room.player_mecha.get_node_or_null("AttackRig")
		_check(rig_t != null and rig_t.is_showing(), "UI mode shows the skinned Standard Frame model on entry")
		var arm_frame_t := room.player_mecha.get_node_or_null("ArmLeft/FrameMesh") as Node3D
		_check(arm_frame_t != null and not arm_frame_t.visible, "UI mode hides the pivot frame on entry")
		var body_armor_t := room.player_mecha.get_node_or_null("Body/ArmorMesh") as Node3D
		_check(body_armor_t != null and body_armor_t.visible, "UI mode keeps the armour visible on the skinned frame")
		room.set_armor_choice("arm_left", 0)
		room.set_armor_choice("arm_left", 1)
		await get_tree().process_frame
		arm_frame_t = room.player_mecha.get_node_or_null("ArmLeft/FrameMesh") as Node3D
		_check(arm_frame_t != null and not arm_frame_t.visible and rig_t.is_showing(),
			"re-dressing in UI mode keeps the skinned model (pivot frame hidden again)")

		var catalog_ok := false
		for slot in GlobalData.MECHA_SLOTS:
			if (room._armor_options.get(slot, []) as Array).size() > 0:
				catalog_ok = true
		_check(catalog_ok, "armor catalog offers at least one eligible part")

		var dressed: int = room.visible_player_mesh_count()
		for slot in GlobalData.MECHA_SLOTS:
			room.set_armor_choice(slot, 0)
		var bare: int = room.visible_player_mesh_count()
		_check(dressed > bare, "mech on entry shows more meshes than bare frames (not naked)")
		_check(bare > 0, "bare frames still render (skeleton is visible)")
		for slot in GlobalData.MECHA_SLOTS:
			room.set_armor_choice(slot, 1)
		_check(room.visible_player_mesh_count() > bare, "re-selecting armor adds meshes back")
		_check(not room.set_armor_choice("nope", 0), "unknown slot is rejected")
		_check(not room.set_armor_choice("body", 999), "out-of-range armor index is rejected")
		_check(not room.set_frame_choice("body", -1), "negative frame index is rejected")

		room.player_mecha.global_position = Vector3(0.0, -10.0, 0.0)
		room.respawn_player()
		_check(absf(room.player_mecha.global_position.y - TrainingRoomScript.PLAYER_START.y) < 0.01
			and absf(room.player_mecha.global_position.z - TrainingRoomScript.PLAYER_START.z) < 0.01,
			"respawn returns a fallen mech to the start point")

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

		# --- Hand weapons -------------------------------------------------------
		_check(TrainingRoomScript.list_stock_weapon_paths().size() > 0, "stock weapon list is not empty")
		_check(room._weapon_options.size() > 0, "weapon picker has stock weapons to offer")
		_check(room.set_hand_weapon("left", 1), "left hand accepts a stock weapon")
		_check(room.weapon_manager.left_hand != null, "left hand weapon is actually equipped on WeaponManager")
		_check(room.set_hand_weapon("right", 1), "right hand accepts a stock weapon")
		_check(room.set_hand_weapon("left", 0) and room.weapon_manager.left_hand == null, "NONE empties the left hand")
		_check(not room.set_hand_weapon("middle", 0), "unknown hand is rejected")
		_check(not room.set_hand_weapon("right", 999), "out-of-range weapon index is rejected")

		# --- Mode toggle (UI vs PLAY) ---------------------------------------------
		_check(not room.is_play_mode(), "room starts in UI mode")
		_check(room.player_mecha.process_mode == Node.PROCESS_MODE_DISABLED, "mech is frozen in UI mode")
		var tab_event := InputEventKey.new()
		tab_event.keycode = KEY_TAB
		tab_event.physical_keycode = KEY_TAB
		tab_event.pressed = true
		room._input(tab_event)
		_check(room.is_play_mode(), "TAB switches to PLAY mode")
		_check(room.player_mecha.process_mode == Node.PROCESS_MODE_INHERIT, "mech is active in PLAY mode")
		_check(not room._hud_layer.visible, "HUD is hidden in PLAY mode so clicks reach the mech")
		room._input(tab_event)
		_check(not room.is_play_mode(), "TAB again returns to UI mode")
		_check(room._hud_layer.visible, "HUD is visible again in UI mode")

		var frozen_ai: Array = room.spawn_ai(0, 0, 1)
		_check(not frozen_ai.is_empty() and (frozen_ai[0] as Node).process_mode == Node.PROCESS_MODE_DISABLED,
			"AI spawned in UI mode is frozen")
		var cleared: int = room.clear_ai()
		_check(cleared == 2 + TrainingRoomScript.MAX_SPAWN_COUNT + 1, "clear_ai reports every tracked mech")
		_check(room.spawned_ai.is_empty(), "clear_ai empties the tracked list")
		room.queue_free()

	_check(GameManager.has_method("enter_training_room"), "GameManager exposes enter_training_room()")

	print("TRAINING SUMMARY: %d checks, %d failed" % [_checks, _fails])
	print("TRAINING PASS" if _fails == 0 else "TRAINING FAIL")
	get_tree().quit(0 if _fails == 0 else 1)
