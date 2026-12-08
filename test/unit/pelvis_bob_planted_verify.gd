extends Node
## PELVIS BOB VERIFY — on the run, the body's bob is carried by the pelvis: the hips and the leg unit rise
## and fall with the body, so the torso never bobs off its legs. (Standing still the pelvis is placed by the
## feet instead, see idle_grounding_verify.)
##  1. The mech is on the run clip and its body bobs.
##  2. Each hip moves exactly as the body does (within 1 cm), on Standard and on Heavy legs.
##  3. The leg unit (the pelvis) moves with the hips.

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
	for i in 90:
		await get_tree().physics_frame
	var anim: Node = m.get_node("MechaAnimation")
	var body := m.get_node("Body") as Node3D
	var hip := m.get_node("LegLeft") as Node3D
	var unit := m.get_node("LegUnit") as Node3D
	var body_rest: float = (anim.get("_original_body_pos") as Vector3).y
	var hip_rest: float = (anim.get("_original_leg_left_pos") as Vector3).y
	var worst := 0.0
	var unit_worst := 0.0
	var lo := INF
	var hi := -INF
	var on_run := 0
	for i in 150:
		m.set_drive_commands(Vector3(0, 0, -1), Vector3.ZERO)
		await get_tree().physics_frame
		if i < 40 or String(anim.get("debug_branch")) != "clip_run":
			continue
		on_run += 1
		var bob := body.position.y - body_rest
		lo = minf(lo, bob)
		hi = maxf(hi, bob)
		worst = maxf(worst, absf((hip.position.y - hip_rest) - bob))
		unit_worst = maxf(unit_worst, absf(unit.position.y - bob))
	_check(on_run > 30 and hi - lo > 0.01, "%s: the mech runs on the clip and its body bobs (%d frames, range %.3f)" % [label, on_run, hi - lo])
	_check(worst < 0.01, "%s: the hips follow the body's bob (worst %.4f m)" % [label, worst])
	_check(unit_worst < 0.01, "%s: the leg unit rides with the hips (worst %.4f m)" % [label, unit_worst])
	m.queue_free()
	await get_tree().process_frame


func _ready() -> void:
	await get_tree().process_frame
	await _measure("frame_leg_left_01", "Standard legs")
	await _measure("frame_leg_left_04", "Heavy legs")
	print("PELVIS_BOB SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
