extends Node
## CHASE DIRECT CLOSE VERIFY — close to the player a melee enemy runs straight at them.
##
## Flank waypoints put a squad enemy on a ring around the player while it approaches, which
## reads as circling. Inside DIRECT_CHASE_RANGE the chase goal is the player's own position.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("CHASE_DIRECT OK: " + name)
	else:
		_fails += 1
		printerr("CHASE_DIRECT FAIL: " + name)


func _ready() -> void:
	var coord := EnemySquadCoordinator.new()
	add_child(coord)
	coord.setup_squad("test_squad", "Test")

	var e: CharacterBody3D = (load("res://scenes/mecha/enemy_dummy.tscn") as PackedScene).instantiate()
	e.archetype = 0
	add_child(e)
	e.global_position = Vector3(0, 0, 0)
	var t := Node3D.new()
	add_child(t)
	e.target = t
	e.squad_coordinator = coord
	coord.register_member(e, {"tactical_role": "vanguard"})
	await get_tree().process_frame
	await get_tree().process_frame

	var chase = e.state_machine.get_node_or_null("StateChase")
	_check(chase != null, "StateChase exists on the Rusher")

	t.global_position = Vector3(0, 0, -6.0)
	var near_goal: Vector3 = chase.goal_point()
	_check(near_goal.distance_to(t.global_position) < 0.01, "at 6 m the chase runs straight at the player (goal off by %.2f m)" % near_goal.distance_to(t.global_position))

	t.global_position = Vector3(0, 0, -20.0)
	var far_goal: Vector3 = chase.goal_point()
	_check(far_goal.distance_to(t.global_position) > 1.0, "at 20 m the chase still uses a flank point (off by %.2f m)" % far_goal.distance_to(t.global_position))

	print("CHASE_DIRECT_CLOSE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
