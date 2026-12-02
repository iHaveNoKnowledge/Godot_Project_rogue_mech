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
const R_BAD_MOUNT := "bad_mount"
const R_ARM_DESTROYED := "arm_destroyed"
const R_OVERWEIGHT := "overweight"

const FRAME_SLOTS := ["body", "arm_left", "arm_right", "leg"]
const HAND_MOUNTS := ["left", "right"]
const SHOULDER_MOUNTS := ["shoulder_left", "shoulder_right"]
## Arm slot -> the hand mount whose weapon leaves with that arm.
const ARM_SLOT_MOUNT := {"arm_left": "left", "arm_right": "right"}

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

## Back-mounted pack, or null.
var backpack: BackpackItem = null
## mount ("left", "right", "shoulder_left", "shoulder_right") -> WeaponItem
var weapons: Dictionary = {}
## Carried weapons ("carry" mount), in order.
var carry: Array = []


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


## Removes the frame in `slot`, then its installed modules, then its armor,
## then (for an arm) the weapon in that hand.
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
	if ARM_SLOT_MOUNT.has(slot) and weapons.has(ARM_SLOT_MOUNT[slot]):
		removed.append(weapons[ARM_SLOT_MOUNT[slot]])
		weapons.erase(ARM_SLOT_MOUNT[slot])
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
		var tech_reason := _tech_reason(slot, tech, policy)
		if tech_reason != R_OK:
			return _fail(tech_reason)
	armor[slot] = item
	return _ok()


func unequip_armor(slot: String) -> Dictionary:
	if not armor.has(slot):
		return _fail(R_EMPTY)
	var removed: Array = [armor[slot]]
	armor.erase(slot)
	return _ok(removed)


## `mount` is a hand ("left"/"right"), a shoulder, or "carry" (appends to the list).
## `policy` is the same technology policy as equip_armor.
func equip_weapon(mount: String, item: WeaponItem, policy: Callable = Callable()) -> Dictionary:
	if not (mount in HAND_MOUNTS or mount in SHOULDER_MOUNTS or mount == "carry"):
		return _fail(R_BAD_MOUNT)
	if item == null:
		return _fail(R_UNKNOWN)
	var is_hand: bool = mount in HAND_MOUNTS
	if is_hand:
		var arm_slot := "arm_" + mount
		if not frames.has(arm_slot):
			return _fail(R_NO_FRAME)
		if (frames[arm_slot] as FrameItem).is_destroyed():
			return _fail(R_ARM_DESTROYED)
	if weapons.has(mount):
		return _fail(R_OCCUPIED)
	if (is_hand or mount == "carry") and carry_weight() + item.weight() > carry_capacity():
		return _fail(R_OVERWEIGHT)
	var tech := item.tech_id()
	if tech != "":
		var tech_frame: String = "arm_" + mount if is_hand else "body"
		var tech_reason := _tech_reason(tech_frame, tech, policy)
		if tech_reason != R_OK:
			return _fail(tech_reason)
	if mount == "carry":
		carry.append(item)
	else:
		weapons[mount] = item
	return _ok()


## Removes a hand or shoulder weapon by mount, or the carry entry at `carry_index`.
func unequip_weapon(mount: String, carry_index: int = -1) -> Dictionary:
	if mount == "carry":
		if carry_index < 0 or carry_index >= carry.size():
			return _fail(R_EMPTY)
		var carried: WeaponItem = carry[carry_index]
		carry.remove_at(carry_index)
		return _ok([carried])
	if not (mount in HAND_MOUNTS or mount in SHOULDER_MOUNTS):
		return _fail(R_BAD_MOUNT)
	if not weapons.has(mount):
		return _fail(R_EMPTY)
	var removed: Array = [weapons[mount]]
	weapons.erase(mount)
	return _ok(removed)


func equip_backpack(item: BackpackItem) -> Dictionary:
	if item == null:
		return _fail(R_UNKNOWN)
	if backpack != null:
		return _fail(R_OCCUPIED)
	backpack = item
	return _ok()


func unequip_backpack() -> Dictionary:
	if backpack == null:
		return _fail(R_EMPTY)
	var removed: Array = [backpack]
	backpack = null
	return _ok(removed)


## FIELD_PACK_BASE_CAPACITY + each frame's carry_bonus + the backpack's carry_bonus.
func carry_capacity() -> float:
	var total: float = GlobalData.FIELD_PACK_BASE_CAPACITY
	for slot: String in frames:
		total += FrameSystem.get_frame_carry_capacity((frames[slot] as FrameItem).definition())
	if backpack != null:
		total += backpack.carry_bonus()
	return total


## Hand weapons plus carried weapons. Shoulder weapons and the backpack do not count.
func carry_weight() -> float:
	var total := 0.0
	for mount: String in HAND_MOUNTS:
		if weapons.has(mount):
			total += (weapons[mount] as WeaponItem).weight()
	for item: Variant in carry:
		total += (item as WeaponItem).weight()
	return total


func stats() -> Dictionary:
	var frame_hp := 0.0
	for slot: String in frames:
		frame_hp += FrameSystem.get_frame_hp((frames[slot] as FrameItem).definition())
	return {"carry_capacity": carry_capacity(), "carry_weight": carry_weight(), "frame_hp": frame_hp}


## Drawing data, same shape as TrainingRoomController.build_loadout().
## The armor gets a "color" only when `paint.a > 0`.
func to_loadout(paint: Color = Color(0, 0, 0, 0)) -> Dictionary:
	var loadout: Dictionary = {}
	for slot: String in GlobalData.MECHA_SLOTS:
		var frame_entry: Dictionary = {}
		if frames.has(slot):
			frame_entry = (frames[slot] as FrameItem).definition().duplicate(true)
		var armor_entry: Dictionary = {}
		if armor.has(slot):
			var armor_def: Dictionary = (armor[slot] as ArmorItem).definition()
			if not armor_def.is_empty():
				armor_entry = armor_def.duplicate(true)
				armor_entry["equipped"] = true
				if paint.a > 0.0:
					armor_entry["color"] = paint
		loadout[slot] = {"frame": frame_entry, "armor": armor_entry}
	return loadout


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


## Technology rule shared by armor and weapons. `frame_slot` is the frame that
## carries the part (an arm for hand weapons, the body otherwise).
func _tech_reason(frame_slot: String, tech: String, policy: Callable) -> String:
	if policy.is_valid() and not bool(policy.call(tech)):
		return R_TECH_LOCKED
	if not frames.has(frame_slot):
		return R_NO_FRAME
	var frame: FrameItem = frames[frame_slot]
	var compat: Dictionary = FrameSystem.evaluate_technology_compatibility(frame.definition(), tech, installed_module_ids())
	if not bool(compat["is_supported"]):
		return R_TECH_UNSUPPORTED
	return R_OK


func _ok(removed: Array = []) -> Dictionary:
	return {"ok": true, "reason": R_OK, "removed": removed}


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "removed": []}
