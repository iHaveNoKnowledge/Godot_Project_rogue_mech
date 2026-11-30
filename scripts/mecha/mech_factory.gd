class_name MechFactory
extends RefCounted

## ---------------------------------------------------------------------------
## MECH FACTORY — the single place that turns a MechBlueprint into a configured
## mech. Step 1 covers enemy energy economy only. Frame assembly, armour,
## modules, paint, and weapons still live in their existing owners and move
## here one slice at a time.
## ---------------------------------------------------------------------------


## Applies the enemy archetype's energy profile to an enemy node. Keys absent
## from the profile keep the node's current value. Returns the number of
## fields written, so callers and tests can check the profile was applied.
static func apply_enemy_energy_profile(enemy: Object, archetype: int) -> int:
	var profile := MechBlueprint.enemy_energy_profile(archetype)
	var written := 0
	for key in profile:
		enemy.set(key, profile[key])
		written += 1
	return written
