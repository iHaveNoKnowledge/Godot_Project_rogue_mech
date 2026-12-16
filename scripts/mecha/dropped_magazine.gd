class_name DroppedMagazine
extends RigidBody3D

## Spent magazine (or shotgun shell) left on the ground by a reload. Cosmetic only: it touches the
## environment, never mechs or projectiles, and fades out after LIFETIME.

const LIFETIME := 8.0
const FADE_TIME := 1.5
const MAX_ON_GROUND := 10
const GROUP := &"dropped_magazines"

var _mesh: MeshInstance3D = null


## Copies the gun's magazine (same shared mesh) into the world at its current
## pose. `origin_body` is the mech holding the gun, used for velocity; may be null.
static func spawn_from(magazine: Node3D, world: Node, origin_body: Node3D) -> DroppedMagazine:
	var source := _find_mesh(magazine)
	if source == null or source.mesh == null or world == null or not source.is_inside_tree():
		return null
	_trim_oldest(world.get_tree())

	var pose := source.global_transform
	var world_scale := pose.basis.get_scale().abs()
	var facing := pose.basis.orthonormalized()
	if facing.determinant() < 0.0: # mirrored arm: physics needs a real rotation
		facing.x = -facing.x
	var bounds := source.mesh.get_aabb()

	var body := DroppedMagazine.new()
	body.name = "DroppedMagazine"
	body.collision_layer = 0
	body.collision_mask = 1 << 1 # Environment
	body.mass = 8.0
	body.angular_damp = 0.4
	body.continuous_cd = true
	var surface := PhysicsMaterial.new()
	surface.friction = 0.8
	surface.bounce = 0.18
	body.physics_material_override = surface

	# Rigid bodies must stay unscaled, so the gun's scale goes on the children.
	var shape := BoxShape3D.new()
	shape.size = bounds.size * world_scale
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)

	body._mesh = MeshInstance3D.new()
	body._mesh.mesh = source.mesh
	body._mesh.scale = world_scale
	body._mesh.position = -bounds.get_center() * world_scale
	body.add_child(body._mesh)

	world.add_child(body)
	body.add_to_group(GROUP)
	body.global_transform = Transform3D(facing, pose * bounds.get_center())

	# Pop up and away from the mech so it does not fall through its torso.
	var away := pose.basis.x.normalized()
	if origin_body != null:
		var offset := body.global_position - origin_body.global_position
		offset.y = 0.0
		if offset.length_squared() > 0.01:
			away = offset.normalized()
	body.linear_velocity = away * randf_range(1.6, 2.4) + Vector3.UP * randf_range(1.8, 2.6)
	if origin_body is CharacterBody3D:
		body.linear_velocity += (origin_body as CharacterBody3D).velocity * 0.6
	body.angular_velocity = Vector3(randf_range(-3.0, 3.0), randf_range(-2.0, 2.0), randf_range(-3.0, 3.0))
	return body


func _ready() -> void:
	var fade := create_tween()
	fade.tween_interval(LIFETIME)
	if _mesh != null:
		fade.tween_property(_mesh, "transparency", 1.0, FADE_TIME)
	fade.tween_callback(queue_free)


## Keeps the number of magazines bounded during long fights; oldest goes first.
static func _trim_oldest(tree: SceneTree) -> void:
	var alive: Array[Node] = []
	for node in tree.get_nodes_in_group(GROUP):
		if not node.is_queued_for_deletion():
			alive.append(node)
	for i in range(alive.size() - MAX_ON_GROUND + 1):
		alive[i].queue_free()


static func _find_mesh(root: Node) -> MeshInstance3D:
	if root is MeshInstance3D:
		return root
	if root == null:
		return null
	for child in root.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
