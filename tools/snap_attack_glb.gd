extends Node
## Visual check of the attack motion itself: plays a Mech_Attack* clip on the skinned innerframe
## model (innerframe_attack_clips.glb) directly. No armor, no pivots, no retarget. This is the rig's
## own motion, so it separates clip problems from part-attachment problems.
## Run windowed (not --headless):
##   godot --path . res://tools/snap_attack_glb.tscn -- <out_dir> [clip_name]

const ATTACK_GLB := "res://scenes/mecha/animations/innerframe_attack_clips.glb"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := "user://snap"
	var clip := "Mech_Attack1_L"
	if args.size() >= 1:
		out_dir = args[0]
	if args.size() >= 2:
		clip = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.58, 0.62)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.82)
	e.ambient_light_energy = 1.0
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 1.4
	add_child(sun)

	var packed := load(ATTACK_GLB) as PackedScene
	if packed == null:
		push_error("snap_attack_glb: could not load " + ATTACK_GLB)
		get_tree().quit(1)
		return
	var model: Node3D = packed.instantiate()
	add_child(model)
	var ap := _find_player(model)
	if ap == null or not ap.has_animation(clip):
		push_error("snap_attack_glb: clip not found: " + clip)
		get_tree().quit(1)
		return
	ap.playback_process_mode = AnimationPlayer.ANIMATION_PROCESS_MANUAL
	ap.play(clip)
	var length: float = ap.get_animation(clip).length

	var cam := Camera3D.new()
	add_child(cam)
	var views := {
		"front": Vector3(0.0, 2.6, -14.0),
		"side": Vector3(14.0, 2.6, 0.0),
	}
	var moments := {"windup": 0.25, "strike": 0.45}
	for moment in moments:
		ap.seek(length * float(moments[moment]), true)
		for view_name in views:
			cam.global_position = views[view_name]
			cam.look_at(Vector3(0.0, 2.2, 0.0), Vector3.UP)
			cam.make_current()
			for i in range(4):
				await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			var path: String = out_dir.path_join("glb_%s_%s.png" % [moment, view_name])
			img.save_png(path)
			print("SNAP saved: " + path)
	get_tree().quit(0)


func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var f := _find_player(c)
		if f:
			return f
	return null
