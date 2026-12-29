class_name TwoHandHold
extends RefCounted
## TWO-HAND HOLD: both fists really on one long gun.
##
## The gun is placed first (carried across the chest, or shouldered on the aim line) and the arms are
## solved to it afterwards, so neither hand can leave the gun while it moves, sways or recoils:
##   gun transform -> trigger fist and fore-end fist -> wrists -> two-bone IK per arm.
##
## Runs last on the arms (MechaAnimation._animate_pose, after the limbs hang on their sockets) and only
## writes arm, forearm, model hand, the gun's mount and a torso turn. begin_frame() takes all of that back
## before the base pose runs, so locomotion, aiming and melee never see this layer's angles.
## Presentation only: which weapon takes two hands is WeaponPart.requires_two_hand (weight against arm power).

const BLEND_SPEED := 5.0       # hold weight per second
const READY_SPEED := 5.5       # carry <-> aim, per second
## The shoulders are 2.84 apart and an arm is 2.56 long, so a gun in front of the right shoulder is out of
## the left hand's reach. The torso turns to bring the support shoulder forward.
const TORSO_YAW_AIM := 30.0
const TORSO_YAW_CARRY := 6.0
## Trigger fist from the middle of the two shoulders (mech units, right-handed; x mirrors for the left).
const AIM_GRIP := Vector3(0.52, -0.62, -0.98)
const CARRY_GRIP := Vector3(0.98, -1.42, -0.80)
## Gun angles when carried: across the chest, muzzle a little low.
const CARRY_YAW := 52.0
const CARRY_PITCH := -10.0
const CARRY_ROLL := 8.0
const RECOIL_PUSH := 0.75      # metres back per unit of MechaAnimation.current_recoil
const RECOIL_CLIMB := 14.0     # degrees of muzzle climb per unit
## Where the support palm goes on a model without a "ForeGrip" marker: this far from grip to muzzle, on
## the underside of the gun there.
const FORE_SHARE := 0.52
const FORE_WINDOW := 0.16      # the underside is read over this much of the gun, each way
const PALM_SINK := 0.02        # the fist's middle sits this far above the underside
const SUPPORT_CURL := 0.62     # a fore-end is thicker than a pistol grip
const MIN_FORE := 0.42         # keeps the two fists apart on a short gun (weapon units)
const REACH := 0.985           # never lock the elbow fully straight
const GRIP_TILT := -80.0       # WeaponVisualFactory's gun-to-forearm tilt: a level gun in a hanging fist

const _REST := &"two_hand_rest"
const _WRITTEN := &"two_hand_written"
const _FORE := &"two_hand_fore_grip"

var weight := 0.0
var ready_w := 0.0             # 0 carried .. 1 on the aim line
var side := ""                 # hand on the trigger
var last := {}                 # solved points of the last frame, mech space (tests and previews)

var _base := {}                # Node3D -> Basis the base pose wrote
var _yaw := 0.0


# --- math (no nodes) ------------------------------------------------------------------------------

## Two-bone arm. `pole` is where the elbow points. Returns {upper: Basis, flex: float, wrist: Vector3}:
## the upper arm's basis (arm hangs along -Y, elbow hinge on X), the elbow's rotation.x and the wrist reached.
static func solve_arm(shoulder: Vector3, wrist: Vector3, l1: float, l2: float, pole: Vector3) -> Dictionary:
	var to := wrist - shoulder
	var dist := clampf(to.length(), absf(l1 - l2) + 0.02, (l1 + l2) * REACH)
	var d := to.normalized() if to.length() > 0.0001 else Vector3.DOWN
	var p := (pole - d * pole.dot(d))
	p = p.normalized() if p.length() > 0.001 else d.cross(Vector3.RIGHT).normalized()
	var a := acos(clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0))
	var inner := acos(clampf((l1 * l1 + l2 * l2 - dist * dist) / (2.0 * l1 * l2), -1.0, 1.0))
	var u := d * cos(a) + p * sin(a)
	var x := p.cross(d).normalized()
	return {"upper": Basis(x, -u, x.cross(-u)), "flex": PI - inner, "wrist": shoulder + d * dist}


## The support hand's basis: the fist's tunnel (hand X) along the barrel, the wrist on the elbow's side and
## the palm (hand -Z, where the fingers curl) up under the gun.
static func support_hand_basis(gun: Basis, from_elbow: Vector3) -> Basis:
	var axis := (gun * Vector3.FORWARD).normalized()
	var up := (gun * Vector3.UP).normalized()
	var fingers := from_elbow - axis * from_elbow.dot(axis)
	fingers = fingers.normalized() if fingers.length() > 0.05 else up
	var x := axis if axis.cross(fingers).dot(up) >= 0.0 else -axis
	return Basis(x, -fingers, x.cross(-fingers))


## Distance along the ray (origin, unit dir) of the farthest point within `r` of `c`, at most `want`.
static func slide_into_reach(origin: Vector3, dir: Vector3, want: float, c: Vector3, r: float) -> float:
	var oc := origin - c
	var b := oc.dot(dir)
	var disc := b * b - (oc.length_squared() - r * r)
	if disc <= 0.0:
		return clampf(-b, 0.0, want)
	return clampf(-b + sqrt(disc), 0.0, want)


static func gun_basis(yaw_deg: float, pitch_deg: float, roll_deg: float, mirror: float) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg * mirror), deg_to_rad(roll_deg * mirror)))


# --- frame ----------------------------------------------------------------------------------------

## Before the base pose: give the joints back the angles the base pose left.
func begin_frame() -> void:
	for n in _base:
		if is_instance_valid(n):
			(n as Node3D).basis = _base[n]
	_base.clear()


## After the limbs hang on their sockets. `want_side` is the trigger hand or "" to let go; `attach` hangs
## the limbs on the sockets again once the torso has turned.
func apply(mecha: Node3D, delta: float, want_side: String, aiming: bool, aim_pitch_deg: float, recoil: float, attach: Callable) -> void:
	if want_side != "" and side != want_side and weight <= 0.001:
		side = want_side
	var on := want_side != "" and want_side == side
	weight = move_toward(weight, 1.0 if on else 0.0, BLEND_SPEED * delta)
	ready_w = move_toward(ready_w, 1.0 if aiming and on else 0.0, READY_SPEED * delta)
	last = {}
	if side == "":
		return
	if weight <= 0.001:
		_release(mecha)
		return
	_solve(mecha, smoothstep(0.0, 1.0, weight), smoothstep(0.0, 1.0, ready_w), aim_pitch_deg, recoil, attach)


func _solve(mecha: Node3D, w: float, r: float, aim_pitch_deg: float, recoil: float, attach: Callable) -> void:
	var trig := "Right" if side == "right" else "Left"
	var supp := "Left" if side == "right" else "Right"
	var m := 1.0 if side == "right" else -1.0
	var body := mecha.get_node_or_null("Body") as Node3D
	var arm_t := mecha.get_node_or_null("Arm" + trig) as Node3D
	var arm_s := mecha.get_node_or_null("Arm" + supp) as Node3D
	var fore_t := mecha.get_node_or_null("Arm%s/Forearm%s" % [trig, trig]) as Node3D
	var fore_s := mecha.get_node_or_null("Arm%s/Forearm%s" % [supp, supp]) as Node3D
	if body == null or arm_t == null or arm_s == null or fore_t == null or fore_s == null:
		return
	var mount := fore_t.get_node_or_null(FrameHandPose.MOUNT_PREFIX + side) as Node3D
	if mount == null or mount.is_queued_for_deletion():
		return

	for n in [body, arm_t, arm_s, fore_t, fore_s]:
		_base[n] = (n as Node3D).basis
	body.basis = Basis(Vector3.UP, deg_to_rad(-lerpf(TORSO_YAW_CARRY, TORSO_YAW_AIM, r) * m * w)) * body.basis
	attach.call()

	# 1. The gun.
	var mid := (arm_t.position + arm_s.position) * 0.5
	var carry := gun_basis(CARRY_YAW, CARRY_PITCH, CARRY_ROLL, m)
	var aim := gun_basis(0.0, aim_pitch_deg, 0.0, m)
	var gun := Basis(carry.get_rotation_quaternion().slerp(aim.get_rotation_quaternion(), r))
	gun = gun * Basis(Vector3.RIGHT, deg_to_rad(RECOIL_CLIMB * recoil))
	var side_v := Vector3(m, 1.0, 1.0)
	var pitch := Basis(Vector3.RIGHT, deg_to_rad(aim_pitch_deg * 0.6) * r)  # the hold rises with the aim
	var grip := mid + pitch * ((CARRY_GRIP * side_v).lerp(AIM_GRIP * side_v, r))
	grip += gun * Vector3(0.0, 0.0, RECOIL_PUSH * recoil)

	# 2. The support hand on the fore-end. It slides back along the gun when that is out of reach, and when
	#    no part of the gun is in reach the gun itself is pulled in.
	var fist := FrameVariantResolver.hand_mount_local_for(mecha)
	var l1 := absf(fore_t.position.y)
	var wrist_s := _wrist(fore_s)
	var l2_s := absf(wrist_s.y)
	var fg := _fore_grip(mount)
	var gun_fwd := (gun * Vector3.FORWARD).normalized()
	var palm := fist - wrist_s
	var pole_s := Vector3(-0.75 * m, -1.0, 0.15)
	var hand_s := support_hand_basis(gun, Vector3(0.4 * m, 0.55, -0.4))
	var along := -fg.z
	var sol_s := {}
	# The hand turns with the forearm and the wrist moves with the hand; the last pass solves the arm for the
	# hand that is drawn, so the fist is exactly on the gun.
	for i in 5:
		if i > 0:
			var fore_dir: Vector3 = (sol_s["upper"] as Basis) * Basis(Vector3.RIGHT, float(sol_s["flex"])) * Vector3.DOWN
			hand_s = support_hand_basis(gun, fore_dir)
		var from := grip + gun * Vector3(fg.x, fg.y, 0.0) - hand_s * palm
		var reach := (l1 + l2_s) * REACH
		along = slide_into_reach(from, gun_fwd, -fg.z, arm_s.position, reach)
		var wrist := from + gun_fwd * along
		var gap := wrist - arm_s.position
		if gap.length() > reach:
			var pull := gap.normalized() * (reach - gap.length())
			grip += pull
			wrist += pull
		sol_s = solve_arm(arm_s.position, wrist, l1, l2_s, pole_s)

	# 3. The trigger hand carries the gun as WeaponVisualFactory mounts it.
	var hand_t := gun * Basis(Vector3.RIGHT, deg_to_rad(-GRIP_TILT))
	var wrist_t := _wrist(fore_t)
	var pole_t := Vector3(0.55 * m, -1.0, 0.35)
	var sol_t := solve_arm(arm_t.position, grip - hand_t * (fist - wrist_t), l1, absf(wrist_t.y), pole_t)

	# 4. Write, blended over the base pose.
	_write_arm(arm_t, fore_t, sol_t, w)
	_write_arm(arm_s, fore_s, sol_s, w)
	_write_hand(fore_t, hand_t, arm_t, w)
	_write_hand(fore_s, hand_s, arm_s, w)
	FrameHandPose.close_fist(fore_s, w, SUPPORT_CURL)
	_write_mount(mecha, mount, grip, gun, w)
	last = {"grip": grip, "fore": grip + gun * Vector3(fg.x, fg.y, -along), "along": along, "gun": gun,
		"hand_s": hand_s, "wrist_t": sol_t["wrist"], "wrist_s": sol_s["wrist"], "palm": palm}


func _write_arm(arm: Node3D, fore: Node3D, sol: Dictionary, w: float) -> void:
	arm.basis = Basis(arm.basis.get_rotation_quaternion().slerp((sol["upper"] as Basis).get_rotation_quaternion(), w))
	var bent := Quaternion(Vector3.RIGHT, float(sol["flex"]))
	fore.basis = Basis(fore.basis.get_rotation_quaternion().slerp(bent, w))


## Turns the model hand at its wrist (frames without one keep their fixed hand).
func _write_hand(fore: Node3D, want: Basis, arm: Node3D, w: float) -> void:
	var hand := FrameHandPose.find_hand(fore)
	if hand == null:
		return
	if not hand.has_meta(_REST):
		hand.set_meta(_REST, hand.basis)
	var local := (arm.basis * fore.basis).inverse() * want
	var turn := Basis(Quaternion.IDENTITY.slerp(local.get_rotation_quaternion(), w))
	hand.basis = turn * (hand.get_meta(_REST) as Basis)


func _write_mount(mecha: Node3D, mount: Node3D, grip: Vector3, gun: Basis, w: float) -> void:
	# A mount that is not where this layer left it was placed anew by WeaponVisualFactory.
	if not mount.has_meta(_WRITTEN) or not mount.transform.is_equal_approx(mount.get_meta(_WRITTEN)):
		mount.set_meta(_REST, mount.transform)
	var rest: Transform3D = mount.get_meta(_REST)
	var k := rest.basis.get_scale()
	var fore := mount.get_parent() as Node3D
	var to_fore := (mecha.global_transform.affine_inverse() * fore.global_transform).affine_inverse()
	var want := Transform3D((to_fore.basis * gun).orthonormalized(), to_fore * grip)
	var q := rest.basis.get_rotation_quaternion().slerp(want.basis.get_rotation_quaternion(), w)
	mount.transform = Transform3D(Basis(q).scaled_local(k), rest.origin.lerp(want.origin, w))
	mount.set_meta(_WRITTEN, mount.transform)


## Lets go: the hands and the gun's mount go back to what they were.
func _release(mecha: Node3D) -> void:
	for s in ["Left", "Right"]:
		var fore := mecha.get_node_or_null("Arm%s/Forearm%s" % [s, s]) as Node3D
		if fore == null:
			continue
		var hand := FrameHandPose.find_hand(fore)
		if hand != null and hand.has_meta(_REST):
			hand.basis = hand.get_meta(_REST)
			hand.remove_meta(_REST)
			FrameHandPose.sync_grip(fore)
		var mount := fore.get_node_or_null(FrameHandPose.MOUNT_PREFIX + s.to_lower()) as Node3D
		if mount != null and mount.has_meta(_WRITTEN):
			if mount.transform.is_equal_approx(mount.get_meta(_WRITTEN)):
				mount.transform = mount.get_meta(_REST)
			mount.remove_meta(_WRITTEN)
			mount.remove_meta(_REST)
	side = ""


## The wrist in forearm space: the model hand's joint, or the fist itself on a frame with a fixed hand.
static func _wrist(fore: Node3D) -> Vector3:
	var hand := FrameHandPose.find_hand(fore)
	if hand == null:
		var mecha := fore.get_parent().get_parent()
		return FrameVariantResolver.hand_mount_local_for(mecha)
	var p := hand.position
	var holder := hand.get_parent() as Node3D
	return holder.transform * p if holder != fore else p


## The fore-end on the mounted gun, from the grip, in mech units along the gun's own axes: a "ForeGrip"
## marker in the weapon scene, else the underside a share of the way to the muzzle. Read once per model.
static func _fore_grip(mount: Node3D) -> Vector3:
	var model: Node = null
	for c in mount.get_children():
		if not c.is_queued_for_deletion():
			model = c
	if model == null:
		return Vector3.ZERO
	if not model.has_meta(_FORE):
		model.set_meta(_FORE, _read_fore_grip(mount, model))
	return (model.get_meta(_FORE) as Vector3) * mount.transform.basis.get_scale().x


static func _read_fore_grip(mount: Node3D, model: Node) -> Vector3:
	var marker := model.find_child("ForeGrip", true, false) as Node3D
	if marker != null:
		return _to_mount(mount, marker).origin
	var muzzle := WeaponVisualFactory.find_muzzle_node(model)
	if muzzle == null:
		return Vector3.ZERO
	var tip := _to_mount(mount, muzzle).origin
	var z := maxf(minf(tip.z * FORE_SHARE, -MIN_FORE), tip.z)
	var low := INF
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var box := _to_mount(mount, mi) * mi.get_aabb()
		if box.position.z <= z + FORE_WINDOW and box.end.z >= z - FORE_WINDOW:
			low = minf(low, box.position.y)
	return Vector3(tip.x, (low if low < INF else tip.y) + PALM_SINK, z)


static func _to_mount(mount: Node3D, node: Node3D) -> Transform3D:
	var t := node.transform
	var n := node.get_parent() as Node3D
	while n != null and n != mount:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t

