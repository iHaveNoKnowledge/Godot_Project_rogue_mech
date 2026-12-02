extends Node
## Verifies the opt-in armour-to-frame fit:
## - ArmorFrameFit.compute_fit_transform scales the designed cavity to the frame bounds plus
##   clearance, per axis, about the joint pivot (no translation), clamped to the scale limits.
## - ArmorFrameFit.cavity_local_aabb reads the FitCavity marker (unit cube -> designed cavity).
## - PartMeshManager._fit_armor_to_frame applies the fit to an armour container so the cavity
##   encloses the frame segment, and leaves armour without a FitCavity marker untouched.

const ArmorFrameFit = preload("res://scripts/mecha/armor_frame_fit.gd")
const PartMeshManagerScript = preload("res://scripts/mecha/part_mesh_manager.gd")

const EPS := 0.0005

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("ARMOR_FIT_OK: " + test_name)
	else:
		_fails += 1
		printerr("ARMOR_FIT_FAIL: " + test_name)


func _encloses(outer: AABB, inner: AABB) -> bool:
	return (outer.position.x <= inner.position.x + EPS and outer.position.y <= inner.position.y + EPS
		and outer.position.z <= inner.position.z + EPS and outer.end.x >= inner.end.x - EPS
		and outer.end.y >= inner.end.y - EPS and outer.end.z >= inner.end.z - EPS)


## A segment that hangs below its joint pivot (local origin), like a forearm from the elbow.
func _hanging_box(size: Vector3) -> AABB:
	return AABB(Vector3(-size.x * 0.5, -size.y, -size.z * 0.5), size)


func _box_mesh(size: Vector3, center: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = center
	return mi


## Cavity marker: its transform maps the unit cube [-1, 1]^3 onto the cavity box.
func _cavity_marker(cavity: AABB) -> Node3D:
	var n := Node3D.new()
	n.name = ArmorFrameFit.FIT_CAVITY_NODE
	n.position = cavity.get_center()
	n.scale = cavity.size * 0.5
	return n


func _ready() -> void:
	print("\n=== ARMOR FRAME FIT VERIFICATION ===")
	_verify_compute()
	_verify_cavity_reader()
	_verify_manager_fit()

	print("\n=== ARMOR FIT SUMMARY ===")
	print("Checks: %d, Failures: %d" % [_checks, _fails])
	if _fails == 0:
		print("ALL_ARMOR_FIT_TESTS_PASSED")
		get_tree().quit(0)
	else:
		printerr("ARMOR_FIT_TESTS_FAILED")
		get_tree().quit(1)


func _verify_compute() -> void:
	var c := ArmorFrameFit.CLEARANCE
	var nominal := Vector3(0.40, 1.20, 0.50)
	var cavity := _hanging_box(nominal + Vector3.ONE * 2.0 * c)

	# [1] Frame matching the design leaves the armour at its authored size.
	var t1 := ArmorFrameFit.compute_fit_transform(cavity, _hanging_box(nominal))
	_check(t1.basis.get_scale().is_equal_approx(Vector3.ONE), "[1] nominal frame -> scale 1")

	# [2] A bigger frame grows the cavity per axis and the scaled cavity encloses it.
	var big := _hanging_box(Vector3(0.47, 1.40, 0.58))
	var t2 := ArmorFrameFit.compute_fit_transform(cavity, big)
	var s2 := t2.basis.get_scale()
	_check(s2.x > 1.0 and s2.y > 1.0 and s2.z > 1.0, "[2a] bigger frame -> every axis grows")
	_check(absf(s2.y - (1.40 + 2.0 * c) / (1.20 + 2.0 * c)) < EPS, "[2b] length factor = (frame + 2*clearance) / cavity")
	_check(_encloses(t2 * cavity, big), "[2c] scaled cavity encloses the bigger frame")

	# [3] The fit scales about the joint pivot: no translation, so joints stay aligned.
	_check(t2.origin.is_equal_approx(Vector3.ZERO), "[3] fit keeps the joint pivot (origin unchanged)")

	# [4] Scale is clamped to the design limits.
	var huge := _hanging_box(nominal * 3.0)
	var tiny := _hanging_box(nominal * 0.2)
	_check(ArmorFrameFit.compute_fit_transform(cavity, huge).basis.get_scale().is_equal_approx(Vector3.ONE * ArmorFrameFit.MAX_SCALE),
		"[4a] oversized frame clamps to MAX_SCALE")
	_check(ArmorFrameFit.compute_fit_transform(cavity, tiny).basis.get_scale().is_equal_approx(Vector3.ONE * ArmorFrameFit.MIN_SCALE),
		"[4b] undersized frame clamps to MIN_SCALE")

	# [5] A flat (zero-size) axis is left at scale 1 instead of collapsing the armour.
	var flat := AABB(Vector3(-0.2, -1.2, 0.0), Vector3(0.4, 1.2, 0.0))
	_check(is_equal_approx(ArmorFrameFit.compute_fit_transform(cavity, flat).basis.get_scale().z, 1.0),
		"[5] zero-size frame axis keeps scale 1")


func _verify_cavity_reader() -> void:
	var root := Node3D.new()
	add_child(root)
	var expected := AABB(Vector3(-0.23, -1.26, -0.28), Vector3(0.46, 1.26, 0.56))
	var marker := _cavity_marker(expected)
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(marker)
	var got := ArmorFrameFit.cavity_local_aabb(marker, root)
	_check(got.position.is_equal_approx(expected.position) and got.size.is_equal_approx(expected.size),
		"[6] cavity_local_aabb maps the unit-cube marker onto the cavity box")
	root.queue_free()


func _verify_manager_fit() -> void:
	var pmm = PartMeshManagerScript.new()
	var c := ArmorFrameFit.CLEARANCE

	# Joint node with sibling Frame/Armor containers, like a slot's lower (elbow) segment.
	var joint := Node3D.new()
	add_child(joint)
	var frame := Node3D.new()
	frame.name = "FrameMesh"
	joint.add_child(frame)
	var frame_size := Vector3(0.47, 1.40, 0.58)
	frame.add_child(_box_mesh(frame_size, Vector3(0.0, -frame_size.y * 0.5, 0.0)))

	var armor := Node3D.new()
	armor.name = "ArmorMesh"
	joint.add_child(armor)
	var instance := Node3D.new()
	armor.add_child(instance)
	var nominal := Vector3(0.40, 1.20, 0.50)
	var cavity := _hanging_box(nominal + Vector3.ONE * 2.0 * c)
	instance.add_child(_box_mesh(cavity.size + Vector3(0.1, 0.0, 0.1), cavity.get_center()))
	var marker := _cavity_marker(cavity)
	instance.add_child(marker)

	var fitted: bool = pmm._fit_armor_to_frame(armor, frame)
	_check(fitted, "[7] armour with a FitCavity marker is fitted")
	var frame_local := pmm._aabb_to_local(pmm._subtree_world_aabb(frame), armor) as AABB
	_check(_encloses(ArmorFrameFit.cavity_local_aabb(marker, armor), frame_local),
		"[8] fitted cavity encloses the frame segment")
	_check(instance.position.is_equal_approx(Vector3.ZERO), "[9] armour root stays on the joint pivot")

	# Opt-out: armour without the marker keeps its authored transform.
	var plain := Node3D.new()
	plain.name = "ArmorMesh2"
	joint.add_child(plain)
	var plain_inst := Node3D.new()
	plain.add_child(plain_inst)
	plain_inst.add_child(_box_mesh(Vector3(0.5, 1.0, 0.5), Vector3(0.0, -0.5, 0.0)))
	var before := plain_inst.transform
	_check(not pmm._fit_armor_to_frame(plain, frame), "[10] armour without FitCavity is not fitted")
	_check(plain_inst.transform.is_equal_approx(before), "[11] unfitted armour keeps its transform")

	# No frame meshes (e.g. a bare slot): nothing to fit against.
	var empty_frame := Node3D.new()
	joint.add_child(empty_frame)
	var before_fit := instance.transform
	_check(not pmm._fit_armor_to_frame(armor, empty_frame), "[12] empty frame container is skipped")
	_check(instance.transform.is_equal_approx(before_fit), "[13] skipped fit leaves the armour unchanged")

	joint.queue_free()
	pmm.free()
