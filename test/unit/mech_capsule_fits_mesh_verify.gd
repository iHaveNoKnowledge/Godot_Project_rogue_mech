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
	print("MECH_CAPSULE_FITS_MESH_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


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
