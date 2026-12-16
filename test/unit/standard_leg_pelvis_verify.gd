extends Node
## STANDARD LEG PELVIS VERIFY — the pelvis belongs to the legs, not the torso.
##  1. Standard legs with a Heavy torso (the torso is not skinned): the Standard pelvis is still drawn.
##  2. Standard legs with a Standard torso: the pelvis is drawn.
##  3. Heavy leg unit (its own pelvis model) with a Standard torso: the rig's Standard pelvis is hidden.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("PELVIS OK: " + name)
	else:
		_fails += 1
		printerr("PELVIS FAIL: " + name)


func _spawn(body_id: String, leg_id: String) -> CharacterBody3D:
	var mecha: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().process_frame
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_01" % slot
		if slot == "body":
			fid = body_id
		elif slot == "leg":
			fid = leg_id
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		loadout[slot] = {"frame": entry, "armor": null}
	mecha.get_node("PartMeshManager").call("refresh_from_loadout", loadout)
	for i in 60:
		await get_tree().physics_frame
	return mecha


func _pelvis_visible(mecha: Node3D) -> int:
	var display: Node = mecha.get_node("MechaAnimation").get("attack_display")
	var n := 0
	for mi in display.find_children("pelvis*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).is_visible_in_tree():
			n += 1
	return n


func _ready() -> void:
	# No frame type ships a skinned model since ADR 0008; the display still supports one, so register it here.
	FrameVariantData.skinned_model_by_frame_type["Standard Frame"] = "res://scenes/mecha/animations/innerframe_attack_clips.glb"
	await get_tree().process_frame
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	add_child(ground)

	var a := await _spawn("frame_body_04", "frame_leg_left_01")
	_check(_pelvis_visible(a) > 0, "Standard legs keep their pelvis under a Heavy torso")
	a.queue_free()
	await get_tree().process_frame

	var b := await _spawn("frame_body_01", "frame_leg_left_01")
	_check(_pelvis_visible(b) > 0, "Standard legs with a Standard torso draw the pelvis")
	b.queue_free()
	await get_tree().process_frame

	var c := await _spawn("frame_body_01", "frame_leg_left_04")
	_check(_pelvis_visible(c) == 0, "a Heavy leg unit with its own pelvis hides the Standard pelvis of the rig")
	c.queue_free()
	await get_tree().process_frame

	print("PELVIS SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
