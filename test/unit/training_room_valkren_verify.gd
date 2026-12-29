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
	# The sandbox mech's own arms decide, not the campaign mech's: back to the Standard right arm (power 15).
	for i in (frame_opts.get("arm_right", []) as Array).size():
		if str(((frame_opts["arm_right"] as Array)[i] as Dictionary).get("id", "")) == "frame_arm_right_01":
			_check(room.set_frame_choice("arm_right", i), "Standard right arm back on")
	_check(is_equal_approx(wm.call("_hand_power", "right"), valkren.arm_power("right")), "WeaponManager reads the sandbox mech's arm power")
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
	await _check_carry_full_refusal()
	await _check_holstered_new_weapon_carry_sync()
	await _check_mirror_failure_restores_both_sides()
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


## A hand weapon whose arm_load exceeds the arm's power is a two-hand grip: it is accepted, takes both
## hands (the other hand goes to carry), and only arm_load above twice the arm power is refused.
func _check_overweight_eviction() -> void:
	var room := _fresh_room()
	var valkren: Valkren = room.get("valkren")
	var wm: Variant = room.get("weapon_manager")
	var beam := _weapon_option(room, "Beam Rifle")
	var other := _weapon_option(room, "Machine Gun")
	_check(beam > 0 and other > 0, "stock list offers the beam rifle and a second one-hand weapon")
	if beam > 0 and other > 0:
		var res: WeaponPart = load("res://resources/mech/stock/weapon_beam_rifle.tres")
		var power: float = valkren.arm_power("right")
		var old_load: float = res.arm_load
		_check(room.set_hand_weapon("left", other), "left hand takes the second weapon")
		var left_uid: String = (valkren.weapons["left"] as WeaponItem).uid
		res.arm_load = power + 1.0
		_check(room.set_hand_weapon("right", beam), "one-arm overload is accepted")
		_check(wm.get("left_hand") == null and not valkren.weapons.has("left"), "two-hand grip clears the other hand")
		_check(_carry_has_uid(valkren.carry, left_uid), "the other hand's weapon went to the Valkren carry")
		_check(valkren.weapons.has("right"), "the overload weapon is in the right hand")
		res.arm_load = power * 2.0 + 1.0
		var right_before: WeaponItem = valkren.weapons.get("right", null) as WeaponItem
		_check(room.set_hand_weapon("right", 0), "right hand emptied")
		_check(room.set_hand_weapon("right", other), "right hand takes a light weapon again")
		var held: WeaponItem = valkren.weapons["right"] as WeaponItem
		_check(not room.set_hand_weapon("right", beam), "arm_load above twice the arm power is refused")
		_check(room.get("_last_refusal") == Valkren.R_OVERWEIGHT, "refusal reason is overweight")
		_check(valkren.weapons.get("right") == held, "refused pick leaves the previous weapon in place")
		res.arm_load = old_load
	room.queue_free()
	await get_tree().process_frame


## A two-hand grip that must holster the other hand's weapon into a full carry is refused: nothing is
## dropped, the previous right weapon stays, WeaponManager is untouched and the status says carry full.
## With room in the carry the same pick succeeds and holsters.
func _check_carry_full_refusal() -> void:
	var room := _fresh_room()
	var valkren: Valkren = room.get("valkren")
	var wm: Variant = room.get("weapon_manager")
	var status: Label = room.get("status_label")
	var beam := _weapon_option(room, "Beam Rifle")
	var other := _weapon_option(room, "Machine Gun")
	_check(beam > 0 and other > 0, "carry-full: stock list offers the beam rifle and a second weapon")
	if beam > 0 and other > 0:
		var res: WeaponPart = load("res://resources/mech/stock/weapon_beam_rifle.tres")
		var old_load: float = res.arm_load
		var power: float = valkren.arm_power("right")
		res.arm_load = power + 1.0
		# Room in the carry: the two-hand pick succeeds and holsters the left weapon.
		_check(room.set_hand_weapon("left", other), "carry-full: left hand takes a weapon")
		var left_uid: String = (valkren.weapons["left"] as WeaponItem).uid
		_check(room.set_hand_weapon("right", beam), "carry-full: two-hand pick with carry room succeeds")
		_check(_carry_has_uid(valkren.carry, left_uid) and not valkren.weapons.has("left"),
			"carry-full: with room, the left weapon is holstered into carry")
		# Reset: empty both hands, then fill the carry to capacity with the same light weapon.
		room.set_hand_weapon("right", 0)
		valkren.unequip_weapon("carry", 0)
		var filler_path: String = str(room.get("_weapon_paths")[other - 1])
		while bool(valkren.equip_weapon("carry", WeaponItem.from_path(filler_path))["ok"]):
			pass
		var carry_before: Array = valkren.carry.duplicate()
		_check(carry_before.size() > 0, "carry-full: the carry is filled")
		_check(room.set_hand_weapon("left", other), "carry-full: left hand still takes a one-hand weapon")
		var left_item: WeaponItem = valkren.weapons["left"] as WeaponItem
		_check(room.set_hand_weapon("right", other), "carry-full: right hand takes a one-hand weapon")
		var right_item: WeaponItem = valkren.weapons["right"] as WeaponItem
		var wm_left: Variant = wm.get("left_hand")
		var wm_right: Variant = wm.get("right_hand")
		var wm_carry: Array = (wm.get("carry") as Array).duplicate()
		_check(not room.set_hand_weapon("right", beam), "carry-full: two-hand pick with a full carry is refused")
		_check(valkren.carry == carry_before, "carry-full: nothing in the Valkren carry was removed")
		_check(valkren.weapons.get("left") == left_item, "carry-full: the left weapon stays in its hand")
		_check(valkren.weapons.get("right") == right_item, "carry-full: the previous right weapon is still in the hand")
		_check(wm.get("left_hand") == wm_left and wm.get("right_hand") == wm_right
			and (wm.get("carry") as Array) == wm_carry, "carry-full: WeaponManager is untouched")
		room._on_hand_selected(beam, "right")
		_check(status != null and status.text.contains("carry full"), "carry-full: the status says carry full")
		res.arm_load = old_load
	room.queue_free()
	await get_tree().process_frame


## Forces _mirror_holstered_hands to fail after mutations: a PLAY "bare fists" on the right hand leaves
## the Valkren right weapon in a hand WeaponManager has emptied, the carry is filled to capacity, and a
## heavier one-hand pick on the left (with a previous left weapon) makes the mirror's carry equip fail.
## Both sides must return exactly to their state before the pick.
func _check_mirror_failure_restores_both_sides() -> void:
	var room := _fresh_room()
	var valkren: Valkren = room.get("valkren")
	var wm: Variant = room.get("weapon_manager")
	var status: Label = room.get("status_label")
	var light := _weapon_option(room, "Combat Knife")
	var heavy := _weapon_option(room, "Machine Gun")
	_check(light > 0 and heavy > 0, "mirror-fail: stock list offers a light and a heavier one-hand weapon")
	if light > 0 and heavy > 0:
		_check(room.set_hand_weapon("left", light), "mirror-fail: left hand takes the light weapon")
		_check(room.set_hand_weapon("right", light), "mirror-fail: right hand takes the light weapon")
		# PLAY-mode bare fists on the right: WeaponManager empties the hand, the Valkren still holds it.
		wm.set("right_hand", null)
		var filler_path: String = str(room.get("_weapon_paths")[light - 1])
		while bool(valkren.equip_weapon("carry", WeaponItem.from_path(filler_path))["ok"]):
			pass
		var v_weapons: Dictionary = valkren.weapons.duplicate()
		var v_carry: Array = valkren.carry.duplicate()
		var choice_left: int = int(room.get("_hand_choice")["left"])
		var picker_left: int = (room.get("_hand_pickers")["left"] as OptionButton).selected
		var wm_left: Variant = wm.get("left_hand")
		var wm_right: Variant = wm.get("right_hand")
		var wm_carry: Array = (wm.get("carry") as Array).duplicate()
		var previous: WeaponItem = valkren.weapons.get("left") as WeaponItem
		_check(previous != null and wm_left != null and wm_right == null, "mirror-fail: staged a previous left weapon and bare right fists")
		_check(not room.set_hand_weapon("left", heavy), "mirror-fail: the pick whose mirror cannot holster is refused")
		room._on_hand_selected(heavy, "left")
		_check(status.text.contains("carry full"), "mirror-fail: the status says carry full")
		_check(valkren.weapons == v_weapons and valkren.weapons.get("left") == previous,
			"mirror-fail: the Valkren weapons, including the previous left weapon, are restored")
		_check(valkren.carry == v_carry, "mirror-fail: the Valkren carry is restored")
		_check(int(room.get("_hand_choice")["left"]) == choice_left
			and (room.get("_hand_pickers")["left"] as OptionButton).selected == picker_left,
			"mirror-fail: the hand choice and picker index are back")
		_check(wm.get("left_hand") == wm_left and wm.get("right_hand") == wm_right,
			"mirror-fail: WeaponManager hands are the same objects as before")
		_check((wm.get("carry") as Array) == wm_carry, "mirror-fail: WeaponManager carry holds the same weapons")
		var no_dup := true
		for hand_weapon in [wm.get("left_hand"), wm.get("right_hand")]:
			no_dup = no_dup and (hand_weapon == null or not (wm.get("carry") as Array).has(hand_weapon))
		for hand in ["left", "right"]:
			var held: Variant = valkren.weapons.get(hand)
			no_dup = no_dup and (held == null or not valkren.carry.has(held))
		_check(no_dup, "mirror-fail: no weapon sits in both a hand and the carry on either side")
	room.queue_free()
	await get_tree().process_frame


## Right = Railgun (two-hand on stock data), then Left = Machine Gun picked repeatedly: WeaponManager
## holsters the NEW left weapon. Every pick is either accepted with both carries in agreement, or refused
## with the carry-full status and nothing changed on either side.
func _check_holstered_new_weapon_carry_sync() -> void:
	var room := _fresh_room()
	var valkren: Valkren = room.get("valkren")
	var wm: Variant = room.get("weapon_manager")
	var status: Label = room.get("status_label")
	var rail := _weapon_option(room, "Railgun")
	var mg := _weapon_option(room, "Machine Gun")
	_check(rail > 0 and mg > 0, "new-holster: stock list offers the railgun and the machine gun")
	if rail > 0 and mg > 0:
		_check(room.set_hand_weapon("right", rail), "new-holster: right hand takes the railgun")
		# The stock training weapon manager starts with weapons the Valkren does not carry: those are the
		# baseline, and only they may be missing from the Valkren carry.
		var baseline: Array = (wm.get("carry") as Array).duplicate()
		var accepted := 0
		var refused := 0
		var in_sync := true
		var refusal_clean := true
		for i in 30:
			var v_carry: Array = valkren.carry.duplicate()
			var w_carry: Array = (wm.get("carry") as Array).duplicate()
			var v_hands := {"left": valkren.weapons.get("left"), "right": valkren.weapons.get("right")}
			var w_hands := [wm.get("left_hand"), wm.get("right_hand")]
			var ok: bool = room.set_hand_weapon("left", mg)
			if ok:
				accepted += 1
			else:
				refused += 1
				room._on_hand_selected(mg, "left")
				refusal_clean = refusal_clean and status.text.contains("carry full") \
					and valkren.carry == v_carry and (wm.get("carry") as Array) == w_carry \
					and valkren.weapons.get("left") == v_hands["left"] \
					and valkren.weapons.get("right") == v_hands["right"] \
					and wm.get("left_hand") == w_hands[0] and wm.get("right_hand") == w_hands[1]
			in_sync = in_sync and _carries_agree(valkren, wm, baseline)
			if not in_sync:
				break
		_check(in_sync, "new-holster: Valkren and WeaponManager carry hold the same weapons after every pick")
		_check(accepted > 0 and refused > 0, "new-holster: some picks were accepted, then the full carry refused")
		_check(refusal_clean, "new-holster: every refused pick says carry full and changes nothing on either side")
	room.queue_free()
	await get_tree().process_frame


## True when the WeaponManager carry is exactly the Valkren carry's WeaponParts plus `baseline` (identity,
## any order): no Valkren item missing from WeaponManager and no WeaponManager item missing from the Valkren.
func _carries_agree(valkren: Valkren, wm: Variant, baseline: Array) -> bool:
	var remaining: Array = (wm.get("carry") as Array).duplicate()
	var expected: Array = baseline.duplicate()
	for item in valkren.carry:
		expected.append((item as WeaponItem).weapon())
	if remaining.size() != expected.size():
		return false
	for weapon in expected:
		var idx := remaining.find(weapon)
		if idx < 0:
			return false
		remaining.remove_at(idx)
	return remaining.is_empty()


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
			and status.text.contains("frame has no energy module for tech_beam_weaponry")
			and not status.text.contains("tech_unsupported"),
			"rejected hand pick says the frame lacks the energy module")
		# Overweight AND tech-blocked: the stricter tech gate is the reason shown.
		var sat: WeaponPart = load("res://resources/mech/stock/weapon_satellite_cannon.tres")
		var sat_load: float = sat.arm_load
		sat.arm_load = 100000.0
		_check(not room.set_hand_weapon("right", satellite), "overweight and tech-blocked pick refused")
		_check(room.get("_last_refusal") == Valkren.R_TECH_UNSUPPORTED, "tech reason is shown before overweight")
		sat.arm_load = sat_load
	room.queue_free()
	await get_tree().process_frame
