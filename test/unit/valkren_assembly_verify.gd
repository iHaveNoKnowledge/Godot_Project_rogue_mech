extends Node
## VALKREN ASSEMBLY VERIFY — frame, module and armor assembly rules of Valkren.
## Every assembly call returns {ok, reason, removed}; failures leave the mech unchanged.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("VALKREN_ASSEMBLY OK: " + name)
	else:
		_fails += 1
		printerr("VALKREN_ASSEMBLY FAIL: " + name)


func _standard_mech() -> Valkren:
	var v := Valkren.new()
	v.install_frame("body", FrameItem.from_catalog("frame_body_01"))
	v.install_frame("leg", FrameItem.from_catalog("frame_leg_left_01"))
	v.install_frame("arm_left", FrameItem.from_catalog("frame_arm_left_01"))
	v.install_frame("arm_right", FrameItem.from_catalog("frame_arm_right_01"))
	return v


func _ready() -> void:
	await get_tree().process_frame

	# New Valkren
	var v := Valkren.new()
	_check(v.id != "", "new valkren has id")
	_check(v.frames.is_empty(), "new valkren has no frames")
	_check(not v.is_complete(), "new valkren not complete")
	_check(v.frame_type() == "", "new valkren frame_type empty")

	# Frames
	var body_frame := FrameItem.from_catalog("frame_body_01")
	var r: Dictionary = v.install_frame("arm_left", body_frame)
	_check(r["ok"] == false and r["reason"] == Valkren.R_WRONG_SLOT, "body frame in arm_left is wrong slot")
	_check(r["removed"].is_empty() and v.frames.is_empty(), "wrong slot leaves mech unchanged")
	r = v.install_frame("body", body_frame)
	_check(r["ok"] == true and r["reason"] == Valkren.R_OK, "body frame installs in body")
	_check(v.frames["body"] == body_frame, "body frame stored")
	_check(v.modules["body"].size() == FrameSystem.get_frame_module_slots(body_frame.definition(), "body"), "body frame sockets created")
	r = v.install_frame("body", FrameItem.from_catalog("frame_body_01"))
	_check(r["ok"] == false and r["reason"] == Valkren.R_OCCUPIED, "second body frame occupied")
	_check(v.frames["body"] == body_frame, "first body frame kept after occupied")
	r = v.install_frame("arm_left", null)
	_check(r["ok"] == false and r["reason"] == Valkren.R_UNKNOWN, "null frame unknown part")

	# Completion and frame type
	_check(not v.is_complete(), "body only: not complete")
	v.install_frame("leg", FrameItem.from_catalog("frame_leg_left_01"))
	_check(v.is_complete(), "body + leg complete")
	_check(v.frame_type() == "", "frame_type empty while arms missing")
	v.install_frame("arm_left", FrameItem.from_catalog("frame_arm_left_01"))
	v.install_frame("arm_right", FrameItem.from_catalog("frame_arm_right_01"))
	_check(v.is_complete(), "body + leg + arms complete")
	_check(v.frame_type() == "Standard Frame", "all standard frames give Standard Frame")
	v.remove_frame("arm_left")
	v.install_frame("arm_left", FrameItem.from_catalog("frame_arm_left_04"))
	_check(v.frame_type() == "", "heavy arm mixed with standard gives empty frame_type")

	# Modules
	var mech := _standard_mech()
	var turbo := ModuleItem.from_id("v8_twin_turbo")
	r = mech.install_module("leg", 99, turbo)
	_check(r["ok"] == false and r["reason"] == Valkren.R_BAD_SOCKET, "module socket out of range")
	r = mech.install_module("body", 0, turbo)
	_check(r["ok"] == false and r["reason"] == Valkren.R_INCOMPATIBLE, "leg module into body incompatible")
	r = mech.install_module("leg", 0, turbo)
	_check(r["ok"] == true and r["reason"] == Valkren.R_OK, "leg module into leg socket 0")
	_check(mech.installed_module_ids() == ["v8_twin_turbo"], "installed_module_ids lists module")
	r = mech.install_module("leg", 0, ModuleItem.from_id("v8_twin_turbo"))
	_check(r["ok"] == false and r["reason"] == Valkren.R_OCCUPIED, "leg socket 0 occupied")
	var bare := Valkren.new()
	r = bare.install_module("leg", 0, ModuleItem.from_id("v8_twin_turbo"))
	_check(r["ok"] == false and r["reason"] == Valkren.R_NO_FRAME, "module without frame no frame")

	# Armor
	var body_armor := ArmorItem.from_catalog("tankmech_body")
	r = mech.equip_armor("arm_left", body_armor)
	_check(r["ok"] == false and r["reason"] == Valkren.R_WRONG_SLOT, "body armor on arm_left wrong slot")
	var no_frame := Valkren.new()
	r = no_frame.equip_armor("body", ArmorItem.from_catalog("tankmech_body"))
	_check(r["ok"] == false and r["reason"] == Valkren.R_NO_FRAME, "armor without frame no frame")
	r = mech.equip_armor("body", body_armor)
	_check(r["ok"] == true and r["reason"] == Valkren.R_OK, "body armor equips on body frame")
	_check(mech.armor["body"] == body_armor, "body armor stored")
	r = mech.equip_armor("body", ArmorItem.from_catalog("tankmech_body"))
	_check(r["ok"] == false and r["reason"] == Valkren.R_OCCUPIED, "second body armor occupied")

	# Technology policy
	var tech_mech := _standard_mech()
	var tech_armor := ArmorItem.new()
	tech_armor.uid = ValkrenPart.new_uid("armor")
	tech_armor.catalog_id = "x_armor"
	tech_armor.slot = "body"
	tech_armor.inline_def = {"id": "x_armor", "tech_id": "tech_x"}
	_check(tech_armor.tech_id() == "tech_x", "inline armor tech_id")
	var deny := func(_tech: String) -> bool:
		return false
	r = tech_mech.equip_armor("body", tech_armor, deny)
	_check(r["ok"] == false and r["reason"] == Valkren.R_TECH_LOCKED, "locked tech refused by policy")
	_check(not tech_mech.armor.has("body"), "locked tech leaves nothing equipped")
	var plain_armor := ArmorItem.from_catalog("tankmech_body")
	r = tech_mech.equip_armor("body", plain_armor, deny)
	_check(r["ok"] == true, "armor without tech ignores policy")

	# Removing a frame takes its modules and armor with it
	var full := _standard_mech()
	var leg_frame: FrameItem = full.frames["leg"]
	full.install_module("leg", 0, ModuleItem.from_id("v8_twin_turbo"))
	var leg_module: ModuleItem = full.modules["leg"][0]
	var leg_armor := ArmorItem.from_catalog("tankmech_leg_left")
	_check(leg_armor != null and leg_armor.slot == "leg", "leg armor is leg slot")
	full.equip_armor("leg", leg_armor)
	r = full.remove_frame("leg")
	_check(r["ok"] == true and r["reason"] == Valkren.R_OK, "remove leg frame ok")
	_check(r["removed"].size() == 3, "remove leg frame removes three parts")
	if r["removed"].size() == 3:
		_check(is_same(r["removed"][0], leg_frame), "removed[0] is the frame")
		_check(is_same(r["removed"][1], leg_module), "removed[1] is the module")
		_check(is_same(r["removed"][2], leg_armor), "removed[2] is the armor")
	_check(not full.frames.has("leg") and not full.modules.has("leg") and not full.armor.has("leg"), "leg slot cleared")
	var empty := Valkren.new()
	r = empty.remove_frame("body")
	_check(r["ok"] == false and r["reason"] == Valkren.R_EMPTY and r["removed"].is_empty(), "remove empty slot")

	print("VALKREN_ASSEMBLY SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
