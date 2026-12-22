extends Node
## Verifies that the Standard frame is drawn by its own body model (the owner's hand-made frame on ADR 0008),
## that the body carries the sockets the mech assembles from, and that the Standard legs share the leg unit.
## Hips, shoulders and neck follow ADR 0009 (shoulder 1.42, hip 0.74, neck 0.330).

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("STANDARD_FRAME_MODEL_OK: " + test_name)
	else:
		_fails += 1
		printerr("STANDARD_FRAME_MODEL_FAIL: " + test_name)


func _near(a: Vector3, b: Vector3) -> bool:
	return a.distance_to(b) < 0.01


func _ready() -> void:
	_check(FrameVariantData.has_body_model("Standard Frame"), "Standard Frame is drawn by a body model")

	var body_path: String = FrameVariantData.BODY_MODEL_BY_FRAME_TYPE.get("Standard Frame", "")
	_check(body_path == "res://assets/models/frames/standard_body_frame.glb", "Standard body model path (%s)" % body_path)
	var body := FrameVariantData.sockets_from_model(body_path, MechSocketLayout.BODY_REQUIRED)
	_check(not body.is_empty(), "Standard body model carries every required body socket")
	if not body.is_empty():
		_check(_near(body["Socket_Neck"], Vector3(0.0, 0.330, -0.16)), "Standard neck socket matches the model (%s)" % str(body["Socket_Neck"]))
		_check(_near(body["Socket_Shoulder_L"], Vector3(-1.42, 0.231, 0.0)), "Standard left shoulder socket matches the model (%s)" % str(body["Socket_Shoulder_L"]))
		_check(_near(body["Socket_Shoulder_R"], Vector3(1.42, 0.231, 0.0)), "Standard right shoulder socket matches the model (%s)" % str(body["Socket_Shoulder_R"]))

	var leg_path: String = FrameVariantData.LEG_UNIT_MODEL_BY_FRAME_TYPE.get("Standard Frame", "")
	_check(leg_path == FrameVariantData.DEFAULT_LEG_UNIT_MODEL, "Standard leg unit is the shared leg unit (%s)" % leg_path)
	var legs := FrameVariantData.sockets_from_model(leg_path, MechSocketLayout.LEG_UNIT_REQUIRED)
	_check(not legs.is_empty(), "Standard leg unit carries every required leg socket")
	if not legs.is_empty():
		_check(_near(legs["Socket_Hip_L"], Vector3(-0.74, 3.751, 0.0)), "Standard left hip socket matches the model (%s)" % str(legs["Socket_Hip_L"]))
		_check(_near(legs["Socket_Hip_R"], Vector3(0.74, 3.751, 0.0)), "Standard right hip socket matches the model (%s)" % str(legs["Socket_Hip_R"]))

	_check(FrameVariantData.LEG_UNIT_MODEL_BY_FRAME_TYPE.get("Valkyrion Frame", "") == FrameVariantData.DEFAULT_LEG_UNIT_MODEL, "Valkyrion keeps the shared leg unit")
	_check(FrameVariantData.LEG_UNIT_MODEL_BY_FRAME_TYPE.get("Pre-Cog Frame", "") == FrameVariantData.DEFAULT_LEG_UNIT_MODEL, "Pre-Cog keeps the shared leg unit")

	print("STANDARD_FRAME_MODEL_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
