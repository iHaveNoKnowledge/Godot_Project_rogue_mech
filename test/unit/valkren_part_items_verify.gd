extends Node
## VALKREN PART ITEMS VERIFY — frame, module, armor, backpack and weapon items
## wrap catalog entries, own a uid, and round-trip through to_dict/from_dict.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("VALKREN_PARTS OK: " + name)
	else:
		_fails += 1
		printerr("VALKREN_PARTS FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame

	var f: FrameItem = FrameItem.from_catalog("frame_arm_left_01")
	_check(f != null, "frame from catalog")
	if f != null:
		_check(f.slot == "arm_left", "frame slot arm_left")
		_check(f.frame_type() == "Standard Frame", "frame type")
		_check(f.definition()["carry_bonus"] == 3.0, "frame carry_bonus 3.0")
		_check(f.uid != "", "frame uid set")
		var f2: FrameItem = FrameItem.from_catalog("frame_arm_left_01")
		_check(f2.uid != f.uid, "frame uids differ")
		_check(not f.is_destroyed(), "fresh frame not destroyed")
		f.damage = 1.0
		_check(f.is_destroyed(), "damage 1.0 destroyed")
		_check(f.kind() == "frame", "frame kind")
	var leg: FrameItem = FrameItem.from_catalog("frame_leg_left_01")
	_check(leg != null and leg.slot == "leg", "leg frame slot")
	_check(FrameItem.from_catalog("nope") == null, "unknown frame null")

	var a: ArmorItem = ArmorItem.from_catalog("tankmech_body")
	_check(a != null and a.slot == "body", "armor slot body")
	_check(a != null and a.kind() == "armor", "armor kind")
	_check(a != null and a.tech_id() == "", "armor tech_id empty for tankmech_body")
	if a != null:
		var d1: Dictionary = a.definition()
		d1["hp"] = -1
		_check(a.definition().get("hp", 0) != -1, "armor definition is a copy")
	var ia := ArmorItem.new()
	ia.inline_def = {"id": "x_armor", "tech_id": "tech_x"}
	_check(ia.tech_id() == "tech_x", "inline armor tech_id")
	_check(ArmorItem.from_catalog("nope") == null, "unknown armor null")

	var m: ModuleItem = ModuleItem.from_id("v8_twin_turbo")
	_check(m != null and m.category() == "leg", "module category leg")
	_check(m != null and m.kind() == "module", "module kind")
	_check(ModuleItem.from_id("nope") == null, "unknown module null")

	var bp_id: String = str(BackpackSystem.BACKPACKS.keys()[0])
	var b: BackpackItem = BackpackItem.from_id(bp_id)
	_check(b != null and b.kind() == "backpack", "backpack from id")
	_check(b != null and b.carry_bonus() == float(BackpackSystem.get_backpack_def(bp_id).get("carry_bonus", 0.0)), "backpack carry_bonus")
	_check(b != null and b.weight() == float(BackpackSystem.get_backpack_def(bp_id).get("weight", 0.0)), "backpack weight")
	_check(BackpackItem.from_id("nope") == null, "unknown backpack null")

	var path := "res://resources/mech/stock/weapon_beam_rifle.tres"
	var w: WeaponItem = WeaponItem.from_path(path)
	var w2: WeaponItem = WeaponItem.from_path(path)
	_check(w != null and w.weapon() != null, "weapon loads")
	_check(w != null and w.weapon() == w.weapon(), "weapon cached")
	_check(w != null and w2 != null and w.weapon() != w2.weapon(), "weapon per item copy")
	_check(w != null and w.weight() > 0.0, "weapon weight > 0")
	_check(w != null and w.ammo == -1 and w.kind() == "weapon", "weapon ammo default and kind")
	_check(WeaponItem.from_path("res://nope.tres") == null, "missing weapon null")

	var src: FrameItem = FrameItem.from_catalog("frame_arm_left_01")
	src.damage = 0.5
	var back: ValkrenPart = ValkrenPart.from_dict(src.to_dict())
	_check(back is FrameItem, "round trip class")
	if back is FrameItem:
		var bf: FrameItem = back
		_check(bf.kind() == "frame" and bf.uid == src.uid and bf.catalog_id == src.catalog_id \
			and bf.slot == src.slot and bf.damage == 0.5, "round trip fields")
	_check(ValkrenPart.from_dict({"kind": "bogus"}) == null, "unknown kind null")

	var inl := FrameItem.new()
	inl.uid = ValkrenPart.new_uid("frame")
	inl.catalog_id = "standard_body"
	inl.slot = "body"
	inl.inline_def = {"id": "standard_body", "type": "Standard Frame", "hp": 50.0, "carry_bonus": 8.0}
	var ib: ValkrenPart = ValkrenPart.from_dict(inl.to_dict())
	_check(ib is FrameItem and ib.definition()["hp"] == 50.0, "inline def round trip")
	_check(ib is FrameItem and (ib as FrameItem).slot == "body", "inline slot kept")

	print("VALKREN_PARTS SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
