class_name DestructibleSpan
extends StaticBody3D

## One length of expressway between two pairs of columns. At half health it cracks. At zero it
## shakes for a second as a warning, then one end drops to the street and it becomes a slope.
## The body's origin is the middle of the deck's top. The deck runs along local Z.

signal fell(span: DestructibleSpan)

const MAX_HP := 420.0
const WARNING_TIME := 1.0
const FALL_TIME := 0.55
const CRUSH_DAMAGE := 160.0
## Anything standing where the slab ends up lower than this is hit.
const CRUSH_HEIGHT := 7.0
const VICTIM_GROUPS := ["mecha", "player", "pilot", "ally", "enemy", "enemy_pilot"]

var hp := MAX_HP
var length := 40.0
var is_cracked := false
var is_falling := false
var is_fallen := false
## The end that stays up: -1 is local -Z, 1 is local +Z.
var hinge := 1.0
var _meshes: Array[MeshInstance3D] = []


func setup_span(span_length: float, hinge_side: float) -> void:
	length = span_length
	hinge = hinge_side
	collision_layer = 2
	collision_mask = 1
	add_to_group("crest_ignored")
	add_to_group("no_ground_settle")
	CityExpressway.add_deck(self, length, _meshes)


func take_damage_at_point(amount: float, _pos: Vector3, type := "kinetic") -> void:
	take_damage(amount, type)


func take_damage(amount: float, type := "kinetic") -> void:
	if is_falling or is_fallen:
		return
	hp -= amount * (1.8 if type in ["explosive", "impact"] else 1.0)
	if hp <= MAX_HP * 0.5 and not is_cracked:
		is_cracked = true
		_set_cracks(0.6)
		_dust(5, 1.5)
	if hp <= 0.0:
		_start_fall()


func _start_fall() -> void:
	is_falling = true
	_set_cracks(1.0)
	_dust(8, 2.5)
	# Tweens made here belong to this node, so leaving the battle cancels the fall cleanly.
	var shake := create_tween()
	for i in 10:
		var off := Vector3(0.12 if i % 2 == 0 else -0.12, -0.02 * i, 0)
		shake.tween_callback(func():
			for m in _meshes:
				m.position = m.get_meta("rest") + off)
		shake.tween_interval(WARNING_TIME / 10.0)
	shake.tween_callback(_drop)


func _drop() -> void:
	for m in _meshes:
		m.position = m.get_meta("rest")
	_hit_those_below()
	var tween := create_tween()
	tween.tween_method(_set_tilt, 0.0, _fallen_angle(), FALL_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_land)


func _land() -> void:
	is_falling = false
	is_fallen = true
	_dust(14, 5.0)
	if AudioManager:
		AudioManager.play_explosion(global_position)
	fell.emit(self)


## Starts the battle already broken.
func start_fallen() -> void:
	hp = 0.0
	is_cracked = true
	is_fallen = true
	_set_cracks(1.0)
	_rest = transform
	_has_rest = true
	_set_tilt(_fallen_angle())


func _fallen_angle() -> float:
	return asin(clampf((CityLayout.DECK_TOP - 0.1) / length, 0.0, 0.9))


var _rest := Transform3D.IDENTITY
var _has_rest := false


func _set_tilt(angle: float) -> void:
	if not _has_rest:
		_rest = transform
		_has_rest = true
	var pivot := Vector3(0, 0, length * 0.5 * hinge)
	var turn := Basis(Vector3.RIGHT, -angle * hinge)
	transform = _rest * Transform3D(turn, pivot - turn * pivot)


## The slab's top along its length once fallen, measured from the hinge.
func fallen_height(from_hinge: float) -> float:
	return CityLayout.DECK_TOP - tan(_fallen_angle()) * from_hinge


# Everyone in the slab's way is hurt once and thrown to the nearer side, so nobody ends up inside it.
func _hit_those_below() -> void:
	var seen := {}
	for group in VICTIM_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			if not node is Node3D or seen.has(node) or not (node as Node3D).is_inside_tree():
				continue
			seen[node] = true
			var local := to_local((node as Node3D).global_position)
			if absf(local.x) > CityLayout.DECK_HALF + 1.5 or absf(local.z) > length * 0.5 or local.y > -CityLayout.DECK_THICK:
				continue
			if fallen_height(length * 0.5 - local.z * hinge) > CRUSH_HEIGHT:
				continue
			if node.has_method("take_damage"):
				node.take_damage(CRUSH_DAMAGE, "impact")
			if not is_instance_valid(node):
				continue
			# Clear of the slab edge and, near the ends, of the columns.
			local.x = (1.0 if local.x >= 0.0 else -1.0) * (CityLayout.DECK_HALF + 2.0)
			local.z = clampf(local.z, -length * 0.5 + 3.0, length * 0.5 - 3.0)
			(node as Node3D).global_position = to_global(local)


func _set_cracks(amount: float) -> void:
	for m in _meshes:
		m.set_instance_shader_parameter("c_look", Vector4(amount, 0, 0, 0))


func _dust(count: int, radius: float) -> void:
	if EffectManager.instance == null or not is_inside_tree():
		return
	for side in [-0.35, 0.35]:
		SmokeFX.spawn_plume(EffectManager.instance, to_global(Vector3(0, -1.5, length * side)), count,
			radius * 0.5, radius, 1.8, Color(0.52, 0.48, 0.42, 0.7), 85.0)
