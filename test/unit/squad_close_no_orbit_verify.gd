extends Node
## SQUAD CLOSE NO ORBIT VERIFY — several chasing enemies must not circle the player.
##
## Three squad mechs close on one player, starting bunched together. While they are between 4 m and
## 12 m away (chase or pacing), their horizontal motion must be
## mostly radial (toward or away from the player), not sideways. Sideways share is the
## tangential part of their velocity relative to the player, summed over all samples.

const MAX_SIDEWAYS_SHARE := 0.25
const SAMPLE_SECONDS := 3.0

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SQUAD_NO_ORBIT OK: " + name)
	else:
		_fails += 1
		printerr("SQUAD_NO_ORBIT FAIL: " + name)


func _ready() -> void:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	add_child(floor_body)

	var player := Node3D.new()
	add_child(player)
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.add_to_group("mecha")

	var coord := EnemySquadCoordinator.new()
	add_child(coord)
	coord.setup_squad("orbit_squad", "Orbit")

	var roles := ["vanguard", "flanker_left", "flanker_right"]
	var starts := [Vector3(-1, 1.0, -11.0), Vector3(0.5, 1.0, -12.0), Vector3(-2.5, 1.0, -12.5)]
	var enemies: Array = []
	for i in range(roles.size()):
		var e: CharacterBody3D = (load("res://scenes/mecha/enemy_dummy.tscn") as PackedScene).instantiate()
		e.archetype = 0
		add_child(e)
		e.global_position = starts[i]
		e.target = player
		e.squad_coordinator = coord
		coord.register_member(e, {"tactical_role": roles[i]})
		enemies.append(e)

	await get_tree().process_frame
	await get_tree().process_frame

	var sideways := 0.0
	var total := 0.0
	var samples := 0
	var frames := int(SAMPLE_SECONDS * 60.0)
	for _f in range(frames):
		await get_tree().physics_frame
		for e in enemies:
			if not is_instance_valid(e):
				continue
			var rel: Vector3 = e.global_position - player.global_position
			rel.y = 0.0
			var dist := rel.length()
			if dist > 12.0 or dist < 4.0:
				continue
			var v: Vector3 = e.velocity
			v.y = 0.0
			var speed := v.length()
			if speed < 0.2:
				continue
			var radial := rel.normalized()
			var tangent := v - radial * v.dot(radial)
			sideways += tangent.length()
			total += speed
			samples += 1

	var share := sideways / maxf(total, 0.001)
	_check(samples > 30, "enemies spent time in close chase (%d samples)" % samples)
	_check(share <= MAX_SIDEWAYS_SHARE, "close chase is mostly radial (sideways share %.2f, max %.2f)" % [share, MAX_SIDEWAYS_SHARE])

	print("SQUAD_NO_ORBIT_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
