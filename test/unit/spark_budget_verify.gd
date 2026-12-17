extends Node
## SPARK BUDGET VERIFY: contact sparks are capped, frustum-culled and distance-LODed.

var _fails := 0


func _check(cond: bool, name: String) -> void:
	if cond:
		print("SPARK_BUDGET OK: " + name)
	else:
		_fails += 1
		printerr("SPARK_BUDGET FAIL: " + name)


func _amount(n: Node3D) -> int:
	return (n.get_node("Streaks") as CPUParticles3D).amount


func _ready() -> void:
	await get_tree().process_frame
	var fx := EffectManager.new()
	add_child(fx)
	var cam := Camera3D.new()
	cam.far = 1000.0
	add_child(cam)
	cam.current = true
	await get_tree().process_frame
	# Camera at origin looking down -Z.
	var fwd := Vector3(0, 0, -1)

	# --- Frustum cull ---
	var before := fx.get_child_count()
	EffectManager.contact_spark_count = 0
	var behind: Node3D = EffectManager.spawn_hit_spark(Vector3(0, 0, 10))
	_check(behind == null and fx.get_child_count() == before, "point behind camera spawns nothing")
	_check(EffectManager.contact_spark_count == 1, "culled call still counted")
	var front: Node3D = EffectManager.spawn_hit_spark(fwd * 10.0)
	_check(front != null and fx.get_child_count() == before + 1, "point in front spawns a node")

	# --- Distance LOD ---
	var near_n: Node3D = EffectManager.spawn_hit_spark(fwd * 30.0)
	var mid_n: Node3D = EffectManager.spawn_hit_spark(fwd * 90.0)
	var far_n: Node3D = EffectManager.spawn_hit_spark(fwd * 150.0)
	_check(near_n != null and _amount(near_n) == 12, "near spark has full amount")
	_check(mid_n != null and _amount(mid_n) == 6, "spark past 60 m has half amount")
	_check(far_n == null, "spark past 120 m spawns nothing")

	# --- Cap ---
	for c in fx.get_children():
		c.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var made := 0
	for i in EffectManager.MAX_LIVE_SPARKS + 40:
		if EffectManager.spawn_hit_spark(fwd * 10.0) != null:
			made += 1
	_check(made == EffectManager.MAX_LIVE_SPARKS, "spawning past the cap creates at most the max (%d)" % made)
	_check(fx.get_child_count() <= EffectManager.MAX_LIVE_SPARKS, "live spark nodes never exceed the cap")
	for c in fx.get_children():
		c.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(EffectManager.spawn_hit_spark(fwd * 10.0) != null, "spawning resumes after sparks free up")

	print("SPARK_BUDGET PASS" if _fails == 0 else "SPARK_BUDGET FAIL")
	get_tree().quit(0 if _fails == 0 else 1)
