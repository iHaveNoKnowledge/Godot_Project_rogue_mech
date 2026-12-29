extends Node
## Every player mech owns its own equipment (MechGear). Opening, editing, damaging, saving or losing one mech never
## changes another; a build without a berth never lands on one; War Mode never reaches the campaign; old saves load.

const FIELDS := ["chassis_id", "power_core_id", "frame_upgrade_level", "part_damage", "scrap_patches", "frame_bindings", "frame_modules", "part_hit_meta", "weapon_loadout", "equipped_backpack"]

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("%s %s" % ["PASS" if ok else "FAIL", msg])


func _ready() -> void:
	_two_mechs()
	_test_values_stay_with_their_mech()
	_two_mechs()
	_test_wrong_berth_is_refused()
	_two_mechs()
	_test_new_build_is_nobodys()
	_two_mechs()
	_test_lost_mech_leaves_nothing()
	_two_mechs()
	_test_save_with_another_mech_open()
	_two_mechs()
	_test_old_save()
	_two_mechs()
	_test_sandbox()
	print("player_mech_ownership_verify: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


var a := ""
var b := ""


## A run with two parked mechs, `a` active and open.
func _two_mechs() -> void:
	GlobalData.reset_run_data()
	FleetSystem.add_ally_unit("ally_gm")  # a fleet of two parks four mechs
	FleetSystem.add_ally_unit("ally_gunner")
	a = GlobalData.hangar.active_hangar_mech_id
	b = str(HangarManager.build("Second", 2).get("id", ""))
	assert(a != "" and b != "" and a != b)


func _worn() -> MechGear:
	return GlobalData.weapons.worn


func _mark(n: int) -> void:
	var w := GlobalData.weapons
	w.chassis_id = ["standard", "vanguard", "titan"][n]
	w.power_core_id = ["combustion", "hybrid", "ancient"][n]
	w.frame_upgrade_level = n + 1
	w.part_damage = {"body": 0.1 * n}
	w.scrap_patches = {"body": [n]}
	w.frame_bindings = {"leg": n == 1}
	w.frame_modules = {"body": ["m%d" % n]}
	w.part_hit_meta = {"body": {"pos": Vector3(n, 0, 0), "radius": 0.5, "layer": "armor"}}
	w.weapon_loadout["left"] = "gun_%d" % n
	w.equipped_backpack = {"id": "pack_%d" % n}


func _values() -> Dictionary:
	var out := {}
	for f in FIELDS:
		var v: Variant = GlobalData.weapons.get(f)
		out[f] = v.duplicate(true) if v is Dictionary else v
	return out


func _test_values_stay_with_their_mech() -> void:
	_mark(1)
	var first := _values()
	HangarManager.switch_mech(b)
	_check(_worn().mech_id == b, "switching opens the other mech")
	_mark(2)
	var second := _values()
	HangarManager.switch_mech(a)
	for f in FIELDS:
		_check(GlobalData.weapons.get(f) == first[f], "%s of the first mech is its own after the second was changed" % f)
	HangarManager.switch_mech(b)
	for f in FIELDS:
		_check(GlobalData.weapons.get(f) == second[f], "%s of the second mech is its own" % f)
	var held: Dictionary = GlobalData.weapons.part_damage
	HangarManager.switch_mech(a)
	held["body"] = 0.9
	_check(is_equal_approx(float(GlobalData.weapons.part_damage["body"]), 0.1), "a kept reference to one mech's damage never reaches the other")


func _test_wrong_berth_is_refused() -> void:
	GlobalData.weapons.part_damage = {"body": 0.7}
	_check(not HangarManager.save_mech_state(b), "the open mech's gear is not saved over another mech")
	_check((HangarManager._find(b)["damage"] as Dictionary).get("body", 0.0) != 0.7, "the other berth is unchanged")
	# The customize page opens b while a stays the active mech; the end-of-page save must not write b into a.
	HangarManager.save_active()
	HangarManager.load_mech_state(b)
	GlobalData.weapons.part_damage = {"leg": 0.4}
	HangarManager.save_active()
	_check((HangarManager._find(a)["damage"] as Dictionary) == {"body": 0.7}, "saving while b is open leaves a alone")
	_check((HangarManager._find(b)["damage"] as Dictionary) == {"leg": 0.4}, "and saves b to b")
	_check(HangarManager.switch_mech(a) and _worn().mech_id == a, "going to the active mech opens it even when another was open")


func _test_new_build_is_nobodys() -> void:
	GlobalData.weapons.frame_modules = {"body": ["keep"]}
	HangarManager.save_active()
	var before: Dictionary = HangarManager._find(a).duplicate(true)
	GlobalData.clear_working_set()
	_check(_worn().is_draft and GlobalData.weapons.equipped_frames.is_empty() and GlobalData.weapons.frame_modules.is_empty(), "a new build starts empty, without the last mech's modules")
	_check(not HangarManager.save_active(), "a new build is saved to no berth")
	_check(HangarManager._find(a)["frame_modules"] == before["frame_modules"] and HangarManager._find(a)["frames"] == before["frames"], "the mech that was open keeps its frames and modules")
	GlobalData.weapons._ensure_default_frames()
	var c := str(HangarManager.build("Third", 0).get("id", ""))
	_check(c != "" and _worn().mech_id == c and not _worn().is_draft, "once registered, the build is the new mech")


func _test_lost_mech_leaves_nothing() -> void:
	GlobalData.weapons.part_damage = {"body": 1.0, "body_frame": 1.0}
	GlobalData.weapons.frame_bindings = {"body": true}
	HangarManager.remove_mech(a)
	_check(GlobalData.hangar.active_hangar_mech_id == b and _worn().mech_id == b, "the reserve is open after the loss")
	_check(GlobalData.weapons.part_damage.is_empty() and GlobalData.weapons.frame_bindings.is_empty(), "the wreck's damage and wraps are not on the reserve")


func _test_save_with_another_mech_open() -> void:
	_mark(1)
	HangarManager.save_active()
	HangarManager.load_mech_state(b)
	_mark(2)
	_check(GlobalData.save_run(), "a run saves while another berth's mech is open")
	GlobalData.reset_run_data()
	_check(GlobalData.load_run(), "it loads")
	_check(GlobalData.hangar.active_hangar_mech_id == a and _worn().mech_id == a, "the active mech is open after loading")
	_check(GlobalData.weapons.chassis_id == "vanguard" and is_equal_approx(float(GlobalData.weapons.part_damage["body"]), 0.1), "with its own chassis and damage")
	HangarManager.switch_mech(b)
	_check(GlobalData.weapons.chassis_id == "titan" and GlobalData.weapons.frame_upgrade_level == 3, "the other mech kept its edits")


## A save written before mechs had their own upgrade level, core, wraps and hit marks, and without worn_mech_id.
func _test_old_save() -> void:
	GlobalData.weapons.frame_upgrade_level = 3
	GlobalData.weapons.power_core_id = "hybrid"
	GlobalData.weapons.part_damage = {"arm_left": 0.25}
	GlobalData.save_run()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GlobalData.SAVE_PATH))
	data.erase("worn_mech_id")
	for mech: Dictionary in data["hangar_mechs"]:
		for key in ["frame_upgrade_level", "power_core_id", "frame_bindings", "part_hit_meta"]:
			mech.erase(key)
	var f := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	GlobalData.reset_run_data()
	_check(GlobalData.load_run(), "an old save loads")
	_check(_worn().mech_id == a and is_equal_approx(float(GlobalData.weapons.part_damage["arm_left"]), 0.25), "its equipment is the active mech's")
	GlobalData.weapons.frame_upgrade_level = 4
	HangarManager.switch_mech(b)
	_check(GlobalData.weapons.frame_upgrade_level == 3 and GlobalData.weapons.power_core_id == "hybrid", "a parked mech keeps the upgrade level and core that all mechs shared")


func _test_sandbox() -> void:
	_mark(1)
	var first := _values()
	GlobalData.save_run()
	var saved := FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	var stash := GlobalData.weapons.weapon_inventory.size()
	GlobalData.begin_sandbox((Hangars.test().list()[0] as Valkren).copy())
	var worn_body: Dictionary = GlobalData.weapons.equipped_parts.get("body", {})
	_check(str(worn_body.get("db_id", "")) == "tankmech_body", "the sandbox mech wears the test hangar's model")
	GlobalData.weapons.part_damage["body"] = 1.0
	LoadoutSystem.register_weapon("res://resources/mech/stock/weapon_machine_gun.tres")
	HangarManager.save_active()
	_check(not GlobalData.save_run() and FileAccess.get_file_as_string(GlobalData.SAVE_PATH) == saved, "nothing is written to the campaign save")
	GlobalData.end_sandbox()
	var same := true
	for field in FIELDS:
		same = same and GlobalData.weapons.get(field) == first[field]
	_check(same and _worn().mech_id == a and GlobalData.weapons.weapon_inventory.size() == stash, "the campaign mech and stash come back as they were")
	# War Mode really runs in one.
	var world := (load("res://scenes/war/war_world.tscn") as PackedScene).instantiate()
	add_child(world)
	_check(GlobalData.is_sandbox() and _worn().mech_id != a, "War Mode plays on a mech of its own")
	remove_child(world)
	world.free()
	_check(not GlobalData.is_sandbox() and _worn().mech_id == a, "and hands the campaign back when it closes")
