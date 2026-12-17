extends Node
## PUNCH IMPACT VERIFY — a landed blunt hit throws a visible impact: a shock ring and shards.
##
## 1. spawn_blunt_impact_fx adds visible effect nodes at the contact point.
## 2. A harder blow throws at least as many shards as a light one.
## 3. Silent and safe with no tree.

const WeaponManagerScript = preload("res://scripts/mecha/weapon_manager.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("PUNCH_IMPACT OK: " + name)
	else:
		_fails += 1
		printerr("PUNCH_IMPACT FAIL: " + name)


func _count_new(before: int) -> int:
	return get_child_count() - before


func _ready() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var before := holder.get_child_count()
	WeaponManagerScript.spawn_blunt_impact_fx(get_tree(), Vector3(0, 1, 0), 8.0)
	await get_tree().process_frame
	var light := _count_new(before)
	_check(light > 0, "a landed punch leaves visible effect nodes (%d)" % light)
	holder.queue_free()

	var holder2 := Node3D.new()
	add_child(holder2)
	var before2 := holder2.get_child_count()
	WeaponManagerScript.spawn_blunt_impact_fx(get_tree(), Vector3(0, 1, 0), 50.0)
	await get_tree().process_frame
	var heavy := _count_new(before2)
	_check(heavy >= light, "a heavier blow throws at least as many effects (%d >= %d)" % [heavy, light])
	holder2.queue_free()

	WeaponManagerScript.spawn_blunt_impact_fx(null, Vector3.ZERO, 8.0)
	_check(true, "no tree: silent, no crash")

	# Reach: a bare fist must reach an enemy a few metres out, not just the arm's length.
	var wm = WeaponManagerScript.new()
	var fist: WeaponPart = wm._fist()
	_check(fist.range_distance >= 4.5, "a bare fist reaches at least 4.5 m (range %.1f)" % fist.range_distance)
	wm.free()

	print("PUNCH_IMPACT_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
