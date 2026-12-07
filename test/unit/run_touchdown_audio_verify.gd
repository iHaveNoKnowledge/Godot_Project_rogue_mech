extends Node
## RUN TOUCHDOWN AUDIO VERIFY — footstep audio on the run clip fires once per real ground
## contact (one per foot per loop), not on the six strafe-phase marks.
##
## Covers:
##  1. Over one steady loop the run clip yields exactly one touchdown per foot.
##  2. Each touchdown lands on its planted-foot frame (within 0.02 of the loop).
##  3. The strafe phase clock (poll_step_events) is unchanged: still six marks per loop.

const DT := 1.0 / 240.0
const PLANTED_L := 0.3038
const PLANTED_R := 0.7805
const TOL := 0.02

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("RUN_TOUCHDOWN OK: " + name)
	else:
		_fails += 1
		printerr("RUN_TOUCHDOWN FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

	var retarget := MechaClipRetarget.new()
	add_child(retarget)
	await get_tree().process_frame
	await get_tree().process_frame

	_check(retarget.has_clip(MechaRig.CLIP_RUN), "run clip present on retarget source")
	if not retarget.has_clip(MechaRig.CLIP_RUN):
		get_tree().quit(1)
		return

	var joints := _make_joints()
	retarget.play_clip(MechaRig.CLIP_RUN)
	var player = retarget.get("player")
	var length: float = player.current_animation_length
	var has_touchdown := retarget.has_method("poll_touchdown_events")

	# Two loops; only the second is measured so the first-loop start-up is ignored.
	var steps := int(ceil(length * 2.0 / DT))
	var td: Array = []     # [time, frac, is_right]
	var marks: Array = []  # [time, frac]
	var t := 0.0
	for i in range(steps):
		retarget.advance_and_apply(DT, joints, 3.0)
		t += DT
		var frac: float = player.current_animation_position / length
		var step_events: Array = retarget.poll_step_events()
		for _m in step_events:
			marks.append([t, frac])
		if has_touchdown:
			for side in retarget.call("poll_touchdown_events", step_events):
				td.append([t, frac, bool(side)])

	var td_loop: Array = td.filter(func(e): return e[0] > length and e[0] <= 2.0 * length)
	var marks_loop: Array = marks.filter(func(e): return e[0] > length and e[0] <= 2.0 * length)

	_check(has_touchdown, "retarget exposes poll_touchdown_events")
	_check(td_loop.size() == 2, "one loop has exactly two touchdowns, not six (got %d)" % td_loop.size())
	var left_n := 0
	var right_n := 0
	for e in td_loop:
		if e[2]:
			right_n += 1
		else:
			left_n += 1
	_check(left_n == 1 and right_n == 1, "one touchdown per foot (L=%d R=%d)" % [left_n, right_n])

	var placed := not td_loop.is_empty()
	for e in td_loop:
		var planted: float = PLANTED_R if e[2] else PLANTED_L
		var d: float = absf(float(e[1]) - planted)
		d = minf(d, 1.0 - d)
		if d > TOL:
			placed = false
	_check(placed, "touchdowns land on the planted-foot frames (tol %.2f)" % TOL)

	_check(marks_loop.size() == 6, "strafe phase clock still gives six marks per loop (got %d)" % marks_loop.size())

	print("RUN_TOUCHDOWN_AUDIO_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _make_joints() -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var j: Dictionary = {}
	for key in ["head", "body", "arm_left", "arm_right", "forearm_left", "forearm_right",
			"leg_left", "leg_right", "shin_left", "shin_right", "foot_left", "foot_right"]:
		var n := Node3D.new()
		n.name = key
		root.add_child(n)
		j[key] = n
	(j["body"] as Node3D).position.y = 3.0
	return j
