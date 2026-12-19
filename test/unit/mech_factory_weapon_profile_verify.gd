extends Node
## MECH FACTORY WEAPON / SHIELD PROFILE VERIFY.
##
## Locks the enemy ammo, fire style, and shield numbers after they moved from
## enemy_dummy.gd into MechBlueprint + MechFactory. Expectations are literal
## copies of the original values.

const MechBlueprint = preload("res://scripts/mecha/mech_blueprint.gd")
const MechFactory = preload("res://scripts/mecha/mech_factory.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MECH_WEAPON OK: " + name)
	else:
		_fails += 1
		printerr("MECH_WEAPON FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_ammo_table()
	_test_fire_style()
	_test_shield_table()
	await _test_enemy_node()
	print("MECH_FACTORY_WEAPON_PROFILE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("MECH_FACTORY_WEAPON_PROFILE_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_MECH_FACTORY_WEAPON_PROFILE_TESTS_PASSED")
		get_tree().quit(0)


func _test_ammo_table() -> void:
	var r := MechBlueprint.enemy_ammo_profile(1, false, false)
	_check(r["max_ammo"] == 25 and is_equal_approx(r["reload_time"], 3.0) and r["reserve_ammo"] == 75, "ranged grunt: 25 mag, 3.0s reload, 3 mags")
	r = MechBlueprint.enemy_ammo_profile(1, true, false)
	_check(r["reserve_ammo"] == 200, "ranged boss: 8 mags")
	r = MechBlueprint.enemy_ammo_profile(1, false, true)
	_check(r["reserve_ammo"] == 100, "ranged ace: 4 mags")
	r = MechBlueprint.enemy_ammo_profile(2, false, false)
	_check(r["max_ammo"] == 6 and is_equal_approx(r["reload_time"], 4.0) and r["reserve_ammo"] == 12, "heavy grunt: 6 mag, 4.0s reload, 2 mags")
	r = MechBlueprint.enemy_ammo_profile(5, true, false)
	_check(r["reserve_ammo"] == 150, "shield ranged boss: 6 mags")
	r = MechBlueprint.enemy_ammo_profile(0, false, false)
	_check(r["max_ammo"] == 0 and r["reserve_ammo"] == -1 and not r.has("reload_time"), "rusher is ammo-free and leaves reload untouched")


func _test_fire_style() -> void:
	var s := MechBlueprint.enemy_fire_style(0)
	_check(s["color"] == Color(1.0, 0.55, 0.2) and s["damage_type"] == "pierce", "rusher tracer is orange pierce")
	s = MechBlueprint.enemy_fire_style(2)
	_check(s["color"] == Color(0.9, 0.25, 0.25) and s["damage_type"] == "blunt", "heavy shells are red blunt")
	s = MechBlueprint.enemy_fire_style(3)
	_check(s["damage_type"] == "heat", "support missiles are heat")
	s = MechBlueprint.enemy_fire_style(1)
	_check(s["color"] == Color(1.0, 0.35, 0.2), "unlisted archetype uses the default tracer colour")


func _test_shield_table() -> void:
	var sh := MechBlueprint.enemy_shield_profile(4)
	_check(sh["max_hp"] == 180.0 and sh["type"] == "blunt", "shield melee: 180 HP blunt plate")
	sh = MechBlueprint.enemy_shield_profile(5)
	_check(sh["max_hp"] == 120.0 and sh["type"] == "pierce", "shield ranged: 120 HP pierce plate")
	sh = MechBlueprint.enemy_shield_profile(0)
	_check(sh["max_hp"] == 0.0 and sh["type"] == "", "non-shield archetypes have no plate")


func _test_enemy_node() -> void:
	var scene: PackedScene = load("res://scenes/mecha/enemy_dummy.tscn")
	var d: Node3D = scene.instantiate()
	d.set("archetype", 4)
	add_child(d)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(is_equal_approx(float(d.get("shield_max_hp")), 180.0) and d.get("shield_type") == "blunt", "a shield melee enemy gets its plate on _ready")
	_check(d.get("fire_core") != null, "the enemy's fire core is built from the blueprint style")
	d.queue_free()
	await get_tree().process_frame
