extends Node
## ONE MODULE STORE VERIFY (owner decision 2026-12-07: modules belong to a frame; one module system).
## A. A module is fitted from the owner's inventory into an empty, compatible socket; not owned, wrong
##    slot and full sockets are refused and change nothing.
## B. Taking a module out of its socket returns it to the inventory and clears its place.
## C. A fitted module weighs once in the loadout: no second copy in an attachments list.
## D. Where a module sits on the mech is saved and loaded with the run.
## E. The old duplicates are gone: one module catalog, no attachments list, no attachment catalog.
## F. Armour carries no modules.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const FrameModuleSystem = preload("res://scripts/systems/frame_module_system.gd")
const LoadoutSystem = preload("res://scripts/systems/loadout_system.gd")
const SaveGameIO = preload("res://scripts/systems/save_game_io.gd")
const ArmorSystem = preload("res://scripts/systems/armor_system.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MODULE_STORE OK: " + name)
	else:
		_fails += 1
		printerr("MODULE_STORE FAIL: " + name)


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	FrameModuleSystem.init_slots_if_needed()
	GlobalData.weapons.frame_modules = {}
	GlobalData.weapons.module_placements = {}
	GlobalData.weapons.module_inventory = []
	FrameModuleSystem.init_slots_if_needed()

	# Modules with a real weight, so the weight checks mean something.
	var arm := ""
	var leg := ""
	for id in FrameModuleSystem.MODULE_CATALOG:
		var entry: Dictionary = FrameModuleSystem.MODULE_CATALOG[id]
		var cat := str(entry.get("category", ""))
		if float(entry.get("weight", 0.0)) <= 0.0:
			continue
		if cat == "arm" and arm == "":
			arm = str(id)
		if cat == "leg" and leg == "":
			leg = str(id)
	_check(arm != "" and leg != "", "setup: the catalog has an arm and a leg module")

	# A: fit from inventory; refusals.
	_check(str(FrameModuleSystem.equip_from_inventory(arm, "arm_left").get("reason", "")) == "not_owned", "A: a module the owner does not have cannot be fitted")
	GlobalData.weapons.module_inventory.append(arm)
	_check(str(FrameModuleSystem.equip_from_inventory(arm, "leg").get("reason", "")) == "incompatible_slot", "A: an arm module does not fit a leg")
	var fit := FrameModuleSystem.equip_from_inventory(arm, "arm_left")
	_check(bool(fit.get("ok", false)) and FrameModuleSystem.find_fitted(arm, "arm_left") >= 0, "A: an owned arm module fits an empty arm socket")
	_check(GlobalData.weapons.module_inventory.find(arm) == -1, "A: the fitted module leaves the inventory")
	var sockets := FrameModuleSystem.get_socket_count("arm_left")
	for i in range(sockets):
		if FrameModuleSystem.get_installed_module_id("arm_left", i) == "":
			GlobalData.weapons.module_inventory.append(arm)
			FrameModuleSystem.equip_from_inventory(arm, "arm_left")
	GlobalData.weapons.module_inventory.append(arm)
	_check(str(FrameModuleSystem.equip_from_inventory(arm, "arm_left").get("reason", "")) == "sockets_full", "A: a full section takes no more modules, even an owned one")

	# B: take out, back to the inventory, place cleared.
	GlobalData.weapons.module_inventory.append(leg)
	var leg_fit := FrameModuleSystem.equip_from_inventory(leg, "leg")
	_check(bool(leg_fit.get("ok", false)), "B: a leg module fits a leg socket")
	var at := FrameModuleSystem.find_fitted(leg, "leg")
	var off := FrameModuleSystem.unequip_at("leg", at)
	_check(bool(off.get("ok", false)) and GlobalData.weapons.module_inventory.has(leg), "B: taking a module out returns it to the inventory")
	_check(FrameModuleSystem.placement_entry("leg", at).is_empty(), "B: the socket's place is cleared when its module leaves")

	# C: a fitted module weighs once.
	GlobalData.weapons.module_inventory.append(arm)
	FrameModuleSystem.equip_from_inventory(arm, "arm_right")
	var entries := FrameModuleSystem.installed_entries()
	var arm_weight := float(FrameModuleSystem.view(arm).get("weight", 0.0))
	var counted := 0
	for e in entries:
		if str((e as Dictionary).get("id", "")) == arm:
			counted += 1
	_check(counted >= 1, "C: the fitted module shows in the installed entries")
	var before := LoadoutSystem.get_total_mecha_weight()
	GlobalData.weapons.module_inventory.append(leg)
	FrameModuleSystem.equip_from_inventory(leg, "leg")
	var after := LoadoutSystem.get_total_mecha_weight()
	var leg_weight := float(FrameModuleSystem.view(leg).get("weight", 0.0))
	_check(leg_weight > 0.0 and is_equal_approx(after - before, leg_weight), "C: fitting a module adds its weight once (%.1f kg)" % leg_weight)
	_check(arm_weight > 0.0, "C: the arm module has a weight to count (%.1f kg)" % arm_weight)

	# D: placements survive a save round-trip.
	FrameModuleSystem.set_placement("arm_right", FrameModuleSystem.find_fitted(arm, "arm_right"), {"position": Vector3(0.2, -0.1, -0.3), "rotation": Vector3(0, 0.5, 0), "scale": Vector3.ONE})
	var saved := SaveGameIO.serialize_module_placements()
	GlobalData.weapons.module_placements = {}
	GlobalData.weapons.module_placements = SaveGameIO.deserialize_module_placements(saved)
	var back := FrameModuleSystem.placement_of("arm_right", FrameModuleSystem.find_fitted(arm, "arm_right"))
	_check(back.get("position", Vector3.ZERO).is_equal_approx(Vector3(0.2, -0.1, -0.3)), "D: a module's place on the mech survives a save round-trip")

	# E: the duplicates are gone.
	_check(not ("attachments" in GlobalData.weapons), "E: the weapon state has no attachments list")
	_check(not ("frame_property_catalog" in GlobalData), "E: GlobalData has no second module catalog")
	_check(not ("attachment_catalog" in GlobalData), "E: GlobalData has no attachment catalog")
	_check(FrameModuleSystem.MODULE_CATALOG.has("mod_reactor_fission") and FrameModuleSystem.MODULE_CATALOG.has("mod_flight_booster"), "E: the module catalog keeps the old frame properties")

	# F: armour carries no modules.
	var plate := ArmorSystem.make_armor_instance_from_catalog("line_body")
	_check(not plate.is_empty() and not plate.has("modules") and not plate.has("frame_modules"), "F: an armour plate carries no modules")
	GlobalData.weapons.armor_inventory.erase(plate)

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("MODULE_SINGLE_STORE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
