extends Node

## Weapon modules belong to one physical weapon (its weapon_inventory entry), not to a hand or the player.
## Covers the Extended Magazine size rule and that the module stays with its weapon.

const HORNET := "res://resources/mech/stock/weapon_m12_hornet.tres"
const SAWED := "res://resources/mech/stock/weapon_sawed_off.tres"
const EXT := "weapon_extended_magazine"
const WeaponManagerScript := preload("res://scripts/mecha/weapon_manager.gd")

var _checks: int = 0
var _fails: int = 0


func _check(condition: bool, msg: String) -> void:
	_checks += 1
	if condition:
		print("WEAPON_MODULE_OK: %s" % msg)
	else:
		_fails += 1
		print("WEAPON_MODULE_FAIL: %s" % msg)


func _ready() -> void:
	await get_tree().process_frame
	var w = GlobalData.weapons
	var saved := {
		"inv": w.weapon_inventory.duplicate(true), "load": w.weapon_loadout.duplicate(true),
		"mods": w.frame_modules.duplicate(true), "cargo": w.module_inventory.duplicate(true),
	}
	w.weapon_inventory = [
		{"uid": "t_a", "path": HORNET, "name": "A"}, {"uid": "t_b", "path": HORNET, "name": "B"},
		{"uid": "t_s", "path": SAWED, "name": "S"},
	]
	w.module_inventory = [EXT, EXT]
	w.weapon_loadout["left"] = "t_a"
	w.weapon_loadout["right"] = "t_b"
	w.weapon_loadout["carry"] = ["t_s"]

	# Fit on the weapon held in the left hand only.
	_check(bool(FrameModuleSystem.equip_from_inventory(EXT, "weapon_left").get("ok", false)), "module fits the held weapon")
	_check(FrameModuleSystem.weapon_modules("t_a") == [EXT], "module is stored on weapon A")
	_check(not FrameModuleSystem.weapon_modules("t_b").has(EXT), "same-model weapon B has no module")
	_check(FrameModuleSystem.magazine_size(LoadoutSystem.get_equipped_weapon("left")) == 78, "A: 60 rounds +30% = 78")
	_check(FrameModuleSystem.magazine_size(LoadoutSystem.get_equipped_weapon("right")) == 60, "B keeps 60")

	# Swap hands: the bonus follows the weapon.
	w.weapon_loadout["left"] = "t_b"
	w.weapon_loadout["right"] = "t_a"
	_check(FrameModuleSystem.magazine_size(LoadoutSystem.get_equipped_weapon("left")) == 60, "after a swap the left hand has no bonus")
	_check(FrameModuleSystem.magazine_size(LoadoutSystem.get_equipped_weapon("right")) == 78, "after a swap the bonus is in the right hand with A")

	# Put A away (or leave it on another mech): nothing follows the player.
	w.weapon_loadout["right"] = "t_s"
	w.weapon_loadout["carry"] = []
	_check(FrameModuleSystem.installed_entries_for_slot("weapon_right").is_empty(), "a new weapon does not inherit the module")
	_check(FrameModuleSystem.weapon_modules("t_a") == [EXT], "A keeps its module in storage")
	_check(FrameModuleSystem.owned_count(EXT) == 1, "the fitted copy did not return to the player")

	# Frame modules are a separate store and are not touched by any of this.
	FrameModuleSystem.init_slots_if_needed()
	var frame_before := {}
	for slot in ["body", "arm_left", "arm_right", "leg"]:
		frame_before[slot] = (w.frame_modules[slot] as Array).duplicate()
	w.module_inventory.append("cryo_heatsink_loop")
	_check(FrameModuleSystem.install_module("body", 0, "cryo_heatsink_loop"), "a frame module still fits the body")
	w.weapon_loadout["left"] = ""
	FrameModuleSystem.init_slots_if_needed()
	_check(FrameModuleSystem.get_installed_module_id("body", 0) == "cryo_heatsink_loop", "changing weapons leaves the frame module in place")
	_check(FrameModuleSystem.has_module("cryo_heatsink_loop"), "the frame module still counts for the mech")
	for slot in ["arm_left", "arm_right", "leg"]:
		_check(w.frame_modules[slot] == frame_before[slot], "%s frame sockets unchanged" % slot)

	# At least one round for a 2-round gun.
	FrameModuleSystem.equip_from_inventory(EXT, "weapon_right")
	_check(FrameModuleSystem.magazine_size(LoadoutSystem.get_equipped_weapon("right")) == 3, "sawed-off: 2 rounds +30% = 3")

	# In battle: two copies of one model keep their own identity through a sync.
	w.weapon_loadout["left"] = ""
	w.weapon_loadout["right"] = ""
	w.weapon_loadout["carry"] = ["t_b", "t_a"]
	var wm = WeaponManagerScript.new()
	wm.carry = LoadoutSystem.get_carry_weapons()
	wm.left_hand = wm.carry.pop_back()
	_check(wm.get_magazine_size(wm.left_hand) == 78 and wm._core_for_weapon(wm.left_hand).ammo == 78, "A drawn from the back starts with 78")
	wm.sync_loadout_to_global()
	_check(str(w.weapon_loadout["left"]) == "t_a" and w.weapon_loadout["carry"] == ["t_b"], "sync keeps A in hand and B on the back")
	wm.free()

	# Older saves kept the module on the hand.
	w.weapon_inventory = [{"uid": "t_a", "path": HORNET, "name": "A"}]
	w.weapon_loadout["left"] = "t_a"
	w.weapon_loadout["carry"] = []
	w.frame_modules["weapon_left"] = [EXT]
	FrameModuleSystem.init_slots_if_needed()
	_check(FrameModuleSystem.weapon_modules("t_a") == [EXT] and not w.frame_modules.has("weapon_left"), "an old per-hand module moves onto the weapon")

	w.weapon_inventory = saved["inv"]
	w.weapon_loadout = saved["load"]
	w.frame_modules = saved["mods"]
	w.module_inventory = saved["cargo"]
	print("WEAPON_MODULE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
