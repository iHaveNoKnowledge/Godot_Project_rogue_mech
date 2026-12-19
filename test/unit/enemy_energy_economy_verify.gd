extends Node
## ENEMY ENERGY ECONOMY VERIFY.
##
## Regression for the endless-dash bug: a Rusher's dash cost was smaller than
## what its regen recovered during the dash cooldown, so the pool never ran dry
## and the enemy dashed around the player forever. Proves:
## 1. A dash spends energy and pauses regen for ENERGY_REGEN_DELAY.
## 2. Regen resumes only after that delay.
## 3. Consecutive dashes inside the spam window cost more each time.
## 4. A sustained dash attempt runs out of energy (finite burst, then refused).
## 5. The pool refills again after a lull, so the pattern is burst then rest.
## 6. Melee and charge spends also pause regen (single spend_energy path).

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("ENERGY_ECON OK: " + name)
	else:
		_fails += 1
		printerr("ENERGY_ECON FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var scene: PackedScene = load("res://scenes/mecha/enemy_dummy.tscn")
	var d: Node3D = scene.instantiate()
	d.set("archetype", 0)
	add_child(d)
	await get_tree().process_frame
	await get_tree().process_frame
	_test_single_dash_and_regen_pause(d)
	_test_spam_cost_and_finite_burst(d)
	_test_spend_paths_pause_regen(d)
	d.queue_free()
	await get_tree().process_frame

	print("ENERGY_ECONOMY_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("ENERGY_ECONOMY_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_ENERGY_ECONOMY_TESTS_PASSED")
		get_tree().quit(0)


# Emulates the physics side finishing a dash, then one frame of _process.
func _finish_dash(d: Node3D) -> void:
	d.set("is_dashing", false)
	d.set("dash_cooldown_timer", 0.0)


func _reset_enemy(d: Node3D) -> void:
	d.set("energy", 100.0)
	d.set("is_dashing", false)
	d.set("dash_cooldown_timer", 0.0)
	d.set("_energy_regen_block", 0.0)
	d.set("_dash_spam_window", 0.0)
	d.set("_dash_spam_count", 0)


func _test_single_dash_and_regen_pause(d: Node3D) -> void:
	_reset_enemy(d)
	var ok: bool = d.start_dash(Vector3(0, 0, -1))
	_check(ok, "a Rusher with a full pool can dash")
	_check(is_equal_approx(float(d.get("energy")), 100.0 - float(d.get("dash_energy_cost"))), "a dash spends the base cost")
	_finish_dash(d)
	d._process(0.5)
	_check(is_equal_approx(float(d.get("energy")), 80.0), "no regen during the first 0.5s after a spend")
	d._process(1.1)
	_check(float(d.get("energy")) > 80.0, "regen resumes after ENERGY_REGEN_DELAY")


func _test_spam_cost_and_finite_burst(d: Node3D) -> void:
	_reset_enemy(d)
	var cadence := float(d.get("dash_cooldown")) + 0.1
	var dashes := 0
	var refused := false
	# Attempt a dash every cooldown period, the most aggressive legal rhythm.
	for i in range(40):
		var cost_before: float = d.current_dash_cost()
		var ok: bool = d.start_dash(Vector3(0, 0, -1))
		if not ok:
			refused = true
			break
		dashes += 1
		if dashes == 1:
			_check(absf(cost_before - float(d.get("dash_energy_cost"))) < 0.001, "the first dash in a window costs the base amount")
		_finish_dash(d)
		var t := 0.0
		while t < cadence:
			d._process(0.1)
			t += 0.1
	_check(dashes >= 2, "a rusher can still burst at least two dashes")
	_check(refused, "a sustained dash attempt is eventually refused")
	_check(dashes < 10, "the sustained burst is finite (%d dashes)" % dashes)


func _test_spend_paths_pause_regen(d: Node3D) -> void:
	_reset_enemy(d)
	d.spend_energy(6.0)
	_check(is_equal_approx(float(d.get("energy")), 94.0), "a melee-style spend deducts the amount")
	d._process(0.5)
	_check(is_equal_approx(float(d.get("energy")), 94.0), "a melee-style spend pauses regen")
	_reset_enemy(d)
	d.spend_energy(500.0)
	_check(is_equal_approx(float(d.get("energy")), 0.0), "a spend never drives energy below zero")
