extends "res://test/unit/city_test_base.gd"
## CITY ARENA VERIFY: the battle scene builds the segment city, and everything spawns on open street.


func _ready() -> void:
	tag = "CITY_ARENA"
	var mecha_spots_ok := true
	var enemy_spots_ok := true
	var spread := true
	var views_ok := true
	for x in 6:
		set_battle(Vector2i(x, 4))
		var world := make_arena()
		var arena := world.get_node("ArenaGenerator")
		var city: CityBuilder = arena.city
		if x == 0:
			_check_city(arena, city)
		await physics(2)
		var space := world.get_world_3d().direct_space_state
		for p in city.player_points():
			var ahead := p + Vector3.FORWARD.rotated(Vector3.UP, city.street_yaw(p)) * 12.0
			if not city.layout.is_clear(ahead, 0.5):
				views_ok = false
		# A squad that all asks for the same place must be spread out.
		var squad: Array = []
		for i in 6:
			squad.append(SpawnScript.snap_to_ground(Vector3(500, 1, 0), space))
		for i in 6:
			for j in i:
				if squad[i].distance_to(squad[j]) < 3.0:
					spread = false
		for p in city.edge_points():
			var hit := SpawnScript.snap_to_ground(p + Vector3(0, 1, 0), space)
			if absf(hit.y) > 0.2 or not city.layout.is_clear(hit, 1.5):
				mecha_spots_ok = false
		# Points sent anywhere at all, even inside towers or under the deck, must come back to the street.
		for i in 60:
			var p := Vector3(randf_range(-115, 115), 1, randf_range(-115, 115))
			var hit := SpawnScript.snap_to_ground(p, space)
			if hit.y > 4.2 or not city.layout.is_clear(hit, 1.5):
				enemy_spots_ok = false
		world.free()
	check(mecha_spots_ok, "arrival points are on open street")
	check(enemy_spots_ok, "any requested spawn lands on open ground, never on a roof or a deck")
	check(views_ok, "the player starts looking along open street")
	check(spread, "a squad sent to one place is spread out, not stacked")
	check(CityBuilder.active == null, "no city stays active after its battle")

	for z in [["urban", "urban_industrial", 1], ["urban", "urban_park", 2], ["suburb", "suburb_village", 3], ["suburb", "suburb_meadow", 4]]:
		set_battle(Vector2i(2, 4), z[1])
		GlobalData.board.board_theme_id = z[0]
		var world := make_arena()
		var c: CityBuilder = world.get_node("ArenaGenerator").city
		check(c != null and c.layout.zone == z[2] and not c.edge_points().is_empty(), z[1] + " is built from its own segments")
		world.free()

	var b := CityBuilding.new()
	b.setup_city(Vector3(8, 20, 8), 3, 0.0)
	add_child(b)
	b.take_damage(1.0)
	b.take_damage(99999.0)
	await get_tree().create_timer(0.7).timeout
	check(b.is_destroyed and b._look.z == 0.0 and not b._is_flashing, "a building killed mid-flash does not stay lit")
	check(absf(b._mesh_instance.scale.y - 1.6) < 0.05, "it ends as a low mound (%.2f m)" % b._mesh_instance.scale.y)

	_check_base_battle()
	finish()


func _check_city(arena: Node, city: CityBuilder) -> void:
	check(city != null and arena.get_node("ThemeStructures").has_node("SkyscraperCity"), "downtown builds the segment city")
	var seed_sys := preload("res://scripts/arena/arena_seed_system.gd").new()
	add_child(seed_sys)
	seed_sys.set_seed(3, Vector2i(0, 4))
	check(seed_sys.get_obstacle_positions(1, 240.0).is_empty(), "no random cover is scattered downtown")
	var buildings := city.get_children().filter(func(c): return c is CityBuilding)
	check(buildings.size() >= 10, "%d buildings can be destroyed" % buildings.size())
	var meshes := {}
	var mats := {}
	for b in buildings:
		meshes[b._mesh_instance.mesh] = true
		mats[b._mesh_instance.material_override] = true
	check(meshes.size() == 1 and mats.size() == 1, "every building shares one mesh and one material")
	check(city.street_points().size() >= 12, "%d open street points" % city.street_points().size())
	var covers := city.get_children().filter(func(c): return c.is_in_group("cover"))
	check(covers.size() >= 20, "%d pieces of cover" % covers.size())


func _check_base_battle() -> void:
	set_battle(Vector2i(1, 4))
	GameManager.combat_node_type = "enemy_base"
	var world := make_arena()
	GameManager.combat_node_type = ""
	var l: CityLayout = world.get_node("ArenaGenerator").city.layout
	var free := true
	for part in l.parts:
		if CityLayout._flat_rect(part).intersects(Rect2(-24, 14, 38, 30)):
			free = false
	check(free and l.expressway["type"] == CityLayout.Express.NONE, "a forward base battle leaves room for the base")
	world.free()
