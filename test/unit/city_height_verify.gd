extends "res://test/unit/city_test_base.gd"
## CITY HEIGHT VERIFY: ramps, decks and clearance work for a body the size of the mech.

var _nav: Node


func _ready() -> void:
	tag = "CITY_HEIGHT"
	await _ramped()
	await _through()
	await _raised_ground()
	finish()


func _bake(city: CityBuilder) -> void:
	_nav = NavScript.new()
	_nav.set_process_mode(Node.PROCESS_MODE_INHERIT)
	add_child(_nav)
	_nav._setup_city(city)
	await _nav.city_baked
	await physics(4)


func _unbake() -> void:
	_nav.nav_region.free()
	_nav.free()
	await physics(2)


func _path_end(from: Vector3, to: Vector3) -> Vector3:
	var path := NavigationServer3D.map_get_path(NavigationServer3D.get_maps()[0], from, to, true)
	return path[path.size() - 1] if not path.is_empty() else Vector3.INF


func _ramped() -> void:
	var city := make_city(CityLayout.Express.RAMPED)
	var l := city.layout
	var e := l.expressway
	var r: Array = e["ramps"][0]
	var dir: float = signf(r[1] - r[0])
	var angle := rad_to_deg(atan2(CityLayout.DECK_TOP, absf(r[1] - r[0])))
	check(absf(angle - 14.04) < 0.5, "ramp climbs at %.1f degrees" % angle)

	var w := make_walker(l.express_point(r[0] - dir * 4.0, 0.0, 0.2))
	w.goal = l.express_point((e["spans"][0][0] + e["spans"][-1][1]) * 0.5, 0.0, 10.0)
	await physics(330)
	check(w.global_position.y > 9.8 and w.global_position.y < 10.4, "a mech drives up the ramp onto the deck (y %.2f)" % w.global_position.y)
	w.free()

	# Under the deck, on the street, crossing a full span.
	var span: Array = e["spans"][0]
	var u := make_walker(l.express_point(span[0] + 4.0, 5.0, 0.2))
	u.goal = l.express_point(span[1] - 3.0, 5.0)
	# Parked cars are not what this checks.
	for c in city.get_children():
		if c.is_in_group("cover"):
			c.free()
	await physics(200)
	check(u.global_position.distance_to(u.goal) < 3.0 and u.global_position.y < 0.3, "a mech drives the street under a span")
	var ray := PhysicsRayQueryParameters3D.create(u.global_position + Vector3(0, 0.1, 0), u.global_position + Vector3(0, 30, 0), 2)
	var hit := city.get_world_3d().direct_space_state.intersect_ray(ray)
	check(not hit.is_empty() and absf(hit["position"].y - 9.0) < 0.05, "9 m of clearance")
	u.free()

	await _bake(city)
	var street := city.street_points()[0]
	var top := l.express_point((e["from"] + e["to"]) * 0.5, 0.0, 10.0)
	var end := _path_end(street, top)
	check(end.distance_to(top) < 2.5, "walkers find the way from the street up to the deck (%.1f m off)" % end.distance_to(top))
	await _unbake()

	# A mech that dies on the deck stays there.
	var dead: Node3D = load("res://scenes/mecha/enemy_dummy_full.tscn").instantiate()
	add_child(dead)
	dead.global_position = top + Vector3(0, 0.2, 0)
	await physics(2)
	check(absf(dead._floor_y() - 10.0) < 0.1, "the floor under a wreck on the deck is the deck")
	dead.free()
	city.free()
	await physics(2)


func _through() -> void:
	var city := make_city(CityLayout.Express.THROUGH)
	var l := city.layout
	var e := l.expressway
	var half := l.footprint.n * 20.0
	check(e["scenery"][0][0] < -half - 150.0 and e["scenery"][-1][1] > half + 150.0, "a through deck runs far past both sides of the field")
	for side in [[e["from"], -1.0], [e["to"], 1.0]]:
		var w := make_walker(l.express_point(side[0] - side[1] * 12.0, 0.0, 10.1))
		w.speed = 30.0
		w.goal = l.express_point(side[0] + side[1] * 60.0, 0.0)
		for i in 150:
			if i % 30 == 0:
				w.velocity.y = 16.0
			await get_tree().physics_frame
		var along := w.global_position.x if e["axis"] == 0 else w.global_position.z
		check((along - side[0]) * side[1] < 4.0, "nobody leaves along the deck, even jumping")
		w.free()
	await _bake(city)
	var top := l.express_point((e["from"] + e["to"]) * 0.5, 0.0, 10.0)
	var end := _path_end(city.street_points()[0], top)
	check(end.y < 5.0, "walkers are never sent up to it (path ends at y %.1f)" % end.y)

	# A melee enemy whose target is up there goes to a sheltered spot and stands still.
	var target := make_walker(top + Vector3(0, 0.1, 0), "player")
	var enemy: CharacterBody3D = load("res://scenes/mecha/enemy_dummy_full.tscn").instantiate()
	enemy.archetype = 0
	add_child(enemy)
	enemy.global_position = city.street_points()[3] + Vector3(0, 0.3, 0)
	enemy.target = target
	await physics(5)
	enemy.target = target
	enemy.state_machine.transition_to("StateChase")
	for i in 900:
		await get_tree().physics_frame
		enemy.target = target
		if i > 120 and Vector2(enemy.velocity.x, enemy.velocity.z).length() < 0.1:
			break
	var at := enemy.global_position
	var moved := 0.0
	for i in 60:
		await get_tree().physics_frame
		enemy.target = target
		moved = maxf(moved, at.distance_to(enemy.global_position))
	check(moved < 1.0, "a melee enemy below an unreachable target holds its place (moved %.2f m)" % moved)
	enemy.free()
	target.free()
	await _unbake()
	city.free()
	await physics(2)


func _raised_ground() -> void:
	# Each raised segment on its own: a mech crosses it from end to end over the top.
	for id in [&"rise_plaza", &"rise_terrace", &"rise_carpark"]:
		var steep := 0.0
		for p in CitySegmentLibrary.all()[id]["parts"]:
			if p["kind"] == CityPart.Kind.RAMP:
				steep = maxf(steep, rad_to_deg(atan2(p["size"].y, p["size"].z)))
		check(steep <= 15.0, "%s ramps are at most 15 degrees (%.1f)" % [id, steep])
		for s in 400:
			var l := CityLayout.create(ArenaFootprint.create(s, 240.0), s, 0)
			var found := l.placements.filter(func(p): return p["id"] == id)
			if found.is_empty():
				continue
			var city := CityBuilder.build(self, l)
			for c in city.get_children():
				if c.is_in_group("cover"):
					c.free()
			var base := Transform3D(Basis(Vector3.UP, -found[0]["quarter"] * PI / 2.0), l.cell_center(found[0]["cell"]))
			await physics(2)
			var w := make_walker(base * Vector3(0, 0.1, 18.5))
			w.goal = base * Vector3(0, 0, -2.0)
			await physics(140)
			check(w.global_position.y > 2.4, "a mech drives up onto %s (y %.2f)" % [id, w.global_position.y])
			w.free()
			city.free()
			await physics(2)
			break
