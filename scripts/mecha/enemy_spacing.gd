extends RefCounted
## Keeps enemy units from standing inside each other.
##
## Enemies do not collide with one another (their masks omit the enemy layer), and the visible
## mech is far wider than its capsule. Each unit calls apply() once per physics frame and steps
## out of any neighbour's personal space, whichever AI, state or squad is driving it.
## Units call it deferred, so it corrects the result of all movement in that frame.
## A unit takes part when it has spacing_radius(); 0.0 means it takes no room (destroyed).

## Personal radius of a mech at scale 1.0, so two standard mechs keep 4.5 m between centres.
const MECH_RADIUS := 2.25
const TANK_RADIUS := 1.8
## Fastest a unit is eased out, in m/s. Above walking and sprint speed, so it cannot be walked through.
const MAX_PUSH_SPEED := 14.0


static func apply(unit: CharacterBody3D, delta: float) -> void:
	var radius: float = unit.spacing_radius()
	if radius <= 0.0 or not _can_be_moved(unit):
		return

	var push := Vector3.ZERO
	for other in unit.get_tree().get_nodes_in_group("enemy"):
		if other == unit or not other.has_method("spacing_radius"):
			continue
		var other_radius: float = other.spacing_radius()
		if other_radius <= 0.0:
			continue
		var away: Vector3 = unit.global_position - other.global_position
		away.y = 0.0
		var dist := away.length()
		var overlap: float = radius + other_radius - dist
		if overlap <= 0.0:
			continue
		# Two units on the exact same spot have no "away": pick opposite bearings for the pair.
		if dist < 0.01:
			var first: bool = unit.get_instance_id() < other.get_instance_id()
			away = Vector3.RIGHT if first else Vector3.LEFT
			dist = 1.0
		# Each side of a pair does half; against a unit that cannot budge, this one does it all.
		push += away / dist * overlap * (0.5 if _can_be_moved(other) else 1.0)

	if push != Vector3.ZERO:
		# Swept move, so a unit is never pushed through a wall or into the player.
		unit.move_and_collide(push.limit_length(MAX_PUSH_SPEED * delta))


## A mech with its legs gone lies where it fell.
static func _can_be_moved(unit: Node) -> bool:
	return unit.get("ragdolled") != true
