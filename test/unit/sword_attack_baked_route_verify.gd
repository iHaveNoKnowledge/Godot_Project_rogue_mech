extends Node
## SWORD ATTACK BAKED ROUTE VERIFY — the player's one-handed sword plays the ActionForge takes
## baked onto the innerframe skeleton, shown bone-for-bone on the skinned AttackRigDisplay,
## instead of the AF_* pivot approximation (which spun the torso and kicked a leg sideways).
##  1. Every name in MechaClipRetarget.ATTACK_CLIPS exists in the attack GLB (guards a rename
##     such as Mech_Attack1.L vs Mech_Attack1_L, which the game would silently miss).
##  2. The baked sword clips keep the source timing (1.53 s single slash, 3.0 s combo).
##  3. With a retargeted source, play_af_melee step 1 plays Mech_AttackSword, steps 2-3 play
##     Mech_AttackSwordCombo at the same windows as before (1.0 s and 2.0 s).
##  4. The swing counts as a clip attack, so MechaAnimation shows the skinned display.
##  5. The skinned display can show both clips.
##  6. The enemy sword strike uses the baked clip too, with its wind-up pacing.
##  7. Without a retargeted source the AF_* fallback still plays.

const MechaClipRetargetScript := preload("res://scripts/mecha/mecha_clip_retarget.gd")
const AttackRigDisplayScript := preload("res://scripts/mecha/attack_rig_display.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SWORD_ROUTE OK: " + name)
	else:
		_fails += 1
		printerr("SWORD_ROUTE FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame

	# 1. Clip names the game looks up are all in the GLB.
	var packed: PackedScene = load(MechaClipRetargetScript.ATTACK_SOURCE)
	var inst: Node = packed.instantiate()
	var ap: AnimationPlayer = MechaActionAnimator._find_player_recursive(inst)
	_check(ap != null, "attack GLB has an AnimationPlayer")
	if ap != null:
		for clip in MechaClipRetargetScript.ATTACK_CLIPS:
			_check(ap.has_animation(clip), "attack GLB carries " + clip)
		# 2. Source timing kept.
		if ap.has_animation(MechaActionAnimator.SWORD_CLIP):
			var l1: float = ap.get_animation(MechaActionAnimator.SWORD_CLIP).length
			_check(absf(l1 - 1.53) < 0.05, "single slash keeps 1.53 s (got %.2f)" % l1)
		if ap.has_animation(MechaActionAnimator.SWORD_COMBO_CLIP):
			var l2: float = ap.get_animation(MechaActionAnimator.SWORD_COMBO_CLIP).length
			_check(absf(l2 - 3.0) < 0.05, "combo keeps 3.0 s (got %.2f)" % l2)
	inst.free()

	var rt = MechaClipRetargetScript.new()
	add_child(rt)
	_check(rt.has_clip(MechaActionAnimator.SWORD_CLIP), "retarget source registers the single slash")
	_check(rt.has_clip(MechaActionAnimator.SWORD_COMBO_CLIP), "retarget source registers the combo")

	# 3. Player combo routing.
	var animator := MechaActionAnimator.new()
	animator.clip_source = rt
	add_child(animator)
	_check(animator.play_af_melee("right", 1), "step 1 starts")
	_check(animator.current_anim_name == MechaActionAnimator.SWORD_CLIP, "step 1 plays the baked single slash (got %s)" % animator.current_anim_name)
	# 4. Clip attack -> skinned display.
	_check(animator.clip_attack_active(), "step 1 is a clip attack (skinned display shows it)")
	_check(animator.play_af_melee("right", 2), "step 2 starts")
	_check(animator.current_anim_name == MechaActionAnimator.SWORD_COMBO_CLIP, "step 2 plays the baked combo")
	_check(absf(animator.anim_time - 1.0) < 0.001 and absf(animator.anim_length - 2.0) < 0.001, "step 2 window is 1.0-2.0 s")
	_check(animator.play_af_melee("right", 3), "step 3 starts")
	_check(animator.current_anim_name == MechaActionAnimator.SWORD_COMBO_CLIP and absf(animator.anim_time - 2.0) < 0.001,
		"step 3 plays the combo from 2.0 s")
	_check(animator.clip_attack_active(), "step 3 is a clip attack")

	# 5. Skinned display shows both clips.
	var display = AttackRigDisplayScript.new()
	add_child(display)
	_check(display.show_clip(MechaActionAnimator.SWORD_CLIP, 0.5), "display shows the single slash")
	_check(display.show_clip(MechaActionAnimator.SWORD_COMBO_CLIP, 1.5), "display shows the combo")
	display.hide_rig()

	# 6. Enemy strike.
	var enemy := MechaActionAnimator.new()
	enemy.clip_source = rt
	add_child(enemy)
	_check(enemy.play_enemy_af_melee("right", 0.6), "enemy sword strike starts")
	_check(enemy.current_anim_name == MechaActionAnimator.SWORD_CLIP, "enemy strike plays the baked slash")
	_check(enemy.is_custom_pacing and absf(enemy.windup_fraction - 0.40) < 0.001, "enemy keeps wind-up pacing")

	# 7. Fallback without a retargeted source.
	var bare := MechaActionAnimator.new()
	add_child(bare)
	_check(bare.play_af_melee("right", 1), "fallback step 1 starts")
	_check(bare.current_anim_name == MechaActionAnimator.AF_SWORD_ATTACK, "no retarget source falls back to AF_SwordAttack")

	print("SWORD_ROUTE SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
