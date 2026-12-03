extends Node
## VALKREN SPAWNER VERIFY — ValkrenSpawner draws a Valkren on a player mech:
## PartMeshManager frames, skinned model, WeaponManager hands, backpack mount.

const BEAM_RIFLE := "res://resources/mech/stock/weapon_beam_rifle.tres"

var _fails := 0
var _checks := 0
var _mechs: Array = []


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SPAWNER OK: " + name)
	else:
		_fails += 1
		printerr("SPAWNER FAIL: " + name)


func _setup_ok(r: Dictionary, name: String) -> void:
	if not bool(r["ok"]):
		_fails += 1
		printerr("SPAWNER SETUP FAIL: %s (%s)" % [name, str(r["reason"])])


func _mk1() -> Valkren:
	var v: Valkren = Valkren.mass_produce("standard_mk1")
	if v == null:
		_fails += 1
		printerr("SPAWNER SETUP FAIL: standard_mk1 did not produce")
	return v


func _track(mech: Node3D) -> Node3D:
	if mech != null:
		_mechs.append(mech)
	return mech


func _ready() -> void:
	await get_tree().process_frame

	# spawn the standard_mk1 as the player
	var v: Valkren = _mk1()
	_check(v != null, "standard_mk1 produced")
	if v == null:
		print("SPAWNER SUMMARY: %d checks, %d failures" % [_checks, _fails])
		get_tree().quit(1)
		return

	var mech: Node3D = _track(ValkrenSpawner.spawn(v, "player", self, Vector3(1, 0, 2)))
	_check(mech != null, "spawn player returns a mech")
	if mech == null:
		print("SPAWNER SUMMARY: %d checks, %d failures" % [_checks, _fails])
		get_tree().quit(1)
		return

	# checked before any physics frame: a CharacterBody3D falls under gravity once simulated
	_check(mech.is_in_group("player"), "spawned mech is in group player")
	_check(mech.position.is_equal_approx(Vector3(1, 0, 2)), "spawned mech position is (1, 0, 2)")
	_check(mech.get_parent() == self, "spawned mech is added under the parent")
	_check(ValkrenSpawner.valkren_of(mech) == v, "valkren_of returns the spawned Valkren")
	_check(ValkrenSpawner.valkren_of(self) == null, "valkren_of a node without meta is null")
	await get_tree().process_frame

	# PartMeshManager: all Standard Frame sections, skinned model
	var pmm: Node = mech.get_node_or_null("PartMeshManager")
	_check(pmm != null, "mech has a PartMeshManager")
	if pmm != null:
		var types: Dictionary = pmm.get("slot_frame_types")
		_check(not types.is_empty(), "slot_frame_types is populated")
		var all_standard := true
		for section in types.keys():
			if String(types[section]) != "Standard Frame":
				all_standard = false
		_check(all_standard, "every slot_frame_type is Standard Frame")
		var expected: String = FrameVariantData.skinned_model_for_frame_type("Standard Frame")
		_check(expected != "", "Standard Frame has a skinned model")
		_check(String(pmm.call("skinned_frame_model")) == expected, "skinned_frame_model equals the Standard Frame model")

	# Heavy left arm dressed on the same mech: only that arm falls back to its pivot mesh
	var heavy: Valkren = _mk1()
	if heavy != null:
		_setup_ok(heavy.remove_frame("arm_left"), "remove standard left arm")
		_setup_ok(heavy.install_frame("arm_left", FrameItem.from_catalog("frame_arm_left_04")), "install heavy left arm")
		_check(ValkrenSpawner.dress(mech, heavy), "re-dress same mech with heavy-arm Valkren")
		_check(ValkrenSpawner.valkren_of(mech) == heavy, "same mech now reports the heavy-arm Valkren")
		var hpmm: Node = mech.get_node_or_null("PartMeshManager")
		var skinned_secs: Array = hpmm.call("skinned_sections") if hpmm != null else []
		_check(hpmm != null and String(hpmm.call("skinned_frame_model")) != "", "heavy left arm keeps the skinned model for the other sections")
		_check(not skinned_secs.has("arm_left") and skinned_secs.size() == 5, "heavy left arm is the only section left on its pivot")

	# WeaponManager: right hand set, left hand null
	var armed: Valkren = _mk1()
	if armed != null:
		_setup_ok(armed.equip_weapon("right", WeaponItem.from_path(BEAM_RIFLE)), "equip right-hand beam rifle")
		var armed_mech: Node3D = _track(ValkrenSpawner.spawn(armed, "player", self, Vector3.ZERO))
		_check(armed_mech != null, "spawn armed Valkren")
		if armed_mech != null:
			await get_tree().process_frame
			var wm := Node3D.new()
			wm.set_script(load("res://scripts/mecha/weapon_manager.gd"))
			wm.name = "WeaponManager"
			armed_mech.add_child(wm)
			await get_tree().process_frame
			_check(ValkrenSpawner.dress(armed_mech, armed), "dress with WeaponManager returns true")
			var right_item: WeaponItem = armed.weapons.get("right", null) as WeaponItem
			_check(right_item != null, "armed Valkren has a right-hand WeaponItem")
			_check(right_item != null and wm.get("right_hand") == right_item.weapon(), "WeaponManager.right_hand is the right-hand item's weapon()")
			_check(wm.get("left_hand") == null, "WeaponManager.left_hand is null")

	# Backpack mount
	var packed: Valkren = _mk1()
	if packed != null:
		_setup_ok(packed.equip_backpack(BackpackItem.from_id("cargo")), "equip cargo backpack")
		var packed_mech: Node3D = _track(ValkrenSpawner.spawn(packed, "player", self, Vector3.ZERO))
		_check(packed_mech != null, "spawn backpack Valkren")
		if packed_mech != null:
			var mount: Node = packed_mech.find_child(BackpackVisualFactory.MOUNT_NODE_NAME, true, false)
			_check(mount != null, "backpack mount node exists")
			_check(mount != null and mount.get_child_count() >= 1, "backpack mount has a child")

	# dress "hands": only the listed hands are written to WeaponManager
	var hv: Valkren = _mk1()
	if hv != null:
		_setup_ok(hv.equip_weapon("right", WeaponItem.from_path(BEAM_RIFLE)), "equip right beam rifle for hands option")
		var hm: Node3D = _track(ValkrenSpawner.spawn(hv, "player", self, Vector3.ZERO))
		await get_tree().process_frame
		var hwm := Node3D.new()
		hwm.set_script(load("res://scripts/mecha/weapon_manager.gd"))
		hwm.name = "WeaponManager"
		hm.add_child(hwm)
		await get_tree().process_frame
		var sentinel_r: WeaponPart = WeaponItem.from_path(BEAM_RIFLE).weapon()
		var sentinel_l: WeaponPart = WeaponItem.from_path(BEAM_RIFLE).weapon()
		hwm.set("right_hand", sentinel_r)
		_check(ValkrenSpawner.dress(hm, hv, {"hands": []}), "dress with hands [] returns true")
		_check(hwm.get("right_hand") == sentinel_r, "hands [] leaves a pre-set WeaponManager right hand untouched")
		hwm.set("left_hand", sentinel_l)
		_check(ValkrenSpawner.dress(hm, hv, {"hands": ["left"]}), "dress with hands [left] returns true")
		_check(hwm.get("left_hand") == null, "hands [left] writes the left hand from the Valkren (empty)")
		_check(hwm.get("right_hand") == sentinel_r, "hands [left] does not write the right hand")
		_check(ValkrenSpawner.dress(hm, hv), "default dress returns true")
		_check(hwm.get("right_hand") == hv.weapons["right"].weapon(), "default dress writes the right hand from the Valkren")

	# non-player side is not supported yet
	_check(ValkrenSpawner.spawn(_mk1(), "enemy", self, Vector3.ZERO) == null, "spawn enemy side returns null")

	for m in _mechs:
		if is_instance_valid(m):
			(m as Node).queue_free()

	print("SPAWNER SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
