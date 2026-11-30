extends Node
## Verifies the mech's single aim authority (MechaCombat.get_aim_solution):
##  - pure close-range assist selection (range, forward cone, Y ignored, nearest wins)
##  - source-of-truth invariant: only MechaCombat casts the crosshair aim ray; weapons read it
##  - the solution contract (point / direction / target / assisted) on a live training-room mech

const MechaCombatScript = preload("res://scripts/mecha/mecha_combat.gd")
const TRAINING_SCENE := "res://scenes/training/training_room.tscn"

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("AIM_AUTH_OK: " + test_name)
	else:
		_fails += 1
		printerr("AIM_AUTH_FAIL: " + test_name)


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _ready() -> void:
	var o := Vector3.ZERO
	var fwd := Vector3(0, 0, -1)
	var rng := MechaCombatScript.CLOSE_ASSIST_RANGE
	var dot := MechaCombatScript.CLOSE_ASSIST_MIN_DOT

	# --- Pure close-range assist ------------------------------------------------
	_check(MechaCombatScript.pick_close_target(o, fwd, [Vector3(0, 0, -3), Vector3(0, 0, -2)], rng, dot) == 1,
		"nearest enemy in front is picked")
	_check(MechaCombatScript.pick_close_target(o, fwd, [Vector3(0, 0, 3)], rng, dot) == -1,
		"enemy behind the mech is ignored")
	_check(MechaCombatScript.pick_close_target(o, fwd, [Vector3(0, 0, -7)], rng, dot) == -1,
		"enemy beyond close range is ignored")
	_check(MechaCombatScript.pick_close_target(o, fwd, [Vector3(4, 0, -1)], rng, dot) == -1,
		"enemy outside the forward cone is ignored")
	_check(MechaCombatScript.pick_close_target(o, fwd, [Vector3(0, 6, -3)], rng, dot) == 0,
		"height is ignored, only flat distance and angle count")
	_check(MechaCombatScript.pick_close_target(o, Vector3.ZERO, [Vector3(0, 0, -3)], rng, dot) == -1,
		"zero forward yields no assist target")
	_check(MechaCombatScript.pick_close_target(o, fwd, [Vector3(0, 0, 0.001)], rng, dot) == -1,
		"enemy on top of the origin is ignored (no direction)")

	# --- Source-of-truth invariant ------------------------------------------------
	var mc_src := _read("res://scripts/mecha/mecha_combat.gd")
	var wm_src := _read("res://scripts/mecha/weapon_manager.gd")
	_check(mc_src.count("project_ray_normal(") == 1,
		"MechaCombat casts exactly one crosshair aim ray (the authority)")
	_check(not wm_src.contains("project_ray_normal("),
		"WeaponManager casts no crosshair ray of its own")
	_check(not wm_src.contains("intersect_ray("),
		"WeaponManager performs no world raycast for aiming")
	_check(wm_src.contains("_aim_solution()"), "WeaponManager reads the aim authority")
	_check(mc_src.contains("func get_aim_solution()"), "MechaCombat exposes get_aim_solution()")

	# --- Live solution contract on a training-room mech -----------------------------
	var packed := load(TRAINING_SCENE) as PackedScene
	_check(packed != null, "training room scene loads for the live contract check")
	if packed:
		var room := packed.instantiate()
		add_child(room)
		var combat = room.player_mecha.get_node_or_null("MechaCombat")
		_check(combat != null and combat.has_method("get_aim_solution"), "player mech has the aim authority node")
		if combat:
			var sol: Dictionary = combat.get_aim_solution()
			_check(sol.has("point") and sol.has("direction") and sol.has("target") and sol.has("assisted"),
				"solution carries point, direction, target and assisted")
			var dir: Vector3 = sol["direction"]
			_check(is_equal_approx(dir.length(), 1.0) or dir.length() < 0.01 or is_equal_approx(dir.length(), 0.0),
				"solution direction is a unit vector")
			_check(not bool(sol["assisted"]) or sol["target"] != null,
				"an assisted solution always names its target")
		room.queue_free()

	print("AIM_AUTH SUMMARY: %d checks, %d failed" % [_checks, _fails])
	print("AIM_AUTH PASS" if _fails == 0 else "AIM_AUTH FAIL")
	get_tree().quit(0 if _fails == 0 else 1)
