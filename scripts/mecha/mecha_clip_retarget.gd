extends Node
class_name MechaClipRetarget
## Drives the modular Node3D pivots (Head/Body/Arm*/Leg*) from an external
## clip instead of the procedural pose, so armor destruction keeps working:
## destroying a limb hides its meshes, the pivots (and the clip) carry on.
##
## Source: scenes/mecha/animations/innerframe_run_cycle_clean.glb — a
## full-body inner-frame rig already at game scale (head ~4.28m) with
## MechaRig bone names. Instantiated hidden (meshes freed), its
## AnimationPlayer stepped manually so sampling is deterministic.
##
## Transfer is kinematic: per frame each segment's swing is measured
## in skeleton space against its own rest pose, then written rest-relative
## onto the matching pivot. Torso transfers pitch, yaw twist, and roll bank.
## Arms transfer 3D diagonal pump (quaternion shortest arc between segment vectors).
## Legs transfer sagittal pitch with FootIK/strafe alignment.
## Hip bob translation transfers onto the body pivot.

const CLIP_SOURCES := {
	MechaRig.CLIP_RUN: "res://scenes/mecha/animations/innerframe_run_cycle_clean.glb",
	MechaRig.CLIP_AI_RUN: "res://scenes/mecha/animations/ai_mech_run.glb",
	MechaRig.CLIP_AF_JOG: "res://scenes/mecha/animations/af_jog_fwd.glb",
}

const CLIP_ALIASES := {
	MechaRig.CLIP_RUN: "RunCycle",
}

## Melee attack clips: one GLB skin (same 85-joint innerframe skeleton as the run) carrying
## the six Mech_Attack* animations, retargeted from the ARP source in Blender. Unlike the run,
## attacks are NOT looped: MechaActionAnimator owns their timing and drives them through
## sample_clip_at(), so strike and completion events stay in one place.
const ATTACK_SOURCE := "res://scenes/mecha/animations/innerframe_attack_clips.glb"
const ATTACK_CLIPS: Array = [
	"Mech_Attack1_L", "Mech_Attack1_R",
	"Mech_Attack2_L", "Mech_Attack2_R",
	"Mech_Attack3_L", "Mech_Attack3_R",
	# ActionForge one-handed sword takes baked onto this skeleton (tools/bake_actionforge_attack.py).
	"Mech_AttackSword", "Mech_AttackSwordCombo",
	# Left-hand mirrors of the two sword clips (tools/mirror_attack_clips.py).
	"Mech_AttackSwordL", "Mech_AttackSwordComboL",
]

# The run clip's ground speed, measured from the baked cycle itself:
# stride x cadence-per-unit-rate. Rebaked clip (grounded stride ~4.85m,
# cadence/rate ~1.75): rate = h_speed / 8.5 holds sync ~= 1.0 through cruise.
# MAX_RATE 1.0 caps cadence deliberately (a heavy frame paddling faster reads
# worse than mild slide at absolute max); sub-cap travel stays synchronized.
const NATURAL_SPEED := 10.625
const MIN_RATE := 0.2
const MAX_RATE := 1.0

static func rate_for_speed(h_speed: float) -> float:
	return rate_for_variant(h_speed, NATURAL_SPEED)


## Variant-aware cadence rate (FrameVariantData locomotion natural_speed via
## FrameVariantResolver.natural_speed_for). Standard passes 8.5: identical.
static func rate_for_variant(h_speed: float, natural_speed: float) -> float:
	var n := maxf(natural_speed, 0.01)
	return clampf(h_speed / n, MIN_RATE, MAX_RATE)

# Extra bones present in the clean clip (beyond the 16-bone game convention).
const TOE_L := "Bone_Toe_L"
const TOE_R := "Bone_Toe_R"

# bone -> pivot-key (keys match MechaWalkingSystem.build_joints / _build_joints_dict)
const SWING_JOINTS: Dictionary = {
	MechaRig.BONE_UPPER_ARM_L: "arm_left",
	MechaRig.BONE_UPPER_ARM_R: "arm_right",
	MechaRig.BONE_THIGH_L: "leg_left",
	MechaRig.BONE_THIGH_R: "leg_right",
	MechaRig.BONE_TORSO: "body",
	MechaRig.BONE_HEAD: "head",
}
# (proximal_bone, distal_bone) -> pivot-key for hinge flexion (elbow/knee/ankle)
const HINGE_JOINTS: Dictionary = {
	"forearm_left": [MechaRig.BONE_UPPER_ARM_L, MechaRig.BONE_LOWER_ARM_L],
	"forearm_right": [MechaRig.BONE_UPPER_ARM_R, MechaRig.BONE_LOWER_ARM_R],
	"shin_left": [MechaRig.BONE_THIGH_L, MechaRig.BONE_SHIN_L],
	"shin_right": [MechaRig.BONE_THIGH_R, MechaRig.BONE_SHIN_R],
	"foot_left": [MechaRig.BONE_SHIN_L, MechaRig.BONE_FOOT_L],
	"foot_right": [MechaRig.BONE_SHIN_R, MechaRig.BONE_FOOT_R],
}
# Stride emphasis: the 2.3m legs top out near a 2.9m stride, which reads
# as shuffling at 6-7 m/s cruise. A mild swing boost lengthens each step so
# cadence can stay lower; clamps keep knees from hyperextending and feet
# near the ground (no IK runs under the clip to fix them).
# Body pitch runs 30% high (less face-down): the baked crouch aims the
# chest at the ground, so the torso swing is scaled back toward upright.
# Scaling (not offsetting) keeps it bounded and wrap-safe.
const BODY_PITCH_SCALE := 0.7
const THIGH_BOOST := 1.15
const THIGH_MAX := 1.40 # ~80 deg
# Melee attack clips (Mech_Attack*) use wider limits: the source swings the thigh ~87 deg at the
# strike, which the run limit clipped flat. The torso and twist limits keep the attack within the
# ranges the rig was designed for (R24: yaw ~21.5 deg, roll ~7.5 deg); the run keeps its own values.
const ATTACK_THIGH_MAX := 1.6 # ~92 deg
const ATTACK_TORSO_PITCH_MAX := 0.8 # ~46 deg
const ATTACK_TORSO_TWIST_MAX := 0.25 # ~14 deg (yaw and roll)
const SHIN_BOOST := 1.1
const SHIN_MIN := -2.18 # ~-125 deg
# Ankle clamp: the baked clip carries a strongly asymmetric right foot
# (measured runtime pivots: R min -2.28 rad vs L min -0.81). Past ~-63 deg
# the foot folds unrealistically, so bound the hinge output; the left foot's
# whole natural range sits inside the clamp and is untouched.
const FOOT_MIN := -1.1 # ~-63 deg
const FOOT_MAX := 0.9 # ~+52 deg
# Segment endpoints for swing measurement (bone -> its distal joint bone).
const SEGMENT_CHILD: Dictionary = {
	MechaRig.BONE_UPPER_ARM_L: MechaRig.BONE_LOWER_ARM_L,
	MechaRig.BONE_UPPER_ARM_R: MechaRig.BONE_LOWER_ARM_R,
	MechaRig.BONE_THIGH_L: MechaRig.BONE_SHIN_L,
	MechaRig.BONE_THIGH_R: MechaRig.BONE_SHIN_R,
	MechaRig.BONE_TORSO: MechaRig.BONE_NECK,
	MechaRig.BONE_HEAD: MechaRig.BONE_HEAD, # head has no child: pitch from its own local pose
}

var skeleton: Skeleton3D = null
var player: AnimationPlayer = null
var active_clip: String = ""
var _sources: Dictionary = {}
# Transfer-baked JSON locomotion (pivot space, no skeleton sampling).
# Keyed by clip name; _json_active selects one instead of a GLB source.
var _json_clips: Dictionary = {}
var _json_active: String = ""
const SPRINT_JSON_PATH := "res://tools/kimodo/samples/valkren_sprint_run.json"
var _bone_cache: Dictionary = {}
var _rest_pitch: Dictionary = {}
var _rest_flex: Dictionary = {}
var _rest_hip_y: float = 0.0
var _orig_body_y: float = 0.0
var _body_seeded: bool = false
# Rest position of each arm pivot, captured before the first attack moves it.
var _pivot_rest: Dictionary = {}


func _ready() -> void:
	for clip_name in CLIP_SOURCES:
		_build_source(clip_name, String(CLIP_SOURCES[clip_name]))
	if _sources.has(MechaRig.CLIP_RUN):
		_use_source(MechaRig.CLIP_RUN)
	_build_attack_sources()
	register_json_clip(MechaRig.CLIP_SPRINT_KIMODO, SPRINT_JSON_PATH)


## One instance of the attack GLB serves every attack clip: the skeleton is shared and each
## clip is a separate animation on the same AnimationPlayer. Non-looping, manual stepping.
func _build_attack_sources() -> void:
	if not ResourceLoader.exists(ATTACK_SOURCE):
		return
	var packed: PackedScene = load(ATTACK_SOURCE)
	if packed == null or not packed.can_instantiate():
		return
	var inst: Node = packed.instantiate()
	add_child(inst)
	_free_meshes(inst)
	var skel := _find_skeleton(inst)
	var pl := _find_player(inst)
	if skel == null or pl == null:
		inst.queue_free()
		return
	pl.playback_process_mode = AnimationPlayer.ANIMATION_PROCESS_MANUAL
	for clip_name in ATTACK_CLIPS:
		if not pl.has_animation(clip_name):
			continue
		pl.get_animation(clip_name).loop_mode = Animation.LOOP_NONE
		_sources[clip_name] = {"skeleton": skel, "player": pl, "anim_name": clip_name}


## Pose for an attack clip at an explicit clip time, written onto the pivots like advance_and_apply.
## Switches the active source if needed and remembers where the run left off. Returns false when
## the clip is unknown, so the caller can keep its procedural fallback.
func sample_clip_at(clip_name: String, t: float, joints: Dictionary, body_base_y: float) -> bool:
	if not _sources.has(clip_name) or _json_clips.has(clip_name):
		return false
	if active_clip != clip_name:
		_use_source(clip_name)
	if player == null:
		return false
	player.seek(clampf(t, 0.0, player.current_animation_length), true)
	_apply_pose(joints, body_base_y)
	return true


## Remembers the playback position of the source we are leaving, so the run resumes where it was.
func _store_position() -> void:
	if active_clip == "" or player == null or not _sources.has(active_clip):
		return
	_sources[active_clip]["pos"] = player.current_animation_position


## Registers a transfer-baked JSON clip (MechaJsonClip). No-ops when the
## file is missing or invalid. Returns true when the clip is playable.
func register_json_clip(clip_name: String, path: String) -> bool:
	var clip := MechaJsonClip.load_file(path)
	if not clip.is_loaded():
		return false
	_json_clips[clip_name] = clip
	return true


func _build_source(clip_name: String, path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var packed: PackedScene = load(path)
	if packed == null or not packed.can_instantiate():
		return
	var inst: Node = packed.instantiate()
	add_child(inst)
	# Hidden pose source: meshes are never rendered, only the skeleton moves.
	_free_meshes(inst)
	var skel := _find_skeleton(inst)
	var pl := _find_player(inst)
	if skel == null or pl == null:
		inst.queue_free()
		return
	var source_anim_name := clip_name
	if not pl.has_animation(source_anim_name):
		var alias: String = String(CLIP_ALIASES.get(clip_name, ""))
		if alias != "" and pl.has_animation(alias):
			source_anim_name = alias
		else:
			inst.queue_free()
			return
	var anim: Animation = pl.get_animation(source_anim_name)
	anim.loop_mode = Animation.LOOP_LINEAR
	pl.playback_process_mode = AnimationPlayer.ANIMATION_PROCESS_MANUAL
	_sources[clip_name] = {"skeleton": skel, "player": pl, "anim_name": source_anim_name}
	if active_clip == "":
		_use_source(clip_name)


func _use_source(clip_name: String) -> void:
	var src: Dictionary = _sources.get(clip_name, {})
	if src.is_empty():
		return
	if active_clip != clip_name:
		_store_position()
	skeleton = src["skeleton"]
	player = src["player"]
	active_clip = clip_name
	_bone_cache.clear()
	_cache_rest()
	var anim_name: String = src.get("anim_name", clip_name)
	player.play(anim_name)
	var resume: float = float(src.get("pos", -1.0))
	if resume >= 0.0:
		player.seek(clampf(resume, 0.0, player.current_animation_length), true)
	else:
		player.seek(randf() * player.current_animation_length, true)


func has_clip(clip_name: String) -> bool:
	return _sources.has(clip_name) or _json_clips.has(clip_name)


func get_source_animation_name(clip_name: String) -> String:
	return String(_sources.get(clip_name, {}).get("anim_name", ""))


# Phase clock of the run loop (six marks per loop, three per foot). It only drives the
# strafe overlay's stride phase; it is NOT the footstep audio. Audio uses CONTACT_FRACS.
const STEP_FRACS := [0.02, 0.19, 0.33, 0.55, 0.64, 0.86]
const STEP_RIGHT := [true, false, true, false, true, false]
# Real ground contacts of the run loop: the deepest planted-foot point per side in the
# 1.25 s clip (one per foot per loop). Footstep audio plays exactly these.
const CONTACT_FRACS := [0.3038, 0.7805]
const CONTACT_RIGHT := [false, true]
var _last_step_pos: float = 0.0
var _last_contact_pos: float = 0.0
func poll_step_events() -> Array:
	if _json_active != "" and _json_clips.has(_json_active):
		return (_json_clips[_json_active] as MechaJsonClip).poll_step_events()
	return _poll_table(STEP_FRACS, STEP_RIGHT, "_last_step_pos")


## Footstep audio touchdowns for this frame. `step_events` is what poll_step_events() just
## returned: JSON clips already report true stance-edge contacts, so they pass through
## (polled once, not twice); GLB clips poll the measured CONTACT_FRACS instead.
func poll_touchdown_events(step_events: Array) -> Array:
	if _json_active != "" and _json_clips.has(_json_active):
		return step_events
	return _poll_table(CONTACT_FRACS, CONTACT_RIGHT, "_last_contact_pos")


func _poll_table(fracs: Array, rights: Array, last_key: String) -> Array:
	var out: Array = []
	if player == null:
		return out
	var length: float = player.current_animation_length
	if length <= 0.001:
		return out
	var pos: float = player.current_animation_position / length
	var old: float = float(get(last_key))
	set(last_key, pos)
	if pos < old:
		_collect_crossed(fracs, rights, old, 1.0, out)
		_collect_crossed(fracs, rights, 0.0, pos, out)
	else:
		_collect_crossed(fracs, rights, old, pos, out)
	return out


func _collect_crossed(fracs: Array, rights: Array, a: float, b: float, out: Array) -> void:
	for i in range(fracs.size()):
		var f: float = fracs[i]
		if f > a and f <= b:
			out.append(rights[i])


## Liftoff edges from the active JSON clip (true = right foot). GLB
## sources carry no lift channel and always return empty.
func poll_lift_events() -> Array:
	if _json_active != "" and _json_clips.has(_json_active):
		return (_json_clips[_json_active] as MechaJsonClip).poll_lift_events()
	return []


func play_clip(clip_name: String) -> void:
	if not has_clip(clip_name):
		return
	if _json_clips.has(clip_name):
		_json_active = clip_name
		active_clip = clip_name
		return
	_json_active = ""
	if active_clip != clip_name:
		_use_source(clip_name)


## Steps the clip and writes the pose onto the pivots. `joints` uses the
## _build_joints_dict keys (arm_left, shin_right, body, ...). `body_base_y`
## is the pivot's procedural rest height so the hip bob adds on top.
func advance_and_apply(delta: float, joints: Dictionary, body_base_y: float) -> void:
	if _json_active != "" and _json_clips.has(_json_active):
		var clip: MechaJsonClip = _json_clips[_json_active]
		clip.advance(delta)
		clip.apply_to_joints(joints, {
			"body_y": body_base_y,
			"leg_l_y": (joints.get("original_leg_left_pos", Vector3.ZERO) as Vector3).y,
			"leg_r_y": (joints.get("original_leg_right_pos", Vector3.ZERO) as Vector3).y,
		})
		return
	if skeleton == null or player == null:
		return
	player.advance(delta)
	_apply_pose(joints, body_base_y)


func _cache_rest() -> void:
	_rest_pitch.clear()
	_rest_flex.clear()
	for bone in SWING_JOINTS:
		var child: String = SEGMENT_CHILD.get(bone, "")
		if child == "" or child == bone:
			continue
		_rest_pitch[bone] = _segment_pitch(_rest_dir(bone, child))
	for key in HINGE_JOINTS:
		var pair: Array = HINGE_JOINTS[key]
		var flex_rest := _hinge_angle(_rest_dir(pair[0], pair[1]), pair[0], pair[1], true)
		_rest_flex[key] = flex_rest
	var hip_idx: int = skeleton.find_bone(MechaRig.BONE_HIP)
	if hip_idx >= 0:
		_rest_hip_y = skeleton.get_bone_global_rest(hip_idx).origin.y


## The pivot rests changed (ADR 0006): re-seed the body base on the next pose and re-read the shoulder
## rests (the shoulder follow measures from them).
func recapture_rest() -> void:
	_body_seeded = false
	_pivot_rest.clear()


func _apply_pose(joints: Dictionary, body_base_y: float) -> void:
	if not _body_seeded:
		_orig_body_y = body_base_y
		_body_seeded = true
	# Swing segments (single-segment pitch, rest-relative).
	for bone in SWING_JOINTS:
		var pivot: Node3D = joints.get(SWING_JOINTS[bone])
		if pivot == null:
			continue
		if bone == MechaRig.BONE_HEAD:
			_apply_head(pivot)
			continue
		if bone == MechaRig.BONE_TORSO:
			_apply_torso(pivot)
			continue
		var child: String = SEGMENT_CHILD.get(bone, "")
		if child == "":
			continue
		if bone == MechaRig.BONE_UPPER_ARM_L or bone == MechaRig.BONE_UPPER_ARM_R:
			_apply_arm(pivot, bone, child)
			continue
		var swing := wrapf(_segment_pitch(_pose_dir(bone, child)) - float(_rest_pitch.get(bone, 0.0)), -PI, PI)
		if bone == MechaRig.BONE_THIGH_L or bone == MechaRig.BONE_THIGH_R:
			var thigh_max := ATTACK_THIGH_MAX if _is_attack() else THIGH_MAX
			swing = clampf(swing * THIGH_BOOST, -thigh_max, thigh_max)
		pivot.rotation.x = swing
		pivot.rotation.y = 0.0
		pivot.rotation.z = 0.0
	# Hinge flexion (elbow/knee/ankle, rest-relative).
	for key in HINGE_JOINTS:
		var pivot: Node3D = joints.get(key)
		if pivot == null:
			continue
		var pair: Array = HINGE_JOINTS[key]
		# Forearm: exactly the lower-arm bone's rotation, relative to the upper arm (its parent pivot
		# carries the upper arm's), so the elbow bends and twists as authored.
		if key == "forearm_left" or key == "forearm_right":
			pivot.quaternion = (_bone_delta(pair[0]).inverse() * _bone_delta(pair[1])).get_rotation_quaternion()
			continue
		var flex_now := _hinge_angle(_pose_dir(pair[0], pair[1]), pair[0], pair[1], false)
		var flex := wrapf(flex_now - float(_rest_flex.get(key, 0.0)), -PI, PI)
		if key == "shin_left" or key == "shin_right":
			flex = maxf(flex * SHIN_BOOST, SHIN_MIN)
		if key == "foot_left" or key == "foot_right":
			flex = clampf(flex, FOOT_MIN, FOOT_MAX)
		# Hinges only pitch. The splay the standing pose left on the shin and foot rolled the sole 14 degrees in the run.
		pivot.rotation = Vector3(flex, 0.0, 0.0)
	# Hip bob onto the body (delta only; skeleton is already at game scale).
	var body: Node3D = joints.get("body")
	if body != null:
		var hip_idx: int = skeleton.find_bone(MechaRig.BONE_HIP)
		if hip_idx >= 0:
			var bob: float = skeleton.get_bone_global_pose(hip_idx).origin.y - _rest_hip_y
			body.position.y = _orig_body_y + bob


func _apply_torso(pivot: Node3D) -> void:
	var child: String = SEGMENT_CHILD.get(MechaRig.BONE_TORSO, "")
	var swing := 0.0
	if child != "":
		swing = wrapf(_segment_pitch(_pose_dir(MechaRig.BONE_TORSO, child)) - float(_rest_pitch.get(MechaRig.BONE_TORSO, 0.0)), -PI, PI)
	pivot.rotation.x = swing * BODY_PITCH_SCALE
	var idx := _bone_idx(MechaRig.BONE_TORSO)
	if idx >= 0:
		var rest_q := skeleton.get_bone_rest(idx).basis.get_rotation_quaternion().normalized()
		var pose_q := skeleton.get_bone_pose(idx).basis.get_rotation_quaternion().normalized()
		var delta_q := rest_q.inverse() * pose_q
		var e := delta_q.get_euler()
		pivot.rotation.y = e.y
		pivot.rotation.z = e.z
	else:
		pivot.rotation.y = 0.0
		pivot.rotation.z = 0.0
	if _is_attack():
		pivot.rotation.x = clampf(pivot.rotation.x, -ATTACK_TORSO_PITCH_MAX, ATTACK_TORSO_PITCH_MAX)
		pivot.rotation.y = clampf(pivot.rotation.y, -ATTACK_TORSO_TWIST_MAX, ATTACK_TORSO_TWIST_MAX)
		pivot.rotation.z = clampf(pivot.rotation.z, -ATTACK_TORSO_TWIST_MAX, ATTACK_TORSO_TWIST_MAX)


## Arm pivot = exactly the upper-arm bone's rotation away from its rest (twist included). A
## direction-to-direction arc loses the twist, and every arm part (skinned or on the pivot, any frame
## type) must move the way the clip was authored.
func _apply_arm(pivot: Node3D, bone: String, _child: String) -> void:
	pivot.quaternion = _bone_delta(bone).get_rotation_quaternion()
	if _is_attack():
		_follow_shoulder(pivot, bone)
	else:
		_restore_pivot_rest(pivot)


## True while an attack clip is the active source. Only these clips get the attack limits.
func _is_attack() -> bool:
	return active_clip.begins_with("Mech_Attack")


## Shoulder follow: the arm pivot moves with its joint, so the shoulder stays attached when the
## torso bends. Without this the arm pivots (siblings of the body) stay put and the body plates
## drift away from the shoulders, which reads as floating armor.
func _follow_shoulder(pivot: Node3D, bone: String) -> void:
	var idx := _bone_idx(bone)
	if idx < 0:
		return
	var key := pivot.get_instance_id()
	if not _pivot_rest.has(key):
		_pivot_rest[key] = pivot.position
	var rest_p: Vector3 = _pivot_rest[key]
	var disp: Vector3 = skeleton.get_bone_global_pose(idx).origin - skeleton.get_bone_global_rest(idx).origin
	pivot.position = rest_p + disp


func _restore_pivot_rest(pivot: Node3D) -> void:
	var key := pivot.get_instance_id()
	if _pivot_rest.has(key):
		pivot.position = _pivot_rest[key]


func _apply_head(pivot: Node3D) -> void:
	var idx := _bone_idx(MechaRig.BONE_HEAD)
	if idx < 0:
		return
	# Head has no child segment: use its rest-relative local pitch directly.
	var rest_q := skeleton.get_bone_rest(idx).basis.get_rotation_quaternion().normalized()
	var pose_q := skeleton.get_bone_pose(idx).basis.get_rotation_quaternion().normalized()
	var delta_q := rest_q.inverse() * pose_q
	var e := delta_q.get_euler()
	pivot.rotation.x = e.x


## Direction from `bone` toward `child` in skeleton space (current pose).
## Rotation of `bone` away from its rest, in the skeleton frame (the frame the pivot tree shares,
## see _pose_dir): pose basis times the inverse rest basis.
func _bone_delta(bone: String) -> Basis:
	var i := _bone_idx(bone)
	if i < 0:
		return Basis.IDENTITY
	return skeleton.get_bone_global_pose(i).basis.orthonormalized() 		* skeleton.get_bone_global_rest(i).basis.orthonormalized().inverse()


func _pose_dir(bone: String, child: String) -> Vector3:
	var bi := _bone_idx(bone)
	var ci := _bone_idx(child)
	if bi < 0 or ci < 0:
		return Vector3.DOWN
	var a: Vector3 = skeleton.get_bone_global_pose(bi).origin
	var b: Vector3 = skeleton.get_bone_global_pose(ci).origin
	var d: Vector3 = b - a
	if d.length_squared() < 0.00000001:
		return Vector3.DOWN
	return d.normalized()


func _rest_dir(bone: String, child: String) -> Vector3:
	var bi := _bone_idx(bone)
	var ci := _bone_idx(child)
	if bi < 0 or ci < 0:
		return Vector3.DOWN
	var a: Vector3 = skeleton.get_bone_global_rest(bi).origin
	var b: Vector3 = skeleton.get_bone_global_rest(ci).origin
	var d: Vector3 = b - a
	if d.length_squared() < 0.00000001:
		return Vector3.DOWN
	return d.normalized()


## Sagittal pitch of a segment: rest -PI/2 points down, +PI/2 points up,
## 0 points forward (-Z). Matches pivot rotation.x convention.
static func _segment_pitch(d: Vector3) -> float:
	return atan2(d.y, -d.z)


## Signed hinge angle between proximal segment (bone->mid) and distal
## segment (mid->end). For rest=True the rest pose is measured.
func _hinge_angle(prox_dir: Vector3, prox_bone: String, mid_bone: String, rest: bool) -> float:
	var a := _segment_pitch(prox_dir)
	var mid_idx := _bone_idx(mid_bone)
	if mid_idx < 0:
		return 0.0
	# Distal segment: mid bone toward its own child.
	var distal_child := _distal_of(mid_bone)
	if distal_child == "":
		return 0.0
	var dd: Vector3
	if rest:
		dd = _rest_dir(mid_bone, distal_child)
	else:
		dd = _pose_dir(mid_bone, distal_child)
	var b := _segment_pitch(dd)
	return wrapf(b - a, -PI, PI)


func _distal_of(bone: String) -> String:
	match bone:
		MechaRig.BONE_UPPER_ARM_L:
			return MechaRig.BONE_LOWER_ARM_L
		MechaRig.BONE_UPPER_ARM_R:
			return MechaRig.BONE_LOWER_ARM_R
		MechaRig.BONE_LOWER_ARM_L:
			return MechaRig.BONE_HAND_L
		MechaRig.BONE_LOWER_ARM_R:
			return MechaRig.BONE_HAND_R
		MechaRig.BONE_THIGH_L:
			return MechaRig.BONE_SHIN_L
		MechaRig.BONE_THIGH_R:
			return MechaRig.BONE_SHIN_R
		MechaRig.BONE_SHIN_L:
			return MechaRig.BONE_FOOT_L
		MechaRig.BONE_SHIN_R:
			return MechaRig.BONE_FOOT_R
		MechaRig.BONE_FOOT_L:
			return TOE_L
		MechaRig.BONE_FOOT_R:
			return TOE_R
	return ""


func _bone_idx(bone: String) -> int:
	if _bone_cache.has(bone):
		return int(_bone_cache[bone])
	if skeleton == null:
		return -1
	var idx := skeleton.find_bone(bone)
	_bone_cache[bone] = idx
	return idx


func _free_meshes(n: Node) -> void:
	for c in n.get_children():
		_free_meshes(c)
		if c is MeshInstance3D:
			n.remove_child(c)
			c.queue_free()


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var found := _find_player(c)
		if found != null:
			return found
	return null
