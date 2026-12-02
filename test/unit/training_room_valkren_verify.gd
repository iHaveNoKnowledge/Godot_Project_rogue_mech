extends Node
## Verifies the Training Room player comes from the test hangar: a sandbox copy of the stored
## standard_mk1 Valkren, dressed through ValkrenSpawner. Frame, armor and hand picks write
## through the Valkren's assembly methods, and a frame swap keeps the armor and hand weapon.

const TRAINING_SCENE := "res://scenes/training/training_room.tscn"
const HEAVY_LEFT_ARM := "frame_arm_left_04"

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("TRAINING_VALKREN_OK: " + test_name)
	else:
		_fails += 1
		printerr("TRAINING_VALKREN_FAIL: " + test_name)


func _index_of_option(options: Array, catalog_id: String) -> int:
	for i in options.size():
		if str((options[i] as Dictionary).get("id", "")) == catalog_id:
			return i
	return -1


static func _carry_has_uid(carry: Array, uid: String) -> bool:
	for item in carry:
		if item is WeaponItem and (item as WeaponItem).uid == uid:
			return true
	return false


func _finish() -> void:
	print("TRAINING_VALKREN SUMMARY: %d checks, %d failed" % [_checks, _fails])
	print("TRAINING_VALKREN PASS" if _fails == 0 else "TRAINING_VALKREN FAIL")
	get_tree().quit(0 if _fails == 0 else 1)


func _ready() -> void:
	var stored: Valkren = null
	var test_hangar: Hangar = Hangars.test()
	_check(test_hangar != null and test_hangar.size() > 0, "test hangar holds a Valkren")
	if test_hangar != null and test_hangar.size() > 0:
		stored = test_hangar.list()[0] as Valkren

	var packed := load(TRAINING_SCENE) as PackedScene
	_check(packed != null, "training room scene loads")
	if packed == null or stored == null:
		_finish()
		return

	var room := packed.instantiate()
	add_child(room)

	var valkren: Valkren = room.get("valkren")
	_check(valkren != null, "room.valkren is not null")
	if valkren == null:
		room.queue_free()
		_finish()
		return
	var mecha: Node3D = room.get("player_mecha")
	var wm: Node3D = room.get("weapon_manager")
	var frame_opts: Dictionary = room.get("_frame_options")
	var armor_choice: Dictionary = room.get("_armor_choice")
	var frame_choice: Dictionary = room.get("_frame_choice")
	var hand_choice: Dictionary = room.get("_hand_choice")

	# Pickers start on the parts the copied Valkren wears, not on the old first-option defaults.
	var pickers_match := true
	for slot in GlobalData.MECHA_SLOTS:
		if stored.armor.has(slot) and int(armor_choice.get(slot, 0)) == 0:
			pickers_match = false
		if int(frame_choice.get(slot, -1)) != _index_of_option(frame_opts.get(slot, []),
				valkren.frames[slot].catalog_id):
			pickers_match = false
	_check(pickers_match, "armor and frame pickers start on the copied Valkren's parts")
	_check(int(hand_choice.get("right", -1)) == 0 and int(hand_choice.get("left", -1)) == 0,
		"hand pickers start empty for the standard_mk1 (no hand weapons)")

	_check(valkren.model_id == "standard_mk1", "room Valkren is the standard_mk1 model")
	_check(ValkrenSpawner.valkren_of(mecha) == valkren, "player mech is dressed with room.valkren")
	_check(valkren.id != stored.id, "room.valkren is a copy, not the stored hangar Valkren")
	_check(valkren.frames["arm_left"].uid != stored.frames["arm_left"].uid,
		"copied parts have their own uids")

	# Frame swap on the left arm: the frame changes, the arm armor stays the same object.
	var arm_left_uid_before: String = (valkren.armor["arm_left"] as ArmorItem).uid
	var heavy_k := _index_of_option(frame_opts.get("arm_left", []), HEAVY_LEFT_ARM)
	_check(heavy_k >= 0, "heavy left arm frame is offered in the arm_left picker")
	_check(room.set_frame_choice("arm_left", heavy_k), "set_frame_choice accepts the heavy left arm")
	_check(valkren.frames["arm_left"].catalog_id == HEAVY_LEFT_ARM, "room.valkren.frames arm_left is the heavy arm")
	_check(valkren.armor.has("arm_left") and (valkren.armor["arm_left"] as ArmorItem).uid == arm_left_uid_before,
		"left arm armor is still equipped after the frame swap (same uid)")

	# Body armor pick: bare body removes it from the Valkren, not from the stored hangar copy.
	_check(room.set_armor_choice("body", 0), "set_armor_choice body to bare accepted")
	_check(not valkren.armor.has("body"), "room.valkren has no body armor after bare pick")
	_check(stored.armor.has("body"), "stored hangar Valkren keeps its body armor")

	# Hand weapon: the right hand carries the item's own weapon, shown on WeaponManager.
	_check(room.set_hand_weapon("right", 1), "set_hand_weapon right accepts the first stock weapon")
	_check(valkren.weapons.has("right"), "room.valkren.weapons has the right hand weapon")
	var right_item: WeaponItem = valkren.weapons.get("right", null) as WeaponItem
	_check(right_item != null and wm != null and wm.get("right_hand") == right_item.weapon(),
		"WeaponManager.right_hand is room.valkren.weapons[right].weapon()")

	# Swapping the right arm keeps the hand weapon (same item object) and rewires the hand.
	var right_uid_before: String = right_item.uid if right_item != null else ""
	var current_right: String = valkren.frames["arm_right"].catalog_id
	var other_k := -1
	var right_opts: Array = frame_opts.get("arm_right", [])
	for i in right_opts.size():
		if str((right_opts[i] as Dictionary).get("id", "")) != current_right:
			other_k = i
			break
	_check(other_k >= 0, "right arm picker offers a second frame")
	_check(room.set_frame_choice("arm_right", other_k), "set_frame_choice accepts another right arm")
	var kept_right: WeaponItem = valkren.weapons.get("right", null) as WeaponItem
	_check(kept_right != null and kept_right.uid == right_uid_before,
		"right hand weapon survives the right arm swap (same uid)")
	_check(kept_right != null and wm != null and wm.get("right_hand") == kept_right.weapon(),
		"WeaponManager.right_hand follows the kept right hand weapon")

	# NONE empties the hand on the Valkren and on WeaponManager.
	_check(room.set_hand_weapon("right", 0), "NONE accepted for right hand")
	_check(not valkren.weapons.has("right"), "room.valkren has no right hand weapon after NONE")
	_check(wm != null and wm.get("right_hand") == null, "WeaponManager.right_hand is null after NONE")

	# A weapon drawn by the player in PLAY mode is not in the Valkren. Armor and frame picks must
	# leave WeaponManager's hands alone (they only re-dress the body, not the hands).
	var drawn: WeaponPart = (room.get("_weapon_options")[0] as WeaponPart).duplicate()
	wm.set("right_hand", drawn)
	_check(room.set_armor_choice("body", 0), "armor pick with a drawn weapon in the right hand accepted")
	_check(wm.get("right_hand") == drawn, "armor pick leaves the drawn right hand weapon in WeaponManager")
	var arm_now: String = valkren.frames["arm_left"].catalog_id
	var arm_other := -1
	for i in (frame_opts.get("arm_left", []) as Array).size():
		if str(((frame_opts["arm_left"] as Array)[i] as Dictionary).get("id", "")) != arm_now:
			arm_other = i
			break
	_check(arm_other >= 0 and room.set_frame_choice("arm_left", arm_other), "frame pick with a drawn weapon accepted")
	_check(wm.get("right_hand") == drawn, "frame pick leaves the drawn right hand weapon in WeaponManager")
	wm.set("right_hand", null)

	# Two-hand grip: a two-handed weapon in the right hand holsters the left one-hand weapon.
	# WeaponManager decides; the Valkren mirrors it by moving the left item into its carry.
	var one_hand_k := -1
	var two_hand_k := -1
	var weapon_opts: Array = room.get("_weapon_options")
	for i in weapon_opts.size():
		var opt: WeaponPart = weapon_opts[i]
		if one_hand_k < 0 and not bool(wm.call("weapon_needs_both_hands", opt, "left")):
			one_hand_k = i + 1
		if two_hand_k < 0 and bool(wm.call("weapon_needs_both_hands", opt, "right")):
			two_hand_k = i + 1
	_check(one_hand_k > 0 and two_hand_k > 0, "stock list has a one-hand and a two-hand weapon")
	if one_hand_k > 0 and two_hand_k > 0:
		_check(room.set_hand_weapon("left", one_hand_k), "one-hand weapon equipped in the left hand")
		var former_left: WeaponItem = valkren.weapons.get("left", null) as WeaponItem
		var former_uid: String = former_left.uid if former_left != null else ""
		_check(room.set_hand_weapon("right", two_hand_k), "two-hand weapon equipped in the right hand")
		_check(wm.get("left_hand") == null, "two-hand grip empties the left hand on WeaponManager")
		_check(not valkren.weapons.has("left"), "Valkren no longer holds a left hand weapon after the holster")
		_check(former_uid != "" and _carry_has_uid(valkren.carry, former_uid),
			"former left weapon is in room.valkren.carry (same uid)")
		_check(former_left != null and (wm.get("carry") as Array).has(former_left.weapon()),
			"WeaponManager carry holds the same WeaponPart as the moved item")
		var right_now: WeaponItem = valkren.weapons.get("right", null) as WeaponItem
		_check(right_now != null and wm.get("right_hand") == right_now.weapon(),
			"WeaponManager.right_hand is room.valkren.weapons[right].weapon() after the grip")

	# PLAY-mode swap: WeaponManager holds a weapon the Valkren does not know about in the left hand.
	# A right-hand pick must not write the left hand back from the Valkren.
	var one_hand_ks: Array = []
	for i in weapon_opts.size():
		var o: WeaponPart = weapon_opts[i]
		if not bool(wm.call("weapon_needs_both_hands", o, "left")) and not bool(wm.call("weapon_needs_both_hands", o, "right")):
			one_hand_ks.append(i + 1)
	_check(one_hand_ks.size() >= 3, "stock list has three one-hand weapons")
	if one_hand_ks.size() >= 3:
		_check(room.set_hand_weapon("right", 0), "right hand emptied before the PLAY swap check")
		_check(room.set_hand_weapon("left", one_hand_ks[0]), "one-hand weapon equipped in the left hand")
		var drawn_left: WeaponPart = (weapon_opts[one_hand_ks[1] - 1] as WeaponPart).duplicate()
		wm.set("left_hand", drawn_left)
		_check(room.set_hand_weapon("right", one_hand_ks[2]), "one-hand weapon equipped in the right hand")
		_check(wm.get("left_hand") == drawn_left, "right-hand pick leaves the drawn left weapon in WeaponManager")
		_check(wm.get("right_hand") == valkren.weapons["right"].weapon(), "right hand follows the Valkren after the pick")
		wm.set("left_hand", null)
		valkren.unequip_weapon("left")

	# Rejections keep the Valkren unchanged.
	_check(not room.set_armor_choice("nope", 0), "unknown armor slot rejected")
	_check(not room.set_frame_choice("body", -1), "negative frame index rejected")
	_check(not room.set_hand_weapon("middle", 0), "unknown hand rejected")
	_check(valkren.frames.size() == 4, "rejected picks leave the four frames in place")

	_check(room.visible_player_mesh_count() > 0, "dressed player mech still renders meshes")

	room.queue_free()
	await _check_overweight_eviction()
	await _check_rejection_reason()
	_finish()


func _fresh_room() -> Node:
	var room := (load(TRAINING_SCENE) as PackedScene).instantiate()
	add_child(room)
	return room


## Index (1-based, as set_hand_weapon takes it) of the stock weapon with this WeaponPart name, or -1.
func _weapon_option(room: Node, weapon_name: String) -> int:
	var opts: Array = room.get("_weapon_options")
	for i in opts.size():
		if (opts[i] as WeaponPart).weapon_name == weapon_name:
			return i + 1
	return -1


## Holstered weapons fill the carry; a later hand pick that is overweight must drop the oldest
## carried weapons until it fits, instead of being rejected while the hands alone are light enough.
func _check_overweight_eviction() -> void:
	var room := _fresh_room()
	var valkren: Valkren = room.get("valkren")
	var wm: Variant = room.get("weapon_manager")
	var railgun := _weapon_option(room, "Railgun")
	var minigun := _weapon_option(room, "Minigun")
	var heavy_mg := _weapon_option(room, "Heavy Machine Gun")
	var cannon := _weapon_option(room, "Assault Cannon")
	_check(railgun > 0 and minigun > 0 and heavy_mg > 0 and cannon > 0,
		"stock list offers the railgun, minigun, heavy MG and assault cannon")
	if railgun > 0 and minigun > 0 and heavy_mg > 0 and cannon > 0:
		_check(room.set_hand_weapon("right", railgun), "right hand takes the two-handed railgun")
		_check(room.set_hand_weapon("left", minigun), "left minigun is accepted and holstered by the grip")
		_check(room.set_hand_weapon("left", heavy_mg), "left heavy MG is accepted and holstered by the grip")
		_check(room.set_hand_weapon("right", 0), "right hand emptied")
		_check(room.set_hand_weapon("left", minigun), "left hand takes the minigun again")
		_check(valkren.carry.size() == 2, "two holstered weapons sit in the carry before the overweight pick")
		var oldest: WeaponPart = (valkren.carry[0] as WeaponItem).weapon()
		var carry_emits: Array = []
		wm.carry_updated.connect(func(c: Array) -> void: carry_emits.append(c.size()))

		_check(room.set_hand_weapon("right", cannon),
			"assault cannon pick succeeds by dropping the oldest carried weapon")
		var cannon_item: WeaponItem = valkren.weapons.get("right", null) as WeaponItem
		_check(cannon_item != null and wm.get("right_hand") == cannon_item.weapon(),
			"WeaponManager right hand holds the assault cannon item's weapon()")
		_check(valkren.carry_weight() <= valkren.carry_capacity(),
			"carry weight is within capacity after the assault cannon pick")
		_check(valkren.carry.size() == 1, "only the oldest carried weapon was dropped")
		_check(not (wm.get("carry") as Array).has(oldest), "dropped weapon is removed from WeaponManager carry")
		_check(carry_emits.size() > 0, "WeaponManager emits carry_updated when a carried weapon is dropped")
	room.queue_free()
	await get_tree().process_frame


## A refused hand pick must say why: the status label carries the Valkren reason string.
func _check_rejection_reason() -> void:
	var room := _fresh_room()
	var status: Label = room.get("status_label")
	var satellite := _weapon_option(room, "Satellite Cannon")
	_check(satellite > 0, "satellite cannon is offered in the hand picker")
	if satellite > 0:
		_check(not room.set_hand_weapon("right", satellite), "satellite cannon is refused on gen-1 frames")
		room._on_hand_selected(satellite, "right")
		_check(status != null and status.text.contains("Weapon change rejected")
			and status.text.contains("tech_unsupported"),
			"rejected hand pick shows its reason in the status label")
	room.queue_free()
	await get_tree().process_frame
