class_name CityCar
extends StaticBody3D

## A parked car. Enough damage sets it alight, and a moment later it blows up and leaves a husk.

signal blew_up(where: Vector3)

const HP := 70.0
const BURN_TIME := 1.6
const BLAST_DAMAGE := 45.0
const BLAST_RADIUS := 7.0
const PAINTS := [Color(0.50, 0.16, 0.11), Color(0.16, 0.27, 0.36), Color(0.56, 0.54, 0.48),
	Color(0.24, 0.26, 0.24), Color(0.54, 0.40, 0.14), Color(0.30, 0.34, 0.22)]

var hp := HP
var is_burning := false
var is_wreck := false
var _mesh: MeshInstance3D
var _paint := Color.WHITE


func setup_car(size: Vector3, part_seed: int) -> void:
	collision_layer = 2
	collision_mask = 1
	add_to_group("cover")
	add_to_group("solid_obstacle")
	add_to_group("no_ground_settle")
	_paint = PAINTS[part_seed % PAINTS.size()]
	_paint.a = 0.0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position.y = size.y * 0.5
	add_child(col)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = CityMeshes.prop(CityPart.Kind.CAR)
	_mesh.material_override = CityMeshes.material("city_prop")
	_mesh.set_instance_shader_parameter("p_paint", _paint)
	add_child(_mesh)


func ram_by_mecha(speed: float) -> void:
	take_damage(speed * 3.0, "ram")


func take_damage(amount: float, _type := "kinetic") -> void:
	if is_burning or is_wreck:
		return
	hp -= amount
	if hp > 0.0:
		return
	is_burning = true
	if EffectManager.instance != null:
		SmokeFX.spawn_fire(EffectManager.instance, global_position + Vector3(0, 1.4, 0), 10, 0.5, 1.1, BURN_TIME)
		SmokeFX.spawn_plume(EffectManager.instance, global_position + Vector3(0, 2.0, 0), 10, 0.7, 1.6, BURN_TIME + 0.8, Color(0.12, 0.12, 0.12, 0.8))
	# A tween belongs to this node, so leaving the battle while it burns cancels the blast.
	var tween := create_tween()
	tween.tween_interval(BURN_TIME)
	tween.tween_callback(_blow_up)


func _blow_up() -> void:
	start_wrecked()
	var at := global_position + Vector3(0, 1.0, 0)
	EffectManager.spawn_explosion(at, 5.0)
	for by_enemy in [true, false]:
		EffectManager.apply_area_explosion_damage(at, BLAST_DAMAGE, BLAST_RADIUS, by_enemy)
	blew_up.emit(global_position)


func start_wrecked() -> void:
	is_burning = false
	is_wreck = true
	_paint.a = 0.85
	_mesh.set_instance_shader_parameter("p_paint", _paint)
	_mesh.scale.y = 0.8
