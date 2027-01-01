extends "res://test/unit/city_test_base.gd"
## CITY BREAK VERIFY: spans crack, warn, fall and become slopes. Cars burn and blow up. Lamps fall.


func _ready() -> void:
	tag = "CITY_BREAK"
	var city := make_city(CityLayout.Express.THROUGH)
	var l := city.layout
	var e := l.expressway
	var nav := NavScript.new()
	add_child(nav)
	nav._setup_city(city)
	await nav.city_baked
	await physics(3)
	for c in city.get_children():
		if c.is_in_group("cover"):
			c.free()
	await get_tree().create_timer(1.2).timeout
	var bakes: int = nav.city_bake_count

	var i: int = city.expressway.spans.size() / 2
	var span := city.expressway.spans[i]
	var mid := city._along(span)
	var low_end: float = mid - span.hinge * span.length * 0.3
	var player := make_walker(l.express_point(low_end, 1.0, 0.1), "player")
	player.add_to_group("mecha")
	var enemy := make_walker(l.express_point(low_end + 3.0, -2.0, 0.1), "enemy")
	var bystander := make_walker(l.express_point(mid, 9.4, 0.1), "enemy")
	await physics(3)

	span.take_damage(span.MAX_HP * 0.45)
	check(not span.is_cracked, "no cracks above half health")
	span.take_damage(span.MAX_HP * 0.1)
	check(span.is_cracked and not span.is_falling, "it cracks at half health")
	span.take_damage(9999.0)
	# A building falling at the same moment must share the same new bake.
	var tower: CityBuilding = city.get_children().filter(func(c): return c is CityBuilding)[0]
	await get_tree().create_timer(0.7).timeout
	check(span.is_falling and absf(span.position.y - 10.0) < 0.01 and player.hits == 0, "it warns before it falls")
	await get_tree().create_timer(1.1).timeout
	tower.take_damage(99999.0)
	check(span.is_fallen, "then it falls")
	check(player.hits == 1 and enemy.hits == 1, "both sides below are hit once (%d, %d)" % [player.hits, enemy.hits])
	check(bystander.hits == 0, "someone on the pavement is not")
	await physics(10)
	for w in [player, enemy]:
		var across: float = (w.global_position.z if e["axis"] == 0 else w.global_position.x) - e["center"]
		check(absf(across) > 7.5 and w.global_position.y < 0.5, "nobody is left inside the slab")

	await get_tree().create_timer(1.6).timeout
	check(nav.city_bake_count == bakes + 1, "two falls close together share one bake (%d)" % (nav.city_bake_count - bakes))
	await physics(3)
	var hinge_x := mid + span.hinge * (span.length * 0.5 + 8.0)
	var deck := l.express_point(hinge_x, 0.0, 10.0)
	var path := NavigationServer3D.map_get_path(NavigationServer3D.get_maps()[0], city.street_points()[0], deck, true)
	check(not path.is_empty() and path[path.size() - 1].distance_to(deck) < 2.5, "walkers find the way up the fallen span")
	var climber := make_walker(l.express_point(mid - span.hinge * (span.length * 0.5 + 4.0), 0.0, 0.1))
	climber.goal = deck
	await physics(330)
	check(climber.global_position.y > 9.7, "a mech drives up the fallen span (y %.2f)" % climber.global_position.y)

	# Street objects fall when a mech touches them.
	var lamp := 0
	for n in city.street_props.size():
		if city.street_props[n]["kind"] == CityPart.Kind.LAMP and not city.street_props[n]["fallen"] and l.is_clear(city.street_props[n]["xform"].origin, 1.3):
			lamp = n
	climber.goal = Vector3.INF
	climber.global_position = city.street_props[lamp]["xform"].origin + Vector3(0.6, 0.1, 0)
	await physics(5)
	check(city.street_props[lamp]["fallen"], "a touched lamp falls over")

	var car := CityCar.new()
	car.setup_car(Vector3(2.2, 1.7, 4.8), 1)
	add_child(car)
	car.global_position = Vector3(0, 300, 0)
	var blasts := [0]
	car.blew_up.connect(func(_p): blasts[0] += 1)
	car.take_damage(30.0)
	check(not car.is_burning, "a scratched car just sits there")
	car.take_damage(100.0)
	check(car.is_burning and blasts[0] == 0, "a wrecked car burns first")
	car.take_damage(100.0)
	await get_tree().create_timer(2.0).timeout
	check(car.is_wreck and blasts[0] == 1, "then blows up once")

	# Leaving the battle mid-warning, mid-burn and mid-bake.
	city.expressway.spans[0 if i != 0 else -1].take_damage(9999.0)
	nav._request_city_bake()
	nav._bake_city()
	await get_tree().create_timer(0.3).timeout
	nav.nav_region.free()
	nav.free()
	city.free()
	await get_tree().create_timer(1.6).timeout
	check(CityBuilder.active == null, "leaving mid-collapse is clean")
	finish()
