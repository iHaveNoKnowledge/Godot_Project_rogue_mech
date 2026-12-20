extends Node
## GROUND COLLISION BACKFACE VERIFY
## The desert ground trimesh is built without backface collision. Backface collision doubles the
## contact work for characters on the terrain, which cost most of the world's physics time.
## The ground must still be a trimesh that matches the visible terrain triangle for triangle.

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		print("[GROUND PASS] " + msg)
	else:
		_fails += 1
		printerr("[GROUND FAIL] " + msg)


func _ready() -> void:
	var world: Node = load("res://scenes/game_world.tscn").instantiate()
	add_child(world)
	for i in 30:
		await get_tree().process_frame
	var ground := world.get_node_or_null("ArenaGenerator/ThemeStructures/GroundCollision") as StaticBody3D
	_check(ground != null, "game world has a GroundCollision body")
	if ground != null:
		var shape: Shape3D = null
		for c in ground.get_children():
			if c is CollisionShape3D:
				shape = (c as CollisionShape3D).shape
		_check(shape is ConcavePolygonShape3D, "ground collision is a ConcavePolygonShape3D trimesh")
		if shape is ConcavePolygonShape3D:
			_check(not (shape as ConcavePolygonShape3D).backface_collision, "ground trimesh has backface collision off")
			_check((shape as ConcavePolygonShape3D).get_faces().size() > 0, "ground trimesh has faces")
	print("GROUND_BACKFACE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
