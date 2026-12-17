extends Node
## HAND WEAPON VISIBLE VERIFY — a weapon picked in the Training Room must have a visible MeshInstance3D
## under its hand mount: right after dress, after a later armor pick re-dresses the frame meshes
## (PartMeshManager hides legacy slot meshes), and after the skinned-frame sync has run in PLAY mode.

const TRAINING_SCENE := "res://scenes/training/training_room.tscn"

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("HAND_WEAPON_VISIBLE OK: " + name)
	else:
		_fails += 1
		printerr("HAND_WEAPON_VISIBLE FAIL: " + name)


func _visible_meshes(node: Node) -> int:
	var n := 1 if node is MeshInstance3D and (node as MeshInstance3D).is_visible_in_tree() else 0
	for c in node.get_children():
		n += _visible_meshes(c)
	return n


func _mount_meshes(mech: Node, hand: String) -> int:
	var side := "Left" if hand == "left" else "Right"
	var mount := mech.get_node_or_null("Arm%s/Forearm%s/WeaponMesh_%s" % [side, side, hand])
	if mount == null:
		return -1
	return _visible_meshes(mount)


func _option(room: Node, weapon_name: String) -> int:
	var opts: Array = room.get("_weapon_options")
	for i in opts.size():
		if (opts[i] as WeaponPart).weapon_name == weapon_name:
			return i + 1
	return -1


func _ready() -> void:
	await get_tree().process_frame
	var room := (load(TRAINING_SCENE) as PackedScene).instantiate()
	add_child(room)
	for i in 5:
		await get_tree().process_frame
	var mech: Node = room.get("player_mecha")
	var beam := _option(room, "Beam Rifle")
	var mg := _option(room, "Machine Gun")
	_check(mech != null and beam > 0 and mg > 0, "training room has a mech and the test weapons")
	if mech != null and beam > 0 and mg > 0:
		_check(room.set_hand_weapon("right", beam), "right hand takes the beam rifle")
		_check(room.set_hand_weapon("left", mg), "left hand takes the machine gun")
		await get_tree().process_frame
		_check(_mount_meshes(mech, "right") > 0, "right weapon mesh is visible after dress")
		_check(_mount_meshes(mech, "left") > 0, "left weapon mesh is visible after dress")

		# An armor pick rebuilds the slot meshes; the weapon must survive it.
		var armor_slot := "arm_left"
		_check(room.set_armor_choice(armor_slot, 1), "armor pick on the left arm")
		await get_tree().process_frame
		_check(_mount_meshes(mech, "left") > 0, "left weapon mesh is still visible after an armor rebuild")
		_check(_mount_meshes(mech, "right") > 0, "right weapon mesh is still visible after an armor rebuild")

		room.call("_set_play_mode", true)
		for i in 30:
			await get_tree().physics_frame
		_check(_mount_meshes(mech, "right") > 0, "right weapon mesh is visible after the skinned-frame sync")
		_check(_mount_meshes(mech, "left") > 0, "left weapon mesh is visible after the skinned-frame sync")

	room.queue_free()
	print("HAND_WEAPON_VISIBLE SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
