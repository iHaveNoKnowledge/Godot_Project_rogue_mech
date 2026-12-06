extends Node
## MODULE TRANSPLANT VERIFY (ADR 0006: modules move between frames at a base, removal costs credits).
## A. Away from a base nothing moves.
## B. At a base a module comes out of its socket into the inventory, and removal costs credits.
## C. A module fits only a compatible, empty socket; fitting is free.
## D. A transplant moves a module to another frame (removal paid); every refusal changes nothing.
## E. With too few credits, removal and transplant are refused.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignModuleTransplant = preload("res://scripts/systems/campaign_module_transplant.gd")
const FrameModuleSystem = preload("res://scripts/systems/frame_module_system.gd")
const CampaignPlayerMovement = preload("res://scripts/systems/campaign_player_movement.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MODULE_TRANSPLANT OK: " + name)
	else:
		_fails += 1
		printerr("MODULE_TRANSPLANT FAIL: " + name)


## A catalog module whose category fits the body (universal fits everything).
func _body_module() -> String:
	for id in FrameModuleSystem.MODULE_CATALOG:
		var cat := str(FrameModuleSystem.MODULE_CATALOG[id].get("category", ""))
		if cat == "universal" or cat == "torso" or cat == "body":
			return str(id)
	return ""


func _arm_module() -> String:
	for id in FrameModuleSystem.MODULE_CATALOG:
		if str(FrameModuleSystem.MODULE_CATALOG[id].get("category", "")) == "arm":
			return str(id)
	return ""


func _leg_module() -> String:
	for id in FrameModuleSystem.MODULE_CATALOG:
		if str(FrameModuleSystem.MODULE_CATALOG[id].get("category", "")) == "leg":
			return str(id)
	return ""


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	GlobalData.currency.credits = 2000
	FrameModuleSystem.init_slots_if_needed()
	var removal := int(CampaignC5Balance.load_default().module_removal_cost)
	var body_mod := _body_module()
	var leg_mod := _leg_module()
	_check(body_mod != "" and leg_mod != "" and _arm_module() != "", "setup: the catalog has a body, a leg and an arm module")

	# A: away from a base nothing moves.
	CampaignPlayerMovement.set_current_node_id("blk_07")
	FrameModuleSystem.install_module("body", 0, body_mod)
	var away := CampaignModuleTransplant.remove_module("body", 0)
	_check(not bool(away.get("ok", false)) and FrameModuleSystem.get_installed_module_id("body", 0) == body_mod, "A: away from a base a module cannot be removed")
	CampaignPlayerMovement.set_current_node_id("blk_01")

	# B: at the base a module comes out; removal costs credits.
	var c0 := GlobalData.currency.credits
	var out := CampaignModuleTransplant.remove_module("body", 0)
	_check(bool(out.get("ok", false)) and str(out.get("module_id", "")) == body_mod, "B: at a base a module comes out of its socket")
	_check(GlobalData.currency.credits == c0 - removal, "B: removing it costs %d credits" % removal)
	_check(GlobalData.weapons.module_inventory.has(body_mod) and FrameModuleSystem.get_installed_module_id("body", 0) == "", "B: the module is in the inventory and the socket is empty")
	_check(str(CampaignModuleTransplant.remove_module("body", 0).get("reason", "")) == "socket_empty", "B: an empty socket has nothing to remove")

	# C: fitting needs a compatible empty socket; fitting is free.
	var c1 := GlobalData.currency.credits
	var wrong := CampaignModuleTransplant.fit_module(leg_mod, "body", 0)
	_check(str(wrong.get("reason", "")) == "incompatible_slot" or str(wrong.get("reason", "")) == "not_in_inventory", "C: a leg module does not fit the body")
	var fit := CampaignModuleTransplant.fit_module(body_mod, "body", 1)
	_check(bool(fit.get("ok", false)) and FrameModuleSystem.get_installed_module_id("body", 1) == body_mod, "C: a body module fits an empty body socket")
	_check(GlobalData.currency.credits == c1, "C: fitting costs nothing")
	_check(not GlobalData.weapons.module_inventory.has(body_mod), "C: the fitted module leaves the inventory")
	_check(str(CampaignModuleTransplant.fit_module(body_mod, "body", 2).get("reason", "")) == "not_in_inventory", "C: a fitted module cannot be fitted twice")

	# D: a transplant moves a module to another frame; refusals change nothing. An arm module fits
	# either arm, so it moves from the left arm to the right one.
	var arm := _arm_module()
	FrameModuleSystem.install_module("arm_left", 0, arm)
	var c2 := GlobalData.currency.credits
	var bad := CampaignModuleTransplant.transplant("body", 1, "arm_right", 0)
	_check(str(bad.get("reason", "")) == "incompatible_slot" and FrameModuleSystem.get_installed_module_id("body", 1) == body_mod, "D: a body module cannot move to an arm; nothing moves")
	var tp := CampaignModuleTransplant.transplant("arm_left", 0, "arm_right", 0)
	_check(bool(tp.get("ok", false)) and FrameModuleSystem.get_installed_module_id("arm_right", 0) == arm and FrameModuleSystem.get_installed_module_id("arm_left", 0) == "", "D: an arm module moves from the left arm to the right arm")
	_check(GlobalData.currency.credits == c2 - removal, "D: the transplant pays the removal once")
	var same := CampaignModuleTransplant.transplant("arm_right", 0, "arm_right", 0)
	_check(str(same.get("reason", "")) == "same_socket" and FrameModuleSystem.get_installed_module_id("arm_right", 0) == arm, "D: a module cannot move onto its own socket, and nothing changes")

	# E: too few credits refuses removal and transplant; the module stays where it is.
	GlobalData.currency.credits = 5
	var poor := CampaignModuleTransplant.remove_module("arm_right", 0)
	_check(str(poor.get("reason", "")) == "insufficient_credits" and FrameModuleSystem.get_installed_module_id("arm_right", 0) == arm, "E: without credits the module stays in place")
	var poor_move := CampaignModuleTransplant.transplant("arm_right", 0, "arm_left", 0)
	_check(str(poor_move.get("reason", "")) == "insufficient_credits" and FrameModuleSystem.get_installed_module_id("arm_right", 0) == arm, "E: without credits a transplant is refused and changes nothing")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_MODULE_TRANSPLANT_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
