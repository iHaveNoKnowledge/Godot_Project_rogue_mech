extends Node
## STANDARD ADR8 MODELS VERIFY — the Standard frame GLBs built from the owner's hand-made inner frame
## (tools/frames/standard_innerframe.py) meet the frame contract on the ADR 0008 layout, and a Standard mech drawn
## with them stands and runs on the floor. The catalog's Standard frames (frame_*_01) draw them; the mech here also
## sets them through the frames' own model_path.
##  1. Files: each GLB loads with exactly its node names (no Blender ".001" suffix) and within the frame shapes
##     spec 4.5 budgets (body 6500, arm one side 5000 hand excluded, leg one side 5500 triangles; the hand,
##     tools/frames/frame_hands.py, 2600 a side). No head node.
##  2. Joints: the forearm ends at the wrist face (FRAME_MODEL_WRIST_Y), the foot's sole is 0.4625 m below the ankle,
##     the thigh reaches the knee and the shin the ankle (limb container units, 0.005 / 0.02).
##  3. Body: its sockets are the Standard table (ADR 0008, 0.001 m); CockpitTub and SlidingCarriage hold meshes.
##  4. On a Standard mech: every leg and arm pivot draws its model piece, the body draws the model's tub, and the
##     composed rest is the ADR 0008 layout (body 5.091, hips 3.751, knee 1.675 and ankle 1.6135 below).
##  5. Grounding, with pelvis_grounding_verify's tolerances: standing, both feet within 2 cm of the floor and steady
##     under 1 cm; running the run clip (MechaRig.CLIP_RUN), every landing after each foot's first within 3 cm.

const DIR := "res://assets/models/frames/"
const BODY := DIR + "standard_body_frame.glb"
const ARM_L := DIR + "standard_arm_left.glb"
const ARM_R := DIR + "standard_arm_right.glb"
const LEGS := DIR + "standard_legs.glb"
const RIG := DIR + "standard_rig_adr8.glb"
const NODES := {
	# CockpitSeat and shoulder_bridge: the rear-opening cockpit (tools/frames/standard_fixups.py).
	BODY: ["CenterHUD", "CockpitSeat", "CockpitTub", "SlidingCarriage", "Socket_Neck", "Socket_Shoulder_L", "Socket_Shoulder_R",
		"Socket_Waist", "WaistCore", "hatch_door", "seat_frame", "shoulder_bridge_L", "shoulder_bridge_R", "tub_shell"],
	# hand_*: the hand with its finger joints (tools/frames/frame_hands.py, standard_hand_verify).
	ARM_L: ["arm_forearm_L", "arm_upper_L", "hand_L", "hand_index_1_L", "hand_index_2_L", "hand_index_3_L", "hand_middle_1_L", "hand_middle_2_L", "hand_middle_3_L",
		"hand_pinky_1_L", "hand_pinky_2_L", "hand_pinky_3_L", "hand_ring_1_L", "hand_ring_2_L", "hand_ring_3_L", "hand_thumb_1_L", "hand_thumb_2_L", "hand_thumb_3_L"],
	ARM_R: ["arm_forearm_R", "arm_upper_R", "hand_R", "hand_index_1_R", "hand_index_2_R", "hand_index_3_R", "hand_middle_1_R", "hand_middle_2_R", "hand_middle_3_R",
		"hand_pinky_1_R", "hand_pinky_2_R", "hand_pinky_3_R", "hand_ring_1_R", "hand_ring_2_R", "hand_ring_3_R", "hand_thumb_1_R", "hand_thumb_2_R", "hand_thumb_3_R"],
	LEGS: ["leg_foot_L", "leg_foot_R", "leg_shin_L", "leg_shin_R", "leg_thigh_L", "leg_thigh_R", "leg_toe_L", "leg_toe_R"],
}
const WRIST_Y := -0.465 - ArmLength.LOWER_ADD
const SOLE_Y := -0.4625 / MechaScaleSystem.LIMB_WORLD_SCALE
const KNEE_Y := -1.675 / MechaScaleSystem.LIMB_WORLD_SCALE
const ANKLE_Y := -1.6135 / MechaScaleSystem.LIMB_WORLD_SCALE

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("STANDARD_ADR8 OK: " + name)
	else:
		_fails += 1
		printerr("STANDARD_ADR8 FAIL: " + name)


func _instance(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	return packed.instantiate() as Node3D if packed != null else null


func _tris(node: Node) -> int:
	var n := 0
	var meshes: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for m in meshes:
		if (m as MeshInstance3D).mesh != null:
			n += (m as MeshInstance3D).mesh.get_faces().size() / 3
	return n


## Lowest y of a mesh node's vertices in its parent's space (the GLB root: pieces carry no transform).
func _low_y(node: Node) -> float:
	var low := INF
	var mi := node as MeshInstance3D
	if mi == null or mi.mesh == null:
		return low
	for v in mi.mesh.get_faces():
		low = minf(low, (mi.transform * v).y)
	return low


func _test_files() -> void:
	for path in NODES:
		var root := _instance(path)
		_check(root != null, "%s loads" % path.get_file())
		if root == null:
			continue
		var names: Array = []
		for n in root.find_children("*", "", true, false):
			names.append(String(n.name))
		names.sort()
		_check(names == NODES[path], "%s holds exactly %s (got %s)" % [path.get_file(), NODES[path], names])
		var head := false
		for n in names:
			head = head or String(n).to_lower().contains("head")
		_check(not head, "%s has no head" % path.get_file())
		if path == BODY:
			_check(_tris(root) <= 6500, "body: %d triangles, budget 6500" % _tris(root))
		elif path == LEGS:
			for side in ["L", "R"]:
				var t := 0
				for piece in ["leg_thigh_", "leg_shin_", "leg_foot_"]:
					t += _tris(root.find_child(piece + side, true, false))
				_check(t <= 5500, "leg %s: %d triangles, budget 5500" % [side, t])
			for side in ["L", "R"]:
				var sole := _low_y(root.find_child("leg_foot_" + side, true, false))
				_check(absf(sole - SOLE_Y) <= 0.005, "leg_foot_%s: sole at y %.4f, 0.4625 m below the ankle is %.4f" % [side, sole, SOLE_Y])
				var thigh := _low_y(root.find_child("leg_thigh_" + side, true, false))
				_check(thigh <= KNEE_Y + 0.02, "leg_thigh_%s reaches the knee (lowest y %.4f, knee %.4f)" % [side, thigh, KNEE_Y])
				var shin := _low_y(root.find_child("leg_shin_" + side, true, false))
				_check(shin <= ANKLE_Y + 0.02, "leg_shin_%s reaches the ankle (lowest y %.4f, ankle %.4f)" % [side, shin, ANKLE_Y])
		else:
			var side := "L" if path == ARM_L else "R"
			var hand := root.find_child("hand_" + side, true, false)
			var hand_tris := _tris(hand) if hand != null else 0
			_check(_tris(root) - hand_tris <= 5000, "arm %s: %d triangles without the hand, budget 5000" % [side, _tris(root) - hand_tris])
			_check(hand_tris > 0 and hand_tris <= 2600, "hand %s: %d triangles, budget 2600" % [side, hand_tris])
			var wrist := _low_y(root.find_child("arm_forearm_" + side, true, false))
			_check(absf(wrist - WRIST_Y) <= 0.005, "arm_forearm_%s ends at the wrist face (y %.4f, want %.3f)" % [side, wrist, WRIST_Y])
		root.free()
	# The body's sockets and cockpit pieces.
	var body := _instance(BODY)
	if body != null:
		var sockets := MechSocketLayout.sockets_from_scene(body)
		var ok := sockets.size() == FrameVariantData.BODY_SOCKETS_STANDARD.size()
		for k in FrameVariantData.BODY_SOCKETS_STANDARD:
			ok = ok and sockets.has(k) and (sockets[k] as Vector3).distance_to(FrameVariantData.BODY_SOCKETS_STANDARD[k]) <= 0.001
		_check(ok, "body sockets are the Standard table (got %s)" % sockets)
		for holder in ["CockpitTub", "SlidingCarriage"]:
			var h := body.find_child(holder, true, false)
			_check(h != null and _tris(h) > 0, "body %s holds meshes" % holder)
		body.free()
	# The animation file the owner opens: the rig with its run action.
	var rig := _instance(RIG)
	_check(rig != null, "standard_rig_adr8.glb loads")
	if rig != null:
		var player := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_check(player != null and player.has_animation("RunCycle"), "standard_rig_adr8.glb carries the RunCycle action")
		_check(rig.find_child("Skeleton3D", true, false) != null, "standard_rig_adr8.glb carries the skeleton")
		rig.free()


func _spawn() -> CharacterBody3D:
	var m: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(m)
	await get_tree().process_frame
	var models := {"body": BODY, "arm_left": ARM_L, "arm_right": ARM_R, "leg": LEGS}
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_01" % (slot if slot != "leg" else "leg_left")
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		if entry != null:
			(entry as Dictionary)["model_path"] = models[slot]
		loadout[slot] = {"frame": entry, "armor": null}
	m.get_node("PartMeshManager").call("refresh_from_loadout", loadout)
	return m


func _leg_low(m: Node3D, side: String) -> float:
	var low := INF
	for mi in m.get_node("LegLeft" if side == "left" else "LegRight").find_children("*", "MeshInstance3D", true, false):
		var mesh := mi as MeshInstance3D
		if not mesh.is_visible_in_tree() or mesh.mesh == null:
			continue
		var b := mesh.get_aabb()
		for k in 8:
			low = minf(low, (mesh.global_transform * (b.position + b.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1))).y)
	return low - m.global_position.y


func _test_mech() -> void:
	var m := await _spawn()
	var pieces := {
		"LegLeft": "leg_thigh_L", "LegLeft/ShinLeft": "leg_shin_L", "LegLeft/ShinLeft/FootLeft": "leg_foot_L",
		"LegRight": "leg_thigh_R", "LegRight/ShinRight": "leg_shin_R", "LegRight/ShinRight/FootRight": "leg_foot_R",
		"ArmLeft": "arm_upper_L", "ArmLeft/ForearmLeft": "arm_forearm_L",
		"ArmRight": "arm_upper_R", "ArmRight/ForearmRight": "arm_forearm_R",
	}
	for pivot in pieces:
		var p := m.get_node_or_null(pivot)
		var found := false
		if p != null:
			for c in p.get_children():
				if c is Node3D and String(c.name).begins_with("FrameMesh"):
					found = found or (c as Node3D).get_node_or_null(String(pieces[pivot])) != null
		_check(found, "%s draws %s" % [pivot, pieces[pivot]])
	var tub := m.get_node("Body").find_child("CockpitTub", true, false)
	_check(tub != null and tub.get_node_or_null("tub_shell") != null, "the body draws the model's tub_shell")
	var heights := {
		"Body": [m.get_node("Body"), 5.091], "LegLeft": [m.get_node("LegLeft"), 3.751],
		"LegLeft/ShinLeft": [m.get_node("LegLeft/ShinLeft"), -1.675],
		"LegLeft/ShinLeft/FootLeft": [m.get_node("LegLeft/ShinLeft/FootLeft"), -1.6135],
	}
	for k in heights:
		var n := heights[k][0] as Node3D
		_check(absf(n.position.y - float(heights[k][1])) <= 0.001, "rest %s y %.4f (ADR 0008 %.4f)" % [k, n.position.y, float(heights[k][1])])
	# Standing.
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
	_check(absf(fl) < 0.02 and absf(fr) < 0.02, "standing: both feet rest on the floor (left %.3f, right %.3f m)" % [fl, fr])
	_check(hi - lo < 0.01, "standing: the stance is steady (body range %.4f)" % (hi - lo))
	# Running the run clip, from just after the left foot's landing (as pelvis_grounding_verify).
	var retarget: Node = m.get_node("MechaAnimation").get("clip_retarget")
	retarget.call("play_clip", MechaRig.CLIP_RUN)
	var player: AnimationPlayer = retarget.get("player")
	player.seek(player.current_animation_length * 0.33, true)
	var low := [NAN, NAN]
	var landings: Array = [[], []]
	for i in 300:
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
	var gaps: Array = []
	var worst := 0.0
	var enough := true
	for j in 2:
		var after_first: Array = (landings[j] as Array).slice(1)
		enough = enough and after_first.size() >= 2
		for g in after_first:
			worst = maxf(worst, absf(float(g)))
			gaps.append(snappedf(float(g), 0.001))
	_check(enough and worst < 0.03, "running: every step lands on the floor (landing gaps %s m)" % [gaps])
	m.queue_free()
	await get_tree().process_frame


func _ready() -> void:
	await get_tree().process_frame
	_test_files()
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	add_child(ground)
	await _test_mech()
	print("STANDARD_ADR8 SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
