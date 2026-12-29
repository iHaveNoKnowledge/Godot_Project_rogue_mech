extends Node
## HAND ASSEMBLY VERIFY — every frame has a hand of its own that closes (tools/frames/frame_hands.py).
##  1. On each frame both forearms carry hand_L / hand_R with fifteen finger joints, hung on the wrist face.
##  2. The closed fist has one size on every frame and is longer than it is wide (owner, 2026-12-29).
##  3. The two hands mirror each other. The thumb's last block lies on the palm side of the index and the middle finger.
##  5. Every block is solid: no open edge anywhere but on the dark pins inside the hinges (owner: the fingers looked like plates).
##  4. The weapon mount lands inside the fist, and a held gun closes the hand to a grip.

const FRAMES := ["01", "02", "03", "04"]
const WRIST_Y := (-0.465 - ArmLength.LOWER_ADD) * MechaScaleSystem.LIMB_WORLD_SCALE
## Over the four fingers, front to back, metres.
const FIST_WIDTH := Vector2(0.55, 0.61)
## From the wrist face to the end of the fist, over its width.
const LONGER_THAN_WIDE := 1.2

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("HAND OK: " + name)
	else:
		_fails += 1
		printerr("HAND FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	for fr in FRAMES:
		await _test_frame(fr)
	print("HAND_ASSEMBLY_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _test_frame(fr: String) -> void:
	var mech: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mech)
	mech.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var entry := GlobalData.get_frame_catalog_entry("frame_%s_%s" % ["leg_left" if slot == "leg" else slot, fr])
		loadout[slot] = {"frame": entry.duplicate() if not entry.is_empty() else null, "armor": null}
	mech.get_node("PartMeshManager").call("refresh_from_loadout", loadout)
	var boxes := {}
	for side in ["Left", "Right"]:
		var fore := mech.get_node("Arm%s/Forearm%s" % [side, side]) as Node3D
		WeaponVisualFactory.mount_hand(mech, side.to_lower(), null, FrameHandPose.MOUNT_PREFIX + side.to_lower())
		var hand := FrameHandPose.find_hand(fore)
		_check(hand != null, "frame %s, %s: the forearm carries a model hand" % [fr, side])
		if hand == null:
			continue
		var joints := 0
		for f in FrameHandPose.FINGERS:
			for k in range(1, FrameHandPose.JOINTS + 1):
				joints += 1 if FrameHandPose.joint(hand, f, k) != null else 0
		_check(joints == 15, "frame %s, %s: fifteen finger joints (%d)" % [fr, side, joints])
		_check(absf((fore.global_transform.affine_inverse() * hand.global_position).y - WRIST_Y) < 0.002, "frame %s, %s: it hangs on the wrist face" % [fr, side])
		_check(FrameHandPose.is_fist(fore), "frame %s, %s: empty, it is a fist" % [fr, side])
		var fist := _bounds(hand, fore, ["index", "middle", "ring", "pinky"])
		var thumb := _bounds(hand, fore, ["thumb"])
		_check(fist.size.z > FIST_WIDTH.x and fist.size.z < FIST_WIDTH.y, "frame %s, %s: the fist is %.2f m wide" % [fr, side, fist.size.z])
		_check(thumb.position.z < fist.position.z, "frame %s, %s: the thumb stands on the front of the palm" % [fr, side])
		var length := WRIST_Y - fist.position.y
		_check(length > fist.size.z * LONGER_THAN_WIDE, "frame %s, %s: the fist is longer (%.2f m) than wide" % [fr, side, length])
		var tip := _of([FrameHandPose.joint(hand, "thumb", 3)], fore)
		var under := _of([FrameHandPose.joint(hand, "index", 2), FrameHandPose.joint(hand, "middle", 2)], fore)
		var inward := 1.0 if side == "Left" else -1.0
		_check(tip.get_center().z > under.position.z and tip.end.z < under.end.z + 0.02 and inward * (tip.get_center().x - under.get_center().x) > 0.08
				and tip.position.y < under.end.y and tip.end.y > under.position.y, "frame %s, %s: the thumb's tip lies over the index and middle finger" % [fr, side])
		var open_edges := 0
		for mi: MeshInstance3D in [hand] + hand.find_children("*", "MeshInstance3D", true, false):
			open_edges += _open_edges(mi.mesh)
		_check(open_edges == 0, "frame %s, %s: every block is closed on all sides (%d open edges)" % [fr, side, open_edges])
		var mount := FrameVariantResolver.hand_mount_local_for(mech)
		_check(_bounds(hand, fore, FrameHandPose.FINGERS, true).grow(0.02).has_point(mount), "frame %s, %s: the weapon mount is inside the fist" % [fr, side])
		boxes[side] = fist
	if boxes.size() == 2:
		var l: AABB = boxes["Left"]
		var r: AABB = boxes["Right"]
		_check(absf(l.position.x + r.end.x) < 0.005 and absf(l.position.y - r.position.y) < 0.005 and absf(l.size.z - r.size.z) < 0.005, "frame %s: the hands mirror each other" % fr)
	var gun := load("res://resources/mech/stock/weapon_machine_gun.tres") as WeaponPart
	var held := WeaponVisualFactory.mount_hand(mech, "right", gun, "WeaponMesh_right")
	var fore_r := mech.get_node("ArmRight/ForearmRight")
	_check(held.position.is_equal_approx(FrameVariantResolver.hand_mount_local_for(mech)) and WeaponVisualFactory.find_muzzle_node(held) != null, "frame %s: the gun sits on the mount" % fr)
	_check(FrameHandPose.get_curl(fore_r) == 1.0 and not FrameHandPose.is_fist(fore_r), "frame %s: the hand grips the gun" % fr)
	mech.queue_free()
	await get_tree().process_frame


## Bounds of the named fingers' meshes (and the palm's) in forearm space.
func _bounds(hand: Node3D, fore: Node3D, fingers: Array, palm := false) -> AABB:
	var nodes: Array = [hand] if palm else []
	for f in fingers:
		for k in range(1, FrameHandPose.JOINTS + 1):
			nodes.append(FrameHandPose.joint(hand, f, k))
	return _of(nodes, fore)


## Edges that belong to an odd number of triangles, over all surfaces but the hinges' dark pins.
func _open_edges(mesh: Mesh) -> int:
	var seen := {}
	for s in mesh.get_surface_count():
		if String(mesh.surface_get_material(s).resource_name).contains("Joint"):
			continue
		var a := mesh.surface_get_arrays(s)
		var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, idx.size(), 3):
			for k in 3:
				var p := (pos[idx[i + k]] * 1.0e5).round()
				var q := (pos[idx[i + (k + 1) % 3]] * 1.0e5).round()
				var key := [p, q] if p < q else [q, p]
				seen[key] = int(seen.get(key, 0)) + 1
	return seen.values().filter(func(n: int) -> bool: return n % 2 == 1).size()


func _of(nodes: Array, fore: Node3D) -> AABB:
	var out := AABB()
	var any := false
	for n in nodes:
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var t := fore.global_transform.affine_inverse() * mi.global_transform
		for p in mi.mesh.get_faces():
			out = out.expand(t * p) if any else AABB(t * p, Vector3.ZERO)
			any = true
	return out
