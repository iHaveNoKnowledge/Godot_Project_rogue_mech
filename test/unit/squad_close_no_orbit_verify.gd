extends Node
## SQUAD NO ORBIT VERIFY — a squad of enemies closing on the player must not circle it.
##
## Enemies run the Beehave tree in game (spawn_manager calls setup_beehave_tree, which turns the
## state machine off). Ranged pilots use EngageRangedAction: a flank slot on a ring around the
## player plus a perpendicular strafe. With several enemies that reads as circling. This test
## spawns a squad of Balanced (ranged) pilots on a navmesh and measures how much of their
## horizontal motion, while they stand 6-14 m from the player, is tangential to the player.

const MAX_SIDEWAYS_SHARE := 0.25
const SETTLE_FRAMES := 60
const SAMPLE_FRAMES := 360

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

	var region := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-100, 0, -100), Vector3(100, 0, -100), Vector3(100, 0, 100), Vector3(-100, 0, 100)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nm
	add_child(region)

	var player := Node3D.new()
	player.add_to_group("mecha")
	player.add_to_group("player")
	add_child(player)
	player.global_position = Vector3.ZERO

	# Ranged squad: Balanced pilots hold flank slots (EngageRangedAction).
	var ranged := await _measure_squad(player, "Balanced", [Vector3(-1, 1.0, -20.0), Vector3(0.5, 1.0, -21.0), Vector3(-2.5, 1.0, -21.5)])
	# Melee squad: Aggressive pilots prefer the blade inside 20 m (ChargeMeleeAction).
	var melee := await _measure_squad(player, "Aggressive", [Vector3(18.0, 1.0, -4.0), Vector3(19.0, 1.0, -1.0), Vector3(20.0, 1.0, -6.5)])

	_check(ranged["samples"] > 30, "ranged squad spent time in the 6-14 m band (%d samples)" % ranged["samples"])
	_check(ranged["share"] <= MAX_SIDEWAYS_SHARE, "ranged squad moves mostly radially near the player (sideways share %.2f, max %.2f)" % [ranged["share"], MAX_SIDEWAYS_SHARE])
	_check(melee["samples"] > 30, "melee squad spent time in the 6-14 m band (%d samples)" % melee["samples"])
	_check(melee["share"] <= MAX_SIDEWAYS_SHARE, "melee squad closes in without circling (sideways share %.2f, max %.2f)" % [melee["share"], MAX_SIDEWAYS_SHARE])

	print("SQUAD_NO_ORBIT_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


## Spawns a squad of one trait at the given starts and returns its sideways share while the
## members stand 6-14 m from the player.
func _measure_squad(player: Node3D, trait_name: String, starts: Array) -> Dictionary:
	var coord := EnemySquadCoordinator.new()
	add_child(coord)
	coord.setup_squad("orbit_" + trait_name, trait_name)
	var roles := ["vanguard", "flanker_left", "flanker_right"]
	var enemies: Array = []
	for i in range(starts.size()):
		var e: CharacterBody3D = (load("res://scenes/mecha/enemy_dummy.tscn") as PackedScene).instantiate()
		e.archetype = 0
		add_child(e)
		e.global_position = starts[i]
		e.squad_coordinator = coord
		coord.register_member(e, {"tactical_role": roles[i], "trait": trait_name})
		e.setup_beehave_tree(trait_name)
		enemies.append(e)

	for _f in range(SETTLE_FRAMES):
		await get_tree().physics_frame

	var sideways := 0.0
	var total := 0.0
	var samples := 0
	for _f in range(SAMPLE_FRAMES):
		await get_tree().physics_frame
		for e in enemies:
			if not is_instance_valid(e):
				continue
			var rel: Vector3 = e.global_position - player.global_position
			rel.y = 0.0
			var dist := rel.length()
			if dist < 6.0 or dist > 14.0:
				continue
			var v: Vector3 = e.velocity
			v.y = 0.0
			var speed := v.length()
			if speed < 0.2:
				continue
			var radial := rel / dist
			var tangent := v - radial * v.dot(radial)
			sideways += tangent.length()
			total += speed
			samples += 1

	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	coord.queue_free()
	return {"share": sideways / maxf(total, 0.001), "samples": samples}
