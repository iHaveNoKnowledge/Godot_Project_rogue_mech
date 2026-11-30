class_name EnemyAttackTemplates
extends RefCounted

## Facade over MechBlueprint. The numbers now live in MechBlueprint.enemy_stats /
## enemy_hp so enemies and other mech consumers read one table. This class stays
## so existing callers and tests keep working.
## 4 = SHIELD_MELEE (shield + blade), 5 = SHIELD_RANGED (shield + gun).

const MechBlueprint = preload("res://scripts/mecha/mech_blueprint.gd")

enum Archetype { RUSHER, RANGED, HEAVY, SUPPORT, SHIELD_MELEE, SHIELD_RANGED }


static func get_stats(archetype: int, is_full: bool = false) -> Dictionary:
	return MechBlueprint.enemy_stats(archetype, is_full)


static func get_hp(archetype: int, is_full: bool = false) -> Dictionary:
	return MechBlueprint.enemy_hp(archetype, is_full)
