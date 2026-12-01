extends Node
## Visual check for the retargeted melee attack: opens the Training Room, freezes the player mech,
## plays Mech_Attack1_L at a few swing moments through the real animator, and saves PNGs.
## Run windowed (not --headless):
##   godot --path . res://tools/snap_attack_pose.tscn -- <out_dir> [clip_name]
## Output dir defaults to user://snap when no argument is given.

const ROOM_SCENE := "res://scenes/training/training_room.tscn"
const MechaActionAnimatorScript = preload("res://scripts/mecha/mecha_action_animator.gd")

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := "user://snap"
	var clip := "Mech_Attack1_L"
	if args.size() >= 1:
		out_dir = args[0]
	if args.size() >= 2:
		clip = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)

	var room := (load(ROOM_SCENE) as PackedScene).instantiate()
	add_child(room)
	for i in range(60):
		await get_tree().process_frame

	var mecha: Node3D = room.player_mecha
	var anim = mecha.get_node_or_null("MechaAnimation")
	if anim == null:
		push_error("snap_attack_pose: MechaAnimation not found on player mech")
		get_tree().quit(1)
		return
	mecha.process_mode = Node.PROCESS_MODE_DISABLED
	# Optional third argument "frame": set every slot to BARE FRAME so only the inner frame swings.
	# (Hiding ArmorMesh alone is not enough: the frame is not drawn while armor is equipped.)
	if args.size() >= 3 and args[2] == "frame":
		for slot in GlobalData.MECHA_SLOTS:
			room.set_armor_choice(slot, 0)
		await get_tree().process_frame
	# The skinned attack display is the combat default; set explicitly so the tool never depends on it.
	MechaActionAnimatorScript.use_retargeted_attack = true

	var cam := Camera3D.new()
	add_child(cam)
	var views := {
		"front": Vector3(0.0, 3.6, -9.0),
		"side": Vector3(9.0, 3.6, 0.0),
	}
	var ao = anim.action_animator
	# clip "rest" takes the baseline without any swing, so attack-only artifacts can be told apart.
	var rest_only := clip == "rest"
	if not rest_only:
		ao.play_action(clip, 1.0, 0.06, 0.14)
	var length: float = ao.anim_length
	var moments := {"rest": 0.0} if rest_only else {"windup": 0.25, "strike": 0.45}
	for moment in moments:
		if not rest_only:
			ao.anim_time = length * float(moments[moment])
			ao.blend_weight = 1.0
		for view_name in views:
			cam.global_position = mecha.global_position + views[view_name]
			cam.look_at(mecha.global_position + Vector3(0.0, 3.0, 0.0), Vector3.UP)
			cam.make_current()
			if not rest_only:
				anim._apply_action_pose(anim._build_joints_dict(), false)
			for i in range(4):
				await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			var path: String = out_dir.path_join("attack_%s_%s.png" % [moment, view_name])
			img.save_png(path)
			print("SNAP saved: " + path)
	get_tree().quit(0)

