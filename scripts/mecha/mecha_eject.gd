class_name MechaEject
extends Node

## -----------------------------------------------------------------------------
## MECHA EJECT & BOARDING SYSTEM — GTA-Style Decoupled Pilot-Mech Transitions
##
## Supports:
##   • Voluntary Dismount anytime via [F] key.
##   • Emergency Eject upon catastrophic chassis destruction.
##   • Dynamic Boarding into ANY unoccupied mech on the battlefield (original,
##     backup, fleet units, or captured mechas).
## -----------------------------------------------------------------------------

@onready var mecha: CharacterBody3D = get_parent()

var pilot_scene: PackedScene = preload("res://scenes/pilot/pilot.tscn")


func _ready() -> void:
	pass


## Voluntary or emergency pilot dismount from the mech cockpit
func dismount_pilot(is_emergency: bool = false) -> void:
	if mecha == null or not is_instance_valid(mecha):
		return
	if mecha.has_meta("is_parked") or mecha.has_meta("is_unoccupied"):
		return

	var now := Time.get_ticks_msec()
	mecha.set_meta("last_mount_toggle_time", now)

	if is_emergency:
		EventBus.eject_initiated.emit()

	# Put current mecha into power-down / standby state
	if mecha.has_method("power_down"):
		mecha.power_down()
	else:
		mecha.set_meta("is_parked", true)
		mecha.set_meta("is_unoccupied", true)
		mecha.set_physics_process(false)
		mecha.add_to_group("boardable_mech")
		mecha.add_to_group("backup_mech")
		if mecha.has_method("set_cockpit_open"):
			mecha.set_cockpit_open(true, true)
		if mecha.has_method("set_cockpit_pilot_seated"):
			mecha.set_cockpit_pilot_seated(false)

	# Spawn pilot on foot
	var pilot: CharacterBody3D = pilot_scene.instantiate()
	var parent_node = mecha.get_parent()
	if parent_node == null:
		parent_node = get_tree().current_scene
	parent_node.add_child(pilot)

	# The cockpit opens at the rear (frame shapes spec 4.7): the pilot steps down to the ground below where the seat
	# slides out to, behind the mech. EjectPoint (also behind) and a fixed offset back are the fallbacks for a mech
	# without a seat.
	var exit_pos = null
	var pmm = mecha.get_node_or_null("PartMeshManager")
	if pmm and pmm.has_method("cockpit_exit_position"):
		exit_pos = pmm.cockpit_exit_position()
	var eject_point = mecha.get_node_or_null("EjectPoint")
	if not (exit_pos is Vector3):
		if eject_point:
			exit_pos = eject_point.global_position
		else:
			exit_pos = mecha.global_position + mecha.global_transform.basis.z * 2.2
	pilot.global_position = _ground_below(exit_pos as Vector3, pilot)

	pilot.set_meta("last_mount_toggle_time", now)

	EventBus.interaction_prompt_updated.emit("", false)
	EventBus.camera_mode_changed.emit("eject")
	EventBus.mecha_occupancy_changed.emit(false)
	EventBus.pilot_spawned.emit(pilot)
	GameManager.enter_eject()


## Landing search: how far below the mech's feet the ground may lie, how far above the exit point the second, higher
## search starts (an exit point inside a wall lower than that lands on the wall's top), and the candidate spots as
## (sideways, further back) offsets from the exit point in metres along the mech's own axes, nearest first. None lies
## toward the mech: the pilot steps off away from it.
const LANDING_DROP := 5.0
const LANDING_RISE := 3.0
const LANDING_OFFSETS := [
	Vector2(0.0, 0.0), Vector2(0.0, 0.8), Vector2(0.9, 0.0), Vector2(-0.9, 0.0), Vector2(0.9, 0.8), Vector2(-0.9, 0.8),
	Vector2(0.0, 1.6), Vector2(1.8, 0.0), Vector2(-1.8, 0.0), Vector2(1.8, 0.8), Vector2(-1.8, 0.8), Vector2(0.0, 2.4),
]
## Lift of the free-spot test above the ground, so the ground the pilot stands on does not count as blocking.
const LANDING_CLEARANCE := 0.05


## Where the pilot's feet go when stepping off at `point` (the seat's open position): the ground under it, at a spot
## where the pilot's body fits. A ray down from `point` finds the first static surface the pilot stands on (the mech,
## the pilot and other bodies, such as another mech or a pilot, are never ground). A spot inside a wall, under a
## ledge, inside another body or inside the mech itself is rejected by a shape test with the pilot's collision shape;
## then the spots around it are tried (further back, then to the sides), then the same spots searched from
## LANDING_RISE higher (the top of a low wall). If no spot fits, the pilot steps down under the exit point.
func _ground_below(point: Vector3, pilot: CharacterBody3D) -> Vector3:
	var base: Vector3 = mecha.global_position
	var world := mecha.get_world_3d()
	if world == null:
		return Vector3(point.x, base.y, point.z)
	var space := world.direct_space_state
	var basis: Basis = mecha.global_transform.basis
	var side := Vector3(basis.x.x, 0.0, basis.x.z).normalized()
	var back := Vector3(basis.z.x, 0.0, basis.z.z).normalized()
	for rise in [0.0, LANDING_RISE]:
		for o in LANDING_OFFSETS:
			var off: Vector2 = o
			var spot := point + side * off.x + back * off.y + Vector3.UP * float(rise)
			var ground = _ground_at(space, spot, base.y - LANDING_DROP, pilot)
			if ground is Vector3 and _spot_free(space, ground as Vector3, pilot):
				return ground as Vector3
	var below = _ground_at(space, point, base.y - LANDING_DROP, pilot)
	return below if below is Vector3 else Vector3(point.x, base.y, point.z)


## The first static surface straight down from `from` to height `low_y`, or null. Bodies that move (characters and
## rigid bodies: other mechs, pilots, debris) are skipped, so the pilot never lands on top of one.
func _ground_at(space: PhysicsDirectSpaceState3D, from: Vector3, low_y: float, pilot: CharacterBody3D) -> Variant:
	var exclude: Array[RID] = [mecha.get_rid(), pilot.get_rid()]
	for i in 8:
		var query := PhysicsRayQueryParameters3D.create(from, Vector3(from.x, low_y, from.z), pilot.collision_mask, exclude)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return null
		if hit["collider"] is CharacterBody3D or hit["collider"] is RigidBody3D:
			exclude.append(hit["rid"] as RID)
			continue
		return hit["position"] as Vector3
	return null


## True when the pilot's collision shape, standing with its feet at `feet`, overlaps nothing (the mech included).
func _spot_free(space: PhysicsDirectSpaceState3D, feet: Vector3, pilot: CharacterBody3D) -> bool:
	var col := pilot.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col == null or col.shape == null:
		return true
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = col.shape
	query.transform = Transform3D(Basis(), feet + Vector3.UP * LANDING_CLEARANCE) * col.transform
	query.collision_mask = pilot.collision_mask
	query.exclude = [pilot.get_rid()]
	return space.intersect_shape(query, 1).is_empty()


## Emergency eject backwards compatibility alias
func initiate_eject() -> void:
	dismount_pilot(true)


## Boards any target mecha on the field, waking it up and transferring controls. Closing the cockpit runs the
## dismount in reverse: the seat with the pilot slides back in, then the rear hatch closes.
static func board_mecha(target_mecha: CharacterBody3D) -> void:
	if target_mecha == null or not is_instance_valid(target_mecha):
		return

	var now := Time.get_ticks_msec()

	# Remove active on-foot pilot
	var tree = target_mecha.get_tree()
	if tree:
		var pilots = tree.get_nodes_in_group("pilot")
		for p in pilots:
			if is_instance_valid(p):
				p.queue_free()

	# Register newly boarded mecha as the active player mecha
	GameManager.active_player_mecha = target_mecha
	target_mecha.set_meta("last_mount_toggle_time", now)

	# Wake up target mecha
	if target_mecha.has_method("power_up"):
		target_mecha.power_up()
	else:
		target_mecha.remove_meta("is_parked")
		target_mecha.remove_meta("is_unoccupied")
		target_mecha.remove_from_group("boardable_mech")
		target_mecha.remove_from_group("backup_mech")
		target_mecha.set_physics_process(true)
		target_mecha.visible = true
		var col = target_mecha.get_node_or_null("CollisionShape3D")
		if col:
			col.set_deferred("disabled", false)
		for child in target_mecha.get_children():
			child.set_process(true)
			child.set_physics_process(true)
		if target_mecha.has_method("_apply_chassis_from_global_data"):
			target_mecha._apply_chassis_from_global_data()
		if target_mecha.has_method("_recalculate_weight"):
			target_mecha._recalculate_weight()
		if target_mecha.has_method("set_cockpit_open"):
			target_mecha.set_cockpit_open(false, true)
		if target_mecha.has_method("set_cockpit_pilot_seated"):
			target_mecha.set_cockpit_pilot_seated(true)
		elif "current_speed" in target_mecha:
			# Fallback: ensure speed is not zeroed
			if float(target_mecha.get("current_speed")) == 0.0:
				target_mecha.set("current_speed", 7.0)
		if "velocity" in target_mecha:
			target_mecha.velocity = Vector3.ZERO

	EventBus.interaction_prompt_updated.emit("", false)
	if EventBus.has_signal("camera_target_changed"):
		EventBus.camera_target_changed.emit(target_mecha)
	EventBus.camera_mode_changed.emit("combat")
	EventBus.mecha_occupancy_changed.emit(true)
	GameManager.resume_combat()


## Legacy alias for compatibility with existing callers
func board_parked_mecha(parked_mecha: CharacterBody3D) -> void:
	board_mecha(parked_mecha if parked_mecha else mecha)


## Legacy alias for backup mech boarding
func board_backup_mech(backup_mech: CharacterBody3D) -> void:
	board_mecha(backup_mech if backup_mech else mecha)
