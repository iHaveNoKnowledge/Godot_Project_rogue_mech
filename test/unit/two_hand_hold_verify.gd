extends Node3D
## TWO-HAND HOLD VERIFY — both fists stay on a long gun (TwoHandHold), measured on the posed nodes.
##  1. solve_arm reaches a reachable wrist, bends toward its pole, and stops short of a locked elbow.
##  2. Every stock gun: carried, aimed, while raising and lowering, under recoil and while running, the support
##     fist is on the fore-end and the trigger fist on the grip; an aimed barrel points along the aim.
##  3. The support palm faces the gun, right- and left-handed.
##  4. The hold lets go for an occupied off hand and a kneel, and puts the hands and the mount back.
##  5. The legs and the head are the same with the hold on and off.

const EPS := 0.02
const GUNS := ["railgun", "minigun", "machine_gun", "m12_hornet", "m12a1_hornet", "beam_rifle", "beam_sniper"]
const DT := 1.0 / 60.0

var _checks := 0
var _fails := 0
var mecha: CharacterBody3D
var anim: Node
var wm: Node
var combat: Node


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("TWO_HAND OK: " + msg)
	else:
		_fails += 1
		printerr("TWO_HAND FAIL: " + msg)


func _ready() -> void:
	_test_solver()
	await _build()
	for g in GUNS:
		_test_gun(g, "right")
	_test_gun("m12a1_hornet", "left")
	_test_run()
	_test_release()
	_test_isolation()
	print("TWO_HAND_HOLD_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	print("ALL_TWO_HAND_HOLD_TESTS_PASSED" if _fails == 0 else "TWO_HAND_HOLD_TESTS_FAILED")
	get_tree().quit(0 if _fails == 0 else 1)


func _test_solver() -> void:
	var sh := Vector3(1.4, 5.3, 0.0)
	var pole := Vector3(0.5, -1.0, 0.3)
	for target in [Vector3(0.6, 4.6, -1.0), Vector3(1.4, 5.3, -1.9), Vector3(-0.2, 4.0, -0.6)]:
		var s := TwoHandHold.solve_arm(sh, target, 1.05, 1.13, pole)
		var u: Basis = s["upper"]
		var elbow := sh + u * Vector3(0, -1.05, 0)
		var wrist := elbow + u * Basis(Vector3.RIGHT, s["flex"]) * Vector3(0, -1.13, 0)
		_check(wrist.distance_to(target) < 0.001 and is_equal_approx(u.determinant(), 1.0), "solver reaches %s" % target)
		var mid: Vector3 = sh + (target - sh) * 0.5
		_check((elbow - mid).dot(pole) > 0.0, "elbow bends toward its pole for %s" % target)
	var far := TwoHandHold.solve_arm(sh, sh + Vector3(0, 0, -9), 1.05, 1.13, pole)
	_check(float(far["flex"]) > 0.05, "an out-of-reach target does not lock the elbow")


func _build() -> void:
	mecha = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().physics_frame
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var section := "leg_left" if slot == "leg" else String(slot)
		var frame: Dictionary = GlobalData.get_frame_catalog_entry("frame_%s_01" % section).duplicate()
		frame["equipped"] = true
		loadout[slot] = {"frame": frame, "armor": {}}
	mecha.get_node("PartMeshManager").refresh_from_loadout(loadout)
	wm = Node3D.new()
	wm.set_script(load("res://scripts/mecha/weapon_manager.gd"))
	wm.name = "WeaponManager"
	mecha.add_child(wm)
	await get_tree().physics_frame
	anim = mecha.get_node("MechaAnimation")
	combat = mecha.get_node("MechaCombat")
	mecha.process_mode = Node.PROCESS_MODE_DISABLED  # stepped by hand below
	anim.set_kneeling(false)
	_check(FrameHandPose.find_hand(mecha.get_node("ArmLeft/ForearmLeft")) != null, "the Standard frame draws its own hand")


func _equip(gun: String, hand: String) -> void:
	wm.left_hand = null
	wm.right_hand = null
	# Any gun can be too heavy for some arm: the load is raised so this one is, whatever the stock numbers.
	var part: WeaponPart = load("res://resources/mech/stock/weapon_%s.tres" % gun).duplicate()
	part.arm_load = 999.0
	wm.set(hand + "_hand", part)
	wm._update_weapon_visuals()


func _aim(pitch_deg: float) -> void:
	var o := (mecha.get_node("ArmRight") as Node3D).global_position
	combat.current_aim_point = o + mecha.global_basis.orthonormalized() * Basis(Vector3.RIGHT, deg_to_rad(pitch_deg)) * Vector3(0, 0, -400)


func _to_mech(p: Vector3) -> Vector3:
	return mecha.global_transform.affine_inverse() * p


## The middle of the closed fist as drawn (mech space): the hand's joint plus the turned palm.
func _fist(hand: String) -> Vector3:
	var fore := mecha.get_node("Arm%s/Forearm%s" % [hand.capitalize(), hand.capitalize()]) as Node3D
	var model := FrameHandPose.find_hand(fore)
	var rest: Basis = model.get_meta(&"two_hand_rest", model.basis)
	var turn := (model.basis * rest.inverse()).orthonormalized()
	var palm := FrameVariantResolver.hand_mount_local_for(mecha) - TwoHandHold._wrist(fore)
	return _to_mech(fore.global_transform * (TwoHandHold._wrist(fore) + turn * palm))


func _mount(hand: String) -> Node3D:
	return mecha.get_node("Arm%s/Forearm%s/WeaponMesh_%s" % [hand.capitalize(), hand.capitalize(), hand])


## Largest distance of the two fists from the gun as drawn: the trigger fist from the grip, the support fist
## from the fore-end line (grip side of the fore-grip point; it may slide back along the gun).
func _gap(hand: String) -> float:
	var other := "left" if hand == "right" else "right"
	var mt := mecha.global_transform.affine_inverse() * _mount(hand).global_transform
	var gun := mt.basis.orthonormalized()
	var fg := TwoHandHold._fore_grip(_mount(hand))
	var rel := gun.inverse() * (_fist(other) - mt.origin)
	var on_line := Vector2(rel.x - fg.x, rel.y - fg.y).length()
	if rel.z < fg.z - EPS or rel.z > -0.3:
		on_line += 1.0
	return maxf(on_line, _fist(hand).distance_to(mt.origin))


func _run(n: int, hand: String) -> float:
	var worst := 0.0
	for i in n:
		anim._physics_process(DT)
		worst = maxf(worst, _gap(hand))
	return worst


func _settle(n: int = 90) -> void:
	for i in n:
		anim._physics_process(DT)


func _test_gun(gun: String, hand: String) -> void:
	_equip(gun, hand)
	combat.is_aiming = false
	_aim(0.0)
	_settle()
	_check(anim._two_hand.weight >= 1.0 and anim._two_hand.side == hand, "%s (%s) is held by both hands" % [gun, hand])
	_check(_run(10, hand) < EPS, "%s (%s) carried: both fists on the gun (%.3f)" % [gun, hand, _run(1, hand)])
	combat.is_aiming = true
	var up := _run(60, hand)
	_check(up < EPS, "%s (%s) raising: the fists never leave the gun (%.3f)" % [gun, hand, up])
	for pitch in [0.0, 25.0, -20.0]:
		_aim(pitch)
		var g := _run(3, hand)
		var fwd := (mecha.global_basis.inverse() * _mount(hand).global_basis * Vector3.FORWARD).normalized()
		var off := rad_to_deg(fwd.angle_to(Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Vector3.FORWARD))
		_check(g < EPS and off < 1.0, "%s (%s) aimed at %d deg: on the gun (%.3f), barrel %.2f deg off" % [gun, hand, pitch, g, off])
	_aim(0.0)
	anim.play_recoil()
	_check(_run(20, hand) < EPS, "%s (%s) recoil keeps the fists on the gun" % [gun, hand])
	var sup: Basis = anim._two_hand.last["hand_s"]
	var gb: Basis = anim._two_hand.last["gun"]
	_check((sup * Vector3.FORWARD).dot(gb * Vector3.UP) > 0.3, "%s (%s) the support palm faces up to the gun" % [gun, hand])
	combat.is_aiming = false
	_check(_run(60, hand) < EPS, "%s (%s) lowering: the fists never leave the gun" % [gun, hand])


func _test_run() -> void:
	_equip("m12a1_hornet", "right")
	_settle()
	for i in 90:
		anim._walk.is_moving = true
		mecha.velocity = Vector3(0, 0, -10.0)
		anim._physics_process(DT)
	_check(_run(60, "right") < EPS, "running keeps both fists on the gun")
	mecha.velocity = Vector3.ZERO


func _test_release() -> void:
	_equip("m12a1_hornet", "right")
	_settle()
	var mount := _mount("right")
	var hand := FrameHandPose.find_hand(mecha.get_node("ArmLeft/ForearmLeft"))
	var rest: Basis = hand.get_meta(&"two_hand_rest")
	wm.left_hand = load("res://resources/mech/stock/weapon_heat_blade.tres")
	wm._update_weapon_visuals()
	mount = _mount("right")
	_settle()
	_check(anim._two_hand.weight == 0.0, "an occupied off hand ends the hold")
	_check(mount.position.is_equal_approx(FrameVariantResolver.hand_mount_local_for(mecha)) and absf(mount.rotation_degrees.x + 80.0) < 0.01,
		"the gun is back where WeaponVisualFactory mounts it")
	_check(hand.basis.is_equal_approx(rest), "the support hand is back at its rest")
	_check(is_zero_approx((mecha.get_node("Body") as Node3D).rotation.y), "the torso is square again")
	_equip("m12a1_hornet", "right")
	_settle()
	anim.set_kneeling(true)
	_settle()
	_check(anim._two_hand.weight == 0.0, "a kneeling mech lets go")
	anim.set_kneeling(false)
	_equip("m12a1_hornet", "right")
	wm.right_hand = load("res://resources/mech/stock/weapon_heat_blade.tres")
	wm._update_weapon_visuals()
	_settle()
	_check(anim._two_hand.weight == 0.0, "a blade is not held by this layer")


func _test_isolation() -> void:
	var poses := []
	for on in [false, true]:
		anim.two_hand_hold_enabled = on
		_equip("railgun", "right")
		_settle(200)
		var p := {}
		for path in ["Head", "LegLeft", "LegRight", "LegLeft/ShinLeft", "LegRight/ShinRight"]:
			p[path] = (mecha.get_node(path) as Node3D).basis
		poses.append(p)
	var same := true
	for path in poses[0]:
		same = same and (poses[0][path] as Basis).is_equal_approx(poses[1][path])
	_check(same, "legs and head are the same with the hold on and off")
