extends Node
## DESTRUCTIBLE BUILDING EXPLOSION VERIFY: a destroyed building must reach
## EffectManager.spawn_explosion (static API) and leave an explosion node.

const TRAINING_SCENE := "res://scenes/training/training_room.tscn"

var _fails := 0


func _check(cond: bool, name: String) -> void:
	if cond:
		print("BUILDING_EXPLOSION OK: " + name)
	else:
		_fails += 1
		printerr("BUILDING_EXPLOSION FAIL: " + name)


func _ready() -> void:
	var scene: Node = (load(TRAINING_SCENE) as PackedScene).instantiate()
	add_child(scene)
	for i in 10:
		await get_tree().process_frame
	_check(EffectManager.instance != null and is_instance_valid(EffectManager.instance), "EffectManager.instance valid")
	var building := DestructibleBuilding.new()
	scene.add_child(building)
	building.setup_building(Vector3(10, 20, 10), StandardMaterial3D.new(), 50.0)
	building.global_position = Vector3(0, 0, -40)
	await get_tree().process_frame

	var kids_before: int = EffectManager.instance.get_child_count()
	var count_before: int = EffectManager.explosion_count
	building.take_damage(9999.0)
	_check(building.is_destroyed, "building destroyed")
	_check(EffectManager.explosion_count == count_before + 1, "spawn_explosion reached once")
	_check(EffectManager.instance.get_child_count() > kids_before, "explosion nodes added to tree")
	var light: Node = null
	for c in EffectManager.instance.get_children():
		if c is OmniLight3D and c.is_inside_tree():
			light = c
	_check(light != null, "non-null explosion light node in tree")
	print("BUILDING_EXPLOSION DONE fails=%d" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
