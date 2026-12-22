extends Node
## FRAME MODELS VERIFY — the Heavy frame models (assets/models/frames) carry the sockets the leg frames and body
## use, and the body is built to seat the pilot.
##  1. The body model carries every body socket; the leg unit carries every leg-unit socket.
##  2. Socket positions read from the models equal the Heavy tables (the shared joint layout, ADR 0008: the Heavy
##     spans are the shared ones).
##  3. sockets_for_frames("Heavy Frame", heavy legs) reads from the models.
##  4. Seat: the body is at least 2.4 m wide (across its shoulder sockets) and the cockpit tub's eight corners
##     lie in the cockpit cavity, not in the body's members (ray parity on the body shell, tub_shell).
##  5. A model missing a required socket falls back (sockets_from_model returns nothing).

const BODY_PATH := "res://assets/models/frames/heavy_body_frame.glb"
const LEG_PATH := "res://assets/models/frames/heavy_leg_unit.glb"

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("FRAME_MODELS OK: " + name)
	else:
		_fails += 1
		printerr("FRAME_MODELS FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var body := FrameVariantData.sockets_from_model(BODY_PATH, MechSocketLayout.BODY_REQUIRED)
	var legs := FrameVariantData.sockets_from_model(LEG_PATH, MechSocketLayout.LEG_UNIT_REQUIRED)
	_check(not body.is_empty(), "body model carries every body socket")
	_check(not legs.is_empty(), "leg unit model carries every leg-unit socket")

	var worst := 0.0
	for k in FrameVariantData.BODY_SOCKETS_HEAVY:
		worst = maxf(worst, (body[k] as Vector3).distance_to(FrameVariantData.BODY_SOCKETS_HEAVY[k] as Vector3))
	for k in FrameVariantData.LEG_UNIT_SOCKETS_HEAVY:
		worst = maxf(worst, (legs[k] as Vector3).distance_to(FrameVariantData.LEG_UNIT_SOCKETS_HEAVY[k] as Vector3))
	_check(worst < 0.002, "model sockets equal the Heavy tables (worst %.4f)" % worst)

	var sf := FrameVariantData.sockets_for_frames("Heavy Frame", ["Heavy Frame", "Heavy Frame"], "Standard Frame", "Standard Frame")
	_check((sf["body"] as Dictionary)[MechSocketLayout.SHOULDER_L] == body[MechSocketLayout.SHOULDER_L]
		and (sf["legs"] as Dictionary)[MechSocketLayout.HIP_L] == legs[MechSocketLayout.HIP_L],
		"sockets_for_frames reads the Heavy body and leg unit from the models")

	var packed := load(BODY_PATH) as PackedScene
	var root := packed.instantiate() as Node3D
	var mesh_node: MeshInstance3D = null
	for c in root.find_children("*", "MeshInstance3D", true, false):
		if String(c.name) == "tub_shell":
			mesh_node = c as MeshInstance3D
	_check(mesh_node != null, "body mesh is present")
	if mesh_node == null:
		root.free()
		return _finish()
	var xf := _xform_to(root, mesh_node)
	var box := xf * mesh_node.mesh.get_aabb()
	# The body mesh is authored in container units; the FrameMesh container scales it by WORLD_SCALE.
	var across := box.size.x * MechaScaleSystem.WORLD_SCALE
	_check(across >= 0.86, "body is wide enough for the seated pilot (ADR 0009) (%.2f mecha units across)" % across)

	var faces: PackedVector3Array = mesh_node.mesh.get_faces()
	# The tub box, in the same container units as the body mesh (uniform scaling keeps containment).
	var k := 1.0 / MechaScaleSystem.WORLD_SCALE
	var tub := [Vector3(-0.36, -0.62, 0.40) * k, Vector3(0.36, 0.80, 1.33) * k]
	var inside := []
	for x in [tub[0].x, tub[1].x]:
		for y in [tub[0].y, tub[1].y]:
			for z in [tub[0].z, tub[1].z]:
				var p := Vector3(x, y, z)
				if _inside_solid(xf, faces, p):
					inside.append(p)
	_check(inside.is_empty(), "the cockpit tub's eight corners lie in the cavity, not the armour (%d inside)" % inside.size())
	root.free()

	var fake := FrameVariantData.sockets_from_model(BODY_PATH, ["Socket_Nope"] as Array[String])
	_check(fake.is_empty(), "a model missing a required socket falls back (returns nothing)")
	_finish()


## Transform from `node` to `root` (the instance root), following parents.
func _xform_to(root: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Parity ray test (+Y): an odd number of crossings means the point is inside solid armour.
func _inside_solid(xf: Transform3D, faces: PackedVector3Array, p: Vector3) -> bool:
	var hits := 0
	var d := Vector3.UP
	var i := 0
	while i + 2 < faces.size():
		var v0 := xf * faces[i]
		var v1 := xf * faces[i + 1]
		var v2 := xf * faces[i + 2]
		if _ray_tri(p, d, v0, v1, v2):
			hits += 1
		i += 3
	return hits % 2 == 1


func _ray_tri(o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var e1 := b - a
	var e2 := c - a
	var h := d.cross(e2)
	var det := e1.dot(h)
	if absf(det) < 1e-9:
		return false
	var f := 1.0 / det
	var s := o - a
	var u := f * s.dot(h)
	if u < 0.0 or u > 1.0:
		return false
	var q := s.cross(e1)
	var v := f * d.dot(q)
	if v < 0.0 or u + v > 1.0:
		return false
	var t := f * e2.dot(q)
	return t > 1e-6


func _finish() -> void:
	print("FRAME_MODELS SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
