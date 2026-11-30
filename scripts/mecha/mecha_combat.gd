extends Node

enum Mode { RANGED, CLOSE_COMBAT }

@onready var mecha: CharacterBody3D = get_parent()
@onready var aim_ray: RayCast3D = $"../AimRay"

var current_mode: Mode = Mode.RANGED
var lock_on_target: Node3D = null
var is_aiming: bool = false
var current_aim_point: Vector3 = Vector3.ZERO

# --- Deflect / Guard System ---
var is_guarding: bool = false
var guard_time: float = 0.0
const DEFLECT_WINDOW: float = 0.18 # 180ms timing for Just Deflect parry
const DEFLECT_LUNGE_SPEED: float = 8.0


func _ready() -> void:
	EventBus.lock_on_target_acquired.connect(_on_lock_on)
	EventBus.lock_on_target_lost.connect(_on_lock_off)


func _on_lock_on(target: Node3D) -> void:
	lock_on_target = target


func _on_lock_off() -> void:
	lock_on_target = null


func is_close_combat() -> bool:
	return current_mode == Mode.CLOSE_COMBAT


func toggle_combat_mode() -> void:
	var new_mode := Mode.CLOSE_COMBAT if current_mode == Mode.RANGED else Mode.RANGED
	set_combat_mode(new_mode)


func set_combat_mode(new_mode: Mode) -> void:
	if current_mode == new_mode:
		return
	current_mode = new_mode
	var mode_name := "close_combat" if current_mode == Mode.CLOSE_COMBAT else "ranged"
	EventBus.combat_mode_toggled.emit(mode_name)
	if AudioManager:
		AudioManager.play_sfx("cockpit_alert", mecha.global_position if mecha else Vector3.ZERO, 0.4)


func is_deflect_active() -> bool:
	return is_guarding and guard_time <= DEFLECT_WINDOW


func start_guard() -> void:
	if not is_guarding:
		is_guarding = true
		guard_time = 0.0
		EventBus.guard_state_changed.emit(true)


func stop_guard() -> void:
	if is_guarding:
		is_guarding = false
		guard_time = 0.0
		EventBus.guard_state_changed.emit(false)


## Triggers a Just Deflect: glances bullets away with metal sparks, reduces damage to near zero,
## and boosts the mech forward into melee strike distance.
func trigger_deflect(bullet_pos: Vector3 = Vector3.ZERO) -> void:
	var spark_pos = bullet_pos if bullet_pos != Vector3.ZERO else (mecha.global_position + Vector3(0, 1.4, 0))
	if AudioManager:
		AudioManager.play_sfx("bullet_ricochet", spark_pos, 0.8)
	if EffectManager:
		EffectManager.spawn_hit_spark(spark_pos, Vector3.UP, "pierce")

	# Forward lunge surge on successful deflect
	if mecha and is_instance_valid(mecha):
		var forward := -mecha.global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		mecha.velocity += forward * DEFLECT_LUNGE_SPEED

	EventBus.deflect_triggered.emit(spark_pos, true)


## Evaluates damage mitigation factor (multiplier applied to raw incoming damage):
## 0.05 on perfect deflect, 0.35 on active guard, 1.0 when not guarding.
func get_guard_damage_mitigation() -> float:
	if not is_guarding:
		return 1.0
	if is_deflect_active():
		return 0.05 # 95% reduction on Just Deflect
	return 0.35 # 65% reduction on continuous Guard


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_combat_mode") or (event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_2 or event.physical_keycode == KEY_2)):
		toggle_combat_mode()

	# Guard input (only active in Close Combat Mode; normal mode uses Q for shoulder_left)
	if is_close_combat():
		if event.is_action_pressed("guard") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_Q):
			start_guard()
		elif event.is_action_released("guard") or (event is InputEventKey and not event.pressed and event.keycode == KEY_Q):
			stop_guard()
	elif is_guarding:
		stop_guard()


func _physics_process(delta: float) -> void:
	if is_guarding:
		guard_time += delta

	# While any UI modal (Field Loot, Pause Menu) has the mouse free, freeze combat aim
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		is_aiming = false
		return

	# The mech is ragdolled in its core-breach death window: no aiming either.
	var mecha_hs = mecha.get_node_or_null("HealthSystem")
	if mecha_hs != null and bool(mecha_hs.get("is_destroyed")):
		is_aiming = false
		current_aim_point = Vector3.ZERO
		return
	# Parked operator mech while ejected: same dead-stick aim as destroyed.
	# Scoped to the operator's mech (player group / parked metas) so shared
	# components on allies keep their current behavior during EJECT.
	if GameManager.current_state == GameManager.State.EJECT and mecha != null \
			and (mecha.is_in_group("player") or mecha.has_meta("is_parked") or mecha.has_meta("is_unoccupied")):
		is_aiming = false
		current_aim_point = Vector3.ZERO
		return
	is_aiming = Input.is_action_pressed("aim")
	current_aim_point = resolve_aim_point()
	if is_aiming or is_close_combat():
		if "strafe_mode" in mecha:
			mecha.strafe_mode = true
		var aim_dir = _aim_from_camera()
		var target_angle = atan2(-aim_dir.x, -aim_dir.z)
		mecha.rotation.y = lerp_angle(mecha.rotation.y, target_angle, 12.0 * delta)


## ---- Aim authority -------------------------------------------------------
## This is the ONLY place that decides where the mech is aiming. Ranged fire, melee swings,
## missile launches, facing and the visual aim point all read get_aim_solution(). Nothing else
## casts its own crosshair ray. Same rules in every mode (campaign, training room, arena).

const AIM_MASK := 1 | 2 | 4 | 8          # ground, solid cover, hitboxes, enemies
const AIM_RANGE := 500.0                  # crosshair ray length
const AIM_FALLBACK := 50.0                # no camera / nothing hit: this far along forward
const CLOSE_ASSIST_RANGE := 6.0           # enemies this close can be assisted onto
const CLOSE_ASSIST_MIN_DOT := 0.5         # ~60 degrees either side of the camera forward
const TARGET_CHEST_OFFSET := Vector3(0, 1.0, 0)


## Pure: index of the nearest candidate inside `max_range` of `origin` and inside the forward cone
## (flat, Y ignored). Returns -1 when none qualifies. Used by the close-range assist.
static func pick_close_target(origin: Vector3, forward: Vector3, candidates: Array, max_range: float, min_dot: float) -> int:
	var fwd := Vector3(forward.x, 0.0, forward.z)
	if fwd.length() < 0.001:
		return -1
	fwd = fwd.normalized()
	var best := -1
	var best_dist := INF
	for i in candidates.size():
		var p: Vector3 = candidates[i]
		var flat := Vector3(p.x - origin.x, 0.0, p.z - origin.z)
		var dist := flat.length()
		if dist < 0.01 or dist > max_range:
			continue
		if fwd.dot(flat / dist) < min_dot:
			continue
		if dist < best_dist:
			best_dist = dist
			best = i
	return best


## The single aim solution for this frame:
##   point     world point the shot / swing / missile is aimed at
##   direction unit vector from the camera toward that point (facing and missiles use it)
##   target    the locked or assisted enemy node, or null when aiming at the world
##   assisted  true when the close-range assist moved the aim onto an enemy
func get_aim_solution() -> Dictionary:
	var result := {"point": Vector3.ZERO, "direction": Vector3.FORWARD, "target": null, "assisted": false}
	if mecha == null:
		return result
	var fallback_fwd := -mecha.global_transform.basis.z.normalized()
	var fallback := {"point": mecha.global_position + fallback_fwd * AIM_FALLBACK,
		"direction": fallback_fwd, "target": null, "assisted": false}

	var vp := get_viewport() if is_inside_tree() else null
	var cam: Camera3D = vp.get_camera_3d() if vp else null
	if cam == null:
		return fallback

	var center := vp.get_visible_rect().size / 2.0
	var ray_origin := cam.project_ray_origin(center)
	var ray_dir := cam.project_ray_normal(center)

	var point := ray_origin + ray_dir * AIM_RANGE
	var target: Node3D = null
	var world_3d := vp.get_world_3d()
	if world_3d and world_3d.direct_space_state:
		var query := PhysicsRayQueryParameters3D.create(ray_origin, point)
		query.collision_mask = AIM_MASK
		query.exclude = [mecha.get_rid()]
		var hit := world_3d.direct_space_state.intersect_ray(query)
		if hit:
			point = hit["position"]

	if lock_on_target and is_instance_valid(lock_on_target):
		target = lock_on_target
		point = lock_on_target.global_position + TARGET_CHEST_OFFSET
	else:
		var assist := _close_assist_enemy(ray_dir, point)
		if assist != null:
			target = assist
			point = assist.global_position + TARGET_CHEST_OFFSET
			result["assisted"] = true

	result["point"] = point
	result["target"] = target
	var dir := point - ray_origin
	result["direction"] = dir.normalized() if dir.length() > 0.001 else ray_dir
	return result


## Nearest live enemy the crosshair is effectively on, when it is closer than the crosshair hit.
func _close_assist_enemy(camera_forward: Vector3, crosshair_point: Vector3) -> Node3D:
	var origin := mecha.global_position
	var enemies: Array = []
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node3D and is_instance_valid(e) and _is_live_enemy(e):
			enemies.append(e)
	var positions: Array = []
	for e in enemies:
		positions.append((e as Node3D).global_position)
	var idx := pick_close_target(origin, camera_forward, positions, CLOSE_ASSIST_RANGE, CLOSE_ASSIST_MIN_DOT)
	if idx < 0:
		return null
	var enemy_dist := Vector2(positions[idx].x - origin.x, positions[idx].z - origin.z).length()
	var crosshair_dist := Vector2(crosshair_point.x - origin.x, crosshair_point.z - origin.z).length()
	if enemy_dist >= crosshair_dist:
		return null
	return enemies[idx]


func _is_live_enemy(e: Node) -> bool:
	if bool(e.get("ragdolled")):
		return false
	var hs = e.get("health_system")
	if hs is Node and bool((hs as Node).get("is_destroyed")):
		return false
	return true


func _aim_from_camera() -> Vector3:
	var sol := get_aim_solution()
	return sol.get("direction", -mecha.global_transform.basis.z)


## Where the guns are pointed this frame. Thin wrapper over the aim authority.
func resolve_aim_point() -> Vector3:
	return get_aim_solution().get("point", Vector3.ZERO)


func fire_weapon() -> void:
	var target_pos: Vector3 = resolve_aim_point()
	EventBus.weapon_fired.emit(target_pos)
