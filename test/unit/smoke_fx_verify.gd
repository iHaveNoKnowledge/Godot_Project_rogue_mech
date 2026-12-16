extends Node

## Smoke and dust must be flipbook sprites, never solid sphere meshes, and
## one-shot bursts must clean themselves up.

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("SMOKE_TEST OK: " + test_name)
	else:
		_fails += 1
		printerr("SMOKE_TEST FAIL: " + test_name)


func _has_sphere(node: Node) -> bool:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh is SphereMesh:
		return true
	if node is GPUParticles3D and (node as GPUParticles3D).draw_pass_1 is SphereMesh:
		return true
	for child in node.get_children():
		if _has_sphere(child):
			return true
	return false


func _check_burst(root: Node3D, label: String) -> void:
	_check(root.get_child_count() == 1 and root.get_child(0) is GPUParticles3D, label + " is a single particle node")
	_check(not _has_sphere(root), label + " has no sphere mesh")
	var node := root.get_child(0) as GPUParticles3D
	_check(node != null and node.draw_pass_1 != null and node.draw_pass_1.surface_get_material(0) is ShaderMaterial, label + " draws with the smoke shader")
	_check(node != null and node.emitting and node.one_shot, label + " is emitting once")


func _ready() -> void:
	var plume := Node3D.new()
	add_child(plume)
	EffectFactory.spawn_smoke_plume(get_tree(), Vector3(2, 1, 0), 5, 0.1, 0.2, 0.2, Color(0.2, 0.2, 0.2, 0.8), plume)
	_check_burst(plume, "Smoke plume")
	_check((plume.get_child(0) as Node3D).global_position.is_equal_approx(Vector3(2, 1, 0)), "Smoke plume sits at the requested position")

	var dust := Node3D.new()
	add_child(dust)
	EffectFactory.spawn_dust_puffs(get_tree(), Vector3.ZERO, 8, 0.2, 0.4, 2.0, 3.5, Color(0.75, 0.7, 0.65, 0.7), 0.2, dust)
	_check_burst(dust, "Dust ring")

	var manager := EffectManager.new()
	add_child(manager)
	EffectManager.spawn_ground_dust(Vector3.ZERO)
	_check_burst(manager, "Ground dust")

	var limb := Node3D.new()
	add_child(limb)
	var emitter := EffectFactory.spawn_damaged_smoke_emitter(limb)
	_check(not _has_sphere(limb), "Damaged emitter has no sphere mesh")
	_check(emitter.get_child(0) is GPUParticles3D and not (emitter.get_child(0) as GPUParticles3D).one_shot, "Damaged emitter runs continuously")

	# Fire
	var fire := Node3D.new()
	add_child(fire)
	EffectFactory.spawn_fire_burst(get_tree(), Vector3.ZERO, 0.8, 0.2, 6.0, fire)
	_check(not _has_sphere(fire), "Fire burst has no sphere mesh")

	# Direction: ejecta always leaves the surface it came out of
	var wall_normal := Vector3(0, 0, 1)
	var head_on := SmokeFX.ejecta_direction(Vector3(0, 0, -1), wall_normal)
	_check(head_on.is_equal_approx(wall_normal), "Head-on hit throws dust straight back")
	var glancing := SmokeFX.ejecta_direction(Vector3(1, 0, -0.3), wall_normal)
	_check(glancing.dot(wall_normal) > 0.3 and glancing.x > 0.1, "Glancing hit throws dust out and onward")
	var jet := Node3D.new()
	add_child(jet)
	EffectFactory.spawn_impact_dust(get_tree(), Vector3.ZERO, Vector3(0, 0, -1), wall_normal, false, jet)
	_check_burst(jet, "Impact dust")
	_check(((jet.get_child(0) as GPUParticles3D).process_material as ParticleProcessMaterial).direction.z > 0.9, "Impact dust particles fly opposite the bullet")
	for i in 60:
		EffectFactory.spawn_impact_dust(get_tree(), Vector3.ZERO, Vector3(0, 0, -1), wall_normal, true, jet)
	_check(jet.get_child_count() <= SmokeFX.MAX_JETS, "Rapid fire is capped")

	# Exit plume: leaves the far side of the body, still travelling with the bullet
	var body := Node3D.new()
	add_child(body)
	body.position = Vector3(10, 0, 0)
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 1.0
	capsule.height = 4.0
	col.shape = capsule
	col.position = Vector3(0, 2, 0)
	body.add_child(col)
	var exit := SmokeFX.exit_point(body, Vector3(7, 2.2, 0), Vector3.RIGHT)
	_check(exit.is_equal_approx(Vector3(11, 2.2, 0)), "Exit point is on the far side of the capsule")
	exit = SmokeFX.exit_point(body, Vector3(7, 2.2, 2.0), Vector3.RIGHT)
	_check(exit.x > 10.5 and Vector2(exit.x - 10.0, exit.z).length() <= 1.01, "Off-centre hit still exits from the body")
	exit = SmokeFX.exit_point(body, Vector3(10, 6, 0), Vector3.DOWN)
	_check(exit.is_finite(), "Shot from straight above is handled")
	SmokeFX._live_jets.clear()
	var out := Node3D.new()
	add_child(out)
	EffectFactory.spawn_exit_dust(get_tree(), exit, Vector3.RIGHT, 1.0, out)
	_check_burst(out, "Exit dust")
	_check(((out.get_child(0) as GPUParticles3D).process_material as ParticleProcessMaterial).direction.x > 0.9, "Exit dust flies with the bullet")

	await get_tree().create_timer(2.0).timeout
	_check(plume.get_child_count() == 0 and dust.get_child_count() == 0 and jet.get_child_count() == 0, "Finished bursts free themselves")
	_check(emitter.get_child_count() == 1, "Damaged emitter is still there")

	print("SMOKE_TEST RESULT: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
