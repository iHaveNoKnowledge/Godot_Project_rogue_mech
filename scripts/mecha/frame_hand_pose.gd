class_name FrameHandPose
extends RefCounted
## The fingers of a frame model's own hand (the Standard frame: tools/frames/standard_hand.py, the owner's hand-made
## hand). The hand is FrameMesh/hand_L or hand_R under a forearm pivot; each finger (index, middle, ring, pinky,
## thumb) has two joints, hand_<finger>_1_<side> and its child hand_<finger>_2_<side>. A finger's curl goes from 0
## (open, the model's rest pose) to 1 (the fist): each of its joints turns about its local X by curl * fist_deg, the
## reference's fist angle that the model carries in the joint's glTF extras.
##
## The hand closes on what it holds. The grip state is the hand's weapon mount (Forearm*/WeaponMesh_<hand>):
## WeaponVisualFactory.mount_hand marks it (GRIP_META) and calls sync_grip; PartMeshManager calls sync_grip when it
## builds a model hand under a forearm that already holds something. A bare-fist punch closes the hand for the swing
## (clench, WeaponManager._melee_attack). Frames without a model hand (the procedural ManipulatorHand) are untouched.

const FINGERS: Array[String] = ["index", "middle", "ring", "pinky", "thumb"]
## When a model has no extras: the reference's fist (first joint, second joint), degrees.
const FALLBACK_FIST_DEG := {"index": [50.0, 60.0], "middle": [50.0, 60.0], "ring": [50.0, 60.0], "pinky": [50.0, 60.0], "thumb": [35.0, 45.0]}
## On a hand weapon mount: true when the hand grips what is mounted (a forearm-mounted weapon leaves it free).
const GRIP_META := &"hand_grips"
const MOUNT_PREFIX := "WeaponMesh_"
const CLENCH_SECONDS := 0.6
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


## A finger joint (k 1 or 2) of a model hand, or null.
static func joint(hand: Node3D, finger: String, k: int) -> Node3D:
	var side := _side(hand)
	var j1 := hand.get_node_or_null("hand_%s_1_%s" % [finger, side]) as Node3D
	if k == 1 or j1 == null:
		return j1
	return j1.get_node_or_null("hand_%s_2_%s" % [finger, side]) as Node3D


## The joint's fist angle in degrees: the model's extras (fist_deg), else the reference's numbers.
static func fist_deg(j: Node3D) -> float:
	var ex = j.get_meta("extras", null)
	if ex is Dictionary and (ex as Dictionary).has("fist_deg"):
		return float((ex as Dictionary)["fist_deg"])
	var parts := String(j.name).split("_")  # hand_<finger>_<k>_<side>
	if parts.size() == 4 and FALLBACK_FIST_DEG.has(parts[1]):
		return float(FALLBACK_FIST_DEG[parts[1]][clampi(int(parts[2]) - 1, 0, 1)])
	return 0.0


## Curls one finger of a model hand (0 open .. 1 fist). False when the hand has no such finger.
static func set_finger_curl(hand: Node3D, finger: String, curl: float) -> bool:
	if hand == null:
		return false
	curl = clampf(curl, 0.0, 1.0)
	var joints := [joint(hand, finger, 1), joint(hand, finger, 2)]
	if joints[0] == null or joints[1] == null:
		return false
	for j: Node3D in joints:
		if not j.has_meta(_REST_META):
			j.set_meta(_REST_META, j.basis)
		j.basis = (j.get_meta(_REST_META) as Basis) * Basis(Vector3.RIGHT, deg_to_rad(fist_deg(j) * curl))
	var curls: Dictionary = hand.get_meta(_CURL_META, {})
	curls[finger] = curl
	hand.set_meta(_CURL_META, curls)
	return true


## Curls every finger of the model hand of `node` (a forearm pivot, its FrameMesh or the hand). False when it has none.
static func set_curl(node: Node, curl: float) -> bool:
	var hand := find_hand(node)
	if hand == null:
		return false
	var ok := true
	for f in FINGERS:
		ok = set_finger_curl(hand, f, curl) and ok
	return ok


## A finger's curl (0 open .. 1 fist); 0 when there is no model hand.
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


## Closes the forearm's model hand when it holds something, opens it otherwise.
static func sync_grip(forearm: Node) -> void:
	set_curl(forearm, 1.0 if holds_item(forearm) else 0.0)


## A bare-fist punch: closes the hand now and gives it back its grip state after `seconds`.
static func clench(forearm: Node, seconds: float = CLENCH_SECONDS) -> void:
	if not set_curl(forearm, 1.0) or not forearm.is_inside_tree():
		return
	var id := forearm.get_instance_id()
	forearm.get_tree().create_timer(seconds).timeout.connect(func() -> void:
		var f := instance_from_id(id)
		if f is Node and is_instance_valid(f):
			sync_grip(f as Node)
	, CONNECT_ONE_SHOT)
