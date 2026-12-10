extends Node
## MECH CAPSULE FITS MESH VERIFY
## In the real game scene, each frame variant's collision capsule height must equal the height of
## its visible mesh. Measured in game_world, where the player mech's root scale is 1.0 and the pose
## is settled, so the numbers are stable across runs. The test scene (mecha_base at root scale 1.382)
## is not used: its pose drifts while it falls.

const TOLERANCE := 0.10

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		print("[CAPSULE PASS] " + msg)
	else:
		_fails += 1
		printerr("[CAPSULE FAIL] " + msg)


func _ready() -> void:
	var world: Node = load("res://scenes/game_world.tscn").instantiate()
	add_child(world)
	var mecha := world.get_node_or_null("Mecha") as Node3D
	if mecha == null:
		printerr("[CAPSULE FAIL] game_world has no Mecha node")
		get_tree().quit(1)
		return
	for vid in FrameVariantData.variant_ids():
		FrameVariantResolver.apply_variant(mecha, vid)
		for i in 90:
			await get_tree().process_frame
		var box := _mesh_box_world(mecha)
		var col := mecha.get_node_or_null("CollisionShape3D") as CollisionShape3D
		var cap := col.shape as CapsuleShape3D
		var cap_h := cap.height * mecha.scale.y
		_check(absf(cap_h - box.size.y) <= TOLERANCE,
			"%s capsule %.2fm matches its mesh height %.2fm (within %.2fm)" % [vid, cap_h, box.size.y, TOLERANCE])
		var torso_r := _torso_half_width(mecha)
		var cap_r := cap.radius * mecha.scale.x
		print("MEASURE %s torso_half_width=%.3f capsule_r=%.3f" % [vid, torso_r, cap_r])
		_check(absf(cap_r - torso_r) <= TOLERANCE,
			"%s capsule radius %.2fm matches the torso half-width %.2fm (within %.2fm)" % [vid, cap_r, torso_r, TOLERANCE])
	print("MECH_CAPSULE_FITS_MESH_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


## Torso half-width in mecha-local metres: the widest mesh part in the torso band (hip to shoulder
## base, y 2.7 to 4.5 m) that stays within 1.0 m either side of the centre line. Pauldrons and arm
## assemblies sit outside that band, so they do not widen the capsule.
func _torso_half_width(mecha: Node3D) -> float:
	var inv := mecha.global_transform.affine_inverse()
	var half := 0.0
	var stack: Array = [mecha]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.push_back(c)
		if n is MeshInstance3D and n.visible and n.mesh != null:
			var nm := String(n.name)
			if nm.contains("Weapon") or nm.contains("Visor"):
				continue
			var mi := n as MeshInstance3D
			var b: AABB = inv * (mi.global_transform * mi.get_aabb())
			var mid_y := b.position.y + b.size.y * 0.5
			if mid_y < 2.7 or mid_y > 4.5:
				continue
			if b.position.x < -1.0 or b.end.x > 1.0:
				continue
			half = maxf(half, maxf(absf(b.position.x), absf(b.end.x)))
	return half


func _mesh_box_world(mecha: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var stack: Array = [mecha]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.push_back(c)
		if n is MeshInstance3D and n.visible and n.mesh != null:
			var nm := String(n.name)
			if nm.contains("Weapon") or nm.contains("Visor"):
				continue
			var mi := n as MeshInstance3D
			var b := mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
	return box
