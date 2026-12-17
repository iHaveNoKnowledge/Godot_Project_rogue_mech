extends Node
## ROCKET BAZOOKA VERIFY — the bazooka flies as a rocket, never bounces, and detonates on any hit.
##
## 1. The bazooka builds a ROCKET projectile with a real blast radius and no ricochet.
## 2. A rocket that meets cover is destroyed there (it cannot bounce), even with ricochet forced on.
## 3. A bullet with the same ricochet roll still bounces (control: proves the test can see a bounce).
## 4. Rocket smoke is soft and light grey, not a round black blob.

const ProjectileScript = preload("res://scripts/systems/projectile.gd")
const WeaponCoreScript = preload("res://scripts/systems/weapon_core.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("ROCKET OK: " + name)
	else:
		_fails += 1
		printerr("ROCKET FAIL: " + name)


func _make_wall() -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = 2
	wall.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 6, 0.5)
	cs.shape = box
	wall.add_child(cs)
	wall.position = Vector3(0, 2, -4)
	add_child(wall)
	return wall


func _shot(rocket: bool, ricochet: float) -> CharacterBody3D:
	var p := CharacterBody3D.new()
	p.set_script(ProjectileScript)
	p.collision_layer = 0
	p.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.1
	cs.shape = sph
	p.add_child(cs)
	p.rocket = rocket
	p.ricochet_chance = ricochet
	p.speed = 40.0
	p.direction = Vector3(0, 0, -1)
	p.lifetime = 5.0
	p.damage = 1.0
	p.explosion_radius = 3.5
	add_child(p)
	p.global_position = Vector3(0, 2, 0)
	return p


func _run_into_wall(rocket: bool, ricochet: float) -> bool:
	var wall := _make_wall()
	var p := _shot(rocket, ricochet)
	var gone := false
	for i in range(40):
		await get_tree().physics_frame
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			gone = true
			break
	if is_instance_valid(p) and not gone:
		p.queue_free()
	wall.queue_free()
	await get_tree().process_frame
	return gone


func _ready() -> void:
	# 1. Bazooka build
	var bazooka := load("res://resources/mech/stock/weapon_pilot_bazooka.tres") as WeaponPart
	var core: WeaponCore = WeaponCoreScript.from_weapon(bazooka)
	_check(core.projectile_style == WeaponCoreScript.Style.ROCKET, "bazooka fires the ROCKET projectile style")
	_check(core.rocket, "bazooka core is flagged as a rocket")
	_check(core.explosion_radius >= 3.0, "bazooka blast radius is at least 3 m (%.1f)" % core.explosion_radius)
	_check(is_equal_approx(core.ricochet_chance, 0.0), "bazooka rounds never ricochet")

	# 2. Rocket stops at cover even with ricochet forced on
	var rocket_gone := await _run_into_wall(true, 1.0)
	_check(rocket_gone, "a rocket that hits cover is destroyed there (no bounce)")

	# 3. Control: an ordinary bullet with the same forced ricochet bounces and survives
	var bullet_gone := await _run_into_wall(false, 1.0)
	_check(not bullet_gone, "control: a bullet with ricochet forced on bounces and survives")

	# 4. Rocket smoke is light grey, soft and billboarded
	var holder := Node3D.new()
	add_child(holder)
	EffectFactory.spawn_smoke_cloud(get_tree(), Vector3.ZERO, 4, 0.3, 0.6, 1.0, holder)
	await get_tree().process_frame
	# One particle node draws every puff
	var puffs := holder.get_child(0) as GPUParticles3D if holder.get_child_count() > 0 else null
	_check(puffs != null and puffs.amount >= 4, "smoke cloud spawns the requested puffs")
	var ok_mat := false
	if puffs != null and puffs.draw_pass_1 != null:
		var mat := puffs.draw_pass_1.surface_get_material(0) as ShaderMaterial
		var c := (puffs.process_material as ParticleProcessMaterial).color
		# The smoke_puff shader turns every sprite to the camera
		ok_mat = mat != null and mat.shader == SmokeFX.SHADER \
			and mat.get_shader_parameter("flipbook") != null and (c.r + c.g + c.b) / 3.0 > 0.35
	_check(ok_mat, "smoke puffs are billboarded, textured, and light grey (not black)")
	holder.queue_free()

	print("ROCKET_BAZOOKA_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
