extends Node
## LEGS DECOUPLED GATE VERIFY — which mechs get decoupled lower-body facing.
##  1. Default (no flags) stays coupled.
##  2. Enemy opt-in turns it on for an enemy dummy.
##  3. Player-driven MechaController turns it on.
##  4. AI-driven MechaController (decoupled_legs default true, not player-driven)
##     stays coupled, so AI pilots are unchanged.
##  5. Enemy dummy declares enemy_legs_decoupled defaulting to false.

const MechaAnimationScript := preload("res://scripts/mecha/mecha_animation.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("LEGS_GATE OK: " + name)
	else:
		_fails += 1
		printerr("LEGS_GATE FAIL: " + name)


func _mecha_with(enemy_flag: bool, decoupled: bool, player: bool) -> CharacterBody3D:
	var s := GDScript.new()
	s.source_code = "extends Node3D\nvar enemy_legs_decoupled := false\nvar decoupled_legs := false\nvar is_player_driven := false\n"
	s.reload()
	var n := CharacterBody3D.new()
	n.set_script(s)
	n.set("enemy_legs_decoupled", enemy_flag)
	n.set("decoupled_legs", decoupled)
	n.set("is_player_driven", player)
	return n


func _gate(n: CharacterBody3D) -> bool:
	var anim = MechaAnimationScript.new()
	anim.mecha = n
	var active: bool = anim._legs_decoupled_active()
	anim.free()
	n.free()
	return active


func _ready() -> void:
	await get_tree().process_frame

	_check(_gate(_mecha_with(false, false, false)) == false, "defaults stay coupled")
	_check(_gate(_mecha_with(true, false, false)) == true, "enemy opt-in turns decoupling on")
	_check(_gate(_mecha_with(false, true, true)) == true, "player-driven controller is decoupled")
	_check(_gate(_mecha_with(false, true, false)) == false, "AI-driven controller stays coupled")

	var src := FileAccess.get_file_as_string("res://scripts/mecha/enemy_dummy.gd")
	_check(src.find("@export var enemy_legs_decoupled: bool = false") >= 0,
		"enemy dummy declares enemy_legs_decoupled defaulting to false")

	print("LEGS_GATE SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
