extends Node
## Frame-time bench and screenshots for the downtown arena. Run in a window, not headless:
##   godot --path . res://tools/city_bench.tscn -- <out_dir> <size> <tile_x> [mood] [label]
## It keeps only the arena, lighting and cover from the real battle scene, and flies one fixed
## camera path, so two versions of the arena can be compared.

const KEEP := ["WorldEnvironment", "DirectionalLight3D", "ReflectionProbe", "ArenaGenerator",
	"ObstacleSpawner", "AtmosphereManager", "ArenaNavSetup", "ArenaSeedSystem", "Ground"]
const WARMUP := 90
const FRAMES := 400

var _cam: Camera3D
var _size := 240.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://"
	_size = float(args[1]) if args.size() > 1 else 240.0
	var tile_x := int(args[2]) if args.size() > 2 else 3
	var mood := int(args[3]) if args.size() > 3 else -1
	var label: String = args[4] if args.size() > 4 else "bench"

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	seed(12345)
	GlobalData.reset_run_data()
	GlobalData.board.board_theme_id = "urban"
	GlobalData.board.combat_tile_terrain = "plain"
	# A sixth argument picks another sub-zone, such as urban_park or suburb_village.
	GlobalData.board.combat_tile_sub_zone = args[5] if args.size() > 5 else "urban_downtown"
	if args.size() > 5 and args[5].begins_with("suburb"):
		GlobalData.board.board_theme_id = "suburb"
	GlobalData.board.board_seed = 777
	GlobalData.board.current_sector = 3
	GlobalData.board.current_tile = Vector2i(tile_x, 4)
	GlobalData.board.time_hour = 12.0
	if mood >= 0:
		load("res://scripts/arena/arena_generator.gd").forced_city_mood = mood
	GameManager.combat_node_type = "boss" if _size >= 400.0 else ""

	var t0 := Time.get_ticks_usec()
	var world: Node = (load("res://scenes/game_world.tscn") as PackedScene).instantiate()
	for c in world.get_children():
		if not KEEP.has(String(c.name)):
			world.remove_child(c)
			c.free()
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	var load_ms := (Time.get_ticks_usec() - t0) / 1000.0
	_cam = Camera3D.new()
	_cam.fov = 76.0
	_cam.far = 1000.0
	add_child(_cam)
	_cam.make_current()
	for i in WARMUP:
		_place(0.0)
		await get_tree().process_frame

	var times := PackedFloat32Array()
	var gpu := PackedFloat32Array()
	var cpu := PackedFloat32Array()
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var draws := 0
	var prims := 0
	var last := Time.get_ticks_usec()
	for i in FRAMES:
		_place(float(i) / FRAMES)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
		draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims = maxi(prims, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	times.sort()
	gpu.sort()
	cpu.sort()
	print("BENCH label=%s size=%d load_ms=%.0f median_ms=%.2f p95_ms=%.2f gpu_ms=%.2f cpu_ms=%.2f draws=%d prims=%d" % [
		label, int(_size), load_ms, times[FRAMES / 2], times[int(FRAMES * 0.95)], gpu[FRAMES / 2], cpu[FRAMES / 2], draws, prims])

	var shots := [["street", 0.02], ["turn", 0.4]]
	for s in shots:
		_place(s[1])
		await _shot("%s/%s_%s.png" % [out, label, s[0]])
	_cam.position = Vector3(-_size * 0.55, _size * 0.42, _size * 0.55)
	_cam.look_at(Vector3.ZERO)
	await _shot("%s/%s_air.png" % [out, label])
	get_tree().quit()


func _shot(path: String) -> void:
	for i in 20:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path)


func _place(t: float) -> void:
	var a := t * TAU
	var r := _size * 0.24
	_cam.position = Vector3(cos(a) * r, 8.0, sin(a) * r)
	_cam.look_at(Vector3(cos(a + 1.1) * r * 0.8, 6.0, sin(a + 1.1) * r * 0.8))
