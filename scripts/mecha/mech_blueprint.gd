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
