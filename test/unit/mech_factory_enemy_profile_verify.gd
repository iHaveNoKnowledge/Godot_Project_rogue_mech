extends Node
## MECH BLUEPRINT / FACTORY (ENEMY PROFILE) VERIFY.
##
## Locks the enemy energy economy so the move from enemy_dummy.gd's match table
## into MechBlueprint + MechFactory changes no numbers:
## 1. Every archetype profile equals the original tuning values (literal copy).
## 2. Unknown archetypes produce an empty profile and write nothing.
## 3. Applying a profile to a real enemy node writes the expected fields.
## 4. An enemy built from the scene gets its archetype's energy economy on _ready.

const MechBlueprint = preload("res://scripts/mecha/mech_blueprint.gd")
const MechFactory = preload("res://scripts/mecha/mech_factory.gd")

# Literal copy of the pre-refactor table. Do not "fix" these here: if a balance
# change is wanted, change it deliberately and update this expectation too.
const EXPECTED := {
	0: {"dash_energy_cost": 20.0, "attack_energy_cost": 6.0, "energy_regen_rate": 12.0, "low_energy_threshold": 15.0, "recharged_energy": 50.0, "flee_speed_mult": 1.5},
	1: {"dash_energy_cost": 18.0, "attack_energy_cost": 6.0, "energy_regen_rate": 8.0, "low_energy_threshold": 25.0, "recharged_energy": 70.0, "flee_speed_mult": 1.1},
	2: {"dash_energy_cost": 18.0, "attack_energy_cost": 5.0, "charge_energy_cost": 5.0, "energy_regen_rate": 7.0, "low_energy_threshold": 15.0, "recharged_energy": 40.0, "flee_speed_mult": 0.9},
	3: {"dash_energy_cost": 18.0, "attack_energy_cost": 5.0, "energy_regen_rate": 9.0, "low_energy_threshold": 20.0, "recharged_energy": 60.0, "flee_speed_mult": 1.2},
	4: {"dash_energy_cost": 18.0, "attack_energy_cost": 6.0, "energy_regen_rate": 8.0, "low_energy_threshold": 15.0, "recharged_energy": 45.0, "flee_speed_mult": 1.1},
	5: {"dash_energy_cost": 18.0, "attack_energy_cost": 6.0, "energy_regen_rate": 8.0, "low_energy_threshold": 25.0, "recharged_energy": 70.0, "flee_speed_mult": 1.1},
}

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MECH_FACTORY OK: " + name)
	else:
		_fails += 1
		printerr("MECH_FACTORY FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_profiles_match_original_table()
	_test_unknown_archetype()
	await _test_applied_to_enemy_node()

	print("MECH_FACTORY_ENEMY_PROFILE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("MECH_FACTORY_ENEMY_PROFILE_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_MECH_FACTORY_ENEMY_PROFILE_TESTS_PASSED")
		get_tree().quit(0)


func _test_profiles_match_original_table() -> void:
	for arch in EXPECTED:
		var profile := MechBlueprint.enemy_energy_profile(arch)
		var exp: Dictionary = EXPECTED[arch]
		var same := profile.size() == exp.size()
		for key in exp:
			if not profile.has(key) or not is_equal_approx(float(profile[key]), float(exp[key])):
				same = false
		_check(same, "archetype %d profile matches the original tuning" % arch)


func _test_unknown_archetype() -> void:
	_check(MechBlueprint.enemy_energy_profile(9).is_empty(), "an unknown archetype has no profile")
	var holder := Node.new()
	add_child(holder)
	_check(MechFactory.apply_enemy_energy_profile(holder, 9) == 0, "an unknown archetype writes no fields")
	holder.queue_free()


func _test_applied_to_enemy_node() -> void:
	var scene: PackedScene = load("res://scenes/mecha/enemy_dummy.tscn")
	for arch in [0, 2]:
		var d: Node3D = scene.instantiate()
		d.set("archetype", arch)
		add_child(d)
		await get_tree().process_frame
		await get_tree().process_frame
		var exp: Dictionary = EXPECTED[arch]
		var ok := true
		for key in exp:
			if not is_equal_approx(float(d.get(key)), float(exp[key])):
				ok = false
		_check(ok, "an enemy built as archetype %d gets its energy economy on _ready" % arch)
		d.queue_free()
		await get_tree().process_frame
