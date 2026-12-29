class_name MechGear
extends RefCounted
## What one player mech wears and carries while it is open: its parts, damage, weapons and modules, and nothing
## of any other mech. GlobalData.weapons.worn is the open mech's gear. Opening another mech puts another MechGear
## there (HangarManager), so two mechs never share a value, and `mech_id` says whose it is, so it is only ever
## saved to its own berth.

## The hangar berth this gear belongs to. "" when it is not known yet: the next save gives it to the active mech.
var mech_id: String = ""
## A build that belongs to no berth: a mech being registered, or a template design. It is never saved to one.
var is_draft: bool = false

var chassis_id: String = "standard"
var power_core_id: String = "combustion"  # GDD §4.3: combustion / hybrid / ancient
# "left"/"right" = instance uid; "shoulder_left"/"shoulder_right" = uid; "carry" = uids on back; "ammo" = allocation.
var weapon_loadout: Dictionary = starter_loadout()
var equipped_parts: Dictionary = {}
var equipped_frames: Dictionary = {}
var equipped_backpack: Dictionary = {}
var part_damage: Dictionary = {}
var frame_upgrade_level: int = 1
var scrap_patches: Dictionary = {}
# Composite cloth wraps around exposed inner frame after repair (GDD §6.2).
var frame_bindings: Dictionary = {}
# slot_name -> Array[String] (module IDs per socket)
var frame_modules: Dictionary = {}
# Where each fitted module sits on the mech: slot -> {str(socket): {position, rotation, scale}} (ADR 0006).
var module_placements: Dictionary = {}
# slot -> {"pos": Vector3, "radius": float}  radius 0 = no hit (uniform fallback)
var part_hit_meta: Dictionary = {}


static func starter_loadout() -> Dictionary:
	return {
		"left": "w_starter_left",
		"right": "w_starter_right",
		"shoulder_left": "",
		"shoulder_right": "",
		"carry": ["w_starter_carry"],
		"ammo": AmmoSystem.STARTER_RESERVE.duplicate(),
	}


## The gear of a stored mech (a hangar berth or a template design), sharing nothing with `stored`. `before` is the
## gear open until now: a stored mech from an old save that lacks a value which all mechs shared then takes it from there.
static func from_stored(stored: Dictionary, before: MechGear) -> MechGear:
	var gear := MechGear.new()
	gear.chassis_id = str(stored.get("chassis_id", "standard"))
	gear.power_core_id = str(stored.get("power_core_id", before.power_core_id))
	gear.frame_upgrade_level = maxi(int(stored.get("frame_upgrade_level", before.frame_upgrade_level)), 1)
	gear.weapon_loadout = _copy(stored, "weapon_loadout", before.weapon_loadout)
	gear.part_damage = _copy(stored, "damage")
	gear.equipped_backpack = _copy(stored, "equipped_backpack")
	gear.scrap_patches = _copy(stored, "scrap_patches")
	gear.frame_bindings = _copy(stored, "frame_bindings")
	gear.frame_modules = _copy(stored, "frame_modules")
	gear.module_placements = SaveGameIO.deserialize_module_placements(_copy(stored, "module_placements"))
	gear.part_hit_meta = SaveGameIO._deserialize_hit_meta(_copy(stored, "part_hit_meta"))
	var frames := _copy(stored, "frames")
	for slot in frames:
		gear.equipped_frames[slot] = SaveGameIO.resolve_frame_value(frames[slot])
	var parts := _copy(stored, "parts")
	for slot in parts:
		gear.equipped_parts[slot] = SaveGameIO.resolve_equipped_part(parts[slot])
	return gear


## Marks the owned armor instances of this gear as worn (or free), as the armor inventory shows them.
func mark_worn(on: bool) -> void:
	for part in equipped_parts.values():
		if part is Dictionary and part.has("uid"):
			part["equipped"] = on
			var inst := ArmorSystem.get_armor_instance(str(part["uid"]))
			if not inst.is_empty():
				inst["equipped"] = on


static func _copy(stored: Dictionary, key: String, missing: Dictionary = {}) -> Dictionary:
	var value: Variant = stored.get(key, missing)
	return (value as Dictionary).duplicate(true) if value is Dictionary else {}
