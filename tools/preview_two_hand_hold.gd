extends Node3D
## Preview of the two-hand hold (TwoHandHold) on the live mech. Saves stills or a frame sequence.
## The grip follows the weapon's weight against the arm: chassis=vanguard arm=01 is weak (11), arm=04 strong (17).
##   Godot --path . --resolution 960x720 res://tools/preview_two_hand_hold.tscn -- weapon=railgun mode=stills out=/tmp/x
## modes: stills (ready and aim, four views), film (ready, aim, fire, aim up and down, ready, run, run and fire), off (old pose)

var mecha: CharacterBody3D
var cam: Camera3D
var args := {"weapon": "railgun", "mode": "stills", "out": "user://two_hand", "armor": "", "chassis": "standard", "arm": "01", "leg": "01", "az": "0", "warm": "1", "part": "0", "parts": "1", "dist": "15.5", "y": "4.7"}
var wm: Node
var combat: Node
var anim: Node


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	DirAccess.make_dir_recursive_absolute(args["out"])
	_stage()
	GlobalData.weapons.chassis_id = args["chassis"]
	var worn: Dictionary = GlobalData.weapons.equipped_frames.duplicate(true)
	for side in ["left", "right"]:
		worn["arm_" + side] = ArmorSystem.get_frame_catalog_entry("frame_arm_%s_%s" % [side, args["arm"]])
	GlobalData.weapons.equipped_frames = worn
	RenderingServer.render_loop_enabled = false
	mecha = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().physics_frame
	if args["armor"] != "none":
		_dress(args["armor"])
	wm = Node3D.new()
	wm.set_script(load("res://scripts/mecha/weapon_manager.gd"))
	wm.name = "WeaponManager"
	mecha.add_child(wm)
	await get_tree().physics_frame
	combat = mecha.get_node("MechaCombat")
	anim = mecha.get_node("MechaAnimation")
	mecha.set_physics_process(false)
	mecha.set_process(false)
	mecha.set_process_input(false)
	mecha.set_process_unhandled_input(false)
	combat.set_process(false)
	combat.set_physics_process(false)
	wm.set_process(false)
	wm.set_physics_process(false)
	anim.set_physics_process(false)
	for c in mecha.find_children("*", "Camera3D", true, false):
		(c as Camera3D).current = false
	cam.current = true
	var w: WeaponPart = load("res://resources/mech/stock/weapon_%s.tres" % args["weapon"])
	wm.left_hand = null
	wm.right_hand = w
	wm.shoulder_left = null
	wm.shoulder_right = null
	wm.carry.clear()
	wm._update_weapon_visuals()
	mecha.get_node("PartMeshManager").set_cockpit_open(false, false)
	anim.set_kneeling(false)
	anim.two_hand_hold_enabled = args["mode"] != "off"
	_aim(0.0)
	await get_tree().process_frame
	if args["mode"] == "film":
		await _film()
	else:
		await _stills()
	get_tree().quit(0)


func _dress(suffix: String) -> void:
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var section := "leg_left" if slot == "leg" else String(slot)
		var frame: Dictionary = GlobalData.get_frame_catalog_entry("frame_%s_%s" % [section, args["arm"] if section.begins_with("arm_") else (args["leg"] if slot == "leg" else "01")]).duplicate()
		frame["equipped"] = true
		var armor: Dictionary = GlobalData.get_armor_catalog_entry("tankmech_" + section if suffix == "tankmech" else "wanzer_%s%s" % [section, suffix]).duplicate()
		armor["equipped"] = true
		loadout[slot] = {"frame": frame, "armor": armor}
	mecha.get_node("PartMeshManager").refresh_from_loadout(loadout)


func _aim(pitch_deg: float) -> void:
	var o := (mecha.get_node("ArmRight") as Node3D).global_position
	combat.current_aim_point = o + mecha.global_basis.orthonormalized() * Basis(Vector3.RIGHT, deg_to_rad(pitch_deg)) * Vector3(0, 0, -60)


func _step(n: int, dt: float) -> void:
	for i in n:
		mecha.move_and_slide()
		anim._physics_process(dt)
		await get_tree().physics_frame


func _shot(file: String) -> void:
	# Nothing is drawn between shots (see _ready), so a run needs --fixed-fps 60.
	RenderingServer.render_loop_enabled = true
	for i in int(args["warm"]):
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args["out"], file])
	RenderingServer.render_loop_enabled = false


func _look(az: float, el: float, dist: float = 15.5, at: Vector3 = Vector3(0, 4.7, -0.6)) -> void:
	var d := Basis(Vector3.UP, deg_to_rad(az)) * Basis(Vector3.RIGHT, deg_to_rad(-el)) * Vector3(0, 0, -1)
	cam.position = at + d * dist
	cam.look_at(at)


func _stills() -> void:
	mecha.velocity = Vector3(0, -1, 0)
	for pose in ["ready", "aim"]:
		combat.is_aiming = pose == "aim"
		await _step(150, 1.0 / 60.0)
		var t: Dictionary = anim._two_hand.last
		print("POSE ", pose, " power ", GlobalData.get_arm_power("right"), " load ", wm.right_hand.grip_load(), " ", t)
		for v in [["front", 0.0, 4.0], ["q", 35.0, 8.0], ["left", 90.0, 4.0], ["right", -60.0, 10.0]]:
			_look(v[1], v[2], float(args["dist"]), Vector3(0, float(args["y"]), -0.6))
			await get_tree().process_frame
			await _shot("%s_%s_%s" % [args["weapon"], pose, v[0]])
		if t.is_empty():
			continue
		for v in [["fore_front", "fore", 15.0, -30.0], ["fore_in", "fore", -75.0, -35.0], ["trig", "grip", -70.0, 5.0]]:
			_look(v[2], v[3], 4.2, mecha.global_transform * (t[v[1]] as Vector3))
			await get_tree().process_frame
			await _shot("%s_%s_%s" % [args["weapon"], pose, v[0]])


var _frame := 0
var _az := -5.0
var _focus := Vector3(0, 4.7, -0.6)


## `secs` of 30 fps frames; `each` (0..1 through the shot) sets the mech up before every frame.
func _roll(secs: float, az_to: float, dist: float, each: Callable) -> void:
	var n := int(secs * 30.0)
	var az_from := _az
	for i in n:
		var t := float(i) / float(n)
		each.call(t)
		await _step(2, 1.0 / 60.0)
		_az = lerpf(az_from, az_to, smoothstep(0.0, 1.0, float(i + 1) / float(n)))
		_look(_az, 7.0, dist, mecha.global_position + _focus)
		if _frame % int(args["parts"]) == int(args["part"]):  # several runs can share the frames
			await _shot("f%05d" % _frame)
		_frame += 1


func _fire() -> void:
	anim.play_recoil()
	var act := WeaponActionVisual.find_in(mecha.get_node("ArmRight/ForearmRight/WeaponMesh_right"))
	if act != null:
		act.play_fire(wm.right_hand.fire_rate)


func _film() -> void:
	var gap := maxi(int(wm.right_hand.fire_rate * 30.0), 1)
	mecha.velocity = Vector3(0, -1, 0)
	combat.is_aiming = false
	await _step(120, 1.0 / 60.0)
	await _roll(1.4, -22.0, 13.5, func(_t: float) -> void: _aim(0.0))
	combat.is_aiming = true
	await _roll(1.0, -38.0, 12.5, func(_t: float) -> void: _aim(0.0))
	await _roll(1.6, -52.0, 12.5, func(t: float) -> void:
		if t < 0.8 and _frame % gap == 0:
			_fire())
	await _roll(2.2, -30.0, 12.5, func(t: float) -> void: _aim(22.0 * sin(t * TAU)))
	combat.is_aiming = false
	await _roll(1.0, -18.0, 13.5, func(_t: float) -> void: _aim(0.0))
	await _roll(2.4, -40.0, 14.5, func(_t: float) -> void:
		mecha.velocity = Vector3(0, -1, -10.6)
		_aim(0.0))
	combat.is_aiming = true
	await _roll(1.8, -25.0, 14.5, func(t: float) -> void:
		mecha.velocity = Vector3(0, -1, -10.6)
		_aim(0.0)
		if t > 0.35 and _frame % gap == 0:
			_fire())


func _stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.80, 0.81, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	for l in [[Vector3(-45, 150, 0), 1.15, true], [Vector3(-20, -70, 0), 0.5, false]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_energy = l[1]
		sun.shadow_enabled = l[2]
		add_child(sun)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 3
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.31, 0.33)
	mat.roughness = 1.0
	var img := Image.create(128, 128, true, Image.FORMAT_RGB8)
	img.fill(Color(1, 1, 1))
	img.fill_rect(Rect2i(0, 0, 128, 2), Color(0.72, 0.72, 0.74))
	img.fill_rect(Rect2i(0, 0, 2, 128), Color(0.72, 0.72, 0.74))
	img.generate_mipmaps()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.uv1_scale = Vector3(100, 100, 1)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = mat
	floor_body.add_child(mi)
	add_child(floor_body)
	cam = Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
