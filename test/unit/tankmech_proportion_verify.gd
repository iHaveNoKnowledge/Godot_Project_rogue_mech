extends Node3D
## The tankmech set (TM-71 Anvil, tools/armor/tankmech.py) keeps its silhouette on the mech: top-heavy, the head low
## between shoulder boxes that rise past it, flat-walled limbs, two prongs on the ground. Loading, node names, triangle budgets
## and the fit to the frame are wanzer_armor_sets_verify's.

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("%s %s" % ["PASS" if ok else "FAIL", msg])


func _ready() -> void:
	var v := Valkren.mass_produce("standard_mk1")
	_check(v != null and (v.armor["body"] as ArmorItem).catalog_id == "tankmech_body", "the Training Room's first mech wears tankmech")
	var floor_box := CollisionShape3D.new()
	floor_box.shape = BoxShape3D.new()
	(floor_box.shape as BoxShape3D).size = Vector3(60, 2, 60)
	var ground := StaticBody3D.new()
	ground.position.y = -1.0
	ground.collision_layer = 3  # layer 2 is the ground the legs stand on
	ground.add_child(floor_box)
	add_child(ground)
	var mech := ValkrenSpawner.spawn(v, "player", self, Vector3.ZERO)
	for i in 60:
		await get_tree().physics_frame
	var body := _bounds(mech, ["BodySideL", "BodySideR"])
	var pods := _bounds(mech, ["pauldron_shell"])
	var pelvis := _bounds(mech, ["PelvisShell"])
	var thigh := _bounds(mech, ["ThighShell"])
	var shin := _bounds(mech, ["ShinShell"])
	var foot := _bounds(mech, ["FootShell"])
	var toes := _bounds(mech, ["ToeShell"])
	_check(body.size.y > 1.0, "the torso armour is drawn (%.2f m tall)" % body.size.y)
	_check(pods.size.x > pelvis.size.x * 2.0, "top-heavy: the shoulders (%.2f m) are over twice the hips (%.2f m)" % [pods.size.x, pelvis.size.x])
	_check(pods.size.x > body.size.x * 2.0, "the shoulder boxes stand off the torso")
	_check(pods.end.y > body.end.y, "the shoulder boxes rise past the torso, beside the head")
	_check(thigh.size.y + shin.size.y + foot.size.y > pods.size.y * 2.0, "long legs under the shoulder boxes")
	_check(absf(foot.position.y) < 0.06 and absf(toes.position.y) < 0.06, "heel and toes stand on the ground (%.2f, %.2f)" % [foot.position.y, toes.position.y])
	# The cheek beside the arm belongs to the torso (owner, 2026-12-28): it reaches out past the flank, short of the arm.
	_check(body.size.x > 1.75 and body.size.x < 1.87, "the shoulder cheeks are on the torso (%.2f m across)" % body.size.x)
	for part in ["ThighShell", "ShinShell", "ForearmShell", "pauldron_shell", "BodySideL"]:
		_check(_flat_share(mech, part) > 0.45, "%s is flat-walled: %.0f%% of its surface is six flat faces" % [part, _flat_share(mech, part) * 100.0])
	# The outline comes from the armour, not the frame (ADR 0015): the limbs carry blocks of a set size that end in a bevel.
	var root := mech.find_child("LegUnit", true, false).get_parent()
	for limb in [["ArmLeft", "UpperArmShell", -0.55, -0.86], ["ArmLeft/ForearmLeft", "ForearmShell", -0.50, -1.12], ["LegLeft", "ThighShell", -0.55, -1.02]]:
		var joint := root.get_node(limb[0]) as Node3D
		var mid := _stands_off(joint, limb[1], limb[2])
		var shell := joint.get_node("ArmorMesh").find_children(limb[1], "MeshInstance3D", true, false)
		var wide := _reach(joint, shell, limb[2])
		var tip := _reach(joint, shell, limb[3])
		var narrows := minf(wide[0] + wide[1] - tip[0] - tip[1], wide[2] + wide[3] - tip[2] - tip[3])
		_check(mid > 0.03 and mid < 0.27, "%s stands %.2f m off its frame half way down" % [limb[1], mid])
		_check(narrows > 0.04, "%s ends in a bevel (%.2f m narrower)" % [limb[1], narrows])
	# "The shoulder armour covers the joint completely": all round the frame's shoulder ball, down to its lower half.
	var shoulder := root.get_node("ArmLeft") as Node3D
	for y: float in [0.1, 0.0, -0.15]:
		var ball := _reach(shoulder, shoulder.get_node("FrameMesh").find_children("*", "MeshInstance3D", true, false), y)
		var pod := _reach(shoulder, shoulder.get_node("ArmorMesh").find_children("pauldron_shell", "MeshInstance3D", true, false), y)
		var spare := INF
		for i in 4:
			spare = minf(spare, pod[i] - ball[i])
		_check(spare > -0.01, "the pod covers the shoulder joint at %.2f m (%.2f m to spare)" % [y, spare])
	_check(_prongs(mech) == 2, "the foot has two prongs (%d)" % _prongs(mech))
	print("tankmech_proportion_verify: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _shell(mech: Node, part: String) -> MeshInstance3D:
	return mech.find_child(part, true, false) as MeshInstance3D


## The most a shell stands off the frame it covers at height `y` under the joint, over the four sides (metres).
func _stands_off(joint: Node3D, part: String, y: float) -> float:
	var frame := _reach(joint, joint.get_node("FrameMesh").find_children("*", "MeshInstance3D", true, false), y)
	var shell := _reach(joint, joint.get_node("ArmorMesh").find_children(part, "MeshInstance3D", true, false), y)
	var most := -INF
	for i in 4:
		most = maxf(most, shell[i] - frame[i])
	return most


## Reach to -x, +x, -z, +z of the meshes' surface within 5 cm of height `y` in the joint's space.
func _reach(joint: Node3D, meshes: Array, y: float) -> Array[float]:
	var out: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for mi: MeshInstance3D in meshes:
		var to_joint := joint.global_transform.affine_inverse() * mi.global_transform
		var faces := mi.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			for e in 3:
				var a := to_joint * faces[i + e]
				var b := to_joint * faces[i + (e + 1) % 3]
				for level: float in [y - 0.05, y, y + 0.05]:
					if (a.y - level) * (b.y - level) < 0.0:
						var p := a.lerp(b, (level - a.y) / (b.y - a.y))
						for k in 4:
							out[k] = maxf(out[k], [-p.x, p.x, -p.z, p.z][k])
	return out


## Share of a shell's surface that faces straight along one of the six directions its largest faces point in.
func _flat_share(mech: Node, part: String) -> float:
	var faces := _shell(mech, part).mesh.get_faces()
	var by_dir := {}
	var total := 0.0
	for i in range(0, faces.size(), 3):
		var n := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
		var area := n.length()
		if area < 1e-7:
			continue
		total += area
		var key := (n / area).snapped(Vector3.ONE * 0.1)
		by_dir[key] = float(by_dir.get(key, 0.0)) + area
	var areas := by_dir.values()
	areas.sort()
	areas.reverse()
	return areas.slice(0, 6).reduce(func(a: float, b: float) -> float: return a + b, 0.0) / total


## Separate tips across the front of the toes: runs of filled columns 0.2 m behind the furthest point.
func _prongs(mech: Node) -> int:
	var mesh := _shell(mech, "ToeShell").mesh
	var box := mesh.get_aabb()
	var filled := {}
	for v in mesh.get_faces():
		if v.z < box.position.z + 0.2:
			filled[int((v.x - box.position.x) / 0.05)] = v.x
	var xs := filled.values()
	xs.sort()
	var runs := 1
	for i in range(1, xs.size()):
		if float(xs[i]) - float(xs[i - 1]) > 0.2 and signf(xs[i]) != signf(xs[i - 1]):
			runs += 1
	return runs


## World bounds of the visible meshes with these names.
func _bounds(mech: Node, names: Array) -> AABB:
	var out := AABB()
	var first := true
	for mi: MeshInstance3D in mech.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) in names and mi.is_visible_in_tree():
			var b := mi.global_transform * mi.mesh.get_aabb()
			out = b if first else out.merge(b)
			first = false
	return out
