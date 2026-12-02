extends Node
## Visual check of the hangar showroom mech: the Standard Frame drawn with the skinned model (as the
## hangar now does), and the old pivot model with its cockpit hatch closed and open for comparison.
## Run windowed (not --headless):
##   godot --path . res://tools/snap_hangar_frame.tscn -- <out_dir>
## Writes <out_dir>/hangar_<skinned|pivot_hatch_closed|pivot_hatch_open>_<front|side>.png.

var _out_dir := "user://snap"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		_out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_out_dir)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.32, 0.34, 0.38)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.75, 0.78)
	e.ambient_light_energy = 0.9
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -150, 0)
	sun.light_energy = 1.5
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 45.0
	add_child(cam)

	for mode in ["skinned", "pivot_hatch_closed", "pivot_hatch_open"]:
		var mecha := _build_showroom_mech(mode == "skinned")
		var pmm = mecha.get_node("PartMeshManager")
		if mode == "pivot_hatch_open":
			pmm.set_cockpit_open(true, false)
		for i in range(3):
			await get_tree().process_frame
		var h := 4.6 * mecha.scale.y
		var views := {
			"front": Vector3(4.0, h * 0.85, -11.0) * mecha.scale.y,
			"side": Vector3(11.0, h * 0.85, 1.0) * mecha.scale.y,
		}
		for view_name in views:
			cam.global_position = views[view_name]
			cam.look_at(Vector3(0.0, h * 0.5, 0.0), Vector3.UP)
			cam.make_current()
			for i in range(4):
				await get_tree().process_frame
			var path: String = _out_dir.path_join("hangar_%s_%s.png" % [mode, view_name])
			get_viewport().get_texture().get_image().save_png(path)
			print("SNAP saved: " + path)
		mecha.queue_free()
		await get_tree().process_frame
	get_tree().quit(0)


## Same build as HangarGaragePanel.build_garage, with the Standard loadout the hangar starts from.
func _build_showroom_mech(skinned: bool) -> Node3D:
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	mecha.set_script(null)
	for sys_name in ["AnimationSystem", "MechaAnimation", "FootIKSystem", "MechaCombat", "MechaEject", "Hitbox", "AimRay"]:
		var sys := mecha.get_node_or_null(sys_name)
		if sys:
			sys.free()
	for c in mecha.get_children():
		c.set_process(false)
		c.set_physics_process(false)
	var panel := HangarGaragePanel.new()
	panel.apply_tactical_idle_pose(mecha)
	add_child(mecha)
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var frames: Array = GlobalData.frame_catalog.get(slot, [])
		loadout[slot] = {"frame": frames[0] if frames.size() > 0 else {}, "armor": {}}
	mecha.get_node("PartMeshManager").refresh_from_loadout(loadout)
	for hand in ["left", "right"]:
		WeaponVisualFactory.mount_hand(mecha, hand, load("res://resources/mech/stock/weapon_heat_blade.tres") if hand == "right" else null, "WeaponVisual_" + hand)
	if skinned:
		var display := AttackRigDisplay.new()
		display.name = "AttackRig"
		mecha.add_child(display)
		panel._skin_display = display
		panel.sync_showroom_frame()
	return mecha
