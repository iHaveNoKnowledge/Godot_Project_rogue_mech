class_name MechBlueprint
extends RefCounted

## ---------------------------------------------------------------------------
## MECH BLUEPRINT — pure data for mech definitions (no scene or node access).
##
## Step 1 of the blueprint/factory migration (enemies first). Holds the
## per-archetype energy economy that used to live as a match table inside
## enemy_dummy.gd. Consumers call MechFactory, never these tables directly.
##
## Keys are the enemy_dummy field names so the factory can apply them with a
## plain property write. A key missing from a profile keeps the node's default.
## ---------------------------------------------------------------------------

## Energy economy per enemy archetype (0 RUSHER, 1 RANGED, 2 HEAVY, 3 SUPPORT,
## 4 SHIELD MELEE, 5 SHIELD RANGED). Values are unchanged from the original
## enemy_dummy._apply_energy_tuning() table.
const ENEMY_ENERGY_PROFILES := {
	0: {  # RUSHER — pricey dashes and swings, fast regen, short withdrawals.
		"dash_energy_cost": 20.0,
		"attack_energy_cost": 6.0,
		"energy_regen_rate": 12.0,
		"low_energy_threshold": 15.0,
		"recharged_energy": 50.0,
		"flee_speed_mult": 1.5,
	},
	1: {  # RANGED — sustained fire outpaces regen, pulls out early.
		"dash_energy_cost": 18.0,
		"attack_energy_cost": 6.0,
		"energy_regen_rate": 8.0,
		"low_energy_threshold": 25.0,
		"recharged_energy": 70.0,
		"flee_speed_mult": 1.1,
	},
	2: {  # HEAVY — the charge is the only real drain; a fleeing heavy is slow.
		"dash_energy_cost": 18.0,
		"attack_energy_cost": 5.0,
		"charge_energy_cost": 5.0,
		"energy_regen_rate": 7.0,
		"low_energy_threshold": 15.0,
		"recharged_energy": 40.0,
		"flee_speed_mult": 0.9,
	},
	3: {  # SUPPORT — cheap heals, stays in the fight.
		"dash_energy_cost": 18.0,
		"attack_energy_cost": 5.0,
		"energy_regen_rate": 9.0,
		"low_energy_threshold": 20.0,
		"recharged_energy": 60.0,
		"flee_speed_mult": 1.2,
	},
	4: {  # SHIELD MELEE — deliberate brawler, slow-ish regen.
		"dash_energy_cost": 18.0,
		"attack_energy_cost": 6.0,
		"energy_regen_rate": 8.0,
		"low_energy_threshold": 15.0,
		"recharged_energy": 45.0,
		"flee_speed_mult": 1.1,
	},
	5: {  # SHIELD RANGED — sustained fire drains it like a ranged unit.
		"dash_energy_cost": 18.0,
		"attack_energy_cost": 6.0,
		"energy_regen_rate": 8.0,
		"low_energy_threshold": 25.0,
		"recharged_energy": 70.0,
		"flee_speed_mult": 1.1,
	},
}


## Returns a copy of the energy profile for an archetype, or {} when unknown.
static func enemy_energy_profile(archetype: int) -> Dictionary:
	if not ENEMY_ENERGY_PROFILES.has(archetype):
		return {}
	return (ENEMY_ENERGY_PROFILES[archetype] as Dictionary).duplicate(true)


## Frame durability tier per archetype. frame_catalog[slot] is ordered
## [standard, valkyrion, medium, heavy]; Valkyrion tier is filtered out first,
## so the index points into [standard, medium, heavy].
const ENEMY_FRAME_TIER := {
	0: 0,  # Rusher: lightest
	1: 1,  # Ranged: medium
	2: 2,  # Heavy: heaviest non-blueprint
	3: 1,  # Support: medium
	4: 1,  # Shield melee: medium
	5: 1,  # Shield ranged: medium
}

## Base faction-less paint per archetype (used when the run has no faction paint).
const ENEMY_PALETTES := {
	1: {"default": Color(0.25, 0.55, 0.8), "head": Color(0.2, 0.5, 0.75)},
	2: {"default": Color(0.65, 0.15, 0.2), "head": Color(0.75, 0.2, 0.15)},
	3: {"default": Color(0.75, 0.65, 0.2), "head": Color(0.8, 0.7, 0.25)},
	4: {"default": Color(0.25, 0.35, 0.55), "head": Color(0.3, 0.5, 0.8)},
	5: {"default": Color(0.6, 0.4, 0.2), "head": Color(0.85, 0.6, 0.25)},
}
const ENEMY_PALETTE_DEFAULT := {"default": Color(0.75, 0.2, 0.2), "head": Color(0.85, 0.25, 0.25)}

## Uniform root scale per archetype (heavy titans are bulkier on screen).
const ENEMY_BODY_SCALE := {
	2: 1.10,  # Heavy Titan: 5.20m
	3: 1.03,  # Support: 4.86m
}


static func enemy_frame_tier(archetype: int) -> int:
	return int(ENEMY_FRAME_TIER.get(archetype, 0))


static func enemy_palette(archetype: int) -> Dictionary:
	if ENEMY_PALETTES.has(archetype):
		return (ENEMY_PALETTES[archetype] as Dictionary).duplicate(true)
	return ENEMY_PALETTE_DEFAULT.duplicate(true)


static func enemy_body_scale(archetype: int) -> float:
	return float(ENEMY_BODY_SCALE.get(archetype, 1.0))


## Magazine and reload per archetype. mag_mult is reserve magazines: boss, ace,
## or grunt. Archetypes not listed are ammo-free (max_ammo 0, reserve -1).
const ENEMY_AMMO := {
	1: {"max_ammo": 25, "reload_time": 3.0, "mag_boss": 8, "mag_ace": 4, "mag_grunt": 3},  # RANGED
	2: {"max_ammo": 6, "reload_time": 4.0, "mag_boss": 6, "mag_ace": 3, "mag_grunt": 2},   # HEAVY
	5: {"max_ammo": 25, "reload_time": 3.0, "mag_boss": 6, "mag_ace": 3, "mag_grunt": 2},  # SHIELD RANGED
}

## Tracer colour and damage type per archetype. Rusher, melee-only units, and
## others use the default colour and pierce.
const ENEMY_FIRE_COLOR := {
	0: Color(1.0, 0.55, 0.2),   # Rusher: orange
	2: Color(0.9, 0.25, 0.25),  # Heavy: red
	3: Color(0.6, 0.85, 0.35),  # Support: lime
	4: Color(0.35, 0.6, 1.0),   # Shield melee: steel blue
	5: Color(1.0, 0.6, 0.2),    # Shield ranged: amber
}
const ENEMY_FIRE_TYPE := {
	2: "blunt",  # Heavy cannon shells
	3: "heat",   # Support missiles
}

## Shield plates per archetype (only the shield archetypes carry one).
const ENEMY_SHIELD := {
	4: {"max_hp": 180.0, "type": "blunt"},   # SHIELD MELEE: anti-blunt slab
	5: {"max_hp": 120.0, "type": "pierce"},  # SHIELD RANGED: anti-pierce field
}


static func enemy_ammo_profile(archetype: int, is_boss: bool, is_ace: bool) -> Dictionary:
	if not ENEMY_AMMO.has(archetype):
		# Ammo-free: reload time is left untouched, as before the migration.
		return {"max_ammo": 0, "reserve_ammo": -1}
	var a: Dictionary = ENEMY_AMMO[archetype]
	var mag: int = int(a["mag_boss"]) if is_boss else (int(a["mag_ace"]) if is_ace else int(a["mag_grunt"]))
	return {
		"max_ammo": int(a["max_ammo"]),
		"reload_time": float(a["reload_time"]),
		"reserve_ammo": int(a["max_ammo"]) * mag,
	}


static func enemy_fire_style(archetype: int) -> Dictionary:
	return {
		"color": ENEMY_FIRE_COLOR.get(archetype, Color(1.0, 0.35, 0.2)),
		"damage_type": str(ENEMY_FIRE_TYPE.get(archetype, "pierce")),
	}


static func enemy_shield_profile(archetype: int) -> Dictionary:
	if ENEMY_SHIELD.has(archetype):
		return (ENEMY_SHIELD[archetype] as Dictionary).duplicate(true)
	return {"max_hp": 0.0, "type": ""}


## Base stats per archetype (moved verbatim from EnemyAttackTemplates).
## is_full selects the full-rig variant. Returns {} for unknown archetypes.
static func enemy_stats(archetype: int, is_full: bool = false) -> Dictionary:
	match archetype:
		4:
			return {
				"move_speed": 7.0 if not is_full else 7.5,
				"roller_speed": 14.5,
				"attack_range": 8.5,
				"pacing_range_min": 6.0,
				"pacing_range_max": 8.5,
				"lunge_speed": 10.0,
				"windup_time": 0.8,
				"recovery_time": 1.0,
				"attack_damage": 14.0 if is_full else 10.0,
				"attack_cooldown": 2.4,
			}
		5:
			return {
				"move_speed": 6.8 if not is_full else 7.2,
				"roller_speed": 14.0,
				"attack_range": 50.0,
				"attack_damage": 22.0 if is_full else 16.0,
				"attack_cooldown": 1.2,
			}
		0:
			return {
				"move_speed": 7.5 if not is_full else 8.0,
				"roller_speed": 16.0,
				"attack_range": 8.5,
				"pacing_range_min": 6.0,
				"pacing_range_max": 8.5,
				"lunge_speed": 11.5,
				"windup_time": 0.6,
				"recovery_time": 0.85,
				"attack_damage": 12.0 if is_full else 9.0,
				"attack_cooldown": 2.2,
			}
		1:
			return {
				"move_speed": 6.5 if not is_full else 7.0,
				"roller_speed": 13.5,
				"attack_range": 60.0,
				"attack_damage": 15.0 if is_full else 12.0,
				"attack_cooldown": 0.6,
			}
		2:
			return {
				"move_speed": 5.8,
				"roller_speed": 12.0,
				"attack_range": 10.0,
				"attack_damage": 50.0,
				"attack_cooldown": 4.0,
			}
		3:
			return {
				"move_speed": 7.0 if not is_full else 7.5,
				"roller_speed": 14.0,
				"attack_range": 40.0,
				"attack_damage": 0.0,
				"attack_cooldown": 1.0,
			}
	return {}


static func enemy_hp(archetype: int, is_full: bool = false) -> Dictionary:
	match archetype:
		4:
			if is_full:
				return {"armor": 90.0, "frame": 110.0}
			else:
				return {"armor": 45.0, "frame": 65.0}
		5:
			if is_full:
				return {"armor": 70.0, "frame": 90.0}
			else:
				return {"armor": 40.0, "frame": 55.0}
		0:
			if is_full:
				return {"armor": 80.0, "frame": 100.0}
			else:
				return {"armor": 40.0, "frame": 60.0}
		1:
			if is_full:
				return {"armor": 50.0, "frame": 70.0}
			else:
				return {"armor": 30.0, "frame": 40.0}
		2:
			return {"armor": 150.0, "frame": 200.0}
		3:
			if is_full:
				return {"armor": 40.0, "frame": 50.0}
			else:
				return {"armor": 20.0, "frame": 30.0}
	return {}

## Dummy (enemy/ally) socket overrides on top of FrameVariantData.STANDARD_REST.
## Head sits higher than the production tscn pivot (4.681 vs 4.377) and this is
## pinned by test/unit/mecha_combat_refinements_verify.gd. Change it here only.
const DUMMY_SOCKET_OVERRIDES := {
	"Head": Vector3(0, 4.681, -0.0672),
}
