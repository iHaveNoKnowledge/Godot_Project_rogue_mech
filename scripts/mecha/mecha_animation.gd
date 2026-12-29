extends Node

@export var bob_amount: float = 0.22
@export var bob_speed: float = 14.0
@export var recoil_amount: float = 0.3
@export var recoil_recovery: float = 10.0

var mecha: CharacterBody3D = null
var head_mesh: Node3D = null
var body_mesh: Node3D = null
var arm_left: Node3D = null
var arm_right: Node3D = null
var forearm_left: Node3D = null
var forearm_right: Node3D = null
var leg_left: Node3D = null
var leg_right: Node3D = null
var shin_left: Node3D = null
var shin_right: Node3D = null
var foot_left: Node3D = null
var foot_right: Node3D = null
var foot_ik: MechaFootIK = null

var _walk: MechaWalkingSystem = null
var action_animator: MechaActionAnimator = null
var clip_retarget: MechaClipRetarget = null
const AttackRigDisplayScript = preload("res://scripts/mecha/attack_rig_display.gd")
var attack_display = null # AttackRigDisplay (preloaded above); untyped so its methods resolve at runtime
var debug_branch: String = ""
var air_timer: float = 0.0
var current_recoil: float = 0.0
var landing_impact: float = 0.0
# True while the mech is empty (pilot out): it kneels and waits instead of
# idling upright. Driven by EventBus.mecha_occupancy_changed (and seeded for
# backup machines that spawn already pilotless).
var is_kneeling: bool = false

# True while the mech is in its death (core-breach) window: the machine has
# gone down and is flashing a warning before it detonates. The limp collapse
# pose takes over every other posture (set by the health system on destroy).
var is_core_breach: bool = false

# Stance mode: "combat_crouch" (Kenbu athletic stance), "upright_formal", "wide_squat"
@export var stance_mode: String = "combat_crouch"

var _original_head_pos: Vector3
var _original_body_pos: Vector3
var _original_arm_left_pos: Vector3
var _original_arm_right_pos: Vector3
var _original_leg_left_pos: Vector3
var _original_leg_right_pos: Vector3

# Lower-body facing (see MechaLegsFacing). _applied_leg_yaw is the offset last
# added to each hip; _written_leg_yaw is the exact value last written per hip.
var legs_facing := MechaLegsFacing.new()
var _applied_leg_yaw: float = 0.0
var _written_leg_yaw: Array = [0.0, 0.0]
func _ready() -> void:
	mecha = get_parent()
	if mecha and mecha.is_in_group("player") and "selected_stance_mode" in GlobalData:
		stance_mode = GlobalData.selected_stance_mode
	_walk = MechaWalkingSystem.new()
	_walk.name = "WalkingSystem"
	add_child(_walk)
	action_animator = MechaActionAnimator.new()
	action_animator.name = "ActionAnimator"
	add_child(action_animator)
	attack_display = AttackRigDisplayScript.new()
	attack_display.name = "AttackRig"
	# Parent the display to the mech root, not to this Node: a Node3D under a plain Node does not
	# inherit the transform, so it would be drawn at the world origin. Deferred because the mech is
	# still building its children during _ready.
	if mecha != null:
		mecha.call_deferred("add_child", attack_display)
	else:
		add_child(attack_display)
	clip_retarget = MechaClipRetarget.new()
	clip_retarget.name = "ClipRetarget"
	add_child(clip_retarget)
	action_animator.clip_source = clip_retarget
	_refresh_node_refs()
	EventBus.mecha_occupancy_changed.connect(_on_occupancy_changed)
# Resolves the mech's part-slot nodes. Called on _ready AND lazily whenever a
# reference is still null, so machines whose bodies are assembled AFTER this
# node's _ready (allies built from a berth loadout, late-spawned bodies) pick
# the joints up the first time they animate instead of staying frozen.
func _refresh_node_refs() -> void:
	head_mesh = get_node_or_null("../Head") if head_mesh == null else head_mesh
	body_mesh = get_node_or_null("../Body") if body_mesh == null else body_mesh
	arm_left = get_node_or_null("../ArmLeft") if arm_left == null else arm_left
	arm_right = get_node_or_null("../ArmRight") if arm_right == null else arm_right
	forearm_left = get_node_or_null("../ArmLeft/ForearmLeft") if forearm_left == null else forearm_left
	forearm_right = get_node_or_null("../ArmRight/ForearmRight") if forearm_right == null else forearm_right
	leg_left = get_node_or_null("../LegLeft") if leg_left == null else leg_left
	leg_right = get_node_or_null("../LegRight") if leg_right == null else leg_right
	shin_left = get_node_or_null("../LegLeft/ShinLeft") if shin_left == null else shin_left
	shin_right = get_node_or_null("../LegRight/ShinRight") if shin_right == null else shin_right
	foot_left = get_node_or_null("../LegLeft/ShinLeft/FootLeft") if foot_left == null else foot_left
	foot_right = get_node_or_null("../LegRight/ShinRight/FootRight") if foot_right == null else foot_right
	if foot_ik == null and mecha:
		foot_ik = mecha.get_node_or_null("FootIKSystem") as MechaFootIK

	if head_mesh and _original_head_pos == Vector3.ZERO:
		_original_head_pos = head_mesh.position
	if body_mesh and _original_body_pos == Vector3.ZERO:
		_original_body_pos = body_mesh.position
	if arm_left and _original_arm_left_pos == Vector3.ZERO:
		_original_arm_left_pos = arm_left.position
	if arm_right and _original_arm_right_pos == Vector3.ZERO:
		_original_arm_right_pos = arm_right.position
	if leg_left and _original_leg_left_pos == Vector3.ZERO:
		_original_leg_left_pos = leg_left.position
	if leg_right and _original_leg_right_pos == Vector3.ZERO:
		_original_leg_right_pos = leg_right.position
## The pivot rest changed (a frame swap changed the socket layout, ADR 0006): take the current pivot
## positions as the new rests, so the gait, hip bob and clip retarget work from the new height.
func recapture_rest() -> void:
	_run_landing = [NAN, NAN]
	_run_low = [NAN, NAN]
	_refresh_node_refs()
	_original_head_pos = head_mesh.position if head_mesh else Vector3.ZERO
	_original_body_pos = body_mesh.position if body_mesh else Vector3.ZERO
	_original_arm_left_pos = arm_left.position if arm_left else Vector3.ZERO
	_original_arm_right_pos = arm_right.position if arm_right else Vector3.ZERO
	_original_leg_left_pos = leg_left.position if leg_left else Vector3.ZERO
	_original_leg_right_pos = leg_right.position if leg_right else Vector3.ZERO
	if clip_retarget != null:
		clip_retarget.recapture_rest()


# Occupied mechs stand normally; an empty mech (pilot ejected, or a backup
# machine waiting on the field) kneels until someone boards it.
func _on_occupancy_changed(occupied: bool) -> void:
	# Only the player's mech / backup mechs follow the global player occupancy signal.
	# Allies and enemies manage their own pilots and must not kneel on player eject.
	if mecha and (mecha.is_in_group("ally") or mecha.is_in_group("enemy")):
		return
	set_kneeling(not occupied)
func set_kneeling(kneel: bool) -> void:
	is_kneeling = kneel
func set_core_breach(breach: bool) -> void:
	is_core_breach = breach

func set_stance_mode(mode: String) -> void:
	stance_mode = mode
	if is_inside_tree() and mecha and mecha.is_in_group("player") and "selected_stance_mode" in GlobalData:
		GlobalData.selected_stance_mode = mode
# When true the cleaned inner-frame clip (MechaClipRetarget, sourced from
# scenes/mecha/animations/innerframe_run_cycle_clean.glb) drives the modular
# pivots during grounded locomotion instead of the procedural gait. Armor
# destruction keeps working (meshes hide, pivots carry on). Every other
# state — idle, sustained airtime, dash, kneel, core breach — stays
# procedural, and a missing clip falls back to procedural, so the flag
# never freezes a mech.
@export var use_clip_animation: bool = true

func _physics_process(delta: float) -> void:
	_animate_pose(delta)
	_sync_attack_visuals()


## Writes this frame's pose. Attack-display visibility is NOT set here: several branches return early
## (kneel, core breach, dash), so visibility is synced once per frame in _sync_attack_visuals().
func _animate_pose(delta: float) -> void:
	if mecha == null:
		return
	_refresh_node_refs()

	_two_hand.begin_frame()
	var leg_yaw := _update_legs_facing(delta)
	# The gait must see its own hip yaw, not last frame's offset on top of it (see _strip_leg_yaw).
	_strip_hip_bob()
	_strip_leg_yaw()
	_arm_clip_owned = {"left": false, "right": false}
	if use_clip_animation:
		_update_clip_animation(delta)
	else:
		_run_procedural(delta)
	_apply_leg_yaw(leg_yaw)
	_bend_toes(delta)  # before the grounding: it stands on the toes as they are bent
	_apply_hip_bob()
	attach_limbs_to_sockets()
	_update_two_hand_hold(delta)
	_update_authored_arms(delta)


## Two-hand hold (TwoHandHold): a gun too heavy for the arm that holds it is held by both fists. An arm strong
## enough holds it alone and the other arm stays free (_update_weapon_handling).
@export var two_hand_hold_enabled: bool = true
var _two_hand := TwoHandHold.new()


func _update_two_hand_hold(delta: float) -> void:
	var wm = _grip_source()
	var hand := two_hand_side(wm) if wm != null else ""
	var aiming := false
	if hand != "":
		var combat = mecha.get_node_or_null("MechaCombat")
		aiming = bool(wm.get("fire_%s_holding" % hand)) or (combat != null and bool(combat.get("is_aiming")))
	_two_hand.apply(mecha, delta, hand, aiming, _current_aim_pitch_deg(), current_recoil, attach_limbs_to_sockets)


## Who knows what the hands hold: the player's WeaponManager, or the MechHands of any other mech (same names).
func _grip_source() -> Object:
	var wm := mecha.get_node_or_null("WeaponManager")
	return wm if wm != null else MechHands.of(mecha) as Object


## The trigger hand of a gun held by both hands, or "": a gun heavier than its arm can hold alone, the
## other hand empty and both arms usable, while no kneel, breach, shield or swing owns the arms.
func two_hand_side(wm: Object) -> String:
	if not two_hand_hold_enabled or is_kneeling or is_core_breach or _shield_raise > 0.001:
		return ""
	if action_animator != null and action_animator.is_melee_active():
		return ""
	for hand in ["right", "left"]:
		var other := "left" if hand == "right" else "right"
		if not _hand_is_ranged_gun(wm, hand) or not wm.is_two_hand_gripped_hand(hand) or wm.get(other + "_hand") != null:
			continue
		if wm.has_method("_hand_usable") and not wm._hand_usable(other):
			continue
		if WeaponVisualFactory.get_effective_hold_stance(wm.get(hand + "_hand")) != WeaponPart.HoldStance.RANGED_RIFLE:
			continue
		var mount := mecha.get_node_or_null("Arm%s/Forearm%s/WeaponMesh_%s" % [hand.capitalize(), hand.capitalize(), hand]) as Node3D
		if mount != null and not mount.is_queued_for_deletion():
			return hand
	return ""


# Gunpla sockets (ADR 0006): the arms hang from the body's shoulder sockets and the head sits on its
# neck socket, whatever moved the body this frame (lean, hip bob, kneel). Only positions are set; the
# rotations stay what the pose wrote. At rest the sockets are exactly the limbs' rest positions.
const SOCKET_LIMBS: Array = [["ArmLeft", "Socket_Shoulder_L"], ["ArmRight", "Socket_Shoulder_R"], ["Head", "Socket_Neck"]]


func attach_limbs_to_sockets() -> void:
	if mecha == null:
		return
	var body := mecha.get_node_or_null("Body") as Node3D
	if body == null:
		return
	for pair in SOCKET_LIMBS:
		var limb := mecha.get_node_or_null(String(pair[0])) as Node3D
		var sock := body.get_node_or_null(String(pair[1])) as Node3D
		if limb == null or sock == null:
			continue
		var parent := limb.get_parent() as Node3D
		limb.position = parent.global_transform.affine_inverse() * sock.global_position if parent != null else sock.global_position


# Authored run arms. The pivot round trip (clip -> pivot angles -> bones) cannot carry an arm's twist
# or its forearm and hand, so an arm the run clip still owns at the end of the frame (no aim, weapon
# handling, shield or action pose moved it) is shown on the skinned model exactly as the clip has it.
# The weight eases in and out so handing an arm to aiming or back does not pop.
const AUTHORED_ARM_BLEND_SPEED := 6.0
const ARM_PIVOT_KEYS: Dictionary = {"left": ["arm_left", "forearm_left"], "right": ["arm_right", "forearm_right"]}
var _authored_arm_w: Dictionary = {"left": 0.0, "right": 0.0}
var _arm_clip_owned: Dictionary = {"left": false, "right": false}


func _arm_pivot_snapshot() -> Dictionary:
	var out := {}
	for pair in [["arm_left", arm_left], ["forearm_left", forearm_left], ["arm_right", arm_right], ["forearm_right", forearm_right]]:
		if pair[1] != null:
			out[pair[0]] = (pair[1] as Node3D).transform
	return out


## Per arm: true when both of its pivots are where the clip put them (`before`) at the end of the frame.
static func arms_still_owned(before: Dictionary, after: Dictionary) -> Dictionary:
	var out := {}
	for side in ARM_PIVOT_KEYS:
		var same := true
		for key in ARM_PIVOT_KEYS[side]:
			if not before.has(key) or not after.has(key) 					or not (before[key] as Transform3D).is_equal_approx(after[key] as Transform3D):
				same = false
		out[side] = same
	return out


static func step_arm_weight(w: float, owned: bool, delta: float) -> float:
	return move_toward(w, 1.0 if owned else 0.0, AUTHORED_ARM_BLEND_SPEED * delta)


func _update_authored_arms(delta: float) -> void:
	for side in _authored_arm_w:
		_authored_arm_w[side] = step_arm_weight(float(_authored_arm_w[side]), bool(_arm_clip_owned[side]), delta)
	if attack_display == null or not is_instance_valid(attack_display):
		return
	var src: Skeleton3D = clip_retarget.skeleton if clip_retarget != null else null
	attack_display.set_authored_arms(src, float(_authored_arm_w["left"]), float(_authored_arm_w["right"]))


# Lower body follows travel while the root (upper body) follows aim. Only the
# player's decoupled mech does this; AI pilots and undecoupled mechs keep
# legs at aim (yaw 0) exactly as before.
func _legs_decoupled_active() -> bool:
	# Enemy dummies opt in with enemy_legs_decoupled (off by default: turning it on
	# changes combat facing and needs a playtest). Player MechaControllers use
	# decoupled_legs while they are player-driven.
	if mecha.get("enemy_legs_decoupled") == true:
		return true
	return mecha.get("decoupled_legs") == true and mecha.get("is_player_driven") == true


func _update_legs_facing(delta: float) -> float:
	if not _legs_decoupled_active():
		legs_facing.reset()
		return 0.0
	var h_velocity := Vector3(mecha.velocity.x, 0.0, mecha.velocity.z)
	return legs_facing.step(delta, mecha.rotation.y, h_velocity)


# Takes last frame's offset back off each hip before the gait runs. The procedural gait (which owns
# backward walking) eases the hip yaw FROM its current value; if the offset were still on it, the
# eased value would carry it and _apply_leg_yaw would add it again, so the offset stacked every frame
# (steady state ~ swivel + offset / lerp weight) and the legs spun. A hip that someone else rewrote
# since we wrote it is left alone.
func _strip_leg_yaw() -> void:
	var legs: Array = [leg_left, leg_right]
	for i in range(legs.size()):
		var leg := legs[i] as Node3D
		if leg == null:
			continue
		if is_equal_approx(leg.rotation.y, _written_leg_yaw[i]):
			leg.rotation.y -= _applied_leg_yaw
		_written_leg_yaw[i] = leg.rotation.y
	_applied_leg_yaw = 0.0


# Adds the hip yaw on top of whatever gait wrote this frame. Gait writes leg
# yaw absolutely, so the previous offset is removed only when the gait did not
# touch the joint (value still equals what we last wrote).
func _apply_leg_yaw(yaw: float) -> void:
	var legs: Array = [leg_left, leg_right]
	for i in range(legs.size()):
		var leg := legs[i] as Node3D
		if leg == null:
			continue
		var base := leg.rotation.y
		if is_equal_approx(base, _written_leg_yaw[i]):
			base -= _applied_leg_yaw
		leg.rotation.y = base + yaw
		_written_leg_yaw[i] = leg.rotation.y
	_applied_leg_yaw = yaw
	_swing_legs_around_waist(yaw)


## The lower body turns as one unit: besides each hip yawing by `yaw`, the hips themselves swing around
## a shared waist point (the midpoint between the rest hip positions), so a sideways run moves both
## legs together instead of splaying them like a crab. The gait only writes hip height (position.y),
## so x/z are rebuilt from the rest positions each frame and never accumulate.
func _swing_legs_around_waist(yaw: float) -> void:
	if leg_left == null or leg_right == null:
		return
	if _original_leg_left_pos == Vector3.ZERO:
		_original_leg_left_pos = leg_left.position
	if _original_leg_right_pos == Vector3.ZERO:
		_original_leg_right_pos = leg_right.position
	var waist := (_original_leg_left_pos + _original_leg_right_pos) * 0.5
	waist.y = 0.0
	var legs: Array = [leg_left, leg_right]
	var rests: Array = [_original_leg_left_pos, _original_leg_right_pos]
	for i in range(legs.size()):
		var rest: Vector3 = rests[i]
		var offset := Vector3(rest.x - waist.x, 0.0, rest.z - waist.z).rotated(Vector3.UP, yaw)
		var leg := legs[i] as Node3D
		leg.position.x = waist.x + offset.x
		leg.position.z = waist.z + offset.z
	_sync_leg_unit(yaw)


## The Leg Unit (the pelvis and its waist/hip sockets, ADR 0006) turns with the hips about the waist
## axis and rides their height, so the pelvis stays between the legs while the body above keeps the
## aim yaw: the body turns on the waist socket, the pelvis follows the running legs.
# ─── Pelvis bob with leg IK ────────────────────────────────────────────────
# The body's bob lifts the hips (and the leg unit and body with them). Each leg's thigh and knee pitch are
# then solved so the real foot pivot stays where it stood (_solve_leg_plant). The offsets we add are taken
# back off first thing each frame (before the gait and the hip yaw are stripped), so nothing stacks.
var _hip_applied: Array = [0.0, 0.0]
var _hip_written: Array = [NAN, NAN]
var _thigh_applied: Array = [Vector3.ZERO, Vector3.ZERO]
var _thigh_written: Array = [Vector3(NAN, NAN, NAN), Vector3(NAN, NAN, NAN)]
var _shin_applied: Array = [Vector3.ZERO, Vector3.ZERO]
var _shin_written: Array = [Vector3(NAN, NAN, NAN), Vector3(NAN, NAN, NAN)]
var _foot_applied: Array = [0.0, 0.0]
var _foot_written: Array = [NAN, NAN]


func _leg_nodes(i: int) -> Array:
	return [leg_left, shin_left, foot_left] if i == 0 else [leg_right, shin_right, foot_right]


func _strip_hip_bob() -> void:
	for i in 2:
		var nodes := _leg_nodes(i)
		var leg := nodes[0] as Node3D
		var shin := nodes[1] as Node3D
		if leg == null or shin == null:
			continue
		if is_equal_approx(leg.position.y, float(_hip_written[i])):
			leg.position.y -= float(_hip_applied[i])
		if leg.rotation.is_equal_approx(_thigh_written[i]):
			leg.rotation -= _thigh_applied[i]
		if shin.rotation.is_equal_approx(_shin_written[i]):
			shin.rotation -= _shin_applied[i]
		var foot := nodes[2] as Node3D
		if foot != null and is_equal_approx(foot.rotation.x, float(_foot_written[i])):
			foot.rotation.x -= float(_foot_applied[i])
		_hip_applied[i] = 0.0
		_thigh_applied[i] = Vector3.ZERO
		_shin_applied[i] = Vector3.ZERO
		_foot_applied[i] = 0.0
	if body_mesh != null and is_equal_approx(body_mesh.position.y, _body_written):
		body_mesh.position.y -= _body_applied
	_body_applied = 0.0


## The bob moves the pelvis only on the postures that bob: standing idle (the legs are planted by the
## solve) and the run clip (its legs carry the bob). Dashes, pulses, air, kneels and attacks keep their own
## feet: nothing here moves them.
func _hip_bob_active() -> bool:
	if mecha == null or not mecha.is_on_floor() or is_kneeling or is_core_breach:
		return false
	return debug_branch == "procedural_idle" or debug_branch == "clip_run"


const KNEE_MIN := -2.4   # rad (about -137 deg): past this the shin folds through the thigh


## Thigh and knee pitch, moved so the point `local_pt` of `effector` (a node under the shin: the foot
## pivot, or the mesh holding a contact) reaches `target`; with `height_only`, only its height counts. A
## mech leg swings in its own plane: the hip does not twist and the knee neither rolls sideways nor bends
## back past straight (a skinned model does not even follow twist and roll the same way round, so a solve
## that used them shook from frame to frame). Given `foot`, the ankle turns back by the thigh and knee
## pitch, so the sole keeps its angle to the ground (a planted foot does not tilt as the leg bends over
## it; when it did, its lowest corner flipped between toe and heel and the leg twitched between two
## solves). The knee folds no further than KNEE_MIN. Damped least squares on the numeric Jacobian. Leaves
## the nodes at base + change and returns the change as [thigh Vector3, shin Vector3, ankle pitch].
func _solve_leg_plant(leg: Node3D, shin: Node3D, effector: Node3D, local_pt: Vector3, target: Vector3, height_only: bool = false, foot: Node3D = null) -> Array:
	var base_t := leg.rotation.x
	var base_s := shin.rotation.x
	var base_f := foot.rotation.x if foot != null else 0.0
	var knee_max := maxf(0.0, -base_s)
	var knee_min := minf(0.0, KNEE_MIN - base_s)
	var a := 0.0
	var b := 0.0
	var eps := 0.0005
	var mask := Vector3(0, 1, 0) if height_only else Vector3.ONE
	for it in 40:
		var now := effector.global_transform * local_pt
		var e := (target - now) * mask
		if e.length() < 0.0004:
			break
		_set_leg_pitch(leg, shin, foot, base_t, base_s, base_f, a + eps, b)
		var ja := (effector.global_transform * local_pt - now) / eps * mask
		_set_leg_pitch(leg, shin, foot, base_t, base_s, base_f, a, b + eps)
		var jb := (effector.global_transform * local_pt - now) / eps * mask
		_set_leg_pitch(leg, shin, foot, base_t, base_s, base_f, a, b)
		# (J'J + mu I) x = J'e, two unknowns; mu keeps the step small where the leg is near straight.
		var m00 := ja.dot(ja) + 0.01
		var m01 := ja.dot(jb)
		var m11 := jb.dot(jb) + 0.01
		var r0 := ja.dot(e)
		var r1 := jb.dot(e)
		var det := m00 * m11 - m01 * m01
		a += clampf((r0 * m11 - r1 * m01) / det, -0.05, 0.05)
		b = clampf(b + clampf((m00 * r1 - m01 * r0) / det, -0.05, 0.05), knee_min, knee_max)
		_set_leg_pitch(leg, shin, foot, base_t, base_s, base_f, a, b)
	return [Vector3(a, 0, 0), Vector3(b, 0, 0), -(a + b) if foot != null else 0.0]


func _set_leg_pitch(leg: Node3D, shin: Node3D, foot: Node3D, base_t: float, base_s: float, base_f: float, a: float, b: float) -> void:
	leg.rotation.x = base_t + a
	shin.rotation.x = base_s + b
	if foot != null:
		foot.rotation.x = base_f - (a + b)


func _apply_hip_bob() -> void:
	var d := 0.0
	if _hip_bob_active() and mecha != null and body_mesh != null:
		d = body_mesh.position.y - _original_body_pos.y
	for i in 2:
		var nodes := _leg_nodes(i)
		var leg := nodes[0] as Node3D
		var shin := nodes[1] as Node3D
		var foot := (foot_left if i == 0 else foot_right) as Node3D
		if leg == null or shin == null or foot == null:
			continue
		var dt := Vector3.ZERO
		var ds := Vector3.ZERO
		if d != 0.0:
			var target := foot.global_position
			leg.position.y += d
			# The run clip's legs are authored with the bob already in them: only the hips follow it there.
			if debug_branch != "clip_run":
				var sol := _solve_leg_plant(leg, shin, foot, Vector3.ZERO, target)
				dt = sol[0]
				ds = sol[1]
		_hip_applied[i] = d
		_thigh_applied[i] = dt
		_shin_applied[i] = ds
	if _ground_active() and body_mesh != null:
		_settle_pelvis(_ground_pelvis(), true)
	else:
		_settle_pelvis(_run_landing_shift(), false)
	for i in 2:
		var nodes := _leg_nodes(i)
		var leg := nodes[0] as Node3D
		var shin := nodes[1] as Node3D
		if leg == null or shin == null:
			continue
		_hip_written[i] = leg.position.y
		_thigh_written[i] = leg.rotation
		_shin_written[i] = shin.rotation
		if nodes[2] != null:
			_foot_written[i] = (nodes[2] as Node3D).rotation.x
	if body_mesh != null:
		_body_written = body_mesh.position.y
	_sync_leg_unit(_applied_leg_yaw)


# ─── Pelvis grounding (standing, dashing, kneeling) ────────────────────────
# The legs' pose decides how high the pelvis stands: each frame the lowest point of each lower leg (shin
# and foot: its real meshes; on a skinned frame, the model's lower leg as posed) is found, the floor under
# it is ray-cast, and the pelvis (hips, leg unit, body, and the arms and head on the body's sockets) moves
# down (or up) until the nearer contact rests on it. The other leg's contact (a foot, or a kneeling knee) is
# then stretched down onto the floor by the leg solve; if it cannot reach, the pelvis goes down the rest of
# the way and the first leg bends up instead, so the pelvis stays as high as both contacts allow. No height
# is typed in: any leg unit, any frame height, any stance stands on the floor. The run is not grounded
# here: its clip leaves the floor between steps (see _run_landing_shift).
const GROUND_MAX_SHIFT := 3.0      # world metres; a larger gap is a fall, not a stance
const GROUND_RAY_UP := 2.0
const GROUND_RAY_DOWN := 4.0
const GROUNDED_BRANCHES := ["procedural_idle", "procedural_dash", "procedural_pulse"]
var _body_applied: float = 0.0
var _body_written: float = NAN
var _leg_mesh_cache: Array = [[], []]
var _leg_cache_frames: int = 0


func _ground_active() -> bool:
	if mecha == null or not mecha.is_on_floor() or is_core_breach:
		return false
	return is_kneeling or GROUNDED_BRANCHES.has(debug_branch)


## Visible meshes of leg i (the thigh, the shin, the foot, frame and armour), cached and refreshed every 30
## frames or when one is gone. The thigh counts: a frame model's knee hub rides the thigh (the frame contract),
## and a kneeling knee rests on it.
func _lower_leg_meshes(i: int, shin: Node3D) -> Array:
	var cache: Array = _leg_mesh_cache[i]
	var stale := cache.is_empty() or _leg_cache_frames > 30
	for mi in cache:
		if not is_instance_valid(mi) or not (mi as Node).is_inside_tree():
			stale = true
			break
	if stale:
		var leg := _leg_nodes(i)[0] as Node3D
		cache = (leg if leg != null else shin).find_children("*", "MeshInstance3D", true, false)
		_leg_mesh_cache[i] = cache
	return cache


## Lowest point of a pivot-drawn lower leg as [world point, mesh holding it, point in that mesh's frame],
## or [] when nothing under the shin pivot is drawn.
## `on_ball`: a foot whose toes bend is measured at its ball and heel, not at the toes, which give way to the ground.
func _pivot_leg_low(i: int, shin: Node3D, on_ball: bool = false) -> Array:
	var best: Array = []
	var foot := _leg_nodes(i)[2] as Node3D
	var toes: Array[Node3D] = []
	if on_ball and foot != null and FootToes.can_bend(foot):
		toes = FootToes.joints(foot)
	for mi in _lower_leg_meshes(i, shin):
		var mesh := mi as MeshInstance3D
		if not is_instance_valid(mesh) or not mesh.is_visible_in_tree() or mesh.mesh == null:
			continue
		if toes.any(func(joint: Node3D) -> bool: return joint.is_ancestor_of(mesh)):
			continue
		var t := mesh.global_transform
		var b := mesh.get_aabb()
		for k in 8:
			var c: Vector3 = b.position + b.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1)
			var w: Vector3 = t * c
			if best.is_empty() or w.y < (best[0] as Vector3).y:
				best = [w, mesh, c]
	if not toes.is_empty() and not best.is_empty():
		var ball := foot.global_transform * FootToes.BALL
		if ball.y < (best[0] as Vector3).y:
			best = [ball, foot, FootToes.BALL]
	return best


func _ground_below(at: Vector3) -> float:
	var hit := _ground_hit(at)
	return NAN if hit.is_empty() else float((hit["position"] as Vector3).y)


func _ground_hit(at: Vector3) -> Dictionary:
	var world := mecha.get_world_3d()
	if world == null:
		return {}
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * GROUND_RAY_UP, at + Vector3.DOWN * GROUND_RAY_DOWN)
	q.collision_mask = 2
	q.exclude = [mecha.get_rid()]
	return world.direct_space_state.intersect_ray(q)


const GROUNDED_REACH := 0.35  # world metres; more than hanging toes hold a foot up (0.18)


## Toe joints (FootToes): the toes lie flat on the ground while the foot rolls off its ball, and hang relaxed in the air.
func _bend_toes(delta: float) -> void:
	# The hips' bob is added after this (_apply_hip_bob), and the pelvis stands where last frame's drop left it.
	var lift := -_pelvis_drop
	if _hip_bob_active() and body_mesh != null and debug_branch == "clip_run":
		lift += (body_mesh.position.y - _original_body_pos.y) * mecha.global_transform.basis.get_scale().y
	for foot: Node3D in [foot_left, foot_right]:
		if foot == null or not foot.is_inside_tree() or FootToes.joints(foot).is_empty():
			continue
		var ball := foot.global_transform * FootToes.BALL
		ball.y += lift
		var hit := _ground_hit(ball) if not is_core_breach else {}
		var bend := FootToes.RELAXED
		if not hit.is_empty():
			var ahead := -foot.global_transform.basis.orthonormalized().z
			var pitch := asin(clampf(ahead.dot(hit["normal"]), -1.0, 1.0))
			var height := ball.y - (hit["position"] as Vector3).y
			# A foot this near when standing, dashing or kneeling is about to be set on the ground (_ground_pelvis): its
			# toes lie on it already. Left hanging they would be stood on, and the mech would rest on their tips.
			if _ground_active():
				height = maxf(0.0, height - GROUNDED_REACH)
			bend = FootToes.bend_for(pitch, height)
		FootToes.turn(foot, bend, delta, FootToes.SETTLE_SPEED if _ground_active() else FootToes.BEND_SPEED)


## Grounds the pelvis now and returns how far down it went (world metres; 0 when there is no floor to
## stand on). _settle_pelvis then eases it there.
func _ground_pelvis() -> float:
	_leg_cache_frames += 1
	if _leg_cache_frames > 31:
		_leg_cache_frames = 0
	_pre_ground = [[_thigh_applied[0], _shin_applied[0], _foot_applied[0]], [_thigh_applied[1], _shin_applied[1], _foot_applied[1]]]
	var contacts: Array = [_leg_contact(0, true), _leg_contact(1, false)]
	var clear: Array = [INF, INF]
	for i in 2:
		var c: Array = contacts[i]
		if c.is_empty():
			return 0.0
		var g := _ground_below(c[0])
		if is_nan(g):
			return 0.0
		clear[i] = (c[0] as Vector3).y - g
	var near := 0 if float(clear[0]) <= float(clear[1]) else 1
	var shift: float = float(clear[near])
	if absf(shift) > GROUND_MAX_SHIFT:
		return 0.0
	_lower_pelvis(shift)
	var short := _plant_contact(1 - near, contacts[1 - near])
	if short > 0.003 and short < GROUND_MAX_SHIFT:
		_lower_pelvis(short)
		_plant_contact(near, _leg_contact(near, true))
		shift += short
	return shift


# ─── Pelvis easing ─────────────────────────────────────────────────────────
# Where the pelvis should stand can jump: a run stopped in mid-stride has both feet a metre or more up, and
# the grounding would drop the pelvis that far in one frame and back up the next as the legs came down. The
# pelvis therefore moves toward its grounded height (or the run's landing shift, or none in the air) at no
# more than PELVIS_SPEED. While it is still above that height the feet come down with it, as in a landing:
# the legs keep their pose, and the grounding's leg solve blends in over the last PLANT_BLEND (stretching
# the legs to the floor from far above gave a different answer every frame). While it is below, the leg
# solve lifts the feet out of the floor.
const PELVIS_SPEED := 5.4   # world metres per second (tuned at the one mech size, ROOT_SCALE 1.0)
const PLANT_BLEND := 0.36  # world metres
var _pelvis_drop: float = 0.0
var _pre_ground: Array = []   # per leg [thigh, shin, ankle] offsets before this frame's grounding


## `target`: how far down the pelvis should be (world metres). `planted`: the grounding has already put it
## there and planted the legs, so only the difference is moved, and feet pushed into the floor lift back.
func _settle_pelvis(target: float, planted: bool) -> void:
	var eased := move_toward(_pelvis_drop, target, PELVIS_SPEED * get_physics_process_delta_time())
	_pelvis_drop = eased
	if body_mesh == null:
		return
	var move := eased - (target if planted else 0.0)
	if absf(move) < 0.0001:
		return
	_lower_pelvis(move)
	if not planted:
		return
	if move > 0.0:
		for i in 2:
			var c := _leg_contact(i, true)
			if not c.is_empty():
				_plant_contact(i, c)
		return
	var keep := clampf(1.0 + move / PLANT_BLEND, 0.0, 1.0) - 1.0
	for i in 2:
		var pre: Array = _pre_ground[i]
		_turn_leg(i, ((_thigh_applied[i] as Vector3) - (pre[0] as Vector3)) * keep, ((_shin_applied[i] as Vector3) - (pre[1] as Vector3)) * keep, (float(_foot_applied[i]) - float(pre[2])) * keep)


## Moves the pelvis (body, both hips) down by `world_dy` metres, recorded so the next frame takes it off.
func _lower_pelvis(world_dy: float) -> void:
	var local := world_dy / maxf(mecha.global_transform.basis.get_scale().y, 0.0001)
	body_mesh.position.y -= local
	_body_applied -= local
	for i in 2:
		var leg := _leg_nodes(i)[0] as Node3D
		if leg != null:
			leg.position.y -= local
			_hip_applied[i] = float(_hip_applied[i]) - local


## Sets leg i's contact on the floor with the leg solve and returns how far above the floor it is left
## (more than 0 when the leg cannot reach). Turning the leg can bring another corner lowest (a tilting sole,
## the knee guard), so the contact is measured again after each solve, up to 4 solves. A skinned leg's model
## moves less or more than the pivots that drive it: there the next request is scaled by how far the last
## one actually moved the same piece (a secant step). A solve that closes less than a fifth of the gap is
## taken back: the leg is out of reach, and forcing it only twists the pose.
func _plant_contact(i: int, contact: Array) -> float:
	var nodes := _leg_nodes(i)
	var leg := nodes[0] as Node3D
	var shin := nodes[1] as Node3D
	var c := contact
	var gain := 1.0
	var last_rest := NAN
	var last_ask := 0.0
	var last_holder: Node3D = null
	var last_sol: Array = []
	for pass_i in 5:
		if pass_i > 0:
			c = _leg_contact(i, true)
		if c.is_empty():
			return 0.0
		var holder := c[1] as Node3D
		var pt: Vector3 = c[2]
		var at: Vector3 = holder.global_transform * pt
		var g := _ground_below(at)
		if is_nan(g):
			return 0.0
		var rest := at.y - g
		if not is_nan(last_rest) and absf(rest) > absf(last_rest) * 0.8:
			_turn_leg(i, -(last_sol[0] as Vector3), -(last_sol[1] as Vector3), -float(last_sol[2]))
			return last_rest
		if absf(rest) <= 0.003 or pass_i == 4:
			return rest
		if holder != last_holder:
			gain = 1.0
		elif bool(c[3]) and absf(last_rest - rest) > 0.001:
			gain = clampf(last_ask / (last_rest - rest), 0.5, 3.0)
		last_holder = holder
		last_rest = rest
		last_ask = rest * gain
		last_sol = _solve_leg_plant(leg, shin, holder, pt, at + Vector3.DOWN * last_ask, true, nodes[2])
		_record_leg_offset(i, last_sol[0], last_sol[1], float(last_sol[2]))
	return last_rest


# ─── Run landings ─────────────────────────────────────────────────────────
# The run clip carries its own legs, bob and flight between steps, but its pelvis height was authored for
# one leg: a longer foot (Heavy's toe claws) landed through the floor, and a shorter reach stopped above
# it. Grounding every frame would pull the pelvis down through each flight. Instead each foot's landing
# (the deepest it gets while near the floor) is measured as it happens, and the pelvis is shifted by the
# gap of the next foot to land (eased by _settle_pelvis), so every step lands on the floor while the legs
# play exactly as authored. A run starts unshifted until its first landing is measured, and since the clip
# can start mid-landing, a foot's landing counts only once the foot has been seen coming down to it.
# A foot carries weight only while it moves back under the mech. Swinging forward it passes close to the floor too, and
# that pass, taken for a landing, replaced the real one: the pelvis dropped 0.7 m too far, or bounced between the two.
const RUN_NEAR_FLOOR := 0.6      # world metres; a foot below this is landing, planted or pushing off
var _run_landing: Array = [NAN, NAN]
var _run_low: Array = [NAN, NAN]  # deepest of the foot's current landing; INF between landings, NaN until seen above
var _run_ahead: Array = [NAN, NAN]  # how far each foot was ahead of the mech last frame, along the travel


## The pelvis drop the run wants now (world metres): the gap of the next foot to land; 0 off the run.
func _run_landing_shift() -> float:
	if debug_branch != "clip_run" or mecha == null or not mecha.is_on_floor() or body_mesh == null:
		_run_low = [NAN, NAN]
		_run_ahead = [NAN, NAN]
		return 0.0
	var h: Array = [INF, INF]
	var travel := Vector3(mecha.velocity.x, 0.0, mecha.velocity.z).normalized()
	for i in 2:
		var c := _leg_contact(i, i == 0, true)
		var g := NAN if c.is_empty() else _ground_below(c[0])
		if is_nan(g):
			continue
		h[i] = (c[0] as Vector3).y - g
		if float(h[i]) >= RUN_NEAR_FLOOR:
			if float(_run_low[i]) < INF:
				_run_landing[i] = _run_low[i]
			_run_low[i] = INF
		elif not is_nan(float(_run_low[i])) and _foot_moves_back(i, travel):
			_run_low[i] = minf(float(_run_low[i]), float(h[i]))
	for i in 2:
		_run_ahead[i] = _foot_ahead(i, travel)
	# No landing measured yet: the clip's own height. No floor under a foot (a ledge) or no drawn leg: the
	# shift holds.
	var next := 0 if float(h[0]) <= float(h[1]) else 1
	var landing := float(_run_landing[next])
	if is_nan(landing):
		landing = float(_run_landing[1 - next])  # this foot has not landed yet: the other one's is close
	if is_nan(landing):
		return 0.0
	return landing if float(h[next]) < INF else _pelvis_drop


func _foot_ahead(i: int, travel: Vector3) -> float:
	var foot := _leg_nodes(i)[2] as Node3D
	return (foot.global_position - mecha.global_position).dot(travel) if foot != null else NAN


func _foot_moves_back(i: int, travel: Vector3) -> bool:
	return not is_nan(float(_run_ahead[i])) and _foot_ahead(i, travel) < float(_run_ahead[i])


## Turns leg i's thigh, knee and ankle by `dt`/`ds`/`df` on top of the grounding (taking a solve back, or
## part of it), recorded so the next frame takes it off.
func _turn_leg(i: int, dt: Vector3, ds: Vector3, df: float) -> void:
	var nodes := _leg_nodes(i)
	(nodes[0] as Node3D).rotation += dt
	(nodes[1] as Node3D).rotation += ds
	if nodes[2] != null:
		(nodes[2] as Node3D).rotation.x += df
	_record_leg_offset(i, dt, ds, df)


## Records a thigh/shin/ankle turn the grounding added to leg i, so the next frame takes it off.
func _record_leg_offset(i: int, dt: Vector3, ds: Vector3, df: float = 0.0) -> void:
	_thigh_applied[i] = (_thigh_applied[i] as Vector3) + dt
	_shin_applied[i] = (_shin_applied[i] as Vector3) + ds
	_foot_applied[i] = float(_foot_applied[i]) + df


## Lowest point of leg i's lower leg as [world point, holder node, the point in the holder's frame, drawn by
## the skinned model], or [] when the leg is not drawn. Pivot-drawn legs: the holder is the mesh with the
## point. Skinned legs: the model is posed from the pivots first (when `pose_model`), and the holder is the
## shin or foot pivot that drives the model's piece, so the leg solve moves the model's point with it.
func _leg_contact(i: int, pose_model: bool, on_ball: bool = false) -> Array:
	var shin := _leg_nodes(i)[1] as Node3D
	if shin == null:
		return []
	var c := _pivot_leg_low(i, shin, on_ball)
	if not c.is_empty():
		return c + [false]
	if attack_display == null or not is_instance_valid(attack_display):
		return []
	if pose_model:
		attack_display.call("show_pivot_pose", mecha, _build_joints_dict())
	var sk: Array = attack_display.call("skinned_leg_contact", "left" if i == 0 else "right")
	if sk.is_empty():
		return []
	var holder := (shin if int(sk[1]) == 0 else (foot_left if i == 0 else foot_right)) as Node3D
	if holder == null:
		return []
	return [sk[0], holder, holder.global_transform.affine_inverse() * (sk[0] as Vector3), true]


func _sync_leg_unit(yaw: float) -> void:
	if mecha == null or leg_left == null or leg_right == null:
		return
	var unit := mecha.get_node_or_null(MechSocketLayout.LEG_UNIT_NODE) as Node3D
	if unit == null:
		return
	unit.rotation.y = yaw
	unit.position.y = ((leg_left.position.y - _original_leg_left_pos.y) + (leg_right.position.y - _original_leg_right_pos.y)) * 0.5
# Clip-driven entry point. The retargeted run clip owns grounded locomotion
# (legs, arms, torso, hip bob); aim/shield overlays still apply on top so
# guns and guard poses keep tracking. FootIK is skipped while the clip
# drives — the cycle carries baked feet and IK would fight it.
# Airborne grace: dune bumps and hover flicker is_on_floor for a few frames.
# Without a grace period the run snaps to the static fall posture mid-stride
# (frozen pose + sliding). Only sustained airtime hands over to procedural.
var _clip_air_time: float = 0.0
const CLIP_AIR_GRACE: float = 0.3

func _update_clip_animation(delta: float) -> void:
	# Special states own their whole posture: never let the run cycle
	# override kneel, death or dash postures.
	if is_kneeling or is_core_breach:
		_clip_air_time = 0.0
		debug_branch = "procedural_state"
		_run_procedural(delta)
		return
	if mecha.is_on_floor():
		_clip_air_time = 0.0
	else:
		_clip_air_time += delta
	if _clip_air_time >= CLIP_AIR_GRACE:
		debug_branch = "procedural_air"
		_run_procedural(delta)
		return
	if mecha.get("is_roller_dashing") == true:
		debug_branch = "procedural_dash"
		_run_procedural(delta)
		return
	var ds = mecha.get_node_or_null("DashSystem")
	if ds != null and ds.get("is_dashing") == true:
		debug_branch = "procedural_pulse"
		_run_procedural(delta)
		return
	# An active attack clip owns the whole body. The run driver must not switch sources under it
	# (that would thrash the shared player each frame), so the swing is applied here instead.
	if action_animator != null and action_animator.clip_attack_active():
		debug_branch = "clip_attack"
		action_animator.update(delta)
		_apply_action_pose(_build_joints_dict(), false)
		return
	_walk.is_moving = mecha.velocity.length() > 0.8
	if not _walk.is_moving or clip_retarget == null:
		debug_branch = "procedural_idle"
		_run_procedural(delta)
		return
	# Backward travel has no authored clip yet: the procedural gait owns it
	# until a real backward clip is registered beside CLIP_RUN.
	if legs_facing.is_reverse:
		debug_branch = "procedural_reverse"
		_run_procedural(delta)
		return
	# Single source of truth: the one authored run clip. No substitute clips;
	# a missing run clip means procedural, never a different animation.
	var clip_name := MechaRig.CLIP_RUN
	if not clip_retarget.has_clip(clip_name):
		debug_branch = "procedural_noclip"
		_run_procedural(delta)
		return
	debug_branch = "clip_" + clip_name
	clip_retarget.play_clip(clip_name)
	_update_recoil(delta)
	var joints := _build_joints_dict()
	var h_speed := Vector2(mecha.velocity.x, mecha.velocity.z).length()
	clip_retarget.advance_and_apply(delta * MechaClipRetarget.rate_for_variant(h_speed, FrameVariantResolver.natural_speed_for(mecha)), joints, _original_body_pos.y)
	var arm_snapshot := _arm_pivot_snapshot()
	var step_events: Array = clip_retarget.poll_step_events()
	_update_clip_footsteps(clip_retarget.poll_touchdown_events(step_events), clip_retarget.poll_lift_events())
	# Decoupled legs already turn the stride toward sideways travel, so the
	# strafe overlay would double it.
	if not _legs_decoupled_active():
		_update_clip_strafe_overlay(h_speed, joints, step_events)
	_update_weapon_handling(delta)
	_update_aim_arms(delta)
	_update_shield_arm(delta)
	if action_animator:
		action_animator.update(delta)
		_apply_action_pose(joints, false)
	_arm_clip_owned = arms_still_owned(arm_snapshot, _arm_pivot_snapshot())


# Lateral sidestep overlay for strafing. The run clip only knows forward,
# so without this a sideways strafe plays a forward run. Each clip footfall
# advances the strafe phase (legs alternate by construction); the overlay
# adds abduction + lift from the tested procedural strafe math, weighted by
# how sideways the motion is. Pure forward running is untouched.
var _strafe_phase: float = 0.0
var _strafe_bank: float = 0.0
var _strafe_lift_l: float = 0.0
var _strafe_lift_r: float = 0.0
# Footstep audio for clip-driven locomotion (this is what went missing when
# runs moved from the procedural gait to clips: only update_legs ever played
# steps). Touchdowns are real ground contacts — the measured CONTACT_FRACS for GLB
# clips (one per foot per loop), stance-channel edges for JSON clips — so each thump
# lands on the frame its foot plants; liftoffs play the step-lift swish.
func _update_clip_footsteps(step_events: Array, lift_events: Array) -> void:
	if step_events.is_empty() and lift_events.is_empty():
		return
	if not _walk.is_moving or not mecha.is_on_floor():
		return
	var local_vel: Vector3 = mecha.global_transform.basis.inverse() * mecha.velocity
	local_vel.y = 0.0
	var spd: float = local_vel.length()
	if spd < 0.1:
		return
	var step_dir := local_vel.normalized()
	var audio_mgr: Node = get_node_or_null("/root/AudioManager")
	if audio_mgr == null:
		return
	for is_right in step_events:
		var land_offset_x := 0.45 if bool(is_right) else -0.45
		var land_pos: Vector3 = mecha.global_position + mecha.global_transform.basis * (Vector3(land_offset_x, 0.0, 0.0) + step_dir * 0.3)
		if audio_mgr.has_method("play_footstep"):
			audio_mgr.play_footstep(land_pos)
		# Each foot that plants thumps the camera, so a run is felt as well as heard.
		if mecha.get("is_player_driven") == true:
			shake_camera_on_step(mecha.get_tree())
	for is_right in lift_events:
		var land_offset_x := 0.45 if bool(is_right) else -0.45
		var lift_pos: Vector3 = mecha.global_position + mecha.global_transform.basis * Vector3(land_offset_x, 0.0, 0.0)
		if audio_mgr.has_method("play_step_lift"):
			audio_mgr.play_step_lift(lift_pos)


## Camera thump for one foot touching down (player mech only).
const STEP_SHAKE := 0.07


static func shake_camera_on_step(tree: SceneTree) -> void:
	if tree == null:
		return
	var rigs := tree.get_nodes_in_group("camera_rig")
	if not rigs.is_empty() and rigs[0].has_method("add_shake"):
		rigs[0].add_shake(STEP_SHAKE)


func _update_clip_strafe_overlay(h_speed: float, joints: Dictionary, step_events: Array) -> void:
	var leg_l: Node3D = joints.get("leg_left")
	var leg_r: Node3D = joints.get("leg_right")
	var body: Node3D = joints.get("body")
	# Revert last frame (transfer zeroes leg roll itself; lift and bank persist).
	if leg_l:
		leg_l.position.y -= _strafe_lift_l
	if leg_r:
		leg_r.position.y -= _strafe_lift_r
	if body:
		body.rotation.z -= _strafe_bank
	_strafe_lift_l = 0.0
	_strafe_lift_r = 0.0
	_strafe_bank = 0.0
	if h_speed < 0.8 or not mecha.is_on_floor() or clip_retarget == null:
		return
	var local_vel: Vector3 = mecha.global_transform.basis.inverse() * mecha.velocity
	local_vel.y = 0.0
	var spd: float = local_vel.length()
	if spd < 0.1:
		return
	var side_ratio := clampf(local_vel.x / spd, -1.0, 1.0)
	if absf(side_ratio) < 0.15:
		return
	for _e in step_events:
		_strafe_phase += PI
	var ov := MechaWalkingSystem.calc_strafe_overlay(side_ratio, _strafe_phase)
	if leg_l:
		leg_l.rotation.z += float(ov["roll_l"])
		leg_l.position.y += float(ov["lift_l"])
		_strafe_lift_l = float(ov["lift_l"])
	if leg_r:
		leg_r.rotation.z += float(ov["roll_r"])
		leg_r.position.y += float(ov["lift_r"])
		_strafe_lift_r = float(ov["lift_r"])
	if body:
		_strafe_bank = -side_ratio * 0.12 * absf(side_ratio)
		body.rotation.z += _strafe_bank
func _run_procedural(delta: float) -> void:
	# The death (core-breach) collapse takes precedence over every other pose:
	# the machine is down and no longer responding to pilot/movement input.
	if is_core_breach:
		_update_core_breach_posture(delta)
		return

	# Kneel pose takes over entirely while the mech is empty: the normal
	# bob/leg/recoil logic resumes (and eases back to standing) on re-board.
	if is_kneeling:
		_update_kneel_posture(delta)
		return

	_update_recoil(delta)

	var is_on_ground = mecha.is_on_floor()
	var vert_vel = mecha.velocity.y
	_walk.is_moving = is_on_ground and mecha.velocity.length() > 0.8

	if not is_on_ground:
		air_timer += delta
		_pulse_was = false
		_dash_end_t = 99.0
		if vert_vel > 0.8:
			_update_jump_posture(delta)
		else:
			_update_airborne_fall_posture(delta)
	else:
		air_timer = 0.0
		var is_skating = mecha.get("is_roller_dashing") == true
		var ds = mecha.get_node_or_null("DashSystem")
		_pulse_dashing = ds != null and ds.get("is_dashing") == true
		if _pulse_was and not _pulse_dashing:
			# Pulse dash just released: play the shared stop-overshoot.
			_pulse_was = false
			_dash_end_t = 0.0
		if is_skating:
			_dash_end_t = 99.0
			_update_roller_dash_posture(delta)
		elif _pulse_dashing:
			_dash_end_t = 99.0
			_pulse_was = true
			_update_pulse_dash_posture(delta)
		elif _dash_end_t < 0.45:
			# Dash just released: overshoot past neutral, then the normal
			# stance takes over (Blender ref: Mech_Dash_HighImpact f25-f40).
			_dash_was = false
			_dash_end_t += delta
			_update_dash_overshoot_posture(delta)
		else:
			_dash_was = false
			_update_bob(delta)
			_update_legs(delta)
			var js = mecha.get("jump_system")
			if js and js.get("is_charging_prejump") == true:
				_update_prejump_charge_posture(delta)

	# Overlay order after the base posture: weapon handling (hold the armed
	# arms instead of swinging them), then aim, then shield, then the action
	# animator (an active melee swing still owns the arms). Each layer only
	# touches its own masked joints, so the final pose has one owner per joint.
	_update_weapon_handling(delta)
	_update_aim_arms(delta)
	_update_shield_arm(delta)

	if action_animator:
		action_animator.update(delta)
		var joints := _build_joints_dict()
		var is_stationary: bool = not _walk.is_moving
		_apply_action_pose(joints, is_stationary)

	if foot_ik:
		foot_ik.update_ik(delta)


# ─── Shared pose helper ────────────────────────────────────────────────────
# Interpolates every mech joint toward the target values in `targets`. Only
# supply the keys you need — all others default to 0.0 (neutral rotation,
# original position). Dictionary keys:
#   body_tilt, head_tilt  (float) — rotation.x targets
#   drop                  (float) — vertical offset applied to body & head
#   arm_left, arm_right   (float) — upper-arm rotation.x
#   forearm_left, forearm_right (float) — forearm rotation.x
#   thigh_left, thigh_right     (float) — thigh rotation.x
#   shin_left, shin_right       (float) — shin rotation.x
#   leg_left_drop, leg_right_drop (float) — extra vertical offset for leg roots
#   head_position        (Vector3) — override head target position (skips drop)
func _apply_pose(targets: Dictionary, speed: float) -> void:
	var drop: float = targets.get("drop", 0.0)
	if body_mesh:
		body_mesh.rotation.x = lerp_angle(body_mesh.rotation.x, targets.get("body_tilt", 0.0), speed)
		body_mesh.position.y = lerp(body_mesh.position.y, _original_body_pos.y + drop, speed)
		var waist_core = body_mesh.get_node_or_null("FrameMesh/WaistCore")
		if waist_core:
			waist_core.rotation.y = lerp_angle(waist_core.rotation.y, targets.get("waist_yaw", 0.0), speed)
			var pitch_j = waist_core.get_node_or_null("WaistPitchJoint")
			if pitch_j:
				pitch_j.rotation.x = lerp_angle(pitch_j.rotation.x, targets.get("waist_pitch", 0.0), speed)
				var roll_j = pitch_j.get_node_or_null("WaistRollJoint")
				if roll_j:
					roll_j.rotation.z = lerp_angle(roll_j.rotation.z, targets.get("waist_roll", 0.0), speed)
			else:
				waist_core.rotation.x = lerp_angle(waist_core.rotation.x, targets.get("waist_pitch", 0.0), speed)
	if head_mesh:
		# Anchor head dynamically to the body's forward collar opening so when
		# the torso tilts forward or drops, the head sits perfectly in the collar
		# recess and never sinks into the cockpit tub.
		var collar_local := MechaRig.HEAD_COLLAR_LOCAL
		var collar_world := body_mesh.position + collar_local.rotated(Vector3.RIGHT, body_mesh.rotation.x) if body_mesh else (_original_head_pos + Vector3(0, drop, 0))
		var head_pos: Vector3 = targets.get("head_position", collar_world)
		head_mesh.position = head_mesh.position.lerp(head_pos, speed)
		var base_pitch: float = body_mesh.rotation.x if body_mesh else 0.0
		head_mesh.rotation.x = lerp_angle(head_mesh.rotation.x, base_pitch + targets.get("head_tilt", targets.get("head_pitch", 0.0)), speed)
		head_mesh.rotation.y = lerp_angle(head_mesh.rotation.y, targets.get("head_yaw", 0.0), speed)

	if arm_left:
		arm_left.rotation.x = lerp_angle(arm_left.rotation.x, targets.get("arm_left", 0.0), speed)
		arm_left.rotation.y = lerp_angle(arm_left.rotation.y, targets.get("arm_left_yaw", 0.0), speed)
		arm_left.rotation.z = lerp_angle(arm_left.rotation.z, targets.get("arm_left_roll", 0.0), speed)
	if arm_right:
		arm_right.rotation.x = lerp_angle(arm_right.rotation.x, targets.get("arm_right", 0.0), speed)
		arm_right.rotation.y = lerp_angle(arm_right.rotation.y, targets.get("arm_right_yaw", 0.0), speed)
		arm_right.rotation.z = lerp_angle(arm_right.rotation.z, targets.get("arm_right_roll", 0.0), speed)
	if forearm_left:
		forearm_left.rotation.x = lerp_angle(forearm_left.rotation.x, targets.get("forearm_left", 0.0), speed)
		forearm_left.rotation.y = lerp_angle(forearm_left.rotation.y, targets.get("forearm_left_yaw", 0.0), speed)
		forearm_left.rotation.z = lerp_angle(forearm_left.rotation.z, targets.get("forearm_left_roll", 0.0), speed)
	if forearm_right:
		forearm_right.rotation.x = lerp_angle(forearm_right.rotation.x, targets.get("forearm_right", 0.0), speed)
		forearm_right.rotation.y = lerp_angle(forearm_right.rotation.y, targets.get("forearm_right_yaw", 0.0), speed)
		forearm_right.rotation.z = lerp_angle(forearm_right.rotation.z, targets.get("forearm_right_roll", 0.0), speed)
	if leg_left:
		leg_left.rotation.x = lerp_angle(leg_left.rotation.x, targets.get("thigh_left", 0.0), speed)
		leg_left.rotation.y = lerp_angle(leg_left.rotation.y, targets.get("thigh_left_yaw", 0.0), speed)
		leg_left.rotation.z = lerp_angle(leg_left.rotation.z, targets.get("thigh_left_roll", 0.0), speed)
		if targets.has("leg_left_drop"):
			leg_left.position.y = lerp(leg_left.position.y, _original_leg_left_pos.y + targets["leg_left_drop"], speed)
	if leg_right:
		leg_right.rotation.x = lerp_angle(leg_right.rotation.x, targets.get("thigh_right", 0.0), speed)
		leg_right.rotation.y = lerp_angle(leg_right.rotation.y, targets.get("thigh_right_yaw", 0.0), speed)
		leg_right.rotation.z = lerp_angle(leg_right.rotation.z, targets.get("thigh_right_roll", 0.0), speed)
		if targets.has("leg_right_drop"):
			leg_right.position.y = lerp(leg_right.position.y, _original_leg_right_pos.y + targets["leg_right_drop"], speed)
	if shin_left:
		shin_left.rotation.x = lerp_angle(shin_left.rotation.x, targets.get("shin_left", 0.0), speed)
		shin_left.rotation.y = lerp_angle(shin_left.rotation.y, targets.get("shin_left_yaw", 0.0), speed)
		shin_left.rotation.z = lerp_angle(shin_left.rotation.z, targets.get("shin_left_roll", 0.0), speed)
	if shin_right:
		shin_right.rotation.x = lerp_angle(shin_right.rotation.x, targets.get("shin_right", 0.0), speed)
		shin_right.rotation.y = lerp_angle(shin_right.rotation.y, targets.get("shin_right_yaw", 0.0), speed)
		shin_right.rotation.z = lerp_angle(shin_right.rotation.z, targets.get("shin_right_roll", 0.0), speed)
# ─── Posture functions ─────────────────────────────────────────────────────

func _update_prejump_charge_posture(delta: float) -> void:
	var js = mecha.get("jump_system")
	var charge_time: float = float(js.get("prejump_charge_time")) if (js and js.get("prejump_charge_time") != null) else 0.0
	var ratio := clampf(charge_time / 0.35, 0.0, 1.0)
	_apply_pose({"drop": -0.12 * ratio}, 12.0 * delta)
# Jump Launch Specs (Thrusters firing, upward launch trajectory):
# 1. Torso pitches slightly back/up (+12 deg) with chest raised
# 2. Head counter-tilts (-12 deg) to lock eyes forward
# 3. Legs thrust backward and extend (thighs -38 deg to -45 deg, knees extended -18 deg to -22 deg)
# 4. Arms trail backward (-20 deg) with forearms bent (+40 deg)
func _update_jump_posture(delta: float) -> void:
	_apply_pose({
		"body_tilt": deg_to_rad(12.0),
		"head_tilt": -deg_to_rad(12.0),
		"drop": 0.15,
		"arm_left": -deg_to_rad(20.0),
		"arm_right": -deg_to_rad(20.0),
		"forearm_left": deg_to_rad(40.0),
		"forearm_right": deg_to_rad(40.0),
		"thigh_left": -deg_to_rad(38.0),
		"thigh_right": -deg_to_rad(45.0),
		"shin_left": -deg_to_rad(18.0),
		"shin_right": -deg_to_rad(22.0),
	}, 12.0 * delta)
# Airborne Fall Specs (Freefall / Descent / Gliding from height):
# 1. Torso pitches forward down (-24 deg) ready for landing impact
# 2. Head counter-tilts (-10 deg net) looking down/ahead at landing zone
# 3. Left Leg flexed forward (+32 deg thigh, -55 deg shin knee flex under hip)
# 4. Right Leg trailing back (-22 deg thigh, -30 deg shin knee flex)
# 5. Organic floating hover sway applied to body position
func _update_airborne_fall_posture(delta: float) -> void:
	var float_sway = sin(air_timer * 4.0) * 0.07
	_apply_pose({
		"body_tilt": -deg_to_rad(24.0),
		"head_tilt": -deg_to_rad(10.0),
		"drop": -0.22 + float_sway,
		"arm_left": -deg_to_rad(15.0),
		"arm_right": deg_to_rad(15.0),
		"forearm_left": deg_to_rad(50.0),
		"forearm_right": deg_to_rad(50.0),
		"thigh_left": deg_to_rad(32.0),
		"thigh_right": -deg_to_rad(22.0),
		"shin_left": -deg_to_rad(55.0),
		"shin_right": -deg_to_rad(30.0),
	}, 8.0 * delta)
# Idle combat stance (standing still, ready to fight):
# Driven by stance_mode:
#   "combat_crouch": Mailes Kenbu athletic crouch (deep knee bend, wide stance, lowered center of gravity)
#   "upright_formal": Standard military parade upright stance
#   "wide_squat": Heavy siege / artillery wide stance
func _update_combat_idle_posture(delta: float) -> void:
	match stance_mode:
		"upright_formal":
			_apply_pose({
				"body_tilt": 0.0,
				"head_tilt": 0.0,
				"drop": 0.0,
				"arm_left": deg_to_rad(8.0),
				"arm_right": deg_to_rad(8.0),
				"forearm_left": deg_to_rad(14.0),
				"forearm_right": deg_to_rad(14.0),
				"thigh_left": 0.0,
				"thigh_right": 0.0,
				"shin_left": 0.0,
				"shin_right": 0.0,
				"leg_left_drop": 0.0,
				"leg_right_drop": 0.0,
			}, 6.0 * delta)
		"wide_squat":
			_apply_pose({
				"body_tilt": -deg_to_rad(3.0),
				"head_tilt": deg_to_rad(3.0),
				"drop": -0.29,
				"arm_left": deg_to_rad(20.0),
				"arm_right": deg_to_rad(20.0),
				"forearm_left": deg_to_rad(45.0),
				"forearm_right": deg_to_rad(45.0),
				"thigh_left": deg_to_rad(32.0),
				"thigh_right": deg_to_rad(32.0),
				"thigh_left_yaw": deg_to_rad(16.0),
				"thigh_right_yaw": -deg_to_rad(16.0),
				"shin_left": -deg_to_rad(32.0),
				"shin_right": -deg_to_rad(32.0),
				"leg_left_drop": 0.0,
				"leg_right_drop": 0.0,
			}, 6.0 * delta)
		_: # "combat_crouch": the hangar shows the same pose. The pelvis finds its own height (_ground_pelvis).
			_apply_pose(MechaStance.pose(MechaStance.COMBAT), 6.0 * delta)

# Kneel pose (pilot out / backup waiting): single-knee proposal kneel —
# LEFT foot forward flat, RIGHT knee down behind. Asymmetric so it reads as
# kneeling (not a symmetric squat/yob): torso drops and bows, head stays
# level, arms hang relaxed.
func _update_kneel_posture(delta: float) -> void:
	_apply_pose({
		"body_tilt": -deg_to_rad(10.0),
		"head_tilt": -deg_to_rad(4.0),
		"drop": KNEEL_BODY_DROP,
		"arm_left": deg_to_rad(10.0),
		"arm_right": deg_to_rad(10.0),
		"forearm_left": deg_to_rad(60.0),
		"forearm_right": deg_to_rad(60.0),
		"thigh_left": KNEEL_THIGH_LEFT,
		"thigh_left_yaw": deg_to_rad(6.0),
		"shin_left": KNEEL_SHIN_LEFT,
		"leg_left_drop": KNEEL_LEG_LEFT_DROP,
		"thigh_right": KNEEL_THIGH_RIGHT,
		"thigh_right_yaw": -deg_to_rad(6.0),
		"shin_right": KNEEL_SHIN_RIGHT,
		"leg_right_drop": KNEEL_LEG_RIGHT_DROP,
	}, 10.0 * delta)
	# Pivot legs: the planted (left) foot stands flat, so its sole, not its toe claw, meets the ground. The
	# pelvis grounding then sets the knee and this foot on the floor.
	if not AttackRigDisplayScript.skinned_sections_of(mecha).has("leg_left") \
			and foot_left != null and leg_left != null and shin_left != null:
		var flat := -(leg_left.rotation.x + shin_left.rotation.x)
		foot_left.rotation.x = lerp_angle(foot_left.rotation.x, flat, 10.0 * delta)


# Kneel pose targets. The drops only shape the pose; the pelvis grounding puts it on the floor.
const KNEEL_BODY_DROP := -0.68
const KNEEL_LEG_LEFT_DROP := -0.40
const KNEEL_LEG_RIGHT_DROP := -0.68
const KNEEL_THIGH_LEFT := 1.4835298641951802 # 85 deg
const KNEEL_SHIN_LEFT := -1.6580627893946132 # -95 deg
const KNEEL_THIGH_RIGHT := 0.3490658503988659 # 20 deg
const KNEEL_SHIN_RIGHT := -2.2689280275926285 # -130 deg


# High-impact dash phase timers (Blender ref: Mech_Dash_HighImpact).
# _dash_t counts up while the dash is held; _dash_end_t counts up after
# release so the stop-overshoot can play out before idle resumes.
var _dash_t: float = 0.0
var _dash_end_t: float = 99.0
var _dash_was: bool = false
# Short-pulse dash (DashSystem, 0.2s) pose flags. While a pulse dash runs it
# owns the body + legs (gait yields, same as the MJ-lean fix); on release the
# shared stop-overshoot plays via _dash_end_t.
var _pulse_dashing: bool = false
var _pulse_was: bool = false
# Roller skate stance: SQUAT style (not deep pitch) with High-Impact phases:
# ANTICIPATION (coil back 0.15s) -> SNAP (slam into squat fast) -> SUSTAIN
# -> OVERSHOOT on release (handled by _update_dash_overshoot_posture).
func _update_roller_dash_posture(delta: float) -> void:
	if mecha == null or mecha.get("is_roller_dashing") == null:
		return
	if not _dash_was:
		_dash_was = true
		_dash_t = 0.0
	_dash_t += delta

	if _dash_t < 0.15:
		# ANTICIPATION: brief coil — torso tips back/up, arms swing forward
		# as the counter-movement before the launch.
		_apply_pose({
			"body_tilt": deg_to_rad(8.0),
			"head_tilt": -deg_to_rad(8.0),
			"drop": -0.15,
			"arm_left": deg_to_rad(28.0),
			"arm_right": deg_to_rad(28.0),
			"forearm_left": deg_to_rad(45.0),
			"forearm_right": deg_to_rad(45.0),
			"thigh_left": deg_to_rad(15.0),
			"thigh_right": deg_to_rad(15.0),
			"shin_left": -deg_to_rad(15.0),
			"shin_right": -deg_to_rad(15.0),
		}, 10.0 * delta)
		return

	# SNAP (t < 0.32): very high lerp speed slams the pose in like the
	# LINEAR snap keys in Blender; SUSTAIN after that eases normally.
	var snap_speed := 24.0 * delta if _dash_t < 0.32 else 12.0 * delta
	# SQUAT (not deep pitch): hips drop straight down, torso stays up with a
	# slight nod, gaze forward. Upper arm runs PARALLEL to the torso axis
	# (same -15 deg pitch, since both hang off the root) + 90 deg elbow, so
	# the forearm points down at the ground in front — never at the sky.
	var target_drop = -0.61
	var target_body_tilt = -deg_to_rad(15.0)
	var target_head_tilt = deg_to_rad(7.0)
	_apply_pose({
		"body_tilt": target_body_tilt,
		"head_tilt": target_head_tilt,
		"drop": target_drop,
		# Head naturally follows the tilted collar opening via collar_world in _apply_pose
		"arm_left": target_body_tilt,
		"arm_right": target_body_tilt,
		"forearm_left": deg_to_rad(90.0),
		"forearm_right": deg_to_rad(90.0),
		"thigh_left": deg_to_rad(35.0),
		"thigh_right": deg_to_rad(35.0),
		"thigh_left_roll": -deg_to_rad(10.0),
		"thigh_right_roll": deg_to_rad(10.0),
		"shin_left": -deg_to_rad(35.0),
		"shin_right": -deg_to_rad(35.0),
		"shin_left_roll": deg_to_rad(5.0),
		"shin_right_roll": -deg_to_rad(5.0),
	}, snap_speed)

	var model = mecha.get_node_or_null("Zenisrev")
	if model:
		model.rotation.x = lerp_angle(model.rotation.x, target_body_tilt, snap_speed)


# Stop-overshoot: on dash release the torso swings PAST neutral upright
# and the arms fling forward (follow-through), then idle catches it.
func _update_dash_overshoot_posture(delta: float) -> void:
	_apply_pose({
		"body_tilt": deg_to_rad(7.0),
		"head_tilt": -deg_to_rad(9.0),
		"drop": -0.09,
		"arm_left": deg_to_rad(35.0),
		"arm_right": deg_to_rad(35.0),
		"forearm_left": deg_to_rad(50.0),
		"forearm_right": deg_to_rad(50.0),
		"thigh_left": deg_to_rad(12.0),
		"thigh_right": deg_to_rad(12.0),
		"shin_left": -deg_to_rad(12.0),
		"shin_right": -deg_to_rad(12.0),
	}, 10.0 * delta)


# Short-pulse dash pose, blended by dash direction (Blender refs:
# Mech_Dash_Fwd / Mech_Dash_Side / Mech_Dash_Back). The 0.2s window needs
# a hard snap, so this lerps at 20/s.
func _update_pulse_dash_posture(delta: float) -> void:
	var ds = mecha.get_node_or_null("DashSystem")
	if ds == null:
		return
	var dir: Vector3 = ds.get("dash_direction")
	if dir.length() < 0.1:
		dir = -mecha.global_transform.basis.z
	var local: Vector3 = mecha.global_transform.basis.inverse() * dir
	var fwd := clampf(-local.z, -1.0, 1.0)
	var side := clampf(local.x, -1.0, 1.0)
	var wf := maxf(fwd, 0.0)
	var wb := maxf(-fwd, 0.0)
	var ws := absf(side)
	var tot := wf + wb + ws
	if tot < 0.05:
		wf = 1.0
		tot = 1.0
	wf /= tot
	wb /= tot
	ws /= tot
	var lead_right := side >= 0.0
	var s := 1.0 if lead_right else -1.0
	# Lead leg plants toward the dash, trail leg pushes; lead arm tucks,
	# trail arm flings out for balance.
	var lead_thigh := 18.0
	var trail_thigh := 12.0
	var lead_roll := 20.0
	var lead_shin := -20.0
	var trail_shin := -35.0
	_apply_pose({
		"body_tilt": deg_to_rad(wf * -25.0 + wb * 10.0 + ws * -10.0),
		"waist_roll": deg_to_rad(-12.0) * s * ws,
		"head_tilt": deg_to_rad(wf * 20.0 + wb * -12.0 + ws * 8.0),
		"head_yaw": deg_to_rad(-20.0) * s * ws,
		"drop": wf * -0.26 + wb * -0.17 + ws * -0.29,
		"arm_left": deg_to_rad(wf * -30.0 + wb * 50.0 + ws * 10.0),
		"arm_right": deg_to_rad(wf * -30.0 + wb * 50.0 + ws * 10.0),
		"arm_left_roll": deg_to_rad(-8.0 if lead_right else -25.0) * ws,
		"arm_right_roll": deg_to_rad(25.0 if lead_right else 8.0) * ws,
		"forearm_left": deg_to_rad(wf * 30.0 + wb * 90.0 + ws * (20.0 if lead_right else 55.0)),
		"forearm_right": deg_to_rad(wf * 30.0 + wb * 90.0 + ws * (55.0 if lead_right else 20.0)),
		"thigh_left": deg_to_rad(wf * 45.0 + wb * 55.0 + ws * (trail_thigh if lead_right else lead_thigh)),
		"thigh_right": deg_to_rad(wf * -40.0 + wb * 10.0 + ws * (lead_thigh if lead_right else trail_thigh)),
		"thigh_left_roll": deg_to_rad(-10.0) + deg_to_rad(-8.0 if lead_right else -lead_roll) * ws,
		"thigh_right_roll": deg_to_rad(10.0) + deg_to_rad(lead_roll if lead_right else 8.0) * ws,
		"shin_left": deg_to_rad(wf * -30.0 + wb * -80.0 + ws * (trail_shin if lead_right else lead_shin)),
		"shin_right": deg_to_rad(wf * -10.0 + wb * -20.0 + ws * (lead_shin if lead_right else trail_shin)),
		"shin_left_roll": deg_to_rad(5.0),
		"shin_right_roll": -deg_to_rad(5.0),
	}, 20.0 * delta)
# Death collapse: the mech goes limp before detonating — torso slumps back and
# drops, head tilts down, arms hang splayed, legs fold under.
func _update_core_breach_posture(delta: float) -> void:
	_apply_pose({
		"body_tilt": deg_to_rad(22.0),
		"head_tilt": -deg_to_rad(35.0),
		"drop": -0.94,
		"arm_left": deg_to_rad(55.0),
		"arm_right": deg_to_rad(55.0),
		"forearm_left": deg_to_rad(25.0),
		"forearm_right": deg_to_rad(25.0),
		"thigh_left": deg_to_rad(60.0),
		"thigh_right": -deg_to_rad(55.0),
		"shin_left": -deg_to_rad(90.0),
		"shin_right": -deg_to_rad(70.0),
		"leg_left_drop": -0.94,
		"leg_right_drop": -0.94,
	}, 7.0 * delta)
func play_landing_impact() -> void:
	landing_impact = 1.0
func _update_recoil(delta: float) -> void:
	if current_recoil > 0.0:
		current_recoil = move_toward(current_recoil, 0.0, recoil_recovery * delta)
		if head_mesh:
			head_mesh.rotation.x = -current_recoil * 0.5

	if landing_impact > 0.0:
		landing_impact = move_toward(landing_impact, 0.0, 4.5 * delta)
		if body_mesh:
			body_mesh.position.y = lerp(body_mesh.position.y, _original_body_pos.y - landing_impact * 0.36, 12.0 * delta)
		if leg_left and leg_right:
			leg_left.rotation.x = lerp_angle(leg_left.rotation.x, deg_to_rad(22.0) * landing_impact, 12.0 * delta)
			leg_right.rotation.x = lerp_angle(leg_right.rotation.x, deg_to_rad(22.0) * landing_impact, 12.0 * delta)
# ─── Gun-arm aiming pose ───────────────────────────────────────────────────
# While a hand is FIRING a ranged weapon (or the mech holds the aim stance),
# that arm straightens and pitches so the gun physically points at
# MechaCombat.current_aim_point — the same point projectiles are aimed at.
#
# The weapon mounts sit rotated -80° about X inside the forearm, so a LEVEL
# barrel needs arm + forearm rotations summing to 80° (the idle guard's
# 25° + 55° hits exactly that). Aiming adds the pitch to the target on top:
#   total = 80° + aim_pitch   (split 72% upper arm / 28% forearm)
var _aim_raise: float = 0.0
const AIM_RAISE_SPEED: float = 14.0
const AIM_LEVEL_TOTAL_DEG: float = 80.0
const AIM_ARM_SHARE: float = 0.72

# Weapon handling layer weights (per hand, smoothed like the aim raise).
var _handling_l: float = 0.0
var _handling_r: float = 0.0
const HANDLING_BLEND_SPEED: float = 6.0


## Weapon handling layer: armed hands hold their handling pose instead of
## performing the empty-hand locomotion swing. Runs after base locomotion and
## before aim/shield/action overlays. Empty hands are never masked (swing
## preserved); an active melee swing eases handling to zero because the
## action animator (applied later) owns the arms for the swing duration.
func _update_weapon_handling(delta: float) -> void:
	var wm = _grip_source() if mecha else null
	if wm == null:
		_handling_l = move_toward(_handling_l, 0.0, HANDLING_BLEND_SPEED * delta)
		_handling_r = move_toward(_handling_r, 0.0, HANDLING_BLEND_SPEED * delta)
		return
	var both: bool = wm.is_two_hand_gripped_hand("left") or wm.is_two_hand_gripped_hand("right")
	_apply_handling(delta, wm.get("left_hand"), wm.get("right_hand"), not both)


## Handling core with explicit weapons (unit-testable without a manager). `one_hand`: each arm is strong
## enough for its own weapon, so a gun never borrows the empty arm; that arm keeps its base motion.
func _apply_handling(delta: float, wl, wr, one_hand: bool = false) -> void:
	var want_l := 0.0
	var want_r := 0.0
	var handling := {"pose": {}, "mask": []}
	if not (action_animator != null and action_animator.is_melee_active()):
		var sl := WeaponPart.HoldStance.AUTO
		var sr := WeaponPart.HoldStance.AUTO
		if wl != null:
			sl = WeaponVisualFactory.get_effective_hold_stance(wl)
		if wr != null:
			sr = WeaponVisualFactory.get_effective_hold_stance(wr)
		handling = MechaWeaponLayer.handling_for_stances(sl, sr)
		if one_hand:
			handling["mask"] = MechaWeaponLayer.one_hand_mask(handling["mask"], sl, sr)
		var m: Array = handling["mask"]
		if m.has("arm_left") or m.has("forearm_left"):
			want_l = 1.0
		if m.has("arm_right") or m.has("forearm_right"):
			want_r = 1.0
	_handling_l = move_toward(_handling_l, want_l, HANDLING_BLEND_SPEED * delta)
	_handling_r = move_toward(_handling_r, want_r, HANDLING_BLEND_SPEED * delta)
	if _handling_l <= 0.001 and _handling_r <= 0.001:
		return
	var joints := _build_joints_dict()
	var pose: Dictionary = handling["pose"]
	# Per-hand masks keep transitions independent: a lowering left arm never
	# drags the still-raised right arm (no hidden last-writer coupling).
	var mask_l: Array = []
	var mask_r: Array = []
	for k in (handling["mask"] as Array):
		if str(k).ends_with("left"):
			mask_l.append(k)
		else:
			mask_r.append(k)
	MechaWeaponLayer.apply_layer(joints, pose, mask_l, _handling_l)
	MechaWeaponLayer.apply_layer(joints, pose, mask_r, _handling_r)


func _update_aim_arms(delta: float) -> void:
	var wm = _grip_source()
	if wm == null:
		_aim_raise = move_toward(_aim_raise, 0.0, AIM_RAISE_SPEED * delta)
		return

	var left_ranged := _hand_is_ranged_gun(wm, "left")
	var right_ranged := _hand_is_ranged_gun(wm, "right")
	var firing_left := bool(wm.get("fire_left_holding"))
	var firing_right := bool(wm.get("fire_right_holding"))
	var aiming_stance := false
	var combat = mecha.get_node_or_null("MechaCombat")
	if combat:
		aiming_stance = bool(combat.get("is_aiming"))

	# A two-hand gripped weapon raises BOTH arms as one braced unit.
	var grip_left := false
	var grip_right := false
	if wm.has_method("is_two_hand_gripped_hand"):
		grip_left = left_ranged and wm.is_two_hand_gripped_hand("left")
		grip_right = right_ranged and wm.is_two_hand_gripped_hand("right")

	var want_left := left_ranged and (firing_left or grip_right or aiming_stance or grip_left)
	var want_right := right_ranged and (firing_right or grip_left or aiming_stance or grip_right)

	_aim_raise = move_toward(_aim_raise, 1.0 if (want_left or want_right) else 0.0,
		AIM_RAISE_SPEED * delta)
	if _aim_raise <= 0.001:
		return

	var pitch_deg := _current_aim_pitch_deg()
	var total_deg := clampf(AIM_LEVEL_TOTAL_DEG + pitch_deg, 15.0, 150.0)
	var arm_target := deg_to_rad(total_deg * AIM_ARM_SHARE)
	var forearm_target := deg_to_rad(total_deg * (1.0 - AIM_ARM_SHARE))
	var blend := _aim_raise

	if want_left and arm_left and forearm_left:
		arm_left.rotation.x = lerp_angle(arm_left.rotation.x, arm_target, blend)
		arm_left.rotation.y = lerp_angle(arm_left.rotation.y, 0.0, blend)
		arm_left.rotation.z = lerp_angle(arm_left.rotation.z, 0.0, blend)
		forearm_left.rotation.x = lerp_angle(forearm_left.rotation.x, forearm_target, blend)
		forearm_left.rotation.y = lerp_angle(forearm_left.rotation.y, 0.0, blend)
		forearm_left.rotation.z = lerp_angle(forearm_left.rotation.z, 0.0, blend)
	if want_right and arm_right and forearm_right:
		arm_right.rotation.x = lerp_angle(arm_right.rotation.x, arm_target, blend)
		arm_right.rotation.y = lerp_angle(arm_right.rotation.y, 0.0, blend)
		arm_right.rotation.z = lerp_angle(arm_right.rotation.z, 0.0, blend)
		forearm_right.rotation.x = lerp_angle(forearm_right.rotation.x, forearm_target, blend)
		forearm_right.rotation.y = lerp_angle(forearm_right.rotation.y, 0.0, blend)
		forearm_right.rotation.z = lerp_angle(forearm_right.rotation.z, 0.0, blend)


# True when the given hand holds a RANGED weapon on an intact arm — melee
# weapons keep their swing poses, shields keep the guard raise.
func _hand_is_ranged_gun(wm: Object, hand: String) -> bool:
	if wm.has_method("_hand_usable") and not wm._hand_usable(hand):
		return false
	var w = wm.get("left_hand" if hand == "left" else "right_hand")
	if w == null:
		return false
	return w.weapon_type != WeaponPart.WeaponType.MELEE \
		and w.weapon_type != WeaponPart.WeaponType.SHIELD


# Vertical angle (deg, +up) from the raised shoulder toward the aim point.
func _current_aim_pitch_deg() -> float:
	var combat = mecha.get_node_or_null("MechaCombat")
	var aim_point := Vector3.ZERO
	if combat != null and "current_aim_point" in combat:
		aim_point = combat.current_aim_point
	elif combat == null:
		var grip = _grip_source()
		if grip is MechHands:
			aim_point = grip.aim_point
	if aim_point == Vector3.ZERO:
		return 0.0
	var origin_ref := arm_right if arm_right != null else arm_left
	var origin: Vector3
	if origin_ref != null and origin_ref.is_inside_tree():
		origin = origin_ref.global_position
	else:
		origin = mecha.global_position + Vector3(0, 1.4, 0)
	var to := aim_point - origin
	var horizontal := sqrt(to.x * to.x + to.z * to.z)
	return rad_to_deg(atan2(to.y, maxf(horizontal, 0.05)))


# Raised-shield guard pose. When a hand is actively holding its shield plate
# up, that arm lifts in front of the torso (upper arm swung forward, elbow
# bent hard) so the plate reads as being interposed between the mech and the
# attacker.
var _shield_raise: float = 0.0
const SHIELD_RAISE_SPEED: float = 9.0

func _update_shield_arm(delta: float) -> void:
	var shield_up := false
	var shield_hand := ""

	var wm = mecha.get_node_or_null("WeaponManager")
	if wm and wm.has_method("is_shield_active") and wm.has_method("get_shield_hand"):
		shield_up = wm.is_shield_active()
		shield_hand = wm.get_shield_hand()
	elif mecha.has_method("is_shield_active"):
		# Enemy shield mechs: state is on the body, plate always on the left.
		shield_up = mecha.is_shield_active()
		shield_hand = "left"

	_shield_raise = move_toward(_shield_raise, 1.0 if shield_up else 0.0, SHIELD_RAISE_SPEED * delta)
	if _shield_raise <= 0.001:
		return

	var target_arm := deg_to_rad(70.0)
	var target_forearm := deg_to_rad(100.0)
	var blend := _shield_raise

	if shield_hand == "left":
		if arm_left:
			arm_left.rotation.x = lerp_angle(arm_left.rotation.x, target_arm, blend)
		if forearm_left:
			forearm_left.rotation.x = lerp_angle(forearm_left.rotation.x, target_forearm, blend)
	elif shield_hand == "right":
		if arm_right:
			arm_right.rotation.x = lerp_angle(arm_right.rotation.x, target_arm, blend)
		if forearm_right:
			forearm_right.rotation.x = lerp_angle(forearm_right.rotation.x, target_forearm, blend)
# FBX generic rigs (Mech_00) have splayed shoot poses. After the clip has
# updated the skeleton, force the arm bones to point forward so the barrel
# aligns with current_aim_point — same as procedural.
func _fix_fbx_skeleton_aim() -> void:
	if mecha == null:
		return
	var skeletons: Array[Node] = []
	_find_skeletons_recursive(mecha, skeletons)
	for skel_node in skeletons:
		var skel := skel_node as Skeleton3D
		if skel == null:
			continue
		# Skip the main Rig (it has Bone_Head etc, already handled by procedural)
		if skel.name == "Rig":
			continue
		for i in range(skel.get_bone_count()):
			var bname: String = skel.get_bone_name(i)
			var lname: String = bname.to_lower()
			# Find arm bones: Mech_00 uses Base_*_Arm, Core_ShoulderJoint, or generic UpperArm/LowerArm
			var is_upper := lname.contains("upperarm") or lname.contains("shoulder") or (lname.contains("arm") and not lname.contains("lower") and not lname.contains("forearm") and not lname.contains("hand"))
			var is_lower := lname.contains("lowerarm") or lname.contains("forearm") or lname.contains("elbow")
			if not is_upper and not is_lower:
				continue
			# Only fix when aiming/shooting (same condition as procedural)
			var wm = mecha.get_node_or_null("WeaponManager")
			var should_aim: bool = false
			if wm:
				var left_ranged := _hand_is_ranged_gun(wm, "left")
				var right_ranged := _hand_is_ranged_gun(wm, "right")
				should_aim = left_ranged or right_ranged
			if not should_aim:
				continue
			var is_left: bool = lname.contains("left") or lname.contains("_l") or lname.contains("l_")
			# Forward aim: upper arm ~57deg, lower ~22deg on top of clip (lerp 0.6)
			var target_upper := deg_to_rad(57.0) if not is_left else deg_to_rad(57.0)
			var target_lower := deg_to_rad(22.0)
			var cur := skel.get_bone_pose_rotation(i)
			var target := Quaternion.from_euler(Vector3(target_upper if is_upper else target_lower, 0, 0))
			skel.set_bone_pose_rotation(i, cur.slerp(target, 0.7))

func _find_skeletons_recursive(node: Node, out: Array[Node]) -> void:
	for child in node.get_children():
		if child is Skeleton3D:
			out.append(child)
		_find_skeletons_recursive(child, out)

# Builds a joints dictionary from the cached node refs for passing to
# MechaWalkingSystem and MechaActionAnimator helpers.
func _build_joints_dict() -> Dictionary:
	var j: Dictionary = {}
	j["head"] = head_mesh
	j["head_mesh"] = head_mesh
	j["body"] = body_mesh
	j["body_mesh"] = body_mesh
	j["arm_left"] = arm_left
	j["arm_right"] = arm_right
	j["forearm_left"] = forearm_left
	j["forearm_right"] = forearm_right
	j["leg_left"] = leg_left
	j["leg_right"] = leg_right
	j["shin_left"] = shin_left if shin_left else leg_left
	j["shin_right"] = shin_right if shin_right else leg_right
	# Foot pivots are owned by FootIK (terrain alignment); exposed here so
	# action/gait helpers can read them without rotating them.
	j["foot_left"] = foot_left
	j["foot_right"] = foot_right
	j["original_body_pos"] = _original_body_pos
	j["original_head_pos"] = _original_head_pos
	j["original_leg_left_pos"] = _original_leg_left_pos
	j["original_leg_right_pos"] = _original_leg_right_pos
	return j
func _update_bob(delta: float) -> void:
	var joints := _build_joints_dict()
	var bob := _walk.update_bob(delta, mecha, joints, bob_amount, FrameVariantResolver.head_collar_for(mecha))
	var is_skating = mecha.get("is_roller_dashing") == true
	if not _walk.is_moving and not is_skating:
		# Standing still: settle into the ready-to-fight idle stance (bent knees,
		# forward lean, raised guard arms) instead of a stiff straight pose.
		_update_combat_idle_posture(delta)
func _update_legs(delta: float) -> void:
	# The procedural gait only owns the legs while actually striding. When
	# standing still (or airborne / kneeling / breaching) the base posture
	# (combat idle, jump, fall, kneel, breach) owns them — letting the gait
	# ease the legs to neutral here fought the crouch every frame, leaving
	# straight legs under a hunched torso (the "MJ lean" with tiptoe feet).
	# A pulse dash also owns the legs for its lunge.
	if not _walk.is_moving or _pulse_dashing:
		return
	var joints := _build_joints_dict()
	_walk.update_legs(delta, mecha, joints, FrameVariantResolver.lift_scale_for(mecha))

func _lerp_to_original(delta: float) -> void:
	var speed = 5.0 * delta
	if body_mesh:
		body_mesh.position.y = lerp(body_mesh.position.y, _original_body_pos.y, speed)
		body_mesh.rotation = body_mesh.rotation.lerp(Vector3.ZERO, speed)
	if head_mesh:
		head_mesh.position = head_mesh.position.lerp(_original_head_pos, speed)
		head_mesh.rotation = head_mesh.rotation.lerp(Vector3.ZERO, speed)
	if arm_left:
		arm_left.position = arm_left.position.lerp(_original_arm_left_pos, speed)
		arm_left.rotation = arm_left.rotation.lerp(Vector3.ZERO, speed)
	if arm_right:
		arm_right.position = arm_right.position.lerp(_original_arm_right_pos, speed)
		arm_right.rotation = arm_right.rotation.lerp(Vector3.ZERO, speed)
	if forearm_left:
		forearm_left.rotation = forearm_left.rotation.lerp(Vector3.ZERO, speed)
	if forearm_right:
		forearm_right.rotation = forearm_right.rotation.lerp(Vector3.ZERO, speed)
	if leg_left:
		leg_left.rotation = leg_left.rotation.lerp(Vector3.ZERO, speed)
	if leg_right:
		leg_right.rotation = leg_right.rotation.lerp(Vector3.ZERO, speed)
	if shin_left:
		shin_left.rotation = shin_left.rotation.lerp(Vector3.ZERO, speed)
	if shin_right:
		shin_right.rotation = shin_right.rotation.lerp(Vector3.ZERO, speed)
func play_recoil() -> void:
	current_recoil = recoil_amount


## Action pose for this frame. During a Mech_Attack swing the skinned innerframe model carries the
## pose and the armor/frame sockets are hidden; otherwise the pivot pose is written as before.
var _display_carries_pose: bool = false

func _apply_action_pose(joints: Dictionary, is_stationary: bool) -> void:
	if action_animator == null:
		return
	# While the skinned display carries the swing, the pivot pose is not needed on screen.
	if _display_carries_pose:
		return
	action_animator.apply_to_joints(joints, 1.0, is_stationary)


## Single owner of attack-display visibility, run once per physics frame after the pose. While a
## Mech_Attack swing plays, the skinned display shows the pose and the armor/frame sockets are
## hidden; otherwise the display is hidden and the sockets are visible. Idempotent, so a branch that
## skipped the pose can never leave the sockets hidden.
func _sync_attack_visuals() -> void:
	var clip_on := false
	if action_animator != null and attack_display != null and action_animator.clip_attack_active():
		clip_on = attack_display.show_clip(action_animator.current_anim_name, action_animator.anim_time)
	if _sync_skinned_frame(clip_on):
		return
	# No section is skinned: the pivots draw every section, so they carry the swing themselves (the
	# action animator retargets the same clip onto them). The skinned model never stands in for them.
	if attack_display != null:
		attack_display.hide_rig()
	_set_sockets_visible(true)
	_display_carries_pose = false


## Draws the frame once without running the animation, for a mech whose processing is off (the
## training room freezes the mech in UI mode, so _physics_process never syncs it): a skinned frame
## still shows its model with the armour on its bones, a pivot frame shows its sockets. Same sync
## as every physics frame, called from outside; idempotent.
func refresh_frozen_frame() -> void:
	if attack_display == null or not is_instance_valid(attack_display) or not attack_display.is_inside_tree():
		return
	_sync_attack_visuals()


## Skinned frame (FrameVariantData.skinned_model_by_frame_type): the skinned model is this mech's
## frame for good, not only during a swing. Outside a clip it mirrors the pivot pose; the pivot
## frame meshes stay hidden, the pivot armour and weapons ride the model's bones, lost sections are
## hidden on it. Returns false (and undoes the mount/armour follow once) when this mech is not on a
## skinned frame.
@export var skinned_frame_enabled: bool = true
var _skin_mode: bool = false

func _sync_skinned_frame(clip_on: bool) -> bool:
	if attack_display == null or mecha == null:
		return false
	if not skinned_frame_enabled:
		if _skin_mode:
			_skin_mode = false
			attack_display.release_mounts(mecha)
			attack_display.release_armor(mecha)
		return false
	# A kneel or a core breach owns the pose: a swing still playing must not carry the frames then.
	var clip_owns := clip_on and not is_kneeling and not is_core_breach
	_skin_mode = attack_display.sync_skinned_frame(mecha, _build_joints_dict(), clip_owns)
	if not _skin_mode:
		return false
	_set_sockets_visible(true)
	# The model carries the swing alone only when it draws every section; pivot-drawn sections (another
	# frame type) still need the clip pose on their pivots.
	var all_skinned: bool = AttackRigDisplayScript.skinned_sections_of(mecha).size() >= AttackRigDisplayScript.ALL_SECTIONS.size()
	_display_carries_pose = clip_on and all_skinned
	return true


## Armor/frame sockets of the mech. Hiding a socket hides its plates and frame, nothing else.
const POSE_SOCKETS: Array = ["Head", "Body", "ArmLeft", "ArmRight", "LegLeft", "LegRight"]

func _set_sockets_visible(on: bool) -> void:
	if mecha == null:
		return
	for socket_name in POSE_SOCKETS:
		var node := mecha.get_node_or_null(socket_name) as Node3D
		if node != null and node.visible != on:
			node.visible = on
