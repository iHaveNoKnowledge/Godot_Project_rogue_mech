extends Node
## Verifies the retargeted melee attack path:
##  - the attack GLB registers every Mech_Attack clip on MechaClipRetarget, and the run stays registered
##  - sample_clip_at() moves the pivots over the clip (the pose is not frozen)
##  - leaving the run and coming back resumes the run's saved position
##  - MechaActionAnimator has timing data (length, strike moments) and drives the pivots through the
##    retargeted source when a Mech_Attack swing is active

const MechaClipRetargetScript = preload("res://scripts/mecha/mecha_clip_retarget.gd")
const MechaActionAnimatorScript = preload("res://scripts/mecha/mecha_action_animator.gd")

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("ATTACK_CLIP_OK: " + test_name)
	else:
		_fails += 1
		printerr("ATTACK_CLIP_FAIL: " + test_name)


func _make_joints() -> Dictionary:
	var j: Dictionary = {}
	for key in ["arm_left", "arm_right", "forearm_left", "forearm_right", "leg_left", "leg_right",
			"shin_left", "shin_right", "foot_left", "foot_right", "body", "head"]:
		var n := Node3D.new()
		add_child(n)
		j[key] = n
	j["body_mesh"] = j["body"]
	j["head_mesh"] = j["head"]
	j["original_body_pos"] = Vector3(0.0, 3.8, 0.0)
	return j


func _ready() -> void:
	# No frame type ships a skinned model since ADR 0008; the display still supports one, so register it here.
	FrameVariantData.skinned_model_by_frame_type["Standard Frame"] = "res://scenes/mecha/animations/innerframe_attack_clips.glb"
	_check(ResourceLoader.exists(MechaClipRetargetScript.ATTACK_SOURCE), "attack GLB is present in the project")

	var rt = MechaClipRetargetScript.new()
	add_child(rt)
	for clip in MechaClipRetargetScript.ATTACK_CLIPS:
		_check(rt.has_clip(clip), "attack clip registered: " + clip)
	_check(rt.has_clip(MechaRig.CLIP_RUN), "run clip still registered after attack sources are added")

	var joints := _make_joints()
	var arm_pivot: Node3D = joints["arm_left"]

	# Pose changes over the clip (not frozen at the first frame).
	_check(rt.sample_clip_at("Mech_Attack1_L", 0.0, joints, 3.8), "sample at t=0 succeeds")
	var rot_start := arm_pivot.rotation
	var len: float = rt.player.current_animation_length
	_check(rt.sample_clip_at("Mech_Attack1_L", len * 0.45, joints, 3.8), "sample at mid-swing succeeds")
	var rot_mid := arm_pivot.rotation
	_check(rot_start.distance_to(rot_mid) > 0.05, "arm pivot moves during the swing (not a frozen pose)")
	_check(not rt.sample_clip_at("NoSuchAttack", 0.1, joints, 3.8), "unknown clip is rejected")

	# Run resumes at its saved position.
	rt.play_clip(MechaRig.CLIP_RUN)
	rt.player.seek(0.0, true)
	rt.advance_and_apply(0.2, joints, 3.8)
	var run_pos_before: float = rt.player.current_animation_position
	rt.sample_clip_at("Mech_Attack2_R", 0.1, joints, 3.8)
	_check(rt.active_clip == "Mech_Attack2_R", "attack becomes the active source")
	_check(rt._sources[MechaRig.CLIP_RUN].has("pos"), "leaving the run stores its position")
	rt.play_clip(MechaRig.CLIP_RUN)
	_check(absf(rt.player.current_animation_position - run_pos_before) < 0.05,
		"run resumes at its saved position")

	# Timing data and animator-driven pose.
	MechaActionAnimatorScript._ensure_library_cached()
	var anim_lib: Dictionary = MechaActionAnimatorScript._cached_anim_library
	_check(anim_lib.has("Mech_Attack1_L") and anim_lib.has("Mech_Attack3_R"),
		"animator library holds the attack clips")
	var track_map: Dictionary = MechaActionAnimatorScript._cached_track_maps.get("Mech_Attack1_L", {})
	_check(track_map.has("arm_left") or track_map.has("arm_right"), "attack track map finds arm joints")

	var anim := MechaActionAnimatorScript.new()
	anim.clip_source = rt
	# The retargeted path is on by default in combat; check that, then check the off state.
	_check(MechaActionAnimatorScript.use_retargeted_attack, "retargeted attack path is ON by default")
	MechaActionAnimatorScript.use_retargeted_attack = false
	_check(anim.play_action("Mech_Attack1_L", 1.0, 0.06, 0.14), "animator starts an attack with the path off")
	_check(not anim.clip_attack_active(), "switched off: a swing does not drive the retargeted source")
	MechaActionAnimatorScript.use_retargeted_attack = true
	_check(anim.play_action("Mech_Attack1_L", 1.0, 0.06, 0.14), "animator starts the attack clip")
	_check(anim.strike_times.size() >= 1, "attack has at least one strike moment")
	anim.blend_weight = 1.0
	anim.anim_time = anim_lib["Mech_Attack1_L"].length * 0.45
	_check(anim.clip_attack_active(), "active swing is owned by the retargeted attack clip")
	var j2 := _make_joints()
	anim.apply_to_joints(j2, 1.0, false)
	var pivot_out: Node3D = j2["arm_left"]
	_check(pivot_out.rotation.distance_to(Vector3.ZERO) > 0.05, "animator writes a non-rest arm pose through the source")

	# --- Skinned attack display (AttackRigDisplay) ---------------------------------
	const AttackRigDisplayScript = preload("res://scripts/mecha/attack_rig_display.gd")
	var disp = AttackRigDisplayScript.new()
	add_child(disp)
	_check(not disp.is_showing(), "display starts hidden")
	_check(disp.show_clip("Mech_Attack1_L", 0.2), "display plays an attack clip on the skinned model")
	_check(disp.is_showing(), "display is visible while a swing plays")
	_check(not disp.show_clip("NoSuchAttack", 0.2), "display rejects an unknown clip")
	disp.hide_rig()
	_check(not disp.is_showing(), "display hides when the swing ends")
	_check(absf(AttackRigDisplayScript.DISPLAY_SCALE - 0.75) < 0.001, "display uses the measured 0.75 fit")

	# --- Visibility regression: a swing that ends while the mech kneels must restore its sockets ---
	var room_scene := load("res://scenes/training/training_room.tscn") as PackedScene
	if room_scene != null:
		var room := room_scene.instantiate()
		add_child(room)
		var mecha: Node3D = room.player_mecha
		var mech_anim = mecha.get_node_or_null("MechaAnimation")
		var body := mecha.get_node_or_null("Body") as Node3D
		if mech_anim != null and body != null and mech_anim.attack_display != null:
			var ao = mech_anim.action_animator
			MechaActionAnimatorScript.use_retargeted_attack = true
			# These checks cover a pivot-drawn mech (frame types without a skinned model). The training
			# room's Standard frame is skinned (skinned_standard_frame_verify), so pin the pivot path here.
			mech_anim.skinned_frame_enabled = false
			ao.play_action("Mech_Attack1_L", 1.0, 0.06, 0.14)
			ao.anim_time = ao.anim_length * 0.45
			ao.blend_weight = 1.0
			mech_anim._sync_attack_visuals()
			# Per-section frames: a pivot-drawn mech keeps its own sections and swings them itself (the
			# skinned model never stands in for a frame type it does not draw).
			var swing_arm := mecha.get_node("ArmLeft") as Node3D
			var arm_rest := swing_arm.quaternion
			mech_anim._apply_action_pose(mech_anim._build_joints_dict(), true)
			_check(body.visible and not mech_anim.attack_display.is_showing(),
				"pivot-drawn mech: swing keeps the sockets and does not show the skinned rig")
			_check(swing_arm.quaternion.angle_to(arm_rest) > 0.05,
				"pivot-drawn mech: the swing poses the arm pivot")
			# The swing ends while the mech is kneeling: the kneel branch never reaches the pose path,
			# so only the per-frame sync can bring the sockets back.
			ao.is_active = false
			mech_anim.is_kneeling = true
			mech_anim._physics_process(0.016)
			_check(body.visible and not mech_anim.attack_display.is_showing(),
				"swing that ends while kneeling restores the sockets")
			mech_anim.is_kneeling = false

			# Skinned Standard frame: the display is the frame, before, during and after a swing.
			# Sockets stay visible (they carry the weapon mounts); only their frame/armor meshes hide.
			mech_anim.skinned_frame_enabled = true
			ao.play_action("Mech_Attack1_L", 1.0, 0.06, 0.14)
			ao.anim_time = ao.anim_length * 0.45
			ao.blend_weight = 1.0
			mech_anim._sync_attack_visuals()
			var body_frame := body.get_node_or_null("FrameMesh") as Node3D
			_check(mech_anim.attack_display.is_showing() and body.visible
				and (body_frame == null or not body_frame.visible),
				"skinned frame: swing shows the model, keeps sockets, hides the pivot frame mesh")
			ao.is_active = false
			mech_anim.is_kneeling = true
			mech_anim._physics_process(0.016)
			_check(mech_anim.attack_display.is_showing() and body.visible,
				"skinned frame: after the swing (kneeling) the model stays as the frame")
			mech_anim.is_kneeling = false
		room.queue_free()

	print("ATTACK_CLIP SUMMARY: %d checks, %d failed" % [_checks, _fails])
	print("ATTACK_CLIP PASS" if _fails == 0 else "ATTACK_CLIP FAIL")
	get_tree().quit(0 if _fails == 0 else 1)
