extends Node
## SHOULDER SPAN VERIFY (ADR 0008) — the shoulders slide out for wide armour, and only for it.
##  1. Every catalog torso armour, with its own arms and with the Bulwark arms, keeps daylight beside the upper
##     arm on every frame; no push goes past the cap; the cockpit and torso never change size.
##  2. A bare frame, and armour with room to spare, stand at the frame's own span.
##  3. The socket, the arm, the axle and the muzzle fallbacks all move by the push.
##  4. Taking the armour off brings the shoulders back; breaking it does not.
##  5. ArmorPart.shoulder_push replaces the measurement.

const SPAN := 1.42
const FRAMES := ["01", "02", "03", "04", "05"]

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("SPAN FAIL: " + msg)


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


func _gap(mecha: Node3D) -> float:
	var y := 0.231
	var torso := ShoulderSpan.reach(mecha.get_node("Body/ArmorMesh"), -1.0, y + ShoulderSpan.BAND_LOW, y + ShoulderSpan.BAND_HIGH)
	var arm := maxf(ShoulderSpan.BARE_ARM_HALF, ShoulderSpan.reach(mecha.get_node("ArmLeft/ArmorMesh"), 1.0, ShoulderSpan.BAND_LOW, ShoulderSpan.BAND_HIGH))
	return absf((mecha.get_node("Body/Socket_Shoulder_L") as Node3D).position.x) - torso - arm


func _ready() -> void:
	var mecha: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	mecha.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	var pmm: Node = mecha.get_node("PartMeshManager")
	var frames: Array = []
	for f in FRAMES:
		if not GlobalData.get_frame_catalog_entry("frame_body_" + f).is_empty():
			frames.append(f)
	_check(frames.size() >= 4, "frames found: %s" % str(frames))
	var tub := Vector3.ZERO
	var widest := 0.0
	var wide_id := ""  # an armour that needs the push on a Heavy body
	for f in frames:
		pmm.refresh_from_loadout(_loadout(f, "", ""))
		_check(ShoulderSpan.of(mecha) == 0.0, "bare frame %s stands at its own span" % f)
		for entry in GlobalData.armor_catalog["body"]:
			var id := String(entry["id"])
			if not id.contains("body"):
				continue  # head armour shares the slot
			for arms in [id, "wanzer_body_001"]:
				pmm.refresh_from_loadout(_loadout(f, id, arms))
				var push := ShoulderSpan.of(mecha)
				widest = maxf(widest, push)
				if f == "04" and push > 0.0 and wide_id == "" and arms == id:
					wide_id = id
				var what := "frame %s, %s with %s arms (push %.2f)" % [f, id, arms, push]
				_check(push <= ShoulderSpan.MAX_PUSH, what + " stays under the cap")
				_check(_gap(mecha) >= ShoulderSpan.CLEARANCE - 0.002, what + " leaves %.3f m beside the arm" % _gap(mecha))
				if id.begins_with("wanzer_body") and arms == "wanzer_body_001":
					print("SPAN " + what)
	_check(widest > 0.0, "some armour needs the push")

	pmm.refresh_from_loadout(_loadout("01", "wanzer_body_001", "wanzer_body_001"))
	_check(ShoulderSpan.of(mecha) == 0.0, "Bulwark on Standard has room at its default span")
	pmm.refresh_from_loadout(_loadout("04", "", ""))
	_check(mecha.get_node_or_null("Body/FrameMesh/ShoulderAxles") == null, "no slid-out axle on a frame at the minimum without a push")

	var loadout := _loadout("04", wide_id, wide_id)
	pmm.refresh_from_loadout(loadout)
	var p := ShoulderSpan.of(mecha)
	_check(p > 0.0, "%s on Heavy pushes the shoulders out (%.2f)" % [wide_id, p])
	_check(is_equal_approx((mecha.get_node("ArmLeft") as Node3D).position.x, -SPAN - p) and is_equal_approx((mecha.get_node("ArmRight") as Node3D).position.x, SPAN + p),
		"both arms stand on the pushed sockets")
	_check((mecha.get_node("Body/Socket_Neck") as Node3D).position.x == 0.0, "the neck stays")
	_check(absf(FrameVariantResolver.shoulder_fallback_for(mecha, "left").x + SPAN + p) < 0.001, "the shoulder muzzle fallback follows")
	var axles := mecha.get_node_or_null("Body/FrameMesh/ShoulderAxles") as Node3D
	_check(axles != null and axles.find_children("*", "MeshInstance3D", true, false).size() == 6, "the axles are drawn")
	if axles != null:
		var end := ShoulderSpan.reach(axles.get_parent(), 1.0, 0.13, 0.33)
		_check(absf(end - SPAN - p) < 0.01, "the axle reaches the joint (%.3f)" % end)

	pmm.call("_show_inner_frame", "body")
	_check(is_equal_approx(absf((mecha.get_node("Body/Socket_Shoulder_L") as Node3D).position.x), SPAN + p), "breaking the armour leaves the arms where they are")
	pmm.refresh_from_loadout(_loadout("04", "", ""))
	_check(is_equal_approx((mecha.get_node("ArmLeft") as Node3D).position.x, -SPAN), "taking the armour off brings the shoulders back")

	# Hangar preview: one armour drawn by itself.
	var wide := ArmorPart.new()
	wide.shoulder_push = 0.25
	pmm.initialize_slot("body", wide)
	pmm.fit_shoulders_to_preview("body", wide)
	_check(is_equal_approx((mecha.get_node("ArmLeft") as Node3D).position.x, -SPAN - 0.25) and mecha.get_node_or_null("Body/FrameMesh/ShoulderAxles") != null,
		"a previewed armour moves the shoulders")
	pmm.refresh_from_loadout(_loadout("04", "wanzer_body_001", ""))

	var part := ArmorPart.new()
	part.shoulder_push = 0.2
	_check(is_equal_approx(ShoulderSpan.push_for(null, [], Vector3(-SPAN, 0.231, 0), [-1.0, part.shoulder_push]), 0.2), "an authored push replaces the measurement")
	_check(ShoulderSpan.push_for(mecha.get_node("Body/ArmorMesh"), [], Vector3(-SPAN, 0.231, 0), [0.0]) == 0.0, "an authored 0 keeps the arms in")
	_check(ShoulderSpan.push_for(null, [], Vector3(-SPAN, 0.231, 0), [0.9]) == ShoulderSpan.MAX_PUSH, "an authored push is capped")

	pmm.refresh_from_loadout(loadout)
	var t := Time.get_ticks_usec()
	for i in 10:
		pmm.call("_worn_shoulder_push", Vector3(-SPAN, 0.231, 0))
	print("SPAN measuring takes %.2f ms" % ((Time.get_ticks_usec() - t) / 10000.0))
	print("SPAN SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
