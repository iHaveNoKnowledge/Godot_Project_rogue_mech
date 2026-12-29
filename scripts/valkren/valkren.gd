class_name Valkren
extends Resource
## One assembled Valkren mech: frames, modules and armor per slot.
## Every assembly method returns {"ok": bool, "reason": String, "removed": Array}.
## On failure the mech is unchanged and "removed" is empty.
## Copy with copy(); never Resource.duplicate() — fields are not exported, so duplicate() gives an empty object.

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
## How much of its weapon's damage this mech lands per hit: 1.0 for the player's side. The enemy models set
## theirs (MassProductionModel.damage_scale), so difficulty is tuned on the mech and never on the weapon.
var damage_scale := 1.0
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
	if item == null or item.weapon() == null:
		# No weapon resource behind the item (missing or wrong file): nothing to equip.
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
	# Tech is the stricter gate, so it is reported before weight.
	var tech := item.tech_id()
	if tech != "":
		var tech_frame: String = "arm_" + mount if is_hand else "body"
		var tech_reason := _tech_reason(tech_frame, tech, policy)
		if tech_reason != R_OK:
			return _fail(tech_reason)
	var grip := ""
	if is_hand:
		# Hand weapons follow the grip rule, not carry capacity: an arm_load above the arm's power is a
		# two-hand grip, and above twice that power the weapon cannot be held at all.
		var power: float = arm_power(mount)
		if maxf(item.weapon().arm_load, 0.0) > 2.0 * power:
			return _fail(R_OVERWEIGHT)
		grip = hand_grip(mount, item)
	elif mount == "carry" and carry_weight() + item.weight() > carry_capacity():
		return _fail(R_OVERWEIGHT)
	if mount == "carry":
		carry.append(item)
	else:
		weapons[mount] = item
	var result := _ok()
	if grip != "":
		result["grip"] = grip
	return result


# --- Grip: the one rule for every mech, whoever drives it -----------------------------------------
# A hand weapon lighter than its arm can hold alone takes one hand, a heavier one takes both
# (WeaponPart.requires_two_hand: weight against arm power).

## Arm power: the chassis power plus that arm frame's carry_bonus.
static func arm_power_of(chassis: String, arm_frame: Variant) -> float:
	var entry: Dictionary = GlobalData.chassis_catalog.get(chassis, GlobalData.chassis_catalog.get("standard", {}))
	return float(entry.get("power", 12.0)) + FrameSystem.get_frame_carry_capacity(arm_frame)


## The hand whose weapon takes both hands ("left"/"right"), or "" when each arm manages its own.
static func two_hand_side(left: WeaponPart, right: WeaponPart, left_power: float, right_power: float) -> String:
	if left != null and left.requires_two_hand(left_power):
		return "left"
	if right != null and right.requires_two_hand(right_power):
		return "right"
	return ""


## Arm power of a hand ("left"/"right") of this mech.
func arm_power(hand: String) -> float:
	var arm_slot := "arm_" + hand
	return arm_power_of(chassis_id, (frames[arm_slot] as FrameItem).definition() if frames.has(arm_slot) else {})


## The weapon in a hand, or null.
func held(hand: String) -> WeaponPart:
	return (weapons[hand] as WeaponItem).weapon() if weapons.has(hand) else null


## Damage of one hit with the weapon in `hand`: the weapon's own damage times this mech's damage_scale.
func hit_damage(hand: String) -> float:
	var weapon := held(hand)
	return weapon.damage * damage_scale if weapon != null else 0.0


## The hand of this mech whose weapon takes both hands, or "".
func two_hand_mount() -> String:
	return two_hand_side(held("left"), held("right"), arm_power("left"), arm_power("right"))


## Moves a hand's weapon to the front of the carry (hand and carry weights share one capacity, so the
## total does not change).
func stow(hand: String) -> void:
	if weapons.has(hand):
		carry.push_front(weapons[hand])
		weapons.erase(hand)


## A weapon that takes both hands leaves the other hand empty.
func settle_hands() -> void:
	var grip := two_hand_mount()
	if grip != "":
		stow("right" if grip == "left" else "left")


## HandlingResolver grip for `item` in `hand` on this mech (ONE_HAND, TWO_HAND or BRACED).
func hand_grip(hand: String, item: WeaponItem) -> String:
	var powers := {
		"arm_power": arm_power(hand),
		"leg_power": 0.0,
		"mech_power": 0.0,
		"recoil_resistance": 0.0,
		"arm_destroyed": false,
	}
	return str(HandlingResolver.resolve(item.weapon(), "hand", powers).get("grip_mode", HandlingResolver.GRIP_ONE_HAND))


## True when the grip takes both hands.
static func is_two_hand_grip(grip: String) -> bool:
	return grip == HandlingResolver.GRIP_TWO_HAND or grip == HandlingResolver.GRIP_BRACED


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
## The armor gets a "color" only when `paint.a > 0`; otherwise it keeps the paint of its own definition.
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
## carries the part (an arm for hand weapons, the body otherwise). The policy is checked first. An
## empty frame slot skips the physical gate (legacy loadout_system.gd does the same); hands and armor
## check for their frame before they get here, so only shoulder and carry weapons reach that case.
func _tech_reason(frame_slot: String, tech: String, policy: Callable) -> String:
	if policy.is_valid() and not bool(policy.call(tech)):
		return R_TECH_LOCKED
	if not frames.has(frame_slot):
		return R_OK
	var frame: FrameItem = frames[frame_slot]
	var compat: Dictionary = FrameSystem.evaluate_technology_compatibility(frame.definition(), tech, installed_module_ids())
	if not bool(compat["is_supported"]):
		return R_TECH_UNSUPPORTED
	return R_OK


## Full saved state of this mech as plain data (parts via ValkrenPart.to_dict).
func to_dict() -> Dictionary:
	var frame_dicts: Dictionary = {}
	for slot: String in frames:
		frame_dicts[slot] = (frames[slot] as ValkrenPart).to_dict()
	var module_dicts: Dictionary = {}
	for slot: String in modules:
		var socket_dicts: Array = []
		for socket: Variant in modules[slot]:
			socket_dicts.append(null if socket == null else (socket as ValkrenPart).to_dict())
		module_dicts[slot] = socket_dicts
	var armor_dicts: Dictionary = {}
	for slot: String in armor:
		armor_dicts[slot] = (armor[slot] as ValkrenPart).to_dict()
	var weapon_dicts: Dictionary = {}
	for mount: String in weapons:
		weapon_dicts[mount] = (weapons[mount] as ValkrenPart).to_dict()
	var carry_dicts: Array = []
	for item: Variant in carry:
		carry_dicts.append((item as ValkrenPart).to_dict())
	return {
		"id": id,
		"display_name": display_name,
		"model_id": model_id,
		"frames": frame_dicts,
		"modules": module_dicts,
		"armor": armor_dicts,
		"backpack": backpack.to_dict() if backpack != null else null,
		"weapons": weapon_dicts,
		"carry": carry_dicts,
		"chassis_id": chassis_id,
		"archetype": archetype,
		"damage_scale": damage_scale,
		"attachments": attachments.duplicate(true),
		"ammo_loadout": ammo_loadout.duplicate(true),
		"frame_bindings": frame_bindings.duplicate(true),
		"power_core_id": power_core_id,
		"frame_upgrade_level": frame_upgrade_level,
		"scrap_patches": scrap_patches.duplicate(true),
	}


## Rebuilds a mech from to_dict() output. Restores part fields directly
## (the saved state was already assembled). Every frame gets its module
## sockets sized like install_frame; saved modules fill them by index.
static func from_dict(d: Dictionary) -> Valkren:
	var v := Valkren.new()
	v.id = str(d.get("id", v.id))
	v.display_name = str(d.get("display_name", ""))
	v.model_id = str(d.get("model_id", ""))
	v.chassis_id = str(d.get("chassis_id", "standard"))
	v.archetype = int(d.get("archetype", 1))
	v.damage_scale = float(d.get("damage_scale", 1.0))
	v.attachments = _dict_or_array_copy(d, "attachments", true)
	v.ammo_loadout = _dict_or_array_copy(d, "ammo_loadout", false)
	v.frame_bindings = _dict_or_array_copy(d, "frame_bindings", false)
	v.power_core_id = str(d.get("power_core_id", ""))
	v.frame_upgrade_level = int(d.get("frame_upgrade_level", 0))
	v.scrap_patches = _dict_or_array_copy(d, "scrap_patches", false)

	var frame_dicts: Dictionary = _dict_or_array_copy(d, "frames", false)
	for slot: Variant in frame_dicts:
		var frame := _part_from(frame_dicts[slot]) as FrameItem
		if frame != null:
			v.frames[str(slot)] = frame
	var module_dicts: Dictionary = _dict_or_array_copy(d, "modules", false)
	for slot: String in v.frames:
		var frame: FrameItem = v.frames[slot]
		var sockets: Array = []
		sockets.resize(FrameSystem.get_frame_module_slots(frame.definition(), slot))
		var saved: Array = module_dicts.get(slot, []) if module_dicts.get(slot, null) is Array else []
		for i: int in range(mini(saved.size(), sockets.size())):
			sockets[i] = _part_from(saved[i]) as ModuleItem
		v.modules[slot] = sockets
	var armor_dicts: Dictionary = _dict_or_array_copy(d, "armor", false)
	for slot: Variant in armor_dicts:
		var part := _part_from(armor_dicts[slot]) as ArmorItem
		if part != null:
			v.armor[str(slot)] = part
	var backpack_dict: Variant = d.get("backpack", null)
	if backpack_dict is Dictionary:
		v.backpack = _part_from(backpack_dict) as BackpackItem
	var weapon_dicts: Dictionary = _dict_or_array_copy(d, "weapons", false)
	for mount: Variant in weapon_dicts:
		var part := _part_from(weapon_dicts[mount]) as WeaponItem
		if part != null:
			v.weapons[str(mount)] = part
	var carry_list: Array = d.get("carry", []) if d.get("carry", null) is Array else []
	for entry: Variant in carry_list:
		var part := _part_from(entry) as WeaponItem
		if part != null:
			v.carry.append(part)
	return v


## An independent deep copy: new Valkren id and new uid on every part; same
## catalog ids, damage, ammo and per-mech fields. Shares nothing with the original.
func copy() -> Valkren:
	var c := Valkren.from_dict(to_dict())
	c.id = ValkrenPart.new_uid("valkren")
	for slot: String in c.frames:
		_renew_uid(c.frames[slot])
	for slot: String in c.modules:
		for socket: Variant in c.modules[slot]:
			_renew_uid(socket)
	for slot: String in c.armor:
		_renew_uid(c.armor[slot])
	_renew_uid(c.backpack)
	for mount: String in c.weapons:
		_renew_uid(c.weapons[mount])
	for item: Variant in c.carry:
		_renew_uid(item)
	return c


## Builds a mech from a MassProductionModel through the assembly methods, in the
## order frames, modules, armor, backpack, weapons, carry. Returns null on any failure.
static func produce_from(model: MassProductionModel) -> Valkren:
	if model == null:
		push_error("produce_from: null model")
		return null
	var v := Valkren.new()
	v.model_id = model.model_id
	v.display_name = model.display_name
	v.chassis_id = model.chassis_id
	v.archetype = model.archetype
	v.damage_scale = model.damage_scale
	for slot: String in model.frames:
		var frame := FrameItem.from_catalog(str(model.frames[slot]))
		if frame == null:
			return _produce_fail(model, "frame", slot, "unknown frame " + str(model.frames[slot]))
		var r: Dictionary = v.install_frame(slot, frame)
		if not bool(r["ok"]):
			return _produce_fail(model, "frame", slot, str(r["reason"]))
	for slot: String in model.modules:
		var sockets: Array = model.modules[slot]
		for socket: int in range(sockets.size()):
			var module_id: Variant = sockets[socket]
			if module_id == null or str(module_id) == "":
				continue
			var module := ModuleItem.from_id(str(module_id))
			if module == null:
				return _produce_fail(model, "module", slot, "unknown module " + str(module_id))
			var r: Dictionary = v.install_module(slot, socket, module)
			if not bool(r["ok"]):
				return _produce_fail(model, "module", slot, str(r["reason"]))
	for slot: String in model.armor:
		var armor_item := ArmorItem.from_catalog(str(model.armor[slot]))
		if armor_item == null:
			return _produce_fail(model, "armor", slot, "unknown armor " + str(model.armor[slot]))
		var r: Dictionary = v.equip_armor(slot, armor_item)
		if not bool(r["ok"]):
			return _produce_fail(model, "armor", slot, str(r["reason"]))
	if model.backpack_id != "":
		var pack := BackpackItem.from_id(model.backpack_id)
		if pack == null:
			return _produce_fail(model, "backpack", model.backpack_id, "unknown backpack")
		var r: Dictionary = v.equip_backpack(pack)
		if not bool(r["ok"]):
			return _produce_fail(model, "backpack", model.backpack_id, str(r["reason"]))
	for mount: String in model.weapons:
		var weapon := WeaponItem.from_path(str(model.weapons[mount]))
		if weapon == null:
			return _produce_fail(model, "weapon", mount, "unknown weapon " + str(model.weapons[mount]))
		var r: Dictionary = v.equip_weapon(mount, weapon)
		if not bool(r["ok"]):
			return _produce_fail(model, "weapon", mount, str(r["reason"]))
	for path: Variant in model.carry:
		var carried := WeaponItem.from_path(str(path))
		if carried == null:
			return _produce_fail(model, "carry", str(path), "unknown weapon " + str(path))
		var r: Dictionary = v.equip_weapon("carry", carried)
		if not bool(r["ok"]):
			return _produce_fail(model, "carry", str(path), str(r["reason"]))
	return v


# --- Mechs that exist as dictionaries today --------------------------------------------------------

## Puts on the frames and armor of a drawing loadout ({slot: {"frame": {}, "armor": {}}}, the shape
## to_loadout returns). Each part keeps the entry it had (paint, stats) as its own definition. The loadout is
## an already assembled mech, so like from_dict this restores parts and does not judge them.
func wear(loadout: Dictionary) -> void:
	var parts := {"frames": {}, "armor": {}}
	for slot: Variant in loadout:
		var entry: Dictionary = loadout[slot] if loadout[slot] is Dictionary else {}
		for pair: Array in [["frame", "frames"], ["armor", "armor"]]:
			var def: Variant = entry.get(pair[0], {})
			if def is Dictionary and not (def as Dictionary).is_empty():
				parts[pair[1]][str(slot)] = {"kind": pair[0], "uid": ValkrenPart.new_uid(pair[0]), "slot": str(slot),
					"catalog_id": str((def as Dictionary).get("id", "")), "inline_def": def}
	var worn := Valkren.from_dict(parts)
	frames = worn.frames
	modules = worn.modules
	armor = worn.armor


## A parked mech (HangarManager snapshot) as a Valkren copy: frames, armor, damage, hand / shoulder / carried
## weapons and backpack. `fallback_paint` colors armor without a paint of its own.
static func from_snapshot(mech: Dictionary, fallback_paint: Color = Color(0.4, 0.6, 0.9)) -> Valkren:
	var v := Valkren.new()
	v.display_name = str(mech.get("name", ""))
	v.chassis_id = str(mech.get("chassis_id", "standard"))
	v.archetype = int(mech.get("archetype", 1))
	v.scrap_patches = _dict_or_array_copy(mech, "scrap_patches", false)
	v.wear(SaveGameIO.build_mech_catalog_loadout(mech, fallback_paint))
	var hurt: Dictionary = _dict_or_array_copy(mech, "damage", false)
	for slot: String in v.frames:
		(v.frames[slot] as FrameItem).damage = float(hurt.get(slot + "_frame", 0.0))
	for slot: String in v.armor:
		(v.armor[slot] as ArmorItem).damage = float(hurt.get(slot, 0.0))
	var stored: Dictionary = _dict_or_array_copy(mech, "weapon_loadout", false)
	for mount: String in HAND_MOUNTS + SHOULDER_MOUNTS:
		var item := WeaponItem.from_path(LoadoutSystem.ref_to_path(stored.get(mount, "")))
		if item != null:
			v.weapons[mount] = item
	for ref: Variant in _dict_or_array_copy(stored, "carry", true):
		var item := WeaponItem.from_path(LoadoutSystem.ref_to_path(ref))
		if item != null:
			v.carry.append(item)
	v.backpack = BackpackItem.from_id(str(_dict_or_array_copy(mech, "equipped_backpack", false).get("id", "")))
	v.settle_hands()
	return v


## Mass-produces the model `model_id`. Returns null when the model file is missing.
static func mass_produce(model_id: String) -> Valkren:
	var model := MassProductionModel.load_model(model_id)
	if model == null:
		push_error("mass_produce %s: unknown model" % model_id)
		return null
	return produce_from(model)


static func _produce_fail(model: MassProductionModel, stage: String, entry: String, reason: String) -> Valkren:
	push_error("mass_produce %s: %s %s failed: %s" % [model.model_id, stage, entry, reason])
	return null


static func _part_from(entry: Variant) -> ValkrenPart:
	if not (entry is Dictionary):
		return null
	return ValkrenPart.from_dict(entry as Dictionary)


static func _dict_or_array_copy(d: Dictionary, key: String, is_array: bool) -> Variant:
	var val: Variant = d.get(key, null)
	if is_array:
		return (val as Array).duplicate(true) if val is Array else []
	return (val as Dictionary).duplicate(true) if val is Dictionary else {}


static func _renew_uid(part: Variant) -> void:
	if part is ValkrenPart:
		var p := part as ValkrenPart
		p.uid = ValkrenPart.new_uid(p.kind())


func _ok(removed: Array = []) -> Dictionary:
	return {"ok": true, "reason": R_OK, "removed": removed}


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "removed": []}
