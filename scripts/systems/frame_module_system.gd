class_name FrameModuleSystem
extends RefCounted

const FrameSys = preload("res://scripts/systems/frame_system.gd")

## ---------------------------------------------------------------------------
## FRAME MODULE SYSTEM — "Sleeper Build Engine" (Roguelike Relic Architecture)
##
## Allows installing high-tech prototype and overclock modules directly into the
## Mecha's Inner Frame sockets. Outer armor can be rusty, scrap-patched, or
## scavenged, but the inner skeleton houses the roaring V8 engine and prototype
## chips that break game rules and create exponential combat synergies.
## ---------------------------------------------------------------------------

# ADR 0001: body absorbs the head (3 + 1 = 4 sockets); the leg unit has one
# socket per leg (2 total). Arms keep one each.
const DEFAULT_SOCKET_COUNTS: Dictionary = {
	"body": 4,
	"arm_left": 1,
	"arm_right": 1,
	"leg": 2,
}

# Socket counts after the merge (kept under the old name for older callers).
const SOCKET_COUNTS: Dictionary = {
	"body": 4,
	"arm_left": 1,
	"arm_right": 1,
	"leg": 2,
}

static func normalize_slot_name(slot: String) -> String:
	var s := str(slot).to_lower().strip_edges()
	return String(GlobalData.LEGACY_SLOT_ALIAS.get(s, s))

const MODULE_CATALOG: Dictionary = {
	# Stat modules (ADR 0006 stats direction): percentage bonuses on top of a base. A module works in any frame
	# that has a socket for its section. A model's factory module is its default fit, not a lock.
	# "level" is the module's own grade (1 generic, 2 genuine from a blueprint). Each grade is its own catalog entry.
	"weapon_sight_mount": {"id": "weapon_sight_mount", "name": "Sight Mount", "category": "weapon", "tier": "military", "level": 1,
		"desc": "A mount on a weapon. Its effect is not wired yet.", "weight": 1.0, "effects": {}, "stats": {}},
	"weapon_extended_magazine": {"id": "weapon_extended_magazine", "name": "Extended Magazine", "category": "weapon", "tier": "military", "level": 1,
		"desc": "A larger feed for the weapon it is fitted to: +30% magazine size, at least 1 extra round.", "weight": 2.0,
		"effects": {"mag_size_pct": 0.30}, "stats": {}},
	"backpack_cargo_rack": {"id": "backpack_cargo_rack", "name": "Cargo Rack", "category": "backpack", "tier": "military", "level": 1,
		"desc": "A cargo rack on the backpack: +8% load.", "weight": 2.0, "effects": {}, "stats": {"max_load_pct": 0.08}},
	"stride_servo_l": {"id": "stride_servo_l", "name": "Stride Servo (L)", "category": "leg", "tier": "military", "level": 2,
		"desc": "Longer stride actuators: +10% speed.", "weight": 4.0, "effects": {}, "stats": {"speed_pct": 0.10}},
	"stride_servo_r": {"id": "stride_servo_r", "name": "Stride Servo (R)", "category": "leg", "tier": "military", "level": 2,
		"desc": "Longer stride actuators: +10% speed.", "weight": 4.0, "effects": {}, "stats": {"speed_pct": 0.10}},
	"stride_servo_basic_l": {"id": "stride_servo_basic_l", "name": "Basic Stride Servo (L)", "category": "leg", "tier": "scrap", "level": 1,
		"desc": "Generic stride servo: +5% speed, cheap to fit.", "weight": 3.0, "effects": {}, "stats": {"speed_pct": 0.05}},
	"stride_servo_basic_r": {"id": "stride_servo_basic_r", "name": "Basic Stride Servo (R)", "category": "leg", "tier": "scrap", "level": 1,
		"desc": "Generic stride servo: +5% speed, cheap to fit.", "weight": 3.0, "effects": {}, "stats": {"speed_pct": 0.05}},
	"raptor_stride_basic": {"id": "raptor_stride_basic", "name": "Basic Stride Drive", "category": "leg", "tier": "scrap", "level": 1,
		"desc": "Generic stride drive: +7% speed, cheap to fit.", "weight": 4.0, "effects": {}, "stats": {"speed_pct": 0.07}},
	"bastion_plate_basic": {"id": "bastion_plate_basic", "name": "Basic Plate Servos", "category": "body", "tier": "scrap", "level": 1,
		"desc": "Generic plate servos: +10% load.", "weight": 5.0, "effects": {}, "stats": {"max_load_pct": 0.10}},
	"raptor_stride_drive": {"id": "raptor_stride_drive", "name": "RAPTOR Stride Drive", "category": "leg", "tier": "prototype", "level": 2,
		"desc": "RAPTOR factory module: its legs run faster: +15% speed.", "weight": 6.0,
		"effects": {}, "stats": {"speed_pct": 0.15}},
	"thanatos_core_servo": {"id": "thanatos_core_servo", "name": "THANATOS Core Servo", "category": "body", "tier": "prototype", "level": 2,
		"desc": "THANATOS factory module: a light core drives the frame faster: +10% speed.", "weight": 5.0,
		"effects": {}, "stats": {"speed_pct": 0.10}},
	"bastion_plate_servos": {"id": "bastion_plate_servos", "name": "BASTION Plate Servos", "category": "body", "tier": "prototype", "level": 2,
		"desc": "BASTION factory module: servo-assisted plating carries more: +20% load.", "weight": 9.0,
		"effects": {}, "stats": {"max_load_pct": 0.20}},
	"v8_twin_turbo": {
		"id": "v8_twin_turbo",
		"name": "Twin-Turbo Kinetic Pump",
		"category": "leg",
		"tier": "prototype",
		"desc": "V8 Supercharger: Consecutive dashes chain momentum, boosting speed by +20% per stack (max 3 stacks). High-velocity dashes stagger light foes.",
		"effects": {
			"dash_stack_boost": 0.20,
			"max_dash_stacks": 3,
			"dash_ram_stagger": true,
		},
		"rarity_color": Color(1.0, 0.45, 0.1), # High-octane Orange
	},
	"heat_kinetic_converter": {
		"id": "heat_kinetic_converter",
		"name": "Heat-to-Kinetic Converter",
		"category": "torso",
		"tier": "military",
		"desc": "Converts excess reactor thermal stress into kinetic acceleration: Fire rate and bullet speed scale up to +50% as heat builds up.",
		"effects": {
			"heat_fire_rate_scale": 0.50,
			"heat_proj_speed_scale": 0.35,
		},
		"rarity_color": Color(0.95, 0.25, 0.2), # Fiery Red
	},
	"cryo_heatsink_loop": {
		"id": "cryo_heatsink_loop",
		"name": "Cryo Heatsink Loop",
		"category": "torso",
		"tier": "military",
		"desc": "Liquid-cryo heatsink loop: +25% weapon heat capacity and +40% heat cool rate. Energy weapons stay in the fight longer.",
		"effects": {
			"heat_capacity_mult": 1.25,
			"heat_cool_rate_mult": 1.40,
		},
		"bridge_capabilities": {
			"bridges_generation_up_to": 2,
			"bridges_families": ["cooling"],
			"bridge_tags": ["cryo_coolant_interface"],
		},
		"rarity_color": Color(0.35, 0.85, 1.0), # Cryo Cyan
	},
	"modular_energy_converter": {
		"id": "modular_energy_converter",
		"name": "Modular Energy Bridge Interface",
		"category": "torso",
		"tier": "military",
		"desc": "Optical bus converter and high-draw transformer. Acts as a Technology Bridge enabling modern energy and beam systems on conventional frames.",
		"effects": {
			"energy_bonus": 200.0,
		},
		"bridge_capabilities": {
			"bridges_generation_up_to": 2,
			"bridges_families": ["energy", "interface"],
			"bridge_tags": ["energy_interface"],
		},
		"rarity_color": Color(0.2, 0.8, 1.0),
	},
	"vent_protocol": {
		"id": "vent_protocol",
		"name": "Vent Protocol Actuator",
		"category": "arm",
		"tier": "scrap",
		"desc": "Scavenged barrel vents: each shot generates 30% less heat and residual heat sheds 15% faster.",
		"effects": {
			"heat_per_shot_mult": 0.70,
			"heat_cool_rate_mult": 1.15,
		},
		"rarity_color": Color(0.65, 0.85, 0.75), # Vent Sage
	},
	"nitrous_scorch": {
		"id": "nitrous_scorch",
		"name": "Nitrous Scorch Injector",
		"category": "leg",
		"tier": "prototype",
		"desc": "Injects unburned nitrous into exhaust manifolds during dash maneuvers, leaving a lingering incendiary scorch trail.",
		"effects": {
			"dash_fire_trail": true,
			"dash_fire_dps": 30.0,
		},
		"rarity_color": Color(1.0, 0.6, 0.0),
	},
	"synaptic_reflex": {
		"id": "synaptic_reflex",
		"name": "Synaptic Reflex Processor",
		"category": "torso",
		"tier": "prototype",
		"desc": "Direct neural link: Performing a Precision Dash triggers 1.5s localized Bullet-Time and instantly reloads all equipped weapons.",
		"effects": {
			"precision_bullet_time": 1.5,
			"precision_instant_reload": true,
		},
		"rarity_color": Color(0.3, 0.85, 1.0), # Cyber Cyan
	},
	"predictive_matrix": {
		"id": "predictive_matrix",
		"name": "Weakpoint Predictive Matrix",
		"category": "arm",
		"tier": "military",
		"desc": "Ballistic target predictor: Consecutive hits on the same enemy part ramp up critical hit damage by +15% per shot (max +45%).",
		"effects": {
			"weakpoint_crit_ramp": 0.15,
			"max_crit_ramp": 0.45,
		},
		"rarity_color": Color(0.4, 0.9, 0.4), # Tactical Green
	},
	"phantom_decoy": {
		"id": "phantom_decoy",
		"name": "Phantom Decoy Emitter",
		"category": "torso",
		"tier": "prototype",
		"desc": "When any armor part shatters (HP reaches 0), instantly deploys an electronic countermeasure smoke screen and a holographic decoy for 3.5s.",
		"effects": {
			"armor_break_decoy": true,
			"decoy_duration": 3.5,
		},
		"rarity_color": Color(0.75, 0.35, 1.0), # Holographic Violet
	},
	"exposed_frame_berserk": {
		"id": "exposed_frame_berserk",
		"name": "Exposed Frame Berserk Circuit",
		"category": "torso",
		"tier": "scrap",
		"desc": "Sleeper hotrod governor bypass: Every broken armor plate or scrap frame binding increases movement speed by +15% and melee damage by +25%.",
		"effects": {
			"broken_slot_speed": 0.15,
			"broken_slot_melee": 0.25,
		},
		"rarity_color": Color(0.85, 0.2, 0.2), # Rust Blood
	},
	"dynamo_siphon": {
		"id": "dynamo_siphon",
		"name": "Dynamo Impact Siphon",
		"category": "torso",
		"tier": "military",
		"desc": "Kinetic absorption dynamos: Converts 25% of all damage absorbed by shields or armor into instant energy cell replenishment.",
		"effects": {
			"damage_to_energy_ratio": 0.25,
		},
		"rarity_color": Color(0.2, 0.7, 0.9), # Electric Blue
	},
	"scrap_cannibalizer": {
		"id": "scrap_cannibalizer",
		"name": "Scrap Cannibalizer Overdrive",
		"category": "arm",
		"tier": "scrap",
		"desc": "Junk scavenge claw: Destroying an enemy at close range (<10m) restores 15% Frame HP and grants 3 seconds of zero-heat dashing.",
		"effects": {
			"kill_heal_frame": 0.15,
			"kill_infinite_dash_sec": 3.0,
		},
		"rarity_color": Color(0.8, 0.7, 0.3),
	},
	"seismic_piston": {
		"id": "seismic_piston",
		"name": "Seismic Piston Anchors",
		"category": "leg",
		"tier": "military",
		"desc": "Heavy reinforced hydraulic pistons: Jump landings and ground-pound dashes emit a radial seismic wave that staggers nearby light mechas.",
		"effects": {
			"landing_shockwave": true,
			"shockwave_radius": 7.0,
			"shockwave_stagger": 1.0,
		},
		"rarity_color": Color(0.7, 0.5, 0.3),
	},
	"gatling_governor": {
		"id": "gatling_governor",
		"name": "Gatling Over-Torque Governor",
		"category": "arm",
		"tier": "military",
		"desc": "Allows sustained automatic fire to overclock the feed motor, spinning up weapon fire rate by up to +75% over 2 seconds of continuous firing.",
		"effects": {
			"spool_max_fire_rate": 0.75,
			"spool_time": 2.0,
		},
		"rarity_color": Color(1.0, 0.7, 0.2),
	},
	"nanite_frame_mesh": {
		"id": "nanite_frame_mesh",
		"name": "Nanite Frame Mesh",
		"category": "torso",
		"tier": "prototype",
		"desc": "Self-repairing nanite matrix: Slowly repairs damaged Frame HP in combat (1 HP/sec) and nullifies permanent metal fatigue degradation.",
		"effects": {
			"passive_frame_regen": 1.0,
			"immune_fatigue": true,
		},
		"rarity_color": Color(0.2, 0.95, 0.7), # Nanite Emerald
	},
	# ---- Unified Legacy Frame Properties (Migrated from frame_property_catalog) ----
	"mod_reactor_fission": {
		"id": "mod_reactor_fission",
		"name": "Fission Power Core",
		"category": "body",
		"tier": "military",
		"weight": 18.0,
		"desc": "Primary power reactor. +1000 Energy, +80/s Recharge rate.",
		"effects": {
			"energy_bonus": 1000.0,
			"recharge_bonus": 80.0,
		},
		"bridge_capabilities": {
			"bridges_generation_up_to": 2,
			"bridges_families": ["power", "energy"],
			"bridge_tags": ["high_output_reactor"],
		},
		"rarity_color": Color(0.2, 0.7, 1.0),
	},
	"mod_flight_booster": {
		"id": "mod_flight_booster",
		"name": "High-Output Vector Thruster",
		"category": "body",
		"tier": "military",
		"weight": 14.0,
		"desc": "Aerial thruster glide system. +25% Dash Speed.",
		"effects": {
			"dash_speed_bonus": 0.25,
			"flight_glide": true,
		},
		"rarity_color": Color(1.0, 0.5, 0.1),
	},
	"mod_cryo_heatsink": {
		"id": "mod_cryo_heatsink",
		"name": "Cryogenic Heat Dissipator",
		"category": "body",
		"tier": "thermal",
		"weight": 8.0,
		"desc": "Liquid coolant circulation. -30% Heat accumulation.",
		"effects": {
			"heat_reduction": 0.30,
		},
		"rarity_color": Color(0.3, 0.85, 1.0),
	},
	"mod_targeting_fcs": {
		"id": "mod_targeting_fcs",
		"name": "Tactical FCS Sensor",
		"category": "head",
		"tier": "sensor",
		"weight": 4.0,
		"desc": "+40% Lock-On tracking speed, -15% weapon spread.",
		"effects": {
			"lock_on_bonus": 0.40,
			"spread_reduction": 0.15,
		},
		"rarity_color": Color(0.2, 1.0, 0.4),
	},
	"mod_threat_analyzer": {
		"id": "mod_threat_analyzer",
		"name": "Weakpoint Scanner",
		"category": "head",
		"tier": "sensor",
		"weight": 5.0,
		"desc": "Analyzes armor fault lines. +15% Critical hit chance.",
		"effects": {
			"crit_bonus": 0.15,
		},
		"rarity_color": Color(1.0, 0.3, 0.3),
	},
	"mod_recoil_gyro_l": {
		"id": "mod_recoil_gyro_l",
		"name": "Gyro Recoil Compensator (L)",
		"category": "arm",
		"tier": "actuator",
		"weight": 6.0,
		"desc": "Torque dampeners. -35% weapon recoil kick.",
		"effects": {
			"recoil_reduction": 0.35,
		},
		"rarity_color": Color(0.8, 0.8, 0.3),
	},
	"mod_recoil_gyro_r": {
		"id": "mod_recoil_gyro_r",
		"name": "Gyro Recoil Compensator (R)",
		"category": "arm",
		"tier": "actuator",
		"weight": 6.0,
		"desc": "Torque dampeners. -35% weapon recoil kick.",
		"effects": {
			"recoil_reduction": 0.35,
		},
		"rarity_color": Color(0.8, 0.8, 0.3),
	},
	"mod_melee_hydraulic_l": {
		"id": "mod_melee_hydraulic_l",
		"name": "High-Torque Melee Actuator (L)",
		"category": "arm",
		"tier": "actuator",
		"weight": 10.0,
		"desc": "Reinforced arm servos. +30% Melee attack speed & damage.",
		"effects": {
			"melee_speed_bonus": 0.30,
		},
		"rarity_color": Color(1.0, 0.4, 0.1),
	},
	"mod_melee_hydraulic_r": {
		"id": "mod_melee_hydraulic_r",
		"name": "High-Torque Melee Actuator (R)",
		"category": "arm",
		"tier": "actuator",
		"weight": 10.0,
		"desc": "Reinforced arm servos. +30% Melee attack speed & damage.",
		"effects": {
			"melee_speed_bonus": 0.30,
		},
		"rarity_color": Color(1.0, 0.4, 0.1),
	},
	"mod_roller_overdrive_l": {
		"id": "mod_roller_overdrive_l",
		"name": "Roller Overdrive Bearings (L)",
		"category": "leg",
		"tier": "mobility",
		"weight": 8.0,
		"desc": "+30% Roller Dash speed, -20% roller energy cost.",
		"effects": {
			"roller_speed_bonus": 0.30,
		},
		"rarity_color": Color(0.4, 0.9, 1.0),
	},
	"mod_roller_overdrive_r": {
		"id": "mod_roller_overdrive_r",
		"name": "Roller Overdrive Bearings (R)",
		"category": "leg",
		"tier": "mobility",
		"weight": 8.0,
		"desc": "+30% Roller Dash speed, -20% roller energy cost.",
		"effects": {
			"roller_speed_bonus": 0.30,
		},
		"rarity_color": Color(0.4, 0.9, 1.0),
	},
	"mod_shock_absorbers_l": {
		"id": "mod_shock_absorbers_l",
		"name": "Hydraulic Impact Dampeners (L)",
		"category": "leg",
		"tier": "mobility",
		"weight": 7.0,
		"desc": "Zero landing stun, +20% jump height.",
		"effects": {
			"jump_bonus": 0.20,
		},
		"rarity_color": Color(0.9, 0.7, 0.2),
	},
	"mod_shock_absorbers_r": {
		"id": "mod_shock_absorbers_r",
		"name": "Hydraulic Impact Dampeners (R)",
		"category": "leg",
		"tier": "mobility",
		"weight": 7.0,
		"desc": "Zero landing stun, +20% jump height.",
		"effects": {
			"jump_bonus": 0.20,
		},
		"rarity_color": Color(0.9, 0.7, 0.2),
	},
}


# -----------------------------------------------------------------------------
# INITIALIZATION & SOCKET ACCESS
# -----------------------------------------------------------------------------

static func init_slots_if_needed() -> void:
	if GlobalData == null or GlobalData.weapons == null:
		return
	var modules: Dictionary = GlobalData.weapons.frame_modules
	_move_hand_modules_to_weapons()
	var all_slots := ["body", "arm_left", "arm_right", "leg", "backpack"]
	for slot in all_slots:
		var target_count: int = get_socket_count(slot)
		if not modules.has(slot) or not (modules[slot] is Array):
			var arr: Array = []
			for i in range(target_count):
				arr.append("")
			modules[slot] = arr
		else:
			var arr: Array = modules[slot]
			while arr.size() < target_count:
				arr.append("")
			if arr.size() > target_count:
				arr.resize(target_count)


## The sockets of a slot, by reference. A hand has no sockets of its own: "weapon_left" / "weapon_right" mean the
## weapon held there, and its modules live on that weapon's inventory entry.
static func _slot_array(norm: String) -> Array:
	if norm == "weapon_left" or norm == "weapon_right":
		var uid := str(GlobalData.weapons.weapon_loadout.get("left" if norm == "weapon_left" else "right", ""))
		var target := _weapon_socket_count(norm)
		var inst := _weapon_instance(uid)
		if inst.is_empty() or target <= 0:
			return []
		if not (inst.get("modules") is Array):
			inst["modules"] = []
		var arr: Array = inst["modules"]
		while arr.size() < target:
			arr.append("")
		return arr
	var v: Variant = GlobalData.weapons.frame_modules.get(norm, [])
	return (v as Array) if v is Array else []


static func _weapon_instance(uid: String) -> Dictionary:
	if uid == "" or GlobalData == null or GlobalData.weapons == null:
		return {}
	for inst in GlobalData.weapons.weapon_inventory:
		if inst is Dictionary and str((inst as Dictionary).get("uid", "")) == uid:
			return inst
	return {}


## The modules fitted on one owned weapon, wherever it is (hand, shoulder, back, stash, another mech).
static func weapon_modules(uid: String) -> Array:
	var v: Variant = _weapon_instance(uid).get("modules", [])
	return (v as Array) if v is Array else []


## Older saves kept weapon modules per hand. They move onto the weapon held there; one that has no free socket
## goes back to the module inventory.
static func _move_hand_modules_to_weapons() -> void:
	for slot in ["weapon_left", "weapon_right"]:
		if not GlobalData.weapons.frame_modules.has(slot):
			continue
		var old: Variant = GlobalData.weapons.frame_modules[slot]
		GlobalData.weapons.frame_modules.erase(slot)
		if not (old is Array):
			continue
		var arr := _slot_array(slot)
		for id in old:
			if str(id) == "":
				continue
			var open_socket := arr.find("")
			if open_socket >= 0:
				arr[open_socket] = str(id)
			else:
				GlobalData.weapons.module_inventory.append(str(id))


static func get_socket_count(slot: String) -> int:
	var norm := normalize_slot_name(slot)
	# A weapon hosts the modules its resource declares (module_sockets, default 1) while it is held in that hand.
	if norm == "weapon_left" or norm == "weapon_right":
		return _weapon_socket_count(norm)
	# The backpack has module sockets only while one is equipped; its item may give its own count (module_slots).
	if norm == "backpack":
		var bp: Variant = GlobalData.weapons.equipped_backpack if GlobalData and GlobalData.weapons else {}
		if bp is Dictionary and not (bp as Dictionary).is_empty():
			return int((bp as Dictionary).get("module_slots", 2))
		return 0
	if GlobalData and GlobalData.weapons and ("equipped_frames" in GlobalData.weapons):
		var frame = GlobalData.weapons.equipped_frames.get(norm, {})
		if frame is Dictionary and not frame.is_empty():
			return FrameSys.get_frame_module_slots(frame, norm)
	return int(DEFAULT_SOCKET_COUNTS.get(norm, 1))


static func get_module(module_id: String) -> Dictionary:
	return MODULE_CATALOG.get(module_id, {})


static func get_installed_module_id(slot: String, socket_index: int) -> String:
	init_slots_if_needed()
	var norm := normalize_slot_name(slot)
	var arr: Array = _slot_array(norm)
	if socket_index >= 0 and socket_index < arr.size():
		return str(arr[socket_index])
	return ""


static func get_installed_module(slot: String, socket_index: int) -> Dictionary:
	var id := get_installed_module_id(slot, socket_index)
	return get_module(id)


static func is_slot_compatible(module_category: String, target_slot: String) -> bool:
	var cat := module_category.to_lower().strip_edges()
	var slot := normalize_slot_name(target_slot)
	if cat == "universal":
		return true
	if cat == "backpack":
		return slot == "backpack"
	if cat == "weapon":
		return slot == "weapon_left" or slot == "weapon_right"
	# "head" modules now sit in the body slot (ADR 0001).
	if cat == "head" and slot == "body":
		return true
	if (cat == "torso" or cat == "body") and slot == "body":
		return true
	if cat == "arm" and (slot == "arm_left" or slot == "arm_right"):
		return true
	if cat == "leg" and slot == "leg":
		return true
	return false


# -----------------------------------------------------------------------------
# INSTALL / UNINSTALL
# -----------------------------------------------------------------------------

static func install_module(slot: String, socket_index: int, module_id: String) -> bool:
	init_slots_if_needed()
	if not MODULE_CATALOG.has(module_id):
		return false
	var mod_data: Dictionary = MODULE_CATALOG[module_id]
	var cat: String = str(mod_data.get("category", "universal"))
	if not is_slot_compatible(cat, slot):
		return false
	
	var norm := normalize_slot_name(slot)
	var arr: Array = _slot_array(norm)
	if socket_index < 0 or socket_index >= arr.size():
		return false
	
	# If old module installed, return it to cargo inventory
	var old_id: String = str(arr[socket_index])
	if old_id != "":
		GlobalData.weapons.module_inventory.append(old_id)
	
	# Remove new module from cargo inventory if present
	var inv: Array = GlobalData.weapons.module_inventory
	var idx = inv.find(module_id)
	if idx != -1:
		inv.remove_at(idx)
	
	arr[socket_index] = module_id
	if not norm.begins_with("weapon_") and placement_entry(norm, socket_index).is_empty():
		set_placement(norm, socket_index, default_placement(norm))
	return true


static func uninstall_module(slot: String, socket_index: int) -> String:
	init_slots_if_needed()
	var norm := normalize_slot_name(slot)
	var arr: Array = _slot_array(norm)
	if socket_index < 0 or socket_index >= arr.size():
		return ""
	var old_id: String = str(arr[socket_index])
	if old_id != "":
		arr[socket_index] = ""
		GlobalData.weapons.module_inventory.append(old_id)
	clear_placement(norm, socket_index)
	return old_id


# -----------------------------------------------------------------------------
# THE ONE MODULE STORE (owner decision 2026-12-07)
# A module belongs to a frame: it sits in one of the frame's sockets, weapons.frame_modules[slot][socket].
# A weapon module belongs to one physical weapon (owner decision 2026-12-16): it sits on that weapon's own
# weapon_inventory entry, entry["modules"][socket], and stays with it when the weapon is swapped, stored or on
# another mech.
# A module that is not fitted waits in weapons.module_inventory. Where a fitted module sits on the mech
# (drag in the hangar) is kept per socket in weapons.module_placements[slot][str(socket)]. Nothing else
# stores modules: the old attachments list is gone. Armour carries no modules.
# -----------------------------------------------------------------------------

## A module as the UI and the 3D mount read it: one catalog, one shape.
static func view(module_id: String) -> Dictionary:
	var m := get_module(module_id)
	if m.is_empty():
		return {}
	return {
		"id": module_id,
		"name": str(m.get("name", module_id)),
		"slot": str(m.get("category", "")),
		"type": str(m.get("tier", "")),
		"desc": str(m.get("desc", "")),
		"weight": float(m.get("weight", 0.0)),
		"color": m.get("rarity_color", Color(0.2, 0.7, 1.0)),
		"effects": m.get("effects", {}),
		"stats": m.get("stats", {}),
		"level": int(m.get("level", 1)),
	}


## How many copies of a module the player owns and has not fitted.
static func owned_count(module_id: String) -> int:
	var n := 0
	for id in GlobalData.weapons.module_inventory:
		if str(id) == module_id:
			n += 1
	return n


## The first socket of a slot that holds `module_id`, or -1.
static func find_fitted(module_id: String, slot: String) -> int:
	init_slots_if_needed()
	var arr: Array = _slot_array(normalize_slot_name(slot))
	for i in range(arr.size()):
		if str(arr[i]) == module_id:
			return i
	return -1


## Where a socket's module sits on the mech: position, rotation and scale.
static func default_placement(slot: String) -> Dictionary:
	var pos := Vector3.ZERO
	match normalize_slot_name(slot):
		"body": pos = Vector3(0.0, 0.2, -0.45)
		"arm_left": pos = Vector3(-0.05, -0.2, -0.25)
		"arm_right": pos = Vector3(0.05, -0.2, -0.25)
		"leg": pos = Vector3(0.0, -0.45, -0.2)
	return {"position": pos, "rotation": Vector3.ZERO, "scale": Vector3.ONE}


static func placement_entry(slot: String, socket_index: int) -> Dictionary:
	var by_slot: Dictionary = GlobalData.weapons.module_placements.get(normalize_slot_name(slot), {})
	var v: Variant = by_slot.get(str(socket_index), {})
	return (v as Dictionary) if v is Dictionary else {}


static func placement_of(slot: String, socket_index: int) -> Dictionary:
	var entry := placement_entry(slot, socket_index)
	return entry if not entry.is_empty() else default_placement(slot)


static func set_placement(slot: String, socket_index: int, placement: Dictionary) -> void:
	var norm := normalize_slot_name(slot)
	var by_slot: Dictionary = GlobalData.weapons.module_placements.get(norm, {})
	by_slot[str(socket_index)] = {
		"position": placement.get("position", Vector3.ZERO),
		"rotation": placement.get("rotation", Vector3.ZERO),
		"scale": placement.get("scale", Vector3.ONE),
	}
	GlobalData.weapons.module_placements[norm] = by_slot


static func clear_placement(slot: String, socket_index: int) -> void:
	var norm := normalize_slot_name(slot)
	var by_slot: Dictionary = GlobalData.weapons.module_placements.get(norm, {})
	by_slot.erase(str(socket_index))


## Every fitted module on the mech, one entry per socket (the 3D mount and the weight read these).
static func _weapon_socket_count(hand_slot: String) -> int:
	var hand := "left" if hand_slot == "weapon_left" else "right"
	var uid := str(GlobalData.weapons.weapon_loadout.get(hand, ""))
	if uid == "":
		return 0
	for inst in GlobalData.weapons.weapon_inventory:
		if inst is Dictionary and str((inst as Dictionary).get("uid", "")) == uid:
			var path := str((inst as Dictionary).get("path", ""))
			if ResourceLoader.exists(path):
				var res: Variant = load(path)
				if res and "module_sockets" in res:
					return int(res.module_sockets)
			return 1
	return 0


static func installed_entries() -> Array:
	init_slots_if_needed()
	var out: Array = []
	for slot in GlobalData.MECHA_SLOTS:
		out.append_array(installed_entries_for_slot(slot))
	out.append_array(installed_entries_for_slot("backpack"))
	out.append_array(installed_entries_for_slot("weapon_left"))
	out.append_array(installed_entries_for_slot("weapon_right"))
	return out


static func installed_entries_for_slot(slot: String) -> Array:
	init_slots_if_needed()
	var norm := normalize_slot_name(slot)
	var out: Array = []
	if (norm == "backpack" or norm == "weapon_left" or norm == "weapon_right") and get_socket_count(norm) == 0:
		return out
	var arr: Array = _slot_array(norm)
	for i in range(arr.size()):
		var mid := str(arr[i])
		if mid == "" or not MODULE_CATALOG.has(mid):
			continue
		var entry := view(mid)
		entry["slot"] = norm
		entry["socket"] = i
		var pl := placement_of(norm, i)
		entry["position"] = pl.get("position", Vector3.ZERO)
		entry["rotation"] = pl.get("rotation", Vector3.ZERO)
		entry["scale"] = pl.get("scale", Vector3.ONE)
		out.append(entry)
	return out


## Weight of the modules fitted in one slot (`excluding_socket` leaves one socket out).
static func slot_weight(slot: String, excluding_socket: int = -1) -> float:
	var total := 0.0
	for e in installed_entries_for_slot(slot):
		if int((e as Dictionary).get("socket", -1)) != excluding_socket:
			total += float((e as Dictionary).get("weight", 0.0))
	return total


## Catalog modules that fit a slot.
static func compatible_ids(slot: String) -> Array:
	var out: Array = []
	for id in MODULE_CATALOG:
		if is_slot_compatible(str(MODULE_CATALOG[id].get("category", "")), slot):
			out.append(str(id))
	out.sort()
	return out


## Fits one owned module into the first empty compatible socket of a slot (the hangar's EQUIP).
static func equip_from_inventory(module_id: String, slot: String) -> Dictionary:
	init_slots_if_needed()
	if not MODULE_CATALOG.has(module_id) or owned_count(module_id) <= 0:
		return {"ok": false, "reason": "not_owned", "module_id": module_id}
	var norm := normalize_slot_name(slot)
	if not is_slot_compatible(str(MODULE_CATALOG[module_id].get("category", "")), norm):
		return {"ok": false, "reason": "incompatible_slot", "module_id": module_id}
	var arr: Array = _slot_array(norm)
	var socket := -1
	for i in range(arr.size()):
		if str(arr[i]) == "":
			socket = i
			break
	if socket == -1:
		return {"ok": false, "reason": "sockets_full", "module_id": module_id}
	if not install_module(norm, socket, module_id):
		return {"ok": false, "reason": "install_failed", "module_id": module_id}
	return {"ok": true, "reason": "", "module_id": module_id, "slot": norm, "socket": socket}


## Takes the module out of a socket back into the inventory (the hangar's UNEQUIP).
static func unequip_at(slot: String, socket_index: int) -> Dictionary:
	var removed := uninstall_module(slot, socket_index)
	if removed == "":
		return {"ok": false, "reason": "socket_empty"}
	return {"ok": true, "reason": "", "module_id": removed}


## Moves the modules of a legacy save (its old attachments list) into the one store. A module goes
## into its slot's first free socket with its old place; one that does not fit goes to the inventory;
## a backpack goes to its own field; anything else is dropped. Returns the counts.
static func migrate_legacy(legacy: Array, backpack_ids: Variant) -> Dictionary:
	init_slots_if_needed()
	var counts := {"installed": 0, "stored": 0, "backpacks": 0, "dropped": 0}
	for att in legacy:
		if not (att is Dictionary):
			counts["dropped"] = int(counts["dropped"]) + 1
			continue
		var d: Dictionary = att
		var aid := str(d.get("id", ""))
		var aslot := str(d.get("slot", ""))
		if aid in backpack_ids or aslot == "backpack":
			if GlobalData.weapons.equipped_backpack.is_empty():
				GlobalData.weapons.equipped_backpack = d.duplicate(true)
				counts["backpacks"] = int(counts["backpacks"]) + 1
			else:
				counts["dropped"] = int(counts["dropped"]) + 1
			continue
		if not MODULE_CATALOG.has(aid):
			counts["dropped"] = int(counts["dropped"]) + 1
			continue
		var norm := normalize_slot_name(aslot)
		if find_fitted(aid, norm) != -1:
			continue
		var placed := false
		if is_slot_compatible(str(MODULE_CATALOG[aid].get("category", "")), norm):
			var arr: Array = _slot_array(norm)
			for i in range(arr.size()):
				if str(arr[i]) == "":
					if install_module(norm, i, aid):
						var pos: Variant = d.get("position", null)
						if pos is Vector3 or pos is Dictionary:
							set_placement(norm, i, {"position": _vec(pos), "rotation": _vec(d.get("rotation", Vector3.ZERO)), "scale": _vec(d.get("scale", Vector3.ONE))})
						placed = true
					break
		if placed:
			counts["installed"] = int(counts["installed"]) + 1
		else:
			GlobalData.weapons.module_inventory.append(aid)
			counts["stored"] = int(counts["stored"]) + 1
	return counts


static func _vec(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v is Dictionary:
		return Vector3(float(v.get("x", 0.0)), float(v.get("y", 0.0)), float(v.get("z", 0.0)))
	return Vector3.ZERO


static func get_all_installed_modules() -> Array[Dictionary]:
	init_slots_if_needed()
	var list: Array[Dictionary] = []
	for slot in GlobalData.MECHA_SLOTS:
		var arr: Array = GlobalData.weapons.frame_modules.get(slot, [])
		for mod_id in arr:
			if mod_id != "" and MODULE_CATALOG.has(mod_id):
				list.append(MODULE_CATALOG[mod_id])
	return list


static func has_module(module_id: String) -> bool:
	init_slots_if_needed()
	for slot in GlobalData.MECHA_SLOTS:
		var arr: Array = GlobalData.weapons.frame_modules.get(slot, [])
		if arr.has(module_id):
			return true
	return false


static func get_module_effect(module_id: String, effect_key: String, default_val = null):
	if not has_module(module_id):
		return default_val
	var mod := get_module(module_id)
	var effs: Dictionary = mod.get("effects", {})
	return effs.get(effect_key, default_val)


# -----------------------------------------------------------------------------
# COMBAT STAT & SYNERGY CALCULATORS
# -----------------------------------------------------------------------------

## V8 Twin-Turbo dash stacking multiplier
static func calculate_dash_stack_multiplier(stacks: int) -> float:
	if not has_module("v8_twin_turbo"):
		return 1.0
	var boost: float = float(get_module_effect("v8_twin_turbo", "dash_stack_boost", 0.20))
	var max_stacks: int = int(get_module_effect("v8_twin_turbo", "max_dash_stacks", 3))
	var clamped_stacks := clampi(stacks, 0, max_stacks)
	return 1.0 + float(clamped_stacks) * boost


## Heat-to-Kinetic Converter fire-rate multiplier
static func calculate_heat_fire_rate_multiplier(heat_ratio: float) -> float:
	if not has_module("heat_kinetic_converter"):
		return 1.0
	var scale: float = float(get_module_effect("heat_kinetic_converter", "heat_fire_rate_scale", 0.50))
	# Scales from 0.50 heat to 1.0 heat
	var active_ratio = clampf((heat_ratio - 0.4) / 0.6, 0.0, 1.0)
	return 1.0 + active_ratio * scale


## Heat-to-Kinetic Converter projectile speed multiplier
static func calculate_heat_proj_speed_multiplier(heat_ratio: float) -> float:
	if not has_module("heat_kinetic_converter"):
		return 1.0
	var scale: float = float(get_module_effect("heat_kinetic_converter", "heat_proj_speed_scale", 0.35))
	var active_ratio = clampf((heat_ratio - 0.4) / 0.6, 0.0, 1.0)
	return 1.0 + active_ratio * scale


## Cryo/Vent heat-management multipliers. Each installed heat module
## contributes its own multiplier; multiple modules stack multiplicatively
## so a full cryo + vent build is strong but never free.
static func calculate_heat_capacity_multiplier() -> float:
	if GlobalData == null or GlobalData.weapons == null:
		return 1.0
	var mult := 1.0
	for mod in get_all_installed_modules():
		var effs: Dictionary = mod.get("effects", {})
		if effs.has("heat_capacity_mult"):
			mult *= float(effs["heat_capacity_mult"])
	return mult


static func calculate_heat_cool_rate_multiplier() -> float:
	if GlobalData == null or GlobalData.weapons == null:
		return 1.0
	var mult := 1.0
	for mod in get_all_installed_modules():
		var effs: Dictionary = mod.get("effects", {})
		if effs.has("heat_cool_rate_mult"):
			mult *= float(effs["heat_cool_rate_mult"])
	return mult


static func calculate_heat_per_shot_multiplier() -> float:
	if GlobalData == null or GlobalData.weapons == null:
		return 1.0
	var mult := 1.0
	for mod in get_all_installed_modules():
		var effs: Dictionary = mod.get("effects", {})
		if effs.has("heat_per_shot_mult"):
			mult *= float(effs["heat_per_shot_mult"])
	return mult


## Counts total damaged / broken / patched outer armor slots for Berserk synergy
## Rounds this weapon holds, its own modules included. Percentages add up, and any bonus gives at least 1 round
## so a 2-round gun still gains. A weapon without a magazine, or one nobody owns, keeps its base size.
static func magazine_size(weapon: WeaponPart) -> int:
	if weapon == null:
		return 0
	var base := weapon.max_ammo
	if base <= 0 or base >= 999 or weapon.instance_uid == "":
		return base
	var fitted := weapon_modules(weapon.instance_uid)
	var pct := 0.0
	for i in range(mini(fitted.size(), weapon.module_sockets)):
		var effects: Dictionary = get_module(str(fitted[i])).get("effects", {})
		pct += float(effects.get("mag_size_pct", 0.0))
	if pct <= 0.0:
		return base
	return base + maxi(1, roundi(base * pct))


static func get_total_broken_or_bound_slots() -> int:
	if GlobalData == null or GlobalData.weapons == null:
		return 0
	var count: int = 0
	for slot in GlobalData.MECHA_SLOTS:
		var is_broken := float(GlobalData.weapons.part_damage.get(slot, 0.0)) >= 1.0
		var is_bound := bool(GlobalData.weapons.frame_bindings.get(slot, false))
		var is_patched := bool(GlobalData.weapons.scrap_patches.has(slot))
		if is_broken or is_bound or is_patched:
			count += 1
	return count


## Exposed Frame Berserk speed multiplier
static func calculate_berserk_speed_multiplier() -> float:
	if not has_module("exposed_frame_berserk"):
		return 1.0
	var count := get_total_broken_or_bound_slots()
	var per_slot: float = float(get_module_effect("exposed_frame_berserk", "broken_slot_speed", 0.15))
	return 1.0 + float(count) * per_slot


## Exposed Frame Berserk melee damage multiplier
static func calculate_berserk_melee_multiplier() -> float:
	if not has_module("exposed_frame_berserk"):
		return 1.0
	var count := get_total_broken_or_bound_slots()
	var per_slot: float = float(get_module_effect("exposed_frame_berserk", "broken_slot_melee", 0.25))
	return 1.0 + float(count) * per_slot


# ===========================================================================
# TECHNOLOGY BRIDGE QUERIES (Phase 2D Integration)
# ===========================================================================

## Returns the bridge capabilities dictionary for a given module ID or dictionary.
static func get_module_bridge_capabilities(module_data_or_id: Variant) -> Dictionary:
	if module_data_or_id is Dictionary:
		return module_data_or_id.get("bridge_capabilities", {}).duplicate(true)
	elif module_data_or_id is String:
		var mod := get_module(str(module_data_or_id))
		return mod.get("bridge_capabilities", {}).duplicate(true)
	return {}


## Returns an array of bridge capability dictionaries for all currently installed modules across all slots.
static func get_installed_bridge_capabilities() -> Array:
	var list: Array = []
	for mod in get_all_installed_modules():
		var caps: Dictionary = mod.get("bridge_capabilities", {})
		if not caps.is_empty():
			list.append(caps.duplicate(true))
	return list


## Evaluates whether a module can bridge a specific technology ID.
static func bridges_technology(module_data_or_id: Variant, tech_id: String) -> bool:
	var ts = load("res://scripts/systems/technology_system.gd")
	return ts.can_module_bridge_technology(module_data_or_id, tech_id)

