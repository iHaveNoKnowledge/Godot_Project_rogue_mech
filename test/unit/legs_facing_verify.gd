extends Node
## LEGS FACING VERIFY — the lower body follows travel but never turns more
## than 90 deg away from the aimed upper body. Travel behind the aim is
## backward locomotion (reverse flag), not a full turn.
##  1. Eight key inputs with aim forward map to the expected leg yaw.
##  2. Legs stay within the front half for every direction.
##  3. Reverse flag is set only for travel behind the aim.
##  4. Aim rotation shifts the split without changing the result.
##  5. Smoothing converges to the target and recentres when still.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("LEGS_FACING OK: " + name)
	else:
		_fails += 1
		printerr("LEGS_FACING FAIL: " + name)


func _near(a: float, b: float) -> bool:
	return absf(wrapf(a - b, -PI, PI)) < 0.001


func _ready() -> void:
	await get_tree().process_frame

	var s2 := sqrt(0.5)
	# Aim forward (yaw 0 faces -Z). Velocity is horizontal world space.
	var cases := [
		["W", Vector3(0, 0, -1), 0.0, false],
		["A+W", Vector3(-s2, 0, -s2), PI * 0.25, false],
		["A", Vector3(-1, 0, 0), PI * 0.5, false],
		["W+D", Vector3(s2, 0, -s2), -PI * 0.25, false],
		["D", Vector3(1, 0, 0), -PI * 0.5, false],
		["S", Vector3(0, 0, 1), 0.0, true],
		["A+S", Vector3(-s2, 0, s2), -PI * 0.25, true],
		["S+D", Vector3(s2, 0, s2), PI * 0.25, true],
	]
	for c in cases:
		var parts := MechaLegsFacing.split(0.0, MechaLegsFacing.travel_yaw(c[1]))
		_check(_near(float(parts["yaw"]), float(c[2])), "%s leg yaw is %.3f" % [c[0], float(c[2])])
		_check(bool(parts["reverse"]) == bool(c[3]), "%s reverse flag is %s" % [c[0], str(c[3])])

	# Front-half invariant over a sweep of every travel direction.
	var front_ok := true
	for i in range(360):
		var t := wrapf(deg_to_rad(float(i)), -PI, PI)
		var parts := MechaLegsFacing.split(0.0, t)
		if absf(float(parts["yaw"])) > PI * 0.5 + 0.0001:
			front_ok = false
	_check(front_ok, "legs stay within 90 deg of aim for all 360 travel directions")

	# Aim turned: travel along the new aim is straight ahead, no reverse.
	var aim := 1.2
	var along := Vector3(-sin(aim), 0, -cos(aim))
	var shifted := MechaLegsFacing.split(aim, MechaLegsFacing.travel_yaw(along))
	_check(_near(float(shifted["yaw"]), 0.0) and not bool(shifted["reverse"]),
		"travel along a turned aim gives legs straight ahead")
	var behind := Vector3(sin(aim), 0, cos(aim))
	var back := MechaLegsFacing.split(aim, MechaLegsFacing.travel_yaw(behind))
	_check(bool(back["reverse"]) and _near(float(back["yaw"]), 0.0),
		"travel directly behind a turned aim is reverse with legs forward")

	# Smoothing: converges to the target while moving.
	var legs := MechaLegsFacing.new()
	for i in range(240):
		legs.step(1.0 / 60.0, 0.0, Vector3(-1, 0, 0))
	_check(_near(legs.leg_yaw, PI * 0.5) and not legs.is_reverse,
		"moving left converges legs to +90 deg, forward gait")

	# Smoothing: recentres toward aim when still.
	for i in range(480):
		legs.step(1.0 / 60.0, 0.0, Vector3.ZERO)
	_check(absf(legs.leg_yaw) < 0.01 and not legs.is_reverse,
		"standing still recentres legs to aim")

	# Reverse travel sets the flag while moving backward.
	for i in range(30):
		legs.step(1.0 / 60.0, 0.0, Vector3(0, 0, 1))
	_check(legs.is_reverse, "moving backward sets reverse flag")

	print("LEGS_FACING SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
