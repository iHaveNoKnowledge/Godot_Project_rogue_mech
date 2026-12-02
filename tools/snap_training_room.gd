extends Node
## Visual check: opens the Training Room, spawns two AI mechs, and saves overview PNGs.
## Run windowed (not --headless):
##   godot --path . res://tools/snap_training_room.tscn -- <out_dir>
## Output dir defaults to user://snap when no argument is given.

const ROOM_SCENE := "res://scenes/training/training_room.tscn"

func _ready() -> void:
	var out_dir := "user://snap"
	for a in OS.get_cmdline_user_args():
		out_dir = a
	DirAccess.make_dir_recursive_absolute(out_dir)

	var room := (load(ROOM_SCENE) as PackedScene).instantiate()
	add_child(room)
	for i in range(60):
		await get_tree().process_frame
	room.spawn_ai(0, 0, 2)
	for i in range(120):
		await get_tree().physics_frame

	var cam := Camera3D.new()
	add_child(cam)

	var views := {
		"overview": [Vector3(0.0, 40.0, 62.0), Vector3(0.0, 0.0, -6.0)],
		"platform": [Vector3(34.0, 10.0, 34.0), Vector3(18.0, 2.0, 8.0)],
		"player": [Vector3(0.0, 4.5, 22.0), Vector3(0.0, 3.0, 6.0)],
	}
	for view_name in views:
		if view_name == "player":
			room.call("_set_play_mode", true)
		cam.global_position = views[view_name][0]
		cam.look_at(views[view_name][1], Vector3.UP)
		cam.make_current()
		for i in range(30):
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path: String = out_dir.path_join("training_%s.png" % view_name)
		img.save_png(path)
		print("SNAP saved: " + path)
	get_tree().quit(0)
