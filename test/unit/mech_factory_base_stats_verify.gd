extends Node
## MECH BLUEPRINT BASE STATS VERIFY.
##
## Locks the enemy base stats and HP after they moved from EnemyAttackTemplates
## into MechBlueprint, and checks the facade and the enemy node still agree.

const MechBlueprint = preload("res://scripts/mecha/mech_blueprint.gd")
const MechFactory = preload("res://scripts/mecha/mech_factory.gd")
const EnemyAttackTemplates = preload("res://scripts/mecha/ai/enemy_attack_templates.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MECH_STATS OK: " + name)
	else:
		_fails += 1
		printerr("MECH_STATS FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_literal_values()
	_test_facade_matches_blueprint()
	await _test_enemy_node_uses_blueprint()
	print("MECH_FACTORY_BASE_STATS_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("MECH_FACTORY_BASE_STATS_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_MECH_FACTORY_BASE_STATS_TESTS_PASSED")
		get_tree().quit(0)


func _test_literal_values() -> void:
	var r := MechBlueprint.enemy_stats(0, false)
	_check(is_equal_approx(r["move_speed"], 7.5) and is_equal_approx(r["attack_damage"], 9.0) and is_equal_approx(r["attack_cooldown"], 2.2), "rusher grunt: 7.5 speed, 9 damage, 2.2 cooldown")
	r = MechBlueprint.enemy_stats(0, true)
	_check(is_equal_approx(r["move_speed"], 8.0) and is_equal_approx(r["attack_damage"], 12.0), "rusher full rig: 8.0 speed, 12 damage")
	r = MechBlueprint.enemy_stats(2, false)
	_check(is_equal_approx(r["move_speed"], 5.8) and is_equal_approx(r["attack_damage"], 50.0) and is_equal_approx(r["attack_cooldown"], 4.0), "heavy: 5.8 speed, 50 damage, 4.0 cooldown")
	r = MechBlueprint.enemy_stats(3, false)
	_check(is_equal_approx(r["attack_damage"], 0.0) and is_equal_approx(r["attack_range"], 40.0), "support: no damage, 40 range")
	_check(MechBlueprint.enemy_stats(9, false).is_empty(), "unknown archetype has no stats")
	var hp := MechBlueprint.enemy_hp(2, false)
	_check(is_equal_approx(hp["armor"], 150.0) and is_equal_approx(hp["frame"], 200.0), "heavy HP: 150 armour, 200 frame")
	hp = MechBlueprint.enemy_hp(4, true)
	_check(is_equal_approx(hp["armor"], 90.0) and is_equal_approx(hp["frame"], 110.0), "shield melee full rig HP: 90 armour, 110 frame")


func _test_facade_matches_blueprint() -> void:
	var same := true
	for arch in range(6):
		for full in [false, true]:
			if EnemyAttackTemplates.get_stats(arch, full) != MechBlueprint.enemy_stats(arch, full):
				same = false
			if EnemyAttackTemplates.get_hp(arch, full) != MechBlueprint.enemy_hp(arch, full):
				same = false
	_check(same, "EnemyAttackTemplates facade returns the blueprint values for every archetype")
	_check(EnemyAttackTemplates.Archetype.SHIELD_RANGED == 5, "the Archetype enum still maps 5 to SHIELD_RANGED")


func _test_enemy_node_uses_blueprint() -> void:
	var scene: PackedScene = load("res://scenes/mecha/enemy_dummy.tscn")
	var d: Node3D = scene.instantiate()
	d.set("archetype", 0)
	add_child(d)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(is_equal_approx(float(d.get("attack_damage")), 9.0), "a rusher node gets its blueprint damage on _ready")
	_check(is_equal_approx(float(d.get("move_speed")), 7.5), "a rusher node gets its blueprint speed on _ready")
	var holder := Node3D.new()
	add_child(holder)
	_check(not MechFactory.apply_enemy_base_stats(holder, 9), "the factory refuses an archetype with no stats")
	d.queue_free()
	holder.queue_free()
	await get_tree().process_frame
