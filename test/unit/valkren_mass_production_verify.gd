extends Node
## VALKREN MASS PRODUCTION VERIFY — serialization, copy and mass production of Valkren.
## Every assembly call returns {ok, reason, removed}; setup calls are asserted.

const MODEL_DIR := "res://resources/valkren_models"
const BEAM_RIFLE := "res://resources/mech/stock/weapon_beam_rifle.tres"
const TURBO := "v8_twin_turbo"

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("VALKREN_MASS OK: " + name)
	else:
		_fails += 1
		printerr("VALKREN_MASS FAIL: " + name)


func _setup_ok(r: Dictionary, name: String) -> void:
	if not bool(r["ok"]):
		_fails += 1
		printerr("VALKREN_MASS SETUP FAIL: %s (%s)" % [name, str(r["reason"])])


## A mech with a damaged arm, a turbo in the leg, a beam rifle in the left
## hand with 7 rounds, one carried rifle, and per-mech fields set.
func _built_mech() -> Valkren:
	var v: Valkren = Valkren.mass_produce("standard_mk1")
	if v == null:
		printerr("VALKREN_MASS SETUP FAIL: standard_mk1 did not produce")
		return Valkren.new()
	(v.frames["arm_left"] as FrameItem).damage = 0.5
	_setup_ok(v.install_module("leg", 0, ModuleItem.from_id(TURBO)), "turbo into leg socket 0")
	var left := WeaponItem.from_path(BEAM_RIFLE)
	_setup_ok(v.equip_weapon("left", left), "beam rifle into left hand")
	left.ammo = 7
	_setup_ok(v.equip_weapon("carry", WeaponItem.from_path(BEAM_RIFLE)), "beam rifle into carry")
	v.power_core_id = "core_x"
	v.frame_upgrade_level = 2
	return v


func _socket_count(frame: FrameItem, slot: String) -> int:
	return FrameSystem.get_frame_module_slots(frame.definition(), slot)


func _ready() -> void:
	await get_tree().process_frame

	# Mass production of the standard model
	var mk1: Valkren = Valkren.mass_produce("standard_mk1")
	_check(mk1 != null, "mass_produce standard_mk1 is not null")
	if mk1 != null:
		_check(mk1.model_id == "standard_mk1", "model_id is standard_mk1")
		_check(mk1.display_name == "Valkren Standard Mk1", "display_name is Valkren Standard Mk1")
		_check(mk1.is_complete(), "standard_mk1 is complete")
		_check(mk1.frame_type() == "Standard Frame", "standard_mk1 frame type is Standard Frame")
		var armor_ok := true
		for slot: String in ["body", "arm_left", "arm_right", "leg"]:
			if not mk1.armor.has(slot):
				armor_ok = false
		_check(armor_ok and mk1.armor.size() == 4, "standard_mk1 has armor on all four slots")
		_check(mk1.armor.has("body") and (mk1.armor["body"] as ArmorItem).catalog_id == "tankmech_body", "body armor is tankmech_body")
		_check(mk1.modules.size() == 4 and mk1.weapons.is_empty() and mk1.backpack == null, "standard_mk1 has no weapons or backpack")

	# Every model file in the directory produces a Valkren
	var dir := DirAccess.open(MODEL_DIR)
	_check(dir != null, "model directory opens")
	var model_count := 0
	if dir != null:
		for file_name: String in dir.get_files():
			if not file_name.ends_with(".tres"):
				continue
			model_count += 1
			var produced: Valkren = Valkren.mass_produce(file_name.get_basename())
			_check(produced != null, "model %s produces a Valkren" % file_name)
	_check(model_count >= 1, "at least one model file exists")

	# Unknown model id is null
	# EXPECTED: mass_produce push_errors "unknown model" here; that error line is the check.
	_check(Valkren.mass_produce("nope") == null, "unknown model id gives null")

	# A recipe that breaks a rule (frame_body_01 under the leg slot) is refused
	var broken := MassProductionModel.new()
	broken.model_id = "broken_test"
	broken.display_name = "Broken Test"
	broken.frames = {"leg": "frame_body_01"}
	# EXPECTED: produce_from push_errors here (wrong slot); that error line is the check.
	_check(Valkren.produce_from(broken) == null, "recipe with body frame in leg slot gives null")

	# Round trip through to_dict / from_dict
	var src := _built_mech()
	var d: Dictionary = src.to_dict()
	var back: Valkren = Valkren.from_dict(d)
	_check(back != null, "from_dict returns a Valkren")
	if back != null:
		_check(back.id == src.id, "round trip keeps id")
		_check(back.model_id == "standard_mk1" and back.display_name == src.display_name, "round trip keeps model_id and display_name")
		var frame_ids_ok := true
		for slot: String in src.frames:
			if (back.frames[slot] as FrameItem).catalog_id != (src.frames[slot] as FrameItem).catalog_id:
				frame_ids_ok = false
		_check(frame_ids_ok and back.frames.size() == src.frames.size(), "round trip keeps frame ids")
		var armor_ids_ok := true
		for slot: String in src.armor:
			if (back.armor[slot] as ArmorItem).catalog_id != (src.armor[slot] as ArmorItem).catalog_id:
				armor_ids_ok = false
		_check(armor_ids_ok and back.armor.size() == src.armor.size(), "round trip keeps armor ids")
		_check(back.installed_module_ids() == [TURBO], "round trip keeps module ids")
		_check(back.weapons.has("left") and (back.weapons["left"] as WeaponItem).weapon_path == BEAM_RIFLE, "round trip keeps weapon path")
		_check((back.weapons["left"] as WeaponItem).ammo == 7, "round trip keeps weapon ammo")
		_check(back.carry.size() == 1 and (back.carry[0] as WeaponItem).weapon_path == BEAM_RIFLE, "round trip keeps carry")
		_check(is_equal_approx((back.frames["arm_left"] as FrameItem).damage, 0.5), "round trip keeps frame damage 0.5")
		_check(back.power_core_id == "core_x" and back.frame_upgrade_level == 2, "round trip keeps per-mech fields")
		var leg_sockets: Array = back.modules["leg"]
		_check(leg_sockets.size() == _socket_count(back.frames["leg"], "leg") and leg_sockets[0] is ModuleItem, "leg sockets rebuilt with the turbo in socket 0")

	# A frame with no saved modules entry still gets its socket array
	var no_mods: Dictionary = d.duplicate(true)
	no_mods.erase("modules")
	var bare_back: Valkren = Valkren.from_dict(no_mods)
	_check(bare_back != null, "from_dict without modules key still builds")
	if bare_back != null:
		var body_sockets: Array = bare_back.modules.get("body", [])
		_check(body_sockets.size() == _socket_count(bare_back.frames["body"], "body") and body_sockets.size() > 0, "body sockets sized without saved modules")
		var all_empty := true
		for socket: Variant in body_sockets:
			if socket != null:
				all_empty = false
		_check(all_empty, "sockets without saved modules are null")

	# An inline frame definition survives the round trip
	var inline_mech := Valkren.new()
	var inline_frame := FrameItem.from_catalog("frame_body_01")
	inline_frame.inline_def = inline_frame.catalog_definition().duplicate(true)
	inline_frame.inline_def["hp"] = 77.0
	_setup_ok(inline_mech.install_frame("body", inline_frame), "inline body frame installs")
	var inline_back: Valkren = Valkren.from_dict(inline_mech.to_dict())
	_check(inline_back != null and inline_back.frames.has("body"), "inline frame mech round trips")
	if inline_back != null and inline_back.frames.has("body"):
		var hp: Variant = (inline_back.frames["body"] as FrameItem).definition().get("hp", null)
		_check(hp != null and is_equal_approx(float(hp), 77.0), "inline frame keeps definition hp 77")

	# copy() is deep
	var original := _built_mech()
	var copy: Valkren = original.copy()
	_check(copy != null, "copy returns a Valkren")
	if copy != null:
		_check(copy.id != original.id, "copy has a new id")
		var uids_new := true
		var same_frame_ids := true
		for slot: String in original.frames:
			var of := original.frames[slot] as FrameItem
			var cf := copy.frames[slot] as FrameItem
			if cf.uid == of.uid or cf.uid == "":
				uids_new = false
			if cf.catalog_id != of.catalog_id:
				same_frame_ids = false
		_check(uids_new, "copy frames have new uids")
		_check(same_frame_ids and copy.frames.size() == original.frames.size(), "copy frames keep catalog ids")
		_check(copy.modules["leg"][0] is ModuleItem and (copy.modules["leg"][0] as ModuleItem).uid != (original.modules["leg"][0] as ModuleItem).uid, "copy module has a new uid")
		_check((copy.modules["leg"][0] as ModuleItem).module_id == TURBO, "copy module keeps module id")
		var cw := copy.weapons["left"] as WeaponItem
		var ow := original.weapons["left"] as WeaponItem
		_check(cw.uid != ow.uid and cw.ammo == 7 and cw.weapon_path == BEAM_RIFLE, "copy weapon has new uid, same path and ammo")
		_check(copy.carry.size() == 1 and (copy.carry[0] as WeaponItem).uid != (original.carry[0] as WeaponItem).uid, "copy carry has new uid")
		_check(is_equal_approx((copy.frames["arm_left"] as FrameItem).damage, 0.5), "copy keeps frame damage")
		_check(copy.power_core_id == "core_x" and copy.frame_upgrade_level == 2, "copy keeps per-mech fields")
		var before_armor: ArmorItem = original.armor["body"]
		_setup_ok(copy.unequip_armor("body"), "copy body armor removed")
		_check(not copy.armor.has("body"), "copy lost its body armor")
		_check(original.armor.has("body") and is_same(original.armor["body"], before_armor), "original keeps its body armor after copy edit")

	print("VALKREN_MASS SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
