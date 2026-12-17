extends Node
## LEG SHAKE VERIFY — legs hold still where they should, for Standard (skinned) and Heavy (pivot) legs: a
## shake is a leg joint (thigh, knee or ankle, any axis) or the body turning more than SHAKE (about 3 deg)
## one way and more than SHAKE back the next frame. The pelvis grounding re-solves the legs every frame; a
## solve that jumped between two answers made them shake (0.3 to 0.7 rad back and forth).
##  1. Kneeling (pilot out), once the kneel has settled: no shake.
##  2. Stopping from a run: no shake while the legs return to the stance.
##  3. After landing a jump: no shake once the landing frames are past.

const SHAKE := 0.05
const WATCHED := ["LegLeft", "LegLeft/ShinLeft", "LegLeft/ShinLeft/FootLeft", "LegRight", "LegRight/ShinRight", "LegRight/ShinRight/FootRight"]

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("LEG_SHAKE OK: " + name)
	else:
		_fails += 1
		printerr("LEG_SHAKE FAIL: " + name)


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


func _pose(m: Node3D) -> Array:
	var out: Array = []
	for p in WATCHED:
		var r: Vector3 = (m.get_node(p) as Node3D).rotation
		out.append_array([r.x, r.y, r.z])
	out.append((m.get_node("Body") as Node3D).position.y)
	return out


## Drives `frames` physics frames (jumping on frame `jump_at`) and returns the shakes counted from frame
## `from` on (or, with `from_landing`, from that many frames after the first landing), and the largest.
func _watch(m: CharacterBody3D, frames: int, dir: Vector3, from: int, jump_at: int = -1, from_landing: int = -1) -> Vector2:
	var prev: Array = []
	var prev_d: Array = []
	var shakes := 0
	var worst := 0.0
	var start := from if from_landing < 0 else 1 << 30
	var was_air := false
	for i in frames:
		m.set_drive_commands(dir, m.global_position + Vector3(0, 3, -50), false, false, false, i == jump_at)
		await get_tree().physics_frame
		if from_landing >= 0:
			if not m.is_on_floor():
				was_air = true
			elif was_air and start == 1 << 30:
				start = i + from_landing
		var cur := _pose(m)
		if not prev.is_empty():
			var d: Array = []
			for k in cur.size():
				d.append(float(cur[k]) - float(prev[k]))
			if not prev_d.is_empty() and i >= start:
				for k in d.size():
					var a := float(prev_d[k])
					var b := float(d[k])
					if a * b < 0.0 and absf(a) > SHAKE and absf(b) > SHAKE:
						shakes += 1
						worst = maxf(worst, minf(absf(a), absf(b)))
			prev_d = d
		prev = cur
	return Vector2(shakes, worst)


func _legs(leg_id: String, label: String) -> void:
	var m := await _spawn(leg_id)
	await _watch(m, 90, Vector3.ZERO, 0)
	# Run from a fixed point of the clip, so the stop lands on the same stride every time.
	var retarget: Node = m.get_node("MechaAnimation").get("clip_retarget")
	retarget.call("play_clip", MechaRig.CLIP_RUN)
	var player: AnimationPlayer = retarget.get("player")
	player.seek(0.0, true)
	await _watch(m, 150, Vector3(0, 0, -1), 0)
	var stop := await _watch(m, 120, Vector3.ZERO, 0)
	_check(stop.x == 0, "%s stopping from a run: the legs hold still (%d shakes, largest %.3f rad)" % [label, int(stop.x), stop.y])
	var land := await _watch(m, 150, Vector3.ZERO, 0, 5, 3)
	_check(land.x == 0, "%s after landing a jump: the legs hold still (%d shakes, largest %.3f rad)" % [label, int(land.x), land.y])
	m.get_node("MechaAnimation").call("set_kneeling", true)
	var kneel := await _watch(m, 200, Vector3.ZERO, 30)
	_check(kneel.x == 0, "%s kneeling: the legs hold still (%d shakes, largest %.3f rad)" % [label, int(kneel.x), kneel.y])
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
	print("LEG_SHAKE SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
