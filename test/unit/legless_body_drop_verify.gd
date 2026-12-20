extends Node
## LEGLESS BODY DROP VERIFY
## A mech with no legs stands on its body: when both leg frames are gone, the body drops until its
## lowest visible part meets the floor. Restoring the legs puts the body back on its standing rest.

const FLOOR_TOLERANCE := 0.05
const DROP_MIN := 0.3
const RESTORE_TOLERANCE := 0.01

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		print("[LEGLESS PASS] " + msg)
	else:
		_fails += 1
		printerr("[LEGLESS FAIL] " + msg)


func _body_lowest(mecha: Node3D) -> float:
	var body := mecha.get_node("Body") as Node3D
	var inv := mecha.global_transform.affine_inverse()
	var lo := INF
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree():
			continue
		lo = minf(lo, (inv * (m.global_transform * m.get_aabb())).position.y)
	return lo


func _ready() -> void:
	var world: Node = load("res://scenes/game_world.tscn").instantiate()
	add_child(world)
	var mecha := world.get_node_or_null("Mecha") as Node3D
	var pmm := mecha.get_node_or_null("PartMeshManager") if mecha else null
	if mecha == null or pmm == null:
		printerr("[LEGLESS FAIL] game_world has no Mecha / PartMeshManager")
		get_tree().quit(1)
		return
	for i in 30:
		await get_tree().process_frame

	var damage: Dictionary = GlobalData.weapons.part_damage
	var saved: Variant = damage.get("leg_frame", 0.0)
	var standing_y := (mecha.get_node("Body") as Node3D).position.y

	damage["leg_frame"] = 1.0
	pmm.refresh_slots()
	for i in 3:
		await get_tree().process_frame
	var legless_y := (mecha.get_node("Body") as Node3D).position.y
	var legless_lo := _body_lowest(mecha)
	_check(bool(pmm.slot_hidden.get("leg_left", false)) and bool(pmm.slot_hidden.get("leg_right", false)),
		"both leg frames are hidden when their frame is destroyed")
	_check(absf(legless_lo) <= FLOOR_TOLERANCE,
		"legless body's lowest part meets the floor (%.3fm)" % legless_lo)
	_check(standing_y - legless_y >= DROP_MIN,
		"legless body drops %.2fm (standing %.2fm to %.2fm)" % [standing_y - legless_y, standing_y, legless_y])

	damage["leg_frame"] = saved
	pmm.refresh_slots()
	for i in 3:
		await get_tree().process_frame
	var restored_y := (mecha.get_node("Body") as Node3D).position.y
	_check(absf(restored_y - standing_y) <= RESTORE_TOLERANCE,
		"restoring the legs puts the body back on its standing rest (%.3fm vs %.3fm)" % [restored_y, standing_y])

	print("LEGLESS_BODY_DROP_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
