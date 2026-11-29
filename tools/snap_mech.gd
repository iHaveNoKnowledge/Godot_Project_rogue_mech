extends Node
## Visual check: spawns mecha_base (default loadout), upright stance, settles, then saves
## front / side / rear PNGs. Run windowed (not --headless):
##   godot --path . res://tools/snap_mech.tscn -- <out_dir>
## Output dir defaults to user://snap when no argument is given.

const MECH_SCENE := "res://scenes/mecha/mecha_base.tscn"

func _ready() -> void:
	var out_dir := "user://snap"
	for a in OS.get_cmdline_user_args():
		out_dir = a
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

	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var gcol := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(200, 2, 200)
	gcol.shape = gbox
	gcol.position = Vector3(0, -1.0, 0)
	ground.add_child(gcol)
	add_child(ground)

	var mech: CharacterBody3D = load(MECH_SCENE).instantiate()
	var anim = mech.get_node_or_null("MechaAnimation")
	if anim:
		anim.stance_mode = "upright_formal"
	mech.position = Vector3(0, 6, 0)
	add_child(mech)

	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()

	for i in range(240):
		await get_tree().physics_frame

	var views := {
		"front": Vector3(0, 4.0, -14.0),
		"side": Vector3(14.0, 4.0, 0.0),
		"rear": Vector3(0, 4.0, 14.0),
	}
	for name in views:
		cam.global_position = mech.global_position + views[name]
		cam.look_at(mech.global_position + Vector3(0, 3.5, 0), Vector3.UP)
		for i in range(4):
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := "%s/mech_%s.png" % [out_dir, name]
		img.save_png(path)
		print("SNAP saved ", path)
	get_tree().quit(0)
