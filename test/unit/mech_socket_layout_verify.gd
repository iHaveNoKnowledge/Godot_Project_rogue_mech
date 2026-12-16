extends Node
## MECH SOCKET LAYOUT VERIFY — Gunpla-style sockets (MechSocketLayout).
##  1. Socket-derived rest tables reproduce the expected numbers EXACTLY for every
##     frame variant (Standard: the old hand-typed table; Heavy: the shared joint
##     layout of ADR 0007 with its wider shoulders and stance).
##  2. The legs set the height: swapping leg units moves body, arms and head
##     together; swapping the body never moves the hips.
##  3. Body sockets place the arms and head relative to the body.
##  4. Missing sockets are rejected (missing() lists them, compose returns {}).
##  5. mecha_base.tscn carries every required marker at the Standard data,
##     and the markers agree with the live pivots.
##  6. FrameVariantResolver moves the markers with the variant (Heavy).
##  7. sockets_from_scene reads Socket_* nodes from an imported part tree.

var _fails := 0
var _checks := 0

## Expected rest tables. Standard: the hand-typed table that existed before sockets (verbatim copy).
## Heavy: the shared joint layout (ADR 0007), shoulders x 1.30 and hips x 0.80.
const LEGACY := {
	"standard": {
		"Head": Vector3(0, 5.127, -0.16), "Body": Vector3(0, 4.591, 0),
		"ArmLeft": Vector3(-1.55, 5.011, 0), "ArmRight": Vector3(1.55, 5.011, 0),
		"ArmLeft/ForearmLeft": Vector3(0, -0.798, 0), "ArmRight/ForearmRight": Vector3(0, -0.798, 0),
		"LegLeft": Vector3(-0.95, 3.751, 0), "LegRight": Vector3(0.95, 3.751, 0),
		"LegLeft/ShinLeft": Vector3(0, -1.675, 0), "LegRight/ShinRight": Vector3(0, -1.675, 0),
		"LegLeft/ShinLeft/FootLeft": Vector3(0, -1.6135, 0), "LegRight/ShinRight/FootRight": Vector3(0, -1.6135, 0),
	},
	"heavy": {
		"Head": Vector3(0, 5.127, -0.16), "Body": Vector3(0, 4.591, 0),
		"ArmLeft": Vector3(-1.55, 5.011, 0), "ArmRight": Vector3(1.55, 5.011, 0),
		"ArmLeft/ForearmLeft": Vector3(0, -0.798, 0), "ArmRight/ForearmRight": Vector3(0, -0.798, 0),
		"LegLeft": Vector3(-0.95, 3.751, 0), "LegRight": Vector3(0.95, 3.751, 0),
		"LegLeft/ShinLeft": Vector3(0, -1.675, 0), "LegRight/ShinRight": Vector3(0, -1.675, 0),
		"LegLeft/ShinLeft/FootLeft": Vector3(0, -1.6135, 0), "LegRight/ShinRight/FootRight": Vector3(0, -1.6135, 0),
	},
}

## A synthetic taller leg unit (no frame uses one since ADR 0007): it still shows that the legs set the height.
const TALL_LEG_UNIT := {
	"Socket_Waist": Vector3(0, 4.527, 0),
	"Socket_Hip_L": Vector3(-0.95, 4.527, 0),
	"Socket_Hip_R": Vector3(0.95, 4.527, 0),
}


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SOCKET_LAYOUT OK: " + name)
	else:
		_fails += 1
		printerr("SOCKET_LAYOUT FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_legacy_parity()
	_test_legs_set_height()
	_test_body_places_limbs()
	_test_missing_rejected()
	await _test_base_scene_markers()
	_test_resolver_moves_markers()
	_test_sockets_from_scene()
	print("SOCKET_LAYOUT SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _test_legacy_parity() -> void:
	for vid in LEGACY:
		var legacy: Dictionary = LEGACY[vid]
		var rest: Dictionary = FrameVariantData.get_variant(vid)["rest"]
		var exact := rest.size() == legacy.size()
		var order_ok := rest.keys() == legacy.keys()
		for path in legacy:
			# Exact equality: derived numbers must not drift from the literals.
			if not rest.has(path) or rest[path] != legacy[path]:
				exact = false
				print("SOCKET_LAYOUT mismatch %s %s derived=%s legacy=%s" % [vid, path, str(rest.get(path)), str(legacy[path])])
		_check(exact, "%s rest derived from sockets == previous table (exact)" % vid)
		_check(order_ok, "%s rest keeps parent-before-child key order" % vid)
	_check(FrameVariantData.VALKYRION_REST == FrameVariantData.STANDARD_REST,
		"valkyrion placeholder still equals standard")
	_check(FrameVariantData.STANDARD_REST.is_read_only(), "derived rest table is read-only")


func _test_legs_set_height() -> void:
	var body := FrameVariantData.BODY_SOCKETS_STANDARD
	var short := MechSocketLayout.compose_rest(body, FrameVariantData.LEG_UNIT_SOCKETS_STANDARD, FrameVariantData.LIMB_JOINTS_STANDARD)
	var tall := MechSocketLayout.compose_rest(body, TALL_LEG_UNIT, FrameVariantData.LIMB_JOINTS_STANDARD)
	var lift: float = (TALL_LEG_UNIT["Socket_Waist"] as Vector3).y - (FrameVariantData.LEG_UNIT_SOCKETS_STANDARD["Socket_Waist"] as Vector3).y
	var all_lift := true
	for path in ["Body", "Head", "ArmLeft", "ArmRight"]:
		if not is_equal_approx((tall[path] as Vector3).y - (short[path] as Vector3).y, lift):
			all_lift = false
	_check(all_lift, "longer legs raise body, arms and head by the waist difference (%.3f)" % lift)
	_check(is_equal_approx(MechSocketLayout.body_height(body, FrameVariantData.LEG_UNIT_SOCKETS_STANDARD), 4.591),
		"body height = leg waist - body waist (4.591)")

	# Swapping the BODY never moves the legs.
	var heavy_body := MechSocketLayout.compose_rest(FrameVariantData.BODY_SOCKETS_HEAVY, FrameVariantData.LEG_UNIT_SOCKETS_STANDARD, FrameVariantData.LIMB_JOINTS_STANDARD)
	_check(heavy_body["LegLeft"] == short["LegLeft"] and heavy_body["LegRight"] == short["LegRight"] and heavy_body["Body"] == short["Body"],
		"swapping the body keeps hips and body height (legs own the height)")


func _test_body_places_limbs() -> void:
	var wide_body := FrameVariantData.BODY_SOCKETS_STANDARD.duplicate()
	wide_body["Socket_Shoulder_L"] = Vector3(-1.80, 0.42, 0)
	wide_body["Socket_Shoulder_R"] = Vector3(1.80, 0.42, 0)
	var wide := MechSocketLayout.compose_rest(wide_body, FrameVariantData.LEG_UNIT_SOCKETS_STANDARD, FrameVariantData.LIMB_JOINTS_STANDARD)
	_check(is_equal_approx((wide["ArmLeft"] as Vector3).x, -1.80) and is_equal_approx((wide["ArmRight"] as Vector3).x, 1.80),
		"wider body shoulder sockets move the arms outward")
	var std: Dictionary = FrameVariantData.STANDARD_REST
	_check(((std["Head"] as Vector3) - (std["Body"] as Vector3)).is_equal_approx(FrameVariantData.BODY_SOCKETS_STANDARD["Socket_Neck"]),
		"head sits on the body neck socket")


func _test_missing_rejected() -> void:
	var broken := FrameVariantData.BODY_SOCKETS_STANDARD.duplicate()
	broken.erase("Socket_Shoulder_R")
	_check(MechSocketLayout.missing(broken, MechSocketLayout.BODY_REQUIRED) == ["Socket_Shoulder_R"],
		"missing() names the absent shoulder socket")
	_check(not MechSocketLayout.is_valid_body(broken), "body without a shoulder socket is invalid")
	var legs := FrameVariantData.LEG_UNIT_SOCKETS_STANDARD.duplicate()
	legs.erase("Socket_Waist")
	_check(not MechSocketLayout.is_valid_leg_unit(legs), "leg unit without a waist socket is invalid")
	for vid in FrameVariantData.variant_ids():
		var s: Dictionary = FrameVariantData.sockets_for(vid)
		_check(MechSocketLayout.is_valid_body(s["body"]) and MechSocketLayout.is_valid_leg_unit(s["legs"]),
			"%s variant has every required socket" % vid)


func _test_base_scene_markers() -> void:
	var scene := load("res://scenes/mecha/mecha_base.tscn") as PackedScene
	var mech := scene.instantiate() as Node3D
	# Read before entering the tree: scene markers as authored.
	var body := MechSocketLayout.body_sockets_of(mech)
	var legs := MechSocketLayout.leg_sockets_of(mech)
	_check(MechSocketLayout.is_valid_body(body), "mecha_base Body carries every required socket %s" % str(MechSocketLayout.missing(body, MechSocketLayout.BODY_REQUIRED)))
	_check(MechSocketLayout.is_valid_leg_unit(legs), "mecha_base LegUnit carries every required socket %s" % str(MechSocketLayout.missing(legs, MechSocketLayout.LEG_UNIT_REQUIRED)))
	_check(body == FrameVariantData.BODY_SOCKETS_STANDARD, "Body markers == Standard body socket data")
	_check(legs == FrameVariantData.LEG_UNIT_SOCKETS_STANDARD, "LegUnit markers == Standard leg-unit socket data")
	var rest := MechSocketLayout.compose_rest(body, legs, FrameVariantData.LIMB_JOINTS_STANDARD)
	var pivots_agree := true
	for path in rest:
		var n := mech.get_node_or_null(String(path)) as Node3D
		if n == null or not n.position.is_equal_approx(rest[path]):
			pivots_agree = false
	_check(pivots_agree, "pivots composed from the scene's own markers == scene pivots")
	mech.free()
	await get_tree().process_frame


func _test_resolver_moves_markers() -> void:
	var scene := load("res://scenes/mecha/mecha_base.tscn") as PackedScene
	var mech := scene.instantiate() as Node3D
	FrameVariantResolver.apply_rest(mech, FrameVariantData.get_variant(FrameVariantData.HEAVY_ID))
	_check(MechSocketLayout.body_sockets_of(mech) == FrameVariantData.BODY_SOCKETS_HEAVY, "heavy variant moves Body markers")
	_check(MechSocketLayout.leg_sockets_of(mech) == FrameVariantData.LEG_UNIT_SOCKETS_HEAVY, "heavy variant moves LegUnit markers")
	var shoulder := mech.get_node("Body/Socket_Shoulder_L") as Node3D
	var arm := mech.get_node("ArmLeft") as Node3D
	_check(((mech.get_node("Body") as Node3D).position + shoulder.position).is_equal_approx(arm.position),
		"left arm pivot sits on the body's left shoulder socket")
	mech.free()


func _test_sockets_from_scene() -> void:
	var part := Node3D.new()
	var armature := Node3D.new()
	armature.position = Vector3(0, 1, 0)
	part.add_child(armature)
	var empty := Node3D.new()
	empty.name = "Socket_Shoulder_L"
	empty.position = Vector3(-1, 0.5, 0)
	armature.add_child(empty)
	var mesh := Node3D.new()
	mesh.name = "ChestPlate"
	part.add_child(mesh)
	var found := MechSocketLayout.sockets_from_scene(part)
	_check(found.size() == 1 and found.get("Socket_Shoulder_L") == Vector3(-1, 1.5, 0),
		"sockets_from_scene reads nested Socket_* empties in part space")
	part.free()
