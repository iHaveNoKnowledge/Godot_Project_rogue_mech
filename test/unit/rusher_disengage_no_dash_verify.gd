extends Node
## RUSHER DISENGAGE NO-DASH VERIFY — after an attack, a Rusher steps back; it does not dash back.
##
## A back-dash after every attack moved the Rusher about 6 m each cycle (about every 3.8 s), so
## the player never got a window to punch. The disengage must not spend a dash.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("RUSHER_DISENGAGE OK: " + name)
	else:
		_fails += 1
		printerr("RUSHER_DISENGAGE FAIL: " + name)


func _ready() -> void:
	var e: CharacterBody3D = (load("res://scenes/mecha/enemy_dummy.tscn") as PackedScene).instantiate()
	e.archetype = 0
	add_child(e)
	var t := Node3D.new()
	add_child(t)
	t.global_position = Vector3(0, 0, -3.0)
	e.target = t
	await get_tree().process_frame
	await get_tree().process_frame

	var sa = e.state_machine.get_node_or_null("StateAttack")
	_check(sa != null, "StateAttack exists on the Rusher")
	sa.enter()
	var energy_before: float = float(e.energy)
	var cd_before: float = float(e.dash_cooldown_timer)

	sa._start_melee_disengage()
	_check(sa.melee_phase == sa.MeleePhase.DISENGAGE, "attack ends in the DISENGAGE phase")
	_check(not e.is_dashing, "disengaging does not start a dash burst")
	_check(is_equal_approx(float(e.energy), energy_before), "disengaging spends no dash energy (%.1f -> %.1f)" % [energy_before, float(e.energy)])
	_check(is_equal_approx(float(e.dash_cooldown_timer), cd_before), "disengaging does not start the dash cooldown")

	print("RUSHER_DISENGAGE_NO_DASH_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
