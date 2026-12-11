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


## The ground under `point` (the pilot's feet go there): the first surface the pilot stands on that a ray down
## from `point` meets, the mech and the pilot excluded. Without one in reach, the level the mech stands on.
func _ground_below(point: Vector3, pilot: CharacterBody3D) -> Vector3:
	var floor_y: float = mecha.global_position.y
	var world := mecha.get_world_3d()
	if world != null:
		var query := PhysicsRayQueryParameters3D.create(point, Vector3(point.x, floor_y - 5.0, point.z),
			pilot.collision_mask, [mecha.get_rid(), pilot.get_rid()])
		var hit := world.direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			floor_y = (hit["position"] as Vector3).y
	return Vector3(point.x, floor_y, point.z)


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
