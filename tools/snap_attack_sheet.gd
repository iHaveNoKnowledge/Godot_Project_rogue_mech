extends Node
## Snapshots of one attack clip on the skinned innerframe model at evenly spaced clip times, from the
## front and the side. Same scene as snap_attack_glb.gd (no armor, no pivots), more moments, so a
## whole swing can be compared against its source frame by frame.
## Run windowed (not --headless):
##   godot --path . res://tools/snap_attack_sheet.tscn -- <out_dir> <clip_name> <step_seconds>
## Writes <out_dir>/<clip>_<front|side>_<t>.png, t in seconds with two decimals.

const ATTACK_GLB := "res://scenes/mecha/animations/innerframe_attack_clips.glb"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() >= 1 else "user://snap"
	var clip: String = args[1] if args.size() >= 2 else "Mech_AttackSwordCombo"
	var step: float = float(args[2]) if args.size() >= 3 else 0.5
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
		push_error("snap_attack_sheet: could not load " + ATTACK_GLB)
		get_tree().quit(1)
		return
	var model: Node3D = packed.instantiate()
	add_child(model)
	var ap := _find_player(model)
	if ap == null or not ap.has_animation(clip):
		push_error("snap_attack_sheet: clip not found: " + clip)
		get_tree().quit(1)
		return
	ap.playback_process_mode = AnimationPlayer.ANIMATION_PROCESS_MANUAL
	ap.play(clip)
	var length: float = ap.get_animation(clip).length

	var cam := Camera3D.new()
	cam.fov = 50.0
	add_child(cam)
	# Front: the mech faces -Z, so the camera stands on -Z looking back at it. Side: from +X.
	var views := {"front": Vector3(0.0, 3.0, -16.0), "side": Vector3(16.0, 3.0, 0.0)}
	var t := 0.0
	while t <= length + 0.001:
		ap.seek(minf(t, length), true)
		for view_name in views:
			cam.global_position = views[view_name]
			cam.look_at(Vector3(0.0, 2.6, 0.0), Vector3.UP)
			cam.make_current()
			for i in range(3):
				await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			var path: String = out_dir.path_join("%s_%s_%.2f.png" % [clip, view_name, t])
			img.save_png(path)
			print("SNAP saved: " + path)
		t += step
	get_tree().quit(0)


func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var f := _find_player(c)
		if f:
			return f
	return null
