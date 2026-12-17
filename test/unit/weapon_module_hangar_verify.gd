extends Node

## Hangar WEAPON MODULES box: shown on the hand tabs only, fits and removes a module on the held weapon.

const EXT := "weapon_extended_magazine"

var _checks: int = 0
var _fails: int = 0


func _check(condition: bool, msg: String) -> void:
	_checks += 1
	if not condition:
		_fails += 1
		push_error("FAIL: " + msg)


func _ready() -> void:
	await get_tree().process_frame
	GlobalData.reset_run_data()
	GlobalData.current_campaign_scenario_id = ""
	var uid := LoadoutSystem.register_weapon("res://resources/mech/stock/weapon_m12_hornet.tres")
	var blade := LoadoutSystem.register_weapon("res://resources/mech/stock/weapon_heat_blade.tres")
	LoadoutSystem.set_hand_weapon("left", uid)
	LoadoutSystem.set_hand_weapon("right", blade)
	GlobalData.weapons.module_inventory = [EXT]

	var ctrl: Node = load("res://scenes/ui/hangar_scene.tscn").instantiate()
	add_child(ctrl)
	await get_tree().process_frame
	await get_tree().process_frame
	var panel: HangarWeaponModulePanel = ctrl.weapon_module_panel
	_check(panel != null and panel.box != null, "controller builds the weapon module box")

	ctrl.slot_panel.select("body")
	_check(not panel.box.visible, "body tab hides the box")
	ctrl.current_mode = "attachment"
	ctrl.slot_panel.select("weapon_left")
	_check(panel.box.visible, "weapon tab shows the box")
	_check(ctrl.current_mode == "armor", "a leftover frame-mods page does not hide the weapon list")
	_check(not ctrl.visible_weapon_indices.is_empty(), "the weapon list is filled")

	panel.fit("weapon_left", EXT)
	_check(FrameModuleSystem.weapon_modules(uid) == [EXT], "FIT stores the module on the held weapon")
	_check(FrameModuleSystem.owned_count(EXT) == 0, "FIT uses up the owned copy")
	_check(panel.blocked_reason("weapon_left", EXT) != "", "a full weapon refuses another module")
	_check(panel.blocked_reason("weapon_right", EXT) != "", "a blade refuses a magazine module")

	panel.remove("weapon_left", 0)
	_check(not FrameModuleSystem.weapon_modules(uid).has(EXT) and FrameModuleSystem.owned_count(EXT) == 1, "REMOVE returns it to the inventory")

	ctrl.queue_free()
	await get_tree().process_frame
	print("WEAPON_MODULE_HANGAR_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
