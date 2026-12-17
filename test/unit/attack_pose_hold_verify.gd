extends Node
## ATTACK POSE HOLD VERIFY — after a melee swing the strike pose stays up until released.
##
## The swing used to fade back to rest the moment its clip ended, while the enemy was still
## standing through its recovery window. The animator must hold the final pose until
## release_hold() starts the fade.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("ATTACK_POSE_HOLD OK: " + name)
	else:
		_fails += 1
		printerr("ATTACK_POSE_HOLD FAIL: " + name)


func _ready() -> void:
	var a := MechaActionAnimator.new()
	add_child(a)
	var started := a.play_enemy_melee("right", 0.5)
	_check(started, "enemy melee clip is available")

	# Hold through the clip end for 3 s of simulated time.
	a.set_hold_pose(true)
	var t := 0.0
	while t < 3.0:
		a.update(1.0 / 60.0)
		t += 1.0 / 60.0
	_check(a.is_melee_active(), "pose is still active 3 s after the clip would have ended")
	_check(a.blend_weight >= 0.99, "held pose keeps full blend (%.2f)" % a.blend_weight)
	_check(not a.poll_attack_complete(), "held swing does not report completion")

	# Release: the pose fades out and the swing completes.
	a.release_hold()
	t = 0.0
	while t < 0.5:
		a.update(1.0 / 60.0)
		t += 1.0 / 60.0
	_check(not a.is_melee_active(), "released pose returns to rest within 0.5 s")
	_check(a.poll_attack_complete(), "released swing reports completion once")

	# Without a hold the swing still finishes on its own.
	var b := MechaActionAnimator.new()
	add_child(b)
	b.play_enemy_melee("right", 0.5)
	t = 0.0
	while t < 3.0 and b.is_melee_active():
		b.update(1.0 / 60.0)
		t += 1.0 / 60.0
	_check(not b.is_melee_active(), "a swing without hold finishes on its own")

	# Integration: a Rusher's swing holds through its recovery and releases at disengage.
	var e: CharacterBody3D = (load("res://scenes/mecha/enemy_dummy.tscn") as PackedScene).instantiate()
	e.archetype = 0
	add_child(e)
	var tgt := Node3D.new()
	add_child(tgt)
	tgt.global_position = Vector3(0, 0, -3.0)
	e.target = tgt
	await get_tree().process_frame
	await get_tree().process_frame
	var ea = e.get_node_or_null("MechaAnimation")
	var act: MechaActionAnimator = ea.action_animator if ea != null else null
	_check(act != null, "enemy has an action animator")
	if act != null:
		var sa = e.state_machine.get_node_or_null("StateAttack")
		sa.enter()
		sa._trigger_enemy_melee_animation()
		t = 0.0
		while t < 2.0:
			act.update(1.0 / 60.0)
			t += 1.0 / 60.0
		_check(act.is_melee_active(), "enemy strike pose still up 2 s into the swing (recovery)")
		sa._start_melee_disengage()
		t = 0.0
		while t < 0.5:
			act.update(1.0 / 60.0)
			t += 1.0 / 60.0
		_check(not act.is_melee_active(), "enemy strike pose returns to rest once it disengages")
	print("ATTACK_POSE_HOLD_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
