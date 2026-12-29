extends "res://tools/preview_two_hand_hold.gd"
## The toe joint (FootToes) and the run it carries: every frame's toes are a part of their own on one hinge; a foot whose
## armour bends rolls off its ball with the toes on the ground, one rise of the pelvis per step, and neither foot goes
## through the floor. A one-piece armour foot keeps its toes straight.

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("%s %s" % ["PASS" if ok else "FAIL", msg])


func _stills() -> void:  # the preview's stage and mech, driven by hand
	_test_bend()
	for id in ["standard", "roller", "heavy"]:
		var inst := (load("res://assets/models/frames/%s_legs.glb" % id) as PackedScene).instantiate()
		_check(inst.has_node("leg_toe_L") and inst.has_node("leg_toe_R"), "%s frame: the toes are parts of their own" % id)
		inst.free()
	for set_name in ["_001", "", "_002", "tankmech"]:
		_dress(set_name)
		await _step(20, 1.0 / 60.0)
		_check(FootToes.can_bend(anim.foot_left) and FootToes.can_bend(anim.foot_right), "set '%s' bends its toes" % set_name)
	await _step(60, 1.0 / 60.0)
	for foot: Node3D in [anim.foot_left, anim.foot_right]:
		_check(FootToes.joints(foot).size() == 2 and FootToes.can_bend(foot), "%s: armour and frame toes hang on the hinge" % foot.name)
		var ball := (foot.global_transform * FootToes.BALL).y
		_check(absf(_toe(foot)) < deg_to_rad(5.0) and absf(ball) < 0.05, "%s stands on its sole, not on its toe tips (toes %.0f degrees, ball %.2f)" % [foot.name, rad_to_deg(_toe(foot)), ball])
	await _test_run()
	# A foot whose armour is one piece (an imported set): no toe part on the hinge.
	for foot: Node3D in [anim.foot_left, anim.foot_right]:
		(foot.get_node("ArmorMesh/" + FootToes.HINGE_NODE) as Node).free()
	await _step(90, 1.0 / 60.0)
	var stiff := 0.0
	for i in 60:
		await _run_step(10.6)
		stiff = maxf(stiff, maxf(absf(_toe(anim.foot_left)), absf(_toe(anim.foot_right))))
	_check(stiff < 0.01, "a one-piece armour foot keeps the frame's toes straight")
	print("toe_joint_verify: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _test_bend() -> void:
	_check(is_zero_approx(FootToes.bend_for(0.0, 0.0)), "flat foot: straight toes")
	_check(is_equal_approx(FootToes.bend_for(deg_to_rad(-40.0), 0.0), deg_to_rad(40.0)), "heel 40 degrees up: the toes stay on the ground")
	_check(is_equal_approx(FootToes.bend_for(deg_to_rad(-89.0), 0.0), FootToes.BEND_MAX), "the hinge has an end stop")
	_check(is_equal_approx(FootToes.bend_for(deg_to_rad(-60.0), 2.0), FootToes.BEND_MAX) == false and FootToes.bend_for(0.0, 2.0) == FootToes.RELAXED, "in the air they hang")


func _toe(foot: Node3D) -> float:
	var joints := FootToes.joints(foot)
	return joints[0].rotation.x if not joints.is_empty() else 0.0


func _run_step(speed: float) -> void:
	mecha.velocity = Vector3(0, -1, -speed)
	await _step(1, 1.0 / 60.0)


func _lowest(foot: Node3D) -> float:
	var low := INF
	for mi: MeshInstance3D in foot.find_children("*", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree():
			for v in mi.mesh.get_faces():
				low = minf(low, (mi.global_transform * v).y)
	return low


func _test_run() -> void:
	for i in 160:  # both landings measured
		await _run_step(10.6)
	var body := mecha.get_node("Body") as Node3D
	var ys: Array[float] = []
	var landings := 0
	var deepest := INF
	var down := [false, false]
	var bent := 0.0
	var side_roll := 0.0
	var nearest := [INF, INF]
	for i in 226:  # three cycles, six steps
		await _run_step(10.6)
		ys.append(body.global_position.y)
		for k in 2:
			var foot := [anim.foot_left, anim.foot_right][k] as Node3D
			var ball := (foot.global_transform * FootToes.BALL).y
			nearest[k] = minf(nearest[k], ball)
			if ball < 0.45:
				if not down[k]:
					landings += 1
				down[k] = true
				bent = maxf(bent, _toe(foot))
				side_roll = maxf(side_roll, absf(foot.global_transform.basis.orthonormalized().x.y))
				deepest = minf(deepest, _lowest(foot))
			elif ball > 0.7:
				down[k] = false
	# Rises of at least 0.15 m from the last low: one for each landing.
	var rises := 0
	var low := ys[0]
	var high := ys[0]
	var rising := false
	for y in ys:
		if rising:
			high = maxf(high, y)
			if y < high - 0.15:
				rising = false
				low = y
		else:
			low = minf(low, y)
			if y > low + 0.15:
				rising = true
				rises += 1
				high = y
	_check(landings >= 5 and landings <= 7, "six steps in three cycles (%d)" % landings)
	_check(absi(rises - landings) <= 1, "the pelvis rises once a step (%d rises, %d steps)" % [rises, landings])
	_check(deepest > -0.12, "no foot goes through the floor (deepest %.3f)" % deepest)
	_check(nearest.max() < 0.12, "both feet reach the floor with the ball (%.2f, %.2f)" % nearest)
	_check(bent > deg_to_rad(18.0), "the toes bend as the foot rolls off them (%.0f degrees)" % rad_to_deg(bent))
	_check(side_roll < 0.05, "the sole is level from side to side (%.2f)" % side_roll)
