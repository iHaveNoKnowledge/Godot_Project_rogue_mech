extends Node
## MECH CAPSULE FITS MESH VERIFY
## The player's capsule is sized from what is assembled on the mech, at the game's own scale (1.0,
## game_world.tscn). After a rebuild it must match MechCollisionFit.measure, and it must follow the
## loadout: hiding the legs shortens it, and restoring them brings it back.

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
	var pmm := mecha.get_node_or_null("PartMeshManager") if mecha else null
	if mecha == null or pmm == null:
		printerr("[CAPSULE FAIL] game_world has no Mecha / PartMeshManager")
		get_tree().quit(1)
		return
	for i in 30:
		await get_tree().process_frame

	for vid in FrameVariantData.variant_ids():
		FrameVariantResolver.apply_variant(mecha, vid)
		pmm.refresh_slots()
		for i in 3:
			await get_tree().process_frame
		var cap := (mecha.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
		var m := MechCollisionFit.measure(mecha)
		print("MEASURE %s capsule_h=%.3f mesh_h=%.3f capsule_r=%.3f torso_half=%.3f" % [vid, cap.height, m["height"], cap.radius, m["radius"]])
		_check(absf(cap.height - float(m["height"])) <= TOLERANCE,
			"%s capsule height %.2fm matches the assembled mesh %.2fm" % [vid, cap.height, float(m["height"])])
		_check(absf(cap.radius - float(m["radius"])) <= TOLERANCE,
			"%s capsule radius %.2fm matches the torso half-width %.2fm" % [vid, cap.radius, float(m["radius"])])
		var base := (mecha.get_node("CollisionShape3D") as CollisionShape3D).position.y - cap.height * 0.5
		_check(absf(base) < 0.01, "%s capsule base at the mech origin" % vid)

	# Follows the loadout: with both legs removed the capsule is shorter, and a rebuild restores it.
	FrameVariantResolver.apply_variant(mecha, FrameVariantData.STANDARD_ID)
	pmm.refresh_slots()
	for i in 3:
		await get_tree().process_frame
	var full_h := (mecha.get_node("CollisionShape3D") as CollisionShape3D).shape.height as float
	pmm.hide_slot_completely("leg_left")
	pmm.hide_slot_completely("leg_right")
	await get_tree().process_frame
	MechCollisionFit.apply(mecha)
	var legless_h := (mecha.get_node("CollisionShape3D") as CollisionShape3D).shape.height as float
	_check(legless_h < full_h - 0.3, "legless capsule is shorter than the full mech (%.2fm < %.2fm)" % [legless_h, full_h])
	pmm.refresh_slots()
	for i in 3:
		await get_tree().process_frame
	var restored_h := (mecha.get_node("CollisionShape3D") as CollisionShape3D).shape.height as float
	_check(absf(restored_h - full_h) <= TOLERANCE, "rebuilding the legs restores the capsule (%.2fm)" % restored_h)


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
