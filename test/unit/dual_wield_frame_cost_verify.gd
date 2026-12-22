extends Node
## Holding a gun in each hand must not eat the physics frame. The grip check runs every physics frame, so
## anything expensive behind the arm / leg / mech power getters shows up as stutter.

const TRAINING_SCENE := "res://scenes/training/training_room.tscn"
const SAMPLES := 100
## Average cost of one MechaAnimation physics step. A 60 Hz frame has 16.7 ms for everything.
const BUDGET_USEC := 5000.0

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("DUAL_WIELD_COST_OK: " + test_name)
	else:
		_fails += 1
		printerr("DUAL_WIELD_COST_FAIL: " + test_name)


func _ready() -> void:
	var room := (load(TRAINING_SCENE) as PackedScene).instantiate()
	add_child(room)
	await get_tree().process_frame
	var wm: Node = room.get("weapon_manager")
	var anim: Node = (room.get("player_mecha") as Node).find_children("MechaAnimation", "", true, false)[0]

	var gun := 0
	var paths: Array = room.get("_weapon_paths")
	for i in paths.size():
		var w := load(str(paths[i])) as WeaponPart
		if w != null and not w.two_handed and w.weapon_type != WeaponPart.WeaponType.MELEE \
				and w.weapon_type != WeaponPart.WeaponType.SHIELD:
			gun = i + 1
			break
	room.call("set_hand_weapon", "left", gun)
	room.call("set_hand_weapon", "right", gun)
	_check(wm.get("left_hand") != null and wm.get("right_hand") != null, "a gun is held in each hand")

	var start := Time.get_ticks_usec()
	for i in SAMPLES:
		anim.call("_physics_process", 1.0 / 60.0)
	var avg := float(Time.get_ticks_usec() - start) / SAMPLES
	_check(avg < BUDGET_USEC, "animation step with two guns averages %.0f us (budget %.0f)" % [avg, BUDGET_USEC])

	# The power getters skip the speed / load math; they must still report the chassis power.
	var chassis_before: String = GlobalData.weapons.chassis_id
	for chassis in ["standard", "titan", "vanguard", "aegis", "brawler"]:
		GlobalData.weapons.chassis_id = chassis
		var power := float(LoadoutSystem.get_chassis_stats().get("power", -1.0))
		_check(is_equal_approx(GlobalData.get_arm_power(""), power), "%s arm power base is the chassis power %.1f" % [chassis, power])
	GlobalData.weapons.chassis_id = chassis_before

	print("DUAL_WIELD_COST SUMMARY: %d checks, %d failed" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
