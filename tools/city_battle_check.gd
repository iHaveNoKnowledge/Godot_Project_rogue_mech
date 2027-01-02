extends Node
## Runs the real battle scene downtown for a while and takes pictures, to catch what bare-arena suites cannot.
##   godot --path . res://tools/city_battle_check.tscn -- <out_dir> <tile_x> <mood> <label> [node_type or -] [sub_zone]

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	GlobalData.reset_run_data()
	GlobalData.board.board_theme_id = "urban"
	GlobalData.board.combat_tile_terrain = "plain"
	GlobalData.board.combat_tile_sub_zone = "urban_downtown"
	GlobalData.board.board_seed = 777
	GlobalData.board.current_sector = 3
	GlobalData.board.current_tile = Vector2i(int(a[1]), 4)
	GlobalData.board.time_hour = 12.0
	load("res://scripts/arena/arena_generator.gd").forced_city_mood = int(a[2])
	GameManager.combat_node_type = a[4] if a.size() > 4 and a[4] != "-" else ""
	if a.size() > 5:
		GlobalData.board.combat_tile_sub_zone = a[5]
		GlobalData.board.board_theme_id = "suburb" if a[5].begins_with("suburb") else "urban"
	var world: Node = load("res://scenes/game_world.tscn").instantiate()
	add_child(world)
	await get_tree().create_timer(0.9).timeout
	_enemies("at 1 s")
	await get_tree().create_timer(2.5).timeout
	var city: CityBuilder = world.get_node("ArenaGenerator").city
	var mech: Node3D = world.get_node("Mecha")
	print("BATTLE express=%d mood=%d player=%s clear=%s" % [city.layout.expressway["type"], city.layout.mood, mech.global_position, city.layout.is_clear(mech.global_position, 1.0)])
	_enemies("at 4 s")
	_shot(a[0] + "/" + a[3] + "_1play.png")
	await get_tree().create_timer(10.0).timeout
	_enemies("after 10 s")
	_shot(a[0] + "/" + a[3] + "_2later.png")
	var cam := Camera3D.new()
	cam.far = 900.0
	add_child(cam)
	if city.expressway:
		var l := city.layout
		var span: DestructibleSpan = city.expressway.spans[city.expressway.spans.size() / 2]
		var x := city._along(span)
		for s in city.expressway.spans:
			if s.is_fallen:
				x = city._along(s)
		cam.position = l.express_point(x - 46.0, 17.0, 15.0)
		cam.look_at(l.express_point(x, 0.0, 6.0))
		cam.make_current()
		await get_tree().create_timer(0.3).timeout
		_shot(a[0] + "/" + a[3] + "_3deck.png")
		span.take_damage(9999.0)
		await get_tree().create_timer(3.5).timeout
		_shot(a[0] + "/" + a[3] + "_4fallen.png")
		if not l.expressway["ramps"].is_empty():
			var r: Array = l.expressway["ramps"][0]
			cam.position = l.express_point(r[0] - signf(r[1] - r[0]) * 22.0, 12.0, 9.0)
			cam.look_at(l.express_point(r[1], 0.0, 6.0))
			await get_tree().create_timer(0.3).timeout
			_shot(a[0] + "/" + a[3] + "_5ramp.png")
	print("BATTLE quitting")
	get_tree().quit()


func _enemies(when: String) -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is CharacterBody3D:
			print("BATTLE %s: %s at %s state=%s" % [when, e.name, (e as Node3D).global_position.snapped(Vector3.ONE * 0.1), e.state_machine.current_state.name if "state_machine" in e and e.state_machine else "-"])


func _shot(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path)
