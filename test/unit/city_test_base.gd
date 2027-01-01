extends Node3D
## Shared helpers for the downtown suites.

const ArenaScript := preload("res://scripts/arena/arena_generator.gd")
const SpawnScript := preload("res://scripts/systems/spawn_manager.gd")
const NavScript := preload("res://scripts/arena/arena_nav_setup.gd")

var fails := 0
var tag := "CITY"


func check(cond: bool, name: String) -> void:
	if cond:
		print(tag + " OK: " + name)
	else:
		fails += 1
		printerr(tag + " FAIL: " + name)


func finish() -> void:
	print("%s DONE fails=%d" % [tag, fails])
	get_tree().quit(1 if fails > 0 else 0)


func set_battle(tile: Vector2i, zone := "urban_downtown") -> void:
	GlobalData.reset_run_data()
	GlobalData.board.board_theme_id = "urban"
	GlobalData.board.combat_tile_terrain = "plain"
	GlobalData.board.combat_tile_sub_zone = zone
	GlobalData.board.board_seed = 777
	GlobalData.board.current_sector = 3
	GlobalData.board.current_tile = tile
	GlobalData.board.time_hour = 12.0


## A world holding just the arena. Freed by the caller.
func make_arena() -> Node3D:
	var world := Node3D.new()
	var arena: Node3D = ArenaScript.new()
	arena.name = "ArenaGenerator"
	world.add_child(arena)
	add_child(world)
	return world


## A bare city with the wanted expressway and mood, over the first seed that gives one.
func make_city(express: int, mood := 0, size := 240.0) -> CityBuilder:
	for s in 400:
		var l := CityLayout.create(ArenaFootprint.create(s, size), s, mood)
		if l.expressway["type"] == express:
			return CityBuilder.build(self, l)
	return null


## A stand-in the size of the player's mech. Walks towards a point.
func make_walker(at: Vector3, group := "") -> CharacterBody3D:
	var w := Walker.new()
	w.collision_layer = 1
	w.collision_mask = 2
	w.floor_max_angle = deg_to_rad(60)
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.96
	cap.height = 6.31
	col.shape = cap
	col.position.y = 3.155
	w.add_child(col)
	if group != "":
		w.add_to_group(group)
	add_child(w)
	w.global_position = at
	return w


class Walker extends CharacterBody3D:
	var goal := Vector3.INF
	var speed := 16.0
	var damage := 0.0
	var hits := 0

	func take_damage(amount: float, _type := "kinetic") -> void:
		damage += amount
		hits += 1

	func _physics_process(delta: float) -> void:
		var d := goal - global_position if goal != Vector3.INF else Vector3.ZERO
		d.y = 0.0
		d = d.normalized() * speed if d.length() > 1.0 else Vector3.ZERO
		velocity = Vector3(d.x, velocity.y - 20.0 * delta, d.z)
		move_and_slide()


func physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
