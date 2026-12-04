class_name MechSocketLayout
extends RefCounted

## ---------------------------------------------------------------------------
## MECH SOCKET LAYOUT — Gunpla-style joint sockets (single authority).
##
## A mech is assembled the way a Gunpla kit is: the body carries the sockets
## the limbs plug into, and the leg unit decides how high everything stands.
##
##   ground (y = 0)
##    └─ Leg unit (Pelvis + both legs)      LEG UNIT SOCKETS, mecha-local
##         Socket_Hip_L / Socket_Hip_R      -> LegLeft / LegRight pivots
##         Socket_Waist                     -> where the body sits
##           └─ Body                        BODY SOCKETS, body-local
##                Socket_Waist              plug: lands on the leg-unit waist
##                Socket_Shoulder_L / _R    -> ArmLeft / ArmRight pivots
##                Socket_Neck               -> Head pivot
##
## Rules (enforced by test/unit/mech_socket_layout_verify):
## - Every body MUST carry all BODY_REQUIRED sockets; every leg unit MUST carry
##   all LEG_UNIT_REQUIRED sockets. A missing socket is an authoring error.
## - The legs set the height: Body = leg Socket_Waist - body Socket_Waist.
##   Nothing above the waist has a hard-coded height of its own.
## - Joints INSIDE a limb (elbow, knee, ankle) belong to that limb part and are
##   passed through unchanged (LIMB_JOINT_PATHS).
##
## Phase 1: the node tree of mecha_base.tscn is unchanged (pivots stay
## siblings under the root). Sockets produce the pivot rest positions that
## FrameVariantResolver.apply_rest writes, so the frame tables in
## FrameVariantData are derived from sockets instead of typed by hand.
## ---------------------------------------------------------------------------

const PREFIX := "Socket_"

const SHOULDER_L := "Socket_Shoulder_L"
const SHOULDER_R := "Socket_Shoulder_R"
const NECK := "Socket_Neck"
const WAIST := "Socket_Waist"
const HIP_L := "Socket_Hip_L"
const HIP_R := "Socket_Hip_R"

const BODY_REQUIRED: Array[String] = [SHOULDER_L, SHOULDER_R, NECK, WAIST]
const LEG_UNIT_REQUIRED: Array[String] = [WAIST, HIP_L, HIP_R]

## Scene paths of the socket markers in mecha_base.tscn.
const BODY_NODE := "Body"
const LEG_UNIT_NODE := "LegUnit"

## Joints internal to a limb part, in parent-before-child order.
const LIMB_JOINT_PATHS: Array[String] = [
	"ArmLeft/ForearmLeft",
	"ArmRight/ForearmRight",
	"LegLeft/ShinLeft",
	"LegRight/ShinRight",
	"LegLeft/ShinLeft/FootLeft",
	"LegRight/ShinRight/FootRight",
]

## Rest values are authored to 0.1 mm; rounding keeps derived numbers equal
## to the literals in mecha_base.tscn instead of drifting by float error.
const SNAP := 0.0001


## Required sockets that `sockets` lacks (empty when complete).
static func missing(sockets: Dictionary, required: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for s in required:
		if not sockets.has(s):
			out.append(s)
	return out


static func is_valid_body(sockets: Dictionary) -> bool:
	return missing(sockets, BODY_REQUIRED).is_empty()


static func is_valid_leg_unit(sockets: Dictionary) -> bool:
	return missing(sockets, LEG_UNIT_REQUIRED).is_empty()


## Pivot rest positions (mecha-local) for one assembled mech.
##   body_sockets:  body-local positions, origin = Body pivot.
##   leg_sockets:   mecha-local positions, origin = ground under the leg unit.
##   limb_joints:   LIMB_JOINT_PATHS -> local offsets (passed through).
## Key order matches FrameVariantData rest tables (parents before children).
## Returns {} and reports an error when either socket set is incomplete.
static func compose_rest(body_sockets: Dictionary, leg_sockets: Dictionary, limb_joints: Dictionary) -> Dictionary:
	var miss_body := missing(body_sockets, BODY_REQUIRED)
	var miss_legs := missing(leg_sockets, LEG_UNIT_REQUIRED)
	if not miss_body.is_empty() or not miss_legs.is_empty():
		push_error("MechSocketLayout: incomplete sockets (body missing %s, leg unit missing %s)" % [str(miss_body), str(miss_legs)])
		return {}
	var body: Vector3 = (leg_sockets[WAIST] as Vector3) - (body_sockets[WAIST] as Vector3)
	var rest := {
		"Head": _snap(body + (body_sockets[NECK] as Vector3)),
		"Body": _snap(body),
		"ArmLeft": _snap(body + (body_sockets[SHOULDER_L] as Vector3)),
		"ArmRight": _snap(body + (body_sockets[SHOULDER_R] as Vector3)),
	}
	rest["ArmLeft/ForearmLeft"] = _snap(limb_joints.get("ArmLeft/ForearmLeft", Vector3.ZERO))
	rest["ArmRight/ForearmRight"] = _snap(limb_joints.get("ArmRight/ForearmRight", Vector3.ZERO))
	rest["LegLeft"] = _snap(leg_sockets[HIP_L])
	rest["LegRight"] = _snap(leg_sockets[HIP_R])
	for path in ["LegLeft/ShinLeft", "LegRight/ShinRight", "LegLeft/ShinLeft/FootLeft", "LegRight/ShinRight/FootRight"]:
		rest[path] = _snap(limb_joints.get(path, Vector3.ZERO))
	return rest


## Height of the body pivot above the ground for this leg unit / body pair.
static func body_height(body_sockets: Dictionary, leg_sockets: Dictionary) -> float:
	if not body_sockets.has(WAIST) or not leg_sockets.has(WAIST):
		return 0.0
	return snappedf((leg_sockets[WAIST] as Vector3).y - (body_sockets[WAIST] as Vector3).y, SNAP)


## Collects every descendant whose name starts with "Socket_" (Blender
## empties import as Node3D under their own name) as positions relative to
## `root`. Use on an imported body / leg-unit glb to read its sockets.
static func sockets_from_scene(root: Node3D) -> Dictionary:
	var out := {}
	if root == null:
		return out
	_collect(root, root, out)
	return out


static func _collect(root: Node3D, node: Node, out: Dictionary) -> void:
	for child in node.get_children():
		if child is Node3D and String(child.name).begins_with(PREFIX):
			var rel: Transform3D = _relative_to(root, child as Node3D)
			out[String(child.name)] = _snap(rel.origin)
		_collect(root, child, out)


static func _relative_to(root: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Places the socket markers of a mech scene (Body/Socket_*, LegUnit/Socket_*)
## at the given socket positions. Missing marker nodes are skipped: scenes
## built without markers (dummies) are not required to carry them.
static func apply_markers(mecha: Node3D, body_sockets: Dictionary, leg_sockets: Dictionary) -> void:
	if mecha == null:
		return
	for s in body_sockets:
		var m := mecha.get_node_or_null("%s/%s" % [BODY_NODE, String(s)]) as Node3D
		if m != null:
			m.position = body_sockets[s]
	for s in leg_sockets:
		var m := mecha.get_node_or_null("%s/%s" % [LEG_UNIT_NODE, String(s)]) as Node3D
		if m != null:
			m.position = leg_sockets[s]


## Reads the socket markers of a mech scene. Use with missing() to validate.
static func body_sockets_of(mecha: Node3D) -> Dictionary:
	return _markers_under(mecha.get_node_or_null(BODY_NODE) if mecha != null else null)


static func leg_sockets_of(mecha: Node3D) -> Dictionary:
	return _markers_under(mecha.get_node_or_null(LEG_UNIT_NODE) if mecha != null else null)


static func _markers_under(parent: Node) -> Dictionary:
	var out := {}
	if parent == null:
		return out
	for child in parent.get_children():
		if child is Node3D and String(child.name).begins_with(PREFIX):
			out[String(child.name)] = (child as Node3D).position
	return out


static func _snap(v: Vector3) -> Vector3:
	return Vector3(snappedf(v.x, SNAP), snappedf(v.y, SNAP), snappedf(v.z, SNAP))
