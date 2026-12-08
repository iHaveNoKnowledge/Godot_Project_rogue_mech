extends Node
## PELVIS BOB PLANTED VERIFY — the body's bob lifts the hips with it, and the 3D leg solve keeps each foot
## where it stood, on Standard and on Heavy legs (yawed and rolled, as they stand).
##  1. The hips follow the body's bob (within 1 cm).
##  2. The foot stays planted under the bob (within 3 mm).

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("PELVIS_BOB OK: " + name)
	else:
		_fails += 1
		printerr("PELVIS_BOB FAIL: " + name)


func _spawn(leg_id: String) -> CharacterBody3D:
	var mecha: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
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
	mecha.get_node("PartMeshManager").call("refresh_from_loadout", loadout)
	return mecha


func _measure(leg_id: String, label: String) -> void:
	var m := await _spawn(leg_id)
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	add_child(ground)
	for i in 150:
		await get_tree().physics_frame
	var anim: Node = m.get_node("MechaAnimation")
	var body := m.get_node("Body") as Node3D
	var hip := m.get_node("LegLeft") as Node3D
	var foot := m.get_node("LegLeft/ShinLeft/FootLeft") as Node3D
	# Hold the settled frame and move only the body's bob by hand: the base pose stays exactly the same.
	var rest_body := body.position.y
	anim.call("_strip_hip_bob")
	anim.call("_apply_hip_bob")
	var foot0 := foot.global_position
	var hip0 := hip.position.y
	var hip_err := 0.0
	var drift := 0.0
	for bob in [0.02, -0.05, -0.1, -0.15, 0.0]:
		anim.call("_strip_hip_bob")
		body.position.y = rest_body + bob
		anim.call("_apply_hip_bob")
		hip_err = maxf(hip_err, absf((hip.position.y - hip0) - bob))
		drift = maxf(drift, foot.global_position.distance_to(foot0))
	_check(hip_err < 0.01, "%s: the hips follow the body bob (worst error %.4f m)" % [label, hip_err])
	_check(drift < 0.003, "%s: the foot stays planted under the bob (drift %.4f m)" % [label, drift])
	m.queue_free()
	await get_tree().process_frame


func _ready() -> void:
	await get_tree().process_frame
	await _measure("frame_leg_left_01", "Standard legs")
	await _measure("frame_leg_left_04", "Heavy legs")
	print("PELVIS_BOB SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
