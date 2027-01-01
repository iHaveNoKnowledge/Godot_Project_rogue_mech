class_name CityMeshes
extends RefCounted

## The few meshes and materials every city shares. Sharing them lets the renderer draw all
## buildings, or all cars, as one batch.

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}


static func material(shader: String) -> ShaderMaterial:
	if not _mats.has(shader):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % shader)
		_mats[shader] = m
	return _mats[shader]


static func set_night(on: bool) -> void:
	for s in ["city_building", "city_prop"]:
		material(s).set_shader_parameter("night", 1.0 if on else 0.0)


static func box() -> Mesh:
	if not _meshes.has("box"):
		_meshes["box"] = BoxMesh.new()
	return _meshes["box"]


## Unit wedge centred like the unit box. It climbs towards -Z.
static func wedge() -> Mesh:
	if not _meshes.has("wedge"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var a := Vector3(-0.5, -0.5, 0.5)
		var b := Vector3(0.5, -0.5, 0.5)
		var c := Vector3(0.5, -0.5, -0.5)
		var d := Vector3(-0.5, -0.5, -0.5)
		var e := Vector3(-0.5, 0.5, -0.5)
		var f := Vector3(0.5, 0.5, -0.5)
		_face(st, [a, e, f, b], Vector3(0, 1, 0))
		_face(st, [d, c, f, e], Vector3(0, 0, -1))
		_face(st, [a, d, e], Vector3(-1, 0, 0))
		_face(st, [b, f, c], Vector3(1, 0, 0))
		_meshes["wedge"] = st.commit()
	return _meshes["wedge"]


## Unit gable roof, standing on y = -0.5 with its ridge along X.
static func gable() -> Mesh:
	if not _meshes.has("gable"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var a := Vector3(-0.5, -0.5, 0.5)
		var b := Vector3(0.5, -0.5, 0.5)
		var c := Vector3(0.5, -0.5, -0.5)
		var d := Vector3(-0.5, -0.5, -0.5)
		var e := Vector3(-0.5, 0.5, 0)
		var f := Vector3(0.5, 0.5, 0)
		_face(st, [a, e, f, b], Vector3(0, 0.8, 0.6))
		_face(st, [d, c, f, e], Vector3(0, 0.8, -0.6))
		_face(st, [a, d, e], Vector3.LEFT)
		_face(st, [b, f, c], Vector3.RIGHT)
		_meshes["gable"] = st.commit()
	return _meshes["gable"]


## Unit drum with a flat-shaded side and a low cone on top, for silos.
static func drum() -> Mesh:
	if not _meshes.has("drum"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 12:
			var p := Vector3(0.5, 0, 0).rotated(Vector3.UP, i * TAU / 12.0)
			var q := Vector3(0.5, 0, 0).rotated(Vector3.UP, (i + 1) * TAU / 12.0)
			var low := Vector3(0, -0.5, 0)
			var top := Vector3(0, 0.38, 0)
			_face(st, [p + low, q + low, q + top, p + top], (p + q).normalized())
			_face(st, [p + top, q + top, Vector3(0, 0.5, 0)], Vector3(p.x + q.x, 1.6, p.z + q.z).normalized())
		_meshes["drum"] = st.commit()
	return _meshes["drum"]


static func wedge_points(size: Vector3) -> PackedVector3Array:
	var h := size * 0.5
	return PackedVector3Array([Vector3(-h.x, 0, h.z), Vector3(h.x, 0, h.z), Vector3(-h.x, 0, -h.z),
		Vector3(h.x, 0, -h.z), Vector3(-h.x, size.y, -h.z), Vector3(h.x, size.y, -h.z)])


# A flat polygon facing along `normal`. Corners may be given in either order.
static func _face(st: SurfaceTool, pts: Array, normal: Vector3, color := Color.WHITE) -> void:
	# Godot's front faces are clockwise, so their cross product points away from the viewer.
	if (pts[1] - pts[0]).cross(pts[2] - pts[0]).dot(normal) > 0.0:
		pts.reverse()
	for i in range(1, pts.size() - 1):
		for p in [pts[0], pts[i], pts[i + 1]]:
			st.set_normal(normal)
			st.set_color(color)
			st.add_vertex(p)


static func _add_box(st: SurfaceTool, c: Vector3, s: Vector3, color: Color, taper := 1.0) -> void:
	var h := s * 0.5
	var t := Vector3(h.x * taper, h.y, h.z * taper)
	var p := [c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, h.z), c + Vector3(-h.x, -h.y, h.z),
		c + Vector3(-t.x, t.y, -t.z), c + Vector3(t.x, t.y, -t.z), c + Vector3(t.x, t.y, t.z), c + Vector3(-t.x, t.y, t.z)]
	_face(st, [p[4], p[5], p[6], p[7]], Vector3.UP, color)
	_face(st, [p[0], p[1], p[5], p[4]], Vector3.FORWARD, color)
	_face(st, [p[2], p[3], p[7], p[6]], Vector3.BACK, color)
	_face(st, [p[1], p[2], p[6], p[5]], Vector3.RIGHT, color)
	_face(st, [p[3], p[0], p[4], p[7]], Vector3.LEFT, color)


## Street objects. Each stands on its origin. A blue of 1 marks paint that each instance picks.
static func prop(kind: int) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal := Color(0.24, 0.25, 0.25)
	var dark := Color(0.07, 0.07, 0.075)
	var paint := Color(0.5, 0.5, 1.0)
	match kind:
		CityPart.Kind.CAR:
			_add_box(st, Vector3(0, 0.72, 0), Vector3(2.1, 0.72, 4.7), paint, 0.96)
			_add_box(st, Vector3(0, 1.38, 0.2), Vector3(1.9, 0.62, 2.5), Color(0.10, 0.12, 0.14), 0.8)
			_add_box(st, Vector3(0, 1.72, 0.2), Vector3(1.5, 0.08, 1.9), paint)
			for x in [-0.9, 0.9]:
				for z in [-1.5, 1.5]:
					_add_box(st, Vector3(x, 0.36, z), Vector3(0.4, 0.72, 0.78), dark)
			_add_box(st, Vector3(0, 0.78, -2.33), Vector3(1.8, 0.2, 0.08), Color(0.75, 0.72, 0.6))
			_add_box(st, Vector3(0, 0.78, 2.33), Vector3(1.8, 0.2, 0.08), Color(0.5, 0.1, 0.07))
		CityPart.Kind.LAMP:
			_add_box(st, Vector3(0, 3.7, 0), Vector3(0.28, 7.4, 0.28), metal, 0.6)
			_add_box(st, Vector3(0, 7.35, -1.2), Vector3(0.16, 0.16, 2.6), metal)
			_add_box(st, Vector3(0, 7.2, -2.3), Vector3(0.5, 0.16, 1.0), Color(1.0, 0.78, 0.45, 0.0))
		CityPart.Kind.SIGNAL:
			_add_box(st, Vector3(0, 3.4, 0), Vector3(0.26, 6.8, 0.26), metal, 0.7)
			_add_box(st, Vector3(0, 6.6, -2.2), Vector3(0.16, 0.16, 4.6), metal)
			for z in [-2.2, -4.2]:
				_add_box(st, Vector3(0, 6.2, z), Vector3(0.5, 1.5, 0.5), dark)
				_add_box(st, Vector3(0, 6.65, z), Vector3(0.56, 0.3, 0.3), Color(0.9, 0.15, 0.08, 0.0))
				_add_box(st, Vector3(0, 5.75, z), Vector3(0.56, 0.3, 0.3), Color(0.10, 0.30, 0.18))
		CityPart.Kind.TREE:
			_add_box(st, Vector3(0, 1.4, 0), Vector3(0.4, 2.8, 0.4), Color(0.25, 0.18, 0.11), 0.7)
			_add_box(st, Vector3(0, 3.6, 0), Vector3(3.4, 2.2, 3.4), Color(0.19, 0.25, 0.10), 0.85)
			_add_box(st, Vector3(0.2, 5.4, -0.1), Vector3(2.5, 1.9, 2.5), Color(0.25, 0.30, 0.13), 0.6)
		CityPart.Kind.SIGN:
			_add_box(st, Vector3(0, 1.5, 0), Vector3(0.2, 3.0, 0.2), metal)
			_add_box(st, Vector3(0, 4.0, 0), Vector3(2.4, 2.0, 0.24), Color(0.55, 0.32, 0.12, 0.6))
			_add_box(st, Vector3(0, 4.35, 0), Vector3(1.9, 0.35, 0.3), Color(0.85, 0.80, 0.65, 0.4))
			_add_box(st, Vector3(0, 3.7, 0), Vector3(1.3, 0.25, 0.3), Color(0.85, 0.80, 0.65, 0.4))
	_meshes[kind] = st.commit()
	return _meshes[kind]
