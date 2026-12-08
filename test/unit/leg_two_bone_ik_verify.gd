extends Node
## LEG TWO-BONE IK VERIFY — the two-bone leg solver puts the ankle where it is asked to be, keeps a
## planted foot planted when the hip rises, and clamps out-of-reach targets.
##  1. Reachable targets: the forward kinematics of the solved angles lands on the target (within 1 mm).
##  2. The rest leg (foot straight below the hip at full length) solves to a straight leg (within 0.03 rad).
##  3. A hip rise of 0.2 m bends the knee (the shin turns back) and keeps the ankle where it was (1 mm).
##  4. An unreachable target clamps to a straight leg along the hip-to-target line.

var _fails := 0
var _checks := 0
const L1 := 1.34
const L2 := 1.291


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("LEG_IK OK: " + name)
	else:
		_fails += 1
		printerr("LEG_IK FAIL: " + name)


func _ready() -> void:
	var worst := 0.0
	for t in [Vector2(0.0, 2.2), Vector2(0.4, 2.2), Vector2(-0.5, 2.0), Vector2(0.9, 1.8), Vector2(0.2, 2.5)]:
		var a := LegTwoBoneIK.solve(t.x, t.y, L1, L2)
		var f := LegTwoBoneIK.ankle(a.x, a.y, L1, L2)
		worst = maxf(worst, f.distance_to(t))
	_check(worst < 0.001, "reachable targets land on the target (worst %.5f m)" % worst)

	var rest := LegTwoBoneIK.solve(0.0, L1 + L2, L1, L2)
	# The clamp keeps the knee just short of straight, so a straight leg may be off by ~0.01 rad.
	_check(absf(rest.x) < 0.03 and absf(rest.y) < 0.03, "the rest leg solves to a straight leg (%.4f, %.4f)" % [rest.x, rest.y])

	var foot_u := 0.0
	var foot_v := L1 + L2 - 0.1
	var risen := LegTwoBoneIK.planted_for_hip_rise(foot_u, foot_v, 0.2, L1, L2)
	var ankle_at := LegTwoBoneIK.ankle(risen.x, risen.y, L1, L2)
	# The ankle must stay at the foot's place relative to the ground: the hip rose 0.2, so from the hip the
	# foot is 0.2 further down than the rest offset (foot_v), which the solver was asked to reach.
	_check(ankle_at.distance_to(Vector2(foot_u, foot_v - 0.2)) < 0.001, "a risen hip keeps the ankle on its target (error %.5f m)" % ankle_at.distance_to(Vector2(foot_u, foot_v - 0.2)))
	_check(risen.y < -0.05, "a risen hip bends the knee (shin relative %.3f rad)" % risen.y)

	var far := LegTwoBoneIK.solve(0.0, 10.0, L1, L2)
	var far_f := LegTwoBoneIK.ankle(far.x, far.y, L1, L2)
	_check(absf(far_f.length() - (L1 + L2)) < 0.001 and absf(far.y) < 0.03, "an unreachable target clamps to a straight leg (reach %.4f)" % far_f.length())

	print("LEG_IK SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
