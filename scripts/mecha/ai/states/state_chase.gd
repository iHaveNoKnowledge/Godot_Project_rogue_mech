extends EnemyState
const _NavAvoidance = preload("res://scripts/arena/nav_avoidance.gd")


## Chase state: move toward target using NavMesh pathfinding.

var gravity: float = -10.0
var path: PackedVector3Array = []
var path_index: int = 0
var path_update_timer: float = 0.0
const PATH_UPDATE_INTERVAL: float = 0.5
var _stuck_time: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO


# Downtown, the target may be on an expressway deck that close-range fighters cannot strike or climb.
const STRIKE_HEIGHT := 4.5
const WAIT_SPOT_INTERVAL := 3.0
var _waiting_below := false
var _wait_spot := Vector3.INF
var _wait_spot_timer := 0.0


## True when a close-range enemy is too far above or below its target to hit it. Downtown only:
## elsewhere the navigation floor ignores hills, so height says nothing about reach.
static func is_out_of_strike_reach(who: Node) -> bool:
	if not is_instance_valid(CityBuilder.active) or not is_instance_valid(who.target):
		return false
	var close_range: bool = int(who.archetype) in [0, 2, 4] or who.is_melee_fallback_active
	var gap: Vector3 = who.target.global_position - who.global_position
	# Standing on the target's head is not a deck: keep fighting, which also moves it off.
	if gap.y < 0.0 and Vector2(gap.x, gap.z).length() < 3.0:
		return false
	return close_range and absf(gap.y) > STRIKE_HEIGHT


func enter() -> void:
	_waiting_below = false
	_wait_spot = Vector3.INF
	path = []
	path_index = 0
	path_update_timer = 0.0
	_stuck_time = 0.0
	_last_pos = enemy.global_position if enemy else Vector3.ZERO
	# Shield archetypes advance with the barrier up so closing in doesn't cost
	# them HP; it drops only when they commit to an attack (state_attack).
	if enemy and enemy.has_method("set_shield_up"):
		enemy.set_shield_up(true)


func physics_process(delta: float) -> void:
	if not enemy.target or not is_instance_valid(enemy.target):
		enemy.target = null
		state_machine.transition_to("StateIdle")
		return
	# A parked mech (pilot ejected) is no longer a threat — drop it and
	# re-acquire a live target (the pilot on foot, an ally, etc.).
	if enemy.target.has_meta("is_parked"):
		enemy.target = null
		state_machine.transition_to("StateIdle")
		return

	var distance = enemy.global_position.distance_to(enemy.target.global_position)

	# Transition to attack if in range (but not while reloading). Heavies fight
	# with their charge instead of the generic attack (whose heavy branch is a
	# no-op), so route them to StateCharge.
	var too_high := is_out_of_strike_reach(enemy)
	if distance <= enemy.attack_range and not too_high:
		if not enemy.is_reloading:
			if enemy.archetype == 2:
				state_machine.transition_to("StateCharge")
			else:
				state_machine.transition_to("StateAttack")
		return

	# Drained pool: the enemy withdraws to recharge instead of fighting on empty.
	if enemy.is_low_energy():
		enemy.flee_reason = "energy"
		state_machine.transition_to("StateFlee")
		return

	# Check if low HP -> flee
	if enemy.health_system and _is_low_hp():
		enemy.flee_reason = "hp"
		state_machine.transition_to("StateFlee")
		return

	# Rushers long-distance dash: only to close large cross-arena distances (> 18.0m).
	# Never dash within 18m so the enemy decelerates cleanly into the 6-9m pacing standoff zone.
	if not too_high and enemy.archetype == 0 and distance > 18.0 and distance < 38.0:
		var dir: Vector3 = enemy.target.global_position - enemy.global_position
		dir.y = 0.0
		if enemy.start_dash(dir):
			return

	# Update path periodically
	path_update_timer -= delta
	if path_update_timer <= 0.0 or path.is_empty():
		path_update_timer = PATH_UPDATE_INTERVAL
		_update_path()

	if _waiting_below:
		_wait_below(delta)
		return

	# Follow path
	_follow_path(delta)


## Within this range the chase runs straight at the target. Flank waypoints are only for
## the approach: close in, they put the enemy on a ring around the player, which reads as
## circling and dashing sideways.
const DIRECT_CHASE_RANGE := 12.0


## Where the chase is heading: the target itself when close, a squad flank point when far.
func goal_point() -> Vector3:
	var target_pos: Vector3 = enemy.target.global_position
	var dist := enemy.global_position.distance_to(target_pos)
	if dist > DIRECT_CHASE_RANGE and enemy.get("squad_coordinator") != null and is_instance_valid(enemy.squad_coordinator):
		target_pos = enemy.squad_coordinator.get_tactical_waypoint(enemy, enemy.target, enemy.attack_range * 0.7)
	return target_pos


func _update_path() -> void:
	var maps = NavigationServer3D.get_maps()
	if maps.is_empty():
		return

	var start_pos = enemy.global_position
	var target_pos: Vector3 = goal_point()

	path = NavigationServer3D.map_get_path(maps[0], start_pos, target_pos, true)
	path_index = 0

	_waiting_below = is_out_of_strike_reach(enemy) and not path.is_empty() \
		and absf(path[path.size() - 1].y - enemy.target.global_position.y) > STRIKE_HEIGHT
	if _waiting_below:
		_wait_spot_timer -= PATH_UPDATE_INTERVAL
		if _wait_spot == Vector3.INF or _wait_spot_timer <= 0.0:
			_wait_spot_timer = WAIT_SPOT_INTERVAL
			_wait_spot = CityBuilder.active.sheltered_spot(start_pos, enemy.target.global_position)
		path = NavigationServer3D.map_get_path(maps[0], start_pos, _wait_spot, true)


# No way up: stand behind something near by, facing the target, until it comes down.
func _wait_below(delta: float) -> void:
	var gap: Vector3 = _wait_spot - enemy.global_position
	gap.y = 0.0
	if gap.length() > 2.5:
		_follow_path(delta)
		return
	enemy.velocity.x = 0.0
	enemy.velocity.z = 0.0
	enemy.velocity.y = -1.0 if enemy.is_on_floor() else enemy.velocity.y - 19.6 * delta
	enemy.move_and_slide()
	var to_target: Vector3 = enemy.target.global_position - enemy.global_position
	to_target.y = 0.0
	if to_target.length() > 0.5:
		MechFacing.turn_toward(enemy, MechFacing.yaw_toward(to_target), 8.0 * delta)


func _follow_path(delta: float) -> void:
	if path.is_empty():
		# Direct movement fallback
		_direct_move(delta)
		return

	# Get current waypoint
	if path_index >= path.size():
		path_index = path.size() - 1

	var waypoint = path[path_index]
	var direction = (waypoint - enemy.global_position)
	direction.y = 0.0

	# If close to waypoint, move to next
	if direction.length() < 1.5:
		path_index += 1
		if path_index >= path.size():
			_direct_move(delta)
			return
		waypoint = path[path_index]
		direction = (waypoint - enemy.global_position)
		direction.y = 0.0

	# Move toward waypoint with mutual separation + local obstacle avoidance
	if direction.length() > 0.1 and enemy.get("ragdolled") != true:
		var separation := Vector3.ZERO
		if enemy.get("squad_coordinator") != null and is_instance_valid(enemy.squad_coordinator):
			separation = enemy.squad_coordinator.get_separation_vector(enemy, 6.0)

		var raw_dir: Vector3 = (direction.normalized() + separation * 1.3).normalized()
		# Raycast avoidance: steer around Environment (layer 2) blocking the way
		var space := enemy.get_world_3d().direct_space_state if enemy.get_world_3d() else null
		var move_dir: Vector3 = _NavAvoidance.steer_around(raw_dir, enemy.global_position, space, 3.5) if space else raw_dir
		enemy.velocity.x = move_dir.x * enemy.move_speed
		enemy.velocity.z = move_dir.z * enemy.move_speed
		if not enemy.is_on_floor():
			enemy.velocity.y -= 19.6 * delta
		elif enemy.velocity.y < 0.0:
			enemy.velocity.y = -1.0
		enemy.move_and_slide()
		_NavAvoidance.check_jump_clearance(enemy)
		# If slid into a wall, nudge along the wall so we don't stick in corners
		if enemy.get_slide_collision_count() > 0:
			enemy.velocity = _NavAvoidance.slide_along_wall(enemy.velocity, enemy)
			# If still barely moving, count as stuck and force a repath + wide steer
			if enemy.velocity.length() < 1.0:
				_stuck_time += delta
				if _stuck_time > 0.6:
					path_update_timer = 0.0
					_stuck_time = 0.0
					# Hard 90° escape
					var escape := raw_dir.rotated(Vector3.UP, deg_to_rad(90.0 if randf() < 0.5 else -90.0))
					enemy.velocity.x = escape.x * enemy.move_speed
					enemy.velocity.z = escape.z * enemy.move_speed
					enemy.move_and_slide()
			else:
				_stuck_time = 0.0
		else:
			# Reset stuck timer when making progress
			if enemy.global_position.distance_to(_last_pos) > 0.4:
				_stuck_time = 0.0
			else:
				_stuck_time += delta
				if _stuck_time > 1.0:
					path_update_timer = 0.0
					_stuck_time = 0.0
			_last_pos = enemy.global_position

		MechFacing.turn_toward(enemy, MechFacing.yaw_toward(direction), 8.0 * delta)


func _direct_move(delta: float) -> void:
	# Fallback: tactical movement toward target slot + separation + raycast steer
	var target_pos: Vector3 = enemy.target.global_position
	if enemy.get("squad_coordinator") != null and is_instance_valid(enemy.squad_coordinator):
		target_pos = enemy.squad_coordinator.get_tactical_waypoint(enemy, enemy.target, enemy.attack_range * 0.7)

	var direction = (target_pos - enemy.global_position)
	direction.y = 0.0

	var separation := Vector3.ZERO
	if enemy.get("squad_coordinator") != null and is_instance_valid(enemy.squad_coordinator):
		separation = enemy.squad_coordinator.get_separation_vector(enemy, 6.0)

	var raw_dir = (direction.normalized() + separation * 1.3).normalized()
	var space := enemy.get_world_3d().direct_space_state if enemy.get_world_3d() else null
	var move_dir = _NavAvoidance.steer_around(raw_dir, enemy.global_position, space, 3.5) if space else raw_dir
	if enemy.get("ragdolled") != true:
		enemy.velocity.x = move_dir.x * enemy.move_speed
		enemy.velocity.z = move_dir.z * enemy.move_speed
		if not enemy.is_on_floor():
			enemy.velocity.y -= 19.6 * delta
		elif enemy.velocity.y < 0.0:
			enemy.velocity.y = -1.0
		enemy.move_and_slide()
		_NavAvoidance.check_jump_clearance(enemy)
		if enemy.get_slide_collision_count() > 0:
			enemy.velocity = _NavAvoidance.slide_along_wall(enemy.velocity, enemy)

	if direction.length() > 0.1:
		MechFacing.turn_toward(enemy, MechFacing.yaw_toward(direction), 8.0 * delta)


func _is_low_hp() -> bool:
	if not enemy.health_system:
		return false
	var total_frame = 0.0
	var max_frame = 0.0
	for slot in enemy.health_system.parts:
		total_frame += enemy.health_system.parts[slot]["frame_hp"]
		max_frame += enemy.health_system.parts[slot]["max_frame"]
	return total_frame / max(max_frame, 1.0) < 0.3
