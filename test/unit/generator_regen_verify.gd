extends Node
## Verifies that the generator decides whether the mech regenerates in the field.
## Only the AUTO_REGEN generator (ancient) regenerates while fighting. The others refill
## at the hangar, so in the field their energy stays where it is.

const MechEnergyScript = preload("res://scripts/mecha/mecha_energy_system.gd")

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("GENERATOR_REGEN_OK: " + test_name)
	else:
		_fails += 1
		printerr("GENERATOR_REGEN_FAIL: " + test_name)


func _energy_after_one_second(core_id: String, start: float) -> float:
	GlobalData.weapons.power_core_id = core_id
	var mecha := Node3D.new()
	add_child(mecha)
	var energy_sys = MechEnergyScript.new()
	mecha.add_child(energy_sys)
	energy_sys.max_energy = 200.0
	energy_sys.energy = start
	energy_sys.process_energy(1.0)
	var out: float = energy_sys.energy
	mecha.queue_free()
	return out


func _ready() -> void:
	var saved_core := str(GlobalData.weapons.power_core_id)

	_check(is_equal_approx(PowerCoreSystem.in_battle_regen_rate("combustion"), 0.0), "combustion does not regenerate in the field")
	_check(is_equal_approx(PowerCoreSystem.in_battle_regen_rate("hybrid"), 0.0), "hybrid does not regenerate in the field")
	_check(PowerCoreSystem.in_battle_regen_rate("ancient") > 0.0, "ancient (AUTO_REGEN) regenerates in the field")
	_check(is_equal_approx(PowerCoreSystem.in_battle_regen_rate("no_such_core"), 0.0), "unknown generator does not regenerate")

	var combustion_after := _energy_after_one_second("combustion", 100.0)
	_check(is_equal_approx(combustion_after, 100.0), "combustion energy is unchanged after one second of fighting (%.2f)" % combustion_after)

	var ancient_rate := PowerCoreSystem.in_battle_regen_rate("ancient")
	var ancient_after := _energy_after_one_second("ancient", 100.0)
	_check(is_equal_approx(ancient_after, 100.0 + ancient_rate), "ancient regenerates by its rate after one second (%.2f)" % ancient_after)

	GlobalData.weapons.power_core_id = saved_core
	print("GENERATOR_REGEN_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
