extends Node
## IDLE GROUNDING VERIFY — standing still, every leg type stands on the floor: the pelvis moves until the
## lower foot rests on it, and the other foot is set down by the leg solve.
##  1. Both feet rest on the floor (lowest point within 2 cm) for Standard (skinned feet), Heavy and roller legs.
##  2. The stance is steady: the body does not oscillate while standing (range under 1 cm).

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("GROUNDING OK: " + name)
	else:
		_fails += 1
		printerr("GROUNDING FAIL: " + name)


func _foot_low(m: Node3D, side: String) -> float:
	var path := "LegLeft/ShinLeft/FootLeft" if side == "left" else "LegRight/ShinRight/FootRight"
	var low := INF
	for mi in m.get_node(path).find_children("*", "MeshInstance3D", true, false):
		var mesh := mi as MeshInstance3D
		if not mesh.is_visible_in_tree() or mesh.mesh == null:
			continue
		var b := mesh.get_aabb()
		for k in 8:
			low = minf(low, (mesh.global_transform * (b.position + b.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1))).y)
	if low == INF:
		var disp: Node = m.get_node("MechaAnimation").get("attack_display")
		low = (disp.call("skinned_foot_low", side) as Vector3).y
	return low


func _stand(leg_id: String, label: String) -> void:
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
	var body := m.get_node("Body") as Node3D
	var lo := INF
	var hi := -INF
	for i in 220:
		m.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
		if i >= 160:
			lo = minf(lo, body.position.y)
			hi = maxf(hi, body.position.y)
	var branch := String(m.get_node("MechaAnimation").get("debug_branch"))
	var fl := _foot_low(m, "left") - m.global_position.y
	var fr := _foot_low(m, "right") - m.global_position.y
	_check(absf(fl) < 0.02 and absf(fr) < 0.02, "%s: both feet rest on the floor (left %.3f, right %.3f m, %s)" % [label, fl, fr, branch])
	_check(hi - lo < 0.01, "%s: the stance is steady (body range %.4f)" % [label, hi - lo])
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
	await _stand("frame_leg_left_01", "Standard legs")
	await _stand("frame_leg_left_04", "Heavy legs")
	await _stand("frame_leg_left_03", "roller legs")
	print("GROUNDING SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
