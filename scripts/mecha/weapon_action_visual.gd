class_name WeaponActionVisual
extends Node3D

## Presentation-only driver for authored weapon models that ship "fire" and
## "reload" clips (slide / bolt / magazine motion). It never decides whether a
## shot or a reload happens: WeaponManager owns that and only notifies this node.

const CLIP_FIRE := &"fire"
const CLIP_RELOAD := &"reload"

var _player: AnimationPlayer = null


func _ready() -> void:
	_player = _find_player()


## One slide/bolt cycle. Sped up when the gun fires faster than the clip is long
## so the slide is always home before the next round.
func play_fire(fire_interval: float) -> void:
	if not _has_clip(CLIP_FIRE):
		return
	_finish_reload()
	_player.stop(true)
	_player.play(CLIP_FIRE, -1.0, fire_speed(_player.get_animation(CLIP_FIRE).length, fire_interval))


## Magazine swap, stretched or squeezed to the weapon's own reload time.
func play_reload(duration: float) -> void:
	if not _has_clip(CLIP_RELOAD):
		return
	_player.stop(true)
	_player.play(CLIP_RELOAD, -1.0, reload_speed(_player.get_animation(CLIP_RELOAD).length, duration))


static func fire_speed(clip_length: float, fire_interval: float) -> float:
	if fire_interval <= 0.0:
		return 1.0
	return maxf(clip_length / fire_interval, 1.0)


static func reload_speed(clip_length: float, duration: float) -> float:
	if duration <= 0.0:
		return 1.0
	return clip_length / duration


## Returns the driver under a weapon mount, or null for models without clips.
static func find_in(root: Node) -> WeaponActionVisual:
	if root == null or not is_instance_valid(root) or root.is_queued_for_deletion():
		return null
	if root is WeaponActionVisual:
		return root
	for child in root.get_children():
		var found := find_in(child)
		if found != null:
			return found
	return null


## "fire" has no magazine track, so a shot that cuts in on the last frames of a
## reload must first put the magazine in its seat.
func _finish_reload() -> void:
	if _player.is_playing() and _player.current_animation == CLIP_RELOAD:
		_player.seek(_player.current_animation_length, true)


func _has_clip(clip: StringName) -> bool:
	if _player == null:
		_player = _find_player()
	return _player != null and _player.has_animation(clip)


func _find_player() -> AnimationPlayer:
	var found := find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null
