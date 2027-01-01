class_name CityBuilder
extends Node3D

## Turns a CityLayout into the downtown battlefield: floor, buildings, cover, street objects, the
## expressway, lights and skyline. Also answers where it is safe to stand, and describes the city
## to the navigation baker.

## Something big came down, so paths may have changed.
signal structure_fell

const K := CityPart.Kind
const BATCHED := [K.LAMP, K.SIGNAL, K.TREE, K.SIGN]
const MAX_LIGHTS := 8
const SCARS := {CityLayout.Mood.EVACUATED: 0.12, CityLayout.Mood.RUINED: 0.75, CityLayout.Mood.NIGHT: 0.18}
const RUIN_CHANCE := 0.16
# Share of the usual skyline height for each ring, near to far.
const NEAR_HEIGHT := {CityLayout.Zone.INDUSTRIAL: [0.4, 0.4, 0.6], CityLayout.Zone.PARK: [0.7, 1.0, 1.0],
	CityLayout.Zone.VILLAGE: [0.2, 0.3, 0.55], CityLayout.Zone.MEADOW: [0.2, 0.25, 0.5]}
const TOPPLE_TIME := 0.5
## How long a place stays taken after safe_spot() gives it out, in milliseconds.
const GIVEN_TIME := 1500

## The city of the battle in progress, for code that only has a position to place something at.
static var active: CityBuilder = null

var layout: CityLayout
var expressway: CityExpressway = null
var lights: Array[OmniLight3D] = []
## Street objects drawn in batches: {mesh: MultiMesh, index, xform, fallen, light}
var street_props: Array[Dictionary] = []
var _prop_area: Area3D
var _points: PackedVector3Array
var _solids: Array[Dictionary] = []
# Places given out by safe_spot() lately: {at, until}. A squad asks for all its places at once,
# before anyone stands on theirs.
var _given: Array[Dictionary] = []


## The CityLayout.Zone this battle is fought in, or -1 when the arena is not built from segments.
## Takes an ArenaGenerator.BiomeTheme: 1 is the city and 2 the suburbs.
static func zone_for(theme: int) -> int:
	var sub_zone: String = GlobalData.board.combat_tile_sub_zone
	match theme:
		1:
			match sub_zone:
				"urban_industrial":
					return CityLayout.Zone.INDUSTRIAL
				"urban_park":
					return CityLayout.Zone.PARK
			return CityLayout.Zone.DOWNTOWN
		2:
			return CityLayout.Zone.MEADOW if sub_zone == "suburb_meadow" else CityLayout.Zone.VILLAGE
	return -1


static func build(parent: Node3D, from: CityLayout) -> CityBuilder:
	var c := CityBuilder.new()
	c.name = "SkyscraperCity"
	c.layout = from
	active = c
	parent.add_child(c)
	c._build()
	return c


func _exit_tree() -> void:
	if active == self:
		active = null


func _build() -> void:
	CityMeshes.set_night(layout.mood == CityLayout.Mood.NIGHT)
	_points = layout.street_points()
	_build_floor()
	var batches := {}
	for part in layout.parts:
		if part["kind"] in BATCHED:
			if not batches.has(part["kind"]):
				batches[part["kind"]] = []
			batches[part["kind"]].append(part)
		else:
			_build_part(part)
	_build_street_props(batches)
	_build_filler()
	if layout.expressway["type"] != CityLayout.Express.NONE:
		expressway = CityExpressway.new()
		expressway.name = "Expressway"
		add_child(expressway)
		expressway.build(layout, layout.mood == CityLayout.Mood.RUINED)
		expressway.structure_fell.connect(func(): structure_fell.emit())
	_build_skyline()
	if layout.mood == CityLayout.Mood.NIGHT:
		_build_lights()
	elif layout.mood == CityLayout.Mood.RUINED:
		_build_smoke()


# --- Floor --------------------------------------------------------------------------------------

func _build_floor() -> void:
	var fp := layout.footprint
	var img := Image.create(fp.n, fp.n, false, Image.FORMAT_RGB8)
	for pl in layout.placements:
		var c: Vector2i = pl["cell"]
		img.set_pixel(c.x, c.y, Color8(pl["mask"], CitySegmentLibrary.all()[pl["id"]]["surface"], 0))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/city_road.gdshader")
	mat.set_shader_parameter("cells", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("origin", fp.origin)
	mat.set_shader_parameter("count", float(fp.n))
	var side := fp.n * CityLayout.CELL
	var mid := fp.origin + Vector2(side, side) * 0.5
	var mesh := MeshInstance3D.new()
	mesh.name = "CityFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(side, side)
	mesh.mesh = plane
	mesh.material_override = mat
	mesh.position = Vector3(mid.x, 0, mid.y)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)

	var body := _ground_body("GroundCollision")
	CityExpressway._shape(body, Vector3(side, 1.0, side), Vector3(mid.x, -0.5, mid.y))
	body.add_to_group("ground_collision")
	add_child(body)


static func _ground_body(body_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = 2
	body.collision_mask = 1
	body.add_to_group("no_ground_settle")
	return body


# --- Parts --------------------------------------------------------------------------------------

func _build_part(part: Dictionary) -> void:
	var size: Vector3 = part["size"]
	var body: StaticBody3D
	match part["kind"]:
		K.BUILDING:
			var b := CityBuilding.new()
			b.setup_city(size, part["seed"], SCARS[layout.mood] * (part["seed"] % 100) / 60.0, part["style"])
			b.add_to_group("no_ground_settle")
			b.collapsed.connect(_on_building_collapsed)
			if layout.mood == CityLayout.Mood.RUINED and (part["seed"] / 7 % 1000) / 1000.0 < RUIN_CHANCE:
				b.start_collapsed()
			body = b
		K.CAR:
			var car := CityCar.new()
			car.setup_car(size, part["seed"])
			car.blew_up.connect(topple_near.bind(8.0))
			if layout.mood == CityLayout.Mood.RUINED and part["seed"] % 2 == 0:
				car.start_wrecked()
			body = car
		K.BARRIER:
			var cover := CityCover.new()
			var planter: bool = size.x == size.z
			cover.setup_cover(size, 0.0 if planter else 1.0, 400.0, "barrier")
			cover.removed.connect(func(): _forget(cover))
			body = cover
		K.CONTAINER:
			var box := CityCover.new()
			box.setup_cover(size, 2.0 + part["seed"] % 4, 600.0, "container")
			box.removed.connect(func(): _forget(box))
			body = box
		K.PLATFORM:
			body = _ground_body("Platform")
			body.add_child(CityExpressway._mesh(size, Vector3(0, size.y * 0.5, 0), false))
			CityExpressway._shape(body, size, Vector3(0, size.y * 0.5, 0))
			body.add_to_group("crest_ignored")
		K.RAMP:
			body = _ground_body("Ramp")
			CityExpressway.add_wedge(body, size, false)
			body.add_to_group("crest_ignored")
		K.CANOPY:
			body = _canopy(size)
	if body is CityCover or body is CityCar:
		body.add_to_group("solid_obstacle")
		body.add_to_group("no_ground_settle")
	body.transform = part["xform"]
	add_child(body)
	_solids.append({"body": body, "part": part})


# A roof on four legs, tall enough for a mech to walk under.
func _canopy(size: Vector3) -> StaticBody3D:
	var body := _ground_body("Canopy")
	body.add_to_group("crest_ignored")
	var slab := Vector3(size.x, 0.8, size.z)
	body.add_child(CityExpressway._mesh(slab, Vector3(0, size.y - 0.4, 0), false))
	CityExpressway._shape(body, slab, Vector3(0, size.y - 0.4, 0))
	for x in [-0.5, 0.5]:
		for z in [-0.5, 0.5]:
			var pos := Vector3(x * (size.x - 1.2), (size.y - 0.8) * 0.5, z * (size.z - 1.2))
			var leg := Vector3(0.7, size.y - 0.8, 0.7)
			body.add_child(CityExpressway._mesh(leg, pos, false))
			CityExpressway._shape(body, leg, pos)
	return body


func _forget(body: Node) -> void:
	_solids = _solids.filter(func(s): return s["body"] != body)
	structure_fell.emit()


func _on_building_collapsed(b: DestructibleBuilding) -> void:
	topple_near(b.global_position, maxf(b.building_size.x, b.building_size.z) * 0.5 + 5.0)
	structure_fell.emit()


func _build_filler() -> void:
	if layout.filler.is_empty():
		return
	var body := _ground_body("CityBlocks")
	body.add_to_group("crest_ignored")
	for f in layout.filler:
		body.add_child(_plain_building(f["pos"], f["size"], f["seed"], 2.0 if layout.zone == CityLayout.Zone.INDUSTRIAL else 0.0))
		CityExpressway._shape(body, f["size"], f["pos"] + Vector3(0, f["size"].y * 0.5, 0))
	add_child(body)


func _plain_building(pos: Vector3, size: Vector3, part_seed: int, look: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = CityMeshes.box()
	m.material_override = CityMeshes.material("city_building")
	m.scale = size
	m.position = pos + Vector3(0, size.y * 0.5, 0)
	m.set_instance_shader_parameter("b_size", Vector4(size.x, size.y, size.z, float(part_seed % 10007) / 10007.0))
	m.set_instance_shader_parameter("b_look", Vector4(SCARS[layout.mood] * 0.6, 0, 0, look))
	return m


# The city going on past the battlefield. Scenery only. It leaves a gap for a through expressway and
# ends each side of that road behind a tower.
func _build_skyline() -> void:
	var root := Node3D.new()
	root.name = "Skyline"
	add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([layout.seed_value, "skyline"])
	var fp := layout.footprint
	var side := fp.n * CityLayout.CELL
	var lo := fp.origin
	var through: bool = layout.expressway["type"] == CityLayout.Express.THROUGH
	var spots: Array = []
	# Three rings of blocks, each further out, larger and taller.
	for ring in 3:
		var gap: float = [26.0, 92.0, 175.0][ring]
		var step: float = [30.0, 52.0, 80.0][ring]
		var reach := side * 0.5 + gap
		var count := int(reach * 2.0 / step)
		for s in 4:
			for i in count:
				var along := -reach + (i + 0.5) * reach * 2.0 / count
				var p := Vector2(along, -reach)
				p = p.rotated(s * PI / 2.0) + lo + Vector2(side, side) * 0.5
				spots.append([p, ring])
	for spot in spots:
		var ring: int = spot[1]
		var p: Vector2 = spot[0] + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4))
		var w: float = [22.0, 36.0, 52.0][ring]
		var size := Vector3(snappedf(rng.randf_range(w * 0.75, w), 1.0),
			snappedf(rng.randf_range([14.0, 30.0, 55.0][ring], [36.0, 76.0, 125.0][ring]), 4.0), snappedf(rng.randf_range(w * 0.75, w), 1.0))
		# Away from downtown the nearest blocks are low, and the towers stand in the distance.
		if layout.zone != CityLayout.Zone.DOWNTOWN:
			size.y = maxf(4.0, size.y * NEAR_HEIGHT[layout.zone][ring])
		if through:
			var across: float = absf((p.y if layout.expressway["axis"] == 0 else p.x) - layout.expressway["center"])
			if across < w * 0.5 + 12.0:
				continue
		var m := _plain_building(Vector3(p.x, -0.1, p.y), size, rng.randi(), _skyline_look(ring))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)
		if ring == 0 and layout.zone >= CityLayout.Zone.VILLAGE:
			var roof := _plain_building(Vector3(p.x, size.y - 0.1, p.y), Vector3(size.x + 1.0, 3.0, size.z + 1.0), rng.randi(), 5.0)
			roof.mesh = CityMeshes.gable()
			roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(roof)
	if through:
		for s in [layout.expressway["scenery"][0][0], layout.expressway["scenery"][-1][1]]:
			var end := _plain_building(layout.express_point(s, 0.0), Vector3(46, 84, 46), rng.randi(), 1.0)
			end.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(end)


func _skyline_look(ring: int) -> float:
	if ring > 0:
		return 1.0
	match layout.zone:
		CityLayout.Zone.INDUSTRIAL:
			return 2.0
		CityLayout.Zone.VILLAGE, CityLayout.Zone.MEADOW:
			return 3.0
	return 0.0


# --- Street objects -----------------------------------------------------------------------------

func _build_street_props(batches: Dictionary) -> void:
	_prop_area = Area3D.new()
	_prop_area.name = "StreetProps"
	_prop_area.collision_layer = 0
	_prop_area.collision_mask = 1 | 8  # player side and enemy mechs
	_prop_area.monitorable = false
	add_child(_prop_area)
	var shape := CylinderShape3D.new()
	shape.radius = 0.5
	shape.height = 3.0
	for kind in batches:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = CityMeshes.prop(kind)
		mm.instance_count = batches[kind].size()
		var node := MultiMeshInstance3D.new()
		node.name = "Props%s" % String(K.keys()[kind]).to_pascal_case()
		node.multimesh = mm
		node.material_override = CityMeshes.material("city_prop")
		if kind != K.TREE:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		for i in batches[kind].size():
			var xform: Transform3D = batches[kind][i]["xform"]
			mm.set_instance_transform(i, xform)
			street_props.append({"mesh": mm, "index": i, "xform": xform, "fallen": false, "kind": kind})
			var col := CollisionShape3D.new()
			col.shape = shape
			col.position = xform.origin + Vector3(0, 1.5, 0)
			_prop_area.add_child(col)
	_prop_area.body_shape_entered.connect(_on_prop_touched)


func _on_prop_touched(_rid: RID, body: Node3D, _body_shape: int, local_shape: int) -> void:
	if body is CharacterBody3D and local_shape < street_props.size():
		topple(local_shape, body.global_position)


## Knocks over every street object within reach of a blast or a falling building.
func topple_near(from: Vector3, radius: float) -> void:
	for i in street_props.size():
		if street_props[i]["xform"].origin.distance_to(from) < radius:
			topple(i, from)


func topple(i: int, pushed_from: Vector3) -> void:
	var p := street_props[i]
	if p["fallen"] or not is_inside_tree():
		return
	p["fallen"] = true
	var xform: Transform3D = p["xform"]
	var away := xform.origin - pushed_from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
	var axis := Vector3.UP.cross(away).normalized()
	create_tween().tween_method(func(t: float):
		p["mesh"].set_instance_transform(p["index"], Transform3D(Basis(axis, t) * xform.basis, xform.origin)),
		0.0, deg_to_rad(86.0), TOPPLE_TIME).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if p.has("light") and is_instance_valid(p["light"]):
		p["light"].visible = false


# A few real lights, as far from each other as they can be. Other lamps only glow.
func _build_lights() -> void:
	var lamps := street_props.filter(func(p): return p["kind"] == K.LAMP)
	var chosen: Array = []
	while chosen.size() < MAX_LIGHTS and chosen.size() < lamps.size():
		var best = null
		var best_gap := -1.0
		for l in lamps:
			var gap := INF
			for c in chosen:
				gap = minf(gap, c["xform"].origin.distance_to(l["xform"].origin))
			if gap > best_gap and not chosen.has(l):
				best_gap = gap
				best = l
		chosen.append(best)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.76, 0.46)
		light.light_energy = 7.0
		light.omni_range = 34.0
		light.omni_attenuation = 0.9
		light.shadow_enabled = false
		light.position = best["xform"] * Vector3(0, 6.8, -2.3)
		add_child(light)
		lights.append(light)
		best["light"] = light


func _build_smoke() -> void:
	var made := 0
	for s in _solids:
		if made >= 3:
			return
		if s["body"] is CityBuilding and s["body"].is_destroyed:
			SmokeFX.spawn_column(self, s["body"].global_position + Vector3(0, 2, 0), 18, 2.0, 4.5, 8.0, Color(0.14, 0.13, 0.13, 0.6))
			made += 1


# --- Where to stand -----------------------------------------------------------------------------

func street_points() -> PackedVector3Array:
	return _points


## Open street points near the edge of the battlefield, for player and enemy arrivals.
func edge_points() -> PackedVector3Array:
	var fp := layout.footprint
	var ranked := Array(_points).filter(func(p): return fp.distance_to_outline(Vector2(p.x, p.z)) >= 13.0)
	if ranked.size() < 12:
		ranked = Array(_points)
	var mid := Vector3(fp.centroid.x, 0, fp.centroid.y)
	ranked.sort_custom(func(a, b): return a.distance_squared_to(mid) > b.distance_squared_to(mid))
	return PackedVector3Array(ranked.slice(0, maxi(12, ranked.size() / 2)))


## Where the player may start: arrival points with at least 12 m of open view one way.
func player_points() -> PackedVector3Array:
	var all := edge_points()
	var open := PackedVector3Array(Array(all).filter(func(p): return _best_view(p).y >= 12.0))
	return all if open.is_empty() else open


## The heading, in radians, with the longest open view from a place on the street. 0 faces -Z.
func street_yaw(from: Vector3) -> float:
	return _best_view(from).x


# x is the heading, y how many metres are open that way.
func _best_view(from: Vector3) -> Vector2:
	var best := 0.0
	var longest := -1.0
	for i in 4:
		var yaw := i * PI / 2.0
		var dir := Vector3.FORWARD.rotated(Vector3.UP, yaw)
		var run := 0.0
		while run < 120.0:
			var p := from + dir * (run + 4.0)
			if not layout.footprint.is_inside(Vector2(p.x, p.z)) or not layout.is_clear(p, 0.5):
				break
			run += 4.0
		if run > longest:
			longest = run
			best = yaw
	return Vector2(best, longest)


## The place itself if a mech fits there, or the nearest open street point nobody was just sent to.
func safe_spot(pos: Vector3) -> Vector3:
	var flat := Vector3(pos.x, 0, pos.z)
	var now := Time.get_ticks_msec()
	_given = _given.filter(func(g): return g["until"] > now)
	if layout.footprint.is_inside(Vector2(pos.x, pos.z)) and layout.is_clear(flat, 1.8) and not _deck_above(flat) and not _was_given(flat):
		_given.append({"at": flat, "until": now + GIVEN_TIME})
		return pos
	var best := pos
	var best_gap := INF
	for p in _points:
		var gap := p.distance_squared_to(flat)
		# Taken places come last, so there is still an answer when every place was just given out.
		if _was_given(p):
			gap += 1.0e6
		if gap < best_gap:
			best_gap = gap
			best = p
	_given.append({"at": Vector3(best.x, 0, best.z), "until": now + GIVEN_TIME})
	return Vector3(best.x, pos.y, best.z)


func _was_given(p: Vector3) -> bool:
	return _given.any(func(g): return g["at"].distance_squared_to(p) < 9.0)


## An open street point near `from` that something solid hides from `threat`.
func sheltered_spot(from: Vector3, threat: Vector3) -> Vector3:
	var near := Array(_points)
	near.sort_custom(func(a, b): return a.distance_squared_to(from) < b.distance_squared_to(from))
	var space := get_world_3d().direct_space_state
	for p in near.slice(0, 24):
		var ray := PhysicsRayQueryParameters3D.create(threat + Vector3(0, 4, 0), p + Vector3(0, 3, 0), 2)
		if not space.intersect_ray(ray).is_empty():
			return p
	return from if near.is_empty() else near[0]


func _deck_above(p: Vector3) -> bool:
	if expressway == null:
		return false
	var e := layout.expressway
	return absf((p.z if e["axis"] == 0 else p.x) - e["center"]) < CityLayout.COLUMN_OFFSET + 2.0


# --- Navigation ---------------------------------------------------------------------------------

## Everything a walker can stand on, plus the outline of everything that blocks it.
func nav_source() -> NavigationMeshSourceGeometryData3D:
	var src := NavigationMeshSourceGeometryData3D.new()
	for c: Vector2i in layout.footprint.cells:
		_quad(src, Transform3D(Basis.IDENTITY, layout.cell_center(c)), CityLayout.CELL, 0.0, 0.0, CityLayout.CELL)
	for s in _solids:
		if not is_instance_valid(s["body"]):
			continue
		var part: Dictionary = s["part"]
		var size: Vector3 = part["size"]
		var xform: Transform3D = part["xform"]
		match part["kind"]:
			K.PLATFORM:
				_quad(src, xform, size.x, size.y, size.y, size.z)
			K.RAMP:
				_quad(src, xform, size.x, 0.0, size.y, size.z)
			K.CANOPY:
				for x in [-0.5, 0.5]:
					for z in [-0.5, 0.5]:
						_block(src, xform * Transform3D(Basis.IDENTITY, Vector3(x * (size.x - 1.2), 0, z * (size.z - 1.2))), Vector3(0.7, size.y, 0.7))
			_:
				_block(src, xform, size)
	if expressway != null:
		_expressway_source(src)
	return src


func _expressway_source(src: NavigationMeshSourceGeometryData3D) -> void:
	var e := layout.expressway
	for x in layout.column_lines():
		for side in [-1.0, 1.0]:
			_block(src, Transform3D(Basis.IDENTITY, layout.express_point(x, CityLayout.COLUMN_OFFSET * side)), Vector3(1.4, CityLayout.DECK_TOP - 1.0, 1.4))
	var inner := CityLayout.DECK_HALF * 2.0 - 0.8
	for body in expressway.get_children():
		if body.name.begins_with("ExpresswayRamp"):
			var length: float = absf(e["ramps"][0][1] - e["ramps"][0][0])
			_quad(src, body.transform, inner, 0.0, CityLayout.DECK_TOP, length)
			_block(src, body.transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, -length * 0.25)), Vector3(CityLayout.DECK_HALF * 2.0, 4.0, length * 0.5))
	# An unbroken through deck has no way up, so walkers are never told about it.
	var open := expressway.has_way_up()
	for span in expressway.spans:
		if span.is_fallen or open:
			_quad(src, span.transform, inner, 0.0, 0.0, span.length)
		if span.is_fallen:
			# The low part of the slope blocks the street. Its top stays walkable.
			for i in 8:
				var z := (i + 0.5) / 8.0 * span.length
				var h := span.fallen_height(z + span.length / 16.0) - CityLayout.DECK_THICK - 0.5
				if h > 0.3 and h < 7.0:
					var at := layout.express_point(_along(span) + (span.length * 0.5 - z) * span.hinge, 0.0)
					_block(src, Transform3D(Basis(Vector3.UP, PI / 2.0 if e["axis"] == 0 else 0.0), at), Vector3(inner, h, span.length / 8.0))


func _along(span: DestructibleSpan) -> float:
	var s: Array = layout.expressway["spans"][expressway.spans.find(span)]
	return (s[0] + s[1]) * 0.5


# A surface from height h0 at local +Z to h1 at local -Z.
static func _quad(src: NavigationMeshSourceGeometryData3D, xform: Transform3D, w: float, h0: float, h1: float, d: float) -> void:
	var a := Vector3(-w * 0.5, h0, d * 0.5)
	var b := Vector3(w * 0.5, h0, d * 0.5)
	var c := Vector3(w * 0.5, h1, -d * 0.5)
	var e := Vector3(-w * 0.5, h1, -d * 0.5)
	src.add_faces(PackedVector3Array([a, e, c, a, c, b]), xform)


static func _block(src: NavigationMeshSourceGeometryData3D, xform: Transform3D, size: Vector3) -> void:
	var h := size * 0.5
	var pts := PackedVector3Array()
	for p in [Vector3(-h.x, 0, -h.z), Vector3(h.x, 0, -h.z), Vector3(h.x, 0, h.z), Vector3(-h.x, 0, h.z)]:
		pts.append(xform * p)
	src.add_projected_obstruction(pts, xform.origin.y - 0.1, size.y, false)
