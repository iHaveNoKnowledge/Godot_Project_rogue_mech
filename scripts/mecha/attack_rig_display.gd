class_name AttackRigDisplay
extends Node3D

## Shows a Mech_Attack* swing on the skinned innerframe model (innerframe_attack_clips.glb).
##
## The pivot-based armor cannot follow a swing: the armor plates are not skinned to the rig, so
## they drift off the joints when the body bends. The skinned model deforms with its skeleton, so
## during a swing MechaAnimation hides the armor/frame sockets and shows this model instead.
##
## Child of the mech root, so it shares the mech's transform and ROOT_SCALE. Timing comes from
## MechaActionAnimator; this node only samples the clip at the time it is given.

const ATTACK_GLB := "res://scenes/mecha/animations/innerframe_attack_clips.glb"
# Fit to the mech's pivot layout (mech-local units, measured): the innerframe rig is taller and wider
# than the pivots (rig head 5.81 vs pivot head 4.38, rig torso 5.18 vs Body 3.84). A uniform 0.75 puts
# the head at 4.36 and the torso at 3.88, against 4.38 and 3.84 on the pivots.
const DISPLAY_SCALE := 0.75
const DISPLAY_Y_OFFSET := -0.03
# Extra, non-skinned helper nodes in the GLB that should never be drawn on the mech.
const HIDDEN_HELPERS: Array = ["monitor"]

# Loaded once for every mech; each mech instantiates its own copy.
static var _packed: PackedScene = null

var _rig: Node3D = null
var _player: AnimationPlayer = null
var _clip: String = ""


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


## Hides the skinned model. The pivot pose takes over again.
func hide_rig() -> void:
	_clip = ""
	if _rig != null:
		_rig.visible = false


func is_showing() -> bool:
	return _rig != null and _rig.visible


func _ensure_rig() -> bool:
	if _rig != null:
		return _player != null
	if _packed == null:
		if not ResourceLoader.exists(ATTACK_GLB):
			return false
		_packed = load(ATTACK_GLB) as PackedScene
	if _packed == null or not _packed.can_instantiate():
		return false
	_rig = _packed.instantiate() as Node3D
	if _rig == null:
		return false
	add_child(_rig)
	_rig.scale = Vector3.ONE * DISPLAY_SCALE
	_rig.position = Vector3(0.0, DISPLAY_Y_OFFSET, 0.0)
	_rig.visible = false
	_player = _find_player(_rig)
	if _player != null:
		_player.playback_process_mode = AnimationPlayer.ANIMATION_PROCESS_MANUAL
	_hide_helpers(_rig)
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
