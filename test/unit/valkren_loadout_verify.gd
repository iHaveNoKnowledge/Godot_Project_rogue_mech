extends Node
## VALKREN LOADOUT VERIFY — weapons, backpack, carry capacity and drawing data of Valkren.
## Every assembly call returns {ok, reason, removed}; failures leave the mech unchanged.

const BEAM_RIFLE := "res://resources/mech/stock/weapon_beam_rifle.tres"

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("VALKREN_LOADOUT OK: " + name)
	else:
		_fails += 1
		printerr("VALKREN_LOADOUT FAIL: " + name)


func _standard_mech() -> Valkren:
	var v := Valkren.new()
	var results: Array = [
		v.install_frame("body", FrameItem.from_catalog("frame_body_01")),
		v.install_frame("leg", FrameItem.from_catalog("frame_leg_left_01")),
		v.install_frame("arm_left", FrameItem.from_catalog("frame_arm_left_01")),
		v.install_frame("arm_right", FrameItem.from_catalog("frame_arm_right_01")),
	]
	for r: Variant in results:
		if not bool((r as Dictionary)["ok"]):
			printerr("VALKREN_LOADOUT SETUP FAIL: standard frame install")
	return v


func _weapon() -> WeaponItem:
	var w := WeaponItem.from_path(BEAM_RIFLE)
	if w == null:
		printerr("VALKREN_LOADOUT SETUP FAIL: beam rifle weapon item")
	return w


func _right_arm_armor_id() -> String:
	var list: Array = GlobalData.armor_catalog.get("arm_right", [])
	if list.is_empty():
		return ""
	return str((list[0] as Dictionary).get("id", ""))


func _ready() -> void:
	await get_tree().process_frame

	# Standard frames give the 58.0 carry capacity and the frame HP sum
	var mech := _standard_mech()
	_check(mech.frames.size() == 4, "standard mech has four frames")
	_check(mech.carry_capacity() == 58.0, "standard frames carry capacity is 40 + 8 + 3 + 3 + 4 = 58")
	_check(mech.carry_weight() == 0.0, "empty mech carries nothing")
	var expected_hp := 0.0
	for slot: String in mech.frames:
		expected_hp += FrameSystem.get_frame_hp((mech.frames[slot] as FrameItem).definition())
	var st: Dictionary = mech.stats()
	_check(float(st["carry_capacity"]) == 58.0, "stats carry_capacity")
	_check(float(st["carry_weight"]) == 0.0, "stats carry_weight")
	_check(is_equal_approx(float(st["frame_hp"]), expected_hp) and expected_hp > 0.0, "stats frame_hp sums frame hp")

	# Hand and shoulder mount rules
	var w := _weapon()
	var r: Dictionary = mech.equip_weapon("middle", w)
	_check(r["ok"] == false and r["reason"] == Valkren.R_BAD_MOUNT, "unknown mount middle is bad mount")
	_check(r["removed"].is_empty() and mech.weapons.is_empty(), "bad mount leaves mech unchanged")

	var bare := Valkren.new()
	r = bare.equip_weapon("left", _weapon())
	_check(r["ok"] == false and r["reason"] == Valkren.R_NO_FRAME, "left hand without arm frame is no frame")

	var broken := _standard_mech()
	(broken.frames["arm_left"] as FrameItem).damage = 1.0
	r = broken.equip_weapon("left", _weapon())
	_check(r["ok"] == false and r["reason"] == Valkren.R_ARM_DESTROYED, "destroyed arm refuses hand weapon")
	_check(broken.weapons.is_empty(), "destroyed arm leaves nothing equipped")

	var first := _weapon()
	r = mech.equip_weapon("left", first)
	_check(r["ok"] == true and r["reason"] == Valkren.R_OK, "healthy left arm takes beam rifle")
	_check(mech.weapons["left"] == first, "left weapon stored")
	r = mech.equip_weapon("left", _weapon())
	_check(r["ok"] == false and r["reason"] == Valkren.R_OCCUPIED, "second left weapon occupied")
	_check(mech.carry_weight() == first.weight(), "hand weapon counts toward carry weight")

	r = mech.equip_weapon("shoulder_left", _weapon())
	_check(r["ok"] == true, "shoulder weapon equips")
	_check(mech.carry_weight() == first.weight(), "shoulder weapon does not change carry weight")
	var shoulder_heavy := _weapon()
	shoulder_heavy.weapon().weight = 100.0
	r = mech.equip_weapon("shoulder_right", shoulder_heavy)
	_check(r["ok"] == true and mech.carry_weight() == first.weight(), "heavy shoulder weapon ignores carry weight")
	r = mech.equip_weapon("shoulder_right", _weapon())
	_check(r["ok"] == false and r["reason"] == Valkren.R_OCCUPIED, "second right shoulder occupied")

	# Carry list and overweight
	var heavy := _weapon()
	heavy.weapon().weight = 100.0
	var before_count: int = mech.weapons.size()
	# Hand weapons are gated by the grip rule (weight or arm_load vs arm power), not by carry capacity.
	var right_power: float = mech.arm_power("right")
	_check(right_power > 0.0, "right arm has arm power")
	r = mech.equip_weapon("right", heavy)
	_check(r["ok"] == true and r.get("grip") == HandlingResolver.GRIP_TWO_HAND, "a hand weapon heavier than the arm can hold alone is two-hand and accepted")
	mech.unequip_weapon("right")
	var overload := _weapon()
	overload.weapon().arm_load = right_power + 1.0
	r = mech.equip_weapon("right", overload)
	_check(r["ok"] == true and r.get("grip") == HandlingResolver.GRIP_TWO_HAND, "one-arm overload is accepted as two-hand")
	mech.unequip_weapon("right")
	var too_heavy := _weapon()
	too_heavy.weapon().arm_load = right_power * 2.0 + 1.0
	var weights_before: float = mech.carry_weight()
	r = mech.equip_weapon("right", too_heavy)
	_check(r["ok"] == false and r["reason"] == Valkren.R_OVERWEIGHT, "arm_load above twice the arm power is refused overweight")
	_check(not mech.weapons.has("right") and mech.weapons.size() == before_count and mech.carry_weight() == weights_before, "refused overload leaves nothing changed")
	r = mech.equip_weapon("carry", heavy)
	_check(r["ok"] == false and r["reason"] == Valkren.R_OVERWEIGHT, "overweight carry weapon refused")
	_check(mech.carry.is_empty(), "overweight carry leaves carry empty")

	var c_a := _weapon()
	var c_b := _weapon()
	r = mech.equip_weapon("carry", c_a)
	_check(r["ok"] == true, "first carry weapon ok")
	r = mech.equip_weapon("carry", c_b)
	_check(r["ok"] == true and mech.carry.size() == 2, "carry is a list, two weapons")
	var got: Dictionary = mech.unequip_weapon("carry", 0)
	_check(got["ok"] == true and got["removed"].size() == 1 and is_same(got["removed"][0], c_a), "unequip carry index 0 returns that item")
	_check(mech.carry.size() == 1 and is_same(mech.carry[0], c_b), "carry keeps the other item")
	r = mech.unequip_weapon("carry", 5)
	_check(r["ok"] == false and r["reason"] == Valkren.R_EMPTY, "unequip carry bad index is empty")
	r = mech.unequip_weapon("middle")
	_check(r["ok"] == false and r["reason"] == Valkren.R_BAD_MOUNT, "unequip unknown mount is bad mount")
	r = mech.unequip_weapon("right")
	_check(r["ok"] == false and r["reason"] == Valkren.R_EMPTY, "unequip empty right hand is empty")

	# Technology rule on weapons (unknown tech is unsupported; reuses the armor path)
	var tech_mech := _standard_mech()
	var tech_w := _weapon()
	tech_w.weapon().tech_id = "tech_x"
	_check(tech_w.tech_id() == "tech_x", "weapon tech_id resolves to tech_x")
	r = tech_mech.equip_weapon("left", tech_w)
	_check(r["ok"] == false and r["reason"] == Valkren.R_TECH_UNSUPPORTED, "unsupported tech refused on hand without policy")
	_check(tech_mech.weapons.is_empty(), "unsupported tech leaves nothing equipped")
	var allow := func(_tech: String) -> bool:
		return true
	r = tech_mech.equip_weapon("left", tech_w, allow)
	_check(r["ok"] == false and r["reason"] == Valkren.R_TECH_UNSUPPORTED, "policy true does not rescue unsupported tech")
	_check(tech_mech.weapons.is_empty(), "policy-true unsupported leaves nothing equipped")
	var deny := func(_tech: String) -> bool:
		return false
	r = tech_mech.equip_weapon("carry", tech_w, deny)
	_check(r["ok"] == false and r["reason"] == Valkren.R_TECH_LOCKED, "locked weapon tech refused by policy")
	_check(tech_mech.carry.is_empty(), "locked weapon tech leaves carry empty")

	# Backpack
	var bp_mech := _standard_mech()
	var pack := BackpackItem.from_id("cargo")
	_check(pack != null, "cargo backpack exists")
	r = bp_mech.equip_backpack(pack)
	_check(r["ok"] == true and bp_mech.backpack == pack, "cargo backpack equips")
	_check(bp_mech.carry_capacity() == 58.0 + pack.carry_bonus(), "backpack adds its carry_bonus to capacity")
	_check(is_equal_approx(pack.carry_bonus(), 40.0), "cargo carry_bonus is 40")
	r = bp_mech.equip_backpack(BackpackItem.from_id("cargo"))
	_check(r["ok"] == false and r["reason"] == Valkren.R_OCCUPIED, "second backpack occupied")
	r = bp_mech.unequip_backpack()
	_check(r["ok"] == true and is_same(r["removed"][0], pack) and bp_mech.backpack == null, "unequip backpack returns it")
	r = bp_mech.unequip_backpack()
	_check(r["ok"] == false and r["reason"] == Valkren.R_EMPTY, "unequip empty backpack is empty")

	# Removing an arm frame also takes its hand weapon (after the armor)
	var arm := _standard_mech()
	var arm_armor_id := _right_arm_armor_id()
	_check(arm_armor_id != "", "right arm armor id found in catalog")
	var arm_armor := ArmorItem.from_catalog(arm_armor_id)
	_check(arm_armor != null and arm_armor.slot == "arm_right", "right arm armor is arm_right slot")
	r = arm.equip_armor("arm_right", arm_armor)
	_check(r["ok"] == true, "right arm armor equips")
	var right_frame: FrameItem = arm.frames["arm_right"]
	var right_weapon := _weapon()
	r = arm.equip_weapon("right", right_weapon)
	_check(r["ok"] == true, "right hand weapon equips")
	r = arm.remove_frame("arm_right")
	_check(r["ok"] == true and r["removed"].size() == 3, "remove arm_right removes frame, armor and weapon")
	if r["removed"].size() == 3:
		_check(is_same(r["removed"][0], right_frame), "removed[0] is the arm frame")
		_check(is_same(r["removed"][1], arm_armor), "removed[1] is the armor")
		_check(is_same(r["removed"][2], right_weapon), "removed[2] is the hand weapon")
	_check(not arm.weapons.has("right") and arm.carry_weight() == 0.0, "right hand cleared with its frame")

	# Drawing data
	var paint := Color(0.42, 0.44, 0.40)
	var draw := _standard_mech()
	draw.equip_armor("body", ArmorItem.from_catalog("tankmech_body"))
	var loadout: Dictionary = draw.to_loadout(paint)
	var slots_ok := true
	for slot: String in GlobalData.MECHA_SLOTS:
		if not loadout.has(slot):
			slots_ok = false
	_check(slots_ok and loadout.size() == GlobalData.MECHA_SLOTS.size(), "to_loadout has every slot")
	var body_entry: Dictionary = loadout["body"]
	_check(str((body_entry["frame"] as Dictionary).get("id", "")) == "frame_body_01", "body frame id in loadout")
	var body_armor_entry: Dictionary = body_entry["armor"]
	_check(body_armor_entry.get("equipped", false) == true, "body armor entry equipped")
	_check(body_armor_entry.get("color", Color(0, 0, 0, 0)) == paint, "body armor entry carries paint")
	_check((loadout["leg"]["armor"] as Dictionary).is_empty(), "slot without armor has empty armor")
	var unpainted: Dictionary = draw.to_loadout()
	var unpainted_color: Variant = (unpainted["body"]["armor"] as Dictionary).get("color", null)
	_check(unpainted_color != paint, "no paint means the paint color is not applied")

	# Shoulder and carry weapons have no arm to check: an empty frame slot skips the physical gate
	# (legacy loadout_system.gd), while the policy check still applies first.
	var bare_shoulder := Valkren.new()
	var bare_tech_w := _weapon()
	bare_tech_w.weapon().tech_id = "tech_x"
	r = bare_shoulder.equip_weapon("shoulder_left", bare_tech_w)
	_check(r["ok"] == true and r["reason"] == Valkren.R_OK, "bare Valkren equips a tech_x shoulder weapon without a policy")
	_check(bare_shoulder.weapons.get("shoulder_left") == bare_tech_w, "bare Valkren keeps the tech_x shoulder weapon")
	var bare_locked_w := _weapon()
	bare_locked_w.weapon().tech_id = "tech_x"
	r = Valkren.new().equip_weapon("shoulder_left", bare_locked_w, deny)
	_check(r["ok"] == false and r["reason"] == Valkren.R_TECH_LOCKED, "bare Valkren refuses a locked tech_x shoulder weapon")

	var unsupported_mech := _standard_mech()
	var unsupported_shoulder := _weapon()
	unsupported_shoulder.weapon().tech_id = "tech_x"
	r = unsupported_mech.equip_weapon("shoulder_left", unsupported_shoulder)
	_check(r["ok"] == false and r["reason"] == Valkren.R_TECH_UNSUPPORTED, "standard mech refuses an unsupported tech_x shoulder weapon")
	_check(unsupported_mech.weapons.is_empty(), "refused tech_x shoulder weapon leaves no shoulder weapon")
	var unsupported_carry := _weapon()
	unsupported_carry.weapon().tech_id = "tech_x"
	r = unsupported_mech.equip_weapon("carry", unsupported_carry)
	_check(r["ok"] == false and r["reason"] == Valkren.R_TECH_UNSUPPORTED, "standard mech refuses an unsupported tech_x carry weapon")
	_check(unsupported_mech.carry.is_empty(), "refused tech_x carry weapon leaves carry empty")

	# A weapon item whose resource is missing has no weapon(); equipping it is refused, never a crash
	var nores_mech := _standard_mech()
	var nores_item := WeaponItem.from_path("res://resources/mech/stock/does_not_exist.tres")
	if nores_item == null:
		nores_item = WeaponItem.new()
		nores_item.weapon_path = "res://resources/mech/stock/does_not_exist.tres"
	_check(nores_item.weapon() == null, "setup: weapon item has no weapon()")
	r = nores_mech.equip_weapon("right", nores_item)
	_check(r["ok"] == false and str(r["reason"]) != "", "a hand weapon with a missing resource is refused with a reason")
	_check(nores_mech.weapons.is_empty(), "the refused weapon is not equipped")

	print("VALKREN_LOADOUT SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
