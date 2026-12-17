extends Node
## PILOT KIT BODY VISIBLE VERIFY
## The authored kit's body materials are MASK with base alpha 0, so the body was invisible in game.
## The pilot must draw its body on per-instance opaque copies, and leave the packed scene untouched.

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		print("[PILOT_KIT PASS] " + msg)
	else:
		_fails += 1
		printerr("[PILOT_KIT FAIL] " + msg)


func _ready() -> void:
	var packed: PackedScene = load("res://scenes/pilot/pilot.tscn")
	var pilot: Node3D = packed.instantiate()
	add_child(pilot)
	await get_tree().process_frame
	await get_tree().process_frame

	var kit: Node3D = pilot.get("_kit_root")
	_check(kit != null, "pilot builds the kit root")
	if kit != null:
		var body_surfaces := 0
		var opaque := 0
		for m in kit.find_children("Pilot_SWAT", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			for s in mi.get_surface_override_material_count():
				body_surfaces += 1
				var mt := mi.get_active_material(s) as BaseMaterial3D
				if mt != null and mt.albedo_color.a >= 1.0 and mt.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
					opaque += 1
		_check(body_surfaces > 0, "kit has body surfaces (%d)" % body_surfaces)
		_check(opaque == body_surfaces, "every body surface is opaque (%d of %d)" % [opaque, body_surfaces])
		_check(kit.find_children("PistolProp", "Node3D", true, false).size() > 0 or kit.find_children("*Pistol*", "Node3D", true, false).size() > 0, "the pistol is still part of the kit")

	var fresh: PackedScene = load("res://scenes/pilot/pilot_pistol_kit.glb") as PackedScene
	_check(fresh != null, "the kit scene loads")
	if fresh != null:
		var authored := fresh.instantiate()
		var still_masked := false
		for m in authored.find_children("Pilot_SWAT", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			for s in mi.get_surface_override_material_count():
				var mt := mi.get_active_material(s) as BaseMaterial3D
				if mt != null and mt.albedo_color.a == 0.0:
					still_masked = true
		_check(still_masked, "the authored kit resource keeps its alpha (the fix does not edit the shared file)")
		authored.free()

	print("PILOT_KIT_BODY_VISIBLE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
