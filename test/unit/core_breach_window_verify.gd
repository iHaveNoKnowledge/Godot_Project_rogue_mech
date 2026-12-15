extends Node
## Verifies that each generator carries its own breach delay and refill method, that the
## player's breach window comes from the generator in use, and that other mechs keep the
## default window.

const PlayerHealthScript = preload("res://scripts/mecha/mecha_health.gd")
const EnemyHealthScript = preload("res://scripts/mecha/enemy_health.gd")

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("BREACH_WINDOW_OK: " + test_name)
	else:
		_fails += 1
		printerr("BREACH_WINDOW_FAIL: " + test_name)


func _ready() -> void:
	var saved_core := str(GlobalData.weapons.power_core_id)

	# Every registered generator has a positive breach delay and a known refill method.
	var known_refills := [
		PowerCoreSystem.REFILL_HANGAR_CHARGE,
		PowerCoreSystem.REFILL_RESERVE_TANK,
		PowerCoreSystem.REFILL_SWAP_CELL,
		PowerCoreSystem.REFILL_AUTO_REGEN,
	]
	for core_id in PowerCoreSystem.GENERATOR_REGISTRY.keys():
		var gen: Dictionary = PowerCoreSystem.GENERATOR_REGISTRY[core_id]
		_check(float(gen.get("breach_delay", 0.0)) > 0.0, "%s has a positive breach delay" % core_id)
		_check(str(gen.get("refill_method", "")) in known_refills, "%s has a known refill method" % core_id)

	# The lookup returns the value for the chosen generator, and the default for an unknown one.
	PowerCoreSystem.set_core("hybrid")
	_check(is_equal_approx(PowerCoreSystem.breach_delay(), 1.6), "breach_delay() follows the current generator (hybrid 1.6)")
	_check(is_equal_approx(PowerCoreSystem.breach_delay("combustion"), 2.0), "breach_delay(id) reads a named generator (combustion 2.0)")
	_check(is_equal_approx(PowerCoreSystem.breach_delay("no_such_core"), PowerCoreSystem.DEFAULT_BREACH_DELAY), "unknown generator falls back to the default window")

	# The player's mech uses its generator's window. An enemy mech keeps the default.
	PowerCoreSystem.set_core("combustion")
	var player_mecha := Node3D.new()
	add_child(player_mecha)
	var player_health = PlayerHealthScript.new()
	player_mecha.add_child(player_health)
	player_health._init_parts()
	player_health._start_core_breach_sequence()
	_check(is_equal_approx(player_health._breach_window, 2.0), "player's breach window is the combustion generator's (2.0s)")

	var enemy_mecha := Node3D.new()
	add_child(enemy_mecha)
	var enemy_health = EnemyHealthScript.new()
	enemy_mecha.add_child(enemy_health)
	enemy_health._init_parts()
	enemy_health._start_core_breach_sequence()
	_check(is_equal_approx(enemy_health._breach_window, 1.8), "enemy breach window keeps the default (1.8s)")

	GlobalData.weapons.power_core_id = saved_core
	print("CORE_BREACH_WINDOW_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
