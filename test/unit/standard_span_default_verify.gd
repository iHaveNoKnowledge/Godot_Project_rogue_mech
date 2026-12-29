extends Node
## STANDARD SPAN DEFAULT VERIFY (ADR 0009, per-frame default span, owner 2026-12-19) — every frame stands at its own
## default shoulder span; armour pushes the shoulders out only past that default.
##  a. Standard with no armour stands at the reference width (STANDARD_SPAN): sockets, arms, the axles and the
##     shoulder muzzle fallback, with no armour push.
##  b. A wide armour on Standard pushes only what is missing beyond the default; the same armour on a frame at the
##     minimum pushes the same, and a wider one hits the cap.
##  c. A narrow armour (Bulwark's torso with bare arms; its own arms ask for a push of 0.25) on Standard pushes 0 and the arms stay at the default.
##  d. A frame with no default of its own (Valkyrion, Medium, Heavy) still stands at the minimum, 1.42.
##  e. Breaking the armour leaves the arms where they are; rebuilding the loadout brings them back to the default,
##     never under it.

## Since ADR 0009 every frame, Standard included, stands at the shared 1.42.
const STANDARD_SPAN := 1.42
const MIN_SPAN := 1.42
## Torso half width of the wide test armour, metres: needs 1.68 m at the joint (+ CLEARANCE + BARE_ARM_HALF).
const WIDE_HALF := 1.25
## One that needs more than the cap allows.
const TOO_WIDE_HALF := 1.40

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		print("STD_SPAN OK: " + msg)
	else:
		_fails += 1
		printerr("STD_SPAN FAIL: " + msg)


func _entry(catalog_entry: Dictionary) -> Dictionary:
	var e := catalog_entry.duplicate()
	if not e.is_empty():
		e["equipped"] = true
	return e


func _loadout(frame: String, body_armor: String, arm_armor: String) -> Dictionary:
	var out := {}
	for slot in GlobalData.MECHA_SLOTS:
		var section := "leg_left" if slot == "leg" else String(slot)
		var armor := {}
		if slot == "body" and body_armor != "":
			armor = _entry(GlobalData.get_armor_catalog_entry(body_armor))
		elif String(slot).begins_with("arm_") and arm_armor != "":
			armor = _entry(GlobalData.get_armor_catalog_entry(arm_armor.replace("body", slot)))
		out[slot] = {"frame": _entry(GlobalData.get_frame_catalog_entry("frame_%s_%s" % [section, frame])), "armor": armor}
	return out


func _arm_x(mecha: Node3D) -> float:
	return (mecha.get_node("ArmRight") as Node3D).position.x


func _arms_at(mecha: Node3D, x: float) -> bool:
	return absf((mecha.get_node("ArmLeft") as Node3D).position.x + x) < 0.001 and absf(_arm_x(mecha) - x) < 0.001 \
		and absf(absf((mecha.get_node("Body/Socket_Shoulder_L") as Node3D).position.x) - x) < 0.001


## Puts a torso armour piece `half` metres wide (each side) into the worn body armour, then works the shoulders out
## again as a loadout build does (the hangar path: the shoulders follow the armour drawn).
func _wear_wide(mecha: Node3D, pmm: Node, half: float) -> void:
	var container := mecha.get_node("Body/ArmorMesh") as Node3D
	var box := BoxMesh.new()
	box.size = Vector3(2.0 * half, 1.0, 1.0) / container.scale.x
	var mi := MeshInstance3D.new()
	mi.name = "WideTestShell"
	mi.mesh = box
	mi.position = Vector3(0.0, 0.231, 0.0) / container.scale.x
	container.add_child(mi)
	pmm.fit_shoulders_to_preview("body", ArmorPart.new())  # shoulder_push -1: measured as worn


func _ready() -> void:
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	mecha.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	var pmm: Node = mecha.get_node("PartMeshManager")
	_check(GlobalData.get_frame_catalog_entry("frame_body_01").get("type", "") == "Standard Frame", "frame_body_01 is a Standard Frame")
	_check(is_equal_approx(absf((FrameVariantData.BODY_SOCKETS_STANDARD["Socket_Shoulder_R"] as Vector3).x), MIN_SPAN),
		"the shared layout keeps the ADR 0009 minimum, 1.42")
	var socket: Vector3 = FrameVariantData.BODY_SOCKETS_STANDARD["Socket_Shoulder_L"]
	_check(is_equal_approx(ShoulderSpan.MIN_SPAN, absf(socket.x)), "ShoulderSpan.MIN_SPAN is the layout's shoulder x")
	_check(is_equal_approx(ShoulderSpan.default_span("Standard Frame", socket), STANDARD_SPAN), "the Standard Frame's default span is the reference width")
	for type in ["Heavy Frame", "Medium Frame", "Valkyrion Frame", "Pre-Cog Frame", ""]:
		_check(ShoulderSpan.default_span(type, socket) == absf(socket.x), "'%s' has no default of its own: the minimum" % type)
	_check(is_equal_approx(ShoulderSpan.default_span("Heavy Frame", Vector3(-1.7, 0.231, 0)), 1.7), "a body socket wider than the minimum is its own default")
	# An authored shoulder_push is the push itself, on top of the frame's default span (owner, 2026-12-19).
	_check(ShoulderSpan.push_for(null, [], socket, [0.25]) == 0.25, "an authored 0.25 pushes 0.25 on a frame at the minimum")
	_check(ShoulderSpan.push_for(null, [], socket, [0.25], STANDARD_SPAN) == 0.25, "an authored 0.25 pushes 0.25 on top of Standard's default")
	_check(ShoulderSpan.push_for(null, [], socket, [0.9], STANDARD_SPAN) == ShoulderSpan.MAX_PUSH, "an authored push on Standard is capped")
	_check(ShoulderSpan.push_for(null, [], socket, [0.0], STANDARD_SPAN) == 0.0, "an authored 0 keeps Standard at its default")

	# a. Standard, no armour: the reference width.
	pmm.refresh_from_loadout(_loadout("01", "", ""))
	_check(_arms_at(mecha, STANDARD_SPAN), "a. bare Standard stands at its default span %.3f (arm x %.4f)" % [STANDARD_SPAN, _arm_x(mecha)])
	_check(ShoulderSpan.of(mecha) == 0.0, "a. bare Standard has no armour push (%.3f)" % ShoulderSpan.of(mecha))
	_check(absf(FrameVariantResolver.shoulder_fallback_for(mecha, "right").x - STANDARD_SPAN) < 0.001,
		"a. the shoulder muzzle fallback stands at the default (%.4f)" % FrameVariantResolver.shoulder_fallback_for(mecha, "right").x)
	# The Standard body model's own shoulder bridge reaches its default span: no slid-out axle without a push.
	_check(mecha.get_node_or_null("Body/FrameMesh/ShoulderAxles") == null, "a. bare Standard draws no slid-out axle (its bridge reaches the default span)")

	# c. A narrow armour: push 0, the default as is.
	pmm.refresh_from_loadout(_loadout("01", "wanzer_body_001", ""))
	_check(ShoulderSpan.of(mecha) == 0.0, "c. Bulwark's torso on Standard, with bare arms, pushes 0 (%.3f)" % ShoulderSpan.of(mecha))
	_check(_arms_at(mecha, STANDARD_SPAN), "c. Bulwark's torso on Standard keeps the default span (arm x %.4f)" % _arm_x(mecha))

	# b. A wide armour: only what is missing beyond the default.
	var need := WIDE_HALF + ShoulderSpan.CLEARANCE + ShoulderSpan.BARE_ARM_HALF
	var want := ceilf((need - STANDARD_SPAN) / ShoulderSpan.STEP - 0.001) * ShoulderSpan.STEP
	pmm.refresh_from_loadout(_loadout("01", "wanzer_body_001", ""))
	_wear_wide(mecha, pmm, WIDE_HALF)
	var p := ShoulderSpan.of(mecha)
	_check(absf(p - want) < 0.001 and want > 0.0 and want < ShoulderSpan.MAX_PUSH,
		"b. a wide armour on Standard pushes %.2f, what is missing beyond %.3f (got %.3f)" % [want, STANDARD_SPAN, p])
	_check(_arms_at(mecha, STANDARD_SPAN + want), "b. the arms stand at default + push %.3f (arm x %.4f)" % [STANDARD_SPAN + want, _arm_x(mecha)])
	var axles := mecha.get_node_or_null("Body/FrameMesh/ShoulderAxles") as Node3D
	_check(axles != null, "b. the axles bridge the push past the default span")
	if axles != null:
		var end := ShoulderSpan.reach(axles.get_parent(), 1.0, 0.13, 0.33)
		_check(absf(end - STANDARD_SPAN - want) < 0.01, "b. the axle reaches the pushed joint (%.3f)" % end)

	# e. Breaking the armour does not move the arms; rebuilding the loadout does.
	pmm.call("_show_inner_frame", "body")
	(mecha.get_node("Body/ArmorMesh/WideTestShell") as Node3D).visible = false
	_check(_arms_at(mecha, STANDARD_SPAN + want), "e. breaking the armour leaves the arms where they are (arm x %.4f)" % _arm_x(mecha))
	_check(absf(ShoulderSpan.of(mecha) - want) < 0.001, "e. the push stays until the loadout is rebuilt")
	pmm.refresh_from_loadout(_loadout("01", "wanzer_body_001", ""))
	_check(mecha.get_node_or_null("Body/ArmorMesh/WideTestShell") == null, "e. the rebuilt loadout drew its own armour")
	_check(_arms_at(mecha, STANDARD_SPAN) and ShoulderSpan.of(mecha) == 0.0,
		"e. rebuilding the loadout brings the arms back to the default (arm x %.4f)" % _arm_x(mecha))
	pmm.refresh_from_loadout(_loadout("01", "", ""))
	_check(_arms_at(mecha, STANDARD_SPAN), "e. with no armour left the arms stand at the default, not under it (arm x %.4f)" % _arm_x(mecha))

	# An authored push on a worn armour goes on top of Standard's default.
	var authored := ArmorPart.new()
	authored.shoulder_push = 0.25
	pmm.refresh_from_loadout(_loadout("01", "wanzer_body_001", ""))
	pmm.fit_shoulders_to_preview("body", authored)
	_check(is_equal_approx(ShoulderSpan.of(mecha), 0.25) and _arms_at(mecha, STANDARD_SPAN + 0.25),
		"an authored 0.25 on Standard stands the arms at default + 0.25 (push %.3f, arm x %.4f)" % [ShoulderSpan.of(mecha), _arm_x(mecha)])

	# d. Frames with no default of their own: the minimum.
	for f in ["02", "03", "04"]:
		if GlobalData.get_frame_catalog_entry("frame_body_" + f).is_empty():
			continue
		var type := String(GlobalData.get_frame_catalog_entry("frame_body_" + f).get("type", ""))
		pmm.refresh_from_loadout(_loadout(f, "", ""))
		_check(_arms_at(mecha, MIN_SPAN) and ShoulderSpan.of(mecha) == 0.0, "d. bare %s stands at the minimum 1.42 (arm x %.4f)" % [type, _arm_x(mecha)])
		_check(mecha.get_node_or_null("Body/FrameMesh/ShoulderAxles") == null, "d. bare %s draws no slid-out axle" % type)
	# b (contrast). A wider armour on Heavy: past the cap.
	pmm.refresh_from_loadout(_loadout("04", "wanzer_body_001", ""))
	_wear_wide(mecha, pmm, TOO_WIDE_HALF)
	_check(is_equal_approx(ShoulderSpan.of(mecha), ShoulderSpan.MAX_PUSH) and _arms_at(mecha, MIN_SPAN + ShoulderSpan.MAX_PUSH),
		"b. a wider armour on Heavy pushes to the cap (push %.3f, arm x %.4f)" % [ShoulderSpan.of(mecha), _arm_x(mecha)])

	print("STD_SPAN SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
