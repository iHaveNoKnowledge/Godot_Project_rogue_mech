extends Node
## MECH SOCKET SINGLE SOURCE VERIFY — the dummy socket tree is built only from
## FrameVariantData.STANDARD_REST plus MechBlueprint.DUMMY_SOCKET_OVERRIDES.
##  1. Every STANDARD_REST path exists under the root at its rest position.
##  2. The override (Head 5.431) wins over the production pivot (5.127).
##  3. Building twice creates no duplicate nodes.
##  4. Override keys are a subset of STANDARD_REST (no orphan overrides).

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SOCKET_SOURCE OK: " + name)
	else:
		_fails += 1
		printerr("SOCKET_SOURCE FAIL: " + name)


func _count_nodes(n: Node) -> int:
	var total := 0
	for c in n.get_children():
		total += 1 + _count_nodes(c)
	return total


func _ready() -> void:
	await get_tree().process_frame

	var root := Node3D.new()
	MechFactory.ensure_socket_nodes(root)
	var first_count := _count_nodes(root)

	var all_present := true
	var all_positioned := true
	for path in FrameVariantData.STANDARD_REST.keys():
		var node := root.get_node_or_null(NodePath(path)) as Node3D
		if node == null:
			all_present = false
			continue
		var expected: Vector3 = MechBlueprint.DUMMY_SOCKET_OVERRIDES.get(path, FrameVariantData.STANDARD_REST[path])
		if not node.position.is_equal_approx(expected):
			all_positioned = false
	_check(all_present, "every STANDARD_REST path exists under the root")
	_check(all_positioned, "every socket sits at its rest position (override applied)")

	var head := root.get_node("Head") as Node3D
	_check(is_equal_approx(head.position.y, 5.431) and is_equal_approx(head.position.z, -0.0672),
		"Head uses the dummy override (5.431), not the production pivot")
	_check(is_equal_approx((root.get_node("Body") as Node3D).position.y, 4.591),
		"Body rest matches STANDARD_REST")
	_check(is_equal_approx((root.get_node("LegLeft/ShinLeft/FootLeft") as Node3D).position.y, -1.6135),
		"foot container offset matches STANDARD_REST")

	MechFactory.ensure_socket_nodes(root)
	_check(_count_nodes(root) == first_count,
		"second build creates no duplicate nodes (%d == %d)" % [_count_nodes(root), first_count])

	var orphan_free := true
	for key in MechBlueprint.DUMMY_SOCKET_OVERRIDES.keys():
		if not FrameVariantData.STANDARD_REST.has(key):
			orphan_free = false
	_check(orphan_free, "every override key exists in STANDARD_REST")

	root.free()
	print("SOCKET_SOURCE SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
