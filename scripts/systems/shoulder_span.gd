class_name ShoulderSpan
extends RefCounted

## ---------------------------------------------------------------------------
## SHOULDER SPAN (ADR 0008) — the shoulders slide out to clear the armour a mech wears.
##
## Every frame has its own default span (DEFAULT_SPAN, never under MIN_SPAN): where its shoulder joints stand
## with no armour. Both shoulder joints move outward by one push (metres per side, 0..MAX_PUSH) on top of that
## default, and only when the armour needs more room than the default gives. The need is measured on the armour as
## worn (a Medium or Heavy cage spreads the same torso armour wider), so that CLEARANCE of daylight stays between
## the torso armour and the inner face of the upper arm. The cockpit and the torso keep their size: only the
## shoulder axles get longer.
##
## ArmorPart.shoulder_push >= 0 on a body or arm armour replaces the measurement: it is the push itself, on top of
## the frame's default span (owner, 2026-12-19; a spike or a vent that sticks out need not move the arms). The push
## is worked out when a loadout is built and not when armour breaks, so the arms never jump in combat.
## ---------------------------------------------------------------------------

const MAX_PUSH := 0.3
const CLEARANCE := 0.1
const STEP := 0.01
## The least span (|x| of the shoulder joint, metres): the shared joint layout of ADR 0008
## (FrameVariantData.BODY_SOCKETS_STANDARD). A frame with no default of its own stands here.
const MIN_SPAN := 1.55
## Each frame's own shoulder span without armour (|x| of the shoulder joint, metres), by the body's catalog frame
## type (owner, 2026-12-19). Standard: the owner's hand-made inner frame, its shoulder ball measured at x 2.0138 on
## the reference (tools/frames/standard_innerframe.py, measure_joints()).
const DEFAULT_SPAN := {"Standard Frame": 2.014}
## Set on the mech root: the armour push its shoulders stand at, past the frame's default span.
const PUSH_KEY := "shoulder_push"
## Set on the mech root: how far both shoulder joints stand out past the body's sockets (default span + push).
const OFFSET_KEY := "shoulder_offset"
## The upper arm's half width without armour, metres.
const BARE_ARM_HALF := 0.36
## Heights around the shoulder joint where torso and upper arm pass each other, metres.
const BAND_LOW := -1.1
const BAND_HIGH := 0.5
const AXLE_NODE := "ShoulderAxles"
## Where each body model's own shoulder mount ends (|x|, metres), by the body's catalog frame type (the Medium
## body, frame_body_03, is a "Medium Frame"; High-Mobility is only its legs); the procedural body's cup is the default.
## The Standard body's hinged shoulder bridges reach out to its default span: they end 0.005 m short of the arm's
## shoulder ball there (tools/frames/standard_fixups.py fit_bridge).
const MOUNT_END := {"Standard Frame": 1.624, "Heavy Frame": 1.21, "Medium Frame": 1.126}
const MOUNT_END_DEFAULT := 1.39


static func of(mecha: Node) -> float:
	return float(mecha.get_meta(PUSH_KEY, 0.0)) if mecha != null else 0.0


## How far the shoulder joints stand out past the body's sockets: the frame's default span and the armour push.
static func offset_of(mecha: Node) -> float:
	return float(mecha.get_meta(OFFSET_KEY, 0.0)) if mecha != null else 0.0


## The frame's span with no armour (|x| of the shoulder joint): its DEFAULT_SPAN, never under MIN_SPAN or its own
## `shoulder` socket. A default no wider than the socket (to float precision) is the socket itself.
static func default_span(frame_type: String, shoulder: Vector3) -> float:
	var own := absf(shoulder.x)
	var span := maxf(MIN_SPAN, float(DEFAULT_SPAN.get(frame_type, MIN_SPAN)))
	return span if span > own and not is_equal_approx(span, own) else own


## Push for the armour drawn under `body_armor` and `arm_armors` (the ArmorMesh containers, left then right).
## `shoulder` is the left shoulder joint on the body; `authored` the shoulder_push of the worn armours; `span` the
## frame's default span (default_span): a measured push is only the room the armour needs past it; an authored push
## goes on top of it as it is.
static func push_for(body_armor: Node3D, arm_armors: Array, shoulder: Vector3, authored: Array, span := 0.0) -> float:
	var base := maxf(absf(shoulder.x), span)
	var fixed := -1.0
	for a in authored:
		fixed = maxf(fixed, float(a))
	if fixed >= 0.0:
		return minf(fixed, MAX_PUSH)
	if body_armor == null:
		return 0.0
	var torso := 0.0
	for side in [-1.0, 1.0]:
		torso = maxf(torso, reach(body_armor, side, shoulder.y + BAND_LOW, shoulder.y + BAND_HIGH))
	if torso <= 0.0:
		return 0.0
	var arm := BARE_ARM_HALF
	for i in arm_armors.size():
		if arm_armors[i] != null:
			arm = maxf(arm, reach(arm_armors[i], 1.0 if i == 0 else -1.0, BAND_LOW, BAND_HIGH))
	var need := torso + CLEARANCE + arm - base
	return clampf(ceilf(need / STEP - 0.001) * STEP, 0.0, MAX_PUSH)


## How far the meshes under `container` reach toward `side` (+-x), in its parent's space, between two heights.
static func reach(container: Node3D, side: float, low: float, high: float) -> float:
	var best := 0.0
	var stack: Array = [[container, container.transform]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Node3D = item[0]
		var t: Transform3D = item[1]
		for c in n.get_children():
			if c is Node3D and not c.is_queued_for_deletion():
				stack.append([c, t * (c as Node3D).transform])
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box := t * mi.mesh.get_aabb()
		if maxf(box.position.x * side, box.end.x * side) <= best or box.position.y > high or box.end.y < low:
			continue
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays.is_empty():
				continue
			for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				var p: Vector3 = t * v
				if p.y >= low and p.y <= high:
					best = maxf(best, p.x * side)
	return best


## The body sockets with both shoulders moved out by `offset` (offset_of: default span and push).
static func pushed(body_sockets: Dictionary, offset: float) -> Dictionary:
	if offset <= 0.0:
		return body_sockets
	var out := body_sockets.duplicate()
	for key in [MechSocketLayout.SHOULDER_L, MechSocketLayout.SHOULDER_R]:
		var p: Vector3 = out[key]
		out[key] = p + Vector3(signf(p.x) * offset, 0.0, 0.0)
	return out


## Draws the slid-out part of the shoulder axles in the body's FrameMesh: a rod out to the joint and a collar
## against the arm. `shoulder` is the joint at the frame's default span, where the body's own mount meets the arm;
## `offset` is how far past it the joints stand (the push). Nothing is drawn at offset 0.
static func draw_axles(frame: Node3D, frame_type: String, shoulder: Vector3, offset: float, rod_mat: Material, collar_mat: Material) -> void:
	if frame == null:
		return
	var old := frame.get_node_or_null(AXLE_NODE)
	if old != null:
		frame.remove_child(old)
		old.queue_free()
	if offset <= 0.0:
		return
	var root := Node3D.new()
	root.name = AXLE_NODE
	frame.add_child(root)
	root.transform = frame.transform.affine_inverse()  # metres from the body pivot
	var mount := float(MOUNT_END.get(frame_type, MOUNT_END_DEFAULT))
	var joint := absf(shoulder.x) + offset
	for side in [-1.0, 1.0]:
		var tag := "L" if side < 0.0 else "R"
		_drum(root, "axle_rod_" + tag, side, mount - 0.14, joint, 0.085, shoulder.y, rod_mat)
		_drum(root, "axle_sleeve_" + tag, side, mount - 0.10, mount + 0.02, 0.13, shoulder.y, collar_mat)
		_drum(root, "axle_collar_" + tag, side, mount + offset - 0.05, mount + offset + 0.02, 0.15, shoulder.y, collar_mat)


static func _drum(root: Node3D, drum_name: String, side: float, x0: float, x1: float, radius: float, y: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = drum_name
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = x1 - x0
	cyl.radial_segments = 12
	cyl.rings = 0
	mi.mesh = cyl
	mi.rotation.z = PI / 2.0
	mi.position = Vector3(side * (x0 + x1) * 0.5, y, 0.0)
	mi.material_override = mat
	root.add_child(mi)
