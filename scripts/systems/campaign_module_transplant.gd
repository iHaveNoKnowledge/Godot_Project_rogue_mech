class_name CampaignModuleTransplant
extends RefCounted

## ---------------------------------------------------------------------------
## MODULE TRANSPLANT (ADR 0006: a frame's modules can be moved to another frame's socket).
##
## A module sits in a socket of the frame. It is removed and fitted only in the hangar, at a
## base (the rule every change to a mech follows, CampaignFieldMechRule). Removing a module
## costs credits per module (balance: module_removal_cost, PROVISIONAL); fitting it onto
## another frame is free. A module fits only a slot of its category (FrameModuleSystem).
##
## Owns no state: it orders FrameModuleSystem (the one module store) and the credits.
## ---------------------------------------------------------------------------


static func _balance() -> CampaignC5Balance:
	return CampaignC5Balance.load_default()


## Takes the module out of a socket into the module inventory, paying the removal cost.
static func remove_module(slot: String, socket_index: int) -> Dictionary:
	var rule := CampaignFieldMechRule.check()
	if not bool(rule.get("ok", false)):
		return {"ok": false, "reason": str(rule.get("reason", "not_at_base"))}
	var module_id := FrameModuleSystem.get_installed_module_id(slot, socket_index)
	if module_id == "":
		return {"ok": false, "reason": "socket_empty", "slot": slot, "socket": socket_index}
	var cost := _removal_cost()
	if cost > 0 and not GlobalData.currency.try_spend_credits(cost):
		return {"ok": false, "reason": "insufficient_credits", "cost": cost}
	var removed := FrameModuleSystem.uninstall_module(slot, socket_index)
	return {"ok": true, "reason": "", "module_id": removed, "cost": cost}


## Fits a module from the inventory into an empty socket of a compatible slot. Free.
static func fit_module(module_id: String, slot: String, socket_index: int) -> Dictionary:
	var rule := CampaignFieldMechRule.check()
	if not bool(rule.get("ok", false)):
		return {"ok": false, "reason": str(rule.get("reason", "not_at_base"))}
	var check := _check_fit(module_id, slot, socket_index)
	if not check.is_empty():
		return check
	if not FrameModuleSystem.install_module(slot, socket_index, module_id):
		return {"ok": false, "reason": "install_failed"}
	return {"ok": true, "reason": "", "module_id": module_id, "slot": slot, "socket": socket_index}


## Moves a module from one socket to another: removal (paid) then fitting (free). Every check
## runs first, so a refused move changes nothing.
static func transplant(from_slot: String, from_socket: int, to_slot: String, to_socket: int) -> Dictionary:
	var rule := CampaignFieldMechRule.check()
	if not bool(rule.get("ok", false)):
		return {"ok": false, "reason": str(rule.get("reason", "not_at_base"))}
	var module_id := FrameModuleSystem.get_installed_module_id(from_slot, from_socket)
	if module_id == "":
		return {"ok": false, "reason": "socket_empty"}
	if from_slot == to_slot and from_socket == to_socket:
		return {"ok": false, "reason": "same_socket"}
	var category := str(FrameModuleSystem.get_module(module_id).get("category", "universal"))
	if not FrameModuleSystem.is_slot_compatible(category, to_slot):
		return {"ok": false, "reason": "incompatible_slot"}
	if FrameModuleSystem.get_installed_module_id(to_slot, to_socket) != "":
		return {"ok": false, "reason": "socket_occupied"}
	var cost := _removal_cost()
	if GlobalData.currency.credits < cost:
		return {"ok": false, "reason": "insufficient_credits", "cost": cost}
	var out := remove_module(from_slot, from_socket)
	if not bool(out.get("ok", false)):
		return out
	var fitted := fit_module(module_id, to_slot, to_socket)
	if not bool(fitted.get("ok", false)):
		# Cannot happen after the checks above; put the module back and refund the cost.
		FrameModuleSystem.install_module(from_slot, from_socket, module_id)
		GlobalData.currency.gain_credits(cost)
		return fitted
	return {"ok": true, "reason": "", "module_id": module_id, "cost": cost, "from": [from_slot, from_socket], "to": [to_slot, to_socket]}


## The removal cost applies in a campaign; the free hangar outside one charges nothing.
static func _removal_cost() -> int:
	if str(GlobalData.current_campaign_scenario_id) == "":
		return 0
	return maxi(_balance().module_removal_cost, 0)


static func _check_fit(module_id: String, slot: String, socket_index: int) -> Dictionary:
	if FrameModuleSystem.get_module(module_id).is_empty():
		return {"ok": false, "reason": "unknown_module", "module_id": module_id}
	if not GlobalData.weapons.module_inventory.has(module_id):
		return {"ok": false, "reason": "not_in_inventory", "module_id": module_id}
	var category := str(FrameModuleSystem.get_module(module_id).get("category", "universal"))
	if not FrameModuleSystem.is_slot_compatible(category, slot):
		return {"ok": false, "reason": "incompatible_slot"}
	if socket_index < 0 or socket_index >= FrameModuleSystem.get_socket_count(slot):
		return {"ok": false, "reason": "no_such_socket"}
	if FrameModuleSystem.get_installed_module_id(slot, socket_index) != "":
		return {"ok": false, "reason": "socket_occupied"}
	return {}
