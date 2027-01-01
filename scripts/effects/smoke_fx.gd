class_name SmokeFX
extends RefCounted

## ---------------------------------------------------------------------------
## SMOKE FX — every smoke, dust and fireball puff in the game is built here.
##
## Each burst is ONE GPUParticles3D drawing camera-facing sprites from a
## flipbook baked out of a fluid simulation (shaders/smoke_puff.gdshader,
## shaders/fireball.gdshader).
## All bursts of a kind share one mesh and one material, so a burst costs one draw call
## however many puffs it has. Presentation only: no gameplay state.
## ---------------------------------------------------------------------------

const SHADER := preload("res://shaders/smoke_puff.gdshader")
const FLIPBOOK := preload("res://resources/textures/vfx/smoke_puff_flipbook.png")
const FIRE_SHADER := preload("res://shaders/fireball.gdshader")
const FIRE_FLIPBOOK := preload("res://resources/textures/vfx/fireball_flipbook.png")

## Machine guns can land dozens of hits a second. Past this many live jets the
## new ones are skipped; sparks and decals still show every hit.
const MAX_JETS := 36

## A puff fills about 40% of its sprite, so sprite size = visible radius / 0.4.
const SPRITE_PER_RADIUS := 2.5

static var _smoke_quad: QuadMesh = null
static var _fire_quad: QuadMesh = null
static var _live_jets: Array[int] = [] # expiry times, in msec


static func _make_quad(shader: Shader, flipbook: Texture2D) -> QuadMesh:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("flipbook", flipbook)
	var quad := QuadMesh.new()
	quad.material = mat
	return quad


## Loads the shared meshes and shaders early so the first shot does not hitch.
static func prewarm() -> void:
	if _smoke_quad == null:
		_smoke_quad = _make_quad(SHADER, FLIPBOOK)
	if _fire_quad == null:
		_fire_quad = _make_quad(FIRE_SHADER, FIRE_FLIPBOOK)


## Process material shared by every kind of puff. `radius` is the visible size
## the puff grows to; `travel` is how many metres it drifts before stopping.
static func _make_process(min_radius: float, max_radius: float, travel_min: float,
		travel_max: float, lifetime: float, color: Color) -> ParticleProcessMaterial:
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3.UP
	p.gravity = Vector3.ZERO
	p.scale_min = min_radius * SPRITE_PER_RADIUS
	p.scale_max = max_radius * SPRITE_PER_RADIUS
	# Start fast, then drag to a stop at the end of life.
	p.initial_velocity_min = 2.0 * travel_min / lifetime
	p.initial_velocity_max = 2.0 * travel_max / lifetime
	p.damping_min = p.initial_velocity_min / lifetime
	p.damping_max = p.initial_velocity_max / lifetime
	p.angle_min = -35.0
	p.angle_max = 35.0
	p.angular_velocity_min = -14.0
	p.angular_velocity_max = 14.0
	p.anim_offset_min = 0.0 # read by the shader as a per-puff random seed
	p.anim_offset_max = 1.0
	p.lifetime_randomness = 0.3
	p.color = color
	var shade := Gradient.new()
	shade.set_color(0, Color(0.86, 0.86, 0.86))
	shade.set_color(1, Color(1.14, 1.14, 1.14))
	var ramp := GradientTexture1D.new()
	ramp.gradient = shade
	ramp.use_hdr = true
	ramp.width = 16
	p.color_initial_ramp = ramp
	return p


static func _make_particles(amount: int, lifetime: float, process: ParticleProcessMaterial) -> GPUParticles3D:
	var node := GPUParticles3D.new()
	node.amount = maxi(amount, 1)
	node.lifetime = lifetime
	node.process_material = process
	prewarm()
	node.draw_pass_1 = _smoke_quad
	node.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 16, 16))
	return node


static func _emit_once(container: Node, pos: Vector3, node: GPUParticles3D) -> GPUParticles3D:
	node.one_shot = true
	node.emitting = false
	container.add_child(node)
	node.global_position = pos
	node.emitting = true
	var cleanup := node.create_tween()
	cleanup.tween_interval(node.lifetime * (2.0 - node.explosiveness) + 0.1)
	cleanup.tween_callback(node.queue_free)
	return node


## Rising smoke. `spread` is the cone half-angle: small = column, 90+ = burst.
static func spawn_plume(container: Node, pos: Vector3, count: int, min_radius: float,
		max_radius: float, lifetime: float, color: Color, spread: float = 28.0) -> GPUParticles3D:
	var mean := (min_radius + max_radius) * 0.5
	var rise := clampf(mean * 2.6, 0.4, 5.0)
	var p := _make_process(min_radius, max_radius, rise * 0.45, rise, lifetime, color)
	p.spread = spread
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = mean * 0.35
	var node := _make_particles(count, lifetime, p)
	node.explosiveness = 0.75
	return _emit_once(container, pos, node)


## A fire's smoke column that keeps rising until its container is freed.
static func spawn_column(container: Node, pos: Vector3, count: int, min_radius: float,
		max_radius: float, lifetime: float, color: Color) -> GPUParticles3D:
	var p := _make_process(min_radius, max_radius, 3.0, 5.0, lifetime, color)
	p.spread = 9.0
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = min_radius
	var node := _make_particles(count, lifetime, p)
	node.visibility_aabb = AABB(Vector3(-15, -4, -15), Vector3(30, 60, 30))
	node.preprocess = lifetime
	container.add_child(node)
	node.global_position = pos
	return node


## Smoke or dust shot out along `direction`: bullet-impact ejecta, muzzle blast.
## It leaves fast in a narrow cone, then drag stops it and it hangs and drifts up.
## Returns null when too many jets are already alive.
static func spawn_jet(container: Node, pos: Vector3, direction: Vector3, count: int,
		min_radius: float, max_radius: float, reach: float, lifetime: float,
		color: Color, spread: float = 16.0) -> GPUParticles3D:
	var now := Time.get_ticks_msec()
	_live_jets = _live_jets.filter(func(expiry: int) -> bool: return expiry > now)
	if _live_jets.size() >= MAX_JETS:
		return null
	_live_jets.append(now + int(lifetime * 1000.0))

	var p := _make_process(min_radius, max_radius, reach * 0.15, reach, lifetime, color)
	p.direction = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	p.spread = spread
	# Drag bites early, so the jet reads as a spurt and not a steady drift.
	p.initial_velocity_min *= 1.8
	p.initial_velocity_max *= 1.8
	p.damping_min = p.initial_velocity_min / (lifetime * 0.55)
	p.damping_max = p.initial_velocity_max / (lifetime * 0.55)
	p.gravity = Vector3(0.0, 0.35, 0.0)
	var node := _make_particles(count, lifetime, p)
	node.explosiveness = 0.92
	return _emit_once(container, pos, node)


## Direction in which a hit throws material back out. Head-on hits come straight
## back at the shooter; glancing hits skip along the surface.
static func ejecta_direction(incoming: Vector3, normal: Vector3) -> Vector3:
	var n := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	if incoming.length_squared() < 0.001:
		return n
	return (n * 0.65 + incoming.normalized().bounce(n) * 0.35).normalized()


## Where a bullet travelling along `direction` through `from` would leave `body`.
## Uses the body's own collision shape, so it costs no physics query. Hits are
## forgiving (they count metres off-centre), so a line that misses the body is
## pulled in to its side.
static func exit_point(body: Node3D, from: Vector3, direction: Vector3) -> Vector3:
	var dir := direction.normalized()
	var flat := Vector3(dir.x, 0.0, dir.z)
	var half := 1.0
	var centre := body.global_position + Vector3(0.0, 1.5, 0.0)
	var col := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col != null and col.shape != null:
		centre = col.global_position
		var size_scale := col.global_basis.get_scale().x
		if col.shape is CapsuleShape3D:
			half = (col.shape as CapsuleShape3D).radius * size_scale
		elif col.shape is BoxShape3D and flat.length_squared() > 0.001:
			var extents := (col.shape as BoxShape3D).size * 0.5 * size_scale
			var local := (col.global_basis.orthonormalized().inverse() * flat).abs().normalized()
			half = minf(extents.x / maxf(local.x, 0.001), extents.z / maxf(local.z, 0.001))
	if flat.length_squared() < 0.01:
		return Vector3(centre.x, from.y, centre.z) + dir * half # shot from straight above or below

	# Point on the bullet's line closest to the body's vertical axis.
	var along := (centre - from).dot(flat) / flat.length_squared()
	var mid := from + dir * along
	var off := Vector3(mid.x - centre.x, 0.0, mid.z - centre.z).limit_length(half * 0.6)
	var depth := sqrt(half * half - off.length_squared())
	return Vector3(centre.x + off.x, mid.y, centre.z + off.z) + dir * depth


## Fireball puffs that roll outward and cool into dark smoke.
static func spawn_fire(container: Node, pos: Vector3, count: int, min_radius: float,
		max_radius: float, lifetime: float) -> GPUParticles3D:
	var mean := (min_radius + max_radius) * 0.5
	var p := _make_process(min_radius, max_radius, mean * 0.3, mean * 1.1, lifetime, Color.WHITE)
	p.spread = 75.0
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = mean * 0.3
	var node := _make_particles(count, lifetime, p)
	node.draw_pass_1 = _fire_quad
	node.sorting_offset = 2.0 # burn in front of smoke spawned at the same spot
	node.explosiveness = 0.9
	return _emit_once(container, pos, node)


## Dust thrown outward along the ground in a ring.
static func spawn_ring(container: Node, pos: Vector3, count: int, min_radius: float,
		max_radius: float, push_min: float, push_max: float, lifetime: float,
		color: Color) -> GPUParticles3D:
	# Dust is thinner than smoke: more puffs, each one fainter.
	var thin := Color(color.r, color.g, color.b, color.a * 0.5)
	var p := _make_process(min_radius, max_radius, push_min * 0.5, push_max, lifetime, thin)
	p.direction = Vector3(1.0, 0.12, 0.0)
	p.spread = 180.0
	p.flatness = 0.92
	var node := _make_particles(count * 2, lifetime, p)
	node.explosiveness = 0.95
	return _emit_once(container, pos + Vector3.UP * min_radius * 0.5, node)


## Continuous smoke column. The caller owns the returned node.
static func make_emitter(amount: int, min_radius: float, max_radius: float, rise: float,
		lifetime: float, color: Color) -> GPUParticles3D:
	var p := _make_process(min_radius, max_radius, rise * 0.7, rise, lifetime, color)
	p.spread = 12.0
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = min_radius * 0.25
	var node := _make_particles(amount, lifetime, p)
	node.randomness = 0.5
	return node
