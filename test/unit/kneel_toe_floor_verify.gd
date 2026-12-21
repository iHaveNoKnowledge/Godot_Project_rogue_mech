extends Node
## KNEEL TOE FLOOR VERIFY — the empty mech kneels on its right knee, and the right toe rests on the floor
## (its lowest point is within 2 cm of the ground) for Standard and Heavy legs. Left thigh stays forward.

const TOE_TOLERANCE := 0.02

var _fails := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("KNEEL_TOE OK: " + msg)
	else:
		_fails += 1
		printerr("KNEEL_TOE FAIL: " + msg)


func _spawn(leg_id: String) -> CharacterBody3D:
	var m: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(m)
	await get_tree().process_frame
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_01" % slot
		if slot == "leg":
			fid = leg_id
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		loadout[slot] = {"frame": entry, "armor": null}
	m.get_node("PartMeshManager").call("refresh_from_loadout", loadout)
	return m


## Lowest world height of the meshes under `n` (its own drawn pieces).
func _lowest(n: Node) -> float:
	var best := INF
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi as MeshInstance3D
		if mesh == null or mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var b := mesh.get_aabb()
		for k in 8:
			var c: Vector3 = b.position + b.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1)
			best = minf(best, (mesh.global_transform * c).y)
	return best


func _kneel_case(leg_id: String, label: String) -> void:
	var m := await _spawn(leg_id)
	m.get_node("MechaAnimation").call("set_kneeling", true)
	for i in 120:
		m.set_drive_commands(Vector3.ZERO, m.global_position + Vector3(0, 3, -50), false, false, false, false)
		await get_tree().physics_frame
	var foot_r := m.get_node("LegRight/ShinRight/FootRight") as Node3D
	var toe := _lowest(foot_r)
	_check(toe <= TOE_TOLERANCE, "%s kneel: the right toe rests on the floor (%.3f m)" % [label, toe])
	var knee := _lowest(m.get_node("LegRight/ShinRight") as Node3D)
	_check(knee <= TOE_TOLERANCE, "%s kneel: the right shin rests on the floor (%.3f m)" % [label, knee])
	m.queue_free()
	await get_tree().process_frame


func _ready() -> void:
	await get_tree().process_frame
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	add_child(ground)
	await _kneel_case("frame_leg_left_01", "Standard")
	await _kneel_case("frame_leg_left_04", "Heavy")
	print("KNEEL_TOE SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
