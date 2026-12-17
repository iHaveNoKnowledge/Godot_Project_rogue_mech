extends Node
## Headless contact-spark cost measurement (not part of run_tests.sh).
## Fires spawn_hit_spark at N per second for 5 s in the Training Room and prints a table.

const RATES := [1, 20, 100]
const DURATION := 5.0


func _ready() -> void:
	var room := (load("res://scenes/training/training_room.tscn") as PackedScene).instantiate()
	add_child(room)
	for i in 30:
		await get_tree().process_frame
	var cam := get_viewport().get_camera_3d()
	var valkren = room.get("valkren") as Node3D
	var target := Vector3(0, 2, 0)
	if cam != null:
		target = cam.global_position - cam.global_transform.basis.z * 8.0
	elif valkren != null:
		target = valkren.global_position + Vector3(0, 2, 0)
	print("MEASURE camera=%s target=%s" % [cam != null, target])
	print("MEASURE rate | spawned | peak_nodes | avg_process_ms | max_process_ms | avg_draws | max_draws")
	for rate in RATES:
		await get_tree().create_timer(1.0).timeout
		var spawned := 0
		var peak := 0
		var sum_p := 0.0
		var max_p := 0.0
		var sum_d := 0.0
		var max_d := 0.0
		var frames := 0
		var t := 0.0
		var acc := 0.0
		while t < DURATION:
			var dt := get_process_delta_time()
			await get_tree().process_frame
			dt = maxf(get_process_delta_time(), 0.001)
			t += dt
			acc += dt * rate
			while acc >= 1.0:
				acc -= 1.0
				EffectManager.spawn_hit_spark(target + Vector3(randf(), randf(), randf()), Vector3.UP)
				spawned += 1
			var live := EffectManager.instance.get_child_count() if EffectManager.instance != null else 0
			peak = maxi(peak, live)
			var p := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			var d := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			sum_p += p
			sum_d += d
			max_p = maxf(max_p, p)
			max_d = maxf(max_d, d)
			frames += 1
		print("MEASURE %4d/s | %5d | %5d | %.3f | %.3f | %.1f | %.0f" % [rate, spawned, peak, sum_p / frames, max_p, sum_d / frames, max_d])
	get_tree().quit(0)
