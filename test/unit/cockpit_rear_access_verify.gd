extends Node
## COCKPIT REAR ACCESS VERIFY — the cockpit opens at the back (frame shapes spec 4.7), on a Standard mech and on a
## Heavy mech:
##  1. set_cockpit_open(true, false): the hatch (Body/FrameMesh/SlidingCarriage) slides straight back (+Z local) by
##     its body model's hatch travel (FrameVariantData.hatch_travel_for_model), and the CockpitSeat slides straight
##     back by its seat travel (FrameVariantData.seat_travel_for_model).
##  2. The front stays closed: no frame mesh outside the hatch and the seat moves, and none in front of the body
##     origin moves at all.
##  3. The pilot rides the seat: the mannequin (CockpitPilot) is under CockpitSeat, moves with it, and open it sits
##     wholly behind the body (its box starts past the rear face of the rest of the body frame).
##  4. A voluntary dismount (MechaEject) puts the pilot on the ground (feet within 0.1 m of the floor) under the
##     seat's open position, behind the mech (its offset along the mech's +Z basis is > 0), not in front.
##  5. set_cockpit_open(false, false) returns the hatch and the seat to their closed places (zero, or where the body
##     model put them: the Standard seat stands where its pilot sits).
##  6. The pilot never lands inside something (controller ruling 13): with the seat's open position inside a wall
##     taller than the mech, the pilot stands on the floor clear of the wall, still behind the mech; with another
##     body (a parked character) under the open position, the pilot neither stands on it nor inside it.

const PMM_PATH := "res://scripts/mecha/part_mesh_manager.gd"
const FVD_PATH := "res://scripts/systems/frame_variant_data.gd"
const EPS := 0.001
## The floor sits a little below the mech's feet (ground falling away behind it), so the pilot must find the
## ground rather than copy the mech's height.
const FLOOR_Y := -0.3

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("REAR_ACCESS OK: " + name)
	else:
		_fails += 1
		printerr("REAR_ACCESS FAIL: " + name)


func _ready() -> void:
	# The floor the mech stands on (top at FLOOR_Y, on the pilot's ground layer).
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	ground.position = Vector3(0, FLOOR_Y - 1.0, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 2, 80)
	shape.shape = box
	ground.add_child(shape)
	add_child(ground)
	await get_tree().process_frame
	await get_tree().physics_frame
	await _verify("Standard", "01")
	await _verify("Heavy", "04")
	await _verify_landing()
	print("REAR_ACCESS SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _verify(label: String, suffix: String) -> void:
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	mecha.process_mode = Node.PROCESS_MODE_DISABLED
	mecha.rotation.y = 0.7  # a turned mech: "behind" must follow its basis, not world +Z
	add_child(mecha)
	await get_tree().process_frame
	var pmm: Node = mecha.get_node("PartMeshManager")
	_dress(pmm, suffix)
	await get_tree().process_frame
	pmm.call("set_cockpit_pilot_seated", true)
	pmm.call("set_cockpit_open", false, false)

	var fm := mecha.get_node("Body/FrameMesh") as Node3D
	var hatch := fm.get_node_or_null("SlidingCarriage") as Node3D
	var seat := fm.find_child("CockpitSeat", true, false) as Node3D
	var pilot := fm.find_child("CockpitPilot", true, false) as Node3D
	_check(hatch != null, "%s: the body has a hatch (Body/FrameMesh/SlidingCarriage)" % label)
	_check(seat != null, "%s: the body has a CockpitSeat" % label)
	_check(pilot != null and seat != null and seat.is_ancestor_of(pilot), "%s: the pilot mannequin rides the CockpitSeat" % label)
	if hatch == null:
		mecha.queue_free()
		await get_tree().process_frame
		return

	var model_path := String(ArmorSystem.get_frame_catalog_entry("frame_body_%s" % suffix).get("model_path", ""))
	var hatch_travel := _travel("hatch_travel_for_model", model_path, "HATCH_OPEN_POS")
	var seat_travel := _travel("seat_travel_for_model", model_path, "SEAT_OPEN_POS")
	for pair in [["hatch", hatch_travel], ["seat", seat_travel]]:
		var t: Vector3 = pair[1]
		_check(t.z > 0.0 and absf(t.x) < EPS and absf(t.y) < EPS,
			"%s: the %s travel points straight back, +Z (%s)" % [label, String(pair[0]), str(t)])

	# Closed: both where the body model put them (zero for generated holders; the Standard seat stands where its
	# pilot sits). Snapshot everything else in the body frame (Body/FrameMesh space).
	var hatch_closed: Vector3 = hatch.get_meta("closed_position", Vector3.ZERO)
	var seat_closed: Vector3 = seat.get_meta("closed_position", Vector3.ZERO) if seat != null else Vector3.ZERO
	_check((hatch.position - hatch_closed).length() < EPS and (seat == null or (seat.position - seat_closed).length() < EPS),
		"%s: closed, the hatch and the seat sit at their closed places (%s, %s)" % [label, str(hatch_closed), str(seat_closed)])
	var before := _mesh_places(fm, seat)
	var fixed_before := {}
	for m in before:
		if m != hatch and not hatch.is_ancestor_of(m):
			fixed_before[m] = before[m]
	var pilot_before := pilot.global_position if pilot != null else Vector3.ZERO
	var seat_before := seat.global_position if seat != null else Vector3.ZERO
	var body_box := _box_of(fixed_before.keys(), fm)

	pmm.call("set_cockpit_open", true, false)
	_check((hatch.position - hatch_closed - hatch_travel).length() < EPS,
		"%s: open, the hatch slid back by its travel (%s, travel %s)" % [label, str(hatch.position), str(hatch_travel)])
	_check(hatch.rotation.length() < EPS, "%s: open, the hatch does not tilt (%s)" % [label, str(hatch.rotation_degrees)])
	if seat != null:
		_check((seat.position - seat_closed - seat_travel).length() < EPS,
			"%s: open, the seat slid back by its travel (%s, travel %s)" % [label, str(seat.position), str(seat_travel)])
		_check(seat.rotation.length() < EPS, "%s: open, the seat does not tilt" % label)

	var moved := []
	var front_moved := []
	var after := _mesh_places(fm, seat)
	for m in before:
		var now: Transform3D = after[m]
		var was: Transform3D = before[m]
		if now.origin.distance_to(was.origin) <= EPS and now.basis.is_equal_approx(was.basis):
			continue
		if fixed_before.has(m):
			moved.append(String(m.name))
		# The front: any frame mesh (the hatch's own included) whose closed centre is in front of the body origin.
		if (was * (m as MeshInstance3D).get_aabb().get_center()).z < 0.0:
			front_moved.append(String(m.name))
	_check(fixed_before.size() > 0 and moved.is_empty(),
		"%s: open, nothing outside the hatch and the seat moved (%d of %d, e.g. %s)" % [label, moved.size(), fixed_before.size(), str(moved.slice(0, 3))])
	_check(front_moved.is_empty(), "%s: open, the front stays closed (%d front meshes moved, e.g. %s)" % [label, front_moved.size(), str(front_moved.slice(0, 3))])

	if seat != null and pilot != null:
		var seat_shift := seat.global_position - seat_before
		var pilot_shift := pilot.global_position - pilot_before
		_check(seat_shift.length() > 0.1 and pilot_shift.distance_to(seat_shift) < EPS,
			"%s: open, the pilot moved with the seat (seat %.3f, pilot %.3f m)" % [label, seat_shift.length(), pilot_shift.length()])
		var pilot_box := _box_of(pilot.find_children("*", "MeshInstance3D", true, false), fm)
		_check(pilot_box.position.z > body_box.end.z,
			"%s: open, the pilot sits behind the body (pilot from z %.3f, body to z %.3f)" % [label, pilot_box.position.z, body_box.end.z])

	pmm.call("set_cockpit_open", false, false)
	_check((hatch.position - hatch_closed).length() < EPS and (seat == null or (seat.position - seat_closed).length() < EPS),
		"%s: closed again, the hatch and the seat return to their closed places (%s)" % [label, str(hatch.position)])

	# Dismount: the on-foot pilot stands on the floor under the seat's open position, behind the mech.
	var eject := mecha.get_node("MechaEject")
	eject.call("dismount_pilot", false)
	var spawned: Array = get_tree().get_nodes_in_group("pilot")
	_check(spawned.size() == 1, "%s: the dismount spawns one pilot (%d)" % [label, spawned.size()])
	if spawned.size() == 1:
		var p := spawned[0] as Node3D
		var off: Vector3 = p.global_position - mecha.global_position
		var back: float = off.dot(mecha.global_transform.basis.z.normalized())
		_check(back > 0.0, "%s: the pilot steps off behind the mech (%.2f m along +Z basis)" % [label, back])
		_check(absf(p.global_position.y - FLOOR_Y) <= 0.1,
			"%s: the pilot stands on the floor (feet y %.3f, floor %.3f)" % [label, p.global_position.y, FLOOR_Y])
		if seat != null:
			var seat_open_global: Vector3 = (seat.get_parent() as Node3D).global_transform * (seat_closed + seat_travel)
			var flat := Vector2(p.global_position.x - seat_open_global.x, p.global_position.z - seat_open_global.z)
			_check(flat.length() < 0.05,
				"%s: the pilot steps down under the seat's open position (%s, seat %s)" % [label, str(p.global_position), str(seat_open_global)])
	for p in spawned:
		(p as Node).queue_free()
	mecha.queue_free()
	await get_tree().process_frame


## 6. Landing: a Heavy mech dismounts with a wall, then another body, where the seat opens.
func _verify_landing() -> void:
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	mecha.process_mode = Node.PROCESS_MODE_DISABLED
	mecha.rotation.y = 0.7
	add_child(mecha)
	await get_tree().process_frame
	var pmm: Node = mecha.get_node("PartMeshManager")
	_dress(pmm, "04")
	await get_tree().process_frame
	var exit_pos = pmm.call("cockpit_exit_position")
	_check(exit_pos is Vector3, "landing: the Heavy seat has an open position")
	if not (exit_pos is Vector3):
		mecha.queue_free()
		return
	var exit_v := exit_pos as Vector3
	# A wall 1.6 m across and 12 m tall, centred on the seat's open position (taller than the exit point plus the
	# raised search), then a parked character body 1.2 m across and 1 m tall standing there.
	for case in [["a wall", Vector3(1.6, 12.0, 1.6), false], ["another body", Vector3(1.2, 1.0, 1.2), true]]:
		var size: Vector3 = case[1]
		var blocker: PhysicsBody3D = CharacterBody3D.new() if bool(case[2]) else StaticBody3D.new()
		blocker.collision_layer = 2
		blocker.position = Vector3(exit_v.x, FLOOR_Y + size.y * 0.5, exit_v.z)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		blocker.add_child(cs)
		add_child(blocker)
		await get_tree().physics_frame
		await get_tree().physics_frame
		mecha.remove_meta("is_parked")
		mecha.remove_meta("is_unoccupied")
		mecha.get_node("MechaEject").call("dismount_pilot", false)
		var spawned: Array = get_tree().get_nodes_in_group("pilot")
		_check(spawned.size() == 1, "landing with %s: the dismount spawns one pilot (%d)" % [String(case[0]), spawned.size()])
		if spawned.size() == 1:
			var p := spawned[0] as CharacterBody3D
			var col := p.get_node("CollisionShape3D") as CollisionShape3D
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = col.shape
			query.transform = Transform3D(Basis(), p.global_position + Vector3.UP * 0.05) * col.transform
			query.collision_mask = p.collision_mask
			query.exclude = [p.get_rid(), (mecha as CollisionObject3D).get_rid()]
			var overlaps: Array = get_viewport().world_3d.direct_space_state.intersect_shape(query, 4)
			var in_blocker := false
			for o in overlaps:
				if o["collider"] == blocker:
					in_blocker = true
			_check(not in_blocker, "landing with %s under the open seat: the pilot is not inside it (at %s)" % [String(case[0]), str(p.global_position)])
			_check(absf(p.global_position.y - FLOOR_Y) <= 0.1,
				"landing with %s: the pilot stands on the floor, not on top of it (feet y %.3f, floor %.3f)" % [String(case[0]), p.global_position.y, FLOOR_Y])
			var back: float = (p.global_position - mecha.global_position).dot(mecha.global_transform.basis.z.normalized())
			_check(back > 0.0, "landing with %s: the pilot still steps off behind the mech (%.2f m)" % [String(case[0]), back])
		for p in spawned:
			(p as Node).queue_free()
		blocker.queue_free()
		await get_tree().process_frame
		await get_tree().physics_frame
	mecha.queue_free()
	await get_tree().process_frame


## Travel from FrameVariantData for `model_path`, with PartMeshManager's default `default_const`. Looked up by name
## so a missing function or constant fails a check instead of the whole script.
func _travel(fn: String, model_path: String, default_const: String) -> Vector3:
	var pmm_consts: Dictionary = (load(PMM_PATH) as Script).get_script_constant_map()
	var fvd := load(FVD_PATH) as Script
	var has_fn := false
	for m in fvd.get_script_method_list():
		if String(m.get("name", "")) == fn:
			has_fn = true
	_check(has_fn and pmm_consts.has(default_const), "FrameVariantData.%s and PartMeshManager.%s exist" % [fn, default_const])
	if not has_fn or not pmm_consts.has(default_const):
		return Vector3.ZERO
	return fvd.call(fn, model_path, pmm_consts[default_const]) as Vector3


## Body/FrameMesh-space transforms of the frame meshes outside the seat (`seat` may be null).
func _mesh_places(fm: Node3D, seat: Node3D) -> Dictionary:
	var out := {}
	var inv := fm.global_transform.affine_inverse()
	for n in fm.find_children("*", "MeshInstance3D", true, false):
		if (seat != null and (n == seat or seat.is_ancestor_of(n))) or (n as MeshInstance3D).mesh == null:
			continue
		out[n] = inv * (n as MeshInstance3D).global_transform
	return out


## Bounds of `meshes` in `space`.
func _box_of(meshes: Array, space: Node3D) -> AABB:
	var inv := space.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var b := mi.get_aabb()
		for i in 8:
			var p: Vector3 = inv * (mi.global_transform * (b.position + b.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)))
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else:
				box = box.expand(p)
	return box


func _dress(pmm: Node, suffix: String) -> void:
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_%s" % [slot, suffix]
		if slot == "leg":
			fid = "frame_leg_left_%s" % suffix
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		loadout[slot] = {"frame": entry, "armor": null}
	pmm.call("refresh_from_loadout", loadout)
