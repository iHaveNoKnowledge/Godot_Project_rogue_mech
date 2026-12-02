class_name Valkren
extends Resource
## One assembled Valkren mech: frames, modules and armor per slot.
## Every assembly method returns {"ok": bool, "reason": String, "removed": Array}.
## On failure the mech is unchanged and "removed" is empty.

const R_OK := "ok"
const R_UNKNOWN := "unknown_part"
const R_WRONG_SLOT := "wrong_slot"
const R_OCCUPIED := "occupied"
const R_EMPTY := "empty"
const R_NO_FRAME := "no_frame"
const R_BAD_SOCKET := "bad_socket"
const R_INCOMPATIBLE := "incompatible"
const R_TECH_UNSUPPORTED := "tech_unsupported"
const R_TECH_LOCKED := "tech_locked"

const FRAME_SLOTS := ["body", "arm_left", "arm_right", "leg"]

var id: String = ""
var display_name: String = ""
var model_id: String = ""
## slot -> FrameItem
var frames: Dictionary = {}
## slot -> Array of ModuleItem, one entry per socket; null = empty socket
var modules: Dictionary = {}
## slot -> ArmorItem
var armor: Dictionary = {}

# Per-mech fields kept for later phases (10.5).
var chassis_id := "standard"
var archetype := 1
var attachments: Array = []
var ammo_loadout: Dictionary = {}
var frame_bindings: Dictionary = {}
var power_core_id: String = ""
var frame_upgrade_level: int = 0
var scrap_patches: Dictionary = {}


func _init() -> void:
	id = ValkrenPart.new_uid("valkren")


func install_frame(slot: String, item: FrameItem) -> Dictionary:
	if item == null:
		return _fail(R_UNKNOWN)
	if item.slot != slot:
		return _fail(R_WRONG_SLOT)
	if frames.has(slot):
		return _fail(R_OCCUPIED)
	frames[slot] = item
	var socket_count: int = FrameSystem.get_frame_module_slots(item.definition(), slot)
	var sockets: Array = []
	sockets.resize(socket_count)
	modules[slot] = sockets
	return _ok()


## Removes the frame in `slot`, then its installed modules, then its armor.
## Task 3 extends this with the hand weapon for an arm slot.
func remove_frame(slot: String) -> Dictionary:
	if not frames.has(slot):
		return _fail(R_EMPTY)
	var removed: Array = [frames[slot]]
	var sockets: Array = modules.get(slot, [])
	for module: Variant in sockets:
		if module != null:
			removed.append(module)
	if armor.has(slot):
		removed.append(armor[slot])
	frames.erase(slot)
	modules.erase(slot)
	armor.erase(slot)
	return _ok(removed)


func install_module(slot: String, socket: int, item: ModuleItem) -> Dictionary:
	if item == null:
		return _fail(R_UNKNOWN)
	if not frames.has(slot):
		return _fail(R_NO_FRAME)
	if not FrameModuleSystem.is_slot_compatible(item.category(), slot):
		return _fail(R_INCOMPATIBLE)
	var sockets: Array = modules[slot]
	if socket < 0 or socket >= sockets.size():
		return _fail(R_BAD_SOCKET)
	if sockets[socket] != null:
		return _fail(R_OCCUPIED)
	sockets[socket] = item
	return _ok()


func remove_module(slot: String, socket: int) -> Dictionary:
	if not frames.has(slot):
		return _fail(R_NO_FRAME)
	var sockets: Array = modules[slot]
	if socket < 0 or socket >= sockets.size():
		return _fail(R_BAD_SOCKET)
	if sockets[socket] == null:
		return _fail(R_EMPTY)
	var removed: Array = [sockets[socket]]
	sockets[socket] = null
	return _ok(removed)


## `policy` receives an item's tech id and returns whether the technology is
## unlocked. It is only consulted for items with a non-empty tech id.
func equip_armor(slot: String, item: ArmorItem, policy: Callable = Callable()) -> Dictionary:
	if item == null:
		return _fail(R_UNKNOWN)
	if item.slot != slot:
		return _fail(R_WRONG_SLOT)
	if not frames.has(slot):
		return _fail(R_NO_FRAME)
	if armor.has(slot):
		return _fail(R_OCCUPIED)
	var tech := item.tech_id()
	if tech != "":
		if policy.is_valid() and not bool(policy.call(tech)):
			return _fail(R_TECH_LOCKED)
		var frame: FrameItem = frames[slot]
		var compat: Dictionary = FrameSystem.evaluate_technology_compatibility(frame.definition(), tech, installed_module_ids())
		if not bool(compat["is_supported"]):
			return _fail(R_TECH_UNSUPPORTED)
	armor[slot] = item
	return _ok()


func unequip_armor(slot: String) -> Dictionary:
	if not armor.has(slot):
		return _fail(R_EMPTY)
	var removed: Array = [armor[slot]]
	armor.erase(slot)
	return _ok(removed)


func installed_module_ids() -> Array:
	var ids: Array = []
	for slot: Variant in modules:
		var sockets: Array = modules[slot]
		for module: Variant in sockets:
			if module != null:
				ids.append((module as ModuleItem).module_id)
	return ids


func is_complete() -> bool:
	return frames.has("body") and frames.has("leg")


## The shared frame type of all four frames, or "" if any is missing or they differ.
func frame_type() -> String:
	var found := ""
	for slot: String in FRAME_SLOTS:
		if not frames.has(slot):
			return ""
		var current: String = (frames[slot] as FrameItem).frame_type()
		if found == "":
			found = current
		elif current != found:
			return ""
	return found


func _ok(removed: Array = []) -> Dictionary:
	return {"ok": true, "reason": R_OK, "removed": removed}


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "removed": []}
