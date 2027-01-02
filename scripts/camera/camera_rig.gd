extends Node3D

@export var mouse_sensitivity: float = 0.003
@export var pitch_limit: Vector2 = Vector2(-80, 50)
@export var follow_speed: float = 10.0

@onready var pivot: Node3D = $CameraPivot
@onready var camera_offset: Node3D = $CameraPivot/CameraOffset
@onready var spring_arm: SpringArm3D = $CameraPivot/CameraOffset/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/CameraOffset/SpringArm3D/Camera3D
@onready var lock_on_ray: RayCast3D = $LockOnRay

var yaw: float = 0.0
var pitch: float = 0.0
var is_mouse_captured: bool = true
var target: Node3D = null

# Screen Shake System
var shake_amount: float = 0.0
var shake_decay: float = 4.5

# Camera Presets - the only camera framing source. Every target change goes through _adopt_target().
# Pulled in again (9.0 -> 7.0): the mech sat too far away. Positive offset_x puts the camera right of
# the mech, so the mech sits on the left of the screen and the crosshair area stays clear.
# Still farther than the close-combat preset (6.2) so that mode keeps its punch-in.
const MECHA_SPRING_LENGTH: float = 9.25
const MECHA_OFFSET_X: float = 7.0 # Mech sits left of the crosshair; the right arm stays clear of the aim zone (issue #6)
const MECHA_OFFSET_Y: float = 11.5 # Camera height so the bottom edge of the view falls at the mech's upper thigh (issue #6)
const MECHA_FOV: float = 76.0

const PILOT_SPRING_LENGTH: float = 2.4 # Close tactical over-the-shoulder
const PILOT_OFFSET_X: float = 0.55 # Right beside pilot shoulder
const PILOT_OFFSET_Y: float = 1.45 # Human shoulder/eye height (1.45m)
const PILOT_FOV: float = 75.0

# Close-combat punch-in for the mech. Applied only while the target's MechaCombat is in close combat.
const CLOSE_COMBAT_SPRING_LENGTH: float = 7.75
const CLOSE_COMBAT_OFFSET_X: float = 3.5
const CLOSE_COMBAT_OFFSET_Y: float = 5.85
const CLOSE_COMBAT_FOV: float = 78.0

# Combat Mode Camera Stances (High Over-The-Shoulder TPS Framing)
var _target_spring_length: float = MECHA_SPRING_LENGTH
var _target_offset_x: float = MECHA_OFFSET_X
var _target_offset_y: float = MECHA_OFFSET_Y
var _target_fov: float = MECHA_FOV

# Armour clearance (issue #6): armour plates on the mech can sit between the camera and the crosshair.
# While visible armour covers the crosshair zone, the camera zooms out (spring length grows) up to
# ARMOR_ZOOM_OUT_MAX metres, then eases back once the zone is clear. Offsets stay fixed, so the mech
# keeps its place on screen. The hysteresis band stops the zoom from flickering at a plate's edge.
const CROSSHAIR_CLEAR_RADIUS_PX: float = 110.0
const CROSSHAIR_CLEAR_HYSTERESIS_PX: float = 40.0
const ARMOR_ZOOM_OUT_MAX: float = 4.0 # metres added to the spring length
const ARMOR_ZOOM_SPEED: float = 3.0 # metres per second
var _armor_zoom_extra: float = 0.0


func _ready() -> void:
	add_to_group("camera_rig")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	is_mouse_captured = true
	EventBus.camera_mode_changed.connect(_on_camera_mode_changed)
	if EventBus.has_signal("camera_target_changed"):
		EventBus.camera_target_changed.connect(_on_camera_target_changed)
	EventBus.combat_mode_toggled.connect(_on_combat_mode_toggled)
	EventBus.pilot_spawned.connect(_on_pilot_spawned)
	EventBus.combat_ended.connect(_on_combat_ended)

	# Snap initial framing immediately so start of battle never feels crowded or obstructed
	if spring_arm:
		spring_arm.spring_length = _target_spring_length
	if camera_offset:
		camera_offset.position.x = _target_offset_x
		camera_offset.position.y = _target_offset_y
	if camera:
		camera.fov = _target_fov

	await get_tree().process_frame
	_adopt_target(GameManager.get_player_mecha())


## The only place the camera takes a follow target. Every entry point (boarding, eject, combat mode,
## startup) routes here, so the same target always gets the same framing and no mode can skip it.
func _adopt_target(new_target: Node3D) -> void:
	if new_target == null or not is_instance_valid(new_target):
		return
	target = new_target
	if spring_arm:
		spring_arm.add_excluded_object(target.get_rid())
	_apply_framing()


## Framing is derived from the target alone: pilot preset, or mech preset (close-combat punch-in when
## the target's own MechaCombat is in close combat). Reads the target's state, never a camera-side flag.
func _apply_framing() -> void:
	if target == null or not is_instance_valid(target):
		return
	if target.is_in_group("pilot"):
		_set_framing(PILOT_SPRING_LENGTH, PILOT_OFFSET_X, PILOT_OFFSET_Y, PILOT_FOV)
		pitch_limit = Vector2(-85, 75)
		return
	pitch_limit = Vector2(-80, 50)
	if _is_close_combat(target):
		_set_framing(CLOSE_COMBAT_SPRING_LENGTH, CLOSE_COMBAT_OFFSET_X, CLOSE_COMBAT_OFFSET_Y, CLOSE_COMBAT_FOV)
	else:
		_set_framing(MECHA_SPRING_LENGTH, MECHA_OFFSET_X, MECHA_OFFSET_Y, MECHA_FOV)


func _set_framing(spring: float, offset_x: float, offset_y: float, fov: float) -> void:
	_target_spring_length = spring
	_target_offset_x = offset_x
	_target_offset_y = offset_y
	_target_fov = fov


static func _is_close_combat(mecha: Node) -> bool:
	var combat := mecha.get_node_or_null("MechaCombat")
	return combat != null and combat.has_method("is_close_combat") and combat.is_close_combat()


func _on_camera_target_changed(new_target: Node3D) -> void:
	_adopt_target(new_target)


func _on_combat_mode_toggled(mode: String) -> void:
	if target == null or not is_instance_valid(target) or target.is_in_group("pilot"):
		return
	if mode == "close_combat":
		add_shake(0.25)
	_apply_framing()


func _on_pilot_spawned(pilot_node: Node3D) -> void:
	_adopt_target(pilot_node)


func add_shake(amount: float) -> void:
	shake_amount = clampf(shake_amount + amount, 0.0, 1.0)


func _on_combat_ended(_victory: bool) -> void:
	is_mouse_captured = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	pivot.rotation.y = yaw
	pivot.rotation.x = pitch
	if target and is_instance_valid(target):
		global_position = global_position.lerp(target.global_position, follow_speed * delta)
	
	# Smoothly interpolate spring arm length and camera framing based on combat mode
	var eff_spring := _target_spring_length
	var eff_offset_x := _target_offset_x
	var eff_offset_y := _target_offset_y
	var eff_fov := _target_fov
	if target and not target.is_in_group("pilot"):
		eff_offset_y += float(target.get_meta(FrameVariantResolver.LIFT_KEY, 0.0))
	_update_armor_zoom(delta)

	if target and target.is_in_group("pilot"):
		if Input.is_action_pressed("fire_right"):
			# Precision ADS Scope / Shoulder Focus Zoom
			eff_spring = 1.4
			eff_offset_x = 0.42
			eff_offset_y = 1.48
			eff_fov = 52.0

	if target and not target.is_in_group("pilot"):
		eff_spring += _armor_zoom_extra
	if spring_arm:
		spring_arm.spring_length = lerpf(spring_arm.spring_length, eff_spring, 10.0 * delta)
	if camera_offset:
		camera_offset.position.x = lerpf(camera_offset.position.x, eff_offset_x, 10.0 * delta)
		camera_offset.position.y = lerpf(camera_offset.position.y, eff_offset_y, 10.0 * delta)
	if camera:
		camera.fov = lerpf(camera.fov, eff_fov, 10.0 * delta)

	_process_screen_shake(delta)
	_check_lock_on()


## Zooms the camera out while armour covers the crosshair zone, and back in once it is clear.
func _update_armor_zoom(delta: float) -> void:
	var covered := false
	if camera and camera.is_inside_tree() and target and is_instance_valid(target) and not target.is_in_group("pilot"):
		var centre: Vector2 = get_viewport().get_visible_rect().size / 2.0
		# Zoomed out already: only release once the wider band is clear (hysteresis).
		var radius := CROSSHAIR_CLEAR_RADIUS_PX + (CROSSHAIR_CLEAR_HYSTERESIS_PX if _armor_zoom_extra > 0.001 else 0.0)
		covered = armor_covers_crosshair(camera, target, centre, radius)
	_armor_zoom_extra = next_armor_zoom_extra(_armor_zoom_extra, covered, delta)


## Spring-length extra after `delta`: grows toward ARMOR_ZOOM_OUT_MAX while covered, back to 0 when clear.
## Pure, so the zoom can be verified without a running camera.
static func next_armor_zoom_extra(current: float, covered: bool, delta: float) -> float:
	var wanted: float = ARMOR_ZOOM_OUT_MAX if covered else 0.0
	return move_toward(current, wanted, ARMOR_ZOOM_SPEED * delta)


static func _mesh_covers_point(cam: Camera3D, mesh: MeshInstance3D, centre: Vector2, radius: float) -> bool:
	var rect := _screen_rect_of(cam, mesh)
	return rect.size != Vector2.ZERO and rect.grow(radius).has_point(centre)


## True when any visible armour mesh under `mecha` covers the crosshair zone. Frame meshes and hidden armour do not count.
static func armor_covers_crosshair(cam: Camera3D, mecha: Node3D, centre: Vector2, radius: float) -> bool:
	if cam == null or mecha == null or not is_instance_valid(mecha):
		return false
	for mesh in _visible_armor_meshes(mecha):
		if _mesh_covers_point(cam, mesh, centre, radius):
			return true
	return false


static func _visible_armor_meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for child in root.get_children():
		_collect_armor_meshes(child, false, out)
	return out


static func _collect_armor_meshes(node: Node, under_armor: bool, out: Array[MeshInstance3D]) -> void:
	var is_armor := under_armor or node.name.to_lower().contains("armor")
	if node is MeshInstance3D and is_armor and node.is_visible_in_tree():
		out.append(node)
	for child in node.get_children():
		_collect_armor_meshes(child, is_armor, out)


## Screen-space bounding rectangle of a mesh's local AABB. Zero-size when any corner is behind the camera.
static func _screen_rect_of(cam: Camera3D, mesh: MeshInstance3D) -> Rect2:
	var box := mesh.get_aabb()
	var xf := mesh.global_transform
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in 8:
		var world := xf * box.get_endpoint(i)
		if cam.is_position_behind(world):
			return Rect2()
		var p := cam.unproject_position(world)
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	return Rect2(lo, hi - lo)


func _process_screen_shake(delta: float) -> void:
	if shake_amount > 0.0:
		shake_amount = maxf(shake_amount - shake_decay * delta, 0.0)
		var shake_offset = Vector3(
			randf_range(-1.0, 1.0) * shake_amount * 0.45,
			randf_range(-1.0, 1.0) * shake_amount * 0.55,
			randf_range(-1.0, 1.0) * shake_amount * 0.45
		)
		camera.position = shake_offset
	else:
		camera.position = Vector3.ZERO


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and is_mouse_captured and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * mouse_sensitivity
		pitch -= event.relative.y * mouse_sensitivity
		pitch = clampf(pitch, deg_to_rad(pitch_limit.x), deg_to_rad(pitch_limit.y))

	if event.is_action_pressed("camera_unlock"):
		_toggle_mouse_capture()


func _toggle_mouse_capture() -> void:
	is_mouse_captured = !is_mouse_captured
	if is_mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _check_lock_on() -> void:
	if not lock_on_ray.enabled:
		EventBus.lock_on_target_lost.emit()
		return

	if GlobalData.board.current_hazard == GlobalData.HAZARD_EMP_ZONE:
		EventBus.lock_on_target_lost.emit()
		return

	var head_destroyed: bool = false
	if target and is_instance_valid(target):
		var health = target.get_node_or_null("HealthSystem")
		# ADR 0001: head effects follow the merged BODY (armor broken).
		if health and health.get("parts") != null and health.parts.has("body") and health.parts["body"].get("armor_broken", false):
			head_destroyed = true

	if head_destroyed:
		EventBus.lock_on_target_lost.emit()
		return

	var enemies = get_tree().get_nodes_in_group("enemy")
	var viewport_size = get_viewport().get_visible_rect().size
	var center = viewport_size / 2.0
	var lock_radius: float = 200.0
	
	var best_target: Node3D = null
	var min_distance: float = lock_radius
	
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.get("health_system") != null:
			var hs = enemy.health_system
			if not hs.get("is_destroyed"):
				var enemy_aim_pos = enemy.global_position + Vector3(0, 1.0, 0)
				if camera.is_position_behind(enemy_aim_pos):
					continue
				var screen_pos = camera.unproject_position(enemy_aim_pos)
				var dist = screen_pos.distance_to(center)
				if dist < min_distance:
					min_distance = dist
					best_target = enemy
				
	if best_target:
		EventBus.lock_on_target_acquired.emit(best_target)
	else:
		EventBus.lock_on_target_lost.emit()


func _on_camera_mode_changed(new_mode: String) -> void:
	match new_mode:
		"exploration":
			lock_on_ray.enabled = false
		"combat":
			_adopt_target(GameManager.get_player_mecha())
			lock_on_ray.enabled = true
		"eject", "pilot":
			lock_on_ray.enabled = false
		"board":
			lock_on_ray.enabled = false
