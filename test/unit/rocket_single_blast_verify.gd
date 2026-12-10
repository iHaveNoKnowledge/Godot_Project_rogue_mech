extends Node
## ROCKET SINGLE BLAST VERIFY — a bazooka detonation is one blast, not a chain of flashes.
##
## The burning ground after a blast used to fire four delayed fire bursts (each with its own
## light and fireball), so one rocket read as a string of separate explosions. A rocket must
## light up once, at impact, and leave only its scorch and smoke behind.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("ROCKET_BLAST OK: " + name)
	else:
		_fails += 1
		printerr("ROCKET_BLAST FAIL: " + name)


func _count_lights(root: Node) -> int:
	var n := 0
	for c in root.get_children():
		if c is OmniLight3D:
			n += 1
	return n


func _ready() -> void:
	var holder := Node3D.new()
	add_child(holder)

	# Sample the flashes over the burning ground's whole life.
	EffectFactory.spawn_burning_ground(get_tree(), Vector3(0, 0, 0), 2.8, 2.5, holder, 0)
	var flashes_after_impact := 0
	var peak := 0
	for _f in range(150):
		await get_tree().physics_frame
		var lights := _count_lights(holder)
		peak = maxi(peak, lights)
		if lights > 0:
			flashes_after_impact += 1
	_check(peak <= 0, "a rocket's burning ground adds no flashes after impact (peak %d lights)" % peak)
	_check(flashes_after_impact == 0, "no delayed flash frames (%d frames with a light)" % flashes_after_impact)

	print("ROCKET_BLAST_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
