extends Node
## PILOT SEAT VERIFY (ADR 0009) — the pilot who walks out of the mech is the one who sits in it.
##  a. The seated model (scenes/pilot/pilot_seated.glb) is the on-foot model: the same triangles, at the size it walks at.
##  b. On every frame the seated pilot is drawn at true size, facing ahead, every vertex inside the cabin's inner faces.
##  c. With the hatch open and the seat out, the pilot sits wholly behind the cabin and in front of the hatch door.
##  d. Boarding shows the pilot in the seat and dismounting empties it.

const KIT := "res://scenes/pilot/pilot_pistol_kit.glb"
const SEATED := "res://scenes/pilot/pilot_seated.glb"
## The cabin's inner faces, metres from the Body pivot (tools/frames/torso.py CABIN).
const CABIN := AABB(Vector3(-0.395, -0.655, 0.145), Vector3(0.79, 1.485, 1.23))
const DOOR_THICK := 0.10

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		print("PILOT_SEAT OK: " + msg)
	else:
		_fails += 1
		printerr("PILOT_SEAT FAIL: " + msg)


func _entry(id: String) -> Dictionary:
	var e: Dictionary = GlobalData.get_frame_catalog_entry(id).duplicate()
	e["equipped"] = true
	return e


## Bounds of the meshes under `node`, vertex by vertex, in `space`'s coordinates (unscaled metres).
func _bounds(node: Node, space: Node3D) -> AABB:
	var inv := space.global_transform.affine_inverse()
	var box := AABB()
	var any := false
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for v in mi.mesh.get_faces():
			var p: Vector3 = inv * (mi.global_transform * v)
			box = AABB(p, Vector3.ZERO) if not any else box.expand(p)
			any = true
	return box


func _tris(path: String, skinned: bool) -> int:
	var root := (load(path) as PackedScene).instantiate()
	var n := 0
	for m in root.find_children("*", "MeshInstance3D", true, false):
		if not skinned or (m as MeshInstance3D).skin != null:
			n += (m as MeshInstance3D).mesh.get_faces().size() / 3
	root.free()
	return n


func _ready() -> void:
	await get_tree().process_frame
	var kit := _tris(KIT, true)
	var seated := _tris(SEATED, false)
	_check(kit > 1000 and absi(kit - seated) <= 2, "a. the seated pilot is the on-foot model (%d and %d triangles)" % [seated, kit])
	for f in ["01", "02", "03", "04", "vagrant"]:
		await _test_frame(f)
	await _test_boarding()
	print("PILOT_SEAT SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _test_frame(f: String) -> void:
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	mecha.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	var pmm: Node = mecha.get_node("PartMeshManager")
	pmm.refresh_from_loadout({"body": {"frame": _entry("frame_body_" + f), "armor": {}}})
	pmm.set_cockpit_pilot_seated(true)
	pmm.set_cockpit_open(false, false)
	var body := mecha.get_node("Body") as Node3D
	var pilot := body.find_child("CockpitPilot", true, false) as Node3D
	_check(pilot != null and pilot.is_visible_in_tree(), "b. frame %s: a pilot sits in the cockpit" % f)
	if pilot == null:
		mecha.queue_free()
		return
	var b := _bounds(pilot, body)
	_check(b.size.y > 1.35 and b.size.y < 1.45, "b. frame %s: true size, %.2f m tall sitting" % [f, b.size.y])
	_check(CABIN.encloses(b), "b. frame %s: wholly inside the cabin (%s .. %s)" % [f, b.position, b.end])
	# Facing ahead: the feet (lowest vertices) are in front of the head.
	_check(b.position.z < 0.25 and pilot.global_transform.basis.z.normalized().dot(body.global_transform.basis.z.normalized()) > 0.999, "b. frame %s: faces ahead" % f)
	pmm.set_cockpit_open(true, false)
	var out := _bounds(pilot, body)
	var door := _bounds(body.find_child("SlidingCarriage", true, false).find_child("hatch_door", true, false).get_parent(), body)
	_check(out.position.z > CABIN.end.z, "c. frame %s: seat out, the pilot sits behind the cabin (front at %.3f, cabin ends at %.3f)" % [f, out.position.z, CABIN.end.z])
	_check(out.end.z < door.end.z - 0.0 and out.end.z < CABIN.end.z + (door.end.z - CABIN.end.z) - DOOR_THICK + 0.05, "c. frame %s: in front of the hatch door (back at %.3f, door ends at %.3f)" % [f, out.end.z, door.end.z])
	mecha.queue_free()
	await get_tree().process_frame


func _test_boarding() -> void:
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().process_frame
	var pmm: Node = mecha.get_node("PartMeshManager")
	mecha.call("power_down")
	_check(pmm.is_cockpit_open and not pmm.is_cockpit_pilot_seated, "d. an empty mech stands open with an empty seat")
	mecha.call("power_up")
	var pilot := mecha.get_node("Body").find_child("CockpitPilot", true, false) as Node3D
	_check(not pmm.is_cockpit_open and pilot != null and pilot.visible, "d. boarding puts the pilot in the seat and closes the hatch")
	mecha.call("power_down")
	pilot = mecha.get_node("Body").find_child("CockpitPilot", true, false) as Node3D
	_check(pilot != null and not pilot.visible, "d. stepping out empties the seat")
	mecha.queue_free()
	await get_tree().process_frame
