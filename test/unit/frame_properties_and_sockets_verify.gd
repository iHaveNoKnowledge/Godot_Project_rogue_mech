extends Node

const FrameModuleSystem = preload("res://scripts/systems/frame_module_system.gd")

var _failed := false

func _check(condition: bool, msg: String) -> void:
	if not condition:
		_failed = true
		push_error("FAIL: %s" % msg)
		print("FAIL: %s" % msg)
	else:
		print("PASS: %s" % msg)

func _ready() -> void:
	print("--- BEGIN FRAME PROPERTIES, DYNAMIC CAMERA & TOP BAR VERIFY ---")

	# 1. Verify Dynamic Camera Orbits in HangarGaragePanel
	var garage := HangarGaragePanel.new()
	# Camera conventions follow MechaScaleSystem.HANGAR_CAM and AGENTS.md (backward = +Z).
	garage.update_camera_focus("body")
	var body_look_y: float = garage.cam_look_target.y

	garage.update_camera_focus("arm_left")
	_check(garage.cam_look_target.x < -0.5, "arm_left looks toward left arm (-X)")
	_check(garage.cam_target_pos.x < 0.0, "arm_left camera sits on the left arm's side (-X)")

	garage.update_camera_focus("arm_right")
	_check(garage.cam_look_target.x > 0.5, "arm_right looks toward right arm (+X)")
	_check(garage.cam_target_pos.x > 0.0, "arm_right camera sits on the right arm's side (+X)")

	garage.update_camera_focus("leg_left")
	_check(garage.cam_look_target.x < -0.2 and garage.cam_look_target.y < body_look_y, "leg_left looks toward lower left leg")

	garage.update_camera_focus("leg_right")
	_check(garage.cam_look_target.x > 0.2 and garage.cam_look_target.y < body_look_y, "leg_right looks toward lower right leg")

	garage.update_camera_focus("weapon_carry")
	_check(garage.cam_target_pos.z > 2.0, "weapon_carry orbits behind mecha backpack (+Z is backward)")

	# 2. The one module catalog (FrameModuleSystem.MODULE_CATALOG) holds the frame properties.
	_check(FrameModuleSystem.MODULE_CATALOG.size() >= 10, "The module catalog holds the frame properties (size >= 10)")
	var body_entry := FrameModuleSystem.get_module("mod_reactor_fission")
	_check(not body_entry.is_empty(), "Fission Power Core exists in the module catalog")
	_check(float(body_entry.get("effects", {}).get("energy_bonus", 0.0)) >= 1000.0, "Power Core provides +1000 Energy bonus")
	_check(not FrameModuleSystem.get_module("mod_flight_booster").is_empty(), "Flight Booster exists in the module catalog")

	# 3. Sockets: owned modules are fitted into a section's sockets, and no more than the sockets allow.
	var slot := "body"
	var sockets := FrameModuleSystem.get_socket_count(slot)
	GlobalData.weapons.module_inventory = []
	FrameModuleSystem.init_slots_if_needed()
	for i in range(sockets):
		GlobalData.weapons.module_inventory.append("mod_reactor_fission")
	for i in range(sockets):
		var r := FrameModuleSystem.equip_from_inventory("mod_reactor_fission", slot)
		_check(bool(r.get("ok", false)), "Module %d fits a body socket" % (i + 1))
	_check(GlobalData.get_equipped_frame_mods_for_slot(slot).size() == sockets, "Every body socket holds one module")
	GlobalData.weapons.module_inventory.append("mod_reactor_fission")
	_check(str(FrameModuleSystem.equip_from_inventory("mod_reactor_fission", slot).get("reason", "")) == "sockets_full", "A full section refuses one more module")

	# Unequip one: it returns to the inventory and a socket is free again.
	var at := FrameModuleSystem.find_fitted("mod_reactor_fission", slot)
	_check(bool(FrameModuleSystem.unequip_at(slot, at).get("ok", false)), "A fitted module can be taken out")
	_check(GlobalData.get_equipped_frame_mods_for_slot(slot).size() == sockets - 1, "Taking one out frees one socket")

	print("--- FRAME PROPERTIES, DYNAMIC CAMERA & TOP BAR VERIFY COMPLETE: %s ---" % ("FAIL" if _failed else "ALL PASSED"))
	if _failed:
		get_tree().quit(1)
	else:
		get_tree().quit(0)
