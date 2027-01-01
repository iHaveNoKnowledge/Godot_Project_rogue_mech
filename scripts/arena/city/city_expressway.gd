class_name CityExpressway
extends Node3D

## Builds the raised road that a CityLayout describes: breakable spans, columns, ramps, and for a
## through road the scenery that carries it off to the skyline.

signal structure_fell

var layout: CityLayout
var spans: Array[DestructibleSpan] = []


## Columns pass their damage to the spans resting on them.
class Columns extends StaticBody3D:
	var carried: Array[DestructibleSpan] = []

	func take_damage(amount: float, type := "kinetic") -> void:
		for s in carried:
			if is_instance_valid(s):
				s.take_damage(amount / carried.size(), type)


func build(from: CityLayout, broken: bool) -> void:
	layout = from
	var e := layout.expressway
	var at_line := {}
	for i in e["spans"].size():
		var s: Array = e["spans"][i]
		var span := DestructibleSpan.new()
		span.name = "Span%d" % i
		span.transform = _deck_transform(s)
		# The end that stays up is the one joined to more of the remaining road.
		span.setup_span(s[1] - s[0], 1.0 if i < e["spans"].size() / 2 else -1.0)
		add_child(span)
		span.fell.connect(func(_s): structure_fell.emit())
		spans.append(span)
		for x in s:
			if not at_line.has(x):
				at_line[x] = []
			at_line[x].append(span)
	if broken:
		spans[layout.seed_value % spans.size()].start_fallen()
	for x in layout.column_lines():
		_add_columns(x, at_line.get(x, []))
	for s in e["scenery"]:
		_add_scenery(s)
	for r in e["ramps"]:
		_add_ramp(r)
	if e["type"] == CityLayout.Express.THROUGH:
		_close_edge(e["from"], 1.0)
		_close_edge(e["to"], -1.0)


# A body whose local Z runs along the road, at the middle of a deck's top.
func _deck_transform(s: Array) -> Transform3D:
	var yaw := PI / 2.0 if layout.expressway["axis"] == 0 else 0.0
	return Transform3D(Basis(Vector3.UP, yaw), layout.express_point((s[0] + s[1]) * 0.5, 0.0, CityLayout.DECK_TOP))


static func _mesh(size: Vector3, pos: Vector3, road: bool, mesh: Mesh = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh if mesh != null else CityMeshes.box()
	m.material_override = CityMeshes.material("city_concrete")
	m.scale = size
	m.position = pos
	m.set_meta("rest", pos)
	m.set_instance_shader_parameter("c_size", Vector4(size.x, size.y, size.z, 1.0 if road else 0.0))
	return m


static func _shape(body: CollisionObject3D, size: Vector3, pos: Vector3) -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = pos
	body.add_child(col)


## Slab and guard rails. Pass a body as the parent to make them solid.
static func add_deck(parent: Node3D, length: float, out: Array[MeshInstance3D]) -> void:
	var half := CityLayout.DECK_HALF
	var boxes := [[Vector3(half * 2.0, CityLayout.DECK_THICK, length), Vector3(0, -CityLayout.DECK_THICK * 0.5, 0)],
		[Vector3(0.4, 1.0, length), Vector3(-half + 0.2, 0.5, 0)], [Vector3(0.4, 1.0, length), Vector3(half - 0.2, 0.5, 0)]]
	for i in 3:
		var m := _mesh(boxes[i][0], boxes[i][1], i == 0)
		parent.add_child(m)
		out.append(m)
		if parent is CollisionObject3D:
			_shape(parent, boxes[i][0], boxes[i][1])


static func _static_body(body: StaticBody3D) -> StaticBody3D:
	body.collision_layer = 2
	body.collision_mask = 1
	body.add_to_group("crest_ignored")
	body.add_to_group("no_ground_settle")
	return body


func _add_columns(x: float, carried: Array) -> void:
	var body := _static_body(Columns.new()) as Columns
	body.name = "Columns"
	body.carried.assign(carried)
	body.transform = _deck_transform([x, x])
	add_child(body)
	# Skyline columns beyond the field need no collision.
	var solid := absf(x) < layout.footprint.n * 20.0 + 30.0
	for side in [-1.0, 1.0]:
		var size := Vector3(1.4, CityLayout.DECK_TOP - 0.02, 1.4)
		var pos := Vector3(CityLayout.COLUMN_OFFSET * side, -CityLayout.DECK_TOP * 0.5 - 0.01, 0)
		body.add_child(_mesh(size, pos, false))
		if solid:
			_shape(body, size, pos)
	var beam := Vector3(CityLayout.COLUMN_OFFSET * 2.0 + 1.4, 0.96, 1.4)
	body.add_child(_mesh(beam, Vector3(0, -0.5, 0), false))
	if solid:
		_shape(body, beam, Vector3(0, -0.5, 0))


func _add_scenery(s: Array) -> void:
	var middle: float = (s[0] + s[1]) * 0.5
	var near := absf(middle) < layout.footprint.n * 20.0
	var deck: Node3D = _static_body(StaticBody3D.new()) if near else Node3D.new()
	deck.name = "SceneryDeck"
	deck.transform = _deck_transform(s)
	add_child(deck)
	var unused: Array[MeshInstance3D] = []
	add_deck(deck, s[1] - s[0], unused)


func _add_ramp(r: Array) -> void:
	var foot: float = r[0]
	var top: float = r[1]
	var size := Vector3(CityLayout.DECK_HALF * 2.0, CityLayout.DECK_TOP, absf(top - foot))
	var body := _static_body(StaticBody3D.new())
	body.name = "ExpresswayRamp"
	var yaw := PI / 2.0 if layout.expressway["axis"] == 0 else 0.0
	# Turned so that local -Z points up the ramp.
	var climb := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var want := layout.express_point(top, 0.0) - layout.express_point(foot, 0.0)
	if climb.dot(want) < 0.0:
		yaw += PI
	body.transform = Transform3D(Basis(Vector3.UP, yaw), layout.express_point((foot + top) * 0.5, 0.0))
	add_child(body)
	add_wedge(body, size, true)
	var slope := atan2(size.y, size.z)
	for side in [-1.0, 1.0]:
		var rail := _mesh(Vector3(0.4, 1.0, size.z / cos(slope)), Vector3((CityLayout.DECK_HALF - 0.2) * side, size.y * 0.5 + 0.5, 0), false)
		rail.rotation.x = slope
		body.add_child(rail)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = rail.scale
		col.shape = box
		col.transform = Transform3D(Basis(Vector3.RIGHT, slope), rail.position)
		body.add_child(col)


## A solid wedge standing on the body's origin, climbing towards local -Z.
static func add_wedge(body: CollisionObject3D, size: Vector3, road: bool) -> void:
	body.add_child(_mesh(size, Vector3(0, size.y * 0.5, 0), road, CityMeshes.wedge()))
	var col := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = CityMeshes.wedge_points(size)
	col.shape = shape
	body.add_child(col)


# Wrecks across the road where a through deck leaves the battlefield, and a wall nobody can cross.
func _close_edge(x: float, inward: float) -> void:
	var body := _static_body(StaticBody3D.new())
	body.name = "DeckEnd"
	# Just outside the field, on deck that never falls.
	body.transform = _deck_transform([x - inward * 2.5, x - inward * 2.5])
	add_child(body)
	_shape(body, Vector3(CityLayout.DECK_HALF * 2.0 + 8.0, 30.0, 1.0), Vector3(0, 14.0, 0))
	for i in 3:
		var car := MeshInstance3D.new()
		car.mesh = CityMeshes.prop(CityPart.Kind.CAR)
		car.material_override = CityMeshes.material("city_prop")
		car.position = Vector3(-4.3 + 4.3 * i, 0, 0)
		car.rotation = Vector3(0, 1.1 + 0.5 * i, PI if i == 1 else 0.0)
		car.position.y = 1.75 if i == 1 else 0.0
		car.set_instance_shader_parameter("p_paint", Color(0.3, 0.28, 0.24, 0.8))
		body.add_child(car)


## Whether anyone can get onto the deck on foot: by a ramp, or up a fallen span.
func has_way_up() -> bool:
	return layout.expressway["type"] == CityLayout.Express.RAMPED or spans.any(func(s): return s.is_fallen)
