extends Node
## PELVIS GROUNDING VERIFY — every grounded posture stands on the floor, for every leg type (Standard
## skinned legs, Heavy and roller pivot legs): the pelvis goes down until the nearer contact rests on the
## floor, and the other leg's contact is set down by the leg solve.
##  1. Standing still: both feet rest on the floor (within 2 cm), and the stance is steady (under 1 cm).
##  2. Running: every step after the first lands on the floor (its deepest point within 3 cm), neither
##     stopping short of it nor going through it. The run starts mid-landing (the clip's start is random
##     in play), so a landing seen only in part must not count.
##  3. Roller dash: both feet on the floor the whole dash (they neither float nor sink).
##  4. Pulse dash: both feet on the floor while it lasts.
##  5. Kneel (pilot out): the kneeling knee and the planted foot are both on the floor.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("GROUNDING OK: " + name)
	else:
		_fails += 1
		printerr("GROUNDING FAIL: " + name)


## Lowest point of the drawn leg on `side`, height above the mech's floor: the pivot meshes under the
## leg, or (skinned legs) the model's lower leg as posed.
func _leg_low(m: Node3D, side: String) -> float:
	var low := INF
	for mi in m.get_node("LegLeft" if side == "left" else "LegRight").find_children("*", "MeshInstance3D", true, false):
		var mesh := mi as MeshInstance3D
		if not mesh.is_visible_in_tree() or mesh.mesh == null:
			continue
		var b := mesh.get_aabb()
		for k in 8:
			low = minf(low, (mesh.global_transform * (b.position + b.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1))).y)
	if low == INF:
		var disp: Node = m.get_node("MechaAnimation").get("attack_display")
		var c: Array = disp.call("skinned_leg_contact", side)
		if not c.is_empty():
			low = (c[0] as Vector3).y
	return low - m.global_position.y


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


## Drives the mech for `frames` physics frames and returns the worst foot gap (either leg, either way)
## over the frames spent on `branch`, and how many there were.
func _drive(m: CharacterBody3D, frames: int, dir: Vector3, branch: String, dash_first: bool, roller_first: bool) -> Vector2:
	var worst := 0.0
	var seen := 0
	for i in frames:
		var aim := m.global_position + Vector3(0, 3, -50)
		m.set_drive_commands(dir, aim, false, false, dash_first and i == 0, false, roller_first and i == 0)
		await get_tree().physics_frame
		await get_tree().process_frame
		if String(m.get_node("MechaAnimation").get("debug_branch")) != branch:
			continue
		seen += 1
		worst = maxf(worst, maxf(absf(_leg_low(m, "left")), absf(_leg_low(m, "right"))))
	return Vector2(worst, seen)


## Runs straight ahead for `frames` physics frames and returns each foot's landings on the run clip, in
## order: the deepest the foot got each time it came down near the floor (a foot already near it when the
## run starts is not landing yet).
func _run(m: CharacterBody3D, frames: int) -> Array:
	var low := [NAN, NAN]
	var landings: Array = [[], []]
	for i in frames:
		m.set_drive_commands(Vector3(0, 0, -1), m.global_position + Vector3(0, 3, -50))
		await get_tree().physics_frame
		await get_tree().process_frame
		if String(m.get_node("MechaAnimation").get("debug_branch")) != "clip_run":
			continue
		for j in 2:
			var h := _leg_low(m, "left" if j == 0 else "right")
			if h >= 0.6:
				if low[j] < INF:
					(landings[j] as Array).append(low[j])
				low[j] = INF
			elif not is_nan(low[j]):
				low[j] = minf(low[j], h)
	return landings


func _legs(leg_id: String, label: String) -> void:
	var m := await _spawn(leg_id)
	# 1. Standing still.
	var body := m.get_node("Body") as Node3D
	var lo := INF
	var hi := -INF
	for i in 220:
		m.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
		if i >= 160:
			lo = minf(lo, body.position.y)
			hi = maxf(hi, body.position.y)
	var fl := _leg_low(m, "left")
	var fr := _leg_low(m, "right")
	_check(absf(fl) < 0.02 and absf(fr) < 0.02, "%s standing: both feet rest on the floor (left %.3f, right %.3f m)" % [label, fl, fr])
	_check(hi - lo < 0.01, "%s standing: the stance is steady (body range %.4f)" % [label, hi - lo])
	# 2. Running, from just after the left foot's landing. The first landing of each foot is measured, not
	# yet corrected.
	var retarget: Node = m.get_node("MechaAnimation").get("clip_retarget")
	retarget.call("play_clip", MechaRig.CLIP_RUN)
	var player: AnimationPlayer = retarget.get("player")
	player.seek(player.current_animation_length * 0.33, true)
	var landings := await _run(m, 300)
	var gaps: Array = []
	var worst := 0.0
	var enough := true
	for j in 2:
		var after_first: Array = (landings[j] as Array).slice(1)
		enough = enough and after_first.size() >= 2
		for g in after_first:
			worst = maxf(worst, absf(float(g)))
			gaps.append(snappedf(float(g), 0.001))
	_check(enough and worst < 0.03, "%s running: every step lands on the floor (landing gaps %s m)" % [label, gaps])
	await _drive(m, 60, Vector3.ZERO, "", false, false)
	# 3. Roller dash, then roll to a stop.
	var dash := await _drive(m, 90, Vector3(0, 0, -1), "procedural_dash", false, true)
	_check(dash.y > 30 and dash.x < 0.02, "%s roller dash: both feet on the floor (worst gap %.3f m over %d frames)" % [label, dash.x, int(dash.y)])
	await _drive(m, 90, Vector3.ZERO, "", false, true)
	# 4. Pulse dash. From the deep stance (MechaStance.COMBAT) into the lunge the pelvis has further to fall than
	# PELVIS_SPEED allows in one frame, so the feet are up to 5 cm behind for that single frame.
	var pulse := await _drive(m, 40, Vector3(0, 0, -1), "procedural_pulse", true, false)
	_check(pulse.y > 5 and pulse.x < 0.06, "%s pulse dash: both feet on the floor (worst gap %.3f m over %d frames)" % [label, pulse.x, int(pulse.y)])
	await _drive(m, 60, Vector3.ZERO, "", false, false)
	# 5. Kneel.
	m.get_node("MechaAnimation").call("set_kneeling", true)
	for i in 150:
		m.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
	var kl := _leg_low(m, "left")
	var kr := _leg_low(m, "right")
	_check(absf(kl) < 0.02 and absf(kr) < 0.02, "%s kneeling: planted foot and knee on the floor (left %.3f, right %.3f m)" % [label, kl, kr])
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
	await _legs("frame_leg_left_01", "Standard legs")
	await _legs("frame_leg_left_04", "Heavy legs")
	await _legs("frame_leg_left_03", "roller legs")
	print("GROUNDING SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
