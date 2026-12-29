class_name FrameHandPose
extends RefCounted
## The fingers of a frame's hand (tools/frames/frame_hands.py; ADR 0016). The hand is FrameMesh/hand_L or hand_R under a
## forearm pivot; each finger (index, middle, ring, pinky, thumb) is a chain of three joints, hand_<finger>_1_<side> with
## its children _2_ and _3_. The model's rest pose is the open hand, and each joint carries two angles about its local X in
## its glTF extras: grip_deg, closed round a handle (curl 1), and fist_deg, an empty fist (owner, 2026-12-28 and 29: the
## fingertips on the palm's heel, the thumb over the middle blocks of the index and middle finger).
##
## The hand closes on what it holds, and is a fist when it holds nothing. The grip state is the hand's weapon mount
## (Forearm*/WeaponMesh_<hand>): WeaponVisualFactory.mount_hand marks it (GRIP_META) and calls sync_grip; PartMeshManager
## calls sync_grip when it builds a hand under a forearm that already holds something. A bare-fist punch closes the hand
## for the swing (clench, WeaponManager._melee_attack).

const FINGERS: Array[String] = ["index", "middle", "ring", "pinky", "thumb"]
const JOINTS := 3
## On a hand weapon mount: true when the hand grips what is mounted (a forearm-mounted weapon leaves it free).
const GRIP_META := &"hand_grips"
const MOUNT_PREFIX := "WeaponMesh_"
const CLENCH_SECONDS := 0.6
const _FIST_META := &"frame_hand_fist"
const _REST_META := &"frame_hand_rest"
const _CURL_META := &"frame_hand_curl"


## The model hand of a forearm pivot (or of its FrameMesh, or the hand itself); null when it draws none.
static func find_hand(node: Node) -> Node3D:
	if node == null:
		return null
	if _is_hand(node):
		return node as Node3D
	for holder in [node, node.get_node_or_null("FrameMesh")]:
		if holder == null:
			continue
		for c in (holder as Node).get_children():
			if _is_hand(c):
				return c as Node3D
	return null


static func _is_hand(n: Node) -> bool:
	return n is Node3D and (String(n.name) == "hand_L" or String(n.name) == "hand_R")


static func _side(hand: Node3D) -> String:
	return String(hand.name).substr(5)


## A finger joint (k 1 to JOINTS) of a model hand, or null.
static func joint(hand: Node3D, finger: String, k: int) -> Node3D:
	var j := hand
	for i in range(1, k + 1):
		if j == null:
			return null
		j = j.get_node_or_null("hand_%s_%d_%s" % [finger, i, _side(hand)]) as Node3D
	return j


## One of a joint's angles, degrees: "grip_deg" or "fist_deg".
static func angle(j: Node3D, key: String) -> float:
	return float((j.get_meta("extras", {}) as Dictionary).get(key, 0.0))


## Curls one finger of a model hand (0 open .. 1 round a handle). False when the hand has no such finger.
static func set_finger_curl(hand: Node3D, finger: String, curl: float) -> bool:
	if hand == null:
		return false
	curl = clampf(curl, 0.0, 1.0)
	if not _bend(hand, finger, 0.0, curl):
		return false
	hand.set_meta(_FIST_META, false)
	var curls: Dictionary = hand.get_meta(_CURL_META, {})
	curls[finger] = curl
	hand.set_meta(_CURL_META, curls)
	return true


## Bends a finger's joints between its fist (`fist` 1) and `curl` of its grip (`fist` 0).
static func _bend(hand: Node3D, finger: String, fist: float, curl: float) -> bool:
	if joint(hand, finger, JOINTS) == null:
		return false
	for k in range(1, JOINTS + 1):
		var j := joint(hand, finger, k)
		if not j.has_meta(_REST_META):
			j.set_meta(_REST_META, j.basis)
		var deg := lerpf(angle(j, "grip_deg") * curl, angle(j, "fist_deg"), fist)
		j.basis = (j.get_meta(_REST_META) as Basis) * Basis(Vector3.RIGHT, deg_to_rad(deg))
	return true


## Closes the model hand of `node` to a fist. `loosen` above 0 opens it that far (0..1) toward `curl` of its grip: an empty
## hand reaching for a gun's fore-end (TwoHandHold). False when it has no model hand.
static func close_fist(node: Node, loosen: float = 0.0, curl: float = 1.0) -> bool:
	var hand := find_hand(node)
	if hand == null:
		return false
	var curls := {}
	for f in FINGERS:
		_bend(hand, f, 1.0 - loosen, curl)
		curls[f] = lerpf(1.0, curl, loosen)
	hand.set_meta(_CURL_META, curls)
	hand.set_meta(_FIST_META, loosen <= 0.0)
	return true


static func is_fist(node: Node) -> bool:
	var hand := find_hand(node)
	return hand != null and bool(hand.get_meta(_FIST_META, false))


## Curls every finger of the model hand of `node` (a forearm pivot, its FrameMesh or the hand). False when it has none.
static func set_curl(node: Node, curl: float) -> bool:
	var hand := find_hand(node)
	if hand == null:
		return false
	var ok := true
	for f in FINGERS:
		ok = set_finger_curl(hand, f, curl) and ok
	return ok


## A finger's curl (0 open .. 1 round a handle); 0 when there is no model hand.
static func get_curl(node: Node, finger: String = "index") -> float:
	var hand := find_hand(node)
	if hand == null:
		return 0.0
	return float((hand.get_meta(_CURL_META, {}) as Dictionary).get(finger, 0.0))


## True when the forearm's hand mount holds something the hand grips.
static func holds_item(forearm: Node) -> bool:
	var hand := find_hand(forearm)
	if forearm == null or hand == null:
		return false
	var mount := forearm.get_node_or_null(MOUNT_PREFIX + ("left" if _side(hand) == "L" else "right"))
	if mount == null or mount.is_queued_for_deletion():
		return false
	if mount.has_meta(GRIP_META):
		return bool(mount.get_meta(GRIP_META))
	for c in mount.get_children():
		if not c.is_queued_for_deletion():
			return true
	return false


## Closes the forearm's model hand on what it holds; an empty hand is a fist.
static func sync_grip(forearm: Node) -> void:
	if holds_item(forearm):
		set_curl(forearm, 1.0)
	else:
		close_fist(forearm)


## A bare-fist punch: a fist now, whatever the hand was doing, and its grip state back after `seconds`.
static func clench(forearm: Node, seconds: float = CLENCH_SECONDS) -> void:
	if not close_fist(forearm) or not forearm.is_inside_tree():
		return
	var id := forearm.get_instance_id()
	forearm.get_tree().create_timer(seconds).timeout.connect(func() -> void:
		var f := instance_from_id(id)
		if f is Node and is_instance_valid(f):
			sync_grip(f as Node)
	, CONNECT_ONE_SHOT)
