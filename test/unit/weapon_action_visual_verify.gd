extends Node3D

## Submachine Gun Mk I: authored model, muzzle marker, and slide/magazine clips.
## Firing must move only the slide; reloading must move the magazine and end seated.

const SMG := "res://resources/mech/stock/weapon_submachine_gun.tres"

var _checks: int = 0
var _fails: int = 0


func _check(condition: bool, msg: String) -> void:
	_checks += 1
	if condition:
		print("ACTION_VISUAL_OK: %s" % msg)
	else:
		_fails += 1
		print("ACTION_VISUAL_FAIL: %s" % msg)


func _ready() -> void:
	_check(is_equal_approx(WeaponActionVisual.fire_speed(0.1, 0.1), 1.0), "fire clip runs 1x at its own rate")
	_check(is_equal_approx(WeaponActionVisual.fire_speed(0.1, 0.05), 2.0), "fire clip speeds up for faster guns")
	_check(is_equal_approx(WeaponActionVisual.fire_speed(0.1, 0.5), 1.0), "fire clip never drags on slow guns")
	_check(is_equal_approx(WeaponActionVisual.reload_speed(1.4, 2.8), 0.5), "reload clip stretches to reload_time")

	var weapon: WeaponPart = load(SMG)
	_check(weapon != null and weapon.mesh_scene != null, "SMG resource has its authored model")
	var mount := WeaponVisualFactory.build(weapon)
	add_child(mount)
	await get_tree().process_frame

	var muzzle := WeaponVisualFactory.find_muzzle_node(mount)
	_check(muzzle != null and muzzle.name == "Muzzle" and muzzle.position.z < -1.0, "authored Muzzle sits in front (-Z)")
	var visual := WeaponActionVisual.find_in(mount)
	_check(visual != null, "action visual found under the mount")
	var players := mount.find_children("*", "AnimationPlayer", true, false)
	var slide := mount.find_child("Slide", true, false) as Node3D
	var magazine := mount.find_child("Magazine", true, false) as Node3D
	_check(players.size() == 1 and slide != null and magazine != null, "model has AnimationPlayer, Slide and Magazine")

	if visual != null and players.size() == 1 and slide != null and magazine != null:
		var player := players[0] as AnimationPlayer
		_check(player.has_animation("fire") and player.has_animation("reload"), "fire and reload clips imported")
		var slide_rest := slide.position
		var mag_rest := magazine.position

		visual.play_fire(weapon.fire_rate)
		player.seek(1.0 / 30.0, true)
		_check(slide.position.distance_to(slide_rest) > 0.02, "slide travels on fire")
		_check(magazine.position.is_equal_approx(mag_rest), "magazine stays put on fire")

		visual.play_reload(weapon.reload_time)
		player.seek(0.4, true)
		_check(magazine.position.distance_to(mag_rest) > 0.05, "magazine leaves the gun on reload")
		visual.play_fire(weapon.fire_rate)
		player.seek(player.current_animation_length, true)
		_check(magazine.position.distance_to(mag_rest) < 0.001, "a shot right after reload finds the magazine seated")
		_check(slide.position.distance_to(slide_rest) < 0.001, "slide returns home")

	var mg: WeaponPart = load("res://resources/mech/stock/weapon_machine_gun.tres")
	var plain := WeaponVisualFactory.build(mg)
	add_child(plain)
	_check(WeaponActionVisual.find_in(plain) == null, "procedural weapons have no action visual")

	print("ACTION_VISUAL_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
