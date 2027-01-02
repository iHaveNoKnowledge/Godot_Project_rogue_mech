extends "res://test/unit/city_test_base.gd"
## CITY MOOD VERIFY: the same segments make an evacuated, a ruined and a night city.


func _ready() -> void:
	tag = "CITY_MOOD"
	var fallen := {}
	for mood in 3:
		var city := make_city(CityLayout.Express.THROUGH, mood)
		fallen[mood] = city.get_children().filter(func(c): return c is CityBuilding and c.is_destroyed).size()
		var broken := city.expressway.spans.filter(func(s): return s.is_fallen).size()
		check(broken == (1 if mood == CityLayout.Mood.RUINED else 0), "mood %d starts with %d broken spans" % [mood, broken])
		var night: bool = mood == CityLayout.Mood.NIGHT
		check((city.lights.size() > 0) == night and city.lights.size() <= 8, "mood %d has %d real lights" % [mood, city.lights.size()])
		check(city.lights.all(func(x): return not x.shadow_enabled), "none of them casts shadows")
		check(CityMeshes.material("city_building").get_shader_parameter("night") == (1.0 if night else 0.0), "windows are lit only at night")
		var sky := city.get_node("Skyline").get_children()
		check(sky.size() > 30 and sky.all(func(m): return m.material_override == CityMeshes.material("city_building") and m.cast_shadow == 0), "the skyline uses the building look and casts no shadow")
		city.free()
	check(fallen[0] == 0 and fallen[2] == 0 and fallen[1] >= 3, "only the ruined city starts with fallen buildings (%d)" % fallen[1])

	set_battle(Vector2i(3, 4))
	GlobalData.board.time_hour = 23.0
	var world := make_arena()
	check(world.get_node("ArenaGenerator").city.layout.mood == CityLayout.Mood.NIGHT, "night on the campaign clock is night in the city")
	world.free()
	finish()
