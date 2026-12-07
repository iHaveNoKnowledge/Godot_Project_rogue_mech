extends Node
## MELEE SPARK STRIKE VERIFY — a contact spark of a melee swing sits where the striking arm meets the
## surface, at the arm's height, not on the ground under it.
##  1. A wall at arm height in front: the spark lands on the wall face at the arm's height.
##  2. The same swing with no wall: no spark (the swing bit nothing), even with a floor below.
##  3. A mech's strike point is its striking hand, above the ground.

const MechaScene := preload("res://scenes/mecha/mecha_base.tscn")
const WeaponManagerScript := preload("res://scripts/mecha/weapon_manager.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MELEE_SPARK OK: " + name)
	else:
		_fails += 1
		printerr("MELEE_SPARK FAIL: " + name)


func _box(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = pos
	add_child(body)
	return body


func _ready() -> void:
	await get_tree().process_frame
	var floor_body := _box(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	var wall := _box(Vector3(0, 3.5, -3.0), Vector3(6, 4, 0.4))
	await get_tree().physics_frame
	await get_tree().physics_frame

	var attacker := Node3D.new()
	add_child(attacker)
	var tip := Vector3(0, 3.5, 0)
	var forward := Vector3(0, 0, -1)

	EffectManager.last_contact_position = Vector3.INF
	var hit := EffectManager.spawn_melee_surface_spark(attacker, tip, forward, 4.5, forward)
	var spark := EffectManager.last_contact_position
	_check(hit, "a high swing into a wall reports a surface bitten")
	_check(absf(spark.z - (-2.8)) < 0.05, "the spark lands on the wall face (z %.2f)" % spark.z)
	_check(absf(spark.y - 3.5) < 0.05, "the spark is at the arm's height (y %.2f), not the ground" % spark.y)

	wall.queue_free()
	floor_body.position = Vector3(0, -0.5, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	EffectManager.last_contact_position = Vector3.INF
	var miss := EffectManager.spawn_melee_surface_spark(attacker, tip, forward, 4.5, forward)
	_check(not miss and not EffectManager.last_contact_position.is_finite(),
		"a high swing with only a floor below makes no spark")

	var mecha: CharacterBody3D = MechaScene.instantiate()
	add_child(mecha)
	for i in 10:
		await get_tree().physics_frame
	var wm := mecha.get_node_or_null("WeaponManager")
	if wm == null:
		wm = WeaponManagerScript.new()
		wm.name = "WeaponManager"
		mecha.add_child(wm)
	var point: Vector3 = wm.call("_melee_strike_point", mecha, "left") if wm != null else Vector3.INF
	var forearm := mecha.get_node_or_null("ArmLeft/ForearmLeft") as Node3D
	_check(wm != null, "the mech has a weapon manager to strike with")
	_check(point.is_finite(), "a mech has a strike point for its left hand")
	_check(forearm != null and point.distance_to(forearm.global_position) < 3.0 and point.y > 0.5,
		"the strike point is on the striking forearm, above the ground (y %.2f)" % point.y)

	mecha.queue_free()
	await get_tree().process_frame
	print("MELEE_SPARK SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
