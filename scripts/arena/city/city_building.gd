class_name CityBuilding
extends DestructibleBuilding

## A downtown building. Every one shares a unit box and one material, so the renderer can draw them
## together. Size, seed and damage travel as instance values.

var _look := Vector4.ZERO
var _seed := 0.0
# Setbacks on the roof of taller buildings. They vanish when it comes down.
var _tiers: Array[Node3D] = []


func setup_city(size: Vector3, part_seed: int, scars: float) -> void:
	_rubble_spread = 1.0
	_seed = float(part_seed % 10007) / 10007.0
	setup_building(size, CityMeshes.material("city_building"), clampf(90.0 + size.x * size.y * size.z * 0.03, 140.0, 340.0))
	_look.x = scars
	_mesh_instance.mesh = CityMeshes.box()
	_mesh_instance.scale = size
	_mesh_full_scale_y = size.y
	_apply_look(_mesh_instance, size)
	if size.y >= 24.0 and part_seed % 3 != 0:
		_add_tier(Vector3(size.x * 0.66, 8.0, size.z * 0.66), size.y)
	elif part_seed % 2 == 0:
		_add_tier(Vector3(2.6, 2.0, 2.6), size.y, Vector3(size.x * 0.2, 0, size.z * -0.2))


func _add_tier(size: Vector3, base: float, offset := Vector3.ZERO) -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = CityMeshes.box()
	mesh.material_override = _original_mat
	mesh.scale = size
	mesh.position = offset + Vector3(0, base + size.y * 0.5, 0)
	_apply_look(mesh, size)
	# No shop fronts up there.
	mesh.set_instance_shader_parameter("b_look", Vector4(_look.x, 0, 0, 1))
	add_child(mesh)
	_tiers.append(mesh)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = mesh.position
	add_child(col)
	_tiers.append(col)


func _apply_look(mesh: MeshInstance3D, size: Vector3) -> void:
	mesh.set_instance_shader_parameter("b_size", Vector4(size.x, size.y, size.z, _seed))
	mesh.set_instance_shader_parameter("b_look", _look)


func _set_look(look: Vector4) -> void:
	_look = look
	_mesh_instance.set_instance_shader_parameter("b_look", look)


# Flash through an instance value: swapping the material would take this building out of its batch.
func _flash_hit_feedback() -> void:
	if _is_flashing or not is_inside_tree():
		return
	_is_flashing = true
	_set_look(Vector4(maxf(_look.x, 1.0 - current_hp / max_hp), _look.y, 0.5, 0.0))
	var tween := create_tween()
	tween.tween_interval(0.06)
	tween.tween_callback(func():
		_is_flashing = false
		_set_look(Vector4(_look.x, _look.y, 0.0, 0.0)))


func collapse() -> void:
	if is_destroyed:
		return
	super.collapse()
	_drop_tiers()
	_set_look(Vector4(1.0, 1.0, 0.0, 0.0))
	if EffectManager.instance != null:
		for i in 3:
			SmokeFX.spawn_plume(EffectManager.instance, global_position + Vector3(randf_range(-0.4, 0.4) * building_size.x, 3.0, randf_range(-0.4, 0.4) * building_size.z),
				9, 3.0, 6.0, 2.6, Color(0.50, 0.46, 0.40, 0.75), 80.0)


## Starts the battle already in ruins: no blast, no animation.
func start_collapsed() -> void:
	is_destroyed = true
	remove_from_group("concealment")
	_drop_tiers()
	_mesh_instance.scale.y = RUBBLE_HEIGHT
	_mesh_instance.position.y = RUBBLE_HEIGHT * 0.5
	_box_shape.size.y = RUBBLE_HEIGHT
	_collision_shape.position.y = RUBBLE_HEIGHT * 0.5
	_set_look(Vector4(1.0, 1.0, 0.0, 0.0))


func _drop_tiers() -> void:
	for t in _tiers:
		if t is CollisionShape3D:
			(t as CollisionShape3D).set_deferred("disabled", true)
		else:
			t.visible = false
