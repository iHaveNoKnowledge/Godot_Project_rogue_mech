class_name WeaponInventoryState
extends RefCounted

## ---------------------------------------------------------------------------
## WEAPON INVENTORY STATE — what the player owns, and the gear of the mech that is open.
##
## Extracted from GlobalData.  Owns:
##   • The open mech's gear (MechGear, one object per mech). The names below that forward to it are kept for the
##     systems that read them; nothing of a mech is stored here.
##   • Weapon inventory (owned stash)
##   • Ammo inventory (reserve)
##   • Battle loot (drops from THIS battle)
##   • Armor inventory
##   • Battle loot
## ---------------------------------------------------------------------------

# --- The open mech ---
var worn: MechGear = MechGear.new()

var weapon_loadout: Dictionary:
	get: return worn.weapon_loadout
	set(val): worn.weapon_loadout = val
var chassis_id: String:
	get: return worn.chassis_id
	set(val): worn.chassis_id = val
var power_core_id: String:
	get: return worn.power_core_id
	set(val): worn.power_core_id = val
var equipped_parts: Dictionary:
	get: return worn.equipped_parts
	set(val): worn.equipped_parts = val
var equipped_frames: Dictionary:
	get: return worn.equipped_frames
	set(val): worn.equipped_frames = val
var equipped_backpack: Dictionary:
	get: return worn.equipped_backpack
	set(val): worn.equipped_backpack = val
var part_damage: Dictionary:
	get: return worn.part_damage
	set(val): worn.part_damage = val
var frame_upgrade_level: int:
	get: return worn.frame_upgrade_level
	set(val): worn.frame_upgrade_level = val
var scrap_patches: Dictionary:
	get: return worn.scrap_patches
	set(val): worn.scrap_patches = val
var frame_bindings: Dictionary:
	get: return worn.frame_bindings
	set(val): worn.frame_bindings = val
var frame_modules: Dictionary:
	get: return worn.frame_modules
	set(val): worn.frame_modules = val
var module_placements: Dictionary:
	get: return worn.module_placements
	set(val): worn.module_placements = val
var part_hit_meta: Dictionary:
	get: return worn.part_hit_meta
	set(val): worn.part_hit_meta = val

var equipped_weapon_instances: Dictionary:
	get: return weapon_loadout
	set(val): weapon_loadout = val

# --- Weapon Inventory (owned stash) ---
var weapon_inventory: Array = [
	{"uid": "w_starter_left", "path": "res://resources/mech/stock/weapon_beam_rifle.tres", "name": "Beam Rifle", "durability": 1.0, "upgrade_level": 1},
	{"uid": "w_starter_right", "path": "res://resources/mech/stock/weapon_heat_blade.tres", "name": "Heat Blade", "durability": 1.0, "upgrade_level": 1},
	{"uid": "w_starter_carry", "path": "res://resources/mech/stock/weapon_combat_shotgun.tres", "name": "Combat Shotgun", "durability": 1.0, "upgrade_level": 1},
]

var inventory: Array:
	get: return weapon_inventory
	set(val): weapon_inventory = val

# --- Ammo Inventory (reserve, replenished between battles) ---
var ammo_inventory: Dictionary = AmmoSystem.STARTER_RESERVE.duplicate()

# --- Battle Loot (drops from THIS battle) ---
var battle_loot: Array = []

# --- Armor Inventory ---
var armor_inventory: Array = []

# --- Backpack Inventory ---
var backpack_inventory: Array = []

const FRAME_UPGRADE_HP_BONUS: float = 25.0
const FRAME_UPGRADE_WEIGHT_BONUS: float = 15.0
const FRAME_UPGRADE_BASE_COST: int = 150

# --- Module Inventory ---
var module_inventory: Array = []  # Array of module IDs or Dictionaries in cargo

const DEFAULT_LEFT_WEAPON_PATH := "res://resources/mech/stock/weapon_beam_rifle.tres"
const DEFAULT_RIGHT_WEAPON_PATH := "res://resources/mech/stock/weapon_heat_blade.tres"
const DEFAULT_CARRY_WEAPON_PATH := "res://resources/mech/stock/weapon_combat_shotgun.tres"


func reset() -> void:
	worn = MechGear.new()
	backpack_inventory.clear()
	module_inventory.clear()
	ammo_inventory = AmmoSystem.STARTER_RESERVE.duplicate()
	weapon_inventory = [
		{"uid": "w_starter_left", "path": "res://resources/mech/stock/weapon_beam_rifle.tres", "name": "Beam Rifle", "durability": 1.0, "upgrade_level": 1},
		{"uid": "w_starter_right", "path": "res://resources/mech/stock/weapon_heat_blade.tres", "name": "Heat Blade", "durability": 1.0, "upgrade_level": 1},
		{"uid": "w_starter_carry", "path": "res://resources/mech/stock/weapon_combat_shotgun.tres", "name": "Combat Shotgun", "durability": 1.0, "upgrade_level": 1},
	]
	armor_inventory.clear()
	battle_loot.clear()
	ArmorSystem.ensure_default_equipped_parts()
	_ensure_default_frames()


func _ensure_default_frames() -> void:
	for slot in GlobalData.MECHA_SLOTS:
		var f = equipped_frames.get(slot)
		var is_valid := false
		if f is Dictionary and not f.is_empty() and f.has("name"):
			is_valid = true
		if not is_valid:
			if GlobalData.frame_catalog.has(slot) and GlobalData.frame_catalog[slot].size() > 0:
				var entry: Dictionary = GlobalData.frame_catalog[slot][0]
				equipped_frames[slot] = GlobalData.ensure_frame_data_schema(entry, slot)


## Puts an empty build on the bench in place of the open mech, which keeps its own gear in its berth. The build
## starts with that mech's weapons and power (a mech whose frame was lost keeps its arms).
func clear_working_set() -> void:
	var before := worn
	before.mark_worn(false)
	worn = MechGear.new()
	worn.is_draft = true
	worn.weapon_loadout = before.weapon_loadout.duplicate(true)
	worn.power_core_id = before.power_core_id
	worn.frame_upgrade_level = before.frame_upgrade_level


## Opens a mech wearing a copy of `v`: its chassis, frames, armor, modules, backpack and weapons, each part a new
## owned instance. A Valkren without weapons keeps the starter weapons.
func wear(v: Valkren) -> void:
	worn = MechGear.new()
	worn.chassis_id = v.chassis_id
	for slot: String in v.frames:
		equipped_frames[slot] = GlobalData.ensure_frame_data_schema((v.frames[slot] as FrameItem).definition().duplicate(true), slot)
	_ensure_default_frames()
	for slot: String in v.armor:
		var inst := ArmorSystem.make_armor_instance_from_catalog((v.armor[slot] as ArmorItem).catalog_id)
		if not inst.is_empty():
			inst["equipped"] = true
			inst["slot"] = slot
			equipped_parts[slot] = inst
	for slot: String in v.modules:
		var ids: Array = []
		for module: Variant in v.modules[slot]:
			ids.append((module as ModuleItem).module_id if module != null else "")
		if not ids.is_empty():
			frame_modules[slot] = ids
	if v.backpack != null:
		equipped_backpack = v.backpack.definition().duplicate(true)
	if not v.weapons.is_empty() or not v.carry.is_empty():
		var loadout := {"left": "", "right": "", "shoulder_left": "", "shoulder_right": "", "carry": [], "ammo": AmmoSystem.STARTER_RESERVE.duplicate()}
		for mount: String in v.weapons:
			loadout[mount] = LoadoutSystem.register_weapon((v.weapons[mount] as WeaponItem).weapon().resource_path)
		for item: Variant in v.carry:
			loadout["carry"].append(LoadoutSystem.register_weapon((item as WeaponItem).weapon().resource_path))
		weapon_loadout = loadout


func part_stat(part: Variant, key: String, default: float = 0.0) -> float:
	return GlobalData.part_stat(part, key, default)
