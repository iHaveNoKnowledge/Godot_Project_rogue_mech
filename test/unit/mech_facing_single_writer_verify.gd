extends Node
## MECH FACING SINGLE WRITER VERIFY — enemy AI and dummy scripts must route
## yaw through MechFacing, not repeat the atan2 convention or write rotation.y
## with lerp_angle themselves.
##  1. yaw_toward matches the forward -Z convention.
##  2. turn_toward moves a node by exactly one lerp step.
##  3. No AI state, beehave action, or dummy repeats atan2(-x, -z) or the lerp write.
##  4. MechLegsFacingScript.travel_yaw still agrees with MechFacingScript.yaw_toward.

const MechFacingScript := preload("res://scripts/mecha/mecha_facing.gd")
const MechLegsFacingScript := preload("res://scripts/mecha/mecha_legs_facing.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("FACING_WRITER OK: " + name)
	else:
		_fails += 1
		printerr("FACING_WRITER FAIL: " + name)


func _scope_files() -> Array[String]:
	var out: Array[String] = []
	for dir_path in ["res://scripts/mecha/ai/states", "res://scripts/mecha/ai/beehave/actions"]:
		var d := DirAccess.open(dir_path)
		if d == null:
			continue
		for f in d.get_files():
			if f.ends_with(".gd"):
				out.append(dir_path + "/" + f)
	for f in ["enemy_dummy.gd", "enemy_pilot.gd", "enemy_tank.gd", "ally_dummy.gd", "mecha_controller.gd", "mecha_combat.gd", "weapon_manager.gd"]:
		out.append("res://scripts/mecha/" + f)
	for f in ["war_pilot_agent.gd"]:
		out.append("res://scripts/war/" + f)
	return out


func _ready() -> void:
	await get_tree().process_frame

	_check(is_equal_approx(MechFacingScript.yaw_toward(Vector3(0, 0, -1)), 0.0), "forward -Z is yaw 0")
	_check(is_equal_approx(MechFacingScript.yaw_toward(Vector3(-1, 0, 0)), PI * 0.5), "left -X is yaw +90")
	_check(is_equal_approx(MechFacingScript.yaw_toward(Vector3(3, 5, -4)), atan2(-3.0, 4.0)),
		"only x and z are used")

	var n := Node3D.new()
	n.rotation.y = 0.0
	MechFacingScript.turn_toward(n, PI * 0.5, 0.5)
	_check(is_equal_approx(n.rotation.y, PI * 0.25), "turn_toward applies one lerp step")
	n.free()

	var offenders: Array[String] = []
	for path in _scope_files():
		var text := FileAccess.get_file_as_string(path)
		if text.find("rotation.y = lerp_angle") >= 0 or text.find("atan2(-") >= 0:
			offenders.append(path)
	_check(offenders.is_empty(), "no duplicated yaw formula or direct lerp write in scope %s" % str(offenders))

	_check(is_equal_approx(MechLegsFacingScript.travel_yaw(Vector3(-1, 0, 2)), MechFacingScript.yaw_toward(Vector3(-1, 0, 2))),
		"MechLegsFacingScript.travel_yaw agrees with MechFacing")

	print("FACING_WRITER SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
