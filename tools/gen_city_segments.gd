extends SceneTree
## Wrote the first set of segment scenes. The scenes are now the source: edit them in the editor.
## Running this again overwrites them: godot --headless --path . -s res://tools/gen_city_segments.gd

const OUT := "res://scenes/arena/city/"
const K := CityPart.Kind
var _seg: CitySegment


func _init() -> void:
	_straight()
	_cross()
	_tee()
	_corner()
	_dead_end()
	_lots()
	_heights()
	quit()


func _begin(id: String, edges: int, surface := CitySegment.Surface.PAVING, height := false) -> void:
	_seg = CitySegment.new()
	_seg.name = id.to_pascal_case()
	_seg.segment_id = id
	_seg.edges = edges
	_seg.surface = surface
	_seg.is_height = height


func _add(kind: int, pos: Vector3, size: Vector3, hmax := 0.0, chance := 1.0, yaw := 0.0) -> void:
	var p := CityPart.new()
	p.name = "%s%d" % [String(K.keys()[kind]).to_pascal_case(), _seg.get_child_count()]
	p.kind = kind
	p.size = size
	p.height_max = hmax
	p.chance = chance
	p.position = pos
	p.rotation_degrees.y = yaw
	_seg.add_child(p)
	p.owner = _seg


func _end() -> void:
	var ps := PackedScene.new()
	ps.pack(_seg)
	ResourceSaver.save(ps, OUT + String(_seg.segment_id) + ".tscn")
	_seg.free()


func _bld(x: float, z: float, w: float, d: float, h0: float, h1: float, chance := 1.0) -> void:
	_add(K.BUILDING, Vector3(x, 0, z), Vector3(w, h0, d), h1, chance)


func _car(x: float, z: float, yaw := 0.0, chance := 0.6) -> void:
	_add(K.CAR, Vector3(x, 0, z), Vector3(2.2, 1.7, 4.8), 0.0, chance, yaw)


func _barrier(x: float, z: float, yaw := 0.0, chance := 0.7, y := 0.0) -> void:
	_add(K.BARRIER, Vector3(x, y, z), Vector3(6, 2.2, 1.2), 0.0, chance, yaw)


func _container(x: float, z: float, yaw := 0.0, chance := 0.7) -> void:
	_add(K.CONTAINER, Vector3(x, 0, z), Vector3(3.4, 3.4, 8), 0.0, chance, yaw)


func _lamp(x: float, z: float, yaw: float) -> void:
	_add(K.LAMP, Vector3(x, 0, z), Vector3(0.4, 7.5, 0.4), 0.0, 1.0, yaw)


func _tree(x: float, z: float, y := 0.0, chance := 0.85) -> void:
	_add(K.TREE, Vector3(x, y, z), Vector3(3.5, 6.5, 3.5), 0.0, chance)


func _sign(x: float, z: float, yaw := 0.0, chance := 0.7) -> void:
	_add(K.SIGN, Vector3(x, 0, z), Vector3(2.4, 5.0, 0.3), 0.0, chance, yaw)


# Lamps on both kerbs of a north-south road. A lamp's arm points to its own -Z.
func _road_lamps() -> void:
	_lamp(-9.0, -10.0, -90.0)
	_lamp(9.0, 10.0, 90.0)


func _straight() -> void:
	_begin("straight_shops", 5)
	for s in [-1.0, 1.0]:
		for e in [-1.0, 1.0]:
			_bld(15.6 * s, 11.7 * e, 8.4, 16.0, 8, 16)
	_road_lamps()
	_car(-6.3, -6); _car(6.3, 9); _car(6.3, -14, 180); _car(-6.3, 13, 8.0, 0.4)
	_sign(9.4, 0, 90); _barrier(-3, 2, 12, 0.5)
	_end()
	_begin("straight_offices", 5)
	_bld(-15.6, -11.7, 8.4, 16.0, 24, 44); _bld(-15.6, 11.7, 8.4, 16.0, 20, 36)
	_bld(15.6, -11.7, 8.4, 16.0, 20, 40); _bld(15.6, 11.7, 8.4, 16.0, 28, 52)
	_road_lamps()
	_tree(-9.4, 2); _tree(9.4, -2); _car(6.3, 2); _car(-6.3, -12, 180)
	_barrier(2.5, -7, 0, 0.6); _barrier(-3, 9, 90, 0.5)
	_end()
	_begin("straight_alley", 5)
	_bld(-15.6, -13.6, 8.4, 12.0, 12, 24); _bld(-15.6, 12.6, 8.4, 14.0, 12, 28)
	_bld(15.6, -9.7, 8.4, 20.0, 16, 32)
	_container(15.4, 17, 90); _barrier(15, 2, 0, 0.6)
	_road_lamps()
	_car(-6.3, 1); _car(6.3, -8, 184); _barrier(0, 12, 6, 0.6)
	_end()


func _signals() -> void:
	_add(K.SIGNAL, Vector3(-9.3, 0, -9.3), Vector3(0.4, 7.0, 0.4), 0, 1, -90)
	_add(K.SIGNAL, Vector3(9.3, 0, 9.3), Vector3(0.4, 7.0, 0.4), 0, 1, 90)


func _cross() -> void:
	_begin("cross_signals", 15)
	for s in [-1.0, 1.0]:
		for e in [-1.0, 1.0]:
			_bld(15.6 * s, 15.6 * e, 8.4, 8.4, 12, 32)
	_signals()
	_car(-4, 14); _car(13, 4, 90); _barrier(-13, -3, 80, 0.6); _barrier(3, -13, 0, 0.6)
	_end()
	_begin("cross_island", 15)
	_bld(-15.6, -15.6, 8.4, 8.4, 24, 48); _bld(15.6, 15.6, 8.4, 8.4, 16, 32)
	_add(K.BARRIER, Vector3.ZERO, Vector3(5, 1.0, 5))
	_tree(0, 0, 0.9, 1.0)
	_tree(14, -14); _tree(-14, 14); _sign(11, -11, 45); _barrier(-13.5, 10.5, 45)
	_signals()
	_car(4, -14, 180); _car(-14, -4, 95)
	_end()


func _tee() -> void:
	_begin("tee_shops", 7)
	_bld(-15.6, -11.7, 8.4, 16.0, 8, 16); _bld(-15.6, 11.7, 8.4, 16.0, 8, 20)
	_bld(15.6, -15.6, 8.4, 8.4, 12, 20); _bld(15.6, 15.6, 8.4, 8.4, 8, 16)
	_lamp(-9, -12, -90); _signals()
	_car(-6.3, 9); _car(14, 4.5, 90); _barrier(4, -13, 0, 0.6); _sign(-9.4, 0, 90)
	_end()
	_begin("tee_offices", 7)
	_bld(-15.6, -11.7, 8.4, 16.0, 28, 52); _bld(-15.6, 12.7, 8.4, 14.0, 20, 36)
	_bld(15.6, -15.6, 8.4, 8.4, 20, 40)
	_tree(13.5, 13); _tree(17, 17); _barrier(13, 11.2, 0, 0.8)
	_lamp(-9, 12, -90); _signals()
	_car(-5, -14); _container(3, 14, 15, 0.5)
	_end()


func _corner() -> void:
	_begin("corner_lowrise", 3)
	_bld(-15.6, -11.7, 8.4, 16.0, 8, 20); _bld(-13.6, 13.6, 12.0, 12.0, 8, 16)
	_bld(11.7, 15.6, 16.0, 8.4, 8, 20); _bld(15.6, -15.6, 8.4, 8.4, 8, 16)
	_lamp(-9, -10, -90); _lamp(10, 9, 0)
	_car(-4, -4, 45); _car(6, -14, 180); _barrier(-2, 4, 45, 0.7)
	_end()
	_begin("corner_tower", 3)
	_bld(-15.6, -11.7, 8.4, 16.0, 16, 28); _bld(-13.0, 13.0, 13.0, 13.0, 36, 64)
	_bld(11.7, 15.6, 16.0, 8.4, 16, 28)
	_tree(13.5, -13.5); _tree(17, -17); _sign(11, -11, 45)
	_lamp(-9, -10, -90); _lamp(10, 9, 0)
	_car(13, 4, 90); _barrier(0, 0, 45, 0.6)
	_end()


func _dead_end() -> void:
	_begin("dead_end", 1)
	_bld(-15.6, -9.7, 8.4, 20.0, 12, 28); _bld(15.6, -9.7, 8.4, 20.0, 12, 28)
	_bld(-11.7, 15.6, 16.0, 8.4, 12, 24); _bld(11.7, 15.6, 16.0, 8.4, 16, 32)
	_barrier(-6.6, 9.5, 0, 1); _barrier(6.6, 9.5, 0, 1)
	_lamp(-9, -5, -90); _car(5, -6, 10); _container(-5, -12, 6, 0.6)
	_end()


func _lots() -> void:
	_begin("lot_tower", 0)
	_bld(0, 0, 22, 22, 44, 72)
	_tree(-15.5, -15.5); _tree(15.5, 15.5); _sign(15.5, -15.5, 45); _barrier(-15.5, 15, 45)
	_end()
	_begin("lot_parking", 0, CitySegment.Surface.PARKING)
	for i in 5:
		_car(-12.0 + 6.0 * i, -9.5, 0, 0.6)
		_car(-12.0 + 6.0 * i, 9.5, 180, 0.6)
	_lamp(-15, 0, -90); _lamp(15, 0, 90); _container(0, 0, 90, 0.5); _barrier(-9, 0, 90, 0.5)
	_end()
	_begin("lot_park", 0, CitySegment.Surface.GRASS)
	for p in [[-13, -13], [-4, -14], [13, -12], [14, -3], [-14, 4], [-12, 13], [3, 13], [13, 14]]:
		_tree(p[0], p[1])
	_add(K.BARRIER, Vector3.ZERO, Vector3(6, 1.4, 6)); _sign(0, 7)
	_barrier(-7, 0, 90); _barrier(7, 1, 90)
	_end()
	_begin("lot_fuel", 0)
	_add(K.CANOPY, Vector3(-5, 0, 0), Vector3(16, 9.0, 14))
	_add(K.BARRIER, Vector3(-8, 0, 0), Vector3(1.2, 2.0, 5)); _add(K.BARRIER, Vector3(-2, 0, 0), Vector3(1.2, 2.0, 5))
	_bld(11, 0, 7, 14, 4, 8); _sign(-15, 14, 0, 1.0); _car(-11, 5); _container(-5, 12, 90)
	_end()
	_begin("lot_construction", 0, CitySegment.Surface.DIRT)
	_add(K.CANOPY, Vector3(-4, 0, -4), Vector3(18, 9.0, 18)); _add(K.CANOPY, Vector3(-4, 9, -4), Vector3(18, 9.0, 18))
	_container(13, 8); _container(13, -6, 10, 0.8); _barrier(0, 14); _barrier(-9, 14, 8)
	_add(K.CONTAINER, Vector3(6, 0, 14.5), Vector3(3, 2.2, 3), 0, 0.8)
	_end()


func _heights() -> void:
	_begin("rise_plaza", 0, CitySegment.Surface.PAVING, true)
	_add(K.PLATFORM, Vector3.ZERO, Vector3(26, 2.5, 11))
	_add(K.RAMP, Vector3(0, 0, 10.5), Vector3(26, 2.5, 10)); _add(K.RAMP, Vector3(0, 0, -10.5), Vector3(26, 2.5, 10), 0, 1, 180)
	_tree(-9, 0, 2.5); _tree(9, 0, 2.5); _barrier(0, 3, 0, 1, 2.5); _barrier(0, -3, 0, 1, 2.5)
	_end()
	_begin("rise_terrace", 0, CitySegment.Surface.GRASS, true)
	_add(K.RAMP, Vector3(0, 0, 12.5), Vector3(26, 1.6, 6.5)); _add(K.PLATFORM, Vector3(0, 0, 4.375), Vector3(26, 1.6, 9.75))
	_add(K.RAMP, Vector3(0, 1.6, 2.75), Vector3(26, 1.6, 6.5)); _add(K.PLATFORM, Vector3(0, 0, -2), Vector3(26, 3.2, 3))
	_add(K.RAMP, Vector3(0, 0, -10), Vector3(26, 3.2, 13), 0, 1, 180)
	_barrier(-7, -2, 0, 1, 3.2); _barrier(7, -2, 0, 1, 3.2); _tree(-10, 7.6, 1.6)
	_end()
	_begin("rise_carpark", 0, CitySegment.Surface.PARKING, true)
	_add(K.PLATFORM, Vector3(0, 0, -9), Vector3(26, 4, 14)); _add(K.RAMP, Vector3(0, 0, 6), Vector3(12, 4, 16))
	for x in [-10.0, 10.0]:
		_add(K.CAR, Vector3(x, 4, -5.5), Vector3(2.2, 1.7, 4.8), 0, 0.8)
		_add(K.CAR, Vector3(x, 4, -12), Vector3(2.2, 1.7, 4.8), 0, 0.8, 180)
	_barrier(0, -14, 0, 1, 4); _car(-11, 8); _car(11, 9, 180)
	_end()
