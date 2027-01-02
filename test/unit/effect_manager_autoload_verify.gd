extends Node
## EFFECT MANAGER AUTOLOAD VERIFY: EffectManager exists in every scene.
## The Training Room does not instantiate its own manager, yet contact sparks
## (including the roller-dash scrape) must still spawn.

const TRAINING_SCENE := "res://scenes/training/training_room.tscn"

var _fails := 0


func _check(cond: bool, name: String) -> void:
	if cond:
		print("EFFECT_AUTOLOAD OK: " + name)
	else:
		_fails += 1
		printerr("EFFECT_AUTOLOAD FAIL: " + name)


func _ready() -> void:
	_check(get_node_or_null("/root/EffectManagerHost") != null, "EffectManagerHost autoload node at /root/EffectManagerHost")
	var scene: Node = (load(TRAINING_SCENE) as PackedScene).instantiate()
	add_child(scene)
	for i in 30:
		await get_tree().process_frame
	_check(EffectManager.instance != null and is_instance_valid(EffectManager.instance), "EffectManager.instance valid in Training Room")
	_check(EffectManager.instance == get_node_or_null("/root/EffectManagerHost"), "instance is the autoload")
	var managers := 0
	for n in scene.find_children("*", "Node3D", true, false):
		if n.get_script() == EffectManager.instance.get_script():
			managers += 1
	_check(managers == 0, "training room holds no second manager")
	var spark: Node3D = EffectManager.spawn_hit_spark(Vector3(0, 1, 0))
	_check(spark != null and spark.is_inside_tree(), "spawn_hit_spark returns an in-tree node")
	var mecha: Node = scene.get("player_mecha")
	_check(mecha != null and mecha.has_method("emit_roller_scrape_spark"), "training room has player mecha")
	if mecha != null and mecha.has_method("emit_roller_scrape_spark"):
		var before: int = EffectManager.contact_spark_count
		var kids_before: int = EffectManager.instance.get_child_count()
		# Sparks are culled outside the camera frustum or beyond the cull distance, so count only the legs on screen.
		var cam: Camera3D = get_viewport().get_camera_3d()
		var visible_legs := 0
		for leg_name in ["LegLeft", "LegRight"]:
			var leg := mecha.get_node_or_null(leg_name) as Node3D
			if leg == null or cam == null:
				continue
			var spark_pos := Vector3(leg.global_position.x, mecha.global_position.y + 0.05, leg.global_position.z)
			if cam.is_position_in_frustum(spark_pos) and cam.global_position.distance_to(spark_pos) <= EffectManager.SPARK_CULL_DISTANCE:
				visible_legs += 1
		mecha.emit_roller_scrape_spark(Vector3(5, 0, 0))
		_check(EffectManager.contact_spark_count == before + 2, "roller scrape counted (one per leg)")
		_check(EffectManager.instance.get_child_count() == kids_before + visible_legs, "roller scrape yields a spark node per on-screen leg (%d)" % visible_legs)
	print("EFFECT_AUTOLOAD DONE fails=%d" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
