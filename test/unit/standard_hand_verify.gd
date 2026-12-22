extends Node
## STANDARD HAND VERIFY — the Standard frame draws the owner's hand-made hand with fingers (tools/frames/standard_hand.py,
## from scratch/innerframe_animation_handmade_pre_finger03.blend) and closes it to the fist when it holds something.
##  1. Files: standard_arm_left/right.glb carry hand_L / hand_R (the palm) and ten joint nodes, hand_<finger>_1_<side>
##     with its child hand_<finger>_2_<side> for index, middle, ring, pinky and thumb, each with the reference's fist
##     angle (glTF extras fist_deg: 50 and 60, the thumb 35 and 45). The hand is within its own budget (800 triangles a
##     side), the arm pieces within theirs (5000, hand excluded).
##  2. On a Standard mech each forearm draws the model hand (FrameMesh/hand_L, hand_R) and no procedural
##     ManipulatorHand; the hand hangs from the wrist face (FRAME_MODEL_WRIST_Y).
##  3. FrameHandPose.set_curl: curl 1 moves every fingertip by at least 5 cm and turns each joint by its fist angle
##     about its local X; curl 0 puts every finger back. One finger's curl moves that finger only.
##  4. Holding: a weapon mounted in the left hand (WeaponVisualFactory.mount_hand, the path WeaponManager uses) closes
##     the left hand to the fist and leaves the right open; unmounting opens it. Rebuilding the frame meshes under a
##     held weapon builds the new hand closed. A bare-fist punch (FrameHandPose.clench) closes the hand for the swing
##     and opens it after.
##  5. Finger roots: with the hand open, no vertex of a finger's first joint lies inside the palm by more than 1 cm
##     (ray parity against the palm, depth to the palm's surface, mecha metres). The fist depth is printed.

const ARM_L := "res://assets/models/frames/standard_arm_left.glb"
const ARM_R := "res://assets/models/frames/standard_arm_right.glb"
const POSE_SCRIPT := "res://scripts/mecha/frame_hand_pose.gd"
const FINGERS := ["index", "middle", "ring", "pinky", "thumb"]
const FIST_DEG := {"index": [50.0, 60.0], "middle": [50.0, 60.0], "ring": [50.0, 60.0], "pinky": [50.0, 60.0], "thumb": [35.0, 45.0]}
const HAND_BUDGET := 800
const ARM_BUDGET := 5000
const ROOT_DEPTH_M := 0.01
const TIP_MOVE_M := 0.05
const WRIST_Y := -0.465 - ArmLength.LOWER_ADD
const RAY_DIRS := [Vector3(1.0, 0.013, 0.007), Vector3(0.011, 1.0, 0.017), Vector3(0.009, 0.015, 1.0)]

var _fails := 0
var _checks := 0
var _pose: Script = null


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("STANDARD_HAND OK: " + name)
	else:
		_fails += 1
		printerr("STANDARD_HAND FAIL: " + name)


func _instance(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	return packed.instantiate() as Node3D if packed != null else null


func _tris(node: Node, recursive: bool = true) -> int:
	var n := 0
	var meshes: Array = node.find_children("*", "MeshInstance3D", true, false) if recursive else []
	if node is MeshInstance3D:
		meshes.append(node)
	for m in meshes:
		if (m as MeshInstance3D).mesh != null:
			n += (m as MeshInstance3D).mesh.get_faces().size() / 3
	return n


func _joint(hand: Node, finger: String, k: int, side: String) -> Node3D:
	var j1 := hand.get_node_or_null("hand_%s_1_%s" % [finger, side]) as Node3D
	if k == 1 or j1 == null:
		return j1
	return j1.get_node_or_null("hand_%s_2_%s" % [finger, side]) as Node3D


func _fist_deg(j: Node) -> float:
	var ex = j.get_meta("extras", {})
	return float((ex as Dictionary).get("fist_deg", -1.0)) if ex is Dictionary else -1.0


func _test_files() -> void:
	for pair in [[ARM_L, "L"], [ARM_R, "R"]]:
		var side: String = pair[1]
		var root := _instance(String(pair[0]))
		_check(root != null, "%s loads" % String(pair[0]).get_file())
		if root == null:
			continue
		var hand := root.get_node_or_null("hand_" + side) as MeshInstance3D
		_check(hand != null and hand.mesh != null, "arm %s carries its palm, hand_%s" % [side, side])
		if hand == null:
			root.free()
			continue
		var found := 0
		var angles_ok := true
		var got := []
		for f in FINGERS:
			for k in [1, 2]:
				var j := _joint(hand, f, k, side)
				if j == null:
					continue
				found += 1
				got.append("%s_%d %.1f" % [f, k, _fist_deg(j)])
				angles_ok = angles_ok and absf(_fist_deg(j) - float(FIST_DEG[f][k - 1])) < 0.01
		_check(found == 10, "arm %s: the ten finger joints hand_<finger>_1/2_%s (%d)" % [side, side, found])
		_check(angles_ok, "arm %s: each joint carries the reference's fist angle (%s)" % [side, ", ".join(got)])
		var hand_tris := _tris(hand)
		_check(hand_tris > 0 and hand_tris <= HAND_BUDGET, "hand %s: %d triangles, budget %d" % [side, hand_tris, HAND_BUDGET])
		var arm_tris := 0
		for piece in ["arm_upper_", "arm_forearm_"]:
			var p := root.get_node_or_null(piece + side)
			arm_tris += _tris(p, false) if p != null else 0
		_check(arm_tris > 0 and arm_tris <= ARM_BUDGET, "arm %s pieces: %d triangles, budget %d (hand excluded)" % [side, arm_tris, ARM_BUDGET])
		root.free()


func _spawn() -> CharacterBody3D:
	var m: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(m)
	await get_tree().process_frame
	m.get_node("PartMeshManager").call("refresh_from_loadout", _loadout())
	return m


func _loadout() -> Dictionary:
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var id := "frame_leg_left_01" if slot == "leg" else "frame_%s_01" % slot
		var entry := GlobalData.get_frame_catalog_entry(id)
		loadout[slot] = {"frame": entry.duplicate() if not entry.is_empty() else null, "armor": null}
	return loadout


func _tip(j2: Node3D) -> Vector3:
	var mi := j2 as MeshInstance3D
	var c := mi.get_aabb().get_center() if mi != null and mi.mesh != null else Vector3.ZERO
	return j2.global_transform * c


func _curl(node: Node, finger: String = "index") -> float:
	return float(_pose.call("get_curl", node, finger)) if _pose != null else -1.0


## The deepest vertex of `piece` (hand space) inside the palm, in hand-space units; 0 when none is inside.
func _depth_inside(palm_tris: Array, pts: PackedVector3Array) -> float:
	var worst := 0.0
	for p in pts:
		var votes := 0
		for d in RAY_DIRS:
			var hits := 0
			for t in palm_tris:
				if _ray_hits(p, d, t[0], t[1], t[2]):
					hits += 1
			if hits % 2 == 1:
				votes += 1
		if votes < 2:
			continue
		var near := INF
		for t in palm_tris:
			near = minf(near, p.distance_to(_closest_on_tri(p, t[0], t[1], t[2])))
		worst = maxf(worst, near)
	return worst


## Moller-Trumbore, both sides, with a scale-free parallel test (Geometry3D's fixed epsilon drops the hand's small
## triangles: hand space is limb container units, the hinge panels a few millimetres across).
func _ray_hits(o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var e1 := b - a
	var e2 := c - a
	var h := d.cross(e2)
	var det := e1.dot(h)
	if absf(det) <= 1e-9 * e1.length() * e2.length() * d.length():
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
	return f * e2.dot(q) > 1e-9


func _closest_on_tri(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var plane := Plane(a, b, c)
	var q := plane.project(p)
	var inside := (b - a).cross(q - a).dot(plane.normal) >= 0.0 and (c - b).cross(q - b).dot(plane.normal) >= 0.0 \
		and (a - c).cross(q - c).dot(plane.normal) >= 0.0
	if inside:
		return q
	var best := Geometry3D.get_closest_point_to_segment(p, a, b)
	for s in [[b, c], [c, a]]:
		var e := Geometry3D.get_closest_point_to_segment(p, s[0], s[1])
		if p.distance_to(e) < p.distance_to(best):
			best = e
	return best


func _hand_points(hand: Node3D, node: MeshInstance3D) -> PackedVector3Array:
	var to_hand := hand.global_transform.affine_inverse() * node.global_transform
	var out := PackedVector3Array()
	for v in node.mesh.get_faces():
		out.append(to_hand * v)
	return out


func _root_depths(hand: Node3D, side: String) -> Dictionary:
	var palm := hand as MeshInstance3D
	var faces := palm.mesh.get_faces()
	var tris := []
	for i in range(0, faces.size(), 3):
		if (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length() > 1e-10:
			tris.append([faces[i], faces[i + 1], faces[i + 2]])
	var out := {}
	for f in FINGERS:
		var j1 := _joint(hand, f, 1, side) as MeshInstance3D
		if j1 != null and j1.mesh != null:
			out[f] = _depth_inside(tris, _hand_points(hand, j1)) * MechaScaleSystem.LIMB_WORLD_SCALE
	return out


func _test_mech() -> void:
	var m := await _spawn()
	var sides := {"L": m.get_node("ArmLeft/ForearmLeft"), "R": m.get_node("ArmRight/ForearmRight")}
	for side in sides:
		var fore: Node3D = sides[side]
		var hand := fore.get_node_or_null("FrameMesh/hand_" + side) as Node3D
		_check(hand != null, "the Standard forearm %s draws the model hand (FrameMesh/hand_%s)" % [side, side])
		_check(fore.get_node_or_null("FrameMesh/ManipulatorHand") == null, "the Standard forearm %s builds no procedural hand" % side)
		if hand != null:
			_check(absf(hand.position.y - WRIST_Y) < 0.001, "hand_%s hangs from the wrist face (y %.4f)" % [side, hand.position.y])
	var hand_l := m.get_node_or_null("ArmLeft/ForearmLeft/FrameMesh/hand_L") as Node3D
	if _pose == null or hand_l == null:
		_check(false, "FrameHandPose (%s) and the left model hand are there" % POSE_SCRIPT)
		m.queue_free()
		return
	var fore_l := m.get_node("ArmLeft/ForearmLeft") as Node3D
	var fore_r := m.get_node("ArmRight/ForearmRight") as Node3D
	# 5. Finger roots, open.
	var open_depth := _root_depths(hand_l, "L")
	var deepest := 0.0
	for f in open_depth:
		deepest = maxf(deepest, float(open_depth[f]))
	_check(open_depth.size() == 5 and deepest <= ROOT_DEPTH_M, "open hand: no finger root inside the palm by more than 1 cm (%s m)" % [_fmt(open_depth)])
	# 3. Curl.
	var rest := {}
	for f in FINGERS:
		rest[f] = _tip(_joint(hand_l, f, 2, "L"))
	_check(bool(_pose.call("set_curl", fore_l, 1.0)), "set_curl finds the left hand from its forearm")
	var moved := {}
	var all_moved := true
	for f in FINGERS:
		moved[f] = snappedf(rest[f].distance_to(_tip(_joint(hand_l, f, 2, "L"))), 0.001)
		all_moved = all_moved and float(moved[f]) >= TIP_MOVE_M
	_check(all_moved, "curl 1 moves every fingertip at least %.2f m (%s)" % [TIP_MOVE_M, moved])
	var turned := true
	for f in FINGERS:
		for k in [1, 2]:
			var j := _joint(hand_l, f, k, "L")
			var rest_basis: Basis = j.get_meta(&"frame_hand_rest", j.basis)
			var want := rest_basis * Basis(Vector3.RIGHT, deg_to_rad(float(FIST_DEG[f][k - 1])))
			turned = turned and j.basis.is_equal_approx(want)
	_check(turned, "in the fist each joint turns by its fist angle about its local X")
	var fist_depth := _root_depths(hand_l, "L")
	print("STANDARD_HAND INFO: fist, finger roots inside the palm %s m" % _fmt(fist_depth))
	_pose.call("set_curl", fore_l, 0.0)
	var back := true
	for f in FINGERS:
		back = back and rest[f].distance_to(_tip(_joint(hand_l, f, 2, "L"))) < 0.0001
	_check(back, "curl 0 opens every finger again")
	_pose.call("set_finger_curl", hand_l, "index", 1.0)
	var index_moved: float = rest["index"].distance_to(_tip(_joint(hand_l, "index", 2, "L")))
	var middle_moved: float = rest["middle"].distance_to(_tip(_joint(hand_l, "middle", 2, "L")))
	_check(index_moved >= TIP_MOVE_M and middle_moved < 0.0001, "one finger's curl moves that finger only (index %.3f, middle %.4f)" % [index_moved, middle_moved])
	_pose.call("set_finger_curl", hand_l, "index", 0.0)
	# 4. Holding.
	var gun := load("res://resources/mech/stock/weapon_machine_gun.tres") as WeaponPart
	WeaponVisualFactory.mount_hand(m, "left", gun, "WeaponMesh_left")
	WeaponVisualFactory.mount_hand(m, "right", null, "WeaponMesh_right")
	_check(_curl(fore_l) == 1.0 and _curl(fore_l, "thumb") == 1.0, "holding a machine gun closes the left hand (curl %.2f)" % _curl(fore_l))
	_check(_curl(fore_r) == 0.0, "the empty right hand stays open (curl %.2f)" % _curl(fore_r))
	var tip_held: Vector3 = _tip(_joint(hand_l, "middle", 2, "L"))
	_check(tip_held.distance_to(rest["middle"]) >= TIP_MOVE_M, "the held hand shows the fist (middle tip moved %.3f m)" % tip_held.distance_to(rest["middle"]))
	m.get_node("PartMeshManager").call("refresh_from_loadout", _loadout())
	await get_tree().process_frame
	var rebuilt := m.get_node_or_null("ArmLeft/ForearmLeft/FrameMesh/hand_L") as Node3D
	_check(rebuilt != null and _curl(fore_l) == 1.0, "a frame rebuild under the held gun builds the hand closed (curl %.2f)" % _curl(fore_l))
	WeaponVisualFactory.mount_hand(m, "left", null, "WeaponMesh_left")
	await get_tree().process_frame
	_check(_curl(fore_l) == 0.0, "unmounting the gun opens the left hand (curl %.2f)" % _curl(fore_l))
	# A bare-fist punch.
	_pose.call("clench", fore_r, 0.2)
	_check(_curl(fore_r) == 1.0, "a punch closes the empty right hand (curl %.2f)" % _curl(fore_r))
	await get_tree().create_timer(0.4).timeout
	_check(_curl(fore_r) == 0.0, "after the swing the empty hand opens again (curl %.2f)" % _curl(fore_r))
	m.queue_free()
	await get_tree().process_frame


func _fmt(d: Dictionary) -> String:
	var parts := []
	for k in d:
		parts.append("%s %.4f" % [k, float(d[k])])
	return "{" + ", ".join(parts) + "}"


func _ready() -> void:
	await get_tree().process_frame
	if ResourceLoader.exists(POSE_SCRIPT):
		_pose = load(POSE_SCRIPT) as Script
	_check(_pose != null, "FrameHandPose exists (%s)" % POSE_SCRIPT)
	_test_files()
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	add_child(ground)
	await _test_mech()
	print("STANDARD_HAND SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
