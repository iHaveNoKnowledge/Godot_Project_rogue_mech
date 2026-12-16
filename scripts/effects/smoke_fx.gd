class_name SmokeFX
extends RefCounted

## ---------------------------------------------------------------------------
## SMOKE FX — every smoke and dust puff in the game is built here.
##
## Each burst is ONE GPUParticles3D drawing camera-facing sprites from a
## flipbook baked out of a fluid simulation (shaders/smoke_puff.gdshader).
## All bursts share one mesh and one material, so a burst costs one draw call
## however many puffs it has. Presentation only: no gameplay state.
## ---------------------------------------------------------------------------

const SHADER := preload("res://shaders/smoke_puff.gdshader")
const FLIPBOOK := preload("res://resources/textures/vfx/smoke_puff_flipbook.png")

## A puff fills about 40% of its sprite, so sprite size = visible radius / 0.4.
const SPRITE_PER_RADIUS := 2.5

static var _quad: QuadMesh = null


static func _get_quad() -> QuadMesh:
	if _quad == null:
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("flipbook", FLIPBOOK)
		_quad = QuadMesh.new()
		_quad.material = mat
	return _quad


## Loads the shared mesh and shader early so the first shot does not hitch.
static func prewarm() -> void:
	_get_quad()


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
	node.draw_pass_1 = _get_quad()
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
