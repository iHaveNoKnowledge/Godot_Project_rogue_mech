extends Node
## SWORD LEFT HAND MIRROR VERIFY — a left-hand sword swing must use a left-arm motion.
##  1. The attack GLB carries Mech_AttackSwordL / Mech_AttackSwordComboL with the originals' lengths.
##  2. play_af_melee("left") plays an *L clip at the same strike windows as the right hand.
##  3. play_af_melee("right") is unchanged.
##  4. Numeric: the swinging arm of the L clip is the other arm, and its shoulder->hand direction is
##     the x-reflection of the original's (within 0.05 rad) over the whole swing, including the peak.

const MechaClipRetargetScript := preload("res://scripts/mecha/mecha_clip_retarget.gd")
const AttackRigDisplayScript := preload("res://scripts/mecha/attack_rig_display.gd")
const TOL := 0.05

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SWORD_MIRROR OK: " + name)
	else:
		_fails += 1
		printerr("SWORD_MIRROR FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var rt = MechaClipRetargetScript.new()
	add_child(rt)
	_check(rt.has_clip("Mech_AttackSwordL"), "retarget source registers Mech_AttackSwordL")
	_check(rt.has_clip("Mech_AttackSwordComboL"), "retarget source registers Mech_AttackSwordComboL")

	# Routing + windows.
	var right := MechaActionAnimator.new()
	right.clip_source = rt
	add_child(right)
	var left := MechaActionAnimator.new()
	left.clip_source = rt
	add_child(left)
	for step in [1, 2, 3]:
		_check(right.play_af_melee("right", step), "right step %d starts" % step)
		var want_r := "Mech_AttackSword" if step == 1 else "Mech_AttackSwordCombo"
		_check(right.current_anim_name == want_r, "right step %d plays %s (got %s)" % [step, want_r, right.current_anim_name])
		_check(left.play_af_melee("left", step), "left step %d starts" % step)
		_check(left.current_anim_name == want_r + "L", "left step %d plays %sL (got %s)" % [step, want_r, left.current_anim_name])
		_check(left.current_anim_name.ends_with("L"), "left clip name ends in L")
		_check(left.strike_times == right.strike_times, "left step %d strike window identical %s vs %s" % [step, str(left.strike_times), str(right.strike_times)])
		_check(is_equal_approx(left.anim_time, right.anim_time) and is_equal_approx(left.anim_length, right.anim_length), "left step %d clip window identical" % step)

	# Numeric mirror check on the skinned skeleton.
	var display = AttackRigDisplayScript.new()
	add_child(display)
	for pair in [["Mech_AttackSword", "Mech_AttackSwordL", 1.53], ["Mech_AttackSwordCombo", "Mech_AttackSwordComboL", 3.0]]:
		var src: String = pair[0]
		var dst: String = pair[1]
		var length: float = pair[2]
		var ok := display.show_clip(src, 0.0) and display.show_clip(dst, 0.0)
		_check(ok, "display can show %s and %s" % [src, dst])
		if not ok:
			continue
		var sk: Skeleton3D = display.get_skeleton()
		var player: AnimationPlayer = sk.get_parent().get_node_or_null("AnimationPlayer")
		if player == null:
			player = MechaActionAnimator._find_player_recursive(sk.get_owner() if sk.get_owner() != null else sk.get_parent())
		_check(absf(player.get_animation(dst).length - player.get_animation(src).length) < 0.001, "%s keeps %s length" % [dst, src])
		var arm_r := _arm_dir_series(display, sk, src, "R", length)
		var arm_l_orig := _arm_dir_series(display, sk, src, "L", length)
		var mir_l := _arm_dir_series(display, sk, dst, "L", length)
		var mir_r := _arm_dir_series(display, sk, dst, "R", length)
		var peak_r := _peak_index(arm_r)
		var peak_l := _peak_index(mir_l)
		_check(peak_r == peak_l, "%s peak at the same time as %s (%d vs %d)" % [dst, src, peak_r, peak_l])
		var worst_swing := 0.0
		var worst_off := 0.0
		for i in range(arm_r.size()):
			var refl: Vector3 = Vector3(-arm_r[i].x, arm_r[i].y, arm_r[i].z)
			worst_swing = maxf(worst_swing, refl.angle_to(mir_l[i]))
			var refl2: Vector3 = Vector3(-arm_l_orig[i].x, arm_l_orig[i].y, arm_l_orig[i].z)
			worst_off = maxf(worst_off, refl2.angle_to(mir_r[i]))
		_check(worst_swing < TOL, "%s left arm = mirror of %s right arm (worst %.4f rad)" % [dst, src, worst_swing])
		_check(worst_off < TOL, "%s right arm = mirror of %s left arm (worst %.4f rad)" % [dst, src, worst_off])
		# The original swing arm really moves, and the mirrored clip's left arm moves as much.
		_check(_travel(arm_r) > 0.5, "%s right arm swings (travel %.2f rad)" % [src, _travel(arm_r)])
		_check(absf(_travel(mir_l) - _travel(arm_r)) < TOL, "%s left arm travel matches" % dst)
	display.hide_rig()

	print("SWORD_MIRROR SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


## Shoulder -> hand direction of one arm, in skeleton space, sampled across the clip.
func _arm_dir_series(display, sk: Skeleton3D, clip: String, side: String, length: float) -> Array:
	var out: Array = []
	var up := sk.find_bone("Bone_UpperArm_" + side)
	var hand := sk.find_bone("Bone_Hand_" + side)
	var steps := 30
	for i in range(steps + 1):
		display.show_clip(clip, length * float(i) / float(steps))
		sk.force_update_all_bone_transforms()
		var a: Vector3 = sk.get_bone_global_pose(up).origin
		var b: Vector3 = sk.get_bone_global_pose(hand).origin
		out.append((b - a).normalized())
	return out


func _travel(series: Array) -> float:
	var best := 0.0
	for v in series:
		best = maxf(best, (series[0] as Vector3).angle_to(v))
	return best


func _peak_index(series: Array) -> int:
	var best := -1.0
	var idx := 0
	for i in range(series.size()):
		var a: float = (series[0] as Vector3).angle_to(series[i])
		if a > best:
			best = a
			idx = i
	return idx
