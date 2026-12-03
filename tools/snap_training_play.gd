extends Node
## Visual check of the player mech in the Training Room through the game camera: idle, running
## forward, walking diagonally backward (several frames, to catch spinning legs), and a sword swing.
## Run windowed (not --headless):
##   godot --path . res://tools/snap_training_play.tscn -- <out_dir>
## Writes <out_dir>/play_<moment>.png.

const ROOM_SCENE := "res://scenes/training/training_room.tscn"

var _out_dir := "user://snap"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		_out_dir = args[0]
	# Second arg "noskin": draw the Standard frame with the pivot meshes (comparison run).
	var no_skin := args.size() >= 2 and args[1] == "noskin"
	DirAccess.make_dir_recursive_absolute(_out_dir)

	var room := (load(ROOM_SCENE) as PackedScene).instantiate()
	add_child(room)
	for i in range(60):
		await get_tree().process_frame
	var mech0: Node = room.get("player_mecha")
	if no_skin and mech0 != null and mech0.get_node_or_null("MechaAnimation") != null:
		mech0.get_node("MechaAnimation").set("skinned_frame_enabled", false)
	# Third arg "armed": put a rifle in the right hand and a machine gun in the left before PLAY.
	if (args.size() >= 3 and args[2] == "armed") or (args.size() >= 2 and args[1] == "armed"):
		var opts: Array = room.get("_weapon_options")
		for i in opts.size():
			var wn: String = (opts[i] as WeaponPart).weapon_name
			if wn == "Beam Rifle":
				room.call("set_hand_weapon", "right", i + 1)
			elif wn == "Machine Gun":
				room.call("set_hand_weapon", "left", i + 1)
	room.call("_set_play_mode", true)
	for i in range(60):
		await get_tree().physics_frame
	_list_visible(mech0)
	_print_weapons(mech0)
	_print_mounts(mech0)
	await _snap("idle")

	Input.action_press("move_forward")
	for i in range(60):
		await get_tree().physics_frame
	for k in range(6):
		for i in range(5):
			await get_tree().physics_frame
		await _snap("run_%d" % k)
	Input.action_release("move_forward")
	for i in range(60):
		await get_tree().physics_frame

	Input.action_press("move_back")
	Input.action_press("move_left")
	for k in range(4):
		for i in range(20):
			await get_tree().physics_frame
		await _snap("back_diag_%d" % k)
	Input.action_release("move_back")
	Input.action_release("move_left")
	for i in range(60):
		await get_tree().physics_frame

	var mech: Node = room.get("player_mecha")
	var anim: Node = mech.get_node_or_null("MechaAnimation") if mech else null
	if anim != null and anim.get("action_animator") != null:
		anim.action_animator.play_af_melee("right", 1)
		for k in range(4):
			for i in range(12):
				await get_tree().physics_frame
			await _snap("swing_%d" % k)
	# Contact sparks: a melee-style grinding burst a metre in front of the mech.
	if mech != null:
		var fwd: Vector3 = -(mech as Node3D).global_transform.basis.z
		var at: Vector3 = (mech as Node3D).global_position + Vector3(0, 1.0, 0) + fwd * 1.6 + (mech as Node3D).global_transform.basis.x * 1.3
		if EffectManager.instance == null:
			add_child(EffectManager.new())
		for k in range(2):
			EffectManager.spawn_hit_spark(at, -fwd, "kinetic", fwd + Vector3.UP * 0.3, 1.4)
			for i in range(3):
				await get_tree().physics_frame
			await _snap("sparks_%d" % k)
			for i in range(6):
				await get_tree().physics_frame
	get_tree().quit(0)


## Prints each hand mount's world position next to the skinned hand bone it should sit on.
func _print_mounts(mech: Node) -> void:
	if mech == null:
		return
	var rig = mech.get_node_or_null("AttackRig")
	var sk: Skeleton3D = rig.get_skeleton() if rig != null and rig.has_method("get_skeleton") else null
	for side in ["Left", "Right"]:
		var m := mech.get_node_or_null("Arm%s/Forearm%s/WeaponMesh_%s" % [side, side, side.to_lower()]) as Node3D
		var bone: String = "Bone_Hand_" + String(side).left(1)
		var hand := Vector3.INF
		if sk != null and sk.find_bone(bone) >= 0:
			hand = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone))).origin
		print("MOUNT %s: mount=%s hand=%s local=%s" % [side, m.global_position if m else Vector3.INF, hand, m.transform.origin if m else Vector3.INF])


## Prints every weapon mount: its visibility and the visible meshes under it.
func _print_weapons(mech: Node) -> void:
	if mech == null:
		return
	var stack: Array = [mech]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if String(n.name).begins_with("WeaponMesh") or String(n.name).begins_with("ShoulderMesh"):
			var meshes := 0
			var inner: Array = [n]
			while not inner.is_empty():
				var m: Node = inner.pop_back()
				if m is MeshInstance3D and (m as MeshInstance3D).is_visible_in_tree():
					meshes += 1
				for c in m.get_children():
					inner.append(c)
			print("WEAPON mount %s visible=%s in_tree=%s children=%d visible_meshes=%d" % [mech.get_path_to(n), (n as Node3D).visible if n is Node3D else "?", (n as Node3D).is_visible_in_tree() if n is Node3D else "?", n.get_child_count(), meshes])
		for c in n.get_children():
			stack.append(c)


## Prints every visible mesh on the mech outside the skinned display (what the pivots still draw).
func _list_visible(mech: Node) -> void:
	if mech == null:
		return
	var stack: Array = [mech]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == "AttackRig":
			continue
		if n is Node3D and not (n as Node3D).visible:
			continue
		if n is MeshInstance3D:
			print("VISIBLE mesh: ", mech.get_path_to(n))
		for c in n.get_children():
			stack.append(c)


func _snap(moment: String) -> void:
	for i in range(2):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var path: String = _out_dir.path_join("play_%s.png" % moment)
	img.save_png(path)
	print("SNAP saved: " + path)
