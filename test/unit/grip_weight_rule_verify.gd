extends Node3D
## GRIP WEIGHT RULE VERIFY — a weapon is held by one hand or two from its weight against the arm's power.
##  1. Load: weight * GRIP_LOAD_PER_WEIGHT; power_required / arm_load override it; a shield asks for none.
##  2. The same weapon switches grip when only the arm changes, per arm, through WeaponManager, the resolver
##     and the stored-mech Valkren (they agree for every stock weapon on every chassis and arm).
##  3. The pose follows: two-hand -> both fists on the gun; one-hand -> the support arm is free and keeps its
##     base motion, and the gun arm still aims.
##  4. A two-hand weapon stows the other hand's weapon; two light ones stay in both hands.
##  5. A squad ally uses the same rule with its own chassis and arm.
##  6. The hangar text names the load and each arm's grip.

const STOCK := "res://resources/mech/stock/weapon_%s.tres"
const DT := 1.0 / 60.0

var _checks := 0
var _fails := 0
var mecha: CharacterBody3D
var anim: Node
var wm: Node


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("GRIP_RULE OK: " + msg)
	else:
		_fails += 1
		printerr("GRIP_RULE FAIL: " + msg)


func _gun(id: String) -> WeaponPart:
	return load(STOCK % id)


## The player's chassis and arm frames ("01" standard .. "04" siege).
func _mech(chassis: String, left: String, right: String) -> void:
	GlobalData.weapons.chassis_id = chassis
	var frames: Dictionary = GlobalData.weapons.equipped_frames.duplicate(true)
	frames["arm_left"] = ArmorSystem.get_frame_catalog_entry("frame_arm_left_" + left)
	frames["arm_right"] = ArmorSystem.get_frame_catalog_entry("frame_arm_right_" + right)
	GlobalData.weapons.equipped_frames = frames


func _ready() -> void:
	await get_tree().process_frame
	GlobalData.reset_run_data()
	_test_load()
	await _build()
	_test_agreement()
	_test_pose()
	_test_stow()
	await _test_ally()
	_test_text()
	print("GRIP_WEIGHT_RULE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	print("ALL_GRIP_WEIGHT_RULE_TESTS_PASSED" if _fails == 0 else "GRIP_WEIGHT_RULE_TESTS_FAILED")
	get_tree().quit(0 if _fails == 0 else 1)


func _test_load() -> void:
	var w := WeaponPart.new()
	w.weight = 20.0
	_check(is_equal_approx(w.grip_load(), 14.0) and w.requires_two_hand(13.9) and not w.requires_two_hand(14.0), "load comes from the weight")
	w.arm_load = 30.0
	_check(w.requires_two_hand(29.0) and not w.requires_two_hand(30.0), "arm_load overrides the weight")
	_check(is_equal_approx(_gun("railgun").grip_load(), 18.0) and is_equal_approx(_gun("minigun").grip_load(), 14.0), "railgun 18 and minigun 14 are unchanged")
	_check(not _gun("heavy_shield").requires_two_hand(0.0), "a shield is strapped on, not gripped")


func _build() -> void:
	mecha = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().physics_frame
	wm = Node3D.new()
	wm.set_script(load("res://scripts/mecha/weapon_manager.gd"))
	wm.name = "WeaponManager"
	mecha.add_child(wm)
	await get_tree().physics_frame
	anim = mecha.get_node("MechaAnimation")
	mecha.process_mode = Node.PROCESS_MODE_DISABLED  # stepped by hand below
	anim.set_kneeling(false)


func _test_agreement() -> void:
	var bad := []
	var two := 0
	var one := 0
	for chassis in GlobalData.chassis_catalog:
		for arm in ["01", "02", "03", "04"]:
			_mech(chassis, arm, arm)
			var power := GlobalData.get_arm_power("right")
			var v := Valkren.new()
			v.chassis_id = chassis
			for f in DirAccess.get_files_at("res://resources/mech/stock"):
				if not f.begins_with("weapon_") or not f.ends_with(".tres"):
					continue
				var w := load("res://resources/mech/stock/" + f) as WeaponPart
				var want := w.requires_two_hand(power)
				two += int(want)
				one += int(not want)
				wm.right_hand = w
				var grip := str(HandlingResolver.resolve(w, "hand", {"arm_power": power}).get("grip_mode"))
				if wm.weapon_needs_both_hands(w, "right") != want or Valkren.is_two_hand_grip(grip) != want:
					bad.append("%s %s %s" % [chassis, arm, f])
	wm.right_hand = null
	_check(bad.is_empty(), "WeaponManager and resolver agree everywhere %s" % [bad.slice(0, 3)])
	_check(two > 0 and one > 0, "stock mechs meet both cases (%d two-hand, %d one-hand)" % [two, one])


func _equip(left: Variant, right: Variant) -> void:
	wm.left_hand = _gun(left) if left != null else null
	wm.right_hand = _gun(right) if right != null else null
	wm.carry.clear()
	wm._enforce_two_hand_grip()
	wm._update_weapon_visuals()
	for i in 120:
		anim._physics_process(DT)


func _swing() -> Array:
	var arm := mecha.get_node("ArmLeft") as Node3D
	var a := [arm.rotation.x, arm.rotation.x]
	for i in 90:
		mecha.velocity = Vector3(0, 0, -10)
		anim._walk.is_moving = true
		anim._physics_process(DT)
		a = [minf(a[0], arm.rotation.x), maxf(a[1], arm.rotation.x)]
	mecha.velocity = Vector3.ZERO
	return a


func _test_pose() -> void:
	# Same gun, only the arm changes: weak (8 + 3 = 11), then strong (8 + 9 = 17), against a load of 12.6.
	_mech("vanguard", "01", "01")
	_equip(null, "assault_cannon")
	_check(anim._two_hand.weight >= 1.0 and anim._two_hand.side == "right", "assault cannon on an 11-power arm: both hands hold it")
	_mech("vanguard", "01", "04")
	_equip(null, "assault_cannon")
	_check(anim._two_hand.weight == 0.0 and wm.right_hand != null, "assault cannon on a 17-power arm: one hand holds it")
	_check(anim._handling_l < 0.001 and anim._handling_r > 0.99, "one-hand: only the gun arm is posed")
	mecha.get_node("MechaCombat").is_aiming = true
	for i in 60:
		anim._physics_process(DT)
	var ar := mecha.get_node("ArmRight") as Node3D
	var total: float = rad_to_deg(ar.rotation.x + (ar.get_node("ForearmRight") as Node3D).rotation.x)
	_check(absf(total - 80.0 - anim._current_aim_pitch_deg()) < 2.0, "one-hand: the gun arm still aims (%.0f deg)" % total)
	mecha.get_node("MechaCombat").is_aiming = false
	# Per arm: the weak left arm of the same mech needs both hands for the same gun.
	_equip("assault_cannon", null)
	_check(anim._two_hand.weight >= 1.0 and anim._two_hand.side == "left", "the weak left arm of that mech needs both hands")
	# Arm swapped while the gun stays in hand: the hold follows without re-equipping.
	_mech("vanguard", "04", "04")
	for i in 60:
		anim._physics_process(DT)
	_check(anim._two_hand.weight == 0.0, "a stronger arm frees the support hand at once")


func _test_stow() -> void:
	_mech("standard", "01", "01")
	_equip("m12_hornet", "m12a1_hornet")
	_check(wm.left_hand != null and wm.right_hand != null and anim._two_hand.weight == 0.0, "two light guns: one in each hand")
	_equip("m12_hornet", "railgun")
	_check(wm.left_hand == null and wm.carry.size() == 1 and anim._two_hand.weight >= 1.0, "railgun on a standard arm stows the other gun and takes both hands")


func _ally(chassis: String, arm: String, weapon: String) -> Node:
	var ally: Node = (load("res://scenes/mecha/ally_dummy.tscn") as PackedScene).instantiate()
	add_child(ally)
	await get_tree().process_frame
	ally.apply_mech_override(1, "Test Pilot")
	ally.apply_mech_loadout({"id": "m", "chassis_id": chassis, "parts": {}, "damage": {}, "scrap_patches": {},
		"frames": {"arm_left": GlobalData.get_frame_catalog_entry("frame_arm_left_" + arm), "arm_right": GlobalData.get_frame_catalog_entry("frame_arm_right_" + arm)},
		"weapon_loadout": {"left": STOCK % "m12_hornet", "right": STOCK % weapon, "carry": []}})
	ally.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 120:
		ally.get_node("MechaAnimation")._physics_process(DT)
	return ally


func _test_ally() -> void:
	var weak: Node = await _ally("vanguard", "01", "assault_cannon")
	_check(is_equal_approx(_v(weak).arm_power("right"), 11.0), "ally arm power is its own chassis + arm (%.1f)" % _v(weak).arm_power("right"))
	_check(weak.get_node("MechaAnimation")._two_hand.weight >= 1.0 and MechHands.of(weak).left_hand == null, "weak ally holds the assault cannon with both hands")
	var strong: Node = await _ally("titan", "04", "assault_cannon")
	_check(strong.get_node("MechaAnimation")._two_hand.weight == 0.0 and MechHands.of(strong).left_hand != null, "strong ally holds it in one hand and keeps the other gun")
	weak.queue_free()
	strong.queue_free()


func _v(mech: Node) -> Valkren:
	return ValkrenSpawner.valkren_of(mech)


func _test_text() -> void:
	var t: String = load("res://scripts/ui/hangar/hangar_part_text.gd").grip_text(_gun("assault_cannon"), 11.0, 17.0)
	_check(t == "GRIP: needs arm power 12.6 to one-hand | L TWO-HANDED (arm 11.0) | R ONE-HANDED (arm 17.0)", "hangar line: " + t)
