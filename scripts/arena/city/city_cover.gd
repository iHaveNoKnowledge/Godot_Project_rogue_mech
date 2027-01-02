class_name CityCover
extends "res://scripts/arena/cover_object.gd"

## Barriers, planters and containers: the usual cover rules, drawn with the shared concrete shader.

signal removed

var _mesh: MeshInstance3D
var _look := Vector4.ZERO


func setup_cover(size: Vector3, tint: float, hp: float, type: String) -> void:
	max_hp = hp
	cover_type = type
	_look.y = tint
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position.y = size.y * 0.5
	add_child(col)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = CityMeshes.box()
	_mesh.material_override = CityMeshes.material("city_concrete")
	_mesh.scale = size
	_mesh.position.y = size.y * 0.5
	_mesh.set_instance_shader_parameter("c_size", Vector4(size.x, size.y, size.z, 0.0))
	_mesh.set_instance_shader_parameter("c_look", _look)
	add_child(_mesh)


# The base class tints a private StandardMaterial3D. This one cracks the shared shader instead.
func _find_mesh() -> void:
	pass


func _update_visual() -> void:
	_look.x = clampf(1.0 - current_hp / max_hp, 0.0, 1.0)
	_mesh.set_instance_shader_parameter("c_look", _look)


func _destroy() -> void:
	if is_queued_for_deletion():
		return
	super._destroy()
	removed.emit()
