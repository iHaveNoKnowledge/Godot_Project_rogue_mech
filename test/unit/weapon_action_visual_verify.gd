extends Node3D

## M12 Hornet (MK1) / M12A1 Hornet (MK2) submachine guns: authored models, muzzle marker, and action clips.
## Firing must move only the slide (MK1) or rear bolt (MK2); reloading must move
## the magazine and end with it seated.

const SMG := "res://resources/mech/stock/weapon_m12_hornet.tres"
const SMG_MK2 := "res://resources/mech/stock/weapon_m12a1_hornet.tres"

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

	await _verify_model("MK1", SMG, "Slide", ["Frame"])
	await _verify_model("MK2", SMG_MK2, "Bolt", ["Body"])
	await _verify_break_action()

	var mg: WeaponPart = load("res://resources/mech/stock/weapon_machine_gun.tres")
	var plain := WeaponVisualFactory.build(mg)
	add_child(plain)
	_check(WeaponActionVisual.find_in(plain) == null, "procedural weapons have no action visual")

	print("ACTION_VISUAL_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _verify_model(label: String, path: String, mover_name: String, static_names: Array) -> void:
	var weapon: WeaponPart = load(path)
	_check(weapon != null and weapon.mesh_scene != null, "%s: resource has its authored model" % label)
	if weapon == null:
		return
	var mount := WeaponVisualFactory.build(weapon)
	add_child(mount)
	await get_tree().process_frame

	var muzzle := WeaponVisualFactory.find_muzzle_node(mount)
	_check(muzzle != null and muzzle.name == "Muzzle" and muzzle.position.z < -1.0, "%s: authored Muzzle sits in front (-Z)" % label)
	var visual := WeaponActionVisual.find_in(mount)
	var players := mount.find_children("*", "AnimationPlayer", true, false)
	var mover := mount.find_child(mover_name, true, false) as Node3D
	var magazine := mount.find_child("Magazine", true, false) as Node3D
	var complete := visual != null and players.size() == 1 and mover != null and magazine != null
	_check(complete, "%s: has action visual, AnimationPlayer, %s and Magazine" % [label, mover_name])
	if not complete:
		mount.queue_free()
		return

	var player := players[0] as AnimationPlayer
	_check(player.has_animation("fire") and player.has_animation("reload"), "%s: fire and reload clips imported" % label)
	var mover_rest := mover.position
	var mag_rest := magazine.position
	var static_rest := {}
	for n in static_names:
		var part := mount.find_child(n, true, false) as Node3D
		_check(part != null, "%s: static part %s exists" % [label, n])
		if part != null:
			static_rest[part] = part.position

	visual.play_fire(weapon.fire_rate)
	player.seek(1.0 / 30.0, true)
	_check(mover.position.distance_to(mover_rest) > 0.02, "%s: %s travels on fire" % [label, mover_name])
	_check(magazine.position.is_equal_approx(mag_rest), "%s: magazine stays put on fire" % label)
	for part in static_rest:
		_check(part.position.is_equal_approx(static_rest[part]), "%s: %s stays put on fire" % [label, part.name])

	visual.play_reload(weapon.reload_time)
	player.seek(0.4, true)
	_check(magazine.position.distance_to(mag_rest) > 0.05, "%s: magazine leaves the gun on reload" % label)
	visual._process(0.0)
	var dropped := _live_dropped()
	_check(dropped.size() == 1 and not magazine.visible, "%s: old magazine becomes one physics body" % label)
	if dropped.size() == 1:
		var body := dropped[0] as RigidBody3D
		_check(body.collision_layer == 0 and body.collision_mask == 2, "%s: dropped magazine only touches the environment" % label)
		_check(body.global_basis.get_scale().is_equal_approx(Vector3.ONE), "%s: dropped body is unscaled" % label)
	player.seek(0.8, true)
	visual._process(0.0)
	_check(magazine.visible and _live_dropped().size() == 1, "%s: fresh magazine shows and nothing drops twice" % label)
	visual.play_fire(weapon.fire_rate)
	player.seek(player.current_animation_length, true)
	_check(magazine.position.distance_to(mag_rest) < 0.001, "%s: a shot right after reload finds the magazine seated" % label)
	_check(mover.position.distance_to(mover_rest) < 0.001, "%s: %s returns home" % [label, mover_name])

	for i in range(DroppedMagazine.MAX_ON_GROUND + 3):
		DroppedMagazine.spawn_from(magazine, self, null)
	_check(_live_dropped().size() == DroppedMagazine.MAX_ON_GROUND, "%s: magazines on the ground are capped" % label)
	for body in _live_dropped():
		body.queue_free()
	mount.queue_free()


## Sawed-off: hammers move on fire; a reload breaks the barrels open, throws both
## shells, and ends closed and loaded.
func _verify_break_action() -> void:
	var weapon: WeaponPart = load("res://resources/mech/stock/weapon_sawed_off.tres")
	_check(weapon.max_ammo == 2, "SAWED: one round per barrel by default")
	_check(not weapon.ejects_shell_casing(), "SAWED: no casing per shot, shells leave on reload")
	var mount := WeaponVisualFactory.build(weapon)
	add_child(mount)
	await get_tree().process_frame
	var visual := WeaponActionVisual.find_in(mount)
	var players := mount.find_children("*", "AnimationPlayer", true, false)
	var barrels := mount.find_child("Barrels", true, false) as Node3D
	var hammers := mount.find_child("Hammers", true, false) as Node3D
	var shell := mount.find_child("ShellL", true, false) as Node3D
	var complete := visual != null and players.size() == 1 and barrels != null and hammers != null and shell != null
	_check(complete, "SAWED: authored model has Barrels, Hammers and shells")
	if not complete:
		mount.queue_free()
		return

	var player := players[0] as AnimationPlayer
	var barrels_rest := barrels.quaternion
	var hammers_rest := hammers.quaternion
	visual.play_fire(weapon.fire_rate)
	player.seek(1.0 / 30.0, true)
	_check(hammers.quaternion.angle_to(hammers_rest) > 0.1, "SAWED: hammers fall on fire")
	_check(barrels.quaternion.angle_to(barrels_rest) < 0.01, "SAWED: barrels stay closed on fire")

	visual.play_reload(weapon.reload_time)
	player.seek(0.5, true)
	visual._process(0.0)
	_check(barrels.quaternion.angle_to(barrels_rest) > 0.4, "SAWED: barrels break open on reload")
	_check(_live_dropped().size() == 2 and not shell.visible, "SAWED: both spent shells drop")
	player.seek(1.4, true)
	visual._process(0.0)
	_check(shell.visible and barrels.quaternion.angle_to(barrels_rest) < 0.01, "SAWED: closed and loaded at the end")
	for body in _live_dropped():
		body.queue_free()
	mount.queue_free()


func _live_dropped() -> Array:
	return get_tree().get_nodes_in_group(DroppedMagazine.GROUP).filter(
		func(node: Node) -> bool: return not node.is_queued_for_deletion())
