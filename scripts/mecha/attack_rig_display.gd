class_name AttackRigDisplay
extends Node3D

## The skinned innerframe model (innerframe_attack_clips.glb) drawn on the mech.
##
## Two uses:
##  - Attack swing (any frame type): a Mech_Attack* clip plays on the skinned model bone-for-bone,
##    because the pivot armor cannot follow a swing (its plates are not skinned and drift off the
##    joints when the body bends). show_clip().
##  - Skinned frame (frame types listed in FrameVariantData.skinned_model_by_frame_type, today the
##    Standard Frame): this model IS the frame, all the time. Outside a clip the pose is copied from
##    the gameplay pivots (show_pivot_pose), weapons follow its hands (follow_mounts), the pivot
##    armour rides its bones (follow_armor, FitCavity armour sized to the skinned segment), and
##    destroyed sections are hidden (sync_sections). The pivots stay the gameplay skeleton.
##
## Child of the mech root, so it shares the mech's transform and ROOT_SCALE. Timing comes from
## MechaActionAnimator; this node only samples the clip at the time it is given.

const ATTACK_GLB := "res://scenes/mecha/animations/innerframe_attack_clips.glb"
# Fit to the mech's pivot layout (mech-local units, measured): the innerframe rig is taller and wider
# than the pivots (rig head 5.81 vs pivot head 4.38, rig torso 5.18 vs Body 3.84). A uniform 0.75 puts
# the head at 4.36 and the torso at 3.88, against 4.38 and 3.84 on the pivots.
const DISPLAY_SCALE := 0.75
const DISPLAY_Y_OFFSET := -0.03
# Nodes in the GLB that should never be drawn on the mech: the non-skinned "monitor" helper, and a
# stray right-side piston copy that is weighted to the right thigh but modelled at foot height (it
# has no left twin), so it floats as two rods beside the feet.
const HIDDEN_HELPERS: Array = ["monitor", "Leg_R_Shin_upper_piston_static"]

# Pivot -> bone for the pose copy, parent-first. Each entry: [pivot node path, bone names].
# The pivot's rotation relative to the mech root is applied to the bone's rest in world space;
# both rigs rest with limbs hanging straight down, so the delta means the same on both.
const PIVOT_BONES: Array = [
	["Body", ["Bone_Torso"]],
	["Head", ["Bone_Head"]],
	["ArmLeft", ["Bone_UpperArm_L"]],
	["ArmLeft/ForearmLeft", ["Bone_LowerArm_L"]],
	["ArmRight", ["Bone_UpperArm_R"]],
	["ArmRight/ForearmRight", ["Bone_LowerArm_R"]],
	["LegLeft", ["Bone_Thigh_L"]],
	["LegLeft/ShinLeft", ["Bone_Shin_L"]],
	["LegLeft/ShinLeft/FootLeft", ["Bone_Ankle_L", "Bone_Foot_L"]],
	["LegRight", ["Bone_Thigh_R"]],
	["LegRight/ShinRight", ["Bone_Shin_R"]],
	["LegRight/ShinRight/FootRight", ["Bone_Ankle_R", "Bone_Foot_R"]],
]
const HIP_BONE := "Bone_Hip"
const SPINE_BONE := "Bone_Spine1"
# Bones the hip bridge meshes are skinned to; the thighs hang from Bone.003.*. Rotated about the hip.
const SWING_BONES: Array = ["Bone.003.L", "Bone.003.R", "Bone.008.L", "Bone.008.R", "Bone.004.R"]

# Weapon mounts on the arm pivots (WeaponVisualFactory node names) and the bone they follow.
const MOUNT_PREFIXES: Array = ["Weapon", "Shoulder", "EnemyWeapon", "AllyWeapon"]
const MOUNT_PIVOTS: Array = [
	["ArmLeft/ForearmLeft", "Bone_LowerArm_L"],
	["ArmRight/ForearmRight", "Bone_LowerArm_R"],
	["ArmLeft", "Bone_UpperArm_L"],
	["ArmRight", "Bone_UpperArm_R"],
]

# Section -> mesh-name prefixes in the GLB. Every mesh of the model belongs to one section, so a
# section that is not skinned (its frame is a different type) hides only its own meshes.
# The pelvis belongs to the legs (the Standard legs own the pelvis mesh, so a body swap never hides it);
# the body section owns the torso, waist and monitor meshes.
const SECTION_MESH_PREFIXES: Dictionary = {
	"arm_left": ["Arm_L_", "ShoulderBall_L", "JointBallBody_L", "JointBracket_L"],
	"arm_right": ["Arm_R_", "ShoulderBall_R", "JointBallBody_R", "JointBracket_R"],
	"leg_left": ["Leg_L_", "pelvis"],
	"leg_right": ["Leg_R_", "pelvis"],
	"head": ["Head"],
	"body": ["Body", "AbsInner", "CockpitSeat", "body_", "Bridge_", "monitor"],
}

## Pivot path -> the visual section that owns it.
static func section_of_pivot(path: String) -> String:
	if path == "Head":
		return "head"
	if path == "Body":
		return "body"
	if path.begins_with("ArmLeft"):
		return "arm_left"
	if path.begins_with("ArmRight"):
		return "arm_right"
	if path.begins_with("LegLeft"):
		return "leg_left"
	if path.begins_with("LegRight"):
		return "leg_right"
	return ""

# Pivot-owned visuals hidden while the model draws their section. Weapon mounts and the armour
# (ArmorMesh, carried onto the bones by follow_armor) are not in the list.
const PIVOT_VISUAL_NAMES: Array = ["FrameMesh", "ScrapPatch"]
const ALL_SECTIONS: Array = ["body", "head", "arm_left", "arm_right", "leg_left", "leg_right"]

const ArmorFrameFit = preload("res://scripts/mecha/armor_frame_fit.gd")
const ARMOR_NODE := "ArmorMesh"
# Pivot armour on the skinned frame: [pivot path, bone it rides, skinned meshes it covers].
# A mesh matches an entry when its name equals it or starts with it plus "_", so "Arm_L_Shoulder"
# does not take "Arm_L_ShoulderJoint_*" (body side) and "Body" does not take "BodyMountPlate_*".
const ARMOR_FOLLOW: Array = [
	["Body", "Bone_Torso", ["Body", "CockpitSeat", "AbsInner"]],
	["Head", "Bone_Head", ["Head"]],
	["ArmLeft", "Bone_UpperArm_L", ["Arm_L_UpperArm", "Arm_L_Shoulder"]],
	["ArmLeft/ForearmLeft", "Bone_LowerArm_L", ["Arm_L_Forearm"]],
	["ArmRight", "Bone_UpperArm_R", ["Arm_R_UpperArm", "Arm_R_Shoulder"]],
	["ArmRight/ForearmRight", "Bone_LowerArm_R", ["Arm_R_Forearm"]],
	["LegLeft", "Bone_Thigh_L", ["Leg_L_Thigh"]],
	["LegLeft/ShinLeft", "Bone_Shin_L", ["Leg_L_Shin"]],
	["LegLeft/ShinLeft/FootLeft", "Bone_Ankle_L", ["Leg_L_Foot", "Leg_L_Toe"]],
	["LegRight", "Bone_Thigh_R", ["Leg_R_Thigh"]],
	["LegRight/ShinRight", "Bone_Shin_R", ["Leg_R_Shin"]],
	["LegRight/ShinRight/FootRight", "Bone_Ankle_R", ["Leg_R_Foot", "Leg_R_Toe"]],
]
const PIVOT_NODES: Array = [
	"Head", "Body", "ArmLeft", "ArmRight", "ArmLeft/ForearmLeft", "ArmRight/ForearmRight",
	"LegLeft", "LegRight", "LegLeft/ShinLeft", "LegRight/ShinRight",
	"LegLeft/ShinLeft/FootLeft", "LegRight/ShinRight/FootRight",
]

# Loaded once per model path for every mech; each mech instantiates its own copy.
static var _packed_by_path: Dictionary = {}

var _rig: Node3D = null
var _player: AnimationPlayer = null
var _skeleton: Skeleton3D = null
var _clip: String = ""
var _model_path: String = ATTACK_GLB
var _hidden_sections: Dictionary = {}
# Skinned meshes of the current rig, collected once for the armour segment bounds.
var _rig_meshes: Array = []


var _skin_mode: bool = false
# Authored arms (set_authored_arms): clip-posed source skeleton and per-arm weight.
const ARM_ROOTS: Dictionary = {"left": "Bone_Collar_L", "right": "Bone_Collar_R"}
var _arm_source: Skeleton3D = null
var _arm_weight: Dictionary = {"left": 0.0, "right": 0.0}
var _arm_bones: Dictionary = {}
# Sections the model draws in the current frame (others keep their pivot frame and armour).
var _skinned_sections: Array = ALL_SECTIONS.duplicate()
var _skinned_key: String = ""
# True while a leg unit model with its own pelvis is mounted: the rig's Standard pelvis is then hidden.
var _leg_unit_pelvis: bool = false
# True while the pivot-drawn frames, armour and mounts ride the run clip's bones (follow_pivot_frames).
var _pivot_follow: bool = false


## Skinned frame model of `mecha` from its PartMeshManager, or "" when the pivots draw it.
static func skinned_frame_model_of(mecha: Node) -> String:
	if mecha == null:
		return ""
	var pmm := mecha.get_node_or_null("PartMeshManager")
	if pmm == null or not pmm.has_method("skinned_frame_model"):
		return ""
	return String(pmm.skinned_frame_model())


## One frame of skinned-frame drawing for `mecha`, shared by the battle mech (MechaAnimation) and the
## hangar showroom: pick the model, pose it (a playing clip already posed it when `clip_on`), hide
## lost sections, carry the weapon mounts, hide the pivot frame/armor meshes. Returns false when the
## mech is not on a skinned frame (or the model is missing); the mounts go back to their pivots once.
func sync_skinned_frame(mecha: Node3D, joints: Dictionary, clip_on: bool) -> bool:
	var leg_unit_pelvis := mecha.get_node_or_null("LegUnit/LegUnitModel") != null
	if leg_unit_pelvis != _leg_unit_pelvis:
		_leg_unit_pelvis = leg_unit_pelvis
	if _rig != null:
		_apply_section_visibility(_rig)
	var model := skinned_frame_model_of(mecha)
	var shown := false
	if model != "":
		use_model(model)
		if clip_on:
			shown = true
		else:
			shown = show_pivot_pose(mecha, joints)
	elif clip_on:
		# No section is skinned, but a swing drives the bones: show_clip already posed the rig, and the
		# pivot frames ride those bones (the Heavy torso turns with the attack clip).
		if _rig != null:
			_rig.visible = false
			_skin_mode = true
			_skinned_key = ""
			_skinned_sections = []
			follow_pivot_frames(mecha, [])
			return true
	if not shown:
		release_pivot_frames(mecha)
		if _skin_mode:
			_skin_mode = false
			release_mounts(mecha)
			release_armor(mecha)
		if _skinned_key != "":
			_skinned_key = ""
			_skinned_sections = []
			var pmm_off := mecha.get_node_or_null("PartMeshManager")
			var lost_off := Callable(pmm_off, "is_section_hidden") if pmm_off != null else Callable()
			hide_pivot_visuals(mecha, [], lost_off)
		if not clip_on:
			hide_rig()
		return false
	_skin_mode = true
	var skinned := skinned_sections_of(mecha)
	var key := ",".join(PackedStringArray(skinned))
	if key != _skinned_key:
		# The section split changed: undo the last layout before applying the new one.
		release_mounts(mecha)
		release_armor(mecha)
		_skinned_key = key
	_skinned_sections = skinned
	var pmm := mecha.get_node_or_null("PartMeshManager")
	var lost := Callable(pmm, "is_section_hidden") if pmm != null and pmm.has_method("is_section_hidden") else Callable()
	if lost.is_valid():
		sync_sections(lost, skinned)
	follow_mounts(mecha)
	follow_armor(mecha)
	# A swing turns the pivot-drawn sections (another frame type) with their bones too, the same as the
	# skinned sections beside them; the body pivot alone is held to the attack twist limit.
	if clip_on:
		follow_pivot_frames(mecha, skinned)
	else:
		release_pivot_frames(mecha)
	hide_pivot_visuals(mecha, skinned, lost)
	return true


## Pivot-drawn sections (a frame type with no skinned model) during a swing: the frame, the
## armour and the weapon mounts of each pivot turn with its bone of the attack clip. Each one stays at its
## pivot (the joint of that frame, from its own sockets), so Heavy pieces keep their own lengths while
## their rotation is the clip's. Sections in `skinned` are carried by follow_armor / follow_mounts.
func follow_pivot_frames(mecha: Node3D, skinned: Array) -> void:
	if _skeleton == null:
		return
	# Joints are chained the way the pivots are: a child joint sits at its parent's carried joint plus
	# the parent's turned frame applied to the child's rest offset. Following the pivot's own global
	# position would carry the parent's pivot error down the chain (the knee gap of a Heavy leg).
	var frames := {}
	for entry in ARMOR_FOLLOW:
		var path := String(entry[0])
		if skinned.has(section_of_pivot(path)):
			continue
		var pivot := mecha.get_node_or_null(path) as Node3D
		var idx := _skeleton.find_bone(String(entry[1]))
		if pivot == null or idx < 0:
			continue
		var origin := pivot.global_position
		var parent_path := ""
		if path.contains("/"):
			parent_path = path.rsplit("/", true, 1)[0]
		if frames.has(parent_path):
			var pf: Transform3D = frames[parent_path]
			origin = pf.origin + pf.basis * pivot.position
		var frame := _pivot_frame(mecha, idx, origin)
		frames[path] = frame
		for vis_name in ["FrameMesh", ARMOR_NODE]:
			var n := pivot.get_node_or_null(String(vis_name)) as Node3D
			if n != null:
				_carry_pivot_child(n, frame)
		for child in pivot.get_children():
			if child is Node3D and is_mount(child):
				_carry_pivot_child(child as Node3D, frame)
	_pivot_follow = true


## Puts every pivot-carried frame, armour and mount back on its pivot (leaving the run follow).
func release_pivot_frames(mecha: Node3D) -> void:
	if not _pivot_follow:
		return
	_pivot_follow = false
	for entry in ARMOR_FOLLOW:
		var pivot := mecha.get_node_or_null(String(entry[0])) as Node3D
		if pivot == null:
			continue
		var kids: Array = []
		for vis_name in ["FrameMesh", ARMOR_NODE]:
			kids.append(pivot.get_node_or_null(String(vis_name)))
		kids.append_array(pivot.get_children())
		for child in kids:
			if child is Node3D and child.has_meta("_pf_authored"):
				(child as Node3D).transform = child.get_meta("_pf_authored")
				child.remove_meta("_pf_authored")
				child.remove_meta("_pf_written")


## Frame of a joint on the clip: the bone's turn away from its rest, applied to the mech's orientation,
## with the origin at the joint (`origin`, the chained position of that pivot).
func _pivot_frame(mecha: Node3D, idx: int, origin: Vector3) -> Transform3D:
	var sk := _skeleton
	var bone_world: Transform3D = sk.global_transform * sk.get_bone_global_pose(idx)
	var rest_world: Basis = (sk.global_transform * sk.get_bone_global_rest(idx)).basis.orthonormalized()
	var d_world: Basis = bone_world.basis.orthonormalized() * rest_world.inverse()
	return Transform3D(d_world * mecha.global_transform.basis, origin)


## Carries one pivot child (frame, armour or mount) onto `frame`. Its transform relative to the pivot
## is read once and kept while it is not re-placed by someone else (same rule as the mounts).
func _carry_pivot_child(node: Node3D, frame: Transform3D) -> void:
	if not node.has_meta("_pf_written") or not node.transform.is_equal_approx(node.get_meta("_pf_written")):
		node.set_meta("_pf_authored", node.transform)
	var authored: Transform3D = node.get_meta("_pf_authored")
	node.global_transform = frame * authored
	node.set_meta("_pf_written", node.transform)


## Visual sections of `mecha` whose frame is drawn by the skinned model (PartMeshManager decides).
static func skinned_sections_of(mecha: Node) -> Array:
	if mecha == null:
		return []
	var pmm := mecha.get_node_or_null("PartMeshManager")
	if pmm == null or not pmm.has_method("skinned_sections"):
		return []
	return Array(pmm.skinned_sections())


func _section_skinned(section: String) -> bool:
	return _skinned_sections.has(section)


## Switches the model this display draws. Frees the current instance when the path changes.
func use_model(path: String) -> void:
	if path == "" or path == _model_path:
		return
	_model_path = path
	if _rig != null:
		_rig.queue_free()
	_rig = null
	_player = null
	_skeleton = null
	_rig_meshes.clear()
	_arm_bones.clear()
	_clip = ""


## Plays `clip` at `t` seconds on the skinned model and shows it. Returns false when the clip or
## the model is unavailable, so the caller can fall back to the pivot pose.
func show_clip(clip: String, t: float) -> bool:
	if not _ensure_rig():
		return false
	if not _player.has_animation(clip):
		return false
	_rig.visible = true
	if _clip != clip:
		_player.play(clip)
		_clip = clip
	_player.seek(clampf(t, 0.0, _player.current_animation_length), true)
	return true


## Copies the gameplay pivot pose of `mecha` onto the skinned skeleton and shows the model.
## `joints` is MechaAnimation._build_joints_dict() (for the rest positions of body and legs).
func show_pivot_pose(mecha: Node3D, joints: Dictionary) -> bool:
	if not _ensure_rig() or _skeleton == null:
		return false
	_rig.visible = true
	# The model's body is drawn at the Standard body height; a body that the worn legs lift (ADR 0006,
	# Heavy legs) lifts the skinned model by the same amount so it stays on the pivot body.
	_rig.position.y = DISPLAY_Y_OFFSET + float(mecha.get_meta(FrameVariantResolver.LIFT_KEY, 0.0))
	_clip = "" # the next show_clip restarts its clip; the player is manual, so nothing replays
	var sk := _skeleton
	sk.reset_bone_poses()
	var mech_basis := mecha.global_transform.basis.orthonormalized()
	var skel_basis := sk.global_transform.basis.orthonormalized()
	var skel_inv := skel_basis.inverse()
	var mech_inv := mech_basis.inverse()
	# Hip bob / kneel drop: the body pivot's offset from its rest moves the hip root.
	var hip := sk.find_bone(HIP_BONE)
	var body := mecha.get_node_or_null("Body") as Node3D
	if hip >= 0 and body != null and joints.has("original_body_pos"):
		var d_mech: Vector3 = body.position - (joints["original_body_pos"] as Vector3)
		var to_skel: Basis = sk.global_transform.basis.inverse() * mecha.global_transform.basis
		sk.set_bone_pose_position(hip, sk.get_bone_rest(hip).origin + to_skel * d_mech)
	# Waist swing first (children such as the thighs then compensate in their own pose copy).
	_swing_lower_body(mecha, joints)
	for entry in PIVOT_BONES:
		var pivot := mecha.get_node_or_null(String(entry[0])) as Node3D
		if pivot == null:
			continue
		# World-space rotation of the pivot away from its rest (rest = the mech root orientation).
		var d_world: Basis = pivot.global_transform.basis.orthonormalized() * mech_inv
		var d_skel: Basis = skel_inv * d_world * skel_basis
		for bone_name in entry[1]:
			var idx := sk.find_bone(String(bone_name))
			if idx < 0:
				continue
			var rest_global: Basis = sk.get_bone_global_rest(idx).basis.orthonormalized()
			_set_bone_global_rotation(sk, idx, d_skel * rest_global)
	_apply_authored_arms()
	return true


## Lower-leg pieces per side: the mesh name prefixes and the bone that carries them. The shin is in
## the list so a kneeling knee is measured, not only the foot.
const LOWER_LEG_PARTS := {
	"left": [[["Leg_L_Shin"], "Bone_Shin_L"], [["Leg_L_Foot", "Leg_L_Toe"], "Bone_Foot_L"]],
	"right": [[["Leg_R_Shin"], "Bone_Shin_R"], [["Leg_R_Foot", "Leg_R_Toe"], "Bone_Foot_R"]],
}
var _lower_leg_meshes: Dictionary = {}


## Lowest point of the model's lower leg on `side` ("left"/"right") as posed now: [world point, piece]
## with piece 0 = shin, 1 = foot (LOWER_LEG_PARTS order), or [] when not drawn. Each piece's bind-pose
## boxes are carried by its bone's turn and move from its rest, so the point follows the pose (the mesh's
## own bounds do not, a skinned AABB stays in the bind pose).
func skinned_leg_contact(side: String) -> Array:
	if _rig == null or not _rig.visible or _skeleton == null:
		return []
	var sk := _skeleton
	var sk_inv: Transform3D = sk.global_transform.affine_inverse()
	var best: Array = []
	for p in (LOWER_LEG_PARTS[side] as Array).size():
		var part: Array = LOWER_LEG_PARTS[side][p]
		var bone := sk.find_bone(String(part[1]))
		if bone < 0:
			continue
		var key := "%s%d" % [side, p]
		var meshes: Array = _lower_leg_meshes.get(key, [])
		if meshes.is_empty() or not is_instance_valid(meshes[0]):
			meshes = []
			for mi in _rig.find_children("*", "MeshInstance3D", true, false):
				if _name_in_prefixes(String(mi.name), part[0]):
					meshes.append(mi)
			_lower_leg_meshes[key] = meshes
		var carry: Transform3D = sk.get_bone_global_pose(bone) * sk.get_bone_global_rest(bone).affine_inverse()
		for mi in meshes:
			var mesh := mi as MeshInstance3D
			if not is_instance_valid(mesh) or not mesh.is_visible_in_tree() or mesh.mesh == null:
				continue
			var to_skel: Transform3D = sk_inv * mesh.global_transform
			var b := mesh.get_aabb()
			for k in 8:
				var c: Vector3 = b.position + b.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1)
				var w: Vector3 = sk.global_transform * (carry * (to_skel * c))
				if best.is_empty() or w.y < (best[0] as Vector3).y:
					best = [w, p]
	return best


static func _name_in_prefixes(n: String, prefixes: Array) -> bool:
	for pre in prefixes:
		if n.begins_with(String(pre)):
			return true
	return false


## Authored arms: `source` is a skeleton posed by the locomotion clip itself (MechaClipRetarget's
## source, same rig and rests as this model). Each arm shows that pose by `w_left` / `w_right`
## (0 = the pivot pose, 1 = the clip's pose exactly, whole chain from the collar to the fingers).
## MechaAnimation sets the weights from whether anything else (aim, weapon handling, shield) moved
## that arm this frame. Pass null to turn it off.
func set_authored_arms(source: Skeleton3D, w_left: float, w_right: float) -> void:
	_arm_source = source
	_arm_weight["left"] = clampf(w_left, 0.0, 1.0)
	_arm_weight["right"] = clampf(w_right, 0.0, 1.0)


func _apply_authored_arms() -> void:
	if _arm_source == null or not is_instance_valid(_arm_source) or _skeleton == null:
		return
	var sk := _skeleton
	for side in ARM_ROOTS:
		var w: float = _arm_weight[side]
		if w <= 0.001:
			continue
		for bone_name in _arm_bone_names(side):
			var ri := sk.find_bone(bone_name)
			var si := _arm_source.find_bone(bone_name)
			if ri < 0 or si < 0:
				continue
			var q := _arm_source.get_bone_pose_rotation(si)
			var pos := _arm_source.get_bone_pose_position(si)
			var scl := _arm_source.get_bone_pose_scale(si)
			if w < 0.999:
				q = sk.get_bone_pose_rotation(ri).slerp(q, w)
				pos = sk.get_bone_pose_position(ri).lerp(pos, w)
				scl = sk.get_bone_pose_scale(ri).lerp(scl, w)
			sk.set_bone_pose_rotation(ri, q)
			sk.set_bone_pose_position(ri, pos)
			sk.set_bone_pose_scale(ri, scl)


## Bones of one arm, root first: the collar and everything under it (shoulder, arm, hand, fingers).
func _arm_bone_names(side: String) -> PackedStringArray:
	if _arm_bones.has(side):
		return _arm_bones[side]
	var out := PackedStringArray()
	var root := _skeleton.find_bone(String(ARM_ROOTS[side]))
	if root >= 0:
		var queue: Array = [root]
		while not queue.is_empty():
			var b: int = queue.pop_front()
			out.append(_skeleton.get_bone_name(b))
			for c in _skeleton.get_bone_children(b):
				queue.append(c)
	_arm_bones[side] = out
	return out


## Waist swing: when MechaAnimation yaws the legs around the waist (the leg pivots' x/z turn about their
## midpoint), the whole lower body turns as ONE rigid unit about the rig's own waist, the hip bone. The
## hip bridge bones (Bone.003.*, Bone.008.*, Bone.004.R) rotate by that yaw about the hip, and the thighs
## hang from them, so no skinned bridge mesh is left behind. The yaw is read from how the leg pivots'
## left-to-right span turned away from its rest, about the mech's up axis.
func _swing_lower_body(mecha: Node3D, joints: Dictionary) -> void:
	var sk := _skeleton
	var hip := sk.find_bone(HIP_BONE)
	var left := mecha.get_node_or_null("LegLeft") as Node3D
	var right := mecha.get_node_or_null("LegRight") as Node3D
	if hip < 0 or left == null or right == null \
			or not joints.has("original_leg_left_pos") or not joints.has("original_leg_right_pos"):
		return
	var rest_span: Vector3 = (joints["original_leg_left_pos"] as Vector3) - (joints["original_leg_right_pos"] as Vector3)
	var span: Vector3 = left.position - right.position
	if Vector2(rest_span.x, rest_span.z).length() < 0.001 or Vector2(span.x, span.z).length() < 0.001:
		return
	var yaw := atan2(rest_span.z * span.x - rest_span.x * span.z, rest_span.x * span.x + rest_span.z * span.z)
	if absf(yaw) < 0.0001:
		return
	var up_skel: Vector3 = (sk.global_transform.basis.orthonormalized().inverse() * mecha.global_transform.basis.orthonormalized() * Vector3.UP).normalized()
	var swing := Basis(up_skel, yaw)
	var hip_pose: Transform3D = sk.get_bone_global_pose(hip)
	# The pelvis is part of the lower body: Bone_Hip itself yaws about its own origin, so the pelvis shell,
	# the hip bridge collar brackets and pins (skinned to it) and the bridge bones all turn together.
	# The spine counter-turns to keep its pre-swing global pose, so the torso and everything above keep
	# their place and aim.
	var spine := sk.find_bone(SPINE_BONE)
	var spine_before: Transform3D = sk.get_bone_global_pose(spine) if spine >= 0 else Transform3D.IDENTITY
	var hip_parent := sk.get_bone_parent(hip)
	var hip_parent_pose := sk.get_bone_global_pose(hip_parent) if hip_parent >= 0 else Transform3D.IDENTITY
	var hip_turned := Transform3D(swing * hip_pose.basis.orthonormalized(), hip_pose.origin)
	sk.set_bone_pose_rotation(hip, (hip_parent_pose.affine_inverse() * hip_turned).basis.orthonormalized().get_rotation_quaternion())
	if spine >= 0 and sk.get_bone_parent(spine) == hip:
		var spine_local := sk.get_bone_global_pose(hip).affine_inverse() * spine_before
		sk.set_bone_pose_position(spine, spine_local.origin)
		sk.set_bone_pose_rotation(spine, spine_local.basis.orthonormalized().get_rotation_quaternion())
	for bone_name in SWING_BONES:
		var idx := sk.find_bone(String(bone_name))
		if idx < 0:
			continue
		var rest_global: Transform3D = sk.get_bone_global_rest(idx)
		# Rotate the bone's rest pose about the hip origin (skeleton space), then express it locally.
		var g := Transform3D(swing * rest_global.basis, hip_pose.origin + swing * (rest_global.origin - sk.get_bone_global_rest(hip).origin))
		var parent := sk.get_bone_parent(idx)
		var parent_pose := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		var local := parent_pose.affine_inverse() * g
		sk.set_bone_pose_position(idx, local.origin)
		sk.set_bone_pose_rotation(idx, local.basis.orthonormalized().get_rotation_quaternion())


## Moves every weapon mount on the arm pivots onto the skinned arm, so held and shoulder weapons sit
## in the model's hands. The mount keeps the transform it was given relative to its pivot; that
## transform is re-applied relative to the matching bone (same rotation away from rest, origin at
## the bone's joint). A mount someone re-placed since our last write is re-read as authored.
func follow_mounts(mecha: Node3D) -> void:
	if _skeleton == null:
		return
	var sk := _skeleton
	for entry in MOUNT_PIVOTS:
		var pivot := mecha.get_node_or_null(String(entry[0])) as Node3D
		var idx := sk.find_bone(String(entry[1]))
		if pivot == null or idx < 0 or not _section_skinned(section_of_pivot(String(entry[0]))):
			continue
		var frame := _bone_frame(mecha, idx)
		for child in pivot.get_children():
			if not (child is Node3D) or not is_mount(child):
				continue
			var mount := child as Node3D
			# get_meta(key, null) counts as "no default" and errors, so test has_meta first.
			if not mount.has_meta("_skin_written") or not mount.has_meta("_skin_authored") \
					or not mount.transform.is_equal_approx(mount.get_meta("_skin_written")):
				mount.set_meta("_skin_authored", mount.transform)
			var authored: Transform3D = mount.get_meta("_skin_authored")
			mount.global_transform = frame * authored
			mount.set_meta("_skin_written", mount.transform)


## Puts every followed mount back on its pivot (leaving skinned-frame mode).
func release_mounts(mecha: Node3D) -> void:
	for entry in MOUNT_PIVOTS:
		var pivot := mecha.get_node_or_null(String(entry[0])) as Node3D
		if pivot == null:
			continue
		for child in pivot.get_children():
			if child is Node3D and child.has_meta("_skin_authored"):
				(child as Node3D).transform = child.get_meta("_skin_authored")
				child.remove_meta("_skin_authored")
				child.remove_meta("_skin_written")


## World frame that stands in for a pivot on bone `idx`: the pivot's rest orientation (the mech
## root's) turned by the bone's rotation away from its rest, with the origin at the bone's joint.
## Something placed relative to the pivot is re-placed relative to the bone as `frame * local`.
func _bone_frame(mecha: Node3D, idx: int) -> Transform3D:
	var sk := _skeleton
	var bone_world: Transform3D = sk.global_transform * sk.get_bone_global_pose(idx)
	var rest_world: Basis = (sk.global_transform * sk.get_bone_global_rest(idx)).basis.orthonormalized()
	var d_world: Basis = bone_world.basis.orthonormalized() * rest_world.inverse()
	return Transform3D(d_world * mecha.global_transform.basis, bone_world.origin)


## Carries each pivot's ArmorMesh onto the skinned bone it covers, the same way follow_mounts carries
## weapons: the container keeps its pivot-relative transform (read once), re-applied relative to the
## bone. When the armour content changes (first follow, slot rebuild, other model) FitCavity armour
## is refitted to the skinned segment it covers, measured at rest.
func follow_armor(mecha: Node3D) -> void:
	if _skeleton == null:
		return
	var sk := _skeleton
	for entry in ARMOR_FOLLOW:
		var pivot := mecha.get_node_or_null(String(entry[0])) as Node3D
		var idx := sk.find_bone(String(entry[1]))
		if pivot == null or idx < 0 or not _section_skinned(section_of_pivot(String(entry[0]))):
			continue
		var armor := pivot.get_node_or_null(ARMOR_NODE) as Node3D
		if armor == null:
			continue
		if not armor.has_meta("_skin_authored"):
			armor.set_meta("_skin_authored", armor.transform)
		var authored: Transform3D = armor.get_meta("_skin_authored")
		var key := _armor_key(armor)
		if not armor.has_meta("_skin_fit_key") or String(armor.get_meta("_skin_fit_key")) != key:
			_fit_armor_to_skin(mecha, armor, idx, authored, entry[2] as Array)
			armor.set_meta("_skin_fit_key", key)
		armor.global_transform = _bone_frame(mecha, idx) * authored


## Puts every carried ArmorMesh back on its pivot (leaving skinned-frame mode) and refits FitCavity
## armour to the pivot frame next to it.
func release_armor(mecha: Node3D) -> void:
	for entry in ARMOR_FOLLOW:
		var pivot := mecha.get_node_or_null(String(entry[0])) as Node3D
		if pivot == null:
			continue
		var armor := pivot.get_node_or_null(ARMOR_NODE) as Node3D
		if armor == null or not armor.has_meta("_skin_authored"):
			continue
		armor.transform = armor.get_meta("_skin_authored")
		armor.remove_meta("_skin_authored")
		if armor.has_meta("_skin_fit_key"):
			armor.remove_meta("_skin_fit_key")
		var frame := pivot.get_node_or_null("FrameMesh")
		if frame != null:
			ArmorFrameFit.fit_container(armor, ArmorFrameFit.frame_box(armor, frame))


## Fits `armor` (FitCavity only) to the skinned meshes named in `names`, in the armour's rest space:
## where the container sits when the bone is at rest.
func _fit_armor_to_skin(mecha: Node3D, armor: Node3D, idx: int, authored: Transform3D, names: Array) -> void:
	if ArmorFrameFit.find_cavity(armor) == null and ArmorFrameFit.find_room(armor) == null:
		return
	var seg := _skin_segment_world_aabb(names)
	if seg.size == Vector3.ZERO:
		return
	var rest_world: Transform3D = _skeleton.global_transform * _skeleton.get_bone_global_rest(idx)
	var container_rest := Transform3D(mecha.global_transform.basis, rest_world.origin) * authored
	ArmorFrameFit.fit_container(armor, ArmorFrameFit.xform_aabb(seg, container_rest.affine_inverse()))


## World bounds of the rig's skinned meshes named in `names` (bind pose, so the current pose of
## the skeleton does not change them).
func _skin_segment_world_aabb(names: Array) -> AABB:
	if _rig_meshes.is_empty() and _rig != null:
		_collect_meshes(_rig)
	var box := AABB()
	var any := false
	for mi in _rig_meshes:
		if not is_instance_valid(mi) or not _name_in(String(mi.name), names):
			continue
		var b := ArmorFrameFit.xform_aabb((mi as MeshInstance3D).get_aabb(), (mi as MeshInstance3D).global_transform)
		box = b if not any else box.merge(b)
		any = true
	return box


func _collect_meshes(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null \
				and not HIDDEN_HELPERS.has(str(child.name)):
			_rig_meshes.append(child)
		_collect_meshes(child)


static func _name_in(mesh_name: String, names: Array) -> bool:
	for n in names:
		var s := String(n)
		if mesh_name == s or mesh_name.begins_with(s + "_"):
			return true
	return false


## Identity of what the armour container holds plus the model it is fitted to: a slot rebuild
## replaces the children, a model switch changes the path, and either one triggers a refit.
func _armor_key(armor: Node3D) -> String:
	var ids := PackedStringArray([_model_path])
	for c in armor.get_children():
		ids.append(str(c.get_instance_id()))
	return ",".join(ids)


static func is_mount(node: Node) -> bool:
	var n := String(node.name)
	for prefix in MOUNT_PREFIXES:
		if n.begins_with(String(prefix)):
			return true
	return false


## Hides the parts of the model whose section the mech has lost. `is_hidden` maps a visual section
## to true when that section draws nothing (PartMeshManager.is_section_hidden).
func sync_sections(is_hidden: Callable, skinned: Array) -> void:
	if _rig == null:
		return
	var changed := false
	# A lost body hides the whole model, as before.
	var whole := bool(is_hidden.call("body"))
	if bool(_hidden_sections.get("_whole", false)) != whole:
		_hidden_sections["_whole"] = whole
		changed = true
	for section in SECTION_MESH_PREFIXES:
		# Hidden when the section is lost, or when its frame is not the skinned model's.
		var h := bool(is_hidden.call(section)) or not skinned.has(section)
		if bool(_hidden_sections.get(section, false)) != h:
			_hidden_sections[section] = h
			changed = true
	if changed:
		_apply_section_visibility(_rig)


func _apply_section_visibility(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D and not HIDDEN_HELPERS.has(str(child.name)):
			(child as MeshInstance3D).visible = not _mesh_hidden(str(child.name))
		_apply_section_visibility(child)


func _mesh_hidden(mesh_name: String) -> bool:
	# A leg unit model with its own pelvis (Heavy) replaces the Standard pelvis mesh of this rig.
	if _leg_unit_pelvis and mesh_name.begins_with("pelvis"):
		return true
	if bool(_hidden_sections.get("_whole", false)):
		return true
	for section in SECTION_MESH_PREFIXES:
		if not bool(_hidden_sections.get(section, false)):
			continue
		for prefix in SECTION_MESH_PREFIXES[section]:
			if mesh_name.begins_with(String(prefix)):
				return true
	return false


## Hides the pivot-owned frame visuals of `mecha` (this model draws the frame instead). The armour,
## weapon mounts and child pivots stay visible (armour rides the bones, see follow_armor).
## Idempotent; PartMeshManager rebuilds re-show them.
static func hide_pivot_visuals(mecha: Node3D, skinned: Array = ALL_SECTIONS, is_hidden: Callable = Callable()) -> void:
	for path in PIVOT_NODES:
		var section := section_of_pivot(String(path))
		var lost := is_hidden.is_valid() and bool(is_hidden.call(section))
		var show := not skinned.has(section) and not lost
		var pivot := mecha.get_node_or_null(String(path))
		if pivot == null:
			continue
		for vis_name in PIVOT_VISUAL_NAMES:
			var n := pivot.get_node_or_null(String(vis_name)) as Node3D
			if n != null and n.visible != show:
				n.visible = show


## Hides the skinned model. The pivot pose takes over again.
func hide_rig() -> void:
	_clip = ""
	if _rig != null:
		_rig.visible = false


func is_showing() -> bool:
	return _rig != null and _rig.visible


func get_skeleton() -> Skeleton3D:
	_ensure_rig()
	return _skeleton


static func _set_bone_global_rotation(sk: Skeleton3D, idx: int, global_rot: Basis) -> void:
	var parent := sk.get_bone_parent(idx)
	var parent_basis := Basis.IDENTITY
	if parent >= 0:
		parent_basis = sk.get_bone_global_pose(parent).basis.orthonormalized()
	var local: Basis = parent_basis.inverse() * global_rot
	sk.set_bone_pose_rotation(idx, local.get_rotation_quaternion())


func _ensure_rig() -> bool:
	if _rig != null:
		return _player != null
	var packed: PackedScene = _packed_by_path.get(_model_path, null)
	if packed == null:
		if not ResourceLoader.exists(_model_path):
			return false
		packed = load(_model_path) as PackedScene
		_packed_by_path[_model_path] = packed
	if packed == null or not packed.can_instantiate():
		return false
	_rig = packed.instantiate() as Node3D
	if _rig == null:
		return false
	add_child(_rig)
	_rig.scale = Vector3.ONE * DISPLAY_SCALE
	_rig.position = Vector3(0.0, DISPLAY_Y_OFFSET, 0.0)
	_rig.visible = false
	_player = _find_player(_rig)
	_skeleton = _find_skeleton(_rig)
	if _player != null:
		_player.playback_process_mode = AnimationPlayer.ANIMATION_PROCESS_MANUAL
	_hide_helpers(_rig)
	_hidden_sections.clear()
	return _player != null


func _hide_helpers(node: Node) -> void:
	for child in node.get_children():
		if child is Node3D and HIDDEN_HELPERS.has(str(child.name)):
			(child as Node3D).visible = false
		_hide_helpers(child)


static func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var f := _find_player(c)
		if f != null:
			return f
	return null


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var f := _find_skeleton(c)
		if f != null:
			return f
	return null
