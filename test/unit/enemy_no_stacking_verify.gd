extends Node
## ENEMY NO STACKING VERIFY: enemies attacking together must not stand inside each other.
##
## Spawns two separate squads through the same calls the spawner uses (coordinator plus Beehave
## tree), lets them converge on a stationary player, and measures how often two enemy bodies
## overlap on the ground plane. Also drops two enemies on the exact same spot.

const SETTLE_FRAMES := 180
const SAMPLE_FRAMES := 420
## The capsule is under 1 m in radius but the visible mech (arms, pauldrons) is about 6 m wide,
## so centres closer than this read as two mechs standing in one another.
const MIN_GAP := 4.0
const MAX_OVERLAP_SHARE := 0.01

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("ENEMY_NO_STACKING OK: " + name)
	else:
		_fails += 1
		printerr("ENEMY_NO_STACKING FAIL: " + name)


func _ready() -> void:
	seed(12345)
	_add_static_box(Vector3(200.0, 1.0, 200.0), Vector3(0.0, -0.5, 0.0), 2)

	var region := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-100, 0, -100), Vector3(100, 0, -100), Vector3(100, 0, 100), Vector3(-100, 0, 100)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nm
	add_child(region)

	var player := _add_static_box(Vector3(2.0, 4.0, 2.0), Vector3(0.0, 2.0, 0.0), 1)
	player.add_to_group("mecha")
	player.add_to_group("player")

	for trait_name in ["Aggressive", "Balanced"]:
		var share: float = await _measure_two_squads(trait_name)
		_check(share <= MAX_OVERLAP_SHARE, "%s squads keep their bodies apart (overlap share %.3f, max %.3f)" % [trait_name, share, MAX_OVERLAP_SHARE])

	await _check_coincident_pair()
	await _check_tank_and_mech()

	print("ENEMY_NO_STACKING_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _add_static_box(size: Vector3, pos: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	add_child(body)
	return body


func _spawn_squad(id: String, trait_name: String, starts: Array) -> Array:
	var coord := EnemySquadCoordinator.new()
	add_child(coord)
	coord.setup_squad(id, id)
	var roles := ["vanguard", "flanker_left", "flanker_right"]
	var out: Array = [coord]
	for i in range(starts.size()):
		var e := _spawn_enemy(starts[i])
		e.squad_coordinator = coord
		coord.register_member(e, {"tactical_role": roles[i], "trait": trait_name})
		e.setup_beehave_tree(trait_name)
		out.append(e)
	return out


func _spawn_enemy(pos: Vector3) -> CharacterBody3D:
	var e: CharacterBody3D = (load("res://scenes/mecha/enemy_dummy.tscn") as PackedScene).instantiate()
	e.archetype = 0
	e.position = pos
	add_child(e)
	return e


## Share of (pair, frame) samples in which two enemy bodies overlap.
func _measure_two_squads(trait_name: String) -> float:
	var a := _spawn_squad("a_" + trait_name, trait_name, [Vector3(-4, 0.2, -24), Vector3(0, 0.2, -26), Vector3(4, 0.2, -24)])
	var b := _spawn_squad("b_" + trait_name, trait_name, [Vector3(-2, 0.2, -30), Vector3(2, 0.2, -32), Vector3(6, 0.2, -30)])
	var enemies: Array = a.slice(1) + b.slice(1)

	for _f in range(SETTLE_FRAMES):
		await get_tree().physics_frame

	var nearest := INF
	for e in enemies:
		nearest = minf(nearest, _ground_distance(e, get_tree().get_first_node_in_group("player")))
	_check(nearest <= 12.0, "%s squads still reach the player (nearest %.2f m)" % [trait_name, nearest])

	var overlapping := 0
	var samples := 0
	for _f in range(SAMPLE_FRAMES):
		await get_tree().physics_frame
		for i in range(enemies.size()):
			for j in range(i + 1, enemies.size()):
				samples += 1
				if _ground_distance(enemies[i], enemies[j]) < MIN_GAP:
					overlapping += 1

	for n in a + b:
		n.queue_free()
	await get_tree().physics_frame
	return float(overlapping) / float(maxi(samples, 1))


## Two enemies with no squad, dropped on one spot (slide-in or spawn jitter), must come apart.
func _check_coincident_pair() -> void:
	var one := _spawn_enemy(Vector3(30, 0.2, 30))
	var two := _spawn_enemy(Vector3(30, 0.2, 30))
	for _f in range(120):
		await get_tree().physics_frame
	var dist := _ground_distance(one, two)
	_check(dist >= MIN_GAP, "two enemies spawned on one spot come apart (distance %.2f, min %.2f)" % [dist, MIN_GAP])
	_check(absf(one.global_position.y - two.global_position.y) < 0.5, "neither stands on top of the other (heights %.2f / %.2f)" % [one.global_position.y, two.global_position.y])
	one.queue_free()
	two.queue_free()


## Tanks use another script; a mech must not park inside one either.
func _check_tank_and_mech() -> void:
	var tank: CharacterBody3D = (load("res://scenes/mecha/enemy_tank.tscn") as PackedScene).instantiate()
	tank.position = Vector3(-30, 1.0, 30)
	add_child(tank)
	tank.treads_destroyed = true
	var mech := _spawn_enemy(Vector3(-30, 0.2, 30))
	mech.set_stunned(true)
	for _f in range(120):
		await get_tree().physics_frame
	var dist := _ground_distance(tank, mech)
	_check(dist >= 3.0, "a mech and a tank on one spot come apart (distance %.2f, min 3.00)" % dist)
	tank.queue_free()
	mech.queue_free()


func _ground_distance(a: Node3D, b: Node3D) -> float:
	var d := a.global_position - b.global_position
	d.y = 0.0
	return d.length()
