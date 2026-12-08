extends Node
## ENEMY PUNCH DAMAGE VERIFY — a punch that breaks a dummy's armor must not end the fight.
##
## Covers:
##  1. Armor breaking on a SIMPLE dummy's body does NOT mark it destroyed while frame HP remains.
##  2. Every punch on a living dummy removes HP (no silent no-op after the armor breaks).
##  3. Repeated punches eventually destroy it, after its frame HP is gone.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("ENEMY_PUNCH OK: " + name)
	else:
		_fails += 1
		printerr("ENEMY_PUNCH FAIL: " + name)


func _total(hs) -> float:
	var t := 0.0
	for s in hs.parts:
		t += float(hs.parts[s]["armor_hp"]) + float(hs.parts[s]["frame_hp"])
	return t


func _ready() -> void:
	var e: Node3D = (load("res://scenes/mecha/enemy_dummy.tscn") as PackedScene).instantiate()
	add_child(e)
	await get_tree().process_frame
	await get_tree().process_frame
	var hs = e.get_node("HealthSystem")
	var p: Vector3 = e.global_position + Vector3(0, 1.5, 0)

	var every_hit_lands := true
	var hits := 0
	var armor_broke_alive := false
	while not hs.is_destroyed and hits < 30:
		var before := _total(hs)
		e.take_damage_at_point(8.0, p, "blunt")
		hits += 1
		if _total(hs) >= before:
			every_hit_lands = false
		if float(hs.parts["body"]["armor_hp"]) <= 0.0 and not hs.is_destroyed:
			armor_broke_alive = true

	_check(armor_broke_alive, "armor breaks on the body and the dummy is still alive")
	_check(every_hit_lands, "every punch on a living dummy removes HP")
	_check(hs.is_destroyed, "repeated punches destroy the dummy (after %d hits)" % hits)
	_check(float(hs.parts["body"]["frame_hp"]) <= 0.0, "destruction waits for the frame to be gone")

	print("ENEMY_PUNCH_DAMAGE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
