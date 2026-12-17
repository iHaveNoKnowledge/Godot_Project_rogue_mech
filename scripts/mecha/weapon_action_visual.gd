class_name WeaponActionVisual
extends Node3D

## Presentation-only driver for authored weapon models that ship "fire" and
## "reload" clips (slide / bolt / magazine motion). It never decides whether a
## shot or a reload happens: WeaponManager owns that and only notifies this node.

const CLIP_FIRE := &"fire"
const CLIP_RELOAD := &"reload"

## Parts thrown away by a reload: the box magazine, or the shells of a break action.
@export var ejected_parts: PackedStringArray = ["Magazine"]
## Seconds into the authored "reload" clip. The old parts are clear of the gun at
## eject_time and handed to physics; fresh ones enter the clip at return_time.
@export var eject_time: float = 0.2667
@export var return_time: float = 0.6667

var _player: AnimationPlayer = null
var _ejected: Array[Node3D] = []
var _dropped: bool = false


func _ready() -> void:
	_player = _find_player()
	for part_name in ejected_parts:
		var part := find_child(part_name, true, false) as Node3D
		if part != null:
			_ejected.append(part)
	set_process(false)


func _process(_delta: float) -> void:
	_update_ejected()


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
	_dropped = false
	_set_ejected_visible(true)
	set_process(true)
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
	_set_ejected_visible(true)
	set_process(false)


func _update_ejected() -> void:
	if _player == null or not _player.is_playing() or _player.current_animation != CLIP_RELOAD:
		_set_ejected_visible(true)
		set_process(false)
		return
	var time := _player.current_animation_position
	if not _dropped and time >= eject_time:
		_dropped = true
		if time < return_time:
			for part in _ejected:
				DroppedMagazine.spawn_from(part, get_tree().current_scene, _find_holder())
	_set_ejected_visible(time < eject_time or time >= return_time)


func _set_ejected_visible(shown: bool) -> void:
	for part in _ejected:
		part.visible = shown


## The mech (character body) carrying this gun, or null in previews and tests.
func _find_holder() -> Node3D:
	var node := get_parent()
	while node != null:
		if node is CharacterBody3D:
			return node
		node = node.get_parent()
	return null


func _has_clip(clip: StringName) -> bool:
	if _player == null:
		_player = _find_player()
	return _player != null and _player.has_animation(clip)


func _find_player() -> AnimationPlayer:
	var found := find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null
